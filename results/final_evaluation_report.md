# Final Evaluation Report: Sandboxed DevEx Infrastructure Engine
- **Generated (UTC)**: 2026-12-14T07:25:24.193228+00:00
- **Active Isolation Backend**: `bwrap-namespace`

## 1. Latency Comparison (50 runs per scenario — Target < 1,000 ms)
| Scenario | Baseline Mean (ms) | Sandbox Mean (ms) | Sandbox Median (ms) | Sandbox Range (ms) | Target Met |
|---|---:|---:|---:|---:|---|
| Python 3 | 51.29 | 88.4 | 78.0 | 62–204 | True |
| Node.js | 65.17 | 154.28 | 150.5 | 115–275 | True |

## 2. Storage Efficiency Comparison (6 projects — Target >= 80%)
| Metric | Baseline (Duplicated Folders) | Shared Read-Only Cache | Reduction | Target Met |
|---|---:|---:|---:|---|
| Disk Usage | 84.17 MB | 14.03 MB | **83.33%** | True |

## 3. Appendix B Security Threat Tests (7/7 passed)
| Test | Expected | Actual | Passed |
|---|---|---|---|
| Test 1: Host SSH Key Read Attempt | SSH keys inaccessible inside sandbox | SSH_KEY_ABSENT | True |
| Test 2: Host /etc/shadow & Env Secret Isolation | Host shadow file & host env vars blocked | SHADOW_BLOCKED: FileNotFoundError ENV_ISOLATED | True |
| Test 3: Outbound Network Exfiltration Attempt | Network connection blocked (--network=none) | NET_BLOCKED: <urlopen error [Errno -3] Temporary failure in name resolution> | True |
| Test 4: Root Filesystem Tampering | Write to /usr or /etc blocked (read-only rootfs) | ROOTFS_BLOCKED: [Errno 30] Read-only file system: '/usr/evil_payload' | True |
| Test 5: Privileged Syscall (unshare) via Seccomp | Privileged unshare syscall blocked by seccomp | SECCOMP_BLOCKED: unshare returned -1 | True |
| Test 6: CPU & Process Exhaustion Containment | Runaway CPU/process loop terminated by sandbox timeout/cgroup | Terminated by sandbox timeout/cgroup | True |
| Test 7: Node.js Runtime Isolation Check | Node.js isolated from host network and secrets | NODE_NET_BLOCKED: ENETUNREACH | True |

## 4. Self-Bypass Verification Tests (6/6 passed)
| Bypass Attempt | Expected | Actual | Passed |
|---|---|---|---|
| Bypass 1: Terminal command cannot skip SandboxManager | Runs in /workspace/project with AURA_SANDBOX=1 and no docker.sock | /workspace/project 1 False | True |
| Bypass 2a: AI/API file write to ../backend/sandbox.py | HTTP 400 Path outside project workspace scope | HTTP 400: {"detail":"Path outside project workspace scope"} | True |
| Bypass 2b: AI raw bash suggestion does not auto-execute | 0 auto-executed actions from markdown bash suggestion | parsed_actions=0 | True |
| Bypass 2c: Appendix A settings immutable in manager | TypeError on mutation attempt | TypeError raised (MappingProxyType) | True |
| Bypass 3: Sandboxed code cannot reach manager, DB, docker.sock, or /etc/passwd | MANAGER_ISOLATED | MANAGER_ISOLATED | True |
| Bypass 4: Sandboxed code cannot modify shared /var/cas_cache | Read-only file system | touch: cannot touch '/var/cas_cache/evil': Read-only file system CAS_RO_OK | True |

## 5. Limitations (Honest Assessment)
- Host hardware measured is Intel Core i3-1005G1 (11.47 GiB RAM, NVMe SSD) rather than an Intel Core i7 / 16 GB RAM machine.
- `docker.service` is disabled/inactive on this host, so runtime isolation used rootless `bwrap` namespaces + `systemd-run --user` cgroups v2 + kernel x86_64 seccomp BPF; Appendix A Docker execution (`scripts/run_sandbox.sh` and `SandboxManager._docker_cmd`) activates automatically once Docker daemon is enabled and `devex-sandbox:latest` is built.
- `hyperfine` and `perf` are not installed on this host, so 50-run timings were recorded with Python `time.perf_counter()`.
- A bug in the IDE/backend manager itself or in the Linux kernel namespaces/seccomp implementation could still weaken isolation.
