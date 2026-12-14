import json
import os
import sqlite3
import uuid
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional


class DevExStore:
    """
    SQLite persistence for the Sandboxed DevEx Infrastructure Engine (FR10, Section 4.7).

    Implements the entities defined in Figure 8 and Table 11:
      - Project
      - SecurityProfile
      - SandboxSession
      - CacheEntry
      - TestResult
    """

    def __init__(self, db_path: str):
        self.db_path = os.path.abspath(db_path)
        os.makedirs(os.path.dirname(self.db_path), exist_ok=True)
        self._init_db()

    def _connect(self) -> sqlite3.Connection:
        conn = sqlite3.connect(self.db_path)
        conn.row_factory = sqlite3.Row
        return conn

    def _init_db(self) -> None:
        with self._connect() as conn:
            conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS projects (
                    id TEXT PRIMARY KEY,
                    name TEXT NOT NULL,
                    path TEXT NOT NULL UNIQUE,
                    runtime TEXT NOT NULL CHECK (runtime IN ('NODE', 'PYTHON'))
                );

                CREATE TABLE IF NOT EXISTS security_profiles (
                    id TEXT PRIMARY KEY,
                    name TEXT NOT NULL,
                    networkMode TEXT NOT NULL DEFAULT 'none',
                    readOnlyRoot INTEGER NOT NULL DEFAULT 1,
                    seccompFile TEXT NOT NULL,
                    cpuLimit REAL NOT NULL DEFAULT 1.0,
                    memoryLimit TEXT NOT NULL DEFAULT '256m',
                    pidsLimit INTEGER NOT NULL DEFAULT 64,
                    noNewPrivileges INTEGER NOT NULL DEFAULT 1
                );

                CREATE TABLE IF NOT EXISTS sandbox_sessions (
                    id TEXT PRIMARY KEY,
                    projectId TEXT NOT NULL,
                    securityProfileId TEXT NOT NULL,
                    command TEXT NOT NULL,
                    startedAt TEXT NOT NULL,
                    startupMs INTEGER NOT NULL,
                    durationMs INTEGER NOT NULL,
                    exitCode INTEGER NOT NULL,
                    backend TEXT NOT NULL,
                    blockedActions TEXT NOT NULL DEFAULT '[]',
                    FOREIGN KEY (projectId) REFERENCES projects(id),
                    FOREIGN KEY (securityProfileId) REFERENCES security_profiles(id)
                );

                CREATE TABLE IF NOT EXISTS cache_entries (
                    id TEXT PRIMARY KEY,
                    runtime TEXT NOT NULL,
                    package TEXT NOT NULL,
                    version TEXT NOT NULL,
                    sizeBytes INTEGER NOT NULL,
                    updatedAt TEXT NOT NULL,
                    UNIQUE (runtime, package, version)
                );

                CREATE TABLE IF NOT EXISTS test_results (
                    id TEXT PRIMARY KEY,
                    sessionId TEXT,
                    testName TEXT NOT NULL,
                    category TEXT NOT NULL DEFAULT 'security',
                    expected TEXT NOT NULL,
                    actual TEXT NOT NULL,
                    passed INTEGER NOT NULL,
                    metricValue TEXT,
                    createdAt TEXT NOT NULL
                );
                """
            )

    def ensure_default_project(self, name: str, path: str, runtime: str = "PYTHON") -> Dict[str, Any]:
        norm_path = os.path.abspath(path)
        rt = "NODE" if runtime.upper() in ["NODE", "JS", "JAVASCRIPT"] else "PYTHON"
        with self._connect() as conn:
            row = conn.execute("SELECT * FROM projects WHERE path = ?", (norm_path,)).fetchone()
            if row:
                return dict(row)
            pid = str(uuid.uuid4())
            conn.execute(
                "INSERT INTO projects (id, name, path, runtime) VALUES (?, ?, ?, ?)",
                (pid, name, norm_path, rt),
            )
            return {"id": pid, "name": name, "path": norm_path, "runtime": rt}

    def ensure_default_security_profile(
        self,
        seccomp_file: str,
        network_mode: str = "none",
        read_only_root: bool = True,
        cpu_limit: float = 1.0,
        memory_limit: str = "256m",
        pids_limit: int = 64,
        no_new_privileges: bool = True,
    ) -> Dict[str, Any]:
        with self._connect() as conn:
            row = conn.execute(
                "SELECT * FROM security_profiles WHERE name = ?", ("strict-default",)
            ).fetchone()
            if row:
                return dict(row)
            sp_id = str(uuid.uuid4())
            conn.execute(
                """
                INSERT INTO security_profiles
                  (id, name, networkMode, readOnlyRoot, seccompFile, cpuLimit, memoryLimit, pidsLimit, noNewPrivileges)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    sp_id,
                    "strict-default",
                    network_mode,
                    1 if read_only_root else 0,
                    seccomp_file,
                    cpu_limit,
                    memory_limit,
                    pids_limit,
                    1 if no_new_privileges else 0,
                ),
            )
            return {
                "id": sp_id,
                "name": "strict-default",
                "networkMode": network_mode,
                "readOnlyRoot": read_only_root,
                "seccompFile": seccomp_file,
                "cpuLimit": cpu_limit,
                "memoryLimit": memory_limit,
                "pidsLimit": pids_limit,
                "noNewPrivileges": no_new_privileges,
            }

    def get_security_profile(self) -> Optional[Dict[str, Any]]:
        with self._connect() as conn:
            row = conn.execute("SELECT * FROM security_profiles LIMIT 1").fetchone()
            if not row:
                return None
            d = dict(row)
            d["readOnlyRoot"] = bool(d["readOnlyRoot"])
            d["noNewPrivileges"] = bool(d["noNewPrivileges"])
            return d

    def record_session(
        self,
        project_id: str,
        security_profile_id: str,
        command: str,
        startup_ms: int,
        duration_ms: int,
        exit_code: int,
        backend: str,
        blocked_actions: Optional[List[str]] = None,
    ) -> Dict[str, Any]:
        sid = str(uuid.uuid4())
        started_at = datetime.now(timezone.utc).isoformat()
        blocked_json = json.dumps(blocked_actions or [])
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO sandbox_sessions
                  (id, projectId, securityProfileId, command, startedAt, startupMs, durationMs, exitCode, backend, blockedActions)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    sid,
                    project_id,
                    security_profile_id,
                    command[:500],
                    started_at,
                    int(startup_ms),
                    int(duration_ms),
                    int(exit_code),
                    backend,
                    blocked_json,
                ),
            )
        return {
            "id": sid,
            "projectId": project_id,
            "securityProfileId": security_profile_id,
            "command": command[:500],
            "startedAt": started_at,
            "startupMs": int(startup_ms),
            "durationMs": int(duration_ms),
            "exitCode": int(exit_code),
            "backend": backend,
            "blockedActions": blocked_actions or [],
        }

    def list_sessions(self, limit: int = 50) -> List[Dict[str, Any]]:
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT * FROM sandbox_sessions ORDER BY startedAt DESC LIMIT ?", (limit,)
            ).fetchall()
            out = []
            for r in rows:
                d = dict(r)
                try:
                    d["blockedActions"] = json.loads(d.get("blockedActions") or "[]")
                except Exception:
                    d["blockedActions"] = []
                out.append(d)
            return out

    def upsert_cache_entry(self, runtime: str, package: str, version: str, size_bytes: int) -> Dict[str, Any]:
        now = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            row = conn.execute(
                "SELECT id FROM cache_entries WHERE runtime = ? AND package = ? AND version = ?",
                (runtime, package, version),
            ).fetchone()
            if row:
                cid = row["id"]
                conn.execute(
                    "UPDATE cache_entries SET sizeBytes = ?, updatedAt = ? WHERE id = ?",
                    (int(size_bytes), now, cid),
                )
            else:
                cid = str(uuid.uuid4())
                conn.execute(
                    "INSERT INTO cache_entries (id, runtime, package, version, sizeBytes, updatedAt) VALUES (?, ?, ?, ?, ?, ?)",
                    (cid, runtime, package, version, int(size_bytes), now),
                )
        return {
            "id": cid,
            "runtime": runtime,
            "package": package,
            "version": version,
            "sizeBytes": int(size_bytes),
            "updatedAt": now,
        }

    def list_cache_entries(self) -> List[Dict[str, Any]]:
        with self._connect() as conn:
            rows = conn.execute("SELECT * FROM cache_entries ORDER BY runtime, package").fetchall()
            return [dict(r) for r in rows]

    def record_test_result(
        self,
        test_name: str,
        expected: str,
        actual: str,
        passed: bool,
        category: str = "security",
        session_id: Optional[str] = None,
        metric_value: Optional[str] = None,
    ) -> Dict[str, Any]:
        tid = str(uuid.uuid4())
        now = datetime.now(timezone.utc).isoformat()
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO test_results
                  (id, sessionId, testName, category, expected, actual, passed, metricValue, createdAt)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (tid, session_id, test_name, category, expected, actual[:500], 1 if passed else 0, metric_value, now),
            )
        return {
            "id": tid,
            "sessionId": session_id,
            "testName": test_name,
            "category": category,
            "expected": expected,
            "actual": actual[:500],
            "passed": bool(passed),
            "metricValue": metric_value,
            "createdAt": now,
        }

    def list_test_results(self, limit: int = 100) -> List[Dict[str, Any]]:
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT * FROM test_results ORDER BY createdAt DESC LIMIT ?", (limit,)
            ).fetchall()
            out = []
            for r in rows:
                d = dict(r)
                d["passed"] = bool(d["passed"])
                out.append(d)
            return out
