import os
import sys
import json
import asyncio
import re
import httpx
from typing import List, Optional, Dict, Any
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import StreamingResponse
from pydantic import BaseModel

BACKEND_DIR = os.path.dirname(os.path.abspath(__file__))
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

app = FastAPI(title="Sandboxed DevEx Infrastructure Engine", version="2.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

OLLAMA_URL = os.getenv("OLLAMA_URL", "http://localhost:11434")
ENGINE_ROOT = os.path.dirname(BACKEND_DIR)
WORKSPACE_DIR = os.path.abspath(os.getenv("WORKSPACE_DIR", os.path.join(ENGINE_ROOT, "workspace")))

from sandbox import SandboxManager
from benchmarks import run_security_suite, run_latency_benchmark, run_storage_benchmark

sandbox_mgr = SandboxManager(ENGINE_ROOT, project_workspace=WORKSPACE_DIR)

DEFAULT_CONTEXT_LENGTH = int(os.getenv("AUTOCOMPLETE_CONTEXT_LENGTH", os.getenv("OLLAMA_CONTEXT_LENGTH", "4096")))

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

class GitCommitRequest(BaseModel):
    message: str
    files: Optional[List[str]] = None

class GitPushRequest(BaseModel):
    remote: Optional[str] = "origin"
    branch: Optional[str] = None

class SandboxExecutionRequest(BaseModel):
    code: str
    language: Optional[str] = "python"
    timeout: Optional[float] = 25.0
    stdin: Optional[str] = ""
    file_name: Optional[str] = None

class SandboxInstallRequest(BaseModel):
    package_name: str
    language: Optional[str] = "python"

class BenchmarkLatencyRequest(BaseModel):
    runs: int = 50
    language: str = "python"

class BenchmarkStorageRequest(BaseModel):
    project_count: int = 6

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
    context_length: Optional[int] = None

class CodeAutocompleteRequest(BaseModel):
    prefix: str
    suffix: Optional[str] = ""
    file_path: Optional[str] = None
    model: Optional[str] = "qwen2.5-coder"
    context_length: Optional[int] = None
    max_tokens: Optional[int] = 64

class AICodeActionRequest(BaseModel):
    model: str = "qwen2.5-coder"
    code: str
    instruction: Optional[str] = ""

def resolve_safe_path(rel_path: str) -> str:
    cleaned = rel_path.lstrip("/")
    abs_path = os.path.abspath(os.path.join(WORKSPACE_DIR, cleaned))
    if os.path.commonpath([WORKSPACE_DIR, abs_path]) != WORKSPACE_DIR:
        raise HTTPException(status_code=400, detail="Path outside project workspace scope")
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

    sbx_status = sandbox_mgr.get_status()
    return {
        "status": "online",
        "ollama_status": ollama_status,
        "ollama_url": OLLAMA_URL,
        "models": models if models else ["qwen2.5-coder", "llama3", "codellama", "mistral"],
        "batteries_included": True,
        "preinstalled_count": len(installed_pkgs),
        "sample_packages": installed_pkgs,
        "workspace": WORKSPACE_DIR,
        "sandbox_backend": sbx_status.get("isolation_backend"),
        "cache_dir": sbx_status.get("shared_cache", {}).get("cache_dir"),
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
    return await sandbox_mgr.install_package(pkg_name, language=req.package_type or "python")

@app.post("/api/terminal/run")
async def run_code(req: CodeExecutionRequest):
    """Execute developer commands or code inside an isolated temporary sandbox (FR3, FR9)."""
    command = req.command.strip()
    if req.code and not command:
        res = await sandbox_mgr.run_code(
            code=req.code,
            language=req.language or "python",
            timeout=25.0,
        )
    elif command:
        # When running an active file with unsaved/provided code in python/node, still run inside sandbox
        if req.code and req.language in ("python", "javascript", "node"):
            res = await sandbox_mgr.run_code(
                code=req.code,
                language=req.language,
                timeout=25.0,
            )
        else:
            res = await sandbox_mgr.run_command(command=command, timeout=25.0)
    else:
        raise HTTPException(status_code=400, detail="No command or code provided")

    return {
        "status": "completed" if res.get("status") != "timeout" else "timeout",
        "exit_code": res.get("exit_code", 0),
        "stdout": res.get("stdout", ""),
        "stderr": res.get("stderr", ""),
        "startup_ms": res.get("startup_ms", 0),
        "duration_ms": res.get("duration_ms", 0),
        "backend": res.get("backend", "sandbox"),
        "session_id": res.get("session_id"),
        "blocked_actions": res.get("blocked_actions", []),
    }

# --- Git Integration Endpoints ---

@app.get("/api/git/status")
async def git_status():
    return await execute_agent_tool("git_status", {})

@app.post("/api/git/commit")
async def git_commit(req: GitCommitRequest):
    return await execute_agent_tool("git_commit", {"message": req.message, "files": req.files})

@app.post("/api/git/push")
async def git_push(req: Optional[GitPushRequest] = None):
    remote = req.remote if req else "origin"
    return await execute_agent_tool("git_push", {"remote": remote})

@app.get("/api/git/diff")
async def git_diff():
    return await execute_agent_tool("git_diff", {})

@app.get("/api/git/log")
async def git_log():
    res = await sandbox_mgr.run_command("git log -n 8 --oneline", timeout=10.0)
    return {"status": res.get("status", "success"), "log": res.get("stdout", "")}

# --- Sandbox Environment Endpoints ---

@app.post("/api/sandbox/run")
async def sandbox_run(req: SandboxExecutionRequest):
    return await sandbox_mgr.run_code(
        code=req.code,
        language=req.language or "python",
        timeout=req.timeout or 25.0,
        stdin=req.stdin or "",
        file_name=req.file_name
    )

@app.post("/api/sandbox/reset")
async def sandbox_reset():
    return sandbox_mgr.reset()

@app.get("/api/sandbox/status")
async def sandbox_status():
    return sandbox_mgr.get_status()

@app.post("/api/sandbox/install")
async def sandbox_install(req: SandboxInstallRequest):
    return await sandbox_mgr.install_package(req.package_name, req.language or "python")

@app.get("/api/sandbox/cache")
async def sandbox_cache_info():
    return {
        "cache": sandbox_mgr.cache.get_summary(),
        "entries": sandbox_mgr.store.list_cache_entries(),
    }

@app.get("/api/sandbox/sessions")
async def sandbox_sessions(limit: int = 50):
    return {
        "sessions": sandbox_mgr.store.list_sessions(limit=limit),
        "security_profile": sandbox_mgr.security_profile,
        "project": sandbox_mgr.project,
    }

@app.get("/api/sandbox/tests")
async def sandbox_test_results(limit: int = 100):
    return {"results": sandbox_mgr.store.list_test_results(limit=limit)}

@app.post("/api/sandbox/benchmarks/security")
async def benchmark_security():
    return await run_security_suite(sandbox_mgr)

@app.post("/api/sandbox/benchmarks/latency")
async def benchmark_latency(req: Optional[BenchmarkLatencyRequest] = None):
    runs = req.runs if req else 50
    language = req.language if req else "python"
    return await run_latency_benchmark(sandbox_mgr, runs=runs, language=language)

@app.post("/api/sandbox/benchmarks/storage")
async def benchmark_storage(req: Optional[BenchmarkStorageRequest] = None):
    project_count = req.project_count if req else 6
    return run_storage_benchmark(sandbox_mgr, project_count=project_count)

@app.get("/api/sandbox/preview/{file_path:path}")
async def sandbox_preview(file_path: str = "index.html"):
    safe_path = os.path.abspath(os.path.join(sandbox_mgr.web_dir, file_path.lstrip("/")))
    if not safe_path.startswith(sandbox_mgr.web_dir) or not os.path.exists(safe_path):
        safe_path = os.path.join(sandbox_mgr.web_dir, "index.html")
    from fastapi.responses import FileResponse
    return FileResponse(safe_path)

# --- Full IDE Autonomous Agent Engine ---

async def execute_agent_tool(tool: str, args: Dict[str, Any]) -> Dict[str, Any]:
    tool = tool.strip().lower()
    try:
        if tool in ["create_file", "write_file", "modify_file"]:
            path = args.get("path") or args.get("file") or args.get("filepath")
            if not path:
                return {"status": "error", "error": "Path required for create_file"}
            content = args.get("content", "")
            target_path = resolve_safe_path(path)
            os.makedirs(os.path.dirname(target_path), exist_ok=True)
            with open(target_path, "w", encoding="utf-8") as f:
                f.write(content)
            return {"status": "success", "tool": tool, "path": path, "size": len(content), "message": f"Successfully written {path}"}

        elif tool == "read_file":
            path = args.get("path") or args.get("file")
            if not path:
                return {"status": "error", "error": "Path required for read_file"}
            target_path = resolve_safe_path(path)
            if not os.path.exists(target_path):
                return {"status": "error", "error": f"File '{path}' does not exist"}
            with open(target_path, "r", encoding="utf-8", errors="replace") as f:
                content = f.read()
            return {"status": "success", "tool": "read_file", "path": path, "content": content}

        elif tool in ["create_folder", "create_dir", "mkdir"]:
            path = args.get("path") or args.get("folder")
            if not path:
                return {"status": "error", "error": "Path required for create_folder"}
            target_path = resolve_safe_path(path)
            os.makedirs(target_path, exist_ok=True)
            return {"status": "success", "tool": "create_folder", "path": path, "message": f"Directory '{path}' created"}

        elif tool in ["delete_file", "remove_file", "rm"]:
            path = args.get("path") or args.get("file")
            if not path:
                return {"status": "error", "error": "Path required for delete_file"}
            target_path = resolve_safe_path(path)
            if os.path.exists(target_path):
                if os.path.isdir(target_path):
                    import shutil
                    shutil.rmtree(target_path)
                else:
                    os.remove(target_path)
            return {"status": "success", "tool": "delete_file", "path": path, "message": f"Deleted '{path}'"}

        elif tool in ["list_dir", "list_files", "ls"]:
            path = args.get("path", "")
            target_path = resolve_safe_path(path)
            if not os.path.exists(target_path):
                return {"status": "error", "error": f"Directory '{path}' does not exist"}
            entries = []
            for item in sorted(os.listdir(target_path)):
                if not item.startswith("."):
                    full = os.path.join(target_path, item)
                    entries.append({"name": item, "is_dir": os.path.isdir(full)})
            return {"status": "success", "tool": "list_dir", "path": path, "entries": entries}

        elif tool in ["install_package", "install"]:
            pkg_name = args.get("package_name") or args.get("package") or args.get("name")
            pkg_type = args.get("package_type") or args.get("language") or "python"
            if not pkg_name:
                return {"status": "error", "error": "Package name required"}
            res = await sandbox_mgr.install_package(pkg_name, language=pkg_type)
            res["tool"] = "install_package"
            return res

        elif tool in ["run_command", "terminal", "execute", "shell", "bash"]:
            cmd = args.get("command") or args.get("cmd")
            if not cmd:
                return {"status": "error", "error": "Command required for run_command"}
            # FR3: Every command issued by an AI agent runs inside the temporary sandbox container
            res = await sandbox_mgr.run_command(cmd, timeout=25.0)
            res["tool"] = "run_command"
            res["command"] = cmd
            return res

        elif tool == "git_status":
            res = await sandbox_mgr.run_command("git status --short && git branch --show-current", timeout=10.0)
            return {
                "status": "success" if res.get("exit_code") == 0 else "error",
                "tool": "git_status",
                "output": res.get("stdout", "") + res.get("stderr", ""),
            }

        elif tool in ["git_commit", "commit"]:
            import shlex
            message = str(args.get("message") or args.get("msg") or "Update from AI Agent")
            files = args.get("files")
            add_target = " ".join(shlex.quote(str(f)) for f in files) if files else "."
            res = await sandbox_mgr.run_command(
                f"git add {add_target} && git commit -m {shlex.quote(message)}",
                timeout=15.0,
            )
            return {
                "status": "success" if res.get("exit_code") == 0 else "error",
                "tool": "git_commit",
                "message": message,
                "output": res.get("stdout", ""),
                "stderr": res.get("stderr", ""),
                "exit_code": res.get("exit_code", 1),
            }

        elif tool in ["git_push", "push"]:
            return {
                "status": "error",
                "tool": "git_push",
                "output": "",
                "stderr": "git_push blocked: network access is disabled inside the sandbox (--network=none).",
                "exit_code": 1,
                "blocked_actions": ["Outbound network access blocked (--network=none)"],
            }

        elif tool in ["git_diff", "diff"]:
            res = await sandbox_mgr.run_command("git diff", timeout=10.0)
            return {
                "status": "success" if res.get("exit_code") == 0 else "error",
                "tool": "git_diff",
                "output": (res.get("stdout", "") + res.get("stderr", ""))[:4000],
            }
        elif tool in ["run_sandbox", "sandbox"]:
            code = args.get("code") or ""
            lang = args.get("language") or "python"
            timeout = float(args.get("timeout", 25.0))
            return await sandbox_mgr.run_code(code=code, language=lang, timeout=timeout)

        elif tool in ["reset_sandbox"]:
            return sandbox_mgr.reset()

        else:
            return {"status": "error", "error": f"Unknown tool: '{tool}'"}

    except Exception as e:
        return {"status": "error", "tool": tool, "error": str(e)}

def parse_tool_actions(text: str) -> List[Dict[str, Any]]:
    # Step 5: AI output is text suggestions by default; only explicit tool blocks
    # are dispatched, and every command executes strictly through SandboxManager.
    actions = []

    action_block_regex = re.compile(r'```(?:action|tool|json)?\s*\n?(\{[\s\S]*?"tool"\s*:\s*"[^"]+"[\s\S]*?\})\s*```', re.IGNORECASE)
    for match in action_block_regex.finditer(text):
        try:
            parsed = json.loads(match.group(1))
            if isinstance(parsed, dict) and "tool" in parsed:
                actions.append(parsed)
        except Exception:
            pass

    if not actions:
        raw_json_regex = re.compile(r'(\{\s*"tool"\s*:\s*"[^"]+"[\s\S]*?\})')
        for match in raw_json_regex.finditer(text):
            try:
                parsed = json.loads(match.group(1))
                if isinstance(parsed, dict) and "tool" in parsed:
                    actions.append(parsed)
            except Exception:
                pass

    return actions

def build_ollama_messages(req: AIChatRequest):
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
        f"You are Aura AI, a local coding assistant integrated into the Sandboxed DevEx IDE.\n"
        f"Your output is text suggestions by default; any command or code execution is routed strictly through the SandboxManager with fixed Appendix A isolation settings.\n"
        f"You only have access to files inside the project workspace and cannot access host files, SSH keys, or sandbox manager configuration.\n\n"
        f"Available Tools (use ```action {{\"tool\": \"<name>\", \"args\": {{...}}}} ``` only when explicitly asked to act):\n"
        f"1. `create_file`: Create a new file in the project workspace. Args: {{\"path\": \"relative/path\", \"content\": \"file code\"}}\n"
        f"2. `modify_file`: Edit a file in the project workspace. Args: {{\"path\": \"relative/path\", \"content\": \"updated code\"}}\n"
        f"3. `read_file`: Read a workspace file. Args: {{\"path\": \"relative/path\"}}\n"
        f"4. `list_dir`: List workspace directory. Args: {{\"path\": \"relative/folder\"}}\n"
        f"5. `run_sandbox`: Execute code inside a temporary isolated sandbox container (python, javascript, html, shell). Args: {{\"code\": \"code\", \"language\": \"python\"|\"javascript\"|\"html\"|\"shell\"}}\n"
        f"6. `run_command`: Run a shell command inside the isolated sandbox container. Args: {{\"command\": \"command\"}}\n\n"
        f"Guidelines:\n"
        f"- Prefer returning concise code suggestions in ```<lang> ... ``` blocks or shell suggestions in ```bash ... ``` blocks for the developer to review and run.\n"
        f"- Never attempt to disable network, seccomp, read-only rootfs, or cgroup limits.\n"
        f"{ctx_str}"
    )

    ollama_messages = [{"role": "system", "content": system_instruction}]
    for msg in req.messages:
        ollama_messages.append({"role": msg.role, "content": msg.content})
    return ollama_messages

@app.post("/api/ai/chat/stream")
async def ai_chat_stream(req: AIChatRequest):
    ollama_messages = build_ollama_messages(req)
    num_ctx = req.context_length or DEFAULT_CONTEXT_LENGTH

    async def event_generator():
        curr_messages = list(ollama_messages)
        max_steps = 4

        for step in range(max_steps):
            full_reply = ""
            try:
                async with httpx.AsyncClient(timeout=180.0) as client:
                    async with client.stream(
                        "POST",
                        f"{OLLAMA_URL}/api/chat",
                        json={
                            "model": req.model,
                            "messages": curr_messages,
                            "stream": True,
                            "options": {"num_ctx": num_ctx}
                        }
                    ) as resp:
                        if resp.status_code != 200:
                            error_body = await resp.aread()
                            err_msg = error_body.decode("utf-8", errors="ignore")
                            yield f"data: {json.dumps({'error': f'Ollama error ({resp.status_code}): {err_msg}', 'done': True})}\n\n"
                            return

                        async for line in resp.aiter_lines():
                            if not line:
                                continue
                            try:
                                data = json.loads(line)
                                chunk = data.get("message", {}).get("content", "")
                                if chunk:
                                    full_reply += chunk
                                    yield f"data: {json.dumps({'type': 'chunk', 'chunk': chunk, 'done': False})}\n\n"
                                if data.get("done", False):
                                    break
                            except Exception:
                                continue
            except Exception as e:
                yield f"data: {json.dumps({'error': f'Failed to connect to Ollama at {OLLAMA_URL}: {str(e)}', 'done': True})}\n\n"
                return

            # Parse any tool actions emitted in full_reply
            actions = parse_tool_actions(full_reply)
            if not actions:
                yield f"data: {json.dumps({'type': 'done', 'done': True})}\n\n"
                break

            curr_messages.append({"role": "assistant", "content": full_reply})
            tool_results = []

            for act in actions:
                tool_name = act.get("tool", "")
                tool_args = act.get("args", {})

                yield f"data: {json.dumps({'type': 'action_start', 'tool': tool_name, 'args': tool_args, 'done': False})}\n\n"

                result = await execute_agent_tool(tool_name, tool_args)
                tool_results.append({"tool": tool_name, "result": result})

                yield f"data: {json.dumps({'type': 'action_result', 'tool': tool_name, 'args': tool_args, 'status': result.get('status', 'success'), 'result': result, 'done': False})}\n\n"

                log_text = ""
                blocked = result.get("blocked_actions") or []
                if blocked:
                    log_text += "".join([f"[SANDBOX ALERT] {b}\n" for b in blocked])
                if tool_name == "run_command":
                    log_text += f"[Sandbox Terminal ({result.get('backend', 'sandbox')})] $ {tool_args.get('command')}\n{result.get('stdout', '')}{result.get('stderr', '')}\n"
                elif tool_name == "run_sandbox":
                    log_text += f"[Sandbox ({result.get('language', 'python')}, {result.get('duration_ms', 0)}ms)] {result.get('stdout', '')}{result.get('stderr', '')}\n"
                elif tool_name == "git_commit":
                    log_text += f"[Agent Git] {result.get('output', '')}\n"
                elif tool_name == "git_push":
                    log_text += f"[Agent Git Push] {result.get('output', '')}\n"
                elif tool_name == "install_package":
                    log_text += f"[Shared Cache] {result.get('stdout', '')}{result.get('stderr', '')}\n"
                elif tool_name in ["create_file", "modify_file"]:
                    log_text += f"[Agent Files] {result.get('message', '')}\n"

                if log_text:
                    yield f"data: {json.dumps({'type': 'action_log', 'log': log_text, 'done': False})}\n\n"

            if step == max_steps - 1:
                yield f"data: {json.dumps({'type': 'done', 'done': True})}\n\n"
                break

            tool_feedback = "\n".join([f"Tool '{tr['tool']}' result: {json.dumps(tr['result'])}" for tr in tool_results])
            curr_messages.append({
                "role": "user",
                "content": f"[Tool Results]:\n{tool_feedback}\nIf all requested actions are completed, summarize briefly. Otherwise, proceed with the next action."
            })

            yield f"data: {json.dumps({'type': 'chunk', 'chunk': '\n\n', 'done': False})}\n\n"

    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no"
        }
    )

@app.post("/api/ai/chat")
async def ai_chat(req: AIChatRequest):
    if req.stream:
        return await ai_chat_stream(req)

    ollama_messages = build_ollama_messages(req)
    num_ctx = req.context_length or DEFAULT_CONTEXT_LENGTH

    try:
        async with httpx.AsyncClient(timeout=60.0) as client:
            resp = await client.post(
                f"{OLLAMA_URL}/api/chat",
                json={
                    "model": req.model,
                    "messages": ollama_messages,
                    "stream": False,
                    "options": {"num_ctx": num_ctx}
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

@app.post("/api/ai/autocomplete")
async def ai_autocomplete(req: CodeAutocompleteRequest):
    num_ctx = req.context_length or DEFAULT_CONTEXT_LENGTH
    
    char_limit = int(num_ctx * 3.2)
    trimmed_prefix = req.prefix[-char_limit:] if len(req.prefix) > char_limit else req.prefix
    trimmed_suffix = req.suffix[:char_limit // 3] if req.suffix and len(req.suffix) > char_limit // 3 else (req.suffix or "")

    payload = {
        "model": req.model or "qwen2.5-coder",
        "prompt": trimmed_prefix,
        "suffix": trimmed_suffix,
        "stream": False,
        "options": {
            "num_ctx": num_ctx,
            "num_predict": req.max_tokens or 64,
            "temperature": 0.2,
            "stop": ["\n\n", "```", "<|fim_pad|>", "<|endoftext|>", "<|file_sep|>"]
        }
    }

    try:
        async with httpx.AsyncClient(timeout=15.0) as client:
            resp = await client.post(f"{OLLAMA_URL}/api/generate", json=payload)
            if resp.status_code == 200:
                data = resp.json()
                return {
                    "completion": data.get("response", ""),
                    "model": req.model,
                    "context_length": num_ctx
                }
    except Exception as e:
        return {"completion": "", "error": str(e), "context_length": num_ctx}

    return {"completion": "", "context_length": num_ctx}

@app.get("/api/config/context-length")
async def get_context_length():
    return {
        "context_length": DEFAULT_CONTEXT_LENGTH,
        "supported_lengths": [2048, 4096, 8192, 16384, 32768, 65536]
    }

@app.post("/api/config/context-length")
async def set_context_length(payload: Dict[str, Any]):
    global DEFAULT_CONTEXT_LENGTH
    if "context_length" in payload:
        DEFAULT_CONTEXT_LENGTH = int(payload["context_length"])
    return {"status": "updated", "context_length": DEFAULT_CONTEXT_LENGTH}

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
    uvicorn.run(app, host="0.0.0.0", port=8000, ws="none")
