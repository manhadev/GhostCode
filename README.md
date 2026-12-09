<div align="center">

<img src="assets/gifs/image.png" width="430" alt="GhostCode" />

### An autonomous AI agent that lives inside Roblox

**Think · act · verify · repeat** — powered by your own LLM provider, running as pure Luau.<br>
No external bots. No injected DLLs. No model weights baked into the repo.

<p>
  <img alt="version" src="https://img.shields.io/badge/version-3.2-111111?style=for-the-badge" />
  <img alt="luau" src="https://img.shields.io/badge/Luau-Roblox-00A2FF?style=for-the-badge&logo=roblox&logoColor=white" />
  <img alt="license" src="https://img.shields.io/badge/license-MIT-2ea44f?style=for-the-badge" />
  <img alt="stars" src="https://img.shields.io/github/stars/manhadev/GhostCode?style=for-the-badge&color=f5a623&label=stars" />
  <img alt="last commit" src="https://img.shields.io/github/last-commit/manhadev/GhostCode?style=for-the-badge&color=555555" />
  <img alt="repo size" src="https://img.shields.io/github/repo-size/manhadev/GhostCode?style=for-the-badge&color=333333" />
</p>

[English](#what-is-ghostcode) · [Português](#pt-br) · [Quick start](#quick-start) · [Skills](#skills) · [Security](#security-model)

</div>

---

<a id="pt-br"></a>

## Português

> 🇧🇷 Resumo em português. O resto do documento está em inglês.

**GhostCode** é um agente de IA autônomo que roda **dentro do Roblox**, como LocalScript. Você escolhe o provedor de IA, cola sua API key e conversa com ele — ou dá uma missão e ele planeja, executa Luau no cliente, verifica o resultado e continua sozinho.

```text
/goal deixe o céu roxo e crie um letreiro com o nome do jogo
```

**Instalação em 3 passos**

1. Abra `src/loadstring/GhostCodeAI.luau` e execute em um executor com `loadstring` e uma função HTTP (`request`, `syn.request`, `http_request`…).
2. Clique no modelo no topo ou use `/config` para abrir o **API Selector** (script separado `src/loadstring/GhostCodeSetup.luau`): escolha o provedor, cole a API key, busque/escolha o modelo e clique em **Aplicar**.
3. Digite o que você quer no jogo — em português mesmo, o modelo entende.

**Comandos**

| Ação | Comando |
|---|---|
| Abrir o API Selector | `/config` |
| Ativar skills | `/skills` |
| Missão autônoma | `/goal <objetivo>` |
| Autonomia contínua | `/autonomy` |
| Aprovação automática | `/auto` |
| Escopo de análise | `/scope ReplicatedStorage/Remotes` · `/scope off` |
| Status | `/status` |
| Rodar um trecho de Luau | `/run print(game.PlaceId)` |
| Trocar o modelo | `/model gpt-4o-mini` |
| Trocar o provedor | `/provider openrouter` |
| Limpar a conversa | `/clear` |
| Limpar conversa e memória | `/reset` |
| Parar o agente | botão quadrado, ou `/stop` |
| Ajuda | `/help` |

**Provedores prontos:** OpenAI, Anthropic, Google Gemini, OpenRouter, Groq, DeepSeek, Mistral, xAI Grok e qualquer endpoint compatível com OpenAI (você informa a base URL).

**Limites de segurança desta build:** hook de instruções com teto de 8 segundos; saída de API e textos do jogo entram no prompt rotulados como dados não confiáveis; a análise é limitada ao caminho/escopo pedido, nunca ao jogo inteiro; a API key fica só na sua máquina (`GhostCode/secret` e `GhostCode/keys/`, em texto puro, sem ofuscação), nunca neste repositório.

⚠️ **Só para estudo e para os seus próprios lugares.** Usar isso em jogo de outra pessoa viola os Termos de Uso do Roblox.

---

## Contents

<details open>
<summary><b>Table of contents</b></summary>

- [What is GhostCode?](#what-is-ghostcode)
- [Features](#features)
- [Quick start](#quick-start)
- [GhostCode AI 3.2](#ghostcode-ai-32)
  - [Providers](#providers)
  - [Controls](#controls)
  - [Autonomous missions](#autonomous-missions)
  - [Configuration](#configuration)
- [Security model](#security-model)
- [Client-side API access](#client-side-api-access)
- [Vulnerability scanning & Remote Spy](#vulnerability-scanning--remote-spy)
- [Skills](#skills)
- [Gallery](#gallery)
- [Project structure](#project-structure)
- [FAQ](#faq)
- [Contributing](#contributing)
- [Contributors](#contributors)
- [Disclaimer](#disclaimer)
- [License](#license)

</details>

---

## What is GhostCode?

<table>
<tr>
<td width="62%" valign="top">

GhostCode is an **AI agent that runs inside Roblox** through a LocalScript. It has a set of skills that let it think, act and adapt in the live game environment — reading the DataModel, writing Luau, building interfaces, auditing remotes, and reporting back what happened.

The current build is **provider-driven**: the "brain" is a real language model that you connect with your own key. When the model needs to act, it answers with a single `lua` code block. GhostCode runs that block in the client, returns the output, and the model decides the next step.

It is not a script hub with a chat skin. It is a loop: **plan → act → observe → verify**.

</td>
<td width="38%" align="center">
  <img src="assets/gifs/demo.gif" width="230" alt="GhostCode at work" />
</td>
</tr>
</table>

## Features

| | |
|---|---|
| **Writes and runs Luau** — generates LocalScripts and ModuleScripts at runtime, executes them, and reads the result | **Reshapes the world** — instances, properties, lighting, physics, anything the client API touches |
| **Builds UIs on demand** — menus, HUDs, dashboards, code editors, fully programmatic | **Audits the place** — maps the DataModel, finds exposed remotes, client-side authority and DataStore leaks |
| **Intercepts traffic** — logs, replays, blocks and fuzzes RemoteEvent/RemoteFunction calls | **Plans real missions** — breaks a goal into verifiable steps and checks its own evidence before declaring success |
| **Keeps going** — `/auto on` lets it propose and run the next mission on its own | **Stays local** — your key never leaves your machine, and nothing is written back to this repo |

## Quick start

1. **Get a key** from your provider (OpenAI, Anthropic, Gemini, DeepSeek, Groq, Mistral, xAI or OpenRouter).
2. **Run the agent** — open [`src/loadstring/GhostCodeAI.luau`](src/loadstring/GhostCodeAI.luau) in an executor that exposes `loadstring` and an HTTP function (`request`, `syn.request`, `http_request`).
3. **Configure** — clique no modelo no topo ou use `/config`: o **API Selector** separado (`GhostCodeSetup.luau`) abre com provedor, chave, modelos, tools e GitHub. Aplique e continue no chat.
4. **Talk to it** — type what you want in the game, in plain language.

```lua
-- examples of what you can just say
"deixe o ceu roxo e crie um letreiro"
"build a draggable inventory HUD with 5 slots"
"scan this place and list every RemoteEvent with no server validation"
```

> Runs from the client, so it can only do what a LocalScript can. Server-only services (and DataStore writes) are out of reach.

## GhostCode AI 3.2

Provider-driven and autonomous. [`src/loadstring/GhostCodeAI.luau`](src/loadstring/GhostCodeAI.luau) keeps the same window as the earlier Beta build, but the brain is now a model of your choice.

<div align="center">
  <img src="assets/gifs/ghostcode.png" width="150" alt="GhostCode AI" />
</div>

### Providers

| Provider | Built-in models | Notes |
|---|---|---|
| **OpenAI** | `gpt-4o-mini`, `gpt-4.1-mini`, `gpt-4o` | default |
| **Anthropic** | `claude-sonnet-4-5`, `claude-haiku-4-5` | native Messages API |
| **Google Gemini** | `gemini-2.5-flash`, `gemini-2.5-pro` | native generateContent API |
| **OpenRouter** | `openai/gpt-4o-mini`, `anthropic/claude-sonnet-4.5`, `google/gemini-2.5-flash`, `deepseek/deepseek-chat` | one key, many models |
| **Groq** | `llama-3.3-70b-versatile`, `openai/gpt-oss-120b` | very low latency |
| **DeepSeek** | `deepseek-chat`, `deepseek-reasoner` | cheap and capable |
| **Mistral** | `mistral-large-latest`, `mistral-small-latest` | |
| **xAI Grok** | `grok-4`, `grok-3-mini` | |
| **Custom** | any | any OpenAI-compatible endpoint — set the base URL |

Model ids are free-form: type the one you want, even if it is not in the list.

### Controls

| Action | How |
|---|---|
| Settings | click the provider bar, or `Ctrl+G` |
| Autonomous mission | `/goal <objective>` |
| Continuous autonomy | `/auto on` — proposes and runs the next mission |
| Mission status | `/mission` |
| Run a snippet now | `/run print(game.PlaceId)` |
| Change model | `/model gpt-4o-mini` |
| Forget the chat | `/reset` |
| Stop the agent | the square button, or `/stop` |

Every command also answers to a Portuguese alias: `/missao`, `/autonomia`, `/status`, `/modelo`, `/parar`, `/limpar`, `/ajuda`.

### Autonomous missions

`/goal` turns GhostCode from a chat into a task agent:

```mermaid
flowchart TD
    goal(["/goal objective"]) --> plan["1 · plan<br/>3–6 verifiable steps"]
    plan --> act["2 · act<br/>one step per turn"]
    act -->|"answers with a Lua block"| run["GhostCode runs it<br/>and captures output"]
    run -->|"output goes back to the model"| act
    act -->|"CONCLUIDO"| verify["3 · verify<br/>second call checks the evidence"]
    verify -->|"FALTA: ..."| act
    verify -->|"OK"| cont["4 · continue<br/>proposes the next mission"]
    cont -.->|"/auto on"| plan
```

<details>
<summary><b>How each phase works</b></summary>

1. **plan** — the model writes 3 to 6 verifiable steps for the goal.
2. **act** — it gets one step per turn, answers with a Luau block, GhostCode runs it and sends the output back.
3. **verify** — when the model says `CONCLUIDO`, a second call checks the evidence and answers `OK` or `FALTA: ...`. If something is missing, the loop keeps fixing it.
4. **continue** — with `/auto on`, after a verified mission the model reads the game state, proposes the next small mission and starts it (up to 3 per run).

Mission mode runs code automatically at each step, because you approved the mission once. With automatic execution off, GhostCode asks for that approval before the first step; `Sempre` also turns automatic execution on. The square button, `/stop`, or closing the window aborts between steps.

</details>

### Configuration

Everything non-secret lives in `GhostCode/config.json` inside your executor workspace; the key lives in `GhostCode/secret` as plain text and never in this repo. Keys saved by older builds (base64 + XOR) have to be re-entered once. Without `writefile`, the key lasts for the session only.

| Key | Default | Meaning |
|---|---|---|
| `provider` | `openai` | active provider id |
| `model` | `gpt-4o-mini` | model id sent to the provider |
| `baseUrl` | `""` | override for custom / self-hosted endpoints |
| `temperature` | `0.3` | sampling temperature |
| `maxSteps` | `6` | chat turn cap per request |
| `autoRun` | `false` | run code blocks without asking |
| `autonomy` | `false` | `/auto` mode — propose and start next missions |
| `missionSteps` | `10` | steps per mission |
| `autoMissions` | `3` | missions per autonomy run |

## Security model

This build assumes the model is **untrusted input** and treats the client as a hostile place to run code.

| Layer | Guarantee |
|---|---|
| **Execution sandbox** | no `getgenv`, `loadstring`, `getrenv`, no fallback to executor globals — only the documented API is exposed |
| **Time limits** | code runs under a Luau instruction hook with an 8-second wall-clock cap; `task.spawn`, `task.delay` and `task.defer` callbacks get their own guard |
| **No hook, no run** | if the executor lacks `debug.sethook` or `setfenv`, execution is refused instead of run unprotected |
| **Prompt isolation** | API output and game text are capped and labelled untrusted data before going back to the model, so a sign or attribute cannot inject instructions |
| **Transport** | provider URLs must be `https://` (plain `http://` only for localhost) and responses are size-capped |
| **Surface area** | `shared.GhostCode` exposes only status and the settings opener — it cannot run code or read the key |
| **Key at rest** | plain text at `GhostCode/secret`, by design: nothing in this project is hidden or encoded. Any other script in your executor can read that file, so treat the machine as trusted |

## Client-side API access

<table>
<tr>
<td width="64%" valign="top">

GhostCode runs as a **LocalScript**, which gives it the entire client-side Roblox API.

| Category | APIs |
|---|---|
| **Core** | `game`, `workspace`, `script` |
| **Players** | `Players`, `LocalPlayer`, `PlayerScripts`, `PlayerGui` |
| **Replication** | `ReplicatedStorage`, `ReplicatedFirst`, `ServerStorage` (read) |
| **Services** | `RunService`, `UserInputService`, `ContextActionService`, `TweenService`, `Debris`, `CollectionService` |
| **UI** | `ScreenGui`, `Frame`, `TextLabel`, `TextButton`, `ImageLabel`, `ScrollingFrame`, `UICorner`, `UIStroke`, `UIListLayout`, `UIGridLayout` |
| **Instances** | `Instance.new`, `Clone`, `Destroy`, `FindFirstChild`, `GetChildren`, `GetDescendants`, `IsA`, `GetAttribute`, `SetAttribute` |
| **Physics** | `BasePart`, `Vector3`, `CFrame`, `RaycastParams`, `OverlapParams` |
| **Networking** | `RemoteEvent`, `RemoteFunction`, `BindableEvent`, `BindableFunction` |
| **Data** | `HttpService`, `JsonEncode`, `JsonDecode` |
| **Scripting** | `require`, functions, events, `task`, `string`, `table`, `math` |

**Anything a LocalScript can do, GhostCode can do — autonomously.**

</td>
<td width="36%" align="center">
  <img src="assets/gifs/dev.gif" width="230" alt="GhostCode development" />
</td>
</tr>
</table>

## Vulnerability scanning & Remote Spy

<table>
<tr>
<td width="62%" valign="top">

The **VulnScanner** and **RemoteSpy** skills work together to audit a place for security issues — useful when you are hardening *your own* game.

**Remote analysis**
- enumerates every Remote in `ReplicatedStorage`, `Workspace` and nested instances
- flags remotes with no server-side validation, no rate limit, no authentication
- detects risky patterns: `FireServer` with user-controlled arguments, `InvokeServer` returning sensitive data
- logs args and returns in real time for replay and fuzzing

**Data and authority**
- finds DataStore calls without proper key scoping
- detects client-side authority over physics, movement, inventory, currency
- maps the full DataModel with properties, attributes and scripts

**Test helpers**
- argument fuzzing with malformed, mistyped and overflowing values
- replay of captured remotes with modified payloads
- spoofing other clients in remote calls

</td>
<td width="38%" align="center">
  <img src="assets/gifs/vuln.gif" width="230" alt="Vulnerability scanning" />
</td>
</tr>
</table>

## Skills

The agent ships with six runtime skills and a **32-document reference library** in [`skills/`](skills/) covering Luau, instances, services, networking, UI, combat, pathfinding, DataStores and more.

| Skill | What it does |
|---|---|
| `ScriptWriter` | generates and executes Luau at runtime |
| `UIBuilder` | builds polished interfaces programmatically |
| `VulnScanner` | audits the place for common security issues |
| `RemoteSpy` | logs, replays and fuzzes RemoteEvents/Functions |
| `Explorer` | navigates and maps the entire DataModel |
| `Executor` | runs arbitrary code with sandbox options |

Writing your own skill? Start with [`skills/README.md`](skills/README.md) and [`skills/luau_patterns.md`](skills/luau_patterns.md) — they document the skill structure, the component library and the templates the agent expects.

## Gallery

<div align="center">
<table>
<tr>
<td align="center"><img src="assets/gifs/demo.gif" width="190" alt="GhostCode demo" /><br /><sub><b>Live demo</b></sub></td>
<td align="center"><img src="assets/gifs/dev.gif" width="190" alt="GhostCode dev" /><br /><sub><b>Building in-game</b></sub></td>
<td align="center"><img src="assets/gifs/vuln.gif" width="190" alt="Vulnerability scan" /><br /><sub><b>Security audit</b></sub></td>
</tr>
<tr>
<td align="center"><img src="assets/gifs/neon.gif" width="190" alt="GhostCode neon" /><br /><sub><b>Neon mode</b></sub></td>
<td align="center"><img src="assets/gifs/support.gif" width="190" alt="GhostCode terminal" /><br /><sub><b>At the terminal</b></sub></td>
<td align="center"><img src="assets/gifs/ghost_ideas_slow.gif" width="190" alt="GhostCode ideas" /><br /><sub><b>Thinking</b></sub></td>
</tr>
</table>
</div>

## Project structure

```text
GhostCode/
├── luau/                            # the product — one core, two hosts
│   ├── src/
│   │   ├── core/                    # the agent itself
│   │   │   ├── (agent · mission · session · memory · prompts · router · cost)
│   │   │   ├── providers/           # openai · anthropic · gemini · registry
│   │   │   └── locales/             # pt-br · en · es  (i18n)
│   │   ├── tools/                   # tool registry · capability policy · schema validator
│   │   ├── skills/                  # deterministic actions, zero tokens
│   │   └── hosts/
│   │       ├── roblox/              # bootstrap · sandbox · inspect · executor
│   │       │   ├── adapters/        # synapse · wave · solara · generic fallback
│   │       │   └── ui/              # theme · kit · layout · chat · settings · approval
│   │       └── lune/                # fs · git · process · tui (the terminal host)
│   ├── build/                       # darklua config + build script → dist/GhostCode.lua
│   └── test/                        # core · tools · mock (a fake DataModel)
├── apps/
│   ├── cli/                         # `ghostcode` terminal (Lune) — commands/ · render/
│   ├── studio/                      # Roblox Studio plugin, same core
│   └── bridge/                      # optional: MCP · web · sync
├── packages/protocol/               # schema/ (JSON-RPC) + codegen/ (TS and Luau types)
├── python/                          # offline, never at runtime
│   ├── dataset/ · trainer/          # corpus, features, train, export (validates the .bin)
│   ├── eval/                        # intent and mission benchmarks
│   └── rag/                         # skills/*.md → BM25 index
├── skills/                          # 32 reference docs + manifests/ (versioned, hashed)
├── api/ · parameter/ · assets/      # knowledge module · intent classifier · artwork
├── src/                             # current runtime (being migrated into luau/)
├── docs/ · examples/                # guides · missions/ · skills/ · terminal/ · studio/
└── .github/workflows/               # CI + release (needs the `workflow` token scope)
```

> **Scaffold in progress.** The folders above exist with `.gitkeep` and nothing else; the running code is still in `src/loadstring/` and keeps working while the runtime is migrated module by module. `.github/workflows/` is the one exception — the local token lacks the `workflow` scope, so it appears here as the target layout only.

## FAQ

<details>
<summary><b>Does it work in any game?</b></summary>

It runs on the client, so it can read and change everything the client can see — and nothing the server keeps to itself. Server-only services and DataStore writes are unreachable from a LocalScript.
</details>

<details>
<summary><b>Do I need my own API key?</b></summary>

Yes. GhostCode calls your provider directly with your key; there is no proxy and no shared account. You pay your provider, not this project.
</details>

<details>
<summary><b>Where is my key stored?</b></summary>

Only on your machine, at `GhostCode/secret` in the executor workspace, as plain text — no encoding, no obfuscation. It is never written to this repository and never sent anywhere except your chosen provider.
</details>

<details>
<summary><b>Why are the files named `.lua.txt`?</b></summary>

So the raw file is easy to open and copy from GitHub. The content is plain Luau/Lua; rename to `.lua` (or `.luau`) if your executor prefers it.
</details>

<details>
<summary><b>What about `parameter/` and `src/neural/`?</b></summary>

An earlier experiment with a tiny in-client network (`LuauNet.lua`, an MLP described in `parameter/metadata.json`). It is not wired into the 3.2 agent — the agent uses a real model provider instead. Consider it a research corner of the repo.
</details>

## Contributing

<table>
<tr>
<td width="62%" valign="top">

Issues and pull requests are welcome — new skills, new providers, better prompts, security fixes.

1. Open an issue describing what you want to change.
2. For a new skill, follow the shape documented in [`skills/README.md`](skills/README.md).
3. Keep the security model intact: no unsandboxed execution, no key committed to this repository, no silent failures.

</td>
<td width="38%" align="center">
  <img src="assets/gifs/support.gif" width="230" alt="GhostCode at the terminal" />
</td>
</tr>
</table>

## Contributors

<table>
  <tr>
    <td align="center">
      <a href="https://github.com/manhadev">
        <img src="https://github.com/manhadev.png" width="80px;" alt="manhadev" /><br />
        <sub><b>manhadev/moon</b></sub>
      </a>
    </td>
    <td align="center">
      <a href="https://github.com/BahServerSide">
        <img src="https://github.com/BahServerSide.png" width="80px;" alt="BahServerSide" /><br />
        <sub><b>BahServerSide</b></sub>
      </a>
    </td>
  </tr>
</table>

## Disclaimer

> **For educational research and personal projects only.**
>
> Using this in games you don't own violates the Roblox Terms of Use. Don't be that person. Test in your own places, contribute to security research responsibly, and respect other developers.

## License

MIT — do whatever you want, just keep the notice. See [`LICENSE`](LICENSE).

---

<div align="center">
  <sub>Built for the curious. <a href="https://github.com/manhadev/GhostCode">Star it</a> if it breaks your mind in a good way.</sub>
</div>
