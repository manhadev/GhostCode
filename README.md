# GhostCode

<div align="center">
  <img src="assets/gifs/image.png" alt="GhostCode" width="400"/>
</div>

          ▄▄████████▄▄
        ▐██████████████▌    GHOSTCODE!!!
        ▐███  ████  ███▌
        ▐███  ████  ███▌
        ▐██████████████▌
        ▐██████████████▌
        ▐▌▐▌▐▌▐▌▐▌▐▌▐▌▐▌
         ▘ ▝ ▘ ▝ ▘▝

> **An autonomous AI with skills that lives inside Roblox**

---

## What is GhostCode?

GhostCode is an AI agent that runs directly in Roblox through LocalScripts. It has a set of skills that let it **think, act, and adapt** inside the game environment — no external bots, no injected DLLs, just pure Luau running natively.

<div align="center">
  <img src="assets/gifs/demo.gif" alt="GhostCode Demo" width="300"/>
</div>

## GhostCode AI 3.2 (provider-driven, autonomous)

`src/GhostCodeAI.lua.txt` keeps the same window as `GhostCodeBeta.lua.txt`, but
the brain is now a real model: you pick the provider, paste your API key, choose
a model and chat. When the model needs to act, it answers with one `lua` code
block; GhostCode runs that block in the client, sends the output back and the
model decides the next step.

![AI window](assets/gifs/ghostcode.png)

**Setup**

1. Run `src/GhostCodeAI.lua.txt` in an executor (it needs `loadstring` and an
   HTTP function such as `request`, `syn.request` or `http_request`).
2. The settings screen opens on first run. Pick a provider, paste the key and
   confirm the model id. When you press **Salvar**, the settings window closes
   and the chat interface opens focused, ready to talk and run Luau.
3. Type what you want in the game, e.g. `deixe o ceu roxo e crie um letreiro`.

**Providers built in:** OpenAI, Anthropic, Google Gemini, OpenRouter, Groq,
DeepSeek, Mistral, xAI Grok and any OpenAI-compatible endpoint (set the base URL).

**Controls**

| Action | How |
|---|---|
| Settings | click the provider bar or `Ctrl+G` |
| Autonomous mission | `/goal deixe o ceu roxo e crie um letreiro` |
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
3. **verify** - when the model says `CONCLUIDO`, a second call checks the
   evidence and answers `OK` or `FALTA: ...`; if something is missing, the loop
   keeps fixing it;
4. **continue** - with `/auto on`, after a verified mission the model reads the
   game state, proposes the next small mission and starts it (up to 3 per run).

Mission mode runs code automatically at each step, because you approved the
mission once. With automatic execution off, GhostCode asks for that approval
before the first step; `Sempre` also turns automatic execution on. The square
button, `/stop`, or closing the window abort between steps. Limits: 10 steps per
mission and 3 missions per run by default, adjustable in the config.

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
- `shared.GhostCode` exposes only status and the settings opener; it cannot run
  code or read the key.

The API key is stored only on your machine, at `GhostCode/secret` in the
executor workspace, lightly obfuscated (base64 + XOR). `GhostCode/config.json`
keeps the non-secret settings and never the key. Older plaintext keys are
migrated on load. If the executor has no `writefile`, the key lives only for the
session. Nothing is written to this repository.

The model can only do what the client can: it can read and change the DataModel,
build UIs, inspect the game and run Luau. DataStore and server-only services are
not reachable from a LocalScript.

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


## Skills Included

| Skill | What It Does |
|-------|--------------|
| `ScriptWriter` | Generates and executes Luau at runtime |
| `UIBuilder` | Creates polished interfaces programmatically |
| `VulnScanner` | Audits the place for common security issues |
| `RemoteSpy` | Logs, replays, and fuzzes RemoteEvents/Functions |
| `Explorer` | Navigates and maps the entire DataModel |
| `Executor` | Runs arbitrary code with sandbox options |

## Contributors

<table>
  <tr>
    <td align="center">
      <a href="https://github.com/moonfederal">
        <img src="https://github.com/moonfederal.png" width="80px;" alt="moonfederal"/>
        <br />
        <sub><b>moonfederal</b></sub>
      </a>
    </td>
    <td align="center">
      <a href="https://github.com/moonskzkey">
        <img src="https://github.com/moonskzkey.png" width="80px;" alt="moonskzkey"/>
        <br />
        <sub><b>moonskzkey</b></sub>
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

MIT — do whatever, just keep the notice.

---

<div align="center">
  <sub>Built for the curious. <a href="https://github.com/moonfederal/GhostCode">Star it</a> if it breaks your mind in a good way.</sub>
</div>
