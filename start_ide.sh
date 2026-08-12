#!/usr/bin/env bash
set -e

export PATH="$HOME/.local/bin:$HOME/.local/usr/bin:$HOME/development/flutter/bin:$PATH"

echo "=========================================="
echo "       🚀 Starting Aura AI IDE           "
echo "=========================================="

# 1. Start Ollama in background if not already running
if ! pgrep -x "ollama" > /dev/null; then
    echo "[1/3] Starting local Ollama server in background..."
    ollama serve > /tmp/ollama.log 2>&1 &
    sleep 2
else
    echo "[1/3] Ollama server is already running."
fi

# 2. Start Python FastAPI Backend
echo "[2/3] Starting Python FastAPI Backend on http://localhost:8000..."
python3 /home/samuel/Desktop/AI/backend/main.py > /tmp/aura_backend.log 2>&1 &
BACKEND_PID=$!
sleep 2

# 3. Launch Flutter IDE Desktop App
echo "[3/3] Launching Flutter IDE Desktop App..."
cd /home/samuel/Desktop/AI/flutter_ide
flutter run -d linux

kill $BACKEND_PID 2>/dev/null || true
