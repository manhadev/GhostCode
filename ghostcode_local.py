#!/usr/bin/env python3
"""
GhostCode Local Gateway
=======================

Runs an offline Ollama model behind a small local web gateway and an
OpenAI-compatible API. The web page shows the GhostCode banner and ghost,
lets you configure the gateway, and includes a chat tester.

Usage:
    python ghostcode_local.py
    python ghostcode_local.py --check
    python ghostcode_local.py --pull llama3.2:1b
    python ghostcode_local.py --host 0.0.0.0 --port 8000

Everything is local. The gateway talks to Ollama on 127.0.0.1:11434 by
default and never sends the prompt to a cloud service.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import socket
import subprocess
import sys
import threading
import time
import webbrowser
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
REPO_URL = "https://github.com/manhadev/GhostCode.git"
CONFIG_NAME = "ghostcode.local.json"

# ---------------------------------------------------------------------------
# Terminal art and colors (normal blue + white, Hermes CLI style)
# ---------------------------------------------------------------------------

BANNER = r"""  ____ _               _    ____          _      
 / ___| |__   ___  ___| |_ / ___|___   __| | ___ 
| |  _| '_ \ / _ \/ __| __| | _ \ \ / / |/ _ \
| |_| | | | |  __/ (__| |_| |   / V  V /|  __/
 \_____|_| |_|\___/|___/\__|_|_|\_/\_/_|\___|"""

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

BLUE = "\033[34m"
WHITE = "\033[37m"
BOLD = "\033[1m"
DIM = "\033[2m"
RESET = "\033[0m"


def _enable_windows_unicode() -> None:
    if os.name == "nt":
        try:
            sys.stdout.reconfigure(encoding="utf-8")
            sys.stderr.reconfigure(encoding="utf-8")
        except Exception:
            pass


def _safe_print(text: str, color: str = WHITE) -> None:
    try:
        print(color + text + RESET)
    except UnicodeEncodeError:
        # Very old Windows consoles can lack the braille font.
        print(text)


def print_banner() -> None:
    print()
    _safe_print(BANNER, BLUE)
    _safe_print(GHOST, WHITE)
    print()


# ---------------------------------------------------------------------------
# Bootstrap: create a venv and install requirements before importing Flask
# ---------------------------------------------------------------------------


def _deps_installed_for(python: str) -> bool:
    try:
        subprocess.check_call(
            [python, "-c", "import flask, requests"],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        return True
    except Exception:
        return False


def _deps_installed() -> bool:
    return _deps_installed_for(sys.executable)


def _venv_python(root: Path) -> Path:
    if os.name == "nt":
        return root / ".venv" / "Scripts" / "python.exe"
    return root / ".venv" / "bin" / "python"


def bootstrap(root: Path) -> None:
    if _deps_installed():
        return
    venv_python = _venv_python(root)
    if not venv_python.exists():
        print("==> Creating virtual environment in .venv ...")
        try:
            subprocess.check_call([sys.executable, "-m", "venv", str(root / ".venv")])
        except Exception as exc:
            print(f"Could not create a virtual environment: {exc}")
            print("Install Python 3.10+ from https://www.python.org/ and try again.")
            raise SystemExit(1)

    requirements = BASE_DIR / "requirements-local.txt"
    try:
        subprocess.check_call([str(venv_python), "-m", "pip", "install", "--upgrade", "pip"])
        subprocess.check_call([str(venv_python), "-m", "pip", "install", "-r", str(requirements)])
    except Exception as exc:
        print(f"Could not install dependencies: {exc}")
        print(f"Try manually: {venv_python} -m pip install -r {requirements}")
        raise SystemExit(1)

    os.execv(str(venv_python), [str(venv_python), str(Path(__file__).resolve()), *sys.argv[1:]])


# ---------------------------------------------------------------------------
# Repo / config / paths
# ---------------------------------------------------------------------------


def is_termux() -> bool:
    return bool(os.environ.get("TERMUX_VERSION")) or "termux" in sys.prefix.lower() or Path("/data/data/com.termux").exists()


def find_repo_root(start: Path) -> Path | None:
    for root in (start, *start.parents[:4]):
        if (root / "src" / "GhostCodeAI.lua.txt").exists() or (root / "src" / "GhostCodeAI.lua").exists():
            return root
    return None


def resolve_repo_root() -> Path:
    found = find_repo_root(BASE_DIR)
    if found is not None:
        return found
    target = BASE_DIR / "GhostCode"
    if (target / "src" / "GhostCodeAI.lua.txt").exists() or (target / "src" / "GhostCodeAI.lua").exists():
        return target
    target.mkdir(parents=True, exist_ok=True)
    print(f"==> Cloning {REPO_URL} ...")
    try:
        subprocess.check_call(["git", "clone", "--depth", "1", REPO_URL, str(target)])
    except FileNotFoundError:
        print("Git was not found. Install Git or clone the repo manually, then rerun.")
        raise SystemExit(1)
    except Exception as exc:
        print(f"Could not clone GhostCode: {exc}")
        raise SystemExit(1)
    return target


DEFAULT_CONFIG = {
    "configVersion": 1,
    "host": "127.0.0.1",
    "port": 8000,
    "ollamaUrl": "http://127.0.0.1:11434",
    "model": "llama3.2:1b",
    "temperature": 0.3,
    "maxTokens": 512,
    "systemPrompt": (
        "You are GhostCode, an autonomous AI assistant running inside Roblox. "
        "Reply concisely. When the user asks for code, output one Luau code block."
    ),
    "apiToken": "",
    "autoStartOllama": True,
    "autoPullModel": True,
    "cors": True,
    "requestTimeout": 120,
    "termux": False,
    "repoUrl": REPO_URL,
}


def load_config(path: Path) -> dict:
    cfg = dict(DEFAULT_CONFIG)
    if path.exists():
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                cfg.update(data)
        except Exception as exc:
            print(f"Warning: could not read {path}: {exc}")
    try:
        cfg["port"] = int(cfg.get("port") or 8000)
    except Exception:
        cfg["port"] = 8000
    try:
        cfg["temperature"] = float(cfg.get("temperature") if cfg.get("temperature") is not None else 0.3)
    except Exception:
        cfg["temperature"] = 0.3
    try:
        cfg["maxTokens"] = int(cfg.get("maxTokens") or 512)
    except Exception:
        cfg["maxTokens"] = 512
    try:
        cfg["requestTimeout"] = int(cfg.get("requestTimeout") or 120)
    except Exception:
        cfg["requestTimeout"] = 120
    cfg["host"] = str(cfg.get("host") or "127.0.0.1")
    cfg["ollamaUrl"] = str(cfg.get("ollamaUrl") or "http://127.0.0.1:11434").rstrip("/")
    cfg["model"] = str(cfg.get("model") or "llama3.2:1b")
    cfg["systemPrompt"] = str(cfg.get("systemPrompt") or DEFAULT_CONFIG["systemPrompt"])
    cfg["apiToken"] = str(cfg.get("apiToken") or "")
    for key in ("autoStartOllama", "autoPullModel", "cors", "termux"):
        cfg[key] = bool(cfg.get(key, DEFAULT_CONFIG[key]))
    return cfg


def save_config(path: Path, cfg: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(cfg, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    os.replace(tmp, path)


def public_config(cfg: dict) -> dict:
    data = {k: v for k, v in cfg.items() if k != "apiToken"}
    data["hasToken"] = bool(cfg.get("apiToken"))
    return data


# ---------------------------------------------------------------------------
# Ollama helpers
# ---------------------------------------------------------------------------


def ollama_get(cfg: dict, path: str, timeout: float = 3.0):
    try:
        import requests

        response = requests.get(cfg["ollamaUrl"] + path, timeout=timeout)
        response.raise_for_status()
        return response.json()
    except Exception:
        return None


def ollama_running(cfg: dict) -> bool:
    return ollama_get(cfg, "/api/tags", timeout=2.0) is not None


def list_models(cfg: dict) -> list:
    data = ollama_get(cfg, "/api/tags", timeout=4.0)
    if not data:
        return []
    return data.get("models") or []


def model_names(cfg: dict) -> set:
    return {str(m.get("name") or m.get("model") or "") for m in list_models(cfg)} - {""}


def find_ollama() -> str | None:
    found = shutil.which("ollama")
    if found:
        return found
    candidates = []
    if os.name == "nt":
        local = os.environ.get("LOCALAPPDATA", "")
        programs = os.environ.get("ProgramFiles", "")
        if local:
            candidates.append(Path(local) / "Programs" / "Ollama" / "ollama.exe")
        if programs:
            candidates.append(Path(programs) / "Ollama" / "ollama.exe")
    else:
        candidates.extend([Path("/usr/local/bin/ollama"), Path("/usr/bin/ollama")])
    for candidate in candidates:
        try:
            if candidate.exists():
                return str(candidate)
        except Exception:
            pass
    return None


def start_ollama(cfg: dict, repo_root: Path, install: bool = False) -> bool:
    if ollama_running(cfg):
        print("==> Ollama is already running.")
        return True
    executable = find_ollama()
    if not executable and install:
        print("==> Installing Ollama ...")
        if os.name == "nt":
            subprocess.run(
                ["winget", "install", "-e", "--id", "Ollama.Ollama",
                 "--accept-source-agreements", "--accept-package-agreements"],
                check=False,
            )
            for candidate in (
                Path(os.environ.get("LOCALAPPDATA", "")) / "Programs" / "Ollama" / "ollama.exe",
                Path(os.environ.get("ProgramFiles", "")) / "Ollama" / "ollama.exe",
            ):
                if candidate.exists():
                    executable = str(candidate)
                    break
        elif is_termux():
            print("Termux: Ollama is not in the Termux package feed.")
            print("Use proot-distro Ubuntu (see LOCAL_GATEWAY.md) or install Ollama there.")
            return False
        else:
            print("Download Ollama from https://ollama.com/download and run this again.")
            return False
    if not executable:
        print("!! Ollama was not found.")
        print("   Windows: https://ollama.com/download/windows")
        print("   Linux:   https://ollama.com/download/linux")
        print("   Termux:  see the proot-distro instructions in LOCAL_GATEWAY.md")
        print("   The gateway will still start, but chat requests will fail until Ollama is running.")
        return False

    log_path = repo_root / "logs" / "ollama.log"
    log_path.parent.mkdir(parents=True, exist_ok=True)
    print(f"==> Starting Ollama ({executable}) ...")
    log = open(log_path, "ab")
    kwargs = {"stdout": log, "stderr": log, "cwd": str(repo_root)}
    if os.name != "nt":
        kwargs["start_new_session"] = True
    try:
        subprocess.Popen([executable, "serve"], **kwargs)
    except Exception as exc:
        print(f"!! Could not start Ollama: {exc}")
        return False

    deadline = time.time() + 30
    while time.time() < deadline:
        if ollama_running(cfg):
            print("==> Ollama is ready.")
            return True
        time.sleep(0.5)
    print("!! Ollama started but did not answer on " + cfg["ollamaUrl"])
    print(f"   Check {log_path}")
    return False


def pull_model(cfg: dict, model: str, repo_root: Path) -> bool:
    print(f"==> Pulling {model} (this can take a few minutes) ...")
    try:
        import requests

        with requests.post(
            cfg["ollamaUrl"] + "/api/pull",
            json={"model": model, "stream": True},
            timeout=(10, 3600),
        ) as response:
            response.raise_for_status()
            for line in response.iter_lines():
                if not line:
                    continue
                try:
                    data = json.loads(line)
                except Exception:
                    continue
                status = str(data.get("status") or "")
                total = int(data.get("total") or 0)
                completed = int(data.get("completed") or 0)
                if total and completed:
                    percent = int(completed * 100 / total)
                    print(f"\r    {percent:3d}%  {status[:70]}", end="", flush=True)
                elif status:
                    print(f"    {status[:120]}")
                if data.get("done"):
                    print()
                    return True
        print()
        return True
    except Exception as exc:
        print(f"\n!! Pull failed: {exc}")
        return False


def ensure_model(cfg: dict, repo_root: Path, auto_pull: bool, do_pull: bool) -> bool:
    names = model_names(cfg)
    if cfg["model"] in names:
        print(f"==> Model ready: {cfg['model']}")
        return True
    if not names:
        print("==> Ollama has no models installed.")
    if not auto_pull or not do_pull:
        print(f"!! Model '{cfg['model']}' is not installed.")
        print(f"   Install it with: ollama pull {cfg['model']}")
        return False
    ok = pull_model(cfg, cfg["model"], repo_root)
    if ok and cfg["model"] in model_names(cfg):
        print(f"==> Model ready: {cfg['model']}")
    else:
        print(f"!! Model '{cfg['model']}' is still not available.")
    return ok and cfg["model"] in model_names(cfg)


# ---------------------------------------------------------------------------
# Web page
# ---------------------------------------------------------------------------

PAGE_TEMPLATE = r"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>GhostCode Local Gateway</title>
<style>
  :root {
    --blue: #2563eb;
    --blue-dark: #1d4ed8;
    --blue-soft: #10233f;
    --white: #ffffff;
    --bg: #080b10;
    --panel: #0e141c;
    --panel-2: #111823;
    --text: #ffffff;
    --muted: #b7c0ca;
    --border: #1b2a3a;
    --danger: #ff8a8a;
  }
  * { box-sizing: border-box; }
  html, body { margin: 0; padding: 0; }
  body {
    background: var(--bg);
    color: var(--text);
    font-family: "Segoe UI", system-ui, -apple-system, Roboto, Arial, sans-serif;
    font-size: 15px;
    line-height: 1.45;
  }
  code, pre, .mono { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; }
  a { color: var(--blue); }
  .wrap { max-width: 1180px; margin: 0 auto; padding: 22px 20px 48px; }
  header {
    border-bottom: 1px solid var(--border);
    background: #070a0e;
  }
  .hero {
    display: flex;
    align-items: center;
    gap: 24px;
    justify-content: space-between;
    flex-wrap: wrap;
    padding: 22px 0 18px;
  }
  .hero-copy { min-width: 280px; flex: 1 1 520px; }
  .art {
    margin: 0;
    color: var(--blue);
    font-size: 12px;
    line-height: 1;
    white-space: pre;
    overflow-x: auto;
  }
  .ghost-art {
    margin: 0;
    color: var(--white);
    font-size: 12px;
    line-height: 1;
    white-space: pre;
    overflow-x: auto;
    max-width: 100%;
  }
  .tagline { color: var(--muted); margin: 12px 0 0; max-width: 640px; }
  .topline { display: flex; align-items: center; gap: 10px; flex-wrap: wrap; margin-bottom: 8px; }
  .pill {
    display: inline-block;
    border: 1px solid var(--blue);
    color: var(--white);
    padding: 4px 9px;
    border-radius: 999px;
    font-size: 12px;
    letter-spacing: .04em;
    text-transform: uppercase;
  }
  .pill.online { background: var(--blue); color: var(--white); }
  .pill.offline { background: transparent; color: var(--white); }
  h1 { font-size: 26px; line-height: 1.15; margin: 0 0 4px; letter-spacing: .01em; }
  h2 {
    font-size: 12px;
    letter-spacing: .14em;
    text-transform: uppercase;
    color: var(--blue);
    margin: 0 0 12px;
  }
  h3 { font-size: 14px; margin: 22px 0 8px; }
  .layout { display: grid; grid-template-columns: 1.35fr 1fr; gap: 18px; margin-top: 20px; }
  .card {
    background: var(--panel);
    border: 1px solid var(--border);
    border-radius: 14px;
    padding: 18px;
  }
  .card + .card { margin-top: 18px; }
  label { display: block; font-size: 13px; color: var(--muted); margin: 12px 0 0; }
  input[type="text"], input[type="password"], input[type="number"], select, textarea {
    width: 100%;
    background: #0a1017;
    border: 1px solid #243447;
    color: var(--white);
    border-radius: 8px;
    padding: 10px 11px;
    font: inherit;
    margin-top: 6px;
    outline: none;
  }
  input:focus, select:focus, textarea:focus { border-color: var(--blue); box-shadow: 0 0 0 2px rgba(37, 99, 235, .25); }
  textarea { resize: vertical; min-height: 92px; }
  .row { display: flex; gap: 10px; flex-wrap: wrap; align-items: center; margin-top: 14px; }
  button {
    background: var(--blue);
    color: var(--white);
    border: 1px solid var(--blue);
    border-radius: 8px;
    padding: 10px 15px;
    font: inherit;
    font-weight: 600;
    cursor: pointer;
  }
  button:hover { background: var(--blue-dark); border-color: var(--blue-dark); }
  button:disabled { opacity: .55; cursor: default; }
  button.secondary {
    background: transparent;
    color: var(--white);
    border-color: #2b4b73;
  }
  button.secondary:hover { background: var(--blue-soft); border-color: var(--blue); }
  .messages {
    background: #0a0f16;
    border: 1px solid var(--border);
    border-radius: 10px;
    min-height: 260px;
    max-height: 360px;
    overflow: auto;
    padding: 12px;
    margin-bottom: 12px;
  }
  .msg { white-space: pre-wrap; margin: 0 0 10px; padding: 10px 12px; border-radius: 9px; }
  .msg.user { background: var(--blue-soft); border: 1px solid #1b3557; color: #ffffff; }
  .msg.assistant { background: #0d131b; border: 1px solid var(--border); color: #ffffff; }
  .msg.error { border: 1px solid #6b2b2b; color: var(--danger); }
  #notice {
    min-height: 20px;
    margin-top: 12px;
    color: var(--white);
    font-size: 13px;
    border-left: 3px solid var(--blue);
    padding-left: 10px;
  }
  .muted { color: var(--muted); font-size: 13px; }
  .small { font-size: 12px; }
  pre.code {
    background: #070b10;
    border: 1px solid var(--border);
    border-radius: 9px;
    padding: 12px;
    overflow: auto;
    color: #ffffff;
    font-size: 12.5px;
    margin: 8px 0 0;
  }
  #configJson {
    max-height: 230px;
    overflow: auto;
    color: var(--muted);
    font-size: 12px;
  }
  .grid-2 { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }
  .check { display: flex; align-items: center; gap: 8px; color: var(--muted); font-size: 13px; margin-top: 12px; }
  .check input { width: auto; margin: 0; }
  @media (max-width: 900px) {
    .layout { grid-template-columns: 1fr; }
    .hero { align-items: flex-start; }
    h1 { font-size: 22px; }
  }
  @media (max-width: 520px) {
    .grid-2 { grid-template-columns: 1fr; }
    .art, .ghost-art { font-size: 9px; }
  }
</style>
</head>
<body>
<header>
  <div class="wrap">
    <div class="hero">
      <div class="hero-copy">
        <div class="topline">
          <span class="pill" id="ollamaState">CHECKING</span>
          <span class="muted small">GhostCode AI 4.2</span>
        </div>
        <h1>GhostCode Local Gateway</h1>
        <p class="tagline">Offline Ollama model, local web UI, and an OpenAI-compatible API. No cloud calls.</p>
        <pre class="art" aria-hidden="true">__BANNER__</pre>
      </div>
      <div>
        <pre class="ghost-art" aria-hidden="true">__GHOST__</pre>
      </div>
    </div>
  </div>
</header>

<main class="wrap">
  <div class="layout">
    <div>
      <section class="card">
        <h2>Chat</h2>
        <div id="messages" class="messages"></div>
        <label for="prompt">Message</label>
        <textarea id="prompt" rows="3" placeholder="Ask GhostCode anything, or ask for a Luau script..."></textarea>
        <div class="row">
          <select id="model" style="max-width: 320px;"></select>
          <button id="sendBtn">Send</button>
          <button id="clearBtn" class="secondary">Clear</button>
        </div>
        <div id="notice"></div>
      </section>

      <section class="card">
        <h2>API</h2>
        <p class="muted">Base URL: <code id="baseUrl"></code></p>
        <p class="small"><strong>POST /v1/chat/completions</strong> — OpenAI-compatible</p>
        <pre class="code">curl <baseUrl>/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"MODEL","messages":[{"role":"user","content":"Hello"}]}'</pre>
        <p class="small"><strong>POST /api/chat</strong> — GhostCode native response format</p>
        <pre class="code">curl <baseUrl>/api/chat \
  -H "Content-Type: application/json" \
  -d '{"messages":[{"role":"user","content":"Hello"}]}'</pre>
        <p class="small"><strong>GET /api/models</strong> — list Ollama models</p>
        <p class="small"><strong>GET /v1/models</strong> — OpenAI model list</p>
      </section>
    </div>

    <div>
      <section class="card">
        <h2>Settings</h2>
        <div class="grid-2">
          <label>Host
            <input id="host" type="text" value="127.0.0.1">
          </label>
          <label>Port
            <input id="port" type="number" min="1" max="65535" value="8000">
          </label>
        </div>
        <label>Ollama URL
          <input id="ollamaUrl" type="text" value="http://127.0.0.1:11434">
        </label>
        <label>Model
          <input id="modelText" list="modelList" type="text" placeholder="llama3.2:1b">
          <datalist id="modelList"></datalist>
        </label>
        <label>Temperature (0.0 - 2.0)
          <input id="temperature" type="number" min="0" max="2" step="0.1" value="0.3">
        </label>
        <label>Max tokens
          <input id="maxTokens" type="number" min="1" max="8192" value="512">
        </label>
        <label>System prompt
          <textarea id="systemPrompt" rows="3"></textarea>
        </label>
        <label>API token (leave empty to keep the current token)
          <input id="apiToken" type="password" placeholder="optional">
        </label>
        <div class="check"><input id="autoStartOllama" type="checkbox"><label for="autoStartOllama">Start Ollama automatically</label></div>
        <div class="check"><input id="autoPullModel" type="checkbox"><label for="autoPullModel">Pull the model automatically on first run</label></div>
        <div class="check"><input id="cors" type="checkbox"><label for="cors">Allow browser CORS</label></div>
        <div class="row">
          <button id="saveBtn">Save settings</button>
          <button id="pullBtn" class="secondary">Pull model</button>
          <button id="clearTokenBtn" class="secondary">Clear token</button>
        </div>
        <div id="notice"></div>
      </section>

      <section class="card">
        <h2>Config JSON</h2>
        <pre id="configJson">Loading...</pre>
        <p class="muted small" style="margin-top: 12px;">The gateway writes this file to <code id="configPath">config/ghostcode.local.json</code>.</p>
      </section>
    </div>
  </div>
</main>

<script>
  const $ = (id) => document.getElementById(id);
  let token = localStorage.getItem("ghostcode_token") || "";
  let history = [];
  let clearToken = false;

  class ApiError extends Error {
    constructor(status, message) {
      super(message);
      this.status = status;
    }
  }

  async function api(path, options = {}) {
    const opts = Object.assign({}, options);
    opts.headers = Object.assign({}, options.headers || {});
    if (opts.body && !opts.headers["Content-Type"]) opts.headers["Content-Type"] = "application/json";
    if (token) opts.headers["X-GhostCode-Token"] = token;
    const res = await fetch(path, opts);
    let data = {};
    try { data = await res.json(); } catch (e) { /* ignore */ }
    if (!res.ok) throw new ApiError(res.status, data.error || res.statusText);
    return data;
  }

  function showNotice(message, isError) {
    const el = $("notice");
    el.textContent = message;
    el.style.color = isError ? "var(--danger)" : "var(--white)";
    el.style.borderLeftColor = isError ? "#7a2b2b" : "var(--blue)";
  }

  function addMessage(role, text) {
    const box = $("messages");
    const div = document.createElement("div");
    div.className = "msg " + role;
    div.textContent = text;
    box.appendChild(div);
    box.scrollTop = box.scrollHeight;
  }

  function setOnline(health) {
    const pill = $("ollamaState");
    const running = health && health.ollama && health.ollama.running;
    pill.textContent = running ? "Ollama connected" : "Ollama offline";
    pill.className = "pill " + (running ? "online" : "offline");
  }

  function fillModels(models) {
    const list = $("modelList");
    list.innerHTML = "";
    if (!models || !models.length) {
      return;
    }
    models.forEach((model) => {
      const opt = document.createElement("option");
      opt.value = model.name;
      list.appendChild(opt);
    });
  }

  function fillConfig(config) {
    $("ollamaUrl").value = config.ollamaUrl || "";
    $("modelText").value = config.model || "";
    $("temperature").value = config.temperature ?? 0.3;
    $("maxTokens").value = config.maxTokens ?? 512;
    $("systemPrompt").value = config.systemPrompt || "";
    $("apiToken").value = "";
    $("autoStartOllama").checked = !!config.autoStartOllama;
    $("autoPullModel").checked = !!config.autoPullModel;
    $("cors").checked = !!config.cors;
    const host = $("host");
    if (document.activeElement !== host) host.value = config.host || "127.0.0.1";
    const port = $("port");
    if (document.activeElement !== port) port.value = config.port ?? 8000;
    $("configJson").textContent = JSON.stringify(config, null, 2);
  }

  async function refresh() {
    try {
      const health = await api("/api/health");
      setOnline(health);
      const modelsData = await api("/api/models");
      fillModels(modelsData.models || []);
      const config = await api("/api/config");
      fillConfig(config);
      $("baseUrl").textContent = location.origin;
      const text = $("baseUrl").textContent.replace(/\/$/, "");
      document.querySelectorAll("pre.code").forEach((block) => {
        block.textContent = block.textContent.replace(/<baseUrl>/g, text);
      });
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        const entered = prompt("This gateway uses an API token. Enter it:");
        if (entered) {
          token = entered;
          localStorage.setItem("ghostcode_token", token);
          return refresh();
        }
        showNotice("API token required.", true);
        return;
      }
      showNotice(err.message, true);
    }
  }

  function currentModel() {
    return $("modelText").value.trim();
  }

  async function save() {
    const tokenValue = $("apiToken").value;
    const payload = {
      host: $("host").value,
      port: Number($("port").value),
      ollamaUrl: $("ollamaUrl").value,
      model: currentModel(),
      temperature: Number($("temperature").value),
      maxTokens: Number($("maxTokens").value),
      systemPrompt: $("systemPrompt").value,
      autoStartOllama: $("autoStartOllama").checked,
      autoPullModel: $("autoPullModel").checked,
      cors: $("cors").checked
    };
    if (tokenValue) payload.apiToken = tokenValue;
    else if (clearToken) payload.apiToken = "";
    if (!payload.model) {
      showNotice("Choose or type a model first.", true);
      return;
    }
    try {
      const res = await api("/api/config", { method: "POST", body: JSON.stringify(payload) });
      if (payload.apiToken) localStorage.setItem("ghostcode_token", payload.apiToken);
      else if (clearToken) localStorage.removeItem("ghostcode_token");
      token = payload.apiToken || token;
      if (res.restartRequired) {
        showNotice("Saved. Restart the gateway to apply host/port changes.", false);
      } else {
        showNotice("Settings saved.", false);
        await refresh();
      }
    } catch (err) {
      showNotice(err.message, true);
    } finally {
      clearToken = false;
    }
  }

  async function pull() {
    const model = currentModel();
    if (!model) {
      showNotice("Choose or type a model first.", true);
      return;
    }
    const btn = $("pullBtn");
    const old = btn.textContent;
    btn.disabled = true;
    btn.textContent = "Pulling...";
    try {
      const res = await api("/api/pull", { method: "POST", body: JSON.stringify({ model }) });
      showNotice("Model ready: " + res.model, false);
      await refresh();
    } catch (err) {
      showNotice(err.message, true);
    } finally {
      btn.disabled = false;
      btn.textContent = old;
    }
  }

  async function send() {
    const prompt = $("prompt").value.trim();
    if (!prompt) return;
    const model = currentModel();
    if (!model) {
      showNotice("Choose or type a model first.", true);
      return;
    }
    history.push({ role: "user", content: prompt });
    addMessage("user", prompt);
    $("prompt").value = "";
    $("sendBtn").disabled = true;
    try {
      const data = await api("/api/chat", {
        method: "POST",
        body: JSON.stringify({
          messages: history,
          model: model,
          temperature: Number($("temperature").value),
          maxTokens: Number($("maxTokens").value)
        })
      });
      history.push({ role: "assistant", content: data.reply });
      addMessage("assistant", data.reply);
    } catch (err) {
      history.pop();
      addMessage("assistant", "Error: " + err.message);
    } finally {
      $("sendBtn").disabled = false;
      $("prompt").focus();
    }
  }

  function clearChat() {
    history = [];
    $("messages").innerHTML = "";
  }

  document.addEventListener("DOMContentLoaded", () => {
    $("sendBtn").addEventListener("click", send);
    $("clearBtn").addEventListener("click", clearChat);
    $("saveBtn").addEventListener("click", save);
    $("pullBtn").addEventListener("click", pull);
    $("clearTokenBtn").addEventListener("click", () => {
      $("apiToken").value = "";
      clearToken = true;
      token = "";
      localStorage.removeItem("ghostcode_token");
      showNotice("Token cleared. Save to apply.", false);
    });
    $("prompt").addEventListener("keydown", (event) => {
      if ((event.ctrlKey || event.metaKey) && event.key === "Enter") send();
    });
    refresh();
  });
</script>
</body>
</html>
"""


def build_page() -> str:
    import html

    page = PAGE_TEMPLATE.replace("__BANNER__", html.escape(BANNER, quote=False))
    page = page.replace("__GHOST__", html.escape(GHOST, quote=False))
    return page


# ---------------------------------------------------------------------------
# Flask application
# ---------------------------------------------------------------------------


def create_app(cfg: dict, repo_root: Path, config_path: Path):
    from flask import Flask, Response, jsonify, request

    app = Flask(__name__)
    started = time.time()
    lock = threading.Lock()

    def cfg_public() -> dict:
        return public_config(cfg)

    def token_ok() -> bool:
        expected = str(cfg.get("apiToken") or "")
        if not expected:
            return True
        auth = request.headers.get("Authorization", "")
        token = auth[7:] if auth.startswith("Bearer ") else request.headers.get("X-GhostCode-Token", "")
        return token == expected

    @app.after_request
    def add_headers(response):
        if cfg.get("cors", True):
            response.headers["Access-Control-Allow-Origin"] = "*"
            response.headers["Access-Control-Allow-Headers"] = "Content-Type, Authorization, X-GhostCode-Token"
            response.headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS"
        return response

    @app.before_request
    def guard():
        if request.method == "OPTIONS":
            return None
        if request.path in ("/", "/api/health", "/api/models"):
            return None
        if not token_ok():
            return jsonify({"ok": False, "error": "Unauthorized"}), 401
        return None

    @app.get("/")
    def index():
        return Response(build_page(), mimetype="text/html; charset=utf-8")

    @app.get("/api/health")
    def health():
        models = list_models(cfg)
        version = None
        try:
            import requests

            response = requests.get(cfg["ollamaUrl"] + "/api/version", timeout=2)
            if response.ok:
                version = response.json().get("version")
        except Exception:
            pass
        return jsonify({
            "ok": True,
            "uptimeSeconds": round(time.time() - started, 1),
            "model": cfg["model"],
            "ollama": {
                "running": bool(models),
                "version": version,
                "models": len(models),
            },
            "config": str(config_path),
            "repo": str(repo_root),
            "termux": bool(cfg.get("termux")),
        })

    @app.get("/api/models")
    def models():
        data = list_models(cfg)
        items = []
        for model in data:
            items.append({
                "name": str(model.get("name") or model.get("model") or ""),
                "size": model.get("size"),
                "modified_at": model.get("modified_at"),
            })
        return jsonify({"ok": True, "ollama": bool(items), "models": items})

    @app.get("/api/config")
    def get_config():
        return jsonify(cfg_public())

    @app.post("/api/config")
    def post_config():
        data = request.get_json(silent=True) or {}
        new_cfg = dict(cfg)
        allowed = {
            "host", "port", "ollamaUrl", "model", "temperature", "maxTokens",
            "systemPrompt", "apiToken", "autoStartOllama", "autoPullModel",
            "cors", "requestTimeout", "termux",
        }
        for key in allowed:
            if key in data:
                new_cfg[key] = data[key]

        errors = []
        if not str(new_cfg.get("host") or "").strip():
            errors.append("host is required")
        try:
            new_cfg["port"] = int(new_cfg.get("port"))
            if not (1 <= new_cfg["port"] <= 65535):
                errors.append("port must be between 1 and 65535")
        except Exception:
            errors.append("port must be a number")
        url = str(new_cfg.get("ollamaUrl") or "")
        if not (url.startswith("http://") or url.startswith("https://")):
            errors.append("ollamaUrl must start with http:// or https://")
        if not str(new_cfg.get("model") or "").strip():
            errors.append("model is required")
        try:
            new_cfg["temperature"] = float(new_cfg.get("temperature"))
            if not (0 <= new_cfg["temperature"] <= 2):
                errors.append("temperature must be between 0 and 2")
        except Exception:
            errors.append("temperature must be a number")
        try:
            new_cfg["maxTokens"] = int(new_cfg.get("maxTokens"))
            if not (1 <= new_cfg["maxTokens"] <= 8192):
                errors.append("maxTokens must be between 1 and 8192")
        except Exception:
            errors.append("maxTokens must be a number")
        try:
            new_cfg["requestTimeout"] = int(new_cfg.get("requestTimeout"))
            if not (1 <= new_cfg["requestTimeout"] <= 3600):
                errors.append("requestTimeout must be between 1 and 3600")
        except Exception:
            errors.append("requestTimeout must be a number")
        new_cfg["apiToken"] = str(new_cfg.get("apiToken") or "")
        new_cfg["systemPrompt"] = str(new_cfg.get("systemPrompt") or DEFAULT_CONFIG["systemPrompt"])
        for key in ("autoStartOllama", "autoPullModel", "cors"):
            new_cfg[key] = bool(new_cfg.get(key, DEFAULT_CONFIG[key]))
        new_cfg["termux"] = bool(new_cfg.get("termux", DEFAULT_CONFIG["termux"]))

        if errors:
            return jsonify({"ok": False, "error": "Invalid config", "details": errors}), 400

        restart_required = (new_cfg["host"] != cfg["host"] or new_cfg["port"] != cfg["port"])
        with lock:
            save_config(config_path, new_cfg)
            cfg.clear()
            cfg.update(new_cfg)
        return jsonify({"ok": True, "restartRequired": restart_required, "config": cfg_public()})

    @app.post("/api/pull")
    def pull_route():
        data = request.get_json(silent=True) or {}
        model = str(data.get("model") or cfg["model"]).strip()
        if not model:
            return jsonify({"ok": False, "error": "model is required"}), 400
        ok = pull_model(cfg, model, repo_root)
        return jsonify({"ok": ok, "model": model}), (200 if ok else 502)

    @app.post("/api/chat")
    def chat_route():
        data = request.get_json(silent=True) or {}
        messages = data.get("messages")
        if not isinstance(messages, list) or not messages:
            return jsonify({"ok": False, "error": "messages must be a non-empty list"}), 400
        clean = []
        for message in messages[-20:]:
            if not isinstance(message, dict):
                continue
            role = str(message.get("role") or "")
            content = message.get("content")
            if role in ("system", "user", "assistant") and isinstance(content, str):
                clean.append({"role": role, "content": content})
        if not clean:
            return jsonify({"ok": False, "error": "messages must contain text content"}), 400
        if cfg.get("systemPrompt") and not any(m["role"] == "system" for m in clean):
            clean.insert(0, {"role": "system", "content": cfg["systemPrompt"]})
        model = str(data.get("model") or cfg["model"])
        try:
            temperature = float(data.get("temperature", cfg["temperature"]))
            max_tokens = int(data.get("maxTokens") or data.get("max_tokens") or cfg["maxTokens"])
        except Exception:
            return jsonify({"ok": False, "error": "temperature/maxTokens must be numeric"}), 400

        payload = {
            "model": model,
            "messages": clean,
            "stream": False,
            "options": {"temperature": temperature, "num_predict": max_tokens},
        }
        try:
            import requests

            response = requests.post(
                cfg["ollamaUrl"] + "/api/chat",
                json=payload,
                timeout=(5, int(cfg.get("requestTimeout") or 120)),
            )
        except Exception as exc:
            return jsonify({"ok": False, "error": f"Ollama unreachable: {exc}"}), 502
        if response.status_code != 200:
            return jsonify({
                "ok": False,
                "error": f"Ollama HTTP {response.status_code}",
                "detail": response.text[:1000],
            }), 502
        try:
            data_out = response.json()
        except Exception:
            return jsonify({"ok": False, "error": "Ollama returned invalid JSON"}), 502
        reply = (data_out.get("message") or {}).get("content") or ""
        return jsonify({"ok": True, "reply": reply, "model": model, "raw": data_out})

    @app.post("/v1/chat/completions")
    def openai_chat():
        data = request.get_json(silent=True) or {}
        messages = data.get("messages")
        if not isinstance(messages, list) or not messages:
            return jsonify({"error": "messages must be a non-empty list"}), 400
        clean = []
        for message in messages[-20:]:
            if not isinstance(message, dict):
                continue
            role = str(message.get("role") or "")
            content = message.get("content")
            if role in ("system", "user", "assistant") and isinstance(content, str):
                clean.append({"role": role, "content": content})
        if not clean:
            return jsonify({"error": "messages must contain text content"}), 400
        model = str(data.get("model") or cfg["model"])
        try:
            temperature = float(data.get("temperature", cfg["temperature"]))
            max_tokens = int(data.get("max_tokens") or data.get("maxTokens") or cfg["maxTokens"])
        except Exception:
            return jsonify({"error": "temperature/max_tokens must be numeric"}), 400

        payload = {
            "model": model,
            "messages": clean,
            "temperature": temperature,
            "max_tokens": max_tokens,
            "stream": False,
        }
        try:
            import requests

            response = requests.post(
                cfg["ollamaUrl"] + "/v1/chat/completions",
                json=payload,
                timeout=(5, int(cfg.get("requestTimeout") or 120)),
            )
        except Exception as exc:
            return jsonify({"error": f"Ollama unreachable: {exc}"}), 502
        if response.status_code != 200:
            return jsonify({"error": f"Ollama HTTP {response.status_code}", "detail": response.text[:1000]}), 502
        return Response(response.content, mimetype="application/json")

    @app.get("/v1/models")
    def openai_models():
        data = list_models(cfg)
        items = []
        for model in data:
            name = str(model.get("name") or model.get("model") or "")
            if name:
                items.append({"id": name, "object": "model", "created": 0, "owned_by": "ollama"})
        return jsonify({"object": "list", "data": items})

    @app.post("/api/ollama/start")
    def start_route():
        ok = start_ollama(cfg, repo_root)
        return jsonify({"ok": ok, "running": ollama_running(cfg)})

    return app


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def display_urls(cfg: dict) -> list:
    host = str(cfg.get("host") or "127.0.0.1")
    port = int(cfg.get("port") or 8000)
    urls = []
    if host in ("0.0.0.0", "::", ""):
        urls.append(f"http://127.0.0.1:{port}/")
        try:
            ips = socket.gethostbyname_ex(socket.gethostname())[2]
            for ip in ips:
                if ip and not ip.startswith("127."):
                    urls.append(f"http://{ip}:{port}/")
                    break
        except Exception:
            pass
    else:
        urls.append(f"http://{host}:{port}/")
    return urls


def run_checks(cfg: dict, repo_root: Path, config_path: Path) -> bool:
    print_banner()
    print(f"{BLUE}Repo root:{RESET} {WHITE}{repo_root}{RESET}")
    print(f"{BLUE}Config:{RESET} {WHITE}{config_path}{RESET}")
    print(f"{BLUE}Mode:{RESET} {WHITE}{'Termux' if cfg.get('termux') else 'Desktop'}{RESET}")
    print()
    print(f"{BLUE}Ollama URL:{RESET} {WHITE}{cfg['ollamaUrl']}{RESET}")
    running = ollama_running(cfg)
    print(f"{BLUE}Ollama:{RESET} {WHITE}{'running' if running else 'not running'}{RESET}")
    models = list_models(cfg)
    print(f"{BLUE}Models:{RESET} {WHITE}{len(models)}{RESET}")
    for model in models[:10]:
        print(f"  - {model.get('name') or model.get('model')}")
    if cfg["model"] in model_names(cfg):
        print(f"{BLUE}Default model:{RESET} {WHITE}{cfg['model']} (ready){RESET}")
    else:
        print(f"{BLUE}Default model:{RESET} {WHITE}{cfg['model']} (not installed){RESET}")
    print()
    ready = running and cfg["model"] in model_names(cfg)
    print(f"{BLUE}Status:{RESET} {WHITE}{'READY' if ready else 'NOT READY'}{RESET}")
    return ready


def parse_args():
    parser = argparse.ArgumentParser(
        description="GhostCode Local Gateway: offline Ollama + local web UI + API."
    )
    parser.add_argument("--host", help="Bind host (default: 127.0.0.1; use 0.0.0.0 for LAN)")
    parser.add_argument("--port", type=int, help="Bind port (default: 8000)")
    parser.add_argument("--model", help="Default Ollama model")
    parser.add_argument("--ollama", help="Ollama base URL, e.g. http://127.0.0.1:11434")
    parser.add_argument("--no-browser", action="store_true", help="Do not open the browser")
    parser.add_argument("--no-auto-pull", action="store_true", help="Do not pull the model on startup")
    parser.add_argument("--no-start-ollama", action="store_true", help="Do not start the Ollama server")
    parser.add_argument("--install-ollama", action="store_true", help="Try to install Ollama (Windows winget)")
    parser.add_argument("--termux", action="store_true", help="Force Termux mode")
    parser.add_argument("--check", action="store_true", help="Check setup and exit")
    parser.add_argument("--pull", metavar="MODEL", help="Pull a model and exit")
    parser.add_argument("--print-config", action="store_true", help="Print the effective JSON config and exit")
    parser.add_argument("--reset-config", action="store_true", help="Delete the saved config before starting")
    parser.add_argument("--version", action="version", version="GhostCode Local Gateway 1.0")
    return parser.parse_args()


def main() -> None:
    _enable_windows_unicode()
    args = parse_args()
    from flask import Flask  # noqa: F401  (ensure the bootstrap installed it)

    repo_root = resolve_repo_root()
    config_path = repo_root / "config" / CONFIG_NAME
    if args.reset_config and config_path.exists():
        config_path.unlink()

    cfg = load_config(config_path)
    if args.host:
        cfg["host"] = args.host
    if args.port:
        cfg["port"] = args.port
    if args.model:
        cfg["model"] = args.model
    if args.ollama:
        cfg["ollamaUrl"] = args.ollama.rstrip("/")
    if args.termux or is_termux():
        if not cfg.get("termux"):
            cfg["termux"] = True
            save_config(config_path, cfg)

    if not config_path.exists():
        save_config(config_path, cfg)
        print(f"==> Created {config_path}")

    if not (1 <= int(cfg.get("port") or 8000) <= 65535):
        print("!! Port must be between 1 and 65535.")
        raise SystemExit(2)

    if args.print_config:
        print(json.dumps(public_config(cfg), indent=2, ensure_ascii=False))
        return

    if args.check:
        raise SystemExit(0 if run_checks(cfg, repo_root, config_path) else 1)

    if args.pull:
        if not cfg["autoStartOllama"] and not ollama_running(cfg) and args.no_start_ollama:
            print("!! Ollama is not running and --no-start-ollama was passed.")
            raise SystemExit(1)
        if not ollama_running(cfg):
            start_ollama(cfg, repo_root, install=args.install_ollama)
        ok = pull_model(cfg, args.pull, repo_root)
        raise SystemExit(0 if ok else 1)

    if cfg.get("autoStartOllama") and not args.no_start_ollama:
        start_ollama(cfg, repo_root, install=args.install_ollama)

    if cfg.get("autoPullModel") and not args.no_auto_pull:
        ensure_model(cfg, repo_root, auto_pull=True, do_pull=True)
    else:
        if cfg["model"] not in model_names(cfg):
            print(f"!! Model '{cfg['model']}' is not installed. Use --pull {cfg['model']} or enable auto-pull.")

    app = create_app(cfg, repo_root, config_path)
    urls = display_urls(cfg)
    print_banner()
    print(f"{BLUE}Repo root:{RESET} {WHITE}{repo_root}{RESET}")
    print(f"{BLUE}Config:{RESET} {WHITE}{config_path}{RESET}")
    print(f"{BLUE}Model:{RESET} {WHITE}{cfg['model']}{RESET}")
    print(f"{BLUE}Ollama:{RESET} {WHITE}{cfg['ollamaUrl']}{RESET}")
    for index, url in enumerate(urls):
        label = "Local" if index == 0 else "LAN"
        print(f"{BLUE}{label}: {RESET} {WHITE}{url}{RESET}")
    if urls:
        print(f"{BLUE}API:{RESET} {WHITE}{urls[0].rstrip('/')}/v1/chat/completions{RESET}")
    print()
    print(f"{WHITE}Open the URL above in a browser. Press Ctrl+C to stop.{RESET}")
    print()

    if not args.no_browser and urls:
        threading.Timer(1.2, lambda: webbrowser.open(urls[0])).start()

    try:
        app.run(host=cfg["host"], port=int(cfg["port"]), threaded=True, debug=False, use_reloader=False)
    except KeyboardInterrupt:
        print("\nShutting down.")


if __name__ == "__main__":
    # Dependencies are bootstrapped before Flask/requests are imported below.
    bootstrap(BASE_DIR)
    main()