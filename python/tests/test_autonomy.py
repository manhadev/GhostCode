#!/usr/bin/env python3
"""Tests for the bounded read-only autonomous agent."""

from __future__ import annotations

import json
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace

from ghostcode_ai.autonomy import AutonomousAgent
from ghostcode_ai.tools import ReadOnlyTools


class FakeAssistant:
    def __init__(self) -> None:
        self.model = "fake"
        self.calls = 0
        self.verify_reply = "DONE: evidence gathered"

    def ask_ex(self, prompt: str) -> SimpleNamespace:
        self.calls += 1
        if "Return one JSON array" in prompt:
            plan = [
                {"id": "s1", "action": "search_skills", "args": {"query": "UIGridLayout", "limit": 3}, "purpose": "find"},
                {"id": "s2", "action": "read_file", "args": {"path": "README.md"}, "purpose": "read"},
                {"id": "s3", "action": "answer", "args": {"question": "goal"}, "purpose": "answer"},
            ]
            return SimpleNamespace(reply=json.dumps(plan))
        if "verifying a local repository task" in prompt.lower():
            return SimpleNamespace(reply=self.verify_reply)
        return SimpleNamespace(reply="fake answer")


class AutonomyTests(unittest.TestCase):
    def setUp(self) -> None:
        self._temp = TemporaryDirectory()
        self.root = Path(self._temp.name)
        (self.root / "skills").mkdir()
        (self.root / "skills" / "a.md").write_text("# A\n\nUIGridLayout arranges cells.\n", encoding="utf-8")
        (self.root / "README.md").write_text("# Project\n\nUse RemoteEvents carefully.\n", encoding="utf-8")

    def tearDown(self) -> None:
        self._temp.cleanup()

    def test_plan_execute_verify(self) -> None:
        assistant = FakeAssistant()
        agent = AutonomousAgent(assistant, ReadOnlyTools(self.root).registry())
        report = agent.run("Use UIGridLayout and read the README")
        self.assertTrue(report.ok, report.verification)
        self.assertEqual(report.stop_reason, "verified")
        self.assertGreaterEqual(len(report.steps), 2)
        self.assertTrue(all(step["ok"] for step in report.steps))
        self.assertIn("fake answer", report.evidence[-1].lower() if report.evidence else "")

    def test_tool_allowlist_blocks_legacy(self) -> None:
        tools = ReadOnlyTools(self.root).registry()
        result = tools.execute("read_file", {"path": "legacy/secret.lua"})
        self.assertFalse(result.ok)
        self.assertIn("not allowed", result.error)

    def test_step_limit(self) -> None:
        assistant = FakeAssistant()
        assistant.verify_reply = "MISSING: nothing was read"
        agent = AutonomousAgent(
            assistant,
            ReadOnlyTools(self.root).registry(),
            max_steps=1,
            max_calls=10,
            max_retries=0,
        )
        report = agent.run("read README")
        self.assertFalse(report.ok)
        self.assertIn(report.stop_reason, {"step_limit", "verification_failed"})


if __name__ == "__main__":
    unittest.main()