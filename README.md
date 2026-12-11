# GhostCode

<p>
  <img alt="Version" src="https://img.shields.io/badge/version-4.2-blue">
  <img alt="Platform" src="https://img.shields.io/badge/platform-Roblox-blue">
  <img alt="Language" src="https://img.shields.io/badge/language-Luau-blue">
  <img alt="Local AI" src="https://img.shields.io/badge/local%20AI-Ollama-blue">
  <img alt="License" src="https://img.shields.io/badge/license-MIT-green">
</p>

<div align="center">
  <img src="assets/gifs/image.png" alt="GhostCode" width="400"/>
</div>

> **An autonomous AI with skills that lives inside Roblox**

---

## Local Ollama gateway (offline)

Want to use a model you downloaded yourself instead of a paid API? The repo
includes a local Python gateway that starts Ollama, serves a small web UI, and
exposes a local API:

```bash
python ghostcode_local.py
```

It creates `.venv`, installs `requirements-local.txt`, writes
`config/ghostcode.local.json`, starts `ollama serve` if needed, pulls
`llama3.2:1b` if auto-pull is enabled, and opens `http://127.0.0.1:8000/`.

The page includes the GhostCode banner/ghost, a settings form, a chat tester,
and the generated JSON config. The gateway also exposes:

- `POST /api/chat` (native format)
- `POST /v1/chat/completions` (OpenAI-compatible)
- `GET /api/models` and `GET /v1/models`
- `GET /api/health`

See [`LOCAL_GATEWAY.md`](LOCAL_GATEWAY.md) for the API, the Luau client,
Termux/Android setup, and troubleshooting. The Luau client is in
`luau/src/gateway_client.lua`; Lune/Termux can use it with
`luau/src/hosts/lune/gateway_http.lua`.

---

## What is GhostCode?

GhostCode is an AI agent that runs directly in Roblox through LocalScripts. It has a set of skills that let it **think, act, and adapt** inside the game environment — no external bots, no injected DLLs, just pure Luau running natively.

<div align="center">
  <img src="assets/gifs/demo.gif" alt="GhostCode Demo" width="300"/>
</div>

## Gallery

<div align="center">
  <img src="assets/gifs/demo.gif" alt="GhostCode Demo" width="420"/>
  <p><b>GhostCode in action</b></p>
</div>

<table>
  <tr>
    <td align="center">
      <img src="assets/gifs/dev.gif" alt="GhostCode Dev" width="280"/>
      <br />
      <b>Developer mode</b>
    </td>
    <td align="center">
      <img src="assets/gifs/vuln.gif" alt="Vulnerability scanning" width="280"/>
      <br />
      <b>Vulnerability scanning</b>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="assets/gifs/ghost_ideas_slow.gif" alt="Ghost ideas" width="280"/>
      <br />
      <b>Ghost ideas</b>
    </td>
    <td align="center">
      <img src="assets/gifs/neon.gif" alt="Neon mode" width="280"/>
      <br />
      <b>Neon mode</b>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="assets/gifs/support.gif" alt="GhostCode Support" width="280"/>
      <br />
      <b>Support</b>
    </td>
    <td align="center">
      <img src="assets/gifs/ghostcode.png" alt="GhostCode AI window" width="280"/>
      <br />
      <b>AI window</b>
    </td>
  </tr>
</table>

## GhostCode AI 4.2 (modular, mobile-first)

`src/GhostCodeAI.lua.txt` is the entry point. It loads the core modules and UI
views from `src/core` and `src/ui`; the API screen (`src/ui/api_view.lua`) and
the chat screen (`src/ui/chat_view.lua`) are separate files sharing
`src/ui/theme.lua`. The brain is a real model: you pick the provider, paste your
API key, choose a model and chat. When the model needs to act, it answers with
one `lua` code block; GhostCode runs that block in the client, sends the output
back and the model decides the next step.

![AI window](assets/gifs/ghostcode.png)

**Setup**

1. Run `src/GhostCodeAI.lua.txt` in an executor (it needs `loadstring` and an
   HTTP function such as `request`, `syn.request` or `http_request`), or use
   the hosted loadstring:

   ```lua
   loadstring(game:HttpGet("https://raw.githubusercontent.com/manhadev/GhostCode/refs/heads/main/src/loadstring/GhostCodeAI.luau"))()
   ```

2. The API tab opens first. Pick a provider, paste the key, confirm the model,
   and press **Connect & open chat**. The chat window then opens focused, ready
   to talk and run Luau. Use the **Model & API** chip or `Ctrl+G` to return to
   the API screen at any time.
3. Type what you want in the game, e.g. `make the sky purple and create a sign`.

The API screen (`src/ui/api_view.lua`) and the chat screen
(`src/ui/chat_view.lua`) are separate files that share `src/ui/theme.lua`, so
they keep the same black/white palette, logo, typography, and accent treatment.
On phones the window scales to almost the full viewport with larger touch
targets and a responsive layout.

**Providers built in:** OpenAI, Anthropic, Google Gemini, OpenRouter, Groq,
DeepSeek, Mistral, xAI Grok and any OpenAI-compatible endpoint (set the base URL).

**Controls**

| Action | How |
|---|---|
| API screen | click the **Model & API** chip or `Ctrl+G` |
| Autonomous mission | `/goal make the sky purple and create a sign` |
| Continuous autonomy | `/auto on` (proposes and runs the next mission) |
| Mission status | `/mission` |
| Run a snippet now | `/run print(game.PlaceId)` |
| Change model | `/model gpt-4o-mini` |
| Forget the chat | `/reset` |
| Stop the agent | the square button, or `/stop` |

### Autonomous missions

`/goal` turns GhostCode into a task agent instead of a chat:

1. **plan** - the model writes 3 to 6 verifiable steps for the goal;
2. **act** - it gets one step per turn, answers with a Luau block, GhostCode
   runs it and sends the output back;
3. **verify** - when the model says `DONE`, a second call checks the
   evidence and answers `OK` or `MISSING: ...`; if something is missing, the
   loop keeps fixing it;
4. **continue** - with `/auto on`, after a verified mission the model reads the
   game state, proposes the next small mission and starts it (up to 3 per run).

Mission mode runs code automatically at each step, because you approved the
mission once. With automatic execution off, GhostCode asks for that approval
before the first step; `Always` also turns automatic execution on. The square
button, `/stop`, or closing the window abort between steps. Limits: 10 steps per
mission and 3 missions per run by default, adjustable in the config.

### Project automation: `daemon/automation`

Two files implement a separate, project-scoped autonomy loop:

- `daemon/automation/automation.json` - the workflow: autonomy policy, scope,
  budget, skills, GitHub settings, steps, stop conditions, and logging.
- `daemon/automation/automation.luau` - the Luau driver. It loads the JSON,
  loads the skill registry from `src/core/skills.lua`, reads the selected skill
  documents, plans, runs Luau in a sandbox, verifies syntax/scope/secrets,
  creates a branch, commits a run log, and opens a pull request through the
  GitHub API. It never merges to main.

The autonomy model is intentionally different from the chat's `/auto` loop:
it is a declarative, policy-gated project loop. Read-only and allowlisted
actions run automatically; merges, deletions, secret access, and unsandboxed
code require explicit approval. Every step is logged, and tokens are redacted.

Run it with autostart disabled so you control the trigger:

```lua
_G.GHOSTCODE_AUTOMATION_AUTOSTART = false
local Automation = loadstring(game:HttpGet("https://raw.githubusercontent.com/manhadev/GhostCode/refs/heads/main/daemon/automation/automation.luau"))()
local json = game:HttpGet("https://raw.githubusercontent.com/manhadev/GhostCode/refs/heads/main/daemon/automation/automation.json")
local result = Automation.run(json, { goal = "Review the mobile API screen" })
print(result.summary)
```

Set `GH_TOKEN` or `GITHUB_TOKEN` (or `_G.GHOSTCODE_GH_TOKEN`) to a GitHub token
with contents and pull requests access. Never commit the token. The driver uses
`GH_TOKEN`/`GITHUB_TOKEN`, a `_G.GHOSTCODE_GH_TOKEN` global, or
`~/.config/ghostcode/gh_token` when running on a machine with file access.
The workflow targets `manhadev/GhostCode`; change `github.owner`/`repo` for a
fork. Use only repositories and games you own or have explicit permission to
modify.

**Security limits in this build**

- The execution environment has no `getgenv`, `loadstring`, `getrenv` or
  fallback to the executor globals; only the documented API is exposed.
- Code runs under a Luau instruction hook with an 8-second wall clock cap.
  `task.spawn`, `task.delay` and `task.defer` callbacks get their own guard.
  If the executor lacks `debug.sethook` or `setfenv`, execution is refused.
- API output and game text are capped and labelled as untrusted data before
  going back to the model, so a sign or attribute cannot inject instructions.
- Provider URLs must be `https://` (plain `http://` only for localhost) and
  responses are capped.
- `shared.GhostCode` exposes only status and the API screen opener; it cannot
  run code or read the key.

The API key is stored only on your machine, at `GhostCode/secret` in the
executor workspace, lightly obfuscated (base64 + XOR). `GhostCode/config.json`
keeps the non-secret settings and never the key. Older plaintext keys are
migrated on load. If the executor has no `writefile`, the key lives only for the
session. Nothing is written to this repository.

The model can only do what the client can: it can read and change the DataModel,
build UIs, inspect the game and run Luau. DataStore and server-only services are
not reachable from a LocalScript.

**Build the hosted loadstring**

`python scripts/build_bundle.py` writes `src/loadstring/GhostCodeAI.luau` and
`dist/GhostCodeAI.bundle.lua`. The bundle includes `src/ui/api_view.lua`, the
chat view, the core modules, and the entry point. The old settings modal was
removed in favor of the separate API screen.

## What It Can Do

- **Write scripts on the fly** — generates and executes LocalScripts/ModuleScripts in real-time
- **Reshape the world** — modifies instances, properties, lighting, physics, anything the API touches
- **Build UIs instantly** — creates full interfaces: menus, HUDs, dashboards, anything you can imagine
- **Scan for vulnerabilities** — maps out the game structure, finds exposed RemoteEvents, unprotected DataStores, client-side authority issues
- **Intercept & manipulate RemoteEvents** — listens, fires, blocks, spoofs client↔server communication
- **Access everything LocalScripts can** — `game`, `workspace`, `Players`, `ReplicatedStorage`, `RunService`, `UserInputService`, and more

## Deep Dive: Vulnerability Scanning & Remote Spy

<table>
<tr>
<td width="65%">

GhostCode's **VulnScanner** and **RemoteSpy** skills work together to audit Roblox games for security issues:

### RemoteEvent/RemoteFunction Analysis
- **Enumerates all Remotes** in `ReplicatedStorage`, `Workspace`, and nested instances
- **Detects unprotected Remotes** — no server-side validation, missing rate limits, no authentication
- **Identifies dangerous patterns** — `FireServer` with user-controlled arguments, `InvokeServer` returning sensitive data
- **Logs traffic** — captures args/returns in real-time for replay and fuzzing

### DataStore & DataModel Auditing
- **Finds unprotected DataStores** — `GetDataStore` calls without proper key scoping
- **Scans for client-side authority** — physics, movement, inventory, currency handled on client
- **Maps the DataModel** — full instance tree with properties, attributes, and scripts

### Exploitation Helpers
- **Argument fuzzing** — sends malformed/typed/overflow args to find crashes
- **Replay attacks** — re-fires captured RemoteEvents with modified payloads
- **Spoofing** — impersonates other players/clients in Remote calls

</td>
<td width="35%" align="center">
  <img src="assets/gifs/vuln.gif" alt="Vulnerability Scanning" width="280"/>
</td>
</tr>
</table>

## Full Roblox API Access

<table>
<tr>
<td width="65%">

GhostCode runs as a **LocalScript**, giving it access to the entire client-side Roblox API:

| Category | APIs |
|----------|------|
| **Core** | `game`, `workspace`, `script`, `plugin` |
| **Players** | `Players`, `LocalPlayer`, `PlayerScripts`, `PlayerGui` |
| **Replication** | `ReplicatedStorage`, `ReplicatedFirst`, `ServerStorage` (read) |
| **Services** | `RunService`, `UserInputService`, `ContextActionService`, `TweenService`, `Debris`, `CollectionService` |
| **UI** | `StarterGui`, `ScreenGui`, `Frame`, `TextLabel`, `TextButton`, `ImageLabel`, `ScrollingFrame`, `UICorner`, `UIStroke`, `UIListLayout`, `UIGridLayout` |
| **Instances** | `Instance.new`, `Clone`, `Destroy`, `FindFirstChild`, `GetChildren`, `GetDescendants`, `IsA`, `GetAttribute`, `SetAttribute` |
| **Physics** | `BasePart`, `Vector3`, `CFrame`, `RaycastParams`, `OverlapParams` |
| **Networking** | `RemoteEvent`, `RemoteFunction`, `BindableEvent`, `BindableFunction` |
| **Data** | `DataStoreService`, `HttpService`, `JsonEncode`, `JsonDecode` |
| **Scripting** | `require`, functions, events, `task`, `string`, `table`, `math` |

**Anything a LocalScript can do, GhostCode can do — autonomously.**

</td>
<td width="35%" align="center">
  <img src="assets/gifs/dev.gif" alt="GhostCode Dev" width="280"/>
</td>
</tr>
</table>

## The Idea

Drop a LocalScript in. GhostCode wakes up. It reads the game state, decides what to do, and acts — continuously, autonomously. Skills are just Lua modules it can load, combine, and improvise with. The "brain" is a lightweight decision loop that picks the right tool for the moment.

No training runs. No model weights. Just code that writes code.

## Quick Start

### Roblox

1. Run `src/GhostCodeAI.lua.txt` in an executor that provides `loadstring` and
   an HTTP function (`request`, `syn.request`, or `http_request`), or use the
   hosted loadstring:

   ```lua
   loadstring(game:HttpGet("https://raw.githubusercontent.com/manhadev/GhostCode/main/src/loadstring/GhostCodeAI.luau"))()
   ```

2. Open the API screen, choose a provider, paste the key, pick a model, and
   press **Connect & open chat**.
3. Type a command, e.g. `make the sky purple and create a sign`.

Use `/goal ...`, `/auto on`, `/run ...`, `/model ...`, and `/reset` for
autonomous missions and quick actions.

### Local / offline Ollama

```bash
python ghostcode_local.py
```

Open `http://127.0.0.1:8000/`, use the built-in chat tester or the
`ollama_local` provider, and point OpenAI clients at
`http://127.0.0.1:8000/v1`. See [LOCAL_GATEWAY.md](LOCAL_GATEWAY.md) for setup
and API details.

### Local Python gateway (`python/`)

`python/` is a zero-dependency local AI gateway: it prints the GhostCode ASCII
banner/ghost, runs an offline Ollama model locally, routes intents (the bundled
MLP when its weights are usable, keyword fallback otherwise) and retrieves
notes with BM25 over `skills/`. It exposes an OpenAI-compatible HTTP gateway for
Luau, plus a small web chat page.

```bash
python python/run_ai.py --models
python python/run_ai.py "make a script that creates a sign"
python python/run_ai.py --gateway --port 8765
```

See [python/README.md](python/README.md) for Python and Luau usage.


## Skills Included

| Skill | What It Does |
|-------|--------------|
| `ScriptWriter` | Generates and executes Luau at runtime |
| `UIBuilder` | Creates polished interfaces programmatically |
| `VulnScanner` | Audits the place for common security issues |
| `RemoteSpy` | Logs, replays, and fuzzes RemoteEvents/Functions |
| `Explorer` | Navigates and maps the entire DataModel |
| `Executor` | Runs arbitrary code with sandbox options |

## Principal Contributors

<table>
  <tr>
    <td align="center">
      <a href="https://github.com/manhadev">
        <img src="https://github.com/manhadev.png" width="80px;" alt="moon"/>
        <br />
        <sub><b>moon</b></sub>
      </a>
    </td>
    <td align="center">
      <a href="https://github.com/BahServerSide">
        <img src="https://github.com/BahServerSide.png" width="80px;" alt="BahServerSide"/>
        <br />
        <sub><b>BahServerSide</b></sub>
      </a>
    </td>
  </tr>
</table>

## Disclaimer

> **For educational research and personal projects only.**
> 
> Using this in games you don't own violates Roblox ToS. Don't be that person. Test in your own places, contribute to security research responsibly, and respect other developers.

## License

MIT — do whatever, just keep the notice. See [LICENSE](LICENSE).

---

<div align="center">
  <sub>Built for the curious. <a href="https://github.com/manhadev/GhostCode">Star it</a> if it breaks your mind in a good way.</sub>
</div>
