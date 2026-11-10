#!/usr/bin/env bash
set -e

export PATH="$HOME/.local/bin:$HOME/.local/usr/bin:$HOME/development/flutter/bin:$PATH"

echo "=========================================="
echo "       🚀 Starting Aura AI IDE           "
echo "=========================================="

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"

# 1. Start Ollama in background if not already running
if ! pgrep -x "ollama" > /dev/null; then
    echo "[1/3] Starting local Ollama server in background..."
    ollama serve > /tmp/ollama.log 2>&1 &
    sleep 2
else
    echo "[1/3] Ollama server is already running."
fi

# 2. Start Python FastAPI Backend
PYTHON_EXEC="python3"
if [ -f "$PROJECT_ROOT/backend/venv/bin/python3" ]; then
    PYTHON_EXEC="$PROJECT_ROOT/backend/venv/bin/python3"
fi

echo "[2/3] Starting Python FastAPI Backend on http://localhost:8000 using $PYTHON_EXEC..."
$PYTHON_EXEC "$PROJECT_ROOT/backend/main.py" > /tmp/aura_backend.log 2>&1 &
BACKEND_PID=$!
sleep 2

# 3. Launch Flutter IDE Desktop App
if ! command -v flutter >/dev/null 2>&1; then
    echo "⚠️ Flutter is not found in PATH or at ~/development/flutter/bin."
    echo "Please ensure Flutter SDK is installed to run the desktop app."
    kill $BACKEND_PID 2>/dev/null || true
    exit 1
fi

echo "[3/3] Launching Flutter IDE Desktop App..."
cd "$PROJECT_ROOT/flutter_ide"
flutter run -d linux

kill $BACKEND_PID 2>/dev/null || true
