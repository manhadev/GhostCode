#!/usr/bin/env python3
"""A small, bounded, read-only autonomous repo agent."""

from __future__ import annotations

import json
import re
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Mapping, Sequence

from .tools import ReadOnlyTools, ToolRegistry, ToolResult


PLAN_PROMPT = """You are a cautious planning agent for a local repository assistant.
Given a goal and the available tools, return one JSON array and nothing else.
Each item must have: id (string), action (one of list_skills, search_skills, read_skill, read_file, rag_query, manifest, context_status, answer), args (object), and purpose (string).
Use at most 6 steps. Prefer read-only actions. Do not propose writes, deletes, shell commands or network calls.
If the goal is simple, use fewer steps.
"""

VERIFY_PROMPT = """You are verifying a local repository task.
You get a goal, the executed plan and the evidence. Reply with exactly one line:
DONE: <short summary> if the goal is supported by the evidence.
MISSING: <what is missing> if anything is incomplete or unsupported.
Do not invent evidence and do not output code.
"""


@dataclass
class AutonomyReport:
    goal: str
    ok: bool
    stop_reason: str
    plan: list[dict[str, Any]] = field(default_factory=list)
    steps: list[dict[str, Any]] = field(default_factory=list)
    evidence: list[str] = field(default_factory=list)
    verification: str = ""
    retries: int = 0
    llm_calls: int = 0
    tool_calls: int = 0
    seconds: float = 0.0
    model: str = ""
    error: str = ""

    def to_dict(self) -> dict[str, Any]:
        return {
            "goal": self.goal,
            "ok": self.ok,
            "stop_reason": self.stop_reason,
            "plan": self.plan,
            "steps": self.steps,
            "evidence": self.evidence,
            "verification": self.verification,
            "retries": self.retries,
            "llm_calls": self.llm_calls,
            "tool_calls": self.tool_calls,
            "seconds": round(self.seconds, 3),
            "model": self.model,
            "error": self.error,
        }


def _extract_json_array(text: str) -> list[dict[str, Any]] | None:
    if not text:
        return None
    start = text.find("[")
    end = text.rfind("]")
    if start != -1 and end > start:
        try:
            data = json.loads(text[start : end + 1])
            if isinstance(data, list):
                return [item for item in data if isinstance(item, dict)]
        except json.JSONDecodeError:
            pass
    start = text.find("{")
    end = text.rfind("}")
    if start != -1 and end > start:
        try:
            data = json.loads(text[start : end + 1])
            if isinstance(data, dict) and isinstance(data.get("steps"), list):
                return [item for item in data["steps"] if isinstance(item, dict)]
        except json.JSONDecodeError:
            pass
    return None


def _fallback_plan(goal: str) -> list[dict[str, Any]]:
    text = goal.lower()
    steps: list[dict[str, Any]] = []
    file_match = re.search(r"[\w.-]+\.(?:lua|py|md|json|luau)", goal)
    if "skill" in text or "help me" in text:
        steps.append({"id": "s1", "action": "search_skills", "args": {"query": goal, "limit": 5}, "purpose": "Find relevant skills"})
    if file_match:
        steps.append({"id": f"s{len(steps)+1}", "action": "read_file", "args": {"path": file_match.group(0)}, "purpose": "Read the named file"})
    if not steps:
        steps.append({"id": "s1", "action": "search_skills", "args": {"query": goal, "limit": 5}, "purpose": "Find relevant skills"})
        steps.append({"id": "s2", "action": "answer", "args": {"question": goal}, "purpose": "Answer from the gathered context"})
    return steps[:6]


def _preview(value: Any, limit: int = 1200) -> Any:
    if isinstance(value, str):
        return value[:limit] + ("..." if len(value) > limit else "")
    if isinstance(value, list):
        return [_preview(item, limit) for item in value[:20]]
    if isinstance(value, dict):
        return {key: _preview(item, limit) for key, item in list(value.items())[:30]}
    return value


class AutonomousAgent:
    """Plan -> read-only tools -> verify -> bounded retry."""

    def __init__(
        self,
        assistant: Any,
        tools: ReadOnlyTools | ToolRegistry | None = None,
        max_steps: int = 6,
        max_calls: int = 8,
        max_seconds: float = 120.0,
        max_retries: int = 2,
    ) -> None:
        self.assistant = assistant
        if tools is None:
            from .paths import REPO_ROOT

            self.tools = ReadOnlyTools(REPO_ROOT).registry()
        elif isinstance(tools, ToolRegistry):
            self.tools = tools
        else:
            self.tools = tools.registry()
        self.max_steps = max(1, max_steps)
        self.max_calls = max(1, max_calls)
        self.max_seconds = max(1.0, max_seconds)
        self.max_retries = max(0, max_retries)

    def _llm(self, prompt: str) -> str:
        answer = self.assistant.ask_ex(prompt)
        return answer.reply

    def _plan(self, goal: str) -> list[dict[str, Any]]:
        try:
            reply = self._llm(PLAN_PROMPT + "\n\nGoal: " + goal)
            self.llm_calls += 1
            parsed = _extract_json_array(reply)
            if parsed:
                return parsed[: self.max_steps]
        except Exception:
            pass
        return _fallback_plan(goal)

    def _execute_step(self, step: Mapping[str, Any]) -> dict[str, Any]:
        action = str(step.get("action") or "answer")
        args = step.get("args") if isinstance(step.get("args"), dict) else {}
        started = time.time()
        if action == "answer":
            question = str(args.get("question") or args.get("goal") or "")
            try:
                reply = self._llm(question or "Answer the goal.")
                self.llm_calls += 1
                data = {"reply": reply}
            except Exception as exc:
                data = {"error": f"{type(exc).__name__}: {exc}"}
        else:
            result = self.tools.execute(action, args)
            self.tool_calls += 1
            data = result.data if result.ok else {"error": result.error}
            if not result.ok:
                data = {"error": result.error}
        return {
            "id": str(step.get("id") or f"s{len(self.steps) + 1}"),
            "action": action,
            "args": args,
            "ok": not (isinstance(data, dict) and "error" in data),
            "purpose": str(step.get("purpose") or ""),
            "preview": _preview(data, 2000),
            "seconds": round(time.time() - started, 4),
        }

    def _verify(self, goal: str, plan: Sequence[Mapping[str, Any]], steps: Sequence[Mapping[str, Any]]) -> str:
        plan_text = "\n".join(
            f"{step.get('id')}: {step.get('action')} {json.dumps(step.get('args') or {}, ensure_ascii=False)}"
            for step in plan
        )
        evidence = "\n\n".join(str(step.get("preview") or "") for step in steps)
        prompt = VERIFY_PROMPT + "\n\nGoal: " + goal + "\n\nPlan:\n" + plan_text + "\n\nEvidence:\n" + evidence[:12000]
        try:
            reply = self._llm(prompt)
            self.llm_calls += 1
            return reply.strip()
        except Exception as exc:
            return f"ERROR: {type(exc).__name__}: {exc}"

    def run(self, goal: str) -> AutonomyReport:
        started = time.monotonic()
        goal = (goal or "").strip()
        if not goal:
            return AutonomyReport(goal=goal, ok=False, stop_reason="empty_goal", seconds=0)
        self.llm_calls = 0
        self.tool_calls = 0
        self.steps = []
        self.evidence = []
        self.retries = 0
        self.verification = ""
        self.model = getattr(self.assistant, "model", "")

        plan = self._plan(goal)
        stop_reason = "step_limit"
        ok = False

        while True:
            if len(self.steps) >= self.max_steps:
                stop_reason = "step_limit"
                break
            if self.llm_calls >= self.max_calls:
                stop_reason = "call_limit"
                break
            if time.monotonic() - started >= self.max_seconds:
                stop_reason = "time_limit"
                break

            pending = [step for step in plan if not any(item["id"] == str(step.get("id")) for item in self.steps)]
            if not pending:
                break
            step = pending[0]
            executed = self._execute_step(step)
            self.steps.append(executed)
            if executed["ok"]:
                self.evidence.append(f"{executed['id']} ({executed['action']}): {json.dumps(executed['preview'], ensure_ascii=False)[:2000]}")
            else:
                self.evidence.append(f"{executed['id']} ({executed['action']}) ERROR: {executed['preview']}")

            if len(self.steps) >= self.max_steps:
                stop_reason = "step_limit"
                break
            if self.llm_calls >= self.max_calls:
                stop_reason = "call_limit"
                break
            if time.monotonic() - started >= self.max_seconds:
                stop_reason = "time_limit"
                break

        self.verification = self._verify(goal, plan, self.steps)
        lowered = self.verification.lower()
        if lowered.startswith("done") or lowered.startswith("ok"):
            ok = True
            stop_reason = "verified"
        elif self.retries < self.max_retries:
            self.retries += 1
            fix = {
                "id": f"r{self.retries}",
                "action": "answer",
                "args": {"question": f"The verifier said: {self.verification[:2000]}. Re-check the goal and give a corrected short answer using the evidence."},
                "purpose": "retry after verification",
            }
            plan = list(plan) + [fix]
            stop_reason = "retry_scheduled"
        else:
            stop_reason = "verification_failed"

        return AutonomyReport(
            goal=goal,
            ok=ok,
            stop_reason=stop_reason,
            plan=plan,
            steps=self.steps,
            evidence=self.evidence,
            verification=self.verification,
            retries=self.retries,
            llm_calls=self.llm_calls,
            tool_calls=self.tool_calls,
            seconds=time.monotonic() - started,
            model=self.model,
        )