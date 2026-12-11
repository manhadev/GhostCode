#!/usr/bin/env python3
"""Launcher so you can run the CLI from the repo root:

    python python/run_ai.py "hello"
"""

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from ghostcode_ai.cli import main

if __name__ == "__main__":
    raise SystemExit(main())