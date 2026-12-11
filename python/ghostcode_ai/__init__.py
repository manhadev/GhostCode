#!/usr/bin/env python3
"""GhostCode local AI package.

Zero third-party dependencies. Ollama does the generation; the bundled MLP
(optionally) routes the intent; BM25 over skills/ supplies project notes.
"""

from .assistant import Answer, LocalAssistant
from .autonomy import AutonomousAgent, AutonomyReport
from .client import OllamaClient, OllamaError
from .intent import IntentModel, IntentRouter, ModelStatus, fallback_predict
from .models import (
    ModelCatalog,
    ModelSpec,
    budget_report,
    choose_model,
    compress_prompt,
    cost_for,
    estimate_tokens,
    fallback_chain,
    load_catalog,
)
from .paths import (
    DEFAULT_MODEL,
    DEFAULT_OLLAMA_URL,
    INDEX_PATH,
    PARAMETER_DIR,
    PYTHON_DIR,
    REPO_ROOT,
)
from .rag import RagIndex, Result, load_or_build
from .skills import Skill, SkillRegistry
from .tools import ReadOnlyTools, Tool, ToolRegistry, ToolResult
from .watch import build_manifest, load_policy, watch

__version__ = "0.1.0"

__all__ = [
    "Answer",
    "DEFAULT_MODEL",
    "DEFAULT_OLLAMA_URL",
    "INDEX_PATH",
    "AutonomousAgent",
    "AutonomyReport",
    "IntentModel",
    "IntentRouter",
    "LocalAssistant",
    "ModelCatalog",
    "ModelSpec",
    "ReadOnlyTools",
    "Skill",
    "SkillRegistry",
    "Tool",
    "ToolRegistry",
    "ToolResult",
    "build_manifest",
    "choose_model",
    "compress_prompt",
    "estimate_tokens",
    "load_catalog",
    "watch",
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