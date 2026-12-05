# GhostCode Skills Library

This folder contains comprehensive reference documentation for building GhostCode skills.

## Files

| File | Description |
|------|-------------|
| [`luau_basics.md`](luau_basics.md) | Luau language fundamentals: types, control flow, functions, metatables, error handling, coroutines, built-in libraries, Luau-specific features (type checking, native compilation) |
| [`roblox_instances.md`](roblox_instances.md) | Complete reference for Roblox instances: Base Instance API, Game/Workspace/Players, UI (ScreenGui, Frames, Text, Images, ScrollingFrame, Layouts), Parts & Physics, Lighting & Effects, Networking (RemoteEvent/Function), Data Storage, Animation, Sound, Particles, Scripting |
| [`roblox_services.md`](roblox_services.md) | All Roblox services with APIs: RunService, UserInputService, ContextActionService, TweenService, DataStoreService, HttpService, PhysicsService, PathfindingService, GuiService, MarketplaceService, TeleportService, and 30+ more |
| [`roblox_security.md`](roblox_security.md) | Security vulnerabilities & audit patterns: RemoteEvent vulnerabilities, client-side authority issues, DataStore problems, anti-cheat patterns, exploit detection, secure coding guidelines, audit checklists |
| [`luau_patterns.md`](luau_patterns.md) | Reusable patterns for GhostCode skills: Skill architecture, Instance utilities, Serialization (JSON/table), Event handling (Signal, EventBus), State machines, Async patterns (Promise, Scheduler), Remote wrappers, Logging, Math helpers, Skill templates (Scanner, Executor) |

## Quick Start

```lua
-- Load a skill reference
local luauBasics = require(script.Parent.luau_basics)
local instances = require(script.Parent.roblox_instances)
local services = require(script.Parent.roblox_services)
local security = require(script.Parent.roblox_security)
local patterns = require(script.Parent.luau_patterns)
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

## Contributing

Add new skill references or improve existing ones. Keep files focused and well-organized.