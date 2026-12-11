#!/usr/bin/env python3
"""Tests for the scoped manifest builder and file policy."""

from __future__ import annotations

import json
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from ghostcode_ai.watch import build_manifest


class WatchTests(unittest.TestCase):
    def setUp(self) -> None:
        self._temp = TemporaryDirectory()
        self.root = Path(self._temp.name)
        (self.root / "skills").mkdir()
        (self.root / "skills").joinpath("a.md").write_text("# A\n\nUIGridLayout\n", encoding="utf-8")
        (self.root / "README.md").write_text("# Readme\n", encoding="utf-8")
        (self.root / "parameter").mkdir()
        (self.root / "parameter").joinpath("weights.bin").write_bytes(b"\x00\x01\x02\x03")
        (self.root / "assets").mkdir()
        (self.root / "assets").joinpath("logo.png").write_bytes(b"\x89PNG")
        self.policy = self.root / "policy.json"
        self.policy.write_text(
            json.dumps(
                {
                    "include": ["README.md", "skills/**/*.md", "**/*.py"],
                    "exclude": ["parameter/**", "assets/**", "**/*.bin"],
                    "max_files": 10,
                    "max_file_bytes": 100000,
                    "max_manifest_bytes": 1000000,
                }
            ),
            encoding="utf-8",
        )

    def tearDown(self) -> None:
        self._temp.cleanup()

    def test_manifest_only_includes_allowed_files(self) -> None:
        manifest = build_manifest(self.root, self.policy)
        paths = {item["path"] for item in manifest["files"]}
        self.assertIn("README.md", paths)
        self.assertIn("skills/a.md", paths)
        self.assertNotIn("parameter/weights.bin", paths)
        self.assertNotIn("assets/logo.png", paths)
        self.assertEqual(manifest["totals"]["files"], 2)

    def test_hashes_and_summaries(self) -> None:
        manifest = build_manifest(self.root, self.policy)
        readme = next(item for item in manifest["files"] if item["path"] == "README.md")
        self.assertEqual(len(readme["sha256"]), 64)
        self.assertTrue(readme["summary"])

    def test_policy_skips_large_files(self) -> None:
        (self.root / "big.txt").write_text("x" * 5000, encoding="utf-8")
        self.policy.write_text(
            json.dumps(
                {
                    "include": ["**/*.txt"],
                    "exclude": [],
                    "max_files": 10,
                    "max_file_bytes": 1000,
                    "max_manifest_bytes": 1000000,
                }
            ),
            encoding="utf-8",
        )
        manifest = build_manifest(self.root, self.policy)
        self.assertEqual(manifest["totals"]["files"], 0)


if __name__ == "__main__":
    unittest.main()