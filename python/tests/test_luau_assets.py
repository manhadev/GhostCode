#!/usr/bin/env python3
"""Static checks for the Luau entry, intro art and helper client."""

from __future__ import annotations

import unittest

from ghostcode_ai.paths import REPO_ROOT


class LuauAssetTests(unittest.TestCase):
    def test_entry_builds_intro_art_and_helper_client(self) -> None:
        root = REPO_ROOT
        entry = (root / "src/GhostCodeAI.lua.txt").read_text(encoding="utf-8")
        bundle = (root / "src/loadstring/GhostCodeAI.luau").read_text(encoding="utf-8")
        intro = (root / "src/ui/intro.lua").read_text(encoding="utf-8")
        helper = (root / "luau/src/helper_center_client.lua").read_text(encoding="utf-8")
        example = (root / "luau/examples/helper_center_loadstring.luau").read_text(encoding="utf-8")

        self.assertIn("src/core/art.lua", entry)
        self.assertIn("src/ui/intro.lua", entry)
        self.assertIn("ArtMod.print()", entry)
        self.assertIn("IntroMod.show", entry)
        self.assertIn("/intro - replay", entry)
        self.assertIn("Thanks for using ghostcode", intro)
        self.assertIn("M.show", intro)
        self.assertIn("/api/chat", helper)
        self.assertIn("CONFIG", example)
        self.assertIn("helper_center_client.lua", example)
        self.assertIn("M[\"src/ui/intro.lua\"]", bundle)
        self.assertIn("Thanks for using ghostcode", bundle)


if __name__ == "__main__":
    unittest.main()