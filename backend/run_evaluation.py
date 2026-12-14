#!/usr/bin/env python3
"""
Automated Evaluation Runner (Section 3.6, FR10, NFR1-NFR3).
Runs:
  1. Security threat suite (Appendix B / Metric C)
  2. Latency benchmark over N runs (Metric A, target < 1000ms)
  3. Shared package cache storage comparison (Metric B, target >= 80% reduction)
"""
import argparse
import asyncio
import json
import os
import sys

BACKEND_DIR = os.path.dirname(os.path.abspath(__file__))
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

from sandbox import SandboxManager
from benchmarks import run_security_suite, run_latency_benchmark, run_storage_benchmark


async def main():
    parser = argparse.ArgumentParser(description="Run DevEx Sandbox Evaluation Suite")
    parser.add_argument("--runs", type=int, default=50, help="Number of latency runs per language (default: 50)")
    parser.add_argument("--projects", type=int, default=6, help="Simulated project count for storage benchmark (default: 6)")
    args = parser.parse_args()

    workspace = os.path.dirname(BACKEND_DIR)
    mgr = SandboxManager(workspace)

    print("=== 1. Sandbox Status ===")
    status = mgr.get_status()
    print(f"Backend: {status['isolation_backend']} | Workspace mount: {status['workspace_mount']} | Cache mount: {status['cache_mount']}")

    print("\n=== 2. Security Threat Tests (Metric C) ===")
    sec = await run_security_suite(mgr)
    for r in sec["results"]:
        mark = "PASS" if r["passed"] else "FAIL"
        print(f"[{mark}] {r['testName']}: {r['actual']}")
    print(f"Security Score: {sec['passed']}/{sec['total']}")

    print(f"\n=== 3. Latency Benchmark ({args.runs} runs, Metric A) ===")
    lat_py = await run_latency_benchmark(mgr, runs=args.runs, language="python")
    print(f"Python: mean={lat_py['total_ms']['mean']}ms, median={lat_py['total_ms']['median']}ms, range={lat_py['total_ms']['min']}-{lat_py['total_ms']['max']}ms (target < 1000ms: {lat_py['target_met']})")
    if status["runtimes"].get("node"):
        lat_js = await run_latency_benchmark(mgr, runs=args.runs, language="javascript")
        print(f"Node.js: mean={lat_js['total_ms']['mean']}ms, median={lat_js['total_ms']['median']}ms, range={lat_js['total_ms']['min']}-{lat_js['total_ms']['max']}ms (target < 1000ms: {lat_js['target_met']})")
    else:
        lat_js = None

    print(f"\n=== 4. Storage Efficiency ({args.projects} projects, Metric B) ===")
    stor = run_storage_benchmark(mgr, project_count=args.projects)
    print(f"Standard: {stor['standard_storage_mb']} MB | Shared Cache: {stor['shared_cache_storage_mb']} MB | Reduction: {stor['reduction_percent']}% (target >= 80%: {stor['target_met']})")

    report = {
        "status": status,
        "security": sec,
        "latency_python": lat_py,
        "latency_node": lat_js,
        "storage": stor,
    }
    report_path = os.path.join(mgr.sandbox_dir, "evaluation_report.json")
    with open(report_path, "w", encoding="utf-8") as f:
        json.dump(report, f, indent=2)
    print(f"\nSaved full evaluation report to {report_path}")


if __name__ == "__main__":
    asyncio.run(main())
