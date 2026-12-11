#!/usr/bin/env python3
"""ASCII banner and ghost shown by the CLI and the gateway web page."""

from __future__ import annotations

import sys
from typing import TextIO

BANNER = r"""  ____ _               _    ____          _      
 / ___| |__   ___  ___| |_ / ___|___   __| | ___ 
| |  _| '_ \ / _ \/ __| __| | _ \ \ / / |/ _ \
| |_| | | | |  __/ (__| |_| |   / V  V /|  __/
 \_____|_| |_|\___/|___/\__|_|_|\_\/_/|\___|"""

GHOST = r"""⠀⠀⠀⠀⠀⠀⠀⢀⠤⠐⠀⠀⠒⠂⠄⡀⠀⠀
⠀⠀⠀⠀⠀⠀⡠⠁⠀⠀⠀⠀⠀⠀⠀⢸⣦⠀
⠀⠀⠀⠀⠀⠰⠀⠀⠀⠀⠀⠀⠀⠀⠀⠈⠻⢃
⠀⠀⠀⠀⢠⠃⠀⠀⠀⠀⢠⣄⠀⠀⠀⢀⣀⠘
⠀⠀⠀⠀⠌⠀⠀⠀⠀⢀⠘⢍⠀⣄⠤⡨⠯⠀
⠀⠀⠀⡐⠀⠀⠀⠀⠀⠈⠈⠃⠀⠀⠀⠑⠒⠸
⠀⠀⢠⣱⡇⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⢀⠇
⠀⡠⠻⠉⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⠀⡌⠀
⠔⠁⣼⣐⡄⠀⠀⠀⢠⠀⠀⠀⠀⡄⠀⡜⠀⠀
⠑⠚⠉⠀⡄⠀⢀⠴⡏⠀⠀⢠⢞⣧⠌⠀⠀⠀
⠀⠀⠀⠀⠑⠚⠓⠉⠗⠧⠒⠉⠉⠀⠀⠀⠀⠀"""


def print_banner(stream: TextIO | None = None) -> None:
    """Print the GhostCode banner and ghost, with an ASCII-safe fallback."""
    stream = stream or sys.stdout
    art = BANNER + "\n" + GHOST + "\n"
    try:
        stream.write(art)
        stream.flush()
    except UnicodeEncodeError:
        stream.write(art.encode("ascii", "replace").decode("ascii"))
        stream.flush()