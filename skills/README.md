# GhostCode Skills Library

This folder contains comprehensive reference documentation for building GhostCode skills.

## Files

### Core GhostCode Skills

| File | Description |
|------|-------------|
| [`luau_basics.md`](luau_basics.md) | Luau language fundamentals: types, control flow, functions, metatables, error handling, coroutines, built-in libraries, Luau-specific features (type checking, native compilation) |
| [`roblox_instances.md`](roblox_instances.md) | Complete reference for Roblox instances: Base Instance API, Game/Workspace/Players, UI, Parts & Physics, Lighting & Effects, Networking, Data Storage, Animation, Sound, Particles, Scripting |
| [`roblox_services.md`](roblox_services.md) | All Roblox services with APIs: RunService, UserInputService, ContextActionService, TweenService, DataStoreService, HttpService, PhysicsService, PathfindingService, GuiService, MarketplaceService, TeleportService, and 30+ more |
| [`roblox_security.md`](roblox_security.md) | Security vulnerabilities & audit patterns: RemoteEvent vulnerabilities, client-side authority issues, DataStore problems, anti-cheat patterns, exploit detection, secure coding guidelines, audit checklists |
| [`luau_patterns.md`](luau_patterns.md) | Reusable patterns for GhostCode skills: Skill architecture, Instance utilities, Serialization (JSON/table), Event handling (Signal, EventBus), State machines, Async patterns (Promise, Scheduler), Remote wrappers, Logging, Math helpers, Skill templates (Scanner, Executor) |
| [`remote_spy.md`](remote_spy.md) | RemoteSpy skill: intercepts, logs, analyzes, and manipulates RemoteEvent/RemoteFunction traffic. Includes hooking, filtering, replay, fuzzing, and UI integration |
| [`vuln_scanner.md`](vuln_scanner.md) | VulnScanner skill: audits Roblox games for security vulnerabilities. Scanners for RemoteEvents, RemoteFunctions, DataStores, client authority, UI exposure, script exposure, permission bypass |
| [`script_writer.md`](script_writer.md) | ScriptWriter skill: generates, compiles, and executes Luau code at runtime. Templates for LocalScript, ModuleScript, RemoteEvent handlers, UI. AST-based code builder, REPL support |
| [`ui_builder.md`](ui_builder.md) | UIBuilder skill: creates polished interfaces programmatically. Component library (buttons, cards, inputs, modals, toasts), theming, animation system, responsive design |
| [`executor.md`](executor.md) | Executor skill: runs arbitrary Luau code with sandboxing, timeout protection, output capture. Environment creation, REPL, security analysis, script execution |
| [`explorer.md`](explorer.md) | Explorer skill: navigates and maps the entire DataModel. Tree visualization, instance search, property inspection, serialization, change tracking, UI integration |
| [`network_monitor.md`](network_monitor.md) | NetworkMonitor skill: tracks and analyzes network traffic (RemoteEvents, RemoteFunctions, HTTP). Bandwidth monitoring, latency tracking, anomaly detection, HAR export |
| [`ai_brain.md`](ai_brain.md) | AIBrain skill: core autonomous decision engine. Neural-network-inspired skill selection, state representation, reinforcement learning, goal system, memory persistence |
| [`logger.md`](logger.md) | Logger skill: structured leveled logging with multiple outputs (console, file, RemoteEvent, Discord, UI). Child loggers, performance logging, in-game log viewer |
| [`datastore_manager.md`](datastore_manager.md) | DataStoreManager skill: robust DataStoreService wrapper with caching, validation, migration, backup. Player data management, ordered DataStores (leaderboards) |
| [`animation_controller.md`](animation_controller.md) | AnimationController skill: manages animations, blending, procedural animation. Animation loading, playback control, blend trees (1D/2D), procedural animations (breathing, head look-at), IK |
| [`pathfinding.md`](pathfinding.md) | Pathfinding skill: advanced navigation, path following, obstacle avoidance, patrol. Path creation, following, visualization, safe position finding, patrol controller |
| [`sound_manager.md`](sound_manager.md) | SoundManager skill: comprehensive audio management including spatial sound, music systems, sound groups, and dynamic audio mixing |
| [`particle_system.md`](particle_system.md) | ParticleSystem skill: manages particle effects, trails, beams, and visual effects with runtime control and pooling for performance |
| [`chat_system.md`](chat_system.md) | ChatSystem skill: manages chat functionality including message processing, commands, filtering, channels, and UI integration for both legacy Chat and new TextChatService |
| [`combat_system.md`](combat_system.md) | CombatSystem skill: provides a comprehensive combat framework including damage calculation, hitboxes, combos, abilities, and combat state management |
| [`inventory_system.md`](inventory_system.md) | InventorySystem skill: provides a comprehensive item management system including inventory slots, stacking, equipment, containers, and serialization |
| [`quest_system.md`](quest_system.md) | Quest/mission framework: objectives, rewards, progress tracking, and UI integration |
| [`helper_center.md`](helper_center.md) | Helper Center: no-code guide, loadstring snippets, scoped manifests, model routing and troubleshooting |

JSON manifests live in `skills/manifests/` (id, name, summary, tags, triggers,
commands). `python python/run_ai.py --skills` loads all 34 skills; `--skill
<id>` prints one; `--helper` prints the guide.

### NINJAI Roblox Skills (Production-Grade Patterns)

| File | Description |
|------|-------------|
| [`roblox_client_server.md`](roblox_client_server.md) | Client-server architecture: secure boundaries, RemoteEvent/Function patterns, server-authoritative gameplay |
| [`roblox_networking.md`](roblox_networking.md) | Secure networking: argument validation, rate limiting, sanitization, distance checks, client prediction, UnreliableRemoteEvent |
| [`roblox_datastores.md`](roblox_datastores.md) | DataStore patterns: session locking, atomic updates (UpdateAsync), retry logic with exponential backoff, ordered leaderboards |
| [`roblox_modules_architecture.md`](roblox_modules_architecture.md) | ModuleScript architecture: Service/Controller patterns, Shared/Server/Client separation, dependency injection, bootstrap |
| [`roblox_combat_systems.md`](roblox_combat_systems.md) | Server-authoritative combat: hit detection (arc, raycast, bounds), cooldowns, VFX replication, anti-exploit, lag compensation |
| [`roblox_animations.md`](roblox_animations.md) | Animation workflow: Animator, AnimationTrack, markers, priorities, client vs server, tool animations, caching |
| [`roblox_pathfinding_ai.md`](roblox_pathfinding_ai.md) | Pathfinding AI: PathfindingService, blocked recovery, patrol/chase patterns, performance optimization |
| [`roblox_advanced_gui.md`](roblox_advanced_gui.md) | Advanced GUI: themes, draggable windows, animated dropdowns, bounding boxes with snap guides, virtualized explorer, undo/redo, schema-driven properties, Gui2Lua export |

## Quick Start

```lua
-- Load a skill reference
local luauBasics = require(script.Parent.luau_basics)
local instances = require(script.Parent.roblox_instances)
local services = require(script.Parent.roblox_services)
local security = require(script.Parent.roblox_security)
local patterns = require(script.Parent.luau_patterns)
local remoteSpy = require(script.Parent.remote_spy)
local vulnScanner = require(script.Parent.vuln_scanner)
local scriptWriter = require(script.Parent.script_writer)
local uiBuilder = require(script.Parent.ui_builder)
local executor = require(script.Parent.executor)
local explorer = require(script.Parent.explorer)
local networkMonitor = require(script.Parent.network_monitor)
local aiBrain = require(script.Parent.ai_brain)
local logger = require(script.Parent.logger)
local datastoreManager = require(script.Parent.datastore_manager)
local animationController = require(script.Parent.animation_controller)
local pathfinding = require(script.Parent.pathfinding)
local soundManager = require(script.Parent.sound_manager)
local particleSystem = require(script.Parent.particle_system)
local chatSystem = require(script.Parent.chat_system)
local combatSystem = require(script.Parent.combat_system)
local inventorySystem = require(script.Parent.inventory_system)
local questSystem = require(script.Parent.quest_system)

-- NINJAI skills
local clientServer = require(script.Parent.roblox_client_server)
local networking = require(script.Parent.roblox_networking)
local datastores = require(script.Parent.roblox_datastores)
local modules = require(script.Parent.roblox_modules_architecture)
local combat = require(script.Parent.roblox_combat_systems)
local animations = require(script.Parent.roblox_animations)
local pathfindingAI = require(script.Parent.roblox_pathfinding_ai)
local advancedGUI = require(script.Parent.roblox_advanced_gui)
```

## Skill Development Workflow

1. **Read the references** - Understand Luau, Roblox API, and security patterns
2. **Use the patterns** - Copy from `luau_patterns.md` for skill architecture
3. **Follow security guidelines** - Check `roblox_security.md` for vulnerabilities to avoid/detect
4. **Build your skill** - Extend the base `Skill` class from patterns

## Example Skill Structure

```
skills/
├── YourSkill/
│   ├── init.lua          -- Main skill entry point
│   ├── config.lua        -- Configuration
│   ├── scanner.lua       -- Scanning logic (if applicable)
│   ├── executor.lua      -- Execution logic (if applicable)
│   └── utils.lua         -- Skill-specific utilities
```

## Skill Categories

### Core Skills (Built-in)
- **AIBrain** - Autonomous decision making
- **Logger** - Structured logging
- **Executor** - Code execution sandbox

### Analysis Skills
- **VulnScanner** - Security auditing
- **RemoteSpy** - Network traffic analysis
- **NetworkMonitor** - Bandwidth/latency monitoring
- **Explorer** - DataModel navigation

### Creation Skills
- **ScriptWriter** - Dynamic code generation
- **UIBuilder** - Interface creation
- **AnimationController** - Animation management

### Data Skills
- **DataStoreManager** - Persistent storage

### Navigation Skills
- **Pathfinding** - Movement and navigation

### NINJAI Production Patterns
- **Client-Server** - Architecture boundaries
- **Networking** - Secure communication
- **DataStores** - Persistence patterns
- **Modules** - Code organization
- **Combat** - Gameplay systems
- **Animations** - Visual systems
- **Pathfinding AI** - Navigation systems
- **Advanced GUI** - Editor-grade UI

## Contributing

Add new skill references or improve existing ones. Keep files focused and well-organized.