#!/usr/bin/env python3
"""Tests for the HTTP bridge used by Luau."""

from __future__ import annotations

import json
import unittest
import urllib.error
import urllib.request
from pathlib import Path
from tempfile import TemporaryDirectory

from ghostcode_ai.assistant import LocalAssistant
from ghostcode_ai.client import OllamaClient
from ghostcode_ai.rag import RagIndex
from ghostcode_ai.server import GhostServer
from tests.helpers import FakeOllama, make_project


class StubRouter:
    def __init__(self, intent: str = "gerar_codigo") -> None:
        self.intent = intent

    def predict(self, text: str) -> tuple[str, float, str]:
        return self.intent, 0.9, "test"

    def status(self) -> dict:
        return {"ready": True, "source": "test"}


def request(base: str, method: str, path: str, payload: dict | None = None, token: str | None = None):
    data = None if payload is None else json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        base + path,
        data=data,
        method=method,
        headers={"Content-Type": "application/json"},
    )
    if token is not None:
        req.add_header("X-GhostCode-Token", token)
    try:
        with urllib.request.urlopen(req, timeout=5) as response:
            body = response.read()
            return response.status, json.loads(body) if body else {}
    except urllib.error.HTTPError as exc:
        body = exc.read()
        return exc.code, json.loads(body) if body else {}


class ServerTests(unittest.TestCase):
    def setUp(self) -> None:
        self._temp = TemporaryDirectory()
        self.root = Path(self._temp.name)
        make_project(self.root)
        self.rag = RagIndex.build(self.root)
        self.fake = FakeOllama()
        self.assistant = LocalAssistant(
            client=OllamaClient(self.fake.url, timeout=5),
            router=StubRouter(),
            rag=self.rag,
            root=self.root,
        )
        self.server = GhostServer(self.assistant, port=0).start()
        self.base = f"http://127.0.0.1:{self.server.port_number}"

    def tearDown(self) -> None:
        self.server.stop()
        self.fake.close()
        self._temp.cleanup()

    def test_health(self) -> None:
        status, payload = request(self.base, "GET", "/api/health")
        self.assertEqual(status, 200)
        self.assertTrue(payload["ok"])
        self.assertTrue(payload["ollama"]["running"])
        self.assertIn("fake:latest", payload["ollama"]["models"])
        self.assertGreater(payload["rag"]["chunks"], 0)
        self.assertTrue(payload["intent"]["ready"])

    def test_api_chat(self) -> None:
        status, payload = request(
            self.base,
            "POST",
            "/api/chat",
            {"message": "faz um script com UIGridLayout"},
        )
        self.assertEqual(status, 200)
        self.assertTrue(payload["ok"])
        self.assertEqual(payload["reply"], "Fake reply")
        self.assertEqual(payload["intent"], "gerar_codigo")
        self.assertTrue(payload["rag_used"])
        self.assertIn("skills/a.md", payload["sources"])

    def test_openai_compatible_chat(self) -> None:
        status, payload = request(
            self.base,
            "POST",
            "/v1/chat/completions",
            {
                "model": "fake-model",
                "messages": [{"role": "user", "content": "faz um script"}],
                "temperature": 0.2,
                "max_tokens": 128,
            },
        )
        self.assertEqual(status, 200)
        self.assertEqual(payload["model"], "fake-model")
        self.assertEqual(payload["choices"][0]["message"]["content"], "Fake reply")
        self.assertEqual(payload["choices"][0]["finish_reason"], "stop")

    def test_intent_endpoint(self) -> None:
        status, payload = request(self.base, "POST", "/api/intent", {"text": "oi"})
        self.assertEqual(status, 200)
        self.assertEqual(payload["intent"], "gerar_codigo")
        self.assertEqual(payload["source"], "test")

    def test_rag_endpoint(self) -> None:
        status, payload = request(self.base, "GET", "/api/rag?q=UIGridLayout&k=2")
        self.assertEqual(status, 200)
        self.assertTrue(payload["results"])
        self.assertEqual(payload["results"][0]["source"], "skills/a.md")

    def test_validation_errors(self) -> None:
        status, payload = request(self.base, "POST", "/api/chat", {})
        self.assertEqual(status, 400)
        self.assertFalse(payload["ok"])

        status, payload = request(self.base, "GET", "/api/rag")
        self.assertEqual(status, 400)

    def test_not_found(self) -> None:
        status, payload = request(self.base, "GET", "/nope")
        self.assertEqual(status, 404)
        self.assertFalse(payload["ok"])

    def test_index_page_has_art_and_chat(self) -> None:
        with urllib.request.urlopen(self.base + "/", timeout=5) as response:
            status = response.status
            page = response.read().decode("utf-8")
        self.assertEqual(status, 200)
        self.assertIn("GhostCode Local AI Gateway", page)
        self.assertIn('<pre id="art">', page)
        self.assertIn("Chat", page)
        self.assertIn("____", page)

    def test_token_auth(self) -> None:
        server = GhostServer(self.assistant, port=0, token="secret").start()
        base = f"http://127.0.0.1:{server.port_number}"
        try:
            status, _ = request(base, "POST", "/api/chat", {"message": "oi"})
            self.assertEqual(status, 401)

            status, payload = request(
                base,
                "POST",
                "/api/chat",
                {"message": "oi"},
                token="secret",
            )
            self.assertEqual(status, 200)
            self.assertTrue(payload["ok"])
        finally:
            server.stop()


if __name__ == "__main__":
    unittest.main()