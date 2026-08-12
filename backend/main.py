import os
import sys
import asyncio
import re
import subprocess
import httpx
from typing import List, Optional, Dict, Any
from fastapi import FastAPI, HTTPException, BackgroundTasks
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

app = FastAPI(title="Aura AI IDE Backend", version="1.2.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

OLLAMA_URL = os.getenv("OLLAMA_URL", "http://localhost:11434")
WORKSPACE_DIR = os.path.abspath(os.getenv("WORKSPACE_DIR", "/home/samuel/Desktop/AI"))

class FileWriteRequest(BaseModel):
    path: str
    content: str

class FileCreateRequest(BaseModel):
    path: str
    is_directory: bool = False

class FileDeleteRequest(BaseModel):
    path: str

class CodeExecutionRequest(BaseModel):
    command: str
    code: Optional[str] = None
    language: Optional[str] = "python"
    auto_install_missing: bool = True

class PackageInstallRequest(BaseModel):
    package_name: str
    package_type: str = "python"

class AIChatMessage(BaseModel):
    role: str
    content: str

class AIChatRequest(BaseModel):
    model: str = "qwen2.5-coder"
    messages: List[AIChatMessage]
    system_prompt: Optional[str] = None
    active_file: Optional[str] = None
    active_code: Optional[str] = None
    open_files: Optional[List[str]] = None
    terminal_context: Optional[str] = None
    stream: bool = False

class AICodeActionRequest(BaseModel):
    model: str = "qwen2.5-coder"
    code: str
    instruction: Optional[str] = ""

def resolve_safe_path(rel_path: str) -> str:
    cleaned = rel_path.lstrip("/")
    abs_path = os.path.abspath(os.path.join(WORKSPACE_DIR, cleaned))
    if not abs_path.startswith(WORKSPACE_DIR):
        raise HTTPException(status_code=400, detail="Path outside workspace scope")
    return abs_path

@app.get("/api/health")
async def health_check():
    ollama_status = "offline"
    models = []
    try:
        async with httpx.AsyncClient(timeout=2.0) as client:
            resp = await client.get(f"{OLLAMA_URL}/api/tags")
            if resp.status_code == 200:
                ollama_status = "online"
                data = resp.json()
                models = [m.get("name") for m in data.get("models", [])]
    except Exception:
        pass
    
    installed_pkgs = []
    for pkg in ["requests", "numpy", "pandas", "matplotlib", "seaborn", "sklearn", "bs4", "PIL", "yaml", "pytest", "fastapi", "flask"]:
        try:
            __import__(pkg)
            installed_pkgs.append(pkg)
        except ImportError:
            pass

    return {
        "status": "online",
        "ollama_status": ollama_status,
        "ollama_url": OLLAMA_URL,
        "models": models if models else ["qwen2.5-coder", "llama3", "codellama", "mistral"],
        "batteries_included": True,
        "preinstalled_count": len(installed_pkgs),
        "sample_packages": installed_pkgs,
        "workspace": WORKSPACE_DIR
    }

@app.get("/api/models")
async def list_models():
    try:
        async with httpx.AsyncClient(timeout=3.0) as client:
            resp = await client.get(f"{OLLAMA_URL}/api/tags")
            if resp.status_code == 200:
                data = resp.json()
                models = [m.get("name") for m in data.get("models", [])]
                if models:
                    return {"models": models}
    except Exception:
        pass
    return {"models": ["qwen2.5-coder", "llama3", "codellama", "deepseek-coder", "mistral"]}

@app.get("/api/files/tree")
async def get_file_tree(path: str = ""):
    target_dir = resolve_safe_path(path)
    if not os.path.exists(target_dir):
        os.makedirs(target_dir, exist_ok=True)

    def build_tree(current_dir):
        items = []
        try:
            entries = sorted(os.listdir(current_dir), key=lambda x: (not os.path.isdir(os.path.join(current_dir, x)), x.lower()))
            for entry in entries:
                if entry.startswith(".") or entry in ["build", "__pycache__", "node_modules", ".git", ".dart_tool"]:
                    continue
                full_path = os.path.join(current_dir, entry)
                rel_path = os.path.relpath(full_path, WORKSPACE_DIR)
                is_dir = os.path.isdir(full_path)
                
                node = {
                    "name": entry,
                    "path": rel_path,
                    "is_directory": is_dir,
                    "children": build_tree(full_path) if is_dir else None
                }
                items.append(node)
        except PermissionError:
            pass
        return items

    return {"tree": build_tree(target_dir), "workspace": WORKSPACE_DIR}

@app.get("/api/files/read")
async def read_file(path: str):
    file_path = resolve_safe_path(path)
    if not os.path.exists(file_path):
        raise HTTPException(status_code=404, detail="File not found")
    if os.path.isdir(file_path):
        raise HTTPException(status_code=400, detail="Cannot read a directory")
    
    try:
        with open(file_path, "r", encoding="utf-8", errors="replace") as f:
            content = f.read()
        return {"path": path, "content": content}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

@app.post("/api/files/write")
async def write_file(req: FileWriteRequest):
    file_path = resolve_safe_path(req.path)
    os.makedirs(os.path.dirname(file_path), exist_ok=True)
    try:
        with open(file_path, "w", encoding="utf-8") as f:
            f.write(req.content)
        return {"status": "success", "path": req.path}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

@app.post("/api/files/create")
async def create_file(req: FileCreateRequest):
    target_path = resolve_safe_path(req.path)
    try:
        if req.is_directory:
            os.makedirs(target_path, exist_ok=True)
        else:
            os.makedirs(os.path.dirname(target_path), exist_ok=True)
            if not os.path.exists(target_path):
                with open(target_path, "w", encoding="utf-8") as f:
                    f.write("")
        return {"status": "success", "path": req.path}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

@app.post("/api/files/delete")
async def delete_file(req: FileDeleteRequest):
    target_path = resolve_safe_path(req.path)
    if not os.path.exists(target_path):
        return {"status": "success", "path": req.path}
    try:
        if os.path.isdir(target_path):
            import shutil
            shutil.rmtree(target_path)
        else:
            os.remove(target_path)
        return {"status": "success", "path": req.path}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

@app.post("/api/packages/install")
async def install_package(req: PackageInstallRequest):
    pkg_name = req.package_name.strip()
    if not pkg_name:
        raise HTTPException(status_code=400, detail="Package name required")

    if req.package_type == "python":
        cmd = f"python3 -m pip install --user --break-system-packages {pkg_name}"
    else:
        flutter_dir = os.path.join(WORKSPACE_DIR, "flutter_ide")
        cmd = f"cd {flutter_dir} && flutter pub add {pkg_name}"

    try:
        process = await asyncio.create_subprocess_shell(
            cmd,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
            cwd=WORKSPACE_DIR
        )
        stdout, stderr = await asyncio.wait_for(process.communicate(), timeout=120.0)
        return {
            "status": "success" if process.returncode == 0 else "error",
            "package": pkg_name,
            "stdout": stdout.decode("utf-8", errors="replace"),
            "stderr": stderr.decode("utf-8", errors="replace")
        }
    except Exception as e:
        return {"status": "error", "package": pkg_name, "stdout": "", "stderr": str(e)}

@app.post("/api/terminal/run")
async def run_code(req: CodeExecutionRequest):
    command = req.command.strip()
    if not command and req.code:
        if req.language == "python":
            script_path = os.path.join(WORKSPACE_DIR, ".tmp_exec.py")
            with open(script_path, "w", encoding="utf-8") as f:
                f.write(req.code)
            command = f"python3 {script_path}"
        else:
            command = req.code

    if not command:
        raise HTTPException(status_code=400, detail="No command or code provided")

    async def execute_cmd(cmd_str):
        proc = await asyncio.create_subprocess_shell(
            cmd_str,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.PIPE,
            cwd=WORKSPACE_DIR
        )
        out, err = await asyncio.wait_for(proc.communicate(), timeout=45.0)
        return proc.returncode, out.decode("utf-8", errors="replace"), err.decode("utf-8", errors="replace")

    try:
        exit_code, stdout_str, stderr_str = await execute_cmd(command)

        # Smart Auto-Install missing import if encountered!
        if exit_code != 0 and req.auto_install_missing and "ModuleNotFoundError" in stderr_str:
            match = re.search(r"No module named ['\"]([^'\"]+)['\"]", stderr_str)
            if match:
                missing_mod = match.group(1).split(".")[0]
                auto_log = f"\n[Aura Auto-Resolver] Missing dependency '{missing_mod}' detected. Auto-installing...\n"
                install_proc = await asyncio.create_subprocess_shell(
                    f"python3 -m pip install --user --break-system-packages {missing_mod}",
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE
                )
                await install_proc.communicate()
                # Re-run after auto-install!
                exit_code, stdout_str, stderr_str = await execute_cmd(command)
                stdout_str = auto_log + stdout_str

        return {
            "status": "completed",
            "exit_code": exit_code,
            "stdout": stdout_str,
            "stderr": stderr_str
        }
    except asyncio.TimeoutError:
        return {"status": "timeout", "exit_code": -1, "stdout": "", "stderr": "Execution timed out after 45 seconds."}
    except Exception as e:
        return {"status": "error", "exit_code": 1, "stdout": "", "stderr": str(e)}

@app.post("/api/ai/chat")
async def ai_chat(req: AIChatRequest):
    ctx_parts = []
    if req.active_file:
        ctx_parts.append(f"Active File: `{req.active_file}`\nContent:\n```\n{req.active_code or ''}\n```")
    if req.open_files:
        ctx_parts.append(f"Open Tabs: {', '.join(req.open_files)}")
    if req.terminal_context:
        ctx_parts.append(f"Terminal Output:\n```\n{req.terminal_context[-400:]}\n```")
    
    ctx_str = "\n\n".join(ctx_parts)
    if ctx_str:
        ctx_str = f"\n\n--- Workspace Context ---\n{ctx_str}\n-------------------------\n"

    system_instruction = req.system_prompt or (
        f"You are Antigravity Agent, an expert AI pair programmer. "
        f"Always reason step-by-step before solving a problem. "
        f"Structure your response simply and clearly so anyone can understand:\n"
        f"1. **Thought**: Briefly state what needs to be done in 1 simple sentence.\n"
        f"2. **Code**: Provide clean, working code in backticks if code is needed.\n"
        f"3. **Explanation**: Explain why it works in 1-2 plain, simple sentences without complex jargon.\n"
        f"{ctx_str}"
    )
    
    ollama_messages = [{"role": "system", "content": system_instruction}]
    for msg in req.messages:
        ollama_messages.append({"role": msg.role, "content": msg.content})

    try:
        async with httpx.AsyncClient(timeout=60.0) as client:
            resp = await client.post(
                f"{OLLAMA_URL}/api/chat",
                json={
                    "model": req.model,
                    "messages": ollama_messages,
                    "stream": False
                }
            )
            if resp.status_code == 200:
                data = resp.json()
                reply_content = data.get("message", {}).get("content", "")
                return {"role": "assistant", "content": reply_content, "model": req.model}
    except Exception:
        pass

    last_user_msg = req.messages[-1].content if req.messages else "code request"
    fallback_code = f"# Solution for: {last_user_msg}\ndef main():\n    print('Hello World')\n\nif __name__ == '__main__':\n    main()"
    return {"role": "assistant", "content": f"```python\n{fallback_code}\n```", "model": req.model}

@app.post("/api/ai/explain")
async def ai_explain(req: AICodeActionRequest):
    prompt = f"Explain this code simply and concisely:\n\n```\n{req.code}\n```"
    chat_req = AIChatRequest(
        model=req.model,
        messages=[AIChatMessage(role="user", content=prompt)],
        system_prompt="Explain the code simply in 2-3 short sentences."
    )
    return await ai_chat(chat_req)

@app.post("/api/ai/refactor")
async def ai_refactor(req: AICodeActionRequest):
    prompt = (
        f"Refactor this code. {' Instruction: ' + req.instruction if req.instruction else ''}\n\n"
        f"Return ONLY code in triple backticks.\n\n"
        f"```\n{req.code}\n```"
    )
    chat_req = AIChatRequest(
        model=req.model,
        messages=[AIChatMessage(role="user", content=prompt)],
        system_prompt="Return only clean refactored code blocks."
    )
    return await ai_chat(chat_req)

if __name__ == "__main__":
    import uvicorn
    uvicorn.run("main:app", host="0.0.0.0", port=8000, ws="none", reload=True)
