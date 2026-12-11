# GhostCode Local Gateway

Run an offline Ollama model behind a local web gateway. The gateway gives you:

- a local web page with the GhostCode banner and ghost, a config panel, and a chat tester;
- a native Ollama endpoint (`/api/chat`) and an OpenAI-compatible endpoint (`/v1/chat/completions`);
- a model list endpoint (`/api/models`, `/v1/models`);
- a JSON config file (`config/ghostcode.local.json`) that the script creates and updates;
- optional auto-start for Ollama and automatic model download;
- Termux/Android support, including a Luau client for Lune.

Everything runs on your machine. The gateway does not send prompts to a cloud service.

---

## Quick start

Requirements:

- Python 3.10+ (with `venv` support)
- Git (only needed if you run the script outside a GhostCode checkout)
- Ollama (`https://ollama.com/download`)

From the repo root:

```bash
python legacy/ghostcode_local.py
```

On first run the script will:

1. create a virtual environment in `.venv` if needed;
2. install `requirements-local.txt` (`Flask`, `requests`);
3. create `config/ghostcode.local.json` with the default settings;
4. check for Ollama and start `ollama serve` if it is installed but not running;
5. pull `llama3.2:1b` if auto-pull is enabled (about 1.3 GB; CPU-friendly small model);
6. print the local URL and open it in your browser.

Default URL:

```text
http://127.0.0.1:8000/
```

If Ollama is not installed, the gateway still starts; the UI will show `Ollama offline`.
Install Ollama first, then restart the gateway.

Useful commands:

```bash
python legacy/ghostcode_local.py --check
python legacy/ghostcode_local.py --pull llama3.2:1b
python legacy/ghostcode_local.py --port 8001 --no-browser
python legacy/ghostcode_local.py --host 0.0.0.0 --port 8000
python legacy/ghostcode_local.py --print-config
python legacy/ghostcode_local.py --reset-config
```

`--reset-config` deletes the saved JSON before starting, restoring defaults.

---

## Configuration

The script writes `config/ghostcode.local.json` on first run and after **Save settings** in the UI.

Example:

```json
{
  "configVersion": 1,
  "host": "127.0.0.1",
  "port": 8000,
  "ollamaUrl": "http://127.0.0.1:11434",
  "model": "llama3.2:1b",
  "temperature": 0.3,
  "maxTokens": 512,
  "systemPrompt": "You are GhostCode, an autonomous AI assistant running inside Roblox. Reply concisely. When the user asks for code, output one Luau code block.",
  "apiToken": "",
  "autoStartOllama": true,
  "autoPullModel": true,
  "cors": true,
  "requestTimeout": 120,
  "termux": false,
  "repoUrl": "https://github.com/manhadev/GhostCode.git"
}
```

| Key | Meaning |
|---|---|
| `host` | Bind address. `127.0.0.1` is local-only. `0.0.0.0` exposes it to your LAN. |
| `port` | HTTP port. Default `8000`. |
| `ollamaUrl` | Ollama base URL. Default `http://127.0.0.1:11434`. |
| `model` | Default Ollama model. |
| `temperature` | `0.0` to `2.0`. |
| `maxTokens` | Maximum generated tokens (`1` to `8192`). |
| `systemPrompt` | System message added to chats that do not include one. |
| `apiToken` | Optional bearer/token guard. Leave empty for no auth. |
| `autoStartOllama` | Start `ollama serve` if it is not running. |
| `autoPullModel` | Pull the default model on first run if missing. |
| `cors` | Send browser CORS headers. Keep enabled for the web UI; use a token for LAN exposure. |
| `requestTimeout` | Proxy timeout in seconds (`1` to `3600`). |
| `termux` | Runtime flag set when the script detects Termux or `--termux` is used. |
| `repoUrl` | Repository used when the script needs to clone GhostCode. |

Changing `host` or `port` requires restarting the gateway. Other settings apply immediately.

Recommended small models:

```bash
ollama pull llama3.2:1b       # default, very small
ollama pull qwen2.5-coder:1.5b  # code-oriented
ollama pull llama3.2:3b       # slower, better on CPU with more RAM
```

Ollama owns model download. The Luau client does not download models; it calls the gateway.

---

## API

Base URL: `http://127.0.0.1:8000` (or the URL printed by the script).

### Health

```bash
curl http://127.0.0.1:8000/api/health
```

Response includes Ollama status, model count, configured model, and paths.

### List models

```bash
curl http://127.0.0.1:8000/api/models
curl http://127.0.0.1:8000/v1/models
```

`/api/models` is the native shape used by the web UI; `/v1/models` is the OpenAI shape.

### Native chat

```bash
curl -X POST http://127.0.0.1:8000/api/chat \
  -H "Content-Type: application/json" \
  -d '{
    "messages": [
      {"role": "user", "content": "Say hello in five words."}
    ]
  }'
```

Response:

```json
{
  "ok": true,
  "reply": "Hello there, friend.",
  "model": "llama3.2:1b",
  "raw": {}
}
```

### OpenAI-compatible chat

```bash
curl -X POST http://127.0.0.1:8000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "llama3.2:1b",
    "messages": [{"role": "user", "content": "Say hello in five words."}]
  }'
```

This returns the standard OpenAI `choices[0].message.content` shape, so existing
OpenAI clients can point `base_url` at `http://127.0.0.1:8000/v1`.

### Auth

If `apiToken` is non-empty, send either:

```bash
-H "Authorization: Bearer YOUR_TOKEN"
```

or:

```bash
-H "X-GhostCode-Token: YOUR_TOKEN"
```

The UI stores the token in `localStorage` under `ghostcode_token`.

### Pull a model through the API

```bash
curl -X POST http://127.0.0.1:8000/api/pull \
  -H "Content-Type: application/json" \
  -d '{"model":"llama3.2:1b"}'
```

This request blocks while the download runs.

---

## Luau client

Files:

- `luau/src/gateway_client.lua` — client module.
- `luau/src/hosts/lune/gateway_http.lua` — Lune/Termux HTTP backend.
- `luau/examples/gateway_chat.luau` — smoke test for Lune.

### Roblox executor / HTTP globals

The client auto-detects `request`, `http_request`, `syn.request`, `http.request`, or Roblox `HttpService:RequestAsync`. Use:

```lua
local Gateway = require(path.to.gateway_client)

Gateway.configure({
    baseUrl = "http://127.0.0.1:8000",
    model = "llama3.2:1b",
    temperature = 0.3,
    maxTokens = 512,
})

local reply, err = Gateway.generate("Say hello in five words.")
print(reply or err)
```

For a chat with history:

```lua
local reply, err = Gateway.chat({
    { role = "system", content = "You are concise." },
    { role = "user", content = "Write a Luau function that adds two numbers." },
}, { model = "llama3.2:1b" })
```

List models:

```lua
local models, err = Gateway.listModels()
print(table.concat(models or {}, ", "))
```

### Lune / Termux

Lune needs the included backend because it does not expose Roblox globals:

```lua
local Gateway = require("../src/gateway_client")
Gateway.setHttpBackend(require("../src/hosts/lune/gateway_http"))
Gateway.configure({ baseUrl = "http://127.0.0.1:8000", model = "llama3.2:1b" })

local reply, err = Gateway.generate("Say hello in five words.")
print(reply or err)
```

Run the included example from the repo root:

```bash
lune run luau/examples/gateway_chat.luau
```

The Lune adapter uses `@lune/net`; JSON uses `@lune/serde`.

### GhostCode provider

The gateway is registered as the `ollama_local` provider in:

- `src/core/providers.lua`
- `config/providers.json`
- `src/loadstring/GhostCodeSetup.luau`
- the rebuilt `src/loadstring/GhostCodeAI.luau` and `dist/GhostCodeAI.bundle.lua`

It uses the OpenAI-compatible base URL `http://127.0.0.1:8000/v1` and model `llama3.2:1b`. The built bundle was regenerated with `scripts/build_bundle.py`.

In Roblox, `HttpService` allows plain HTTP only for localhost. Run the gateway on the same machine as the client, or put a HTTPS reverse proxy in front for LAN access. The Luau client also refuses non-local `http://` URLs by design.

---

## Termux / Android

### 1. Install Python and Git

```bash
pkg update && pkg install -y python git
```

### 2. Run the gateway

From the GhostCode folder:

```bash
python legacy/ghostcode_local.py --termux
```

It detects Termux, writes `termux: true` in the runtime config flow, and prints the local URL. By default it binds `127.0.0.1`, which is correct for the phone itself. For other devices on the Wi-Fi network use `--host 0.0.0.0` and set an API token.

### 3. Install Lune for the Luau client

Termux can use the community Android build of Lune:

```bash
pkg update && pkg install -y curl libc++ zlib
curl -LO https://github.com/yanlvl99/lune-custom-build/releases/latest/download/lune-android-aarch64.tar.gz
tar -xzf lune-android-aarch64.tar.gz
mv lune $PREFIX/bin/
chmod +x $PREFIX/bin/lune
echo 'export LD_LIBRARY_PATH=$PREFIX/lib:$LD_LIBRARY_PATH' >> ~/.bashrc
exec bash
lune --version
```

Then run the smoke test from a second Termux session (the gateway must be running):

```bash
lune run /path/to/GhostCode/luau/examples/gateway_chat.luau
```

The Android build is interpreter-only and does not include FFI; the gateway client only needs `net` and `serde`, so it works.

### 4. Install Ollama in Termux

Ollama is not in the Termux package feed. Use a proot-distro Ubuntu container:

```bash
pkg install -y proot-distro
proot-distro install ubuntu
proot-distro login ubuntu
```

Inside Ubuntu:

```bash
curl -fsSL https://ollama.com/install.sh | sh
ollama pull llama3.2:1b
ollama serve
```

Leave that session running, or start it in another terminal/login. proot-distro shares the network namespace, so the Termux gateway can reach Ollama at `http://127.0.0.1:11434`. If it does not, set a different `ollamaUrl` in the config or use the machine's reachable address.

A helper pattern:

```bash
# Termux session A
proot-distro login ubuntu -- ollama serve

# Termux session B
python legacy/ghostcode_local.py --termux --no-auto-pull
lune run /path/to/GhostCode/luau/examples/gateway_chat.luau
```

If Ollama starts slowly, wait and check:

```bash
curl http://127.0.0.1:11434/api/tags
```

### Termux notes

- Keep the gateway bound to `127.0.0.1` unless you need LAN access; Android may change Wi-Fi addresses.
- The first model pull can be large and may use significant battery/storage.
- If `python` is not found, install it with `pkg install python`.
- If the gateway cannot bind the port, choose another with `--port 8001`.

---

## Troubleshooting

**Ollama offline / no models**

```bash
ollama serve
ollama pull llama3.2:1b
python legacy/ghostcode_local.py --check
```

**Port already in use**

```bash
python legacy/ghostcode_local.py --port 8001
```

**Model not found**

```bash
python legacy/ghostcode_local.py --pull llama3.2:1b
```

**HTTP blocked from Roblox/Luau**

Plain HTTP is allowed only for `localhost`, `127.0.0.1`, or `::1`. Use a gateway on the same machine, or a HTTPS reverse proxy for LAN access. The Luau client enforces the same rule.

**401 Unauthorized**

Send the configured token as `Authorization: Bearer ...` or `X-GhostCode-Token ...`, or clear `apiToken` in the config/UI.

**Config not saved**

Check that the process has write access to `config/` and that the JSON is valid. The UI shows validation errors inline.

**Windows firewall / LAN access**

Only bind `0.0.0.0` when needed. Allow the Python executable in Windows Defender Firewall for private networks, and set an API token. Do not expose the gateway directly to the internet.

---

## Files

```text
legacy/ghostcode_local.py              launcher, setup, web UI, API
requirements-local.txt          Flask + requests
config/ghostcode.local.json     generated config (local, not committed)
logs/ollama.log                 Ollama server log when auto-started
luau/src/gateway_client.lua     Luau gateway client
luau/src/hosts/lune/gateway_http.lua
luau/examples/gateway_chat.luau
```

The gateway is intentionally small: it is a proxy and a UI, not a model server. Ollama remains the model runtime.