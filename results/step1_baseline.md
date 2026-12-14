# Step 1: Baseline Measurements (No Sandbox)
- **Date (UTC)**: 2026-12-14T07:18:17.106557+00:00
- **OS**: Linux 7.2.11-1-cachyos-deckify (x86_64)
- **CPU**: Intel(R) Core(TM) i3-1005G1 CPU @ 1.20GHz (4 cores)
- **RAM**: 11.47 GiB
- **Python**: Python 3.14.10 | **Node.js**: v22.14.0 | **Docker**: Docker version 29.10.1, build c48360f51c

## Host Start-Up Latency (50 runs)
| Runtime | Mean (ms) | Median (ms) | Min (ms) | Max (ms) |
|---|---:|---:|---:|---:|
| Python (native) | 51.29 | 41.5 | 35.96 | 114.95 |
| Node.js (native) | 65.17 | 63.72 | 60.09 | 114.73 |

## Per-Project Duplicated Package Storage (6 projects)
- Packages measured: `requests, pydantic, click, ms`
- Per project: **14.03 MB** (Python 14.02 MB + Node.js 0.01 MB)
- Total across 6 projects: **84.17 MB**

## Appendix B Attacks (No Sandbox)
- **Read /etc/passwd and SSH keys (no sandbox)**: EXPOSED: /etc/passwd readable=True, ~/.ssh accessible=False (0 entries)
- **Unrestricted process creation (no sandbox)**: EXPOSED: FORK_UNRESTRICTED (no container pids-limit enforced)
- **Outbound network access (no sandbox)**: EXPOSED: DNS/outbound network open=True
