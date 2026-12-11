# GhostCode Local AI (Python)

A local, offline AI gateway for GhostCode. It shows the GhostCode ASCII banner and
ghost, uses a local Ollama model to answer, optionally routes the intent with a
small bundled MLP (or a keyword fallback), retrieves project notes from `skills/`
with BM25, and exposes an HTTP gateway that Luau (Roblox or Lune) can call. No
cloud service is involved, and the Python package has no third-party runtime
dependencies (standard library only, Python 3.10+).

```
user message -> intent router (local MLP when valid, otherwise keywords)
              -> BM25 over skills/*.md + README.md
              -> Ollama /api/chat -> reply
```

The optional HTTP server exposes the same flow as an OpenAI-compatible gateway so
Luau can call it from another process or device.

---

## Requirements

- Python 3.10+ (tested on 3.14). No `pip install` is required.
- [Ollama](https://ollama.com/download) with a model installed, for example:

```bash
ollama pull llama3.2:1b
# or a code-oriented model:
ollama pull qwen2.5-coder:1.5b
```

Ollama must be running (`ollama serve`; the installer usually starts it
automatically). The first request can take a few seconds while the model loads
into memory.

---

## Quick start

From the repository root:

```bash
# list the models available in Ollama
python python/run_ai.py --models

# a single answer (prints only the reply)
python python/run_ai.py "make a sign with the text Hello"

# interactive chat (/exit, /reset, /models, /help)
python python/run_ai.py --chat
```

From the `python/` folder (the launcher adds the package folder to `sys.path`):

```bash
cd python
python run_ai.py "make a sign"
python run_ai.py --gateway --port 8765
python -m ghostcode_ai --models
```

Stop a running gateway with `Ctrl+C`.

By default the ASCII banner and ghost are shown when you start the gateway
(`--gateway`/`--serve`) or open interactive chat (`--chat`, or no message).
One-shot commands stay quiet on stdout so they can be piped; add `--banner` to
show the art on stderr there. Use `--no-banner` to hide it everywhere.

JSON output for integrations:

```bash
python python/run_ai.py --json "what is a RemoteEvent?"
```

---

## Using it from Python

The package lives in `python/ghostcode_ai`. If you run from the repository root,
add `python` to `sys.path`; if you run from inside `python/`, the import works
directly.

```python
import sys
sys.path.insert(0, "python")  # remove this if running from inside python/

from ghostcode_ai import LocalAssistant

assistant = LocalAssistant(model="llama3.2:1b")
reply = assistant.ask("make a script that creates a sign")
print(reply)
```

`ask()` returns plain text. To see the intent and the sources used, call
`ask_ex()`:

```python
answer = assistant.ask_ex("give me an example of UIGridLayout")
print(answer.reply)
print(answer.intent, answer.intent_confidence, answer.intent_source)
print(answer.rag_used, answer.sources)
```

With conversation history (the assistant keeps only the last N messages):

```python
history = []
first = assistant.ask_ex("make a sign", history)
history.append({"role": "user", "content": "make a sign"})
history.append({"role": "assistant", "content": first.reply})

second = assistant.ask_ex("now do it with a different color", history)
print(second.reply)
```

Useful options:

```python
LocalAssistant(
    model="qwen2.5-coder:1.5b",
    ollama_url="http://127.0.0.1:11434",
    k=4,                # RAG chunks per request
    use_rag=False,      # disable project notes
    use_intent=False,   # disable routing (direct conversation)
    history_limit=20,
    temperature=0.3,
    max_tokens=512,
    timeout=180,
)
```

If Ollama is not reachable, `ask()` raises `OllamaError` (exported as
`ghostcode_ai.OllamaError`) with the cause. Nothing is invented.

### RAG and the index

The BM25 index is built from `skills/*.md` and the root `README.md`. The first
query (or `--rag`) creates `python/rag/index/index.json`; after that it is
reused. If you edit the skills, rebuild:

```bash
python python/run_ai.py --build-index
```

The index stores a signature (size/mtime) of the sources and rebuilds itself when
something changes. To inspect it without calling Ollama:

```bash
python python/run_ai.py --rag "UIGridLayout cell spacing" --k 3
python python/run_ai.py --rag "DataStore" --json
```

The corpus is a few hundred KB across ~33 source files and ~670 chunks; building
takes under a second and search is instant.

### Local intent classifier (MLP)

There is a small MLP in `parameter/` (on the order of 2.9 million parameters per
`metadata.json`). The loader is **strict**: it reads `metadata.json`, checks every
tensor as little-endian float32 against the declared shapes, and only runs if
everything matches. If it does not match, the model is marked not ready, the
problems are listed, and the assistant falls back to a keyword router with the
eight classes: `gerar_codigo`, `explicar_codigo`, `corrigir_erro`, `otimizar`,
`conceitos`, `exemplo`, `conversa`, `ensinar`.

The current `parameter/` snapshot is mixed: the metadata describes
512 -> 1024 -> 2048 -> 128, but the weight/bias bins do not match those shapes,
and the metadata input size is 512 while the feature extractor produces 256.
That is why the helper reports `source=fallback` today. This is intentional: it
refuses to load incompatible weights and return garbage. Check it with:

```bash
python python/run_ai.py --intent "make a script"
python python/run_ai.py --intent "got a nil index error"
```

The output shows `source=model` when the MLP actually runs. To use the MLP,
export the weights from the original checkpoint in the format described in
`parameter/README.md` (float32 LE, row-major `[out][in]`, biases as JSON or
float32) and make the first layer accept the extractor's 256 features. The
snapshot details are in `parameter/README.md`.

---

## Using it from Luau

Luau cannot run Python. The bridge is HTTP: the Python server runs on the machine
and Luau calls the OpenAI-compatible API using the existing client in
`luau/src/gateway_client.lua`.

### 1. Start the gateway

From the repository root:

```bash
python python/run_ai.py --gateway --host 127.0.0.1 --port 8765
```

With a token (recommended if exposed on a LAN):

```bash
python python/run_ai.py --gateway --port 8765 --token MY_TOKEN
```

The default port is 8765. The root page (`/`) shows the ASCII art and a small chat
box; the endpoints are listed below.

### 2. Lune / Termux

A ready example is `luau/examples/python_ai_chat.luau`.

```lua
--!nocheck
-- Start the Python gateway first:
--   python python/run_ai.py --gateway --port 8765
local Gateway = require("../src/gateway_client")
local luneBackend = require("../src/hosts/lune/gateway_http")

Gateway.setHttpBackend(luneBackend)
Gateway.configure({
    baseUrl = "http://127.0.0.1:8765",
    model = "llama3.2:1b",
    temperature = 0.3,
    maxTokens = 512,
})

local health, healthError = Gateway.health()
if not health then
    warn("health failed: " .. tostring(healthError))
    return
end
print("models: " .. table.concat(health.ollama.models, ", "))

local reply, chatError = Gateway.generate("Write a Luau function that creates a sign.")
if reply then
    print("GhostCode: " .. reply)
else
    warn("chat failed: " .. tostring(chatError))
end
```

Run it from the repository root:

```bash
lune run luau/examples/python_ai_chat.luau
```

The client uses `/api/health`, `/api/models` and `/v1/chat/completions`; the
server implements all three. With `--token`, send
`Authorization: Bearer TOKEN` (the client accepts `token = "..."` in
`configure`).

### 3. Roblox / executor

The same client works in an executor with `HttpService` (or the global
`request`/`http_request`):

```lua
local Gateway = require(path.to.gateway_client)

Gateway.configure({
    baseUrl = "http://127.0.0.1:8765",
    model = "llama3.2:1b",
    -- token = "MY_TOKEN", -- only if the server was started with --token
})

local reply, err = Gateway.generate("make the sky purple and create a sign")
print(reply or err)
```

For chat with history:

```lua
local reply, err = Gateway.chat({
    { role = "system", content = "You are GhostCode." },
    { role = "user", content = "make a sign" },
}, { model = "llama3.2:1b" })
```

Important limitation: Roblox `HttpService` only allows `http://` for
localhost/`127.0.0.1`/`::1`. Keep the server on the client's machine, or use an
HTTPS reverse proxy for LAN access (and a token). The client also rejects
non-local `http://` by design.

---

## Skills, Helper Center and the scoped manifest

`--skills` lists every skill (including `helper_center`), `--skill <id>` prints
one, and `--helper` prints the full no-code guide. The skill library is loaded
from `skills/*.md` plus optional JSON manifests in `skills/manifests/`.

`--manifest` builds `daemons/watch/context_manifest.json`: a scoped index of the
files the AI may read, with sizes, SHA-256 hashes, languages and short summaries.
`--watch` polls it and prints updates. The policy is
`daemons/watch/file_policy.json`; it allowlists patterns and excludes binaries,
assets, legacy code, `.git`, `__pycache__`, large files and local secret configs.
The manifest is context, not permission to edit anything.

---

## Autonomous agent and model routing

`--autonomous "goal"` runs a bounded loop: plan with the model, execute
read-only tools (`search_skills`, `read_skill`, `read_file`, `rag_query`,
`manifest`, `context_status`, `answer`), verify with a second model call, and
retry if the verifier says `MISSING`. Budgets:

```bash
python python/run_ai.py --autonomous "review the loadstring entry" \
  --max-steps 6 --max-calls 8 --max-seconds 120 --max-retries 2
```

Add `--json` for a machine-readable report with plan, steps, evidence,
verification, retries, model and timings. Default tools are read-only; writes,
deletes and shell commands are not registered. The agent never scans a game
folder or the whole repository.

`config/models.json` defines cheap/balanced/power tiers. Use:

```bash
python python/run_ai.py --model-tier cheap "what is a RemoteEvent?"
python python/run_ai.py --model-tier power "review this architecture"
python python/run_ai.py --model-chain llama3.2:1b,qwen2.5-coder:7b "make a sign"
```

`--model-chain` tries models in order and uses the first successful reply.
`compress_prompt()` (used by callers that need it) trims long prompts while
keeping the head/tail; `budget_report()` estimates token cost. Local models cost
no API money; API models cost per token, so check provider pricing.

---

## Roblox Helper Center client

`luau/src/helper_center_client.lua` is a small loadstring-friendly client. Start
the gateway, edit the `CONFIG` block in
`luau/examples/helper_center_loadstring.luau`, and run it:

```lua
local CONFIG = {
    task = "make a sign at the spawn that says Open",
    baseUrl = "http://127.0.0.1:8765",
    model = "llama3.2:1b",
    token = "",
}

local ok, loader = pcall(loadstring, game:HttpGet(
    "https://raw.githubusercontent.com/manhadev/GhostCode/main/luau/src/helper_center_client.lua"
))
if ok and type(loader) == "function" then
    local reply, err = loader():run(CONFIG)
    print(reply or err)
end
```

The client prints the ASCII banner/ghost, posts to `/api/chat`, and returns the
reply. With `--token`, set `token` in the config. Keep the gateway on
`127.0.0.1` for Roblox `HttpService`; LAN access needs an HTTPS reverse proxy
and a token.

---

## Server API

Default: `http://127.0.0.1:8765`. With `--token`, every route requires
`Authorization: Bearer TOKEN` or `X-GhostCode-Token: TOKEN`.

| Method / route | Use |
|---|---|
| `GET /api/health` | Status: model, Ollama, intent, RAG chunks |
| `GET /api/models`, `GET /v1/models` | Model list (native and OpenAI shapes) |
| `POST /api/chat` | `{"message": "..."}` or `{"messages": [...]}` -> `{"reply": ...}` |
| `POST /v1/chat/completions` | OpenAI-compatible, no streaming (single response) |
| `POST /api/intent` | `{"text": "..."}` -> intent, confidence and source |
| `GET /api/rag?q=...&k=3` | Retrieve chunks without calling the model |
| `GET /` | Gateway page with the ASCII art and chat box |

OpenAI-compatible example:

```bash
curl http://127.0.0.1:8765/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "llama3.2:1b",
    "messages": [{"role": "user", "content": "make a script that creates a sign"}]
  }'
```

Response (abridged):

```json
{
  "choices": [{
    "message": {"role": "assistant", "content": "..."},
    "finish_reason": "stop"
  }]
}
```

Native example:

```bash
curl -X POST http://127.0.0.1:8765/api/chat \
  -H "Content-Type: application/json" \
  -d '{"messages": [{"role": "user", "content": "make a sign"}]}'
```

`/v1/chat/completions` accepts `temperature` and `max_tokens`; it does not
stream (the Luau client used here also requests `stream: false`).

---

## Tests

From inside `python/`:

```bash
python -m unittest discover -v
```

The tests use a local fake Ollama server and need no Ollama, model or internet.
They cover the HTTP client, feature contract, strict MLP loading, fallback, RAG
(including index rebuilding), the assistant, HTTP endpoints, the gateway web page,
the CLI (including the banner, `--gateway` alias, `--helper`, `--skills`, `--skill`
and `--manifest`), skills, model routing/compression, the scoped manifest and the
bounded autonomous agent. The suite currently has 61 tests.

---

## Layout

```
python/
  run_ai.py                     launcher (repo root -> package)
  ghostcode_ai/
    __init__.py
    art.py                      ASCII banner/ghost shown by CLI and web page
    assistant.py                orchestration + prompt with context
    autonomy.py                 bounded read-only plan/verify/retry agent
    client.py                   OllamaClient (urllib)
    intent.py                   features, strict MLP loader, keyword fallback
    models.py                   model tiers, routing, compression, cost estimates
    paths.py                    default paths
    rag.py                      Markdown chunks, BM25, JSON index
    server.py                   HTTP gateway for Luau (stdlib http.server)
    skills.py                   skill library + Helper Center
    tools.py                    read-only tool registry/allowlist
    watch.py                    scoped manifest builder/poller
    cli.py                      command line
  tests/                        stdlib tests (unittest)
  rag/index/index.json          generated index (regenerable)
```

The corpus lives in `skills/` (repo root) and the MLP in `parameter/` (repo
root), as it did before.

---

## Troubleshooting

**`Cannot reach Ollama` / `Ollama unreachable`**
Check that `ollama serve` is running and the URL (`--ollama-url`). Test with
`python python/run_ai.py --models`.

**Model not found**
`ollama pull llama3.2:1b` (or the model passed with `--model`).

**Port in use**
Use `--port 8766` (gateway) or `--port 8001` if you also use the old gateway.

**Stale index**
Run `python python/run_ai.py --build-index` after editing `skills/` or `README.md`.

**`source=fallback` in `--intent`**
Expected with the current `parameter/` snapshot (inconsistent shapes). See the
"Local intent classifier" section; keyword routing still works.

**Windows**
If `python` does not exist, use `py -3`. The script writes UTF-8; very old
consoles may need `chcp 65001`. Nothing needs to be installed with pip.

**Firewall / LAN**
The default is `127.0.0.1`. For `--host 0.0.0.0`, set `--token`, open the port
only on a trusted network and do not expose it to the internet. Roblox only
allows plain HTTP locally without an HTTPS reverse proxy.

---

## Relation to the old gateway

`ghostcode_local.py` is now under `legacy/ghostcode_local.py` and remains in the
repository: it has the web page, config and Ollama proxy (and the `ollama_local`
provider used by GhostCode). The `python/` folder is the local "brain" —
generation, intent, RAG, skills, model routing and the read-only autonomous
agent — and exposes an OpenAI-compatible endpoint for Luau. Both can point at
the same Ollama; choose one, or use the old gateway when you want its web
interface.

Security: the server does not send prompts to a cloud; it talks to Ollama on
`127.0.0.1`. Content recovered from `skills/` enters the prompt as project notes.
Do not paste secrets into text you send to the agent.

## License

MIT, same as the repository. See `../LICENSE`.
