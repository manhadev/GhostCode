#!/usr/bin/env python3
"""Load the skill library from markdown files plus optional JSON manifests."""

from __future__ import annotations

import json
import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Iterable, Sequence

from .paths import REPO_ROOT


@dataclass(frozen=True)
class Skill:
    id: str
    name: str
    file: str
    summary: str
    tags: tuple[str, ...] = ()
    triggers: tuple[str, ...] = ()
    commands: tuple[str, ...] = ()
    category: str = "core"
    manifest: str = ""

    def to_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "name": self.name,
            "file": self.file,
            "summary": self.summary,
            "tags": list(self.tags),
            "triggers": list(self.triggers),
            "commands": list(self.commands),
            "category": self.category,
            "manifest": self.manifest,
        }


def _clean_summary(text: str, limit: int = 300) -> str:
    for line in text.splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        stripped = stripped.lstrip("-*> ").strip()
        if stripped:
            return stripped[:limit] + ("..." if len(stripped) > limit else "")
    return ""


def _read_text(path: Path, limit: int | None = None) -> str:
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""
    if limit is not None and len(text) > limit:
        return text[:limit] + "\n... (truncated)"
    return text


class SkillRegistry:
    """Skill metadata loaded from JSON manifests, falling back to markdown."""

    def __init__(
        self,
        root: str | Path | None = None,
        manifests_dir: str | Path | None = None,
    ) -> None:
        self.root = Path(root).resolve() if root is not None else REPO_ROOT
        self.skills_dir = self.root / "skills"
        self.manifests_dir = Path(manifests_dir).resolve() if manifests_dir else self.skills_dir / "manifests"
        self._skills: dict[str, Skill] = {}
        self._load()

    def _manifest_for_file(self, file_name: str, manifests: dict[str, dict[str, Any]]) -> dict[str, Any] | None:
        for manifest in manifests.values():
            file_value = str(manifest.get("file", ""))
            if Path(file_value).name == file_name:
                return manifest
        return None

    def _load(self) -> None:
        manifests: dict[str, dict[str, Any]] = {}
        if self.manifests_dir.is_dir():
            for path in sorted(self.manifests_dir.glob("*.json")):
                try:
                    data = json.loads(path.read_text(encoding="utf-8"))
                except (OSError, json.JSONDecodeError):
                    continue
                if not isinstance(data, dict):
                    continue
                skill_id = str(data.get("id") or path.stem)
                data["id"] = skill_id
                manifests[skill_id] = data

        files: list[Path] = []
        if self.skills_dir.is_dir():
            for path in sorted(self.skills_dir.iterdir()):
                if not path.is_file() or path.name == "README.md":
                    continue
                if path.suffix == ".md" or (path.suffix == "" and path.name not in {"manifests"}):
                    files.append(path)

        seen: set[str] = set()
        for path in files:
            file_name = path.name
            manifest = self._manifest_for_file(file_name, manifests)
            skill_id = str((manifest or {}).get("id") or path.stem)
            if skill_id in seen:
                continue
            seen.add(skill_id)
            raw = _read_text(path)
            name = str((manifest or {}).get("name") or path.stem.replace("_", " ").title())
            summary = str((manifest or {}).get("summary") or _clean_summary(raw))
            tags = tuple(str(tag) for tag in ((manifest or {}).get("tags") or []))
            triggers = tuple(str(tag) for tag in ((manifest or {}).get("triggers") or []))
            commands = tuple(str(cmd) for cmd in ((manifest or {}).get("commands") or []))
            category = str((manifest or {}).get("category") or "core")
            self._skills[skill_id] = Skill(
                id=skill_id,
                name=name,
                file=f"skills/{file_name}",
                summary=summary or name,
                tags=tags,
                triggers=triggers,
                commands=commands,
                category=category,
                manifest=path.relative_to(self.root).as_posix() if path.is_relative_to(self.root) else str(path),
            )

        # Include manifests that point at files the scan missed (e.g. extensionless).
        for skill_id, manifest in manifests.items():
            if skill_id in self._skills:
                continue
            file_value = str(manifest.get("file") or "")
            path = (self.skills_dir / Path(file_value).name) if file_value else None
            if path is None or not path.is_file():
                continue
            raw = _read_text(path)
            self._skills[skill_id] = Skill(
                id=skill_id,
                name=str(manifest.get("name") or skill_id.replace("_", " ").title()),
                file=f"skills/{path.name}",
                summary=str(manifest.get("summary") or _clean_summary(raw)),
                tags=tuple(str(t) for t in manifest.get("tags") or []),
                triggers=tuple(str(t) for t in manifest.get("triggers") or []),
                commands=tuple(str(c) for c in manifest.get("commands") or []),
                category=str(manifest.get("category") or "core"),
                manifest=f"skills/manifests/{skill_id}.json",
            )

    def all(self) -> list[Skill]:
        return [self._skills[key] for key in sorted(self._skills)]

    def get(self, skill_id: str) -> Skill | None:
        return self._skills.get(skill_id)

    def __len__(self) -> int:
        return len(self._skills)

    def find(self, query: str, limit: int = 5) -> list[Skill]:
        needle = query.lower().strip()
        if not needle:
            return self.all()[:limit]
        terms = [term for term in re.split(r"[^a-z0-9]+", needle) if term]
        scored: list[tuple[int, Skill]] = []
        for skill in self._skills.values():
            score = 0
            if needle == skill.id:
                score += 20
            elif needle in skill.id:
                score += 10
            if needle in skill.name.lower():
                score += 8
            for tag in (*skill.tags, *skill.triggers):
                if needle in tag.lower():
                    score += 4
            for term in terms:
                if term == skill.id:
                    score += 12
                elif term in skill.id:
                    score += 6
                if term in skill.name.lower():
                    score += 5
                for tag in (*skill.tags, *skill.triggers):
                    if term in tag.lower():
                        score += 3
            if score:
                scored.append((score, skill))
        scored.sort(key=lambda item: (-item[0], item[1].id))
        return [skill for _, skill in scored[:limit]]

    def content(self, skill: Skill, max_chars: int = 20000) -> str:
        path = self.root / skill.file
        return _read_text(path, max_chars)

    def context(self, query: str, limit: int = 4) -> str:
        matched = self.find(query, limit)
        lines = [f"AVAILABLE SKILLS ({len(self._skills)} loaded from skills/):"]
        if matched:
            lines.append("Matched skills for this request:")
            for skill in matched:
                lines.append(f"- {skill.id} ({skill.file}): {skill.summary}")
        else:
            lines.append("Skill IDs: " + ", ".join(skill.id for skill in self.all()))
        lines.append("Use [[TOOL:skill <skill_id>]] or the Python --skill <id> command to read a skill.")
        return "\n".join(lines)

    def helper(self) -> Skill:
        skill = self.get("helper_center")
        if skill is None:
            raise KeyError("helper_center skill not found")
        return skill