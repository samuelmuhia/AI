#!/usr/bin/env bash
# Step 2: Standalone Sandbox Launch Script (Appendix A settings)
# Usage: ./scripts/run_sandbox.sh [project_dir] [cache_dir] -- <command...>
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
PROJECT_DIR="${1:-$ROOT_DIR/workspace}"
CACHE_DIR="${2:-$ROOT_DIR/.cas_cache}"
SECCOMP_FILE="$ROOT_DIR/backend/security/seccomp-sandbox.json"
IMAGE_NAME="${DEVEX_SANDBOX_IMAGE:-devex-sandbox:latest}"

if [ "$#" -ge 3 ]; then
    shift 2
    if [ "${1:-}" = "--" ]; then shift; fi
    CMD_STR="$*"
else
    CMD_STR="python3 --version && node --version"
fi

mkdir -p "$PROJECT_DIR" "$CACHE_DIR/python/site-packages" "$CACHE_DIR/node/node_modules"

if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1 && docker image inspect "$IMAGE_NAME" >/dev/null 2>&1; then
    exec docker run --rm \
        --network none \
        --read-only \
        --tmpfs /tmp:rw,noexec,nosuid,nodev,size=64m \
        --security-opt=no-new-privileges:true \
        --security-opt=seccomp="$SECCOMP_FILE" \
        --cap-drop=ALL \
        --cpus 1.5 \
        --memory 512m \
        --memory-swap 512m \
        --pids-limit 64 \
        -v "$PROJECT_DIR:/workspace/project:rw" \
        -v "$CACHE_DIR:/var/cas_cache:ro" \
        -w /workspace/project \
        -e PATH=/usr/local/bin:/usr/bin:/bin \
        -e HOME=/tmp \
        -e TMPDIR=/tmp \
        -e PYTHONDONTWRITEBYTECODE=1 \
        -e PYTHONPATH=/var/cas_cache/python/site-packages \
        -e NODE_PATH=/var/cas_cache/node/node_modules \
        -e AURA_SANDBOX=1 \
        "$IMAGE_NAME" \
        /bin/sh -c "$CMD_STR"
else
    # Rootless Linux namespace + cgroups v2 fallback when Docker daemon is inactive
    exec "$ROOT_DIR/backend/venv/bin/python3" -c '
import asyncio, os, sys
sys.path.insert(0, os.path.join(sys.argv[1], "backend"))
from sandbox import SandboxManager
mgr = SandboxManager(sys.argv[1], project_workspace=sys.argv[2], cache_dir=sys.argv[3])
res = asyncio.run(mgr.run_command(sys.argv[4]))
if res.get("stdout"): sys.stdout.write(res["stdout"])
if res.get("stderr"): sys.stderr.write(res["stderr"])
sys.exit(res.get("exit_code", 0))
' "$ROOT_DIR" "$PROJECT_DIR" "$CACHE_DIR" "$CMD_STR"
fi
