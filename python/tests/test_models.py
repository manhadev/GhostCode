#!/usr/bin/env python3
"""Tests for model tiers, routing, compression and cost estimates."""

from __future__ import annotations

import unittest

from ghostcode_ai.models import (
    budget_report,
    choose_model,
    compress_prompt,
    cost_for,
    estimate_tokens,
    fallback_chain,
    load_catalog,
)
from ghostcode_ai.paths import REPO_ROOT


class ModelTests(unittest.TestCase):
    def setUp(self) -> None:
        self.catalog = load_catalog(REPO_ROOT / "config" / "models.json")

    def test_catalog_has_tiers(self) -> None:
        self.assertEqual(set(self.catalog.tiers), {"cheap", "balanced", "power"})
        self.assertTrue(self.catalog.tiers["cheap"])
        self.assertTrue(self.catalog.tiers["balanced"])
        self.assertTrue(self.catalog.tiers["power"])

    def test_choose_tier(self) -> None:
        cheap = choose_model("short", tier="cheap", catalog=self.catalog)
        self.assertIn(cheap, [model.id for model in self.catalog.tiers["cheap"]])
        power = choose_model("x" * 7000, tier="power", catalog=self.catalog)
        self.assertIn(power, [model.id for model in self.catalog.tiers["power"]])

    def test_choose_heuristic(self) -> None:
        self.assertIn(
            choose_model("what is a RemoteEvent?", catalog=self.catalog),
            [model.id for model in self.catalog.tiers["cheap"]],
        )
        self.assertIn(
            choose_model("x" * 7000, catalog=self.catalog),
            [model.id for model in self.catalog.tiers["power"]],
        )

    def test_fallback_chain(self) -> None:
        chain = fallback_chain("llama3.2:1b", self.catalog, limit=3)
        self.assertEqual(chain[0], "llama3.2:1b")
        self.assertGreaterEqual(len(chain), 2)

    def test_compress_prompt(self) -> None:
        text = "HEAD" + ("middle\n" * 5000) + "TAIL"
        compressed = compress_prompt(text, max_chars=1000, head_chars=200, tail_chars=200)
        self.assertLess(len(compressed), len(text))
        self.assertIn("middle trimmed", compressed)
        self.assertTrue(compressed.startswith("HEAD"))

    def test_tokens_and_cost(self) -> None:
        model = self.catalog.get("gpt-4o-mini")
        self.assertIsNotNone(model)
        self.assertGreater(estimate_tokens("hello world"), 0)
        self.assertGreater(cost_for(model, 1000, 1000), 0)
        report = budget_report(model, 1000, 1000)
        self.assertIn("estimated_cost_usd", report)
        self.assertTrue(report["fits_context"])


if __name__ == "__main__":
    unittest.main()