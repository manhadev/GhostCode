#!/usr/bin/env python3
"""Tests for the assistant orchestration (RAG, intent, history, errors)."""

from __future__ import annotations

import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from ghostcode_ai.assistant import LocalAssistant
from ghostcode_ai.client import OllamaClient, OllamaError
from ghostcode_ai.rag import RagIndex
from tests.helpers import FakeOllama, make_project


class StubRouter:
    def __init__(self, intent: str = "gerar_codigo") -> None:
        self.intent = intent

    def predict(self, text: str) -> tuple[str, float, str]:
        return self.intent, 0.9, "test"

    def status(self) -> dict:
        return {"ready": True, "source": "test"}


class AssistantTests(unittest.TestCase):
    def setUp(self) -> None:
        self._temp = TemporaryDirectory()
        self.root = Path(self._temp.name)
        make_project(self.root)
        self.rag = RagIndex.build(self.root)
        self.fake = FakeOllama()

    def tearDown(self) -> None:
        self.fake.close()
        self._temp.cleanup()

    def _assistant(self, **kwargs) -> LocalAssistant:
        options = dict(
            client=OllamaClient(self.fake.url, timeout=5),
            router=StubRouter(),
            rag=self.rag,
            root=self.root,
        )
        options.update(kwargs)
        return LocalAssistant(**options)

    def test_rag_is_injected_into_the_system_prompt(self) -> None:
        self.fake.reply = "CODE"
        assistant = self._assistant()
        answer = assistant.ask_ex("faz um script com UIGridLayout")

        self.assertEqual(answer.reply, "CODE")
        self.assertTrue(answer.rag_used)
        self.assertIn("skills/a.md", answer.sources)

        messages = self.fake.requests[-1]["messages"]
        self.assertEqual(messages[0]["role"], "system")
        self.assertIn("Project notes", messages[0]["content"])
        self.assertIn("UIGridLayout", messages[0]["content"])
        self.assertEqual(messages[-1], {"role": "user", "content": "faz um script com UIGridLayout"})

    def test_conversation_skips_rag(self) -> None:
        assistant = self._assistant(router=StubRouter("conversa"))
        answer = assistant.ask_ex("oi, tudo bem?")

        self.assertFalse(answer.rag_used)
        self.assertEqual(answer.sources, [])
        self.assertNotIn("Project notes", self.fake.requests[-1]["messages"][0]["content"])

    def test_history_is_capped(self) -> None:
        assistant = self._assistant(history_limit=3)
        history = [
            {"role": "user" if index % 2 == 0 else "assistant", "content": f"m{index}"}
            for index in range(10)
        ]
        assistant.ask_ex("nova", history)

        messages = self.fake.requests[-1]["messages"]
        self.assertEqual(len(messages), 1 + 3 + 1)
        self.assertEqual(messages[-2]["content"], "m9")
        self.assertEqual(messages[-1]["content"], "nova")

    def test_ask_returns_reply(self) -> None:
        self.fake.reply = "Hello from fake"
        self.assertEqual(self._assistant().ask("oi"), "Hello from fake")

    def test_rag_can_be_disabled(self) -> None:
        assistant = self._assistant(use_rag=False)
        answer = assistant.ask_ex("faz um script")
        self.assertFalse(answer.rag_used)
        self.assertNotIn("Project notes", self.fake.requests[-1]["messages"][0]["content"])

    def test_ollama_error_propagates(self) -> None:
        assistant = LocalAssistant(
            client=OllamaClient("http://127.0.0.1:1", timeout=1),
            router=StubRouter(),
            rag=self.rag,
            root=self.root,
        )
        with self.assertRaises(OllamaError):
            assistant.ask("oi")


if __name__ == "__main__":
    unittest.main()