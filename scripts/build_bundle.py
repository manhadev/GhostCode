from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_FILE = ROOT / "src" / "loadstring" / "GhostCodeAI.luau"
DIST_FILE = ROOT / "dist" / "GhostCodeAI.bundle.lua"

MODULES = [
    "src/loader.lua",
        "src/core/art.lua",
        "src/core/config.lua",
    "src/core/http.lua",
    "src/core/providers.lua",
    "src/core/search.lua",
    "src/core/skills.lua",
    "src/core/executor.lua",
    "src/core/history.lua",
    "src/core/tasks.lua",
    "src/core/agent.lua",
    "src/ui/theme.lua",
    "src/ui/window.lua",
    "src/ui/chat_view.lua",
    "src/ui/api_view.lua",
    "src/ui/tasks_view.lua",
    "src/ui/skills_3d_view.lua",
    "src/ui/history_view.lua",
        "src/ui/credits_view.lua",
        "src/ui/intro.lua",
    ]


def wrap_module(path: str, source: str) -> str:
    return f'M["{path}"] = function()\n{source}\nend\n'


def build() -> None:
    parts = [
        "local M = {}\n",
    ]
    for rel in MODULES:
        src = (ROOT / rel).read_text(encoding="utf-8")
        parts.append(wrap_module(rel, src))
    parts.append("_G.__GHOSTCODE_INLINE_MODULES__ = M\n")
    entry = (ROOT / "src" / "GhostCodeAI.lua.txt").read_text(encoding="utf-8")
    parts.append(entry)

    OUT_FILE.parent.mkdir(parents=True, exist_ok=True)
    DIST_FILE.parent.mkdir(parents=True, exist_ok=True)
    payload = "\n".join(parts)
    OUT_FILE.write_text(payload, encoding="utf-8")
    DIST_FILE.write_text(payload, encoding="utf-8")
    print(f"Built {OUT_FILE} ({OUT_FILE.stat().st_size} bytes)")
    print(f"Built {DIST_FILE} ({DIST_FILE.stat().st_size} bytes)")


if __name__ == "__main__":
    build()
