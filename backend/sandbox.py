import os
import sys
import time
import json
import shutil
import asyncio
import re
from typing import Dict, Any, Optional, List

try:
    import psutil
except ImportError:
    psutil = None

class SandboxManager:
    def __init__(self, workspace_dir: str):
        self.workspace_dir = os.path.abspath(workspace_dir)
        self.sandbox_dir = os.path.join(self.workspace_dir, ".aura_sandbox")
        self.python_dir = os.path.join(self.sandbox_dir, "python")
        self.python_lib = os.path.join(self.python_dir, "lib")
        self.web_dir = os.path.join(self.sandbox_dir, "web")
        self.scratch_dir = os.path.join(self.sandbox_dir, "scratch")
        self.output_dir = os.path.join(self.sandbox_dir, "output")
        self.ensure_initialized()

    def ensure_initialized(self):
        for d in [self.sandbox_dir, self.python_dir, self.python_lib, self.web_dir, self.scratch_dir, self.output_dir]:
            os.makedirs(d, exist_ok=True)

        # Default Web Playground
        web_index = os.path.join(self.web_dir, "index.html")
        if not os.path.exists(web_index):
            with open(web_index, "w", encoding="utf-8") as f:
                f.write("""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <title>Aura IDE Sandbox Preview</title>
  <style>
    body {
      margin: 0;
      background: #121215;
      color: #E2E8F0;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      display: flex;
      flex-direction: column;
      align-items: center;
      justify-content: center;
      min-height: 100vh;
    }
    .card {
      background: #1E1E24;
      border: 1px solid #2E2E38;
      border-radius: 12px;
      padding: 24px;
      text-align: center;
      max-width: 480px;
      box-shadow: 0 8px 32px rgba(0,0,0,0.4);
    }
    h1 { color: #E58B35; margin-top: 0; font-size: 22px; }
    p { color: #94A3B8; font-size: 14px; line-height: 1.5; }
    .badge {
      display: inline-block;
      background: rgba(16, 185, 129, 0.2);
      color: #10B981;
      padding: 4px 10px;
      border-radius: 6px;
      font-size: 12px;
      font-weight: 600;
      margin-top: 12px;
    }
    button {
      background: #E58B35;
      color: #000;
      border: none;
      padding: 8px 16px;
      border-radius: 6px;
      font-weight: bold;
      cursor: pointer;
      margin-top: 14px;
    }
  </style>
</head>
<body>
  <div class="card">
    <h1>🚀 Aura Sandbox Live Environment</h1>
    <p>This isolated HTML/JS preview runs directly from your sandbox. Edit and run code in the Sandbox panel to see live updates!</p>
    <div class="badge">● Sandbox Active</div>
    <br>
    <button onclick="alert('Sandbox interactive event fired!')">Test Interaction</button>
  </div>
</body>
</html>
""")

        # Default Python Playground
        py_sample = os.path.join(self.python_dir, "app.py")
        if not os.path.exists(py_sample):
            with open(py_sample, "w", encoding="utf-8") as f:
                f.write("""# Aura AI IDE - Python Sandbox Environment
import sys
import platform
import math

print(f"Python Sandbox initialized on {platform.system()} ({sys.version.split()[0]})")

def fibonacci(n):
    a, b = 0, 1
    res = []
    for _ in range(n):
        res.append(a)
        a, b = b, a + b
    return res

print("Calculated Fibonacci(10):", fibonacci(10))
""")

    def _get_python_executable(self) -> str:
        venv_py = os.path.join(self.workspace_dir, "backend", "venv", "bin", "python3")
        if os.path.exists(venv_py):
            return venv_py
        return sys.executable or "python3"

    def _get_node_executable(self) -> str:
        local_node = os.path.expanduser("~/.local/bin/node")
        if os.path.exists(local_node):
            return local_node
        return shutil.which("node") or "node"

    def _get_dart_executable(self) -> str:
        local_dart = os.path.expanduser("~/development/flutter/bin/dart")
        if os.path.exists(local_dart):
            return local_dart
        return shutil.which("dart") or "dart"

    async def run_code(
        self,
        code: str,
        language: str = "python",
        timeout: float = 25.0,
        stdin: str = "",
        file_name: Optional[str] = None
    ) -> Dict[str, Any]:
        self.ensure_initialized()
        lang = language.strip().lower()
        start_time = time.perf_counter()

        # Isolate environment variables
        env = os.environ.copy()
        python_lib = self.python_lib
        current_pythonpath = env.get("PYTHONPATH", "")
        env["PYTHONPATH"] = f"{python_lib}:{current_pythonpath}" if current_pythonpath else python_lib
        env["AURA_SANDBOX"] = "1"
        env["TMPDIR"] = self.scratch_dir

        cmd = None
        preview_url = None

        if lang in ["python", "py"]:
            target_file = os.path.join(self.scratch_dir, file_name or "temp_runner.py")
            with open(target_file, "w", encoding="utf-8") as f:
                f.write(code)
            py_exec = self._get_python_executable()
            cmd = f"{py_exec} {target_file}"

        elif lang in ["javascript", "js", "node"]:
            target_file = os.path.join(self.scratch_dir, file_name or "temp_runner.js")
            with open(target_file, "w", encoding="utf-8") as f:
                f.write(code)
            node_exec = self._get_node_executable()
            cmd = f"{node_exec} {target_file}"

        elif lang in ["html", "web", "htm"]:
            target_file = os.path.join(self.web_dir, "index.html")
            with open(target_file, "w", encoding="utf-8") as f:
                f.write(code)
            preview_url = "/api/sandbox/preview/index.html"
            duration_ms = int((time.perf_counter() - start_time) * 1000)
            return {
                "status": "success",
                "exit_code": 0,
                "stdout": f"Live Web Sandbox updated: {target_file}\nPreview ready at {preview_url}",
                "stderr": "",
                "duration_ms": duration_ms,
                "memory_mb": 0.5,
                "language": "html",
                "preview_url": preview_url,
                "artifacts": ["index.html"]
            }

        elif lang in ["c", "cpp"]:
            src_file = os.path.join(self.scratch_dir, "temp_c.c")
            bin_file = os.path.join(self.scratch_dir, "bin_c")
            with open(src_file, "w", encoding="utf-8") as f:
                f.write(code)
            compiler = "g++" if lang == "cpp" else "gcc"
            compile_proc = await asyncio.create_subprocess_shell(
                f"{compiler} -O2 {src_file} -o {bin_file}",
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
                cwd=self.scratch_dir
            )
            c_out, c_err = await compile_proc.communicate()
            if compile_proc.returncode != 0:
                duration_ms = int((time.perf_counter() - start_time) * 1000)
                return {
                    "status": "error",
                    "exit_code": compile_proc.returncode,
                    "stdout": c_out.decode("utf-8", errors="replace"),
                    "stderr": f"Compilation Error:\n{c_err.decode('utf-8', errors='replace')}",
                    "duration_ms": duration_ms,
                    "memory_mb": 1.0,
                    "language": lang
                }
            cmd = bin_file

        elif lang in ["dart"]:
            target_file = os.path.join(self.scratch_dir, file_name or "temp_runner.dart")
            with open(target_file, "w", encoding="utf-8") as f:
                f.write(code)
            dart_exec = self._get_dart_executable()
            cmd = f"{dart_exec} run {target_file}"

        elif lang in ["bash", "sh", "shell"]:
            target_file = os.path.join(self.scratch_dir, "temp_script.sh")
            with open(target_file, "w", encoding="utf-8") as f:
                f.write(code)
            cmd = f"bash {target_file}"

        else:
            # Fallback to python
            target_file = os.path.join(self.scratch_dir, "temp_runner.py")
            with open(target_file, "w", encoding="utf-8") as f:
                f.write(code)
            py_exec = self._get_python_executable()
            cmd = f"{py_exec} {target_file}"

        # Execute in isolated sandbox working directory
        try:
            proc = await asyncio.create_subprocess_shell(
                cmd,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
                stdin=asyncio.subprocess.PIPE if stdin else None,
                cwd=self.sandbox_dir,
                env=env
            )

            # Monitor memory using psutil if available
            peak_memory_mb = 0.0
            if psutil and proc.pid:
                try:
                    p = psutil.Process(proc.pid)
                    mem_info = p.memory_info()
                    peak_memory_mb = round(mem_info.rss / (1024 * 1024), 2)
                except Exception:
                    pass

            input_bytes = stdin.encode("utf-8") if stdin else None
            stdout_data, stderr_data = await asyncio.wait_for(
                proc.communicate(input=input_bytes),
                timeout=timeout
            )

            duration_ms = int((time.perf_counter() - start_time) * 1000)

            # Scan for generated artifacts
            artifacts = []
            try:
                for fname in os.listdir(self.output_dir):
                    artifacts.append(fname)
            except Exception:
                pass

            return {
                "status": "success" if proc.returncode == 0 else "error",
                "exit_code": proc.returncode,
                "stdout": stdout_data.decode("utf-8", errors="replace"),
                "stderr": stderr_data.decode("utf-8", errors="replace"),
                "duration_ms": duration_ms,
                "memory_mb": max(peak_memory_mb, 1.2),
                "language": lang,
                "artifacts": artifacts,
                "preview_url": preview_url
            }

        except asyncio.TimeoutError:
            duration_ms = int((time.perf_counter() - start_time) * 1000)
            return {
                "status": "timeout",
                "exit_code": -1,
                "stdout": "",
                "stderr": f"Execution timed out after {timeout} seconds.",
                "duration_ms": duration_ms,
                "memory_mb": 0.0,
                "language": lang
            }
        except Exception as e:
            duration_ms = int((time.perf_counter() - start_time) * 1000)
            return {
                "status": "error",
                "exit_code": 1,
                "stdout": "",
                "stderr": str(e),
                "duration_ms": duration_ms,
                "memory_mb": 0.0,
                "language": lang
            }

    async def install_package(self, package_name: str, language: str = "python") -> Dict[str, Any]:
        self.ensure_initialized()
        pkg = package_name.strip()
        if not pkg:
            return {"status": "error", "error": "Package name required"}

        if language.lower() in ["python", "py"]:
            py_exec = self._get_python_executable()
            cmd = f"{py_exec} -m pip install --target={self.python_lib} --no-user {pkg}"
            proc = await asyncio.create_subprocess_shell(
                cmd,
                stdout=asyncio.subprocess.PIPE,
                stderr=asyncio.subprocess.PIPE,
                cwd=self.sandbox_dir
            )
            out, err = await proc.communicate()
            return {
                "status": "success" if proc.returncode == 0 else "error",
                "package": pkg,
                "language": "python",
                "stdout": out.decode("utf-8", errors="replace"),
                "stderr": err.decode("utf-8", errors="replace"),
                "exit_code": proc.returncode
            }
        else:
            return {"status": "error", "error": f"Language '{language}' not supported for sandbox package installation."}

    def reset(self) -> Dict[str, Any]:
        if os.path.exists(self.sandbox_dir):
            try:
                shutil.rmtree(self.sandbox_dir)
            except Exception as e:
                return {"status": "error", "error": str(e)}
        self.ensure_initialized()
        return {"status": "success", "message": "Sandbox environment reset to clean state."}

    def get_status(self) -> Dict[str, Any]:
        self.ensure_initialized()
        total_size = 0
        file_count = 0
        for root, _, files in os.walk(self.sandbox_dir):
            for f in files:
                file_count += 1
                try:
                    total_size += os.path.getsize(os.path.join(root, f))
                except Exception:
                    pass

        installed_py_pkgs = []
        if os.path.exists(self.python_lib):
            for item in os.listdir(self.python_lib):
                if item.endswith(".dist-info"):
                    pkg_name = item.replace(".dist-info", "").split("-")[0]
                    installed_py_pkgs.append(pkg_name)

        has_node = os.path.exists(self._get_node_executable())
        has_dart = os.path.exists(self._get_dart_executable())

        return {
            "status": "active",
            "sandbox_dir": self.sandbox_dir,
            "size_kb": round(total_size / 1024, 2),
            "files_count": file_count,
            "installed_sandbox_packages": installed_py_pkgs,
            "runtimes": {
                "python": True,
                "node": has_node,
                "gcc": shutil.which("gcc") is not None,
                "dart": has_dart,
                "html_web": True
            }
        }
