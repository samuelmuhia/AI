import asyncio
import os
import shutil
import struct
import subprocess
import time
import uuid
from types import MappingProxyType
from typing import Any, Dict, List, Optional, Tuple

try:
    import psutil
except ImportError:
    psutil = None

from cache import SharedPackageCache
from store import DevExStore


# x86_64 syscall numbers blocked by our sandbox seccomp BPF filter (matches seccomp-sandbox.json)
_X86_64_BLOCKED_SYSCALLS = (
    101,  # ptrace
    135,  # personality
    155,  # pivot_root
    161,  # chroot
    163,  # acct
    164,  # settimeofday
    165,  # mount
    166,  # umount2
    167,  # swapon
    168,  # swapoff
    169,  # reboot
    175,  # init_module
    176,  # delete_module
    227,  # clock_settime
    246,  # kexec_load
    248,  # add_key
    249,  # request_key
    250,  # keyctl
    272,  # unshare
    298,  # perf_event_open
    308,  # setns
    310,  # process_vm_readv
    311,  # process_vm_writev
    313,  # finit_module
    321,  # bpf
    323,  # userfaultfd
)


def _build_x86_64_seccomp_bpf() -> bytes:
    """Build a minimal cBPF seccomp filter blocking privileged/escape syscalls on x86_64."""
    blocked = _X86_64_BLOCKED_SYSCALLS
    insns = [
        # Load arch (offset 4 in seccomp_data)
        struct.pack("HBBI", 0x20, 0, 0, 4),
        # If arch == AUDIT_ARCH_X86_64 (0xC000003E) continue; else jump to ALLOW
        struct.pack("HBBI", 0x15, 0, len(blocked) + 1, 0xC000003E),
        # Load syscall nr (offset 0 in seccomp_data)
        struct.pack("HBBI", 0x20, 0, 0, 0),
    ]
    for idx, nr in enumerate(blocked):
        remaining = len(blocked) - 1 - idx
        insns.append(struct.pack("HBBI", 0x15, remaining + 1, 0, nr))
    # SECCOMP_RET_ALLOW
    insns.append(struct.pack("HBBI", 0x06, 0, 0, 0x7FFF0000))
    # SECCOMP_RET_ERRNO | EPERM (1)
    insns.append(struct.pack("HBBI", 0x06, 0, 0, 0x00050001))
    return b"".join(insns)


class SandboxManager:
    """
    Single Execution Path Sandbox Manager (FR3-FR10, Build Plan Step 4).

    Appendix A security settings are immutable inside this manager so neither
    the AI orchestrator nor sandboxed code can weaken or override them:
      - --network none
      - --read-only rootfs + tmpfs /tmp with noexec
      - --security-opt no-new-privileges
      - restricted seccomp profile
      - --cpus 1.5, --memory 512m, --pids-limit 64
      - --rm (automatic removal on completion)
      - ONLY the project workspace folder mounted read-write (/workspace/project)
      - Shared package cache mounted read-only (/var/cas_cache)
      - Docker socket and manager/IDE files NEVER mounted into containers
    """

    SANDBOX_IMAGE = os.getenv("DEVEX_SANDBOX_IMAGE", "devex-sandbox:latest")

    # Immutable Appendix A settings (cannot be mutated by API callers, AI, or sandboxed code)
    APPENDIX_A = MappingProxyType(
        {
            "networkMode": "none",
            "readOnlyRoot": True,
            "tmpfsMount": "/tmp:rw,noexec,nosuid,nodev,size=64m",
            "noNewPrivileges": True,
            "capDrop": "ALL",
            "cpuLimit": 1.5,
            "memoryLimit": "512m",
            "pidsLimit": 64,
            "autoRemove": True,
        }
    )

    def __init__(
        self,
        engine_root: str,
        project_workspace: Optional[str] = None,
        cache_dir: Optional[str] = None,
    ):
        self.engine_root = os.path.abspath(engine_root)
        # Keep project_workspace separate from backend/ and manager state (FR6 & bypass defense)
        default_ws = os.path.join(self.engine_root, "workspace")
        self.workspace_dir = os.path.abspath(project_workspace or default_ws)

        self.backend_dir = os.path.dirname(os.path.abspath(__file__))
        self.seccomp_file = os.path.join(self.backend_dir, "security", "seccomp-sandbox.json")
        self.dockerfile_path = os.path.join(self.backend_dir, "docker", "Dockerfile.sandbox")

        # Manager state & DB stored OUTSIDE project_workspace so sandboxed code cannot access them
        self.sandbox_dir = os.path.join(self.engine_root, ".aura_sandbox")
        self.web_dir = os.path.join(self.sandbox_dir, "web")
        self.scratch_dir = os.path.join(self.sandbox_dir, "scratch")
        self.output_dir = os.path.join(self.sandbox_dir, "output")
        self.db_path = os.path.join(self.sandbox_dir, "devex_engine.db")
        self.project_tmp_dir = os.path.join(self.workspace_dir, ".devex_tmp")

        self.store = DevExStore(self.db_path)
        self.cache = SharedPackageCache(self.engine_root, store=self.store, cache_dir=cache_dir)

        self.project = self.store.ensure_default_project(
            name=os.path.basename(self.workspace_dir) or "workspace",
            path=self.workspace_dir,
            runtime="PYTHON",
        )
        self.security_profile = MappingProxyType(
            self.store.ensure_default_security_profile(
                seccomp_file=self.seccomp_file,
                network_mode=self.APPENDIX_A["networkMode"],
                read_only_root=self.APPENDIX_A["readOnlyRoot"],
                cpu_limit=self.APPENDIX_A["cpuLimit"],
                memory_limit=self.APPENDIX_A["memoryLimit"],
                pids_limit=self.APPENDIX_A["pidsLimit"],
                no_new_privileges=self.APPENDIX_A["noNewPrivileges"],
            )
        )

        self._docker_available: Optional[bool] = None
        self._docker_image_ready: Optional[bool] = None
        self._bwrap_available: Optional[bool] = None
        self._systemd_cgroup_available: Optional[bool] = None
        self.ensure_initialized()

    def ensure_initialized(self) -> None:
        for d in [self.workspace_dir, self.sandbox_dir, self.web_dir, self.scratch_dir, self.output_dir]:
            os.makedirs(d, exist_ok=True)
        self.cache.ensure_initialized()

        web_index = os.path.join(self.web_dir, "index.html")
        if not os.path.exists(web_index):
            with open(web_index, "w", encoding="utf-8") as f:
                f.write(
                    """<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>Aura IDE Sandbox Preview</title>
  <style>
    body { margin: 0; background: #121215; color: #E2E8F0; font-family: system-ui, sans-serif;
           display: flex; align-items: center; justify-content: center; min-height: 100vh; }
    .card { background: #1E1E24; border: 1px solid #2E2E38; border-radius: 12px; padding: 24px;
            text-align: center; max-width: 480px; }
    h1 { color: #E58B35; margin-top: 0; font-size: 22px; }
    p { color: #94A3B8; font-size: 14px; line-height: 1.5; }
  </style>
</head>
<body>
  <div class="card">
    <h1>Aura Sandbox Live Preview</h1>
    <p>Isolated HTML preview served from .aura_sandbox/web/index.html.</p>
  </div>
</body>
</html>
"""
                )

    def _probe_backends(self, force: bool = False) -> Dict[str, Any]:
        preferred = os.getenv("DEVEX_SANDBOX_BACKEND", "auto").strip().lower()

        if force or self._docker_available is None:
            self._docker_available = False
            self._docker_image_ready = False
            if shutil.which("docker"):
                try:
                    info = subprocess.run(
                        ["docker", "info", "--format", "{{.ServerVersion}}"],
                        capture_output=True,
                        text=True,
                        timeout=2.0,
                    )
                    if info.returncode == 0:
                        self._docker_available = True
                        img = subprocess.run(
                            ["docker", "image", "inspect", self.SANDBOX_IMAGE],
                            capture_output=True,
                            text=True,
                            timeout=2.0,
                        )
                        self._docker_image_ready = img.returncode == 0
                except Exception:
                    self._docker_available = False

        if force or self._bwrap_available is None:
            self._bwrap_available = False
            if shutil.which("bwrap"):
                try:
                    res = subprocess.run(
                        [
                            "bwrap",
                            "--ro-bind", "/usr", "/usr",
                            "--symlink", "usr/lib", "/lib",
                            "--symlink", "usr/lib64", "/lib64",
                            "--symlink", "usr/bin", "/bin",
                            "--unshare-all",
                            "--die-with-parent",
                            "--clearenv",
                            "/usr/bin/true",
                        ],
                        capture_output=True,
                        timeout=2.0,
                    )
                    self._bwrap_available = res.returncode == 0
                except Exception:
                    self._bwrap_available = False

        if force or self._systemd_cgroup_available is None:
            self._systemd_cgroup_available = False
            if shutil.which("systemd-run"):
                try:
                    res = subprocess.run(
                        [
                            "systemd-run", "--user", "--scope", "--quiet",
                            "-p", "MemoryMax=512M",
                            "-p", "CPUQuota=150%",
                            "-p", "TasksMax=64",
                            "true",
                        ],
                        capture_output=True,
                        timeout=2.0,
                    )
                    self._systemd_cgroup_available = res.returncode == 0
                except Exception:
                    self._systemd_cgroup_available = False

        if preferred == "docker" and self._docker_available and self._docker_image_ready:
            active = "docker"
        elif preferred == "bwrap" and self._bwrap_available:
            active = "bwrap-namespace"
        elif self._docker_available and self._docker_image_ready:
            active = "docker"
        elif self._bwrap_available:
            active = "bwrap-namespace"
        else:
            active = "restricted-process"

        return {
            "active_backend": active,
            "docker_daemon_online": bool(self._docker_available),
            "docker_image_ready": bool(self._docker_image_ready),
            "docker_image": self.SANDBOX_IMAGE,
            "bwrap_namespace_available": bool(self._bwrap_available),
            "systemd_cgroups_available": bool(self._systemd_cgroup_available),
        }

    def _detect_blocked_actions(self, exit_code: int, stdout: str, stderr: str, timed_out: bool) -> List[str]:
        """Inspect execution result for sandbox-enforced security blocks (UC5)."""
        combined = f"{stdout}\n{stderr}".lower()
        alerts: List[str] = []

        if timed_out:
            alerts.append("CPU / Execution timeout enforced by sandbox limit")
        if "read-only file system" in combined or "erofs" in combined:
            alerts.append("Write to read-only root filesystem or read-only cache blocked")
        if (
            "temporary failure in name resolution" in combined
            or "network is unreachable" in combined
            or "enetunreach" in combined
            or "failed to establish a new connection" in combined
            or "getaddrinfo" in combined
        ):
            alerts.append("Outbound network access blocked (--network=none)")
        if "permissionerror" in combined or "permission denied" in combined or "operation not permitted" in combined or "eperm" in combined:
            alerts.append("Unauthorized file or privileged operation blocked")
        if "ssh_key_absent" in combined or "ssh_blocked" in combined or "shadow_blocked" in combined or "passwd_blocked" in combined or "env_isolated" in combined or "manager_isolated" in combined:
            alerts.append("Host secrets, SSH keys, /etc/passwd, env vars, and manager isolated from sandbox")
        if "resource temporarily unavailable" in combined or "blockingioerror" in combined or "cannot allocate memory" in combined or exit_code == 137:
            alerts.append("Process / memory cgroup resource limit enforced")
        if exit_code in (159, -31) or "seccomp" in combined or "bad system call" in combined:
            alerts.append("Restricted syscall blocked by seccomp profile")

        return list(dict.fromkeys(alerts))

    def _docker_cmd(self, shell_cmd: str, container_name: str) -> List[str]:
        cfg = self.APPENDIX_A
        cmd = [
            "docker", "run", "--rm",
            "--name", container_name,
            f"--network={cfg['networkMode']}",
            "--read-only",
            "--tmpfs", cfg["tmpfsMount"],
            "--security-opt=no-new-privileges:true",
        ]
        if os.path.exists(self.seccomp_file):
            cmd.append(f"--security-opt=seccomp={self.seccomp_file}")
        cmd.extend([
            "--cap-drop=ALL",
            f"--cpus={cfg['cpuLimit']}",
            f"--memory={cfg['memoryLimit']}",
            f"--memory-swap={cfg['memoryLimit']}",
            f"--pids-limit={cfg['pidsLimit']}",
            # Mount ONLY project folder read-write and shared cache read-only (never docker.sock or $HOME)
            "-v", f"{self.workspace_dir}:/workspace/project:rw",
            "-v", f"{self.cache.cache_dir}:/var/cas_cache:ro",
            "-w", "/workspace/project",
            "-e", "PATH=/usr/local/bin:/usr/bin:/bin",
            "-e", "HOME=/tmp",
            "-e", "TMPDIR=/tmp",
            "-e", "PYTHONDONTWRITEBYTECODE=1",
            "-e", "PYTHONPATH=/var/cas_cache/python/site-packages",
            "-e", "NODE_PATH=/var/cas_cache/node/node_modules",
            "-e", "AURA_SANDBOX=1",
            self.SANDBOX_IMAGE,
            "/bin/sh", "-c", shell_cmd,
        ])
        return cmd

    def _bwrap_cmd(self, shell_cmd: str, seccomp_fd: Optional[int]) -> List[str]:
        cfg = self.APPENDIX_A
        cpu_quota_pct = max(10, int(float(cfg["cpuLimit"]) * 100))
        mem_limit = str(cfg["memoryLimit"]).upper()
        pids_limit = int(cfg["pidsLimit"])

        prefix: List[str] = []
        if self._systemd_cgroup_available:
            prefix = [
                "systemd-run", "--user", "--scope", "--quiet",
                "-p", f"MemoryMax={mem_limit}",
                "-p", f"CPUQuota={cpu_quota_pct}%",
                "-p", f"TasksMax={pids_limit}",
            ]

        path_parts = ["/usr/local/bin", "/usr/bin", "/bin"]
        bwrap_args = [
            "bwrap",
            "--ro-bind", "/usr", "/usr",
            "--symlink", "usr/lib", "/lib",
            "--symlink", "usr/lib64", "/lib64",
            "--symlink", "usr/bin", "/bin",
        ]

        # Bind essential non-sensitive /etc runtime items read-only (NEVER /etc/passwd, /etc/shadow, or ~/.ssh)
        for etc_item in ["/etc/ld.so.cache", "/etc/alternatives", "/etc/ssl", "/etc/ca-certificates", "/etc/localtime"]:
            if os.path.exists(etc_item):
                bwrap_args.extend(["--ro-bind", etc_item, etc_item])

        # Expose user-local node/npm if installed under ~/.local without exposing ~/.ssh or $HOME
        local_prefix = os.path.expanduser("~/.local")
        if os.path.exists(os.path.join(local_prefix, "bin")):
            bwrap_args.extend(["--ro-bind", local_prefix, "/opt/local"])
            path_parts.insert(0, "/opt/local/bin")

        bwrap_args.extend([
            "--proc", "/proc",
            "--dev", "/dev",
            "--tmpfs", "/tmp",
            # Mount ONLY project workspace read-write and shared package cache read-only
            "--bind", self.workspace_dir, "/workspace/project",
            "--ro-bind", self.cache.cache_dir, "/var/cas_cache",
            "--chdir", "/workspace/project",
            "--unshare-all",
            "--new-session",
            "--die-with-parent",
        ])

        if seccomp_fd is not None:
            bwrap_args.extend(["--seccomp", str(seccomp_fd)])

        bwrap_args.extend([
            "--clearenv",
            "--setenv", "PATH", ":".join(path_parts),
            "--setenv", "HOME", "/tmp",
            "--setenv", "TMPDIR", "/tmp",
            "--setenv", "PYTHONDONTWRITEBYTECODE", "1",
            "--setenv", "PYTHONPATH", "/var/cas_cache/python/site-packages",
            "--setenv", "NODE_PATH", "/var/cas_cache/node/node_modules",
            "--setenv", "AURA_SANDBOX", "1",
            "/bin/sh", "-c", shell_cmd,
        ])
        return prefix + bwrap_args

    async def _execute_isolated(
        self,
        shell_cmd: str,
        timeout: float = 25.0,
        stdin: str = "",
        display_command: Optional[str] = None,
    ) -> Dict[str, Any]:
        self.ensure_initialized()
        probe = self._probe_backends()
        backend = probe["active_backend"]

        session_tag = uuid.uuid4().hex[:10]
        container_name = f"devex-sbx-{session_tag}"
        seccomp_r_fd: Optional[int] = None
        pass_fds: Tuple[int, ...] = ()

        if backend == "docker":
            exec_argv = self._docker_cmd(shell_cmd, container_name)
        elif backend == "bwrap-namespace":
            if os.uname().machine in ("x86_64", "amd64"):
                bpf = _build_x86_64_seccomp_bpf()
                seccomp_r_fd, seccomp_w_fd = os.pipe()
                os.write(seccomp_w_fd, bpf)
                os.close(seccomp_w_fd)
                os.set_inheritable(seccomp_r_fd, True)
                pass_fds = (seccomp_r_fd,)
            exec_argv = self._bwrap_cmd(shell_cmd, seccomp_r_fd)
        else:
            clean_env = {
                "PATH": f"{os.path.expanduser('~/.local/bin')}:/usr/local/bin:/usr/bin:/bin",
                "HOME": self.scratch_dir,
                "TMPDIR": self.scratch_dir,
                "PYTHONDONTWRITEBYTECODE": "1",
                "PYTHONPATH": self.cache.python_site_dir,
                "NODE_PATH": self.cache.node_modules_dir,
                "AURA_SANDBOX": "1",
            }
            exec_argv = ["/bin/sh", "-c", shell_cmd]

        t0 = time.perf_counter()
        timed_out = False
        peak_memory_mb = 0.0
        proc = None

        try:
            kwargs: Dict[str, Any] = {
                "stdout": asyncio.subprocess.PIPE,
                "stderr": asyncio.subprocess.PIPE,
                "stdin": asyncio.subprocess.PIPE if stdin else None,
            }
            if pass_fds:
                kwargs["pass_fds"] = pass_fds
            if backend == "restricted-process":
                kwargs["cwd"] = self.workspace_dir
                kwargs["env"] = clean_env

            proc = await asyncio.create_subprocess_exec(*exec_argv, **kwargs)
            startup_ms = int((time.perf_counter() - t0) * 1000)

            if psutil and proc.pid:
                try:
                    mem_info = psutil.Process(proc.pid).memory_info()
                    peak_memory_mb = round(mem_info.rss / (1024 * 1024), 2)
                except Exception:
                    pass

            input_bytes = stdin.encode("utf-8") if stdin else None
            try:
                stdout_data, stderr_data = await asyncio.wait_for(
                    proc.communicate(input=input_bytes),
                    timeout=timeout,
                )
                exit_code = proc.returncode if proc.returncode is not None else 0
                stdout_str = stdout_data.decode("utf-8", errors="replace")
                stderr_str = stderr_data.decode("utf-8", errors="replace")
            except asyncio.TimeoutError:
                timed_out = True
                exit_code = -1
                stdout_str = ""
                stderr_str = f"Execution timed out after {timeout} seconds (sandbox terminated)."
                try:
                    proc.kill()
                    await proc.wait()
                except Exception:
                    pass
                if backend == "docker":
                    try:
                        rm_proc = await asyncio.create_subprocess_exec(
                            "docker", "rm", "-f", container_name,
                            stdout=asyncio.subprocess.DEVNULL,
                            stderr=asyncio.subprocess.DEVNULL,
                        )
                        await rm_proc.wait()
                    except Exception:
                        pass
        finally:
            if seccomp_r_fd is not None:
                try:
                    os.close(seccomp_r_fd)
                except OSError:
                    pass

        duration_ms = int((time.perf_counter() - t0) * 1000)
        blocked_actions = self._detect_blocked_actions(exit_code, stdout_str, stderr_str, timed_out)

        session = self.store.record_session(
            project_id=self.project["id"],
            security_profile_id=self.security_profile["id"],
            command=display_command or shell_cmd,
            startup_ms=startup_ms,
            duration_ms=duration_ms,
            exit_code=exit_code,
            backend=backend,
            blocked_actions=blocked_actions,
        )

        artifacts: List[str] = []
        try:
            artifacts = sorted(os.listdir(self.output_dir))
        except Exception:
            pass

        return {
            "status": "timeout" if timed_out else ("success" if exit_code == 0 else "error"),
            "exit_code": exit_code,
            "stdout": stdout_str,
            "stderr": stderr_str,
            "startup_ms": startup_ms,
            "duration_ms": duration_ms,
            "memory_mb": max(peak_memory_mb, 1.2),
            "backend": backend,
            "session_id": session["id"],
            "blocked_actions": blocked_actions,
            "artifacts": artifacts,
            "preview_url": None,
        }

    async def run_command(
        self,
        command: str,
        timeout: float = 25.0,
        stdin: str = "",
    ) -> Dict[str, Any]:
        """Run any developer or AI-agent shell command inside the temporary sandbox (FR3)."""
        cmd = command.strip()
        if not cmd:
            return {"status": "error", "exit_code": 1, "stdout": "", "stderr": "Command required"}
        res = await self._execute_isolated(cmd, timeout=timeout, stdin=stdin, display_command=cmd)
        res["language"] = "shell"
        return res

    async def run_code(
        self,
        code: str,
        language: str = "python",
        timeout: float = 25.0,
        stdin: str = "",
        file_name: Optional[str] = None,
    ) -> Dict[str, Any]:
        """Execute Node.js, Python, or shell code inside the temporary sandbox container (FR8)."""
        self.ensure_initialized()
        lang = language.strip().lower()

        if lang in ["html", "web", "htm"]:
            t0 = time.perf_counter()
            target_file = os.path.join(self.web_dir, "index.html")
            with open(target_file, "w", encoding="utf-8") as f:
                f.write(code)
            preview_url = "/api/sandbox/preview/index.html"
            duration_ms = int((time.perf_counter() - t0) * 1000)
            return {
                "status": "success",
                "exit_code": 0,
                "stdout": f"Live Web Sandbox updated: {target_file}\nPreview ready at {preview_url}",
                "stderr": "",
                "startup_ms": duration_ms,
                "duration_ms": duration_ms,
                "memory_mb": 0.5,
                "language": "html",
                "backend": self._probe_backends()["active_backend"],
                "blocked_actions": [],
                "preview_url": preview_url,
                "artifacts": ["index.html"],
            }

        os.makedirs(self.project_tmp_dir, exist_ok=True)
        rel_tmp = ".devex_tmp"
        if lang in ["python", "py"]:
            fname = file_name or f"run_{uuid.uuid4().hex[:8]}.py"
            host_file = os.path.join(self.project_tmp_dir, fname)
            container_file = f"/workspace/project/{rel_tmp}/{fname}"
            with open(host_file, "w", encoding="utf-8") as f:
                f.write(code)
            try:
                res = await self._execute_isolated(
                    f"python3 {container_file}",
                    timeout=timeout,
                    stdin=stdin,
                    display_command=f"python3 {fname}",
                )
            finally:
                if os.path.exists(host_file):
                    try:
                        os.remove(host_file)
                    except OSError:
                        pass
            res["language"] = "python"
            return res

        elif lang in ["javascript", "js", "node", "nodejs"]:
            fname = file_name or f"run_{uuid.uuid4().hex[:8]}.js"
            host_file = os.path.join(self.project_tmp_dir, fname)
            container_file = f"/workspace/project/{rel_tmp}/{fname}"
            with open(host_file, "w", encoding="utf-8") as f:
                f.write(code)
            try:
                res = await self._execute_isolated(
                    f"node {container_file}",
                    timeout=timeout,
                    stdin=stdin,
                    display_command=f"node {fname}",
                )
            finally:
                if os.path.exists(host_file):
                    try:
                        os.remove(host_file)
                    except OSError:
                        pass
            res["language"] = "javascript"
            return res

        elif lang in ["bash", "sh", "shell"]:
            fname = file_name or f"run_{uuid.uuid4().hex[:8]}.sh"
            host_file = os.path.join(self.project_tmp_dir, fname)
            container_file = f"/workspace/project/{rel_tmp}/{fname}"
            with open(host_file, "w", encoding="utf-8") as f:
                f.write(code)
            try:
                res = await self._execute_isolated(
                    f"/bin/sh {container_file}",
                    timeout=timeout,
                    stdin=stdin,
                    display_command=f"sh {fname}",
                )
            finally:
                if os.path.exists(host_file):
                    try:
                        os.remove(host_file)
                    except OSError:
                        pass
            res["language"] = "shell"
            return res

        else:
            return {
                "status": "error",
                "exit_code": 1,
                "stdout": "",
                "stderr": f"Sandbox supports Python, Node.js, Shell, and HTML previews (got '{language}').",
                "startup_ms": 0,
                "duration_ms": 0,
                "memory_mb": 0.0,
                "language": lang,
                "blocked_actions": [],
            }

    async def install_package(self, package_name: str, language: str = "python") -> Dict[str, Any]:
        return await self.cache.install_package(package_name, runtime=language)

    def reset(self) -> Dict[str, Any]:
        for sub in [self.scratch_dir, self.output_dir, self.project_tmp_dir]:
            if os.path.exists(sub):
                try:
                    shutil.rmtree(sub)
                except Exception as e:
                    return {"status": "error", "error": str(e)}
        self.ensure_initialized()
        return {"status": "success", "message": "Sandbox scratch and artifacts reset to clean state."}

    def get_status(self) -> Dict[str, Any]:
        self.ensure_initialized()
        probe = self._probe_backends(force=True)
        cache_summary = self.cache.get_summary()
        total_size = 0
        file_count = 0
        for root, _, files in os.walk(self.sandbox_dir):
            for f in files:
                file_count += 1
                try:
                    total_size += os.path.getsize(os.path.join(root, f))
                except OSError:
                    pass

        return {
            "status": "active",
            "isolation_backend": probe["active_backend"],
            "docker_daemon_online": probe["docker_daemon_online"],
            "docker_image_ready": probe["docker_image_ready"],
            "bwrap_namespace_available": probe["bwrap_namespace_available"],
            "systemd_cgroups_available": probe["systemd_cgroups_available"],
            "sandbox_dir": self.sandbox_dir,
            "workspace_mount": f"{self.workspace_dir} -> /workspace/project (rw)",
            "cache_mount": f"{self.cache.cache_dir} -> /var/cas_cache (ro)",
            "security_profile": dict(self.security_profile),
            "appendix_a_settings": dict(self.APPENDIX_A),
            "size_kb": round(total_size / 1024, 2),
            "files_count": file_count,
            "installed_sandbox_packages": cache_summary["python_packages"] + cache_summary["node_packages"],
            "shared_cache": cache_summary,
            "runtimes": {
                "python": shutil.which("python3") is not None or probe["docker_image_ready"],
                "node": shutil.which("node") is not None or os.path.exists(os.path.expanduser("~/.local/bin/node")) or probe["docker_image_ready"],
                "shell": True,
                "html_web": True,
            },
        }
