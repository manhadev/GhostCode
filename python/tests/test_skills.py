#!/usr/bin/env python3
"""Tests for the skill library and Helper Center."""

from __future__ import annotations

import unittest

from ghostcode_ai.paths import REPO_ROOT
from ghostcode_ai.skills import SkillRegistry


class SkillTests(unittest.TestCase):
    def setUp(self) -> None:
        self.registry = SkillRegistry(REPO_ROOT)

    def test_helper_center_is_loaded(self) -> None:
        self.assertIn("helper_center", {skill.id for skill in self.registry.all()})
        helper = self.registry.helper()
        content = self.registry.content(helper)
        self.assertIn("Helper Center", content)
        self.assertIn("loadstring", content)

    def test_content_is_readable(self) -> None:
        skill = self.registry.get("helper_center")
        self.assertIsNotNone(skill)
        content = self.registry.content(skill)
        self.assertIn("loadstring", content)
        self.assertIn("--helper", content)

    def test_search_finds_helper_for_beginner_questions(self) -> None:
        found = self.registry.find("how do i use the tool", limit=3)
        self.assertTrue(found)
        self.assertIn("helper_center", [skill.id for skill in found])

    def test_context_mentions_available_skills(self) -> None:
        context = self.registry.context("how do I use this", limit=3)
        self.assertIn("AVAILABLE SKILLS", context)
        self.assertIn("helper_center", context)

    def test_unknown_skill_returns_none(self) -> None:
        self.assertIsNone(self.registry.get("does_not_exist"))


if __name__ == "__main__":
    unittest.main()