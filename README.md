# GhostCode

<div align="center">
  <img src="assets/gifs/image.png" alt="GhostCode" width="400"/>
</div>

> **An autonomous AI with skills that lives inside Roblox**

---

## What is GhostCode?

GhostCode is an AI agent that runs directly in Roblox through LocalScripts. It has a set of skills that let it **think, act, and adapt** inside the game environment — no external bots, no injected DLLs, just pure Luau running natively.

<div align="center">
  <img src="assets/gifs/demo.gif" alt="GhostCode Demo" width="300"/>
</div>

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
| **Scripting** | `loadstring`, `require`, `getfenv`, `setfenv`, `debug` library |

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

```lua
-- Drop this in a LocalScript (StarterPlayerScripts, or anywhere client-side)
local GhostCode = loadstring(game:HttpGet("https://raw.githubusercontent.com/moonfederal/GhostCode/main/init.lua"))()

GhostCode:start({
    skills = {"ScriptWriter", "UIBuilder", "VulnScanner", "RemoteSpy"},
    autonomous = true
})
```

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