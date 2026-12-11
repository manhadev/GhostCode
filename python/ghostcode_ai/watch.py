#!/usr/bin/env python3
"""Build a scoped context manifest and optionally poll it for changes."""

from __future__ import annotations

import hashlib
import json
import os
import re
import threading
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable, Mapping, Sequence

from .paths import REPO_ROOT


def _load_json(path: Path) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    return data if isinstance(data, dict) else {}


def load_policy(path: str | Path | None = None) -> dict[str, Any]:
    policy_path = Path(path).resolve() if path else REPO_ROOT / "daemons/watch/file_policy.json"
    policy = _load_json(policy_path)
    policy.setdefault("version", 1)
    policy.setdefault("include", [])
    policy.setdefault("exclude", [])
    policy.setdefault("max_files", 250)
    policy.setdefault("max_file_bytes", 262144)
    policy.setdefault("max_manifest_bytes", 2097152)
    policy.setdefault("poll_seconds", 2.0)
    policy.setdefault("hash", "sha256")
    policy["_path"] = str(policy_path)
    return policy


def _glob_to_regex(pattern: str) -> re.Pattern[str]:
    pattern = pattern.replace("\\", "/")
    out: list[str] = ["^"]
    i = 0
    while i < len(pattern):
        if pattern.startswith("**/", i):
            out.append("(?:.*/)?")
            i += 3
        elif pattern.startswith("**", i):
            out.append(".*")
            i += 2
        elif pattern[i] == "*":
            out.append("[^/]*")
            i += 1
        elif pattern[i] == "?":
            out.append("[^/]")
            i += 1
        else:
            out.append(re.escape(pattern[i]))
            i += 1
    out.append("$")
    return re.compile("".join(out))


def compile_patterns(patterns: Sequence[str]) -> list[re.Pattern[str]]:
    return [_glob_to_regex(pattern) for pattern in patterns]


def _match_any(path: str, patterns: Sequence[re.Pattern[str]]) -> bool:
    return any(pattern.search(path) for pattern in patterns)


def _language(path: Path) -> str:
    suffix = path.suffix.lower()
    return {
        ".lua": "Luau",
        ".py": "Python",
        ".md": "Markdown",
        ".json": "JSON",
        ".txt": "Text",
        ".toml": "TOML",
        ".yaml": "YAML",
        ".yml": "YAML",
    }.get(suffix, "text")


def _is_probably_binary(data: bytes) -> bool:
    if not data:
        return False
    return b"\x00" in data[:4096]


def _summarize(data: bytes, limit: int = 500) -> str:
    if _is_probably_binary(data):
        return "binary file"
    try:
        text = data.decode("utf-8", errors="replace")
    except Exception:
        return "binary file"
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith("#") and len(stripped) > 1:
            return stripped[:limit]
    for line in text.splitlines():
        stripped = line.strip()
        if stripped and not stripped.startswith(("//", "--", "/*", "*", "<!--")):
            return stripped[:limit]
    return text[:limit].replace("\n", " ")


def _sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def build_manifest(
    root: str | Path | None = None,
    policy_path: str | Path | None = None,
    output_path: str | Path | None = None,
) -> dict[str, Any]:
    policy_file = Path(policy_path).resolve() if policy_path else REPO_ROOT / "daemons/watch/file_policy.json"
    policy = load_policy(policy_file)
    repo_root = Path(root).resolve() if root is not None else policy_file.parent.parent
    includes = compile_patterns(policy.get("include") or [])
    excludes = compile_patterns(policy.get("exclude") or [])
    max_files = max(1, int(policy.get("max_files") or 250))
    max_file_bytes = max(1, int(policy.get("max_file_bytes") or 262144))

    candidates: list[Path] = []
    if repo_root.is_dir():
        for path in repo_root.rglob("*"):
            if not path.is_file():
                continue
            rel = path.relative_to(repo_root).as_posix()
            if any(part in {".git", "node_modules", "__pycache__"} for part in rel.split("/")):
                continue
            if includes and not _match_any(rel, includes):
                continue
            if excludes and _match_any(rel, excludes):
                continue
            try:
                if path.stat().st_size > max_file_bytes:
                    continue
            except OSError:
                continue
            candidates.append(path)

    candidates.sort(key=lambda item: item.relative_to(repo_root).as_posix())
    truncated = len(candidates) > max_files
    candidates = candidates[:max_files]

    files: list[dict[str, Any]] = []
    total_bytes = 0
    for path in candidates:
        rel = path.relative_to(repo_root).as_posix()
        try:
            data = path.read_bytes()
            size = len(data)
            digest = hashlib.sha256(data).hexdigest()
            summary = _summarize(data)
            mtime = datetime.fromtimestamp(path.stat().st_mtime, tz=timezone.utc).isoformat()
        except OSError:
            continue
        total_bytes += size
        files.append(
            {
                "path": rel,
                "size": size,
                "sha256": digest,
                "mtime": mtime,
                "language": _language(path),
                "summary": summary,
            }
        )

    manifest = {
        "version": 1,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "root": str(repo_root),
        "policy": str(policy_file),
        "totals": {
            "files": len(files),
            "bytes": total_bytes,
            "max_files": max_files,
            "max_file_bytes": max_file_bytes,
            "truncated": truncated,
        },
        "files": files,
    }
    payload = json.dumps(manifest, indent=2, ensure_ascii=False) + "\n"
    if len(payload.encode("utf-8")) > int(policy.get("max_manifest_bytes") or 2097152):
        # Keep the manifest bounded by shortening summaries.
        for item in files:
            if len(item["summary"]) > 160:
                item["summary"] = item["summary"][:157] + "..."
        payload = json.dumps(manifest, indent=2, ensure_ascii=False) + "\n"

    if output_path is None:
        output_path = repo_root / "daemons/watch/context_manifest.json"
    output = Path(output_path)
    output.parent.mkdir(parents=True, exist_ok=True)
    tmp = output.with_name(output.name + ".tmp")
    tmp.write_text(payload, encoding="utf-8")
    os.replace(tmp, output)
    return manifest


def _manifest_digest(manifest: Mapping[str, Any]) -> tuple[Any, ...]:
    return tuple((item["path"], item["sha256"], item["size"]) for item in manifest.get("files", []))


def watch(
    root: str | Path | None = None,
    policy_path: str | Path | None = None,
    interval: float | None = None,
    stop_event: threading.Event | None = None,
    on_change: Callable[[dict[str, Any]], None] | None = None,
    output_path: str | Path | None = None,
) -> tuple[dict[str, Any] | None, threading.Event]:
    """Poll the manifest until stop_event is set; call on_change when files change."""
    stop = stop_event or threading.Event()
    policy = load_policy(policy_path)
    wait = float(interval or policy.get("poll_seconds") or 2.0)
    last: tuple[Any, ...] | None = None
    current: dict[str, Any] | None = None
    while not stop.is_set():
        manifest = build_manifest(root, policy_path, output_path)
        digest = _manifest_digest(manifest)
        if last is None or digest != last:
            current = manifest
            last = digest
            if on_change is not None:
                on_change(manifest)
        stop.wait(wait)
    return current, stop