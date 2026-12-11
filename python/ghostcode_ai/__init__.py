#!/usr/bin/env python3
"""GhostCode local AI package.

Zero third-party dependencies. Ollama does the generation; the bundled MLP
(optionally) routes the intent; BM25 over skills/ supplies project notes.
"""

from .assistant import Answer, LocalAssistant
from .client import OllamaClient, OllamaError
from .intent import IntentModel, IntentRouter, ModelStatus, fallback_predict
from .paths import (
    DEFAULT_MODEL,
    DEFAULT_OLLAMA_URL,
    INDEX_PATH,
    PARAMETER_DIR,
    PYTHON_DIR,
    REPO_ROOT,
)
from .rag import RagIndex, Result, load_or_build

__version__ = "0.1.0"

__all__ = [
    "Answer",
    "DEFAULT_MODEL",
    "DEFAULT_OLLAMA_URL",
    "INDEX_PATH",
    "IntentModel",
    "IntentRouter",
    "LocalAssistant",
    "ModelStatus",
    "OllamaClient",
    "OllamaError",
    "PARAMETER_DIR",
    "PYTHON_DIR",
    "RagIndex",
    "REPO_ROOT",
    "Result",
    "fallback_predict",
    "load_or_build",
]