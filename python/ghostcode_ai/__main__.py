#!/usr/bin/env python3
"""Allow ``python -m ghostcode_ai`` from the python/ folder."""

from .cli import main

if __name__ == "__main__":
    raise SystemExit(main())