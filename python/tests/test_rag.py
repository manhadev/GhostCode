#!/usr/bin/env python3
"""Tests for the BM25 retriever and index persistence."""

from __future__ import annotations

import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from ghostcode_ai.paths import REPO_ROOT
from ghostcode_ai.rag import RagError, RagIndex, load_or_build
from tests.helpers import make_project


class RagTests(unittest.TestCase):
    def setUp(self) -> None:
        self._temp = TemporaryDirectory()
        self.root = Path(self._temp.name)
        self.project = make_project(self.root)
        self.index = RagIndex.build(self.project)

    def tearDown(self) -> None:
        self._temp.cleanup()

    def test_search_finds_relevant_section(self) -> None:
        results = self.index.search("UIGridLayout cell spacing", k=2)
        self.assertTrue(results)
        self.assertEqual(results[0].chunk.source, "skills/a.md")
        self.assertEqual(results[0].chunk.heading, "UIGridLayout")

    def test_search_finds_readme(self) -> None:
        results = self.index.search("DataStore scoped per player", k=1)
        self.assertTrue(results)
        self.assertEqual(results[0].chunk.source, "README.md")

    def test_save_and_load_roundtrip(self) -> None:
        path = self.root / "index.json"
        self.index.save(path)
        loaded = RagIndex.load(path)
        original = self.index.search("RemoteEvent validate server", k=3)
        restored = loaded.search("RemoteEvent validate server", k=3)
        self.assertEqual(len(original), len(restored))
        for left, right in zip(original, restored):
            self.assertEqual(left.chunk.source, right.chunk.source)
            self.assertAlmostEqual(left.score, right.score, places=5)

    def test_load_or_build_rebuilds_when_source_changes(self) -> None:
        index_path = self.root / "rag" / "index" / "index.json"
        first = load_or_build(self.root, index_path)
        self.assertTrue(index_path.exists())

        (self.root / "skills" / "a.md").write_text(
            "# Project A\n\n## ZebraQux\n\nA unique zebra qux marker appears here.\n",
            encoding="utf-8",
        )
        second = load_or_build(self.root, index_path)
        self.assertNotEqual(first.signature, second.signature)
        self.assertTrue(
            any("zebra qux" in result.chunk.text for result in second.search("zebra qux"))
        )

    def test_empty_project_raises(self) -> None:
        with TemporaryDirectory() as empty:
            with self.assertRaises(RagError):
                RagIndex.build(empty)

    def test_real_skills_retrieve_remote_event(self) -> None:
        index = RagIndex.build(REPO_ROOT)
        results = index.search("o que e um RemoteEvent", k=3)
        self.assertTrue(results)
        self.assertIn(results[0].chunk.source, {"skills/roblox_instances.md", "skills/remote_spy.md"})


if __name__ == "__main__":
    unittest.main()