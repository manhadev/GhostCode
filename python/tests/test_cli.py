#!/usr/bin/env python3
"""Tests for the command line interface."""

from __future__ import annotations

import io
import json
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from tempfile import TemporaryDirectory

from ghostcode_ai.cli import build_parser, main
from ghostcode_ai.models import load_catalog
from ghostcode_ai.paths import REPO_ROOT
from tests.helpers import FakeOllama, make_project, write_synthetic_parameter


class CliTests(unittest.TestCase):
    def setUp(self) -> None:
        self._temp = TemporaryDirectory()
        self.root = Path(self._temp.name)
        make_project(self.root)
        self.fake = FakeOllama()

    def tearDown(self) -> None:
        self.fake.close()
        self._temp.cleanup()

    def run_cli(self, *args: str) -> tuple[int, str, str]:
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            code = main([str(arg) for arg in args])
        return code, out.getvalue(), err.getvalue()

    def test_models(self) -> None:
        code, out, err = self.run_cli(
            "--root", self.root,
            "--ollama-url", self.fake.url,
            "--models",
        )
        self.assertEqual(code, 0, err)
        self.assertIn("fake:latest", out)

    def test_rag_builds_index_and_prints_sources(self) -> None:
        code, out, err = self.run_cli("--root", self.root, "--rag", "UIGridLayout cell spacing")
        self.assertEqual(code, 0, err)
        self.assertIn("skills/a.md", out)
        self.assertIn("UIGridLayout", out)

    def test_build_index(self) -> None:
        code, out, err = self.run_cli("--root", self.root, "--build-index")
        self.assertEqual(code, 0, err)
        self.assertIn("chunks:", out)
        self.assertTrue((self.root / "rag" / "index" / "index.json").exists())

    def test_one_shot_with_fake_ollama(self) -> None:
        code, out, err = self.run_cli(
            "--root", self.root,
            "--ollama-url", self.fake.url,
            "--no-intent",
            "faz um script",
        )
        self.assertEqual(code, 0, err)
        self.assertIn("Fake reply", out)

    def test_one_shot_json(self) -> None:
        code, out, err = self.run_cli(
            "--root", self.root,
            "--ollama-url", self.fake.url,
            "--no-intent",
            "--json",
            "faz um script",
        )
        self.assertEqual(code, 0, err)
        payload = json.loads(out)
        self.assertEqual(payload["reply"], "Fake reply")
        self.assertIn("sources", payload)

    def test_intent_with_synthetic_model(self) -> None:
        parameters = write_synthetic_parameter(self.root / "parameter", class0_boost=True)
        code, out, err = self.run_cli(
            "--root", self.root,
            "--parameter-dir", parameters,
            "--intent", "qualquer texto",
        )
        self.assertEqual(code, 0, err)
        self.assertIn("gerar_codigo", out)
        self.assertIn("model", out)

    def test_banner_on_stderr_with_json(self) -> None:
        code, out, err = self.run_cli(
            "--root", self.root,
            "--ollama-url", self.fake.url,
            "--no-intent",
            "--json",
            "--banner",
            "faz um script",
        )
        self.assertEqual(code, 0, err)
        payload = json.loads(out)
        self.assertEqual(payload["reply"], "Fake reply")
        self.assertIn("____", err)
        self.assertIn("⢀", err)

    def test_helper_and_skills(self) -> None:
        code, out, err = self.run_cli("--helper")
        self.assertEqual(code, 0, err)
        self.assertIn("Helper Center", out)
        self.assertIn("loadstring", out)

        code, out, err = self.run_cli("--skills")
        self.assertEqual(code, 0, err)
        self.assertIn("helper_center", out)

        code, out, err = self.run_cli("--skill", "helper_center")
        self.assertEqual(code, 0, err)
        self.assertIn("Helper Center", out)

    def test_manifest_builds_scoped_index(self) -> None:
        code, out, err = self.run_cli("--root", self.root, "--manifest")
        self.assertEqual(code, 0, err)
        self.assertIn("manifest:", out)
        self.assertTrue((self.root / "daemons/watch/context_manifest.json").is_file())

    def test_model_tier_and_chain(self) -> None:
        catalog = load_catalog(REPO_ROOT / "config" / "models.json")
        code, out, err = self.run_cli(
            "--root", self.root,
            "--ollama-url", self.fake.url,
            "--no-intent",
            "--model-tier", "cheap",
            "hello",
        )
        self.assertEqual(code, 0, err)
        self.assertIn(fake_model := self.fake.requests[-1]["model"], [m.id for m in catalog.tiers["cheap"]])

        code, out, err = self.run_cli(
            "--root", self.root,
            "--ollama-url", self.fake.url,
            "--no-intent",
            "--model-chain", "llama3.2:1b,qwen2.5-coder:7b",
            "hello",
        )
        self.assertEqual(code, 0, err)
        self.assertEqual(self.fake.requests[-1]["model"], "llama3.2:1b")

    def test_gateway_alias_in_help(self) -> None:
        help_text = build_parser().format_help()
        self.assertIn("--gateway", help_text)
        self.assertIn("--banner", help_text)


if __name__ == "__main__":
    unittest.main()