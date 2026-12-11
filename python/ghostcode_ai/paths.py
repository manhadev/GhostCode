#!/usr/bin/env python3
"""Paths used by the local assistant when the caller does not pass them."""

from __future__ import annotations

from pathlib import Path

PACKAGE_DIR = Path(__file__).resolve().parent
PYTHON_DIR = PACKAGE_DIR.parent
REPO_ROOT = PYTHON_DIR.parent
PARAMETER_DIR = REPO_ROOT / "parameter"
SKILLS_DIR = REPO_ROOT / "skills"
INDEX_PATH = PYTHON_DIR / "rag" / "index" / "index.json"
DEFAULT_MODEL = "llama3.2:1b"
DEFAULT_OLLAMA_URL = "http://127.0.0.1:11434"
DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 8765