# Sandboxed DevEx Project Workspace

Welcome to your isolated project workspace (`/workspace/project` inside the sandbox).

Only this `workspace/` folder is mounted read-write inside the sandbox container.
Host secrets, `~/.ssh`, host environment variables, and the IDE manager engine are inaccessible from sandboxed code.

## Sample Test Projects
- `projects/python_app/app.py` — Standalone Python test project
- `projects/node_app/index.js` — Standalone Node.js test project
- `projects/multi_pkg_app/app.py` — Multi-package Python project (`requests`, `pydantic`, `click`)
- `projects/data_service/app.py` — Shared-cache Python service
- `projects/cli_tool/app.py` — Shared-cache Python CLI
- `projects/node_worker/index.js` — Shared-cache Node.js worker
