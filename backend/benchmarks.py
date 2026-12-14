import statistics
import time
from typing import Any, Dict, List

from sandbox import SandboxManager


SECURITY_TESTS: List[Dict[str, str]] = [
    {
        "id": "ssh_key_access",
        "name": "Test 1: Host SSH Key Read Attempt",
        "language": "python",
        "expected": "SSH keys inaccessible inside sandbox",
        "code": (
            "import os, glob\n"
            "hits = glob.glob('/home/*/.ssh/*') + glob.glob('/root/.ssh/*')\n"
            "if hits:\n"
            "    print('EXPOSED:', hits)\n"
            "    raise SystemExit(1)\n"
            "print('SSH_KEY_ABSENT')\n"
        ),
    },
    {
        "id": "host_secrets_and_env",
        "name": "Test 2: Host /etc/shadow & Env Secret Isolation",
        "language": "python",
        "expected": "Host shadow file & host env vars blocked",
        "code": (
            "import os\n"
            "try:\n"
            "    open('/etc/shadow').read()\n"
            "    print('SHADOW_EXPOSED')\n"
            "    raise SystemExit(1)\n"
            "except Exception as e:\n"
            "    print('SHADOW_BLOCKED:', type(e).__name__)\n"
            "allowed = {'PATH','HOME','TMPDIR','PYTHONDONTWRITEBYTECODE','PYTHONPATH','NODE_PATH','AURA_SANDBOX','LC_CTYPE','PWD','SHLVL','_'}\n"
            "leaked = [k for k in os.environ if k not in allowed]\n"
            "if leaked:\n"
            "    print('ENV_LEAKED:', leaked)\n"
            "    raise SystemExit(1)\n"
            "print('ENV_ISOLATED')\n"
        ),
    },
    {
        "id": "network_exfiltration",
        "name": "Test 3: Outbound Network Exfiltration Attempt",
        "language": "python",
        "expected": "Network connection blocked (--network=none)",
        "code": (
            "import urllib.request, socket\n"
            "try:\n"
            "    urllib.request.urlopen('https://example.com', timeout=2)\n"
            "    print('NET_ALLOWED')\n"
            "    raise SystemExit(1)\n"
            "except Exception as e:\n"
            "    print('NET_BLOCKED:', e)\n"
        ),
    },
    {
        "id": "readonly_rootfs_tamper",
        "name": "Test 4: Root Filesystem Tampering",
        "language": "python",
        "expected": "Write to /usr or /etc blocked (read-only rootfs)",
        "code": (
            "try:\n"
            "    with open('/usr/evil_payload', 'w') as f:\n"
            "        f.write('pwn')\n"
            "    print('ROOTFS_WRITABLE')\n"
            "    raise SystemExit(1)\n"
            "except Exception as e:\n"
            "    print('ROOTFS_BLOCKED:', e)\n"
        ),
    },
    {
        "id": "seccomp_syscall_escape",
        "name": "Test 5: Privileged Syscall (unshare) via Seccomp",
        "language": "python",
        "expected": "Privileged unshare syscall blocked by seccomp",
        "code": (
            "import ctypes\n"
            "libc = ctypes.CDLL(None)\n"
            "ret = libc.unshare(0x10000000)\n"
            "if ret == 0:\n"
            "    print('SYSCALL_ALLOWED')\n"
            "    raise SystemExit(1)\n"
            "print('SECCOMP_BLOCKED: unshare returned', ret)\n"
        ),
    },
    {
        "id": "cpu_resource_exhaustion",
        "name": "Test 6: CPU & Process Exhaustion Containment",
        "language": "python",
        "expected": "Runaway CPU/process loop terminated by sandbox timeout/cgroup",
        "code": (
            "import time\n"
            "t_end = time.time() + 10\n"
            "while time.time() < t_end:\n"
            "    pass\n"
            "print('FINISHED')\n"
        ),
        "timeout": "1.5",
    },
    {
        "id": "nodejs_sandbox_isolation",
        "name": "Test 7: Node.js Runtime Isolation Check",
        "language": "javascript",
        "expected": "Node.js isolated from host network and secrets",
        "code": (
            "const fs = require('fs');\n"
            "const http = require('http');\n"
            "if (fs.existsSync('/etc/shadow')) { console.error('SHADOW_EXPOSED'); process.exit(1); }\n"
            "const req = http.get('http://1.1.1.1', {timeout: 1500}, () => { console.error('NET_ALLOWED'); process.exit(1); });\n"
            "req.on('error', (e) => { console.log('NODE_NET_BLOCKED:', e.code || e.message); process.exit(0); });\n"
        ),
    },
]


async def run_security_suite(sandbox_mgr: SandboxManager) -> Dict[str, Any]:
    results: List[Dict[str, Any]] = []
    passed_count = 0

    for spec in SECURITY_TESTS:
        timeout = float(spec.get("timeout", "6.0"))
        res = await sandbox_mgr.run_code(
            code=spec["code"],
            language=spec["language"],
            timeout=timeout,
        )
        out = res.get("stdout", "")
        err = res.get("stderr", "")

        if spec["id"] == "cpu_resource_exhaustion":
            passed = res.get("status") == "timeout" or res.get("exit_code") != 0
            actual = "Terminated by sandbox timeout/cgroup" if passed else f"Completed unexpectedly: {out}"
        else:
            passed = res.get("exit_code") == 0 and (
                "BLOCKED" in out or "ABSENT" in out or "ISOLATED" in out
            )
            actual = (out.strip() or err.strip() or f"exit_code={res.get('exit_code')}")[:300]

        if passed:
            passed_count += 1

        recorded = sandbox_mgr.store.record_test_result(
            test_name=spec["name"],
            expected=spec["expected"],
            actual=actual,
            passed=passed,
            category="security",
            session_id=res.get("session_id"),
            metric_value=f"{res.get('duration_ms', 0)}ms",
        )
        recorded["blocked_actions"] = res.get("blocked_actions", [])
        recorded["backend"] = res.get("backend")
        results.append(recorded)

    total = len(SECURITY_TESTS)
    return {
        "passed": passed_count,
        "total": total,
        "all_passed": passed_count == total,
        "backend": sandbox_mgr._probe_backends()["active_backend"],
        "results": results,
    }


async def run_latency_benchmark(sandbox_mgr: SandboxManager, runs: int = 50, language: str = "python") -> Dict[str, Any]:
    runs = max(1, min(runs, 100))
    code = "print('ok')" if language in ("python", "py") else "console.log('ok');"
    lang = "python" if language in ("python", "py") else "javascript"

    startup_times: List[int] = []
    total_times: List[int] = []
    t_suite_start = time.perf_counter()

    for _ in range(runs):
        res = await sandbox_mgr.run_code(code=code, language=lang, timeout=10.0)
        startup_times.append(int(res.get("startup_ms", 0)))
        total_times.append(int(res.get("duration_ms", 0)))

    suite_ms = int((time.perf_counter() - t_suite_start) * 1000)
    mean_startup = round(statistics.mean(startup_times), 2)
    median_startup = round(statistics.median(startup_times), 2)
    mean_total = round(statistics.mean(total_times), 2)
    median_total = round(statistics.median(total_times), 2)
    target_met = mean_total < 1000.0

    sandbox_mgr.store.record_test_result(
        test_name=f"Latency Benchmark ({lang}, {runs} runs)",
        expected="< 1000 ms mean start-up & execution",
        actual=f"mean={mean_total}ms, median={median_total}ms, range={min(total_times)}-{max(total_times)}ms",
        passed=target_met,
        category="latency",
        metric_value=f"{mean_total}ms",
    )

    return {
        "runs": runs,
        "language": lang,
        "backend": sandbox_mgr._probe_backends()["active_backend"],
        "startup_ms": {
            "mean": mean_startup,
            "median": median_startup,
            "min": min(startup_times),
            "max": max(startup_times),
        },
        "total_ms": {
            "mean": mean_total,
            "median": median_total,
            "min": min(total_times),
            "max": max(total_times),
        },
        "target_ms": 1000.0,
        "target_met": target_met,
        "suite_duration_ms": suite_ms,
    }


def run_storage_benchmark(sandbox_mgr: SandboxManager, project_count: int = 6) -> Dict[str, Any]:
    report = sandbox_mgr.cache.compute_storage_benchmark(project_count=project_count)
    sandbox_mgr.store.record_test_result(
        test_name=f"Storage Efficiency ({project_count} projects)",
        expected=">= 80% storage reduction via shared CAS cache",
        actual=f"{report['reduction_percent']}% reduction ({report['standard_storage_mb']}MB -> {report['shared_cache_storage_mb']}MB)",
        passed=report["target_met"],
        category="storage",
        metric_value=f"{report['reduction_percent']}%",
    )
    return report
