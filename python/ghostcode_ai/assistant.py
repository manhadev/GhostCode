#!/usr/bin/env python3
"""High-level assistant: intent routing + RAG + Ollama generation."""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Mapping, Sequence

from .client import OllamaClient
from .intent import IntentRouter
from .paths import (
    DEFAULT_MODEL,
    DEFAULT_OLLAMA_URL,
    INDEX_PATH,
    PARAMETER_DIR,
    REPO_ROOT,
)
from .rag import RagIndex, Result, load_or_build

SYSTEM_PROMPT = (
    "You are GhostCode, an AI assistant for a Roblox Luau project. "
    "Answer in the language the user used (Portuguese or English). "
    "Use the supplied project notes only when they are relevant; do not invent APIs. "
    "When the user asks for code, return one Luau code block with runnable code."
)


@dataclass
class Answer:
    reply: str
    intent: str
    intent_confidence: float
    intent_source: str
    rag_used: bool
    sources: list[str] = field(default_factory=list)
    model: str = ""


class LocalAssistant:
    def __init__(
        self,
        model: str = DEFAULT_MODEL,
        ollama_url: str = DEFAULT_OLLAMA_URL,
        root: str | Path | None = None,
        parameter_dir: str | Path | None = None,
        index_path: str | Path | None = None,
        k: int = 3,
        use_rag: bool = True,
        use_intent: bool = True,
        history_limit: int = 12,
        temperature: float = 0.3,
        max_tokens: int = 512,
        timeout: float = 120.0,
        client: OllamaClient | None = None,
        router: IntentRouter | None = None,
        rag: RagIndex | None = None,
        model_chain: Sequence[str] | None = None,
    ) -> None:
        self.root = Path(root).resolve() if root is not None else REPO_ROOT
        self.model = model
        self.model_chain = [item for item in (model_chain or []) if item]
        self.k = max(0, k)
        self.use_rag = use_rag
        self.use_intent = use_intent
        self.history_limit = max(0, history_limit)
        self.temperature = temperature
        self.max_tokens = max_tokens
        self.client = client or OllamaClient(ollama_url, timeout)

        if router is not None:
            self.router = router
        else:
            self.router = IntentRouter.load(Path(parameter_dir) if parameter_dir else PARAMETER_DIR)

        self.rag = rag
        if use_rag and self.rag is None:
            if index_path is not None:
                target = Path(index_path)
            elif self.root == REPO_ROOT:
                target = INDEX_PATH
            else:
                target = self.root / "rag" / "index" / "index.json"
            self.rag = load_or_build(self.root, target)

    def ask_ex(
        self,
        prompt: str,
        history: Sequence[Mapping[str, str]] | None = None,
        temperature: float | None = None,
        max_tokens: int | None = None,
    ) -> Answer:
        if not isinstance(prompt, str) or not prompt.strip():
            raise ValueError("prompt must be a non-empty string")

        temperature = self.temperature if temperature is None else temperature
        max_tokens = self.max_tokens if max_tokens is None else max_tokens

        if self.use_intent:
            intent, confidence, source = self.router.predict(prompt)
        else:
            intent, confidence, source = "conversa", 0.0, "off"

        results: list[Result] = []
        rag = self.rag
        if self.use_rag and rag is not None and intent != "conversa":
            results = rag.search(prompt, k=self.k)

        system = SYSTEM_PROMPT
        if results:
            system += "\n\nProject notes (use only if relevant):\n" + rag.format_context(results)
        if self.use_intent:
            system += f"\n\nRequest type: {intent}."

        safe_history: list[Mapping[str, str]] = []
        for message in history or []:
            role = message.get("role")
            content = message.get("content")
            if role in ("user", "assistant") and isinstance(content, str):
                safe_history.append({"role": role, "content": content})
        safe_history = safe_history[-self.history_limit :] if self.history_limit else []

        messages: list[dict[str, str]] = [{"role": "system", "content": system}]
        messages.extend(dict(message) for message in safe_history)
        messages.append({"role": "user", "content": prompt})

        models = self.model_chain or [self.model]
        last_error: Exception | None = None
        for index, model in enumerate(models):
            try:
                reply = self.client.chat(
                    messages,
                    model=model,
                    temperature=temperature,
                    max_tokens=max_tokens,
                )
            except Exception as exc:
                last_error = exc
                if index < len(models) - 1:
                    continue
                raise
            self.model = model
            return Answer(
                reply=reply,
                intent=intent,
                intent_confidence=confidence,
                intent_source=source,
                rag_used=bool(results),
                sources=list(dict.fromkeys(result.chunk.source for result in results)),
                model=model,
            )
        raise last_error if last_error is not None else RuntimeError("no model available")

    def ask(
        self,
        prompt: str,
        history: Sequence[Mapping[str, str]] | None = None,
    ) -> str:
        return self.ask_ex(prompt, history).reply