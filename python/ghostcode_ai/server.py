#!/usr/bin/env python3
"""Optional HTTP bridge so Luau (Roblox or Lune) can call the local assistant.

Standard library only. Binds to 127.0.0.1 by default; pass --host 0.0.0.0 only
on a trusted network and set a token.
"""

from __future__ import annotations

import html
import json
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any
from urllib.parse import parse_qs, urlparse

from .art import BANNER, GHOST
from .assistant import LocalAssistant
from .client import OllamaError

MAX_BODY = 2_000_000

INDEX_HTML = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>GhostCode Local AI Gateway</title>
<style>
  body { font-family: system-ui, sans-serif; max-width: 860px; margin: 32px auto; padding: 0 18px; background: #0b0f14; color: #f4f7fa; }
  h1 { font-size: 22px; }
  h2 { font-size: 18px; margin-top: 24px; }
  code, pre { font-family: ui-monospace, Menlo, Consolas, monospace; }
  pre { background: #111820; border: 1px solid #243040; padding: 12px; overflow: auto; }
  textarea, input { width: 100%; box-sizing: border-box; background: #111820; color: #f4f7fa; border: 1px solid #243040; padding: 8px; font: inherit; }
  button { background: #2563eb; color: white; border: 0; padding: 8px 14px; margin-top: 8px; cursor: pointer; }
  li { margin: 6px 0; }
  a { color: #7aa7ff; }
</style>
</head>
<body>
  <h1>GhostCode Local AI Gateway</h1>
  <pre id="art">__ART__</pre>
  <p>Offline AI gateway: answers come from a local Ollama model. Keep this on localhost unless you set a token.</p>

  <h2>Chat</h2>
  <textarea id="prompt" rows="3" placeholder="Ask GhostCode..."></textarea>
  <p>Token (optional, only if the gateway was started with <code>--token</code>): <input id="token" size="30" placeholder="token"></p>
  <button id="send">Send</button>
  <pre id="reply"></pre>

  <h2>Endpoints</h2>
  <ul>
    <li><code>POST /v1/chat/completions</code> — OpenAI-compatible chat</li>
    <li><code>POST /api/chat</code> — native <code>{"messages": [...]}</code> or <code>{"message": "..."}</code></li>
    <li><code>GET /api/models</code>, <code>GET /v1/models</code></li>
    <li><code>POST /api/intent</code> — classify a message</li>
    <li><code>GET /api/rag?q=...&amp;k=3</code> — retrieve project notes</li>
  </ul>
  <p>Start the server with <code>python run_ai.py --gateway</code> from the <code>python/</code> folder.</p>
  <script>
    document.getElementById('send').addEventListener('click', async () => {
      const prompt = document.getElementById('prompt').value.trim();
      const reply = document.getElementById('reply');
      if (!prompt) { reply.textContent = 'Type a message first.'; return; }
      const headers = {'Content-Type': 'application/json'};
      const token = document.getElementById('token').value.trim();
      if (token) headers['X-GhostCode-Token'] = token;
      reply.textContent = 'Thinking...';
      try {
        const res = await fetch('/api/chat', {
          method: 'POST',
          headers,
          body: JSON.stringify({message: prompt})
        });
        const data = await res.json();
        reply.textContent = data.reply || data.error || ('HTTP ' + res.status);
      } catch (err) {
        reply.textContent = String(err);
      }
    });
  </script>
</body>
</html>
"""


def index_page() -> str:
    art = html.escape(BANNER) + "\n" + html.escape(GHOST)
    return INDEX_HTML.replace("__ART__", art)


class GhostServer:
    def __init__(
        self,
        assistant: LocalAssistant,
        host: str = "127.0.0.1",
        port: int = 8765,
        token: str = "",
    ) -> None:
        self.assistant = assistant
        self.host = host
        self.token = token
        self.httpd = ThreadingHTTPServer((host, port), self._make_handler())
        self.httpd.daemon_threads = True
        self._thread: threading.Thread | None = None

    @property
    def port_number(self) -> int:
        return int(self.httpd.server_address[1])

    def _make_handler(self) -> type[BaseHTTPRequestHandler]:
        server = self

        class Handler(BaseHTTPRequestHandler):
            server_version = "GhostCodeLocalAI/0.1"
            sys_version = ""

            def do_GET(self) -> None:
                server._dispatch(self, "GET")

            def do_POST(self) -> None:
                server._dispatch(self, "POST")

            def do_OPTIONS(self) -> None:
                server._dispatch(self, "OPTIONS")

            def log_message(self, format: str, *args: Any) -> None:
                print(f"[ghostcode-ai] {self.address_string()} {format % args}", file=sys.stderr)

            def _cors_headers(self) -> None:
                self.send_header("Access-Control-Allow-Origin", "*")
                self.send_header("Access-Control-Allow-Headers", "Content-Type, Authorization, X-GhostCode-Token")
                self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")

            def _send(self, status: int, payload: Any, *, body: bool = True) -> None:
                data = b"" if payload is None else json.dumps(payload, ensure_ascii=False).encode("utf-8")
                self.send_response(status)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("Content-Length", str(len(data)))
                self._cors_headers()
                self.end_headers()
                if body and self.command != "HEAD":
                    self.wfile.write(data)

            def _authorized(self) -> bool:
                if not server.token:
                    return True
                auth = self.headers.get("Authorization", "")
                token = auth[7:] if auth.startswith("Bearer ") else self.headers.get("X-GhostCode-Token", "")
                return token == server.token

            def _read_json(self) -> dict[str, Any]:
                try:
                    length = int(self.headers.get("Content-Length") or 0)
                except ValueError as exc:
                    raise ValueError("invalid Content-Length") from exc
                if length > MAX_BODY:
                    raise ValueError("request body too large")
                if length == 0:
                    return {}
                raw = self.rfile.read(length)
                try:
                    data = json.loads(raw or b"{}")
                except Exception as exc:
                    raise ValueError("invalid JSON body") from exc
                if not isinstance(data, dict):
                    raise ValueError("JSON body must be an object")
                return data

        return Handler

    @staticmethod
    def _split_prompt(messages: Any) -> tuple[str, list[dict[str, str]]] | None:
        if not isinstance(messages, list) or not messages:
            return None
        history: list[dict[str, str]] = []
        for message in messages[:-1]:
            if not isinstance(message, dict):
                continue
            role = message.get("role")
            content = message.get("content")
            if role in ("user", "assistant") and isinstance(content, str):
                history.append({"role": role, "content": content})
        last = messages[-1]
        if not isinstance(last, dict):
            return None
        if last.get("role") != "user" or not isinstance(last.get("content"), str):
            return None
        return last["content"], history

    def _ollama_models(self) -> tuple[list[str], bool]:
        try:
            return self.assistant.client.list_models(), True
        except OllamaError:
            return [], False

    def _dispatch(self, handler: Any, method: str) -> None:
        parsed = urlparse(handler.path)
        path = parsed.path
        query = parse_qs(parsed.query)

        if method == "OPTIONS":
            handler.send_response(204)
            handler.send_header("Content-Length", "0")
            handler._cors_headers()
            handler.end_headers()
            return

        if not handler._authorized():
            handler._send(401, {"ok": False, "error": "Unauthorized"})
            return

        try:
            if path == "/" and method == "GET":
                body = index_page().encode("utf-8")
                handler.send_response(200)
                handler.send_header("Content-Type", "text/html; charset=utf-8")
                handler.send_header("Content-Length", str(len(body)))
                handler._cors_headers()
                handler.end_headers()
                handler.wfile.write(body)
                return

            if path == "/api/health" and method == "GET":
                models, running = self._ollama_models()
                handler._send(200, {
                    "ok": True,
                    "model": self.assistant.model,
                    "ollama": {"running": running, "models": models},
                    "intent": self.assistant.router.status(),
                    "rag": {"chunks": len(self.assistant.rag.chunks)} if self.assistant.rag else None,
                })
                return

            if path == "/api/models" and method == "GET":
                models, running = self._ollama_models()
                handler._send(200, {
                    "ok": True,
                    "ollama": running,
                    "models": [{"name": model} for model in models],
                })
                return

            if path == "/v1/models" and method == "GET":
                models, _ = self._ollama_models()
                handler._send(200, {
                    "object": "list",
                    "data": [
                        {"id": model, "object": "model", "created": 0, "owned_by": "ghostcode"}
                        for model in models
                    ],
                })
                return

            if path == "/api/intent" and method == "POST":
                data = handler._read_json()
                text = data.get("text") or data.get("message")
                if not isinstance(text, str) or not text.strip():
                    raise ValueError("text is required")
                intent, confidence, source = self.assistant.router.predict(text)
                handler._send(200, {
                    "ok": True,
                    "intent": intent,
                    "confidence": confidence,
                    "source": source,
                    "status": self.assistant.router.status(),
                })
                return

            if path == "/api/rag" and method == "GET":
                if self.assistant.rag is None:
                    raise ValueError("RAG is disabled")
                params = parse_qs(parsed.query)
                query = params.get("q", [""])[0]
                if not query.strip():
                    raise ValueError("q is required")
                try:
                    k = int(params.get("k", ["3"])[0])
                except ValueError as exc:
                    raise ValueError("k must be an integer") from exc
                results = self.assistant.rag.search(query, k=max(0, k))
                handler._send(200, {
                    "ok": True,
                    "query": query,
                    "results": [
                        {
                            "source": result.chunk.source,
                            "heading": result.chunk.heading,
                            "text": result.chunk.text,
                            "score": round(result.score, 6),
                        }
                        for result in results
                    ],
                })
                return

            if path == "/api/chat" and method == "POST":
                data = handler._read_json()
                prompt = None
                history: list[dict[str, str]] = []
                if isinstance(data.get("messages"), list):
                    split = self._split_prompt(data["messages"])
                    if split is not None:
                        prompt, history = split
                if prompt is None and isinstance(data.get("message"), str):
                    prompt = data["message"]
                if not prompt:
                    raise ValueError("provide a user message, or messages ending with a user message")
                answer = self.assistant.ask_ex(prompt, history)
                handler._send(200, {
                    "ok": True,
                    "reply": answer.reply,
                    "intent": answer.intent,
                    "intent_confidence": answer.intent_confidence,
                    "intent_source": answer.intent_source,
                    "rag_used": answer.rag_used,
                    "sources": answer.sources,
                })
                return

            if path == "/v1/chat/completions" and method == "POST":
                data = handler._read_json()
                split = self._split_prompt(data.get("messages"))
                if split is None:
                    raise ValueError("messages must end with a user message")
                prompt, history = split
                model = str(data.get("model") or self.assistant.model)
                try:
                    temperature = float(data.get("temperature", self.assistant.temperature))
                    max_tokens = int(data.get("max_tokens") or data.get("maxTokens") or self.assistant.max_tokens)
                except (TypeError, ValueError) as exc:
                    raise ValueError("temperature/max_tokens must be numeric") from exc
                answer = self.assistant.ask_ex(
                    prompt,
                    history,
                    temperature=temperature,
                    max_tokens=max_tokens,
                )
                created = int(time.time())
                handler._send(200, {
                    "id": f"chatcmpl-{created}",
                    "object": "chat.completion",
                    "created": created,
                    "model": model,
                    "choices": [{
                        "index": 0,
                        "message": {"role": "assistant", "content": answer.reply},
                        "finish_reason": "stop",
                    }],
                })
                return

            handler._send(404, {"ok": False, "error": "not found"})
        except ValueError as exc:
            handler._send(400, {"ok": False, "error": str(exc)})
        except Exception as exc:  # pragma: no cover - defensive
            handler._send(500, {"ok": False, "error": str(exc)})

    def start(self) -> "GhostServer":
        self._thread = threading.Thread(target=self.httpd.serve_forever, daemon=True)
        self._thread.start()
        return self

    def stop(self) -> None:
        if self._thread is not None and self._thread.is_alive():
            self.httpd.shutdown()
            self._thread.join(timeout=5)
        self.httpd.server_close()

    def serve_forever(self) -> None:
        try:
            self.httpd.serve_forever()
        finally:
            self.httpd.server_close()