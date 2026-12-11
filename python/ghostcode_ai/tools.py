#!/usr/bin/env python3
"""A small read-only tool registry used by the autonomous repo agent."""

from __future__ import annotations

import hashlib
import json
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Callable, Mapping, Sequence

from .skills import SkillRegistry


@dataclass
class ToolResult:
    ok: bool
    data: Any = None
    error: str = ""
    seconds: float = 0.0

    def to_dict(self) -> dict[str, Any]:
        return {"ok": self.ok, "data": self.data, "error": self.error, "seconds": round(self.seconds, 4)}


@dataclass
class Tool:
    name: str
    description: str
    input_schema: dict[str, Any]
    handler: Callable[[dict[str, Any]], ToolResult]


class ToolRegistry:
    def __init__(self) -> None:
        self._tools: dict[str, Tool] = {}

    def register(self, tool: Tool) -> None:
        self._tools[tool.name] = tool

    def get(self, name: str) -> Tool | None:
        return self._tools.get(name)

    def names(self) -> list[str]:
        return sorted(self._tools)

    def execute(self, name: str, args: Mapping[str, Any] | None = None) -> ToolResult:
        tool = self._tools.get(name)
        if tool is None:
            return ToolResult(ok=False, error=f"unknown tool: {name}")
        started = time.time()
        try:
            result = tool.handler(dict(args or {}))
            if not isinstance(result, ToolResult):
                result = ToolResult(ok=True, data=result)
            result.seconds = time.time() - started
            return result
        except Exception as exc:  # tool failures are data, not crashes
            return ToolResult(ok=False, error=f"{type(exc).__name__}: {exc}", seconds=time.time() - started)


class ReadOnlyTools:
    """Read-only repo tools with an allowlist and size limit."""

    ALLOWED_PREFIXES = (
        "skills/",
        "config/",
        "docs/",
        "examples/",
        "daemons/watch/",
        "python/ghostcode_ai/",
        "python/tests/",
        "src/core/",
        "src/ui/",
        "src/loadstring/GhostCode_Integration.lua",
        "src/loadstring/GhostCodeAI.lua.txt",
        "luau/src/",
        "luau/examples/",
        "python/run_ai.py",
        "python/README.md",
    )
    ALLOWED_FILES = {"README.md", "LICENSE", "package.json", "requirements-local.txt"}
    BLOCKED_PARTS = {
        ".git",
        "__pycache__",
        "legacy",
        "parameter",
        "assets",
        "dist",
        "node_modules",
        "vendor",
    }
    BLOCKED_SUFFIXES = (".bin", ".zip", ".rar", ".7z", ".png", ".jpg", ".jpeg", ".gif", ".wav", ".ogg")

    def __init__(
        self,
        root: str | Path | None = None,
        rag: Any | None = None,
        max_file_bytes: int = 262144,
    ) -> None:
        from .paths import REPO_ROOT

        self.root = Path(root).resolve() if root is not None else REPO_ROOT
        self.rag = rag
        self.max_file_bytes = max_file_bytes
        self.skills = SkillRegistry(self.root)

    def _rel(self, path: str | Path) -> Path | None:
        candidate = Path(path)
        if candidate.is_absolute():
            try:
                candidate = candidate.resolve().relative_to(self.root)
            except ValueError:
                return None
        else:
            candidate = (self.root / candidate).resolve()
            try:
                candidate = candidate.relative_to(self.root)
            except ValueError:
                return None
        return candidate

    def allowed(self, path: str | Path) -> bool:
        rel = self._rel(path)
        if rel is None:
            return False
        text = rel.as_posix()
        if any(part in self.BLOCKED_PARTS for part in rel.parts):
            return False
        if text.endswith(self.BLOCKED_SUFFIXES):
            return False
        if text in self.ALLOWED_FILES:
            return True
        return any(text.startswith(prefix) for prefix in self.ALLOWED_PREFIXES)

    def _read(self, rel: Path, limit: int = 40000) -> str:
        try:
            text = rel.read_text(encoding="utf-8", errors="replace")
        except OSError as exc:
            raise ValueError(f"cannot read {rel.as_posix()}: {exc}") from exc
        if len(text) > limit:
            return text[:limit] + "\n... (truncated)"
        return text

    def list_skills(self, args: dict[str, Any]) -> ToolResult:
        return ToolResult(ok=True, data=[skill.to_dict() for skill in self.skills.all()])

    def read_skill(self, args: dict[str, Any]) -> ToolResult:
        skill_id = str(args.get("id") or args.get("skill") or "")
        skill = self.skills.get(skill_id)
        if skill is None:
            return ToolResult(ok=False, error=f"unknown skill: {skill_id}")
        limit = int(args.get("max_chars") or 20000)
        return ToolResult(ok=True, data={"id": skill.id, "file": skill.file, "content": self.skills.content(skill, limit)})

    def search_skills(self, args: dict[str, Any]) -> ToolResult:
        query = str(args.get("query") or args.get("q") or "")
        limit = int(args.get("limit") or 5)
        skills = self.skills.find(query, limit)
        return ToolResult(
            ok=True,
            data=[
                {
                    "id": skill.id,
                    "file": skill.file,
                    "summary": skill.summary,
                    "tags": list(skill.tags),
                }
                for skill in skills
            ],
        )

    def read_file(self, args: dict[str, Any]) -> ToolResult:
        path = str(args.get("path") or args.get("file") or "")
        if not path:
            return ToolResult(ok=False, error="path is required")
        rel = self._rel(path)
        if rel is None:
            return ToolResult(ok=False, error="path is outside the repository")
        if not self.allowed(rel):
            return ToolResult(ok=False, error=f"path not allowed: {rel.as_posix()}")
        if not rel.is_file():
            return ToolResult(ok=False, error=f"not a file: {rel.as_posix()}")
        if rel.stat().st_size > self.max_file_bytes:
            return ToolResult(ok=False, error=f"file too large: {rel.stat().st_size} bytes")
        text = self._read(rel)
        return ToolResult(
            ok=True,
            data={
                "path": rel.as_posix(),
                "bytes": rel.stat().st_size,
                "lines": text.count("\n") + (0 if text.endswith("\n") else 1),
                "sha256": hashlib.sha256(text.encode("utf-8", errors="replace")).hexdigest(),
                "content": text,
            },
        )

    def rag_query(self, args: dict[str, Any]) -> ToolResult:
        if self.rag is None:
            return ToolResult(ok=False, error="RAG index is not available")
        query = str(args.get("query") or args.get("q") or "")
        if not query.strip():
            return ToolResult(ok=False, error="query is required")
        try:
            k = int(args.get("k") or 3)
        except (TypeError, ValueError):
            return ToolResult(ok=False, error="k must be an integer")
        results = self.rag.search(query, k=max(0, k))
        return ToolResult(
            ok=True,
            data=[
                {
                    "source": result.chunk.source,
                    "heading": result.chunk.heading,
                    "text": result.chunk.text,
                    "score": round(result.score, 6),
                }
                for result in results
            ],
        )

    def manifest(self, args: dict[str, Any]) -> ToolResult:
        path = Path(args.get("path") or "daemons/watch/context_manifest.json")
        rel = self._rel(path)
        if rel is None or not self.allowed(rel):
            return ToolResult(ok=False, error="manifest path not allowed")
        if not rel.is_file():
            return ToolResult(ok=False, error="manifest not found; run --manifest first")
        try:
            data = json.loads(rel.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            return ToolResult(ok=False, error=f"invalid manifest: {exc}")
        return ToolResult(ok=True, data=data)

    def context_status(self, args: dict[str, Any]) -> ToolResult:
        policy_path = self.root / "daemons/watch/file_policy.json"
        manifest_path = self.root / "daemons/watch/context_manifest.json"
        return ToolResult(
            ok=True,
            data={
                "root": str(self.root),
                "policy": "daemons/watch/file_policy.json" if policy_path.is_file() else None,
                "manifest": "daemons/watch/context_manifest.json" if manifest_path.is_file() else None,
                "allowed_prefixes": list(self.ALLOWED_PREFIXES),
                "blocked_parts": sorted(self.BLOCKED_PARTS),
            },
        )

    def registry(self) -> ToolRegistry:
        registry = ToolRegistry()
        registry.register(Tool(
            "list_skills",
            "List all skill ids, names, files and summaries.",
            {"type": "object", "properties": {}},
            self.list_skills,
        ))
        registry.register(Tool(
            "read_skill",
            "Read one skill by id.",
            {"type": "object", "properties": {"id": {"type": "string"}}, "required": ["id"]},
            self.read_skill,
        ))
        registry.register(Tool(
            "search_skills",
            "Find skills by id, name, tag or trigger.",
            {"type": "object", "properties": {"query": {"type": "string"}, "limit": {"type": "integer"}}, "required": ["query"]},
            self.search_skills,
        ))
        registry.register(Tool(
            "read_file",
            "Read an allowlisted text file from the repository.",
            {"type": "object", "properties": {"path": {"type": "string"}}, "required": ["path"]},
            self.read_file,
        ))
        registry.register(Tool(
            "rag_query",
            "Query the local BM25 index for project notes.",
            {"type": "object", "properties": {"query": {"type": "string"}, "k": {"type": "integer"}}, "required": ["query"]},
            self.rag_query,
        ))
        registry.register(Tool(
            "manifest",
            "Read the scoped context manifest JSON.",
            {"type": "object", "properties": {"path": {"type": "string"}}},
            self.manifest,
        ))
        registry.register(Tool(
            "context_status",
            "Show the allowed prefixes, blocked paths and manifest status.",
            {"type": "object", "properties": {}},
            self.context_status,
        ))
        return registry