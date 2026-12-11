# Helper Center

Welcome. You do not need to understand programming to use GhostCode. This skill
is the front door: it tells you what to run, what to edit, what to leave alone,
and what to do when something fails.

If you are already in a chat with GhostCode, ask:

> Helper Center: guide me through using the tool step by step.

Or run the command directly:

```bash
python python/run_ai.py --helper
```

## The 5-minute start

1. Check that Python 3.10+ and Ollama are available:

   ```bash
   python python/run_ai.py --models
   ```

   If Ollama is not installed, install it from https://ollama.com/download and
   run `ollama pull llama3.2:1b`.

2. Ask one simple question:

   ```bash
   python python/run_ai.py "make a sign that says Hello"
   ```

3. If you want a chat box:

   ```bash
   python python/run_ai.py --chat
   ```

4. If you want the HTTP gateway for Luau:

   ```bash
   python python/run_ai.py --gateway --port 8765
   ```

Stop the gateway with `Ctrl+C`.

## What the folders mean

```
GhostCode/
  README.md                 start here
  python/                   local Python AI, CLI, gateway, tests
    run_ai.py               the main command
    ghostcode_ai/           the Python package
    tests/                  40+ tests
  luau/                     Luau client/hosts and examples
  src/                      Roblox agent, core modules, UI, loadstring entry
    loadstring/             hosted loadstring entry and integration
    core/                   agent, autonomy, models, skills, art, helpers
  daemons/                  automation and the scoped watcher
    automation/             project loop policy + Luau driver
    watch/                  file policy and manifest generation
  skills/                   markdown skill references + JSON manifests
  config/                   JSON configuration (models, providers, etc.)
  parameter/                optional intent MLP weights
  legacy/                   old gateway/neural nets kept for compatibility
  dist/                     built loadstring bundle
```

You normally do not need to open these folders. The Helper Center and the CLI
are meant to hide the details.

## Using it without code

### One-shot answers

```bash
python python/run_ai.py "explain what a RemoteEvent is"
python python/run_ai.py --json "make a sign with the text Hello"
```

`--json` prints machine-readable output (reply, intent, sources) for scripts and
other tools.

### Chat

```bash
python python/run_ai.py --chat
```

Commands inside chat: `/exit`, `/reset`, `/models`, `/help`.

### Helper Center, skills and manifest

```bash
python python/run_ai.py --helper
python python/run_ai.py --skills
python python/run_ai.py --skill helper_center
python python/run_ai.py --manifest
```

`--skills` lists the skill library. `--skill <id>` prints one skill. `--manifest`
builds `daemons/watch/context_manifest.json`: a scoped index of the files the AI
may read, with sizes, hashes and short summaries.

### The scoped daemon

The watcher does not walk a game folder or every file in the repository. It uses
`daemons/watch/file_policy.json` and reads only the allowlisted patterns. It
records hashes so it can tell what changed and rebuild the manifest without
re-reading everything.

```bash
python python/run_ai.py --watch
```

The manifest is a context pack, not a permission to edit anything. The default
autonomy tools are read-only.

## Using it from Roblox without editing source

The friendly path is a loadstring snippet with a small config block. You edit the
text inside the config, not the tool source.

Create a LocalScript (or paste into an executor) and edit the three values:

```lua
--!nocheck
local CONFIG = {
    task = "make the sky purple and create a sign",
    baseUrl = "http://127.0.0.1:8765",
    model = "llama3.2:1b",
}

-- Load the helper client from the repository (or bundle it in your experience).
local url = "https://raw.githubusercontent.com/manhadev/GhostCode/main/luau/src/helper_center_client.lua"
local ok, Helper = pcall(loadstring, game:HttpGet(url))
if not ok or type(Helper) ~= "function" then
    warn("Could not load the helper client. Check your HTTP/loadstring permissions.")
    return
end

local helper = Helper()
local reply, err = helper:run(CONFIG)
if reply then
    print("GhostCode: " .. reply)
else
    warn("GhostCode error: " .. tostring(err))
end
```

Start the Python gateway first:

```bash
python python/run_ai.py --gateway --port 8765
```

The helper client calls `/api/chat` and prints the reply. If you use
`--token`, include it in the config and the client will send the header. The
client also prints the ASCII banner/ghost when it starts.

If your executor blocks `loadstring`/`HttpGet`, use the bundled loadstring entry
or ask the Helper Center for the next safest option. Do not paste secrets into
the config.

The ready-to-edit example is `luau/examples/helper_center_loadstring.luau`; the
client is `luau/src/helper_center_client.lua`. It prints the ASCII banner/ghost,
posts to `/api/chat`, and returns the reply. With `--token`, set `token` in the
config.

### The Roblox intro

When the main `GhostCodeAI.luau` bundle runs, it prints the ASCII banner/ghost
and shows a short welcome: the Opencode-style logo, the text **Thanks for using
ghostcode** in a Papyrus/Undertale-style font, an entrance animation, a short
hold, and an exit animation. Press **SKIP** to close it early, or run `/intro` in
chat to replay it. The image id is configurable in `src/ui/intro.lua` (or pass
`{ imageId = ... }` when calling `IntroMod.show`); the default uses the project
logo asset.

## How to ask for good results

Use a short goal plus the important constraints:

- Good: `Make a sign at the spawn that says "Open" and keep it visible.`
- Better: `Create a ScreenGui sign at the spawn with TextLabel text "Open", white text on a dark frame, anchored to the center, and do not change anything else.`
- For code: include the app/API, the expected input/output, and whether the change should be server-side or client-side.
- For audits: say what to scan and what to ignore; the default is read-only.

The AI can use skills, read repo files and retrieve project notes. It can plan,
execute read-only checks, verify, and retry within a budget. By default it does
not rewrite your game code or repository files.

## Autonomy in plain language

- `/goal make a sign` in Roblox starts a task plan, runs Luau steps, verifies
  the result, and can retry if the verifier says something is missing.
- `--autonomous "goal"` in Python does the same for repo-scoped, read-only tools:
  list/read skills, search skills, read allowed files, query the RAG index, then
  verify with a second model call. It prints a JSON report with plan, steps,
  evidence, verification and retries.
- Budgets are explicit: max steps, max model calls, max runtime, max output
  characters. Hitting a budget stops the run and reports why.
- Tool policy: only allowlisted files/patterns. Binaries, assets, legacy code,
  `.git`, `__pycache__`, and large files are skipped. No writes by default.

If you want the AI to change files, that should be an explicit, separate action
with a backup and a diff review. The current default is intentionally safe.

## Model routing and cheap APIs

The Python gateway can choose a model tier instead of always using one model:

```bash
python python/run_ai.py --model-tier cheap "what is a RemoteEvent?"
python python/run_ai.py --model-tier power "review this architecture"
python python/run_ai.py --model-chain llama3.2:1b,qwen2.5-coder:7b "make a sign"
```

- `cheap`: small/fast models for routing, classification and short answers.
- `balanced`: default for code help and moderate edits.
- `power`: larger models for architecture, complex debugging and review.
- `--model-chain`: try models in order and use the first successful reply.
- `config/models.json` holds model IDs, providers, context windows and example
  costs. Prices change; check the provider before relying on them.
- Prompt compression keeps large contexts inside the model budget by trimming the
  middle and preserving the head/tail. It is a guardrail, not a substitute for a
  bigger context.

Local models cost no API money but need RAM/disk and may be less capable. API
models cost money per token. Start cheap, inspect the answer, then move up.

## Troubleshooting

**`Cannot reach Ollama`**
Start Ollama (`ollama serve`) and check `python python/run_ai.py --models`.

**Model not found**
`ollama pull llama3.2:1b` or use the model you have.

**Port already in use**
Use another `--port` (for example `8766`) for the gateway. The old legacy gateway
uses `8000`/`8001`.

**`source=fallback`**
The optional intent MLP snapshot in `parameter/` is inconsistent with the current
256-feature extractor. The system intentionally falls back to keyword routing.
That is not a crash.

**Stale RAG index**
Run `python python/run_ai.py --build-index` after editing `skills/` or the root
`README.md`.

**Roblox HTTP blocked**
Roblox `HttpService` only allows `http://` for localhost/`127.0.0.1`/`::1`. Keep
the gateway on the same machine, or use an HTTPS reverse proxy for LAN access
(with a token). The helper client rejects non-local plain HTTP by design.

**Old gateway**
`legacy/ghostcode_local.py` is the previous Flask/web UI gateway. The new
recommended gateway is `python/run_ai.py --gateway`.

## Safety and scope

- Use GhostCode only in games/repos you own or have permission to modify.
- Do not paste API keys, tokens, passwords or private player data into prompts.
- The default autonomous tools are read-only. Writes need an explicit, reviewed
  action and a backup.
- The project automation opens pull requests; it does not merge to `main`.
- Roblox-too-limits: respect Roblox Terms and other developers' rights.

## Manual: where things live

| Task | Command / file |
|---|---|
| List skills | `python python/run_ai.py --skills` |
| Read a skill | `python python/run_ai.py --skill <id>` |
| Build the scoped manifest | `python python/run_ai.py --manifest` |
| Watch scoped files | `python python/run_ai.py --watch` |
| Autonomous repo task | `python python/run_ai.py --autonomous "goal"` |
| Choose a model tier | `--model-tier cheap\|balanced\|power` |
| Try a model chain | `--model-chain a,b,c` |
| Start the Luau gateway | `python python/run_ai.py --gateway --port 8765` |
| Roblox helper example | `luau/examples/helper_center_loadstring.luau` |
| Replay the intro | `/intro` in chat |
| Project automation | `daemons/automation/automation.json` + `.luau` |
| Scoped watch policy | `daemons/watch/file_policy.json` |
| Model routing config | `config/models.json` |