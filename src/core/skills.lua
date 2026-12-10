local M = {}

M.CATEGORIES = {
	{ id = "core", label = "Core & Luau", color = Color3.fromRGB(120, 200, 255) },
	{ id = "engine", label = "Roblox Engine", color = Color3.fromRGB(130, 230, 155) },
	{ id = "ui", label = "UI & Visuals", color = Color3.fromRGB(255, 205, 100) },
	{ id = "gameplay", label = "Gameplay Systems", color = Color3.fromRGB(255, 130, 150) },
	{ id = "ai", label = "AI & Navigation", color = Color3.fromRGB(195, 145, 255) },
	{ id = "network", label = "Network & Audit", color = Color3.fromRGB(100, 235, 220) },
}

M.SKILLS = {
	{ id = "luau_basics", name = "Luau Basics", file = "skills/luau_basics.md", category = "core", summary = "Luau syntax, types, tables, metatables, coroutines, and native optimizations.", links = { "luau_patterns", "script_writer", "executor" }, tags = { "luau", "syntax", "type", "table", "coroutine" } },
	{ id = "luau_patterns", name = "Luau Patterns", file = "skills/luau_patterns.md", category = "core", summary = "Reusable Signal, EventBus, Promise, Scheduler, and state machine patterns.", links = { "luau_basics", "roblox_modules_architecture", "ai_brain" }, tags = { "signal", "promise", "pattern", "state", "eventbus" } },
	{ id = "script_writer", name = "Script Writer", file = "skills/script_writer.md", category = "core", summary = "Runtime Luau generation, templates, AST helpers, and dynamic script building.", links = { "luau_basics", "executor", "roblox-code-review" }, tags = { "script", "code", "generate", "template", "ast" } },
	{ id = "executor", name = "Executor", file = "skills/executor.md", category = "core", summary = "Dynamic Luau execution with output capture and runtime diagnostics.", links = { "script_writer", "logger", "explorer" }, tags = { "run", "execute", "repl", "output" } },
	{ id = "logger", name = "Logger", file = "skills/logger.md", category = "core", summary = "Structured leveled logging across console, file, and in-game UI.", links = { "executor", "network_monitor", "ai_brain" }, tags = { "log", "debug", "trace", "warn" } },
	{ id = "roblox-code-review", name = "Code Review", file = "skills/roblox-code-review", category = "core", summary = "Severity-ranked Luau review checklist for lifecycle, performance, and APIs.", links = { "script_writer", "roblox_security", "luau_patterns" }, tags = { "review", "audit", "bug", "leak", "performance" } },

	{ id = "roblox_instances", name = "Roblox Instances", file = "skills/roblox_instances.md", category = "engine", summary = "Instance hierarchy, properties, attributes, physics parts, and manipulation.", links = { "roblox_services", "explorer", "particle_system" }, tags = { "instance", "part", "cframe", "vector3", "workspace" } },
	{ id = "roblox_services", name = "Roblox Services", file = "skills/roblox_services.md", category = "engine", summary = "Reference for RunService, TweenService, UIS, Lighting, Debris, and 30+ services.", links = { "roblox_instances", "roblox_modules_architecture", "sound_manager" }, tags = { "service", "lighting", "tween", "runservice", "uis" } },
	{ id = "explorer", name = "DataModel Explorer", file = "skills/explorer.md", category = "engine", summary = "DataModel tree mapping, property inspection, search, and serialization.", links = { "roblox_instances", "vuln_scanner", "executor" }, tags = { "tree", "explore", "inspect", "find", "hierarchy" } },
	{ id = "roblox_modules_architecture", name = "Module Architecture", file = "skills/roblox_modules_architecture.md", category = "engine", summary = "Service/Controller separation, shared modules, and dependency injection.", links = { "luau_patterns", "roblox_client_server", "roblox_services" }, tags = { "module", "architecture", "controller", "bootstrap" } },
	{ id = "roblox_client_server", name = "Client-Server Model", file = "skills/roblox_client_server.md", category = "engine", summary = "Client-server boundaries, replication rules, and server-authoritative design.", links = { "roblox_networking", "roblox_modules_architecture", "roblox_security" }, tags = { "client", "server", "replication", "remote" } },
	{ id = "datastore_manager", name = "DataStore Manager", file = "skills/datastore_manager.md", category = "engine", summary = "DataStore caching, validation, migration, backups, and leaderboards.", links = { "roblox_datastores", "inventory_system", "quest_system" }, tags = { "datastore", "save", "leaderboard", "cache" } },
	{ id = "roblox_datastores", name = "Roblox DataStores", file = "skills/roblox_datastores.md", category = "engine", summary = "Session locking, atomic UpdateAsync retries, and ordered DataStores.", links = { "datastore_manager", "roblox_client_server" }, tags = { "datastore", "updateasync", "session", "lock" } },

	{ id = "ui_builder", name = "UI Builder", file = "skills/ui_builder.md", category = "ui", summary = "Programmatic components, theming, tweens, cards, modals, and responsive UI.", links = { "roblox_advanced_gui", "roblox-screengui", "chat_system" }, tags = { "ui", "gui", "button", "menu", "hud", "theme" } },
	{ id = "roblox_advanced_gui", name = "Advanced GUI", file = "skills/roblox_advanced_gui.md", category = "ui", summary = "Draggable windows, virtualized lists, snap guides, undo/redo, and themes.", links = { "ui_builder", "roblox-screengui", "explorer" }, tags = { "gui", "window", "drag", "dropdown", "viewport" } },
	{ id = "roblox-screengui", name = "ScreenGui & Layout", file = "skills/roblox-screengui", category = "ui", summary = "Safe areas, Scale vs Offset, UIListLayout flex, RichText, and constraints.", links = { "ui_builder", "roblox_advanced_gui" }, tags = { "screengui", "layout", "scale", "responsive", "richtext" } },
	{ id = "animation_controller", name = "Animation Controller", file = "skills/animation_controller.md", category = "ui", summary = "Animation blending, 1D/2D blend trees, procedural motion, and IK.", links = { "roblox_animations", "combat_system", "particle_system" }, tags = { "animation", "blend", "ik", "procedural" } },
	{ id = "roblox_animations", name = "Roblox Animations", file = "skills/roblox_animations.md", category = "ui", summary = "Animator, AnimationTrack markers, priorities, and tool animations.", links = { "animation_controller", "roblox_combat_systems" }, tags = { "animator", "track", "keyframe", "animation" } },
	{ id = "particle_system", name = "Particle System", file = "skills/particle_system.md", category = "ui", summary = "Particles, trails, beams, pooling, and runtime visual effects control.", links = { "sound_manager", "roblox_instances", "animation_controller" }, tags = { "particle", "vfx", "beam", "trail", "effect" } },
	{ id = "sound_manager", name = "Sound Manager", file = "skills/sound_manager.md", category = "ui", summary = "Spatial audio, music layers, sound groups, and dynamic mixing.", links = { "particle_system", "roblox_services" }, tags = { "sound", "audio", "music", "sfx" } },

	{ id = "combat_system", name = "Combat System", file = "skills/combat_system.md", category = "gameplay", summary = "Hitboxes, combos, damage calculation, abilities, and combat states.", links = { "roblox_combat_systems", "animation_controller", "inventory_system" }, tags = { "combat", "hitbox", "combo", "damage", "ability" } },
	{ id = "roblox_combat_systems", name = "Server Combat", file = "skills/roblox_combat_systems.md", category = "gameplay", summary = "Server-authoritative hit validation, raycasts, cooldowns, and lag compensation.", links = { "combat_system", "roblox_networking", "roblox_animations" }, tags = { "raycast", "cooldown", "combat", "validation" } },
	{ id = "inventory_system", name = "Inventory System", file = "skills/inventory_system.md", category = "gameplay", summary = "Slots, stacking, equipment, containers, and item serialization.", links = { "datastore_manager", "quest_system", "combat_system" }, tags = { "inventory", "item", "slot", "equip" } },
	{ id = "quest_system", name = "Quest System", file = "skills/quest_system.md", category = "gameplay", summary = "Mission objectives, reward pipelines, progress tracking, and HUD hooks.", links = { "inventory_system", "ai_brain", "datastore_manager" }, tags = { "quest", "mission", "objective", "reward" } },
	{ id = "chat_system", name = "Chat System", file = "skills/chat_system.md", category = "gameplay", summary = "TextChatService commands, channels, filtering, and chat UI integration.", links = { "ui_builder", "roblox_networking" }, tags = { "chat", "textchatservice", "command", "channel" } },

	{ id = "ai_brain", name = "AI Brain", file = "skills/ai_brain.md", category = "ai", summary = "Autonomous decision loop, skill routing, goal planning, and memory.", links = { "pathfinding", "luau_patterns", "quest_system", "logger" }, tags = { "ai", "brain", "plan", "memory", "autonomous" } },
	{ id = "pathfinding", name = "Pathfinding", file = "skills/pathfinding.md", category = "ai", summary = "Waypoint navigation, obstacle avoidance, patrol controllers, and safe spots.", links = { "roblox_pathfinding_ai", "ai_brain" }, tags = { "path", "waypoint", "navigate", "patrol" } },
	{ id = "roblox_pathfinding_ai", name = "Roblox Pathfinding AI", file = "skills/roblox_pathfinding_ai.md", category = "ai", summary = "PathfindingService blocked recovery, chase states, and NPC optimization.", links = { "pathfinding", "roblox_services" }, tags = { "npc", "pathfindingservice", "chase", "move" } },

	{ id = "network_monitor", name = "Network Monitor", file = "skills/network_monitor.md", category = "network", summary = "Bandwidth tracking, latency metrics, anomaly detection, and remote logs.", links = { "roblox_networking", "remote_spy", "logger" }, tags = { "network", "latency", "traffic", "bandwidth" } },
	{ id = "roblox_networking", name = "Roblox Networking", file = "skills/roblox_networking.md", category = "network", summary = "Argument validation, rate limiting, sanitization, and UnreliableRemoteEvent.", links = { "roblox_client_server", "roblox_security", "network_monitor" }, tags = { "remoteevent", "remotefunction", "ratelimit", "network" } },
	{ id = "roblox_security", name = "Roblox Security", file = "skills/roblox_security.md", category = "network", summary = "Security audit patterns, server authority verification, and defense checklists.", links = { "vuln_scanner", "roblox-code-review", "roblox_networking" }, tags = { "security", "audit", "authority", "defense" } },
	{ id = "remote_spy", name = "Remote Spy", file = "skills/remote_spy.md", category = "network", summary = "RemoteEvent/RemoteFunction traffic inspection, filtering, and diagnostics.", links = { "network_monitor", "vuln_scanner" }, tags = { "remotespy", "remote", "inspect", "traffic" } },
	{ id = "vuln_scanner", name = "Vuln Scanner", file = "skills/vuln_scanner.md", category = "network", summary = "Automated place auditing for exposed remotes, DataStore risks, and permissions.", links = { "roblox_security", "explorer", "remote_spy" }, tags = { "scan", "audit", "vulnerability", "check" } },
}

local catMap = {}
for idx, c in ipairs(M.CATEGORIES) do
	catMap[c.id] = { index = idx, def = c }
end

local byId = {}
local byCategory = {}
for _, s in ipairs(M.SKILLS) do
	byId[s.id] = s
	byCategory[s.category] = byCategory[s.category] or {}
	table.insert(byCategory[s.category], s)
end

for catId, list in pairs(byCategory) do
	local cInfo = catMap[catId]
	local catAngle = ((cInfo.index - 1) / #M.CATEGORIES) * math.pi * 2
	local catTilt = ((cInfo.index % 2 == 0) and 0.42 or -0.42)
	local clusterCenter = Vector3.new(
		math.cos(catAngle) * 1.45,
		catTilt,
		math.sin(catAngle) * 1.45
	)
	for i, s in ipairs(list) do
		local subAngle = ((i - 1) / math.max(#list, 1)) * math.pi * 2 + catAngle * 0.5
		local ringR = 0.65 + (i % 2) * 0.25
		local subY = ((i % 3) - 1) * 0.35
		s.pos = clusterCenter + Vector3.new(
			math.cos(subAngle) * ringR,
			subY,
			math.sin(subAngle) * ringR
		)
		s.color = cInfo.def.color
	end
end

function M.getById(id)
	return byId[id]
end

function M.getAll()
	return M.SKILLS
end

function M.getCategories()
	return M.CATEGORIES
end

function M.readContent(id, maxChars)
	local s = byId[id]
	if not s then
		return nil
	end
	if type(isfile) == "function" and type(readfile) == "function" and isfile(s.file) then
		local ok, raw = pcall(readfile, s.file)
		if ok and type(raw) == "string" then
			maxChars = maxChars or 3500
			if #raw > maxChars then
				return string.sub(raw, 1, maxChars) .. "\n... (truncated)"
			end
			return raw
		end
	end
	return s.name .. ": " .. s.summary .. " (" .. s.file .. ")"
end

function M.matchForQuery(query, limit)
	limit = limit or 4
	local q = string.lower(tostring(query or ""))
	local scored = {}
	for _, s in ipairs(M.SKILLS) do
		local score = 0
		if string.find(q, string.lower(s.id), 1, true) or string.find(q, string.lower(s.name), 1, true) then
			score += 5
		end
		for _, tag in ipairs(s.tags or {}) do
			if string.find(q, tag, 1, true) then
				score += 2
			end
		end
		if score > 0 then
			scored[#scored + 1] = { skill = s, score = score }
		end
	end
	table.sort(scored, function(a, b)
		return a.score > b.score
	end)
	local out = {}
	for i = 1, math.min(limit, #scored) do
		out[i] = scored[i].skill
	end
	return out
end

function M.buildContext(query)
	local lines = {
		string.format("AVAILABLE SKILLS (%d loaded from skills/):", #M.SKILLS),
	}
	local matched = M.matchForQuery(query, 4)
	if #matched > 0 then
		lines[#lines + 1] = "Matched skills for this request:"
		for _, s in ipairs(matched) do
			lines[#lines + 1] = string.format("- %s (%s): %s", s.id, s.file, s.summary)
		end
	else
		local names = {}
		for _, s in ipairs(M.SKILLS) do
			names[#names + 1] = s.id
		end
		lines[#lines + 1] = "Skill IDs: " .. table.concat(names, ", ")
	end
	lines[#lines + 1] = "Use [[TOOL:skill <skill_id>]] to load a skill reference before coding if needed."
	return table.concat(lines, "\n")
end

return M
