#!/usr/bin/env python3
"""Minimal Ollama client using only the standard library."""

from __future__ import annotations

import json
import urllib.error
import urllib.request
from typing import Any, Mapping, Sequence


class OllamaError(RuntimeError):
    """Ollama is unreachable, refused the request, or returned a bad payload."""


class OllamaClient:
    def __init__(
        self,
        base_url: str = "http://127.0.0.1:11434",
        timeout: float = 120.0,
    ) -> None:
        self.base_url = base_url.rstrip("/")
        self.timeout = float(timeout)

    def _request(self, method: str, path: str, payload: Mapping[str, Any] | None = None) -> Any:
        data = None
        headers = {"Accept": "application/json"}
        if payload is not None:
            data = json.dumps(payload).encode("utf-8")
            headers["Content-Type"] = "application/json"

        request = urllib.request.Request(
            self.base_url + path,
            data=data,
            headers=headers,
            method=method,
        )

        try:
            with urllib.request.urlopen(request, timeout=self.timeout) as response:
                raw = response.read()
        except urllib.error.HTTPError as exc:
            detail = exc.read().decode("utf-8", "replace")[:1000]
            raise OllamaError(f"Ollama HTTP {exc.code}: {detail}") from exc
        except urllib.error.URLError as exc:
            reason = getattr(exc, "reason", exc)
            raise OllamaError(f"Cannot reach Ollama at {self.base_url}: {reason}") from exc
        except TimeoutError as exc:
            raise OllamaError(f"Ollama timed out after {self.timeout:g}s") from exc

        try:
            parsed = json.loads(raw)
        except Exception as exc:
            raise OllamaError("Ollama returned invalid JSON") from exc

        if isinstance(parsed, dict) and parsed.get("error"):
            raise OllamaError(str(parsed["error"]))
        return parsed

    def list_models(self) -> list[str]:
        data = self._request("GET", "/api/tags")
        models: list[str] = []
        for item in data.get("models") or []:
            name = item.get("name") or item.get("model")
            if name:
                models.append(str(name))
        return list(dict.fromkeys(models))

    def chat(
        self,
        messages: Sequence[Mapping[str, str]],
        model: str,
        temperature: float = 0.3,
        max_tokens: int = 512,
    ) -> str:
        if not messages:
            raise ValueError("messages must contain at least one message")

        payload = {
            "model": model,
            "messages": list(messages),
            "stream": False,
            "options": {
                "temperature": float(temperature),
                "num_predict": int(max_tokens),
            },
        }
        data = self._request("POST", "/api/chat", payload)
        message = data.get("message") or {}
        content = message.get("content")
        if not isinstance(content, str):
            raise OllamaError("Ollama response did not contain message.content")
        return content

    def is_available(self) -> bool:
        try:
            self._request("GET", "/api/tags")
        except OllamaError:
            return False
        return True