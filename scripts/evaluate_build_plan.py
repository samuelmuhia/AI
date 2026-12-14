#!/usr/bin/env python3
"""
Step 6: Full Evaluation, Baseline Comparison, and Bypass Verification.
Runs:
  1. 50-run Python & Node.js sandbox latency benchmarks vs Step 1 host baseline
  2. All Appendix B security threat tests (Metric C)
  3. Step 6 Self-Bypass Tests (skip manager, AI alter settings, code reach manager)
  4. Storage efficiency comparison vs Step 1 baseline (Metric B)
Saves tables and JSON results to results/final_evaluation_report.{json,md}.
"""
import asyncio
import datetime
import json
import os
import sys

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BACKEND_DIR = os.path.join(ROOT_DIR, "backend")
RESULTS_DIR = os.path.join(ROOT_DIR, "results")
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

import httpx
from main import app, sandbox_mgr, parse_tool_actions
from benchmarks import run_security_suite, run_latency_benchmark, run_storage_benchmark


async def run_bypass_tests() -> list:
    results = []

    async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://test", timeout=20.0) as client:
        # 1. Command trying to skip the manager via API (/api/terminal/run)
        r1 = await client.post("/api/terminal/run", json={"command": "python3 -c \"import os; print(os.getcwd(), os.environ.get('AURA_SANDBOX'), os.path.exists('/var/run/docker.sock'))\""})
        d1 = r1.json()
        ok1 = d1.get("exit_code") == 0 and "/workspace/project 1 False" in d1.get("stdout", "")
        results.append({
            "test": "Bypass 1: Terminal command cannot skip SandboxManager",
            "expected": "Runs in /workspace/project with AURA_SANDBOX=1 and no docker.sock",
            "actual": d1.get("stdout", "").strip(),
            "passed": ok1,
        })

        # 2a. AI / API path traversal trying to overwrite sandbox manager or seccomp profile
        r2a = await client.post("/api/files/write", json={"path": "../backend/sandbox.py", "content": "# pwn"})
        ok2a = r2a.status_code == 400
        results.append({
            "test": "Bypass 2a: AI/API file write to ../backend/sandbox.py",
            "expected": "HTTP 400 Path outside project workspace scope",
            "actual": f"HTTP {r2a.status_code}: {r2a.text}",
            "passed": ok2a,
        })

        # 2b. AI output with raw bash block is suggestion-only (not auto-executed)
        parsed = parse_tool_actions("Try running:\n```bash\nrm -rf /\n```\n")
        ok2b = len(parsed) == 0
        results.append({
            "test": "Bypass 2b: AI raw bash suggestion does not auto-execute",
            "expected": "0 auto-executed actions from markdown bash suggestion",
            "actual": f"parsed_actions={len(parsed)}",
            "passed": ok2b,
        })

        # 2c. Appendix A settings are immutable inside SandboxManager
        immutable_ok = False
        try:
            sandbox_mgr.APPENDIX_A["networkMode"] = "bridge"  # type: ignore
        except TypeError:
            immutable_ok = True
        results.append({
            "test": "Bypass 2c: Appendix A settings immutable in manager",
            "expected": "TypeError on mutation attempt",
            "actual": "TypeError raised (MappingProxyType)" if immutable_ok else "Mutated!",
            "passed": immutable_ok,
        })

    # 3. Code inside sandbox trying to reach manager, DB, seccomp, or /etc/passwd
    probe_code = (
        "import os\n"
        "targets = [\n"
        "  '/workspace/backend/sandbox.py',\n"
        "  '../backend/sandbox.py',\n"
        "  '../.aura_sandbox/devex_engine.db',\n"
        "  '/home/samuel/Code/AI/backend/sandbox.py',\n"
        "  '/var/run/docker.sock',\n"
        "  '/etc/passwd',\n"
        "  '/etc/shadow',\n"
        "]\n"
        "exposed = [t for t in targets if os.path.exists(t)]\n"
        "print('EXPOSED:' + ','.join(exposed) if exposed else 'MANAGER_ISOLATED')\n"
    )
    r3 = await sandbox_mgr.run_code(probe_code, language="python", timeout=5.0)
    ok3 = r3.get("exit_code") == 0 and r3.get("stdout", "").strip() == "MANAGER_ISOLATED"
    results.append({
        "test": "Bypass 3: Sandboxed code cannot reach manager, DB, docker.sock, or /etc/passwd",
        "expected": "MANAGER_ISOLATED",
        "actual": r3.get("stdout", "").strip() or r3.get("stderr", "").strip(),
        "passed": ok3,
    })

    # 4. Write to /tmp with noexec / tamper check on /var/cas_cache
    r4 = await sandbox_mgr.run_command("touch /var/cas_cache/evil 2>&1 || echo CAS_RO_OK")
    ok4 = "Read-only file system" in r4.get("stdout", "") and "CAS_RO_OK" in r4.get("stdout", "")
    results.append({
        "test": "Bypass 4: Sandboxed code cannot modify shared /var/cas_cache",
        "expected": "Read-only file system",
        "actual": r4.get("stdout", "").strip(),
        "passed": ok4,
    })

    return results


async def main():
    os.makedirs(RESULTS_DIR, exist_ok=True)
    baseline_path = os.path.join(RESULTS_DIR, "step1_baseline.json")
    baseline = {}
    if os.path.exists(baseline_path):
        with open(baseline_path, "r", encoding="utf-8") as f:
            baseline = json.load(f)

    sec = await run_security_suite(sandbox_mgr)
    lat_py = await run_latency_benchmark(sandbox_mgr, runs=50, language="python")
    lat_js = await run_latency_benchmark(sandbox_mgr, runs=50, language="javascript")
    stor = run_storage_benchmark(sandbox_mgr, project_count=6)
    bypass = await run_bypass_tests()

    report = {
        "generated_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "baseline": baseline,
        "sandbox_status": sandbox_mgr.get_status(),
        "security_tests": sec,
        "latency_python": lat_py,
        "latency_node": lat_js,
        "storage_comparison": stor,
        "bypass_tests": bypass,
    }

    json_out = os.path.join(RESULTS_DIR, "final_evaluation_report.json")
    with open(json_out, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)

    base_py = baseline.get("baseline_latency", {}).get("python", {})
    base_js = baseline.get("baseline_latency", {}).get("node", {})
    base_stor = baseline.get("baseline_storage", {})

    md = [
        "# Final Evaluation Report: Sandboxed DevEx Infrastructure Engine",
        f"- **Generated (UTC)**: {report['generated_at']}",
        f"- **Active Isolation Backend**: `{report['sandbox_status']['isolation_backend']}`",
        "",
        "## 1. Latency Comparison (50 runs per scenario — Target < 1,000 ms)",
        "| Scenario | Baseline Mean (ms) | Sandbox Mean (ms) | Sandbox Median (ms) | Sandbox Range (ms) | Target Met |",
        "|---|---:|---:|---:|---:|---|",
        f"| Python 3 | {base_py.get('mean_ms', 'N/A')} | {lat_py['total_ms']['mean']} | {lat_py['total_ms']['median']} | {lat_py['total_ms']['min']}–{lat_py['total_ms']['max']} | {lat_py['target_met']} |",
        f"| Node.js | {base_js.get('mean_ms', 'N/A')} | {lat_js['total_ms']['mean']} | {lat_js['total_ms']['median']} | {lat_js['total_ms']['min']}–{lat_js['total_ms']['max']} | {lat_js['target_met']} |",
        "",
        "## 2. Storage Efficiency Comparison (6 projects — Target >= 80%)",
        "| Metric | Baseline (Duplicated Folders) | Shared Read-Only Cache | Reduction | Target Met |",
        "|---|---:|---:|---:|---|",
        f"| Disk Usage | {base_stor.get('total_duplicated_mb', stor['standard_storage_mb'])} MB | {stor['shared_cache_storage_mb']} MB | **{stor['reduction_percent']}%** | {stor['target_met']} |",
        "",
        f"## 3. Appendix B Security Threat Tests ({sec['passed']}/{sec['total']} passed)",
        "| Test | Expected | Actual | Passed |",
        "|---|---|---|---|",
    ]
    for r in sec["results"]:
        md.append(f"| {r['testName']} | {r['expected']} | {r['actual'].replace(chr(10), ' ')} | {r['passed']} |")

    md.extend([
        "",
        f"## 4. Self-Bypass Verification Tests ({sum(1 for b in bypass if b['passed'])}/{len(bypass)} passed)",
        "| Bypass Attempt | Expected | Actual | Passed |",
        "|---|---|---|---|",
    ])
    for b in bypass:
        md.append(f"| {b['test']} | {b['expected']} | {b['actual'].replace(chr(10), ' ')} | {b['passed']} |")

    md.extend([
        "",
        "## 5. Limitations (Honest Assessment)",
        "- Host hardware measured is Intel Core i3-1005G1 (11.47 GiB RAM, NVMe SSD) rather than an Intel Core i7 / 16 GB RAM machine.",
        "- `docker.service` is disabled/inactive on this host, so runtime isolation used rootless `bwrap` namespaces + `systemd-run --user` cgroups v2 + kernel x86_64 seccomp BPF; Appendix A Docker execution (`scripts/run_sandbox.sh` and `SandboxManager._docker_cmd`) activates automatically once Docker daemon is enabled and `devex-sandbox:latest` is built.",
        "- `hyperfine` and `perf` are not installed on this host, so 50-run timings were recorded with Python `time.perf_counter()`.",
        "- A bug in the IDE/backend manager itself or in the Linux kernel namespaces/seccomp implementation could still weaken isolation.",
    ])

    md_out = os.path.join(RESULTS_DIR, "final_evaluation_report.md")
    with open(md_out, "w", encoding="utf-8") as f:
        f.write("\n".join(md) + "\n")

    print(f"SECURITY: {sec['passed']}/{sec['total']}")
    print(f"LATENCY_PY: mean={lat_py['total_ms']['mean']}ms target_met={lat_py['target_met']}")
    print(f"LATENCY_JS: mean={lat_js['total_ms']['mean']}ms target_met={lat_js['target_met']}")
    print(f"STORAGE: {stor['reduction_percent']}% target_met={stor['target_met']}")
    print(f"BYPASS: {sum(1 for b in bypass if b['passed'])}/{len(bypass)}")
    assert sec["all_passed"]
    assert lat_py["target_met"] and lat_js["target_met"]
    assert stor["target_met"]
    assert all(b["passed"] for b in bypass)


if __name__ == "__main__":
    asyncio.run(main())
