#!/usr/bin/env python3
"""Tests for the stdlib Ollama client."""

from __future__ import annotations

import unittest

from ghostcode_ai.client import OllamaClient, OllamaError
from tests.helpers import FakeOllama


class ClientTests(unittest.TestCase):
    def setUp(self) -> None:
        self.fake = FakeOllama()
        self.client = OllamaClient(self.fake.url, timeout=5)

    def tearDown(self) -> None:
        self.fake.close()

    def test_list_models(self) -> None:
        self.assertEqual(self.client.list_models(), ["fake:latest"])

    def test_chat_sends_expected_payload(self) -> None:
        reply = self.client.chat(
            [{"role": "user", "content": "hello"}],
            model="test-model",
            temperature=0.7,
            max_tokens=64,
        )
        self.assertEqual(reply, "Fake reply")
        payload = self.fake.requests[-1]
        self.assertEqual(payload["model"], "test-model")
        self.assertEqual(payload["messages"], [{"role": "user", "content": "hello"}])
        self.assertFalse(payload["stream"])
        self.assertEqual(payload["options"]["temperature"], 0.7)
        self.assertEqual(payload["options"]["num_predict"], 64)

    def test_http_error_raises(self) -> None:
        self.fake.fail_status = 500
        with self.assertRaises(OllamaError) as context:
            self.client.chat([{"role": "user", "content": "hello"}], model="m")
        self.assertIn("HTTP 500", str(context.exception))

    def test_is_available_false_when_closed(self) -> None:
        client = OllamaClient("http://127.0.0.1:1", timeout=1)
        self.assertFalse(client.is_available())


if __name__ == "__main__":
    unittest.main()