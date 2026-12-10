local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local M = {}

local MAX_OUTPUT = 6000
local OUT_LINES = 250
local OUT_BYTES = 24000

local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end

local function cleanText(value, maxLen)
	local s = tostring(value or "")
	s = string.gsub(s, "[%z\1-\8\11\12\14-\31\127]", "")
	s = string.gsub(s, "```", "'''")
	maxLen = maxLen or 400
	if #s > maxLen then
		s = string.sub(s, 1, maxLen) .. "... (truncated)"
	end
	return s
end

local function appendOut(out, text)
	text = tostring(text or "")
	if (out.count or 0) >= OUT_LINES or (out.bytes or 0) >= OUT_BYTES then
		return
	end
	local room = OUT_BYTES - (out.bytes or 0)
	if #text > room then
		text = string.sub(text, 1, room) .. "... (truncated)"
	end
	out[#out + 1] = text
	out.bytes = (out.bytes or 0) + #text
	out.count = (out.count or 0) + 1
end

function M.describe(v, depth)
	depth = depth or 0
	if v == nil then
		return "nil"
	end
	local t = typeof and typeof(v) or type(v)
	if t == "Instance" then
		local ok, full = pcall(function()
			return v:GetFullName()
		end)
		return cleanText(ok and full or v.Name, 300)
	end
	if t == "Vector3" or t == "Vector2" or t == "CFrame" or t == "Color3"
		or t == "UDim2" or t == "UDim" or t == "EnumItem" or t == "NumberRange"
		or t == "NumberSequence" or t == "ColorSequence" or t == "TweenInfo" then
		return tostring(v)
	end
	if t == "table" then
		if depth > 2 then
			return "{...}"
		end
		local parts = {}
		local n = 0
		for k, val in pairs(v) do
			n += 1
			if n > 30 then
				parts[#parts + 1] = "..."
				break
			end
			parts[#parts + 1] = cleanText(k, 80) .. "=" .. M.describe(val, depth + 1)
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	if type(v) == "string" then
		return string.format("%q", cleanText(v, 400))
	end
	return cleanText(v, 400)
end

function M.resolvePath(path)
	if type(path) ~= "string" then
		local ok, isInst = pcall(function()
			return typeof(path) == "Instance"
		end)
		if ok and isInst then
			return path
		end
		return nil
	end
	path = trim(path)
	if path == "game" or path == "" then
		return game
	end
	local cur = game
	for part in string.gmatch(path, "[^/%.]+") do
		if part ~= "game" then
			local nxt = cur:FindFirstChild(part)
			if not nxt then
				return nil
			end
			cur = nxt
		end
	end
	return cur
end

local function treeLines(root, depth, maxDepth, out)
	out = out or {}
	depth = depth or 0
	maxDepth = maxDepth or 3
	if depth > maxDepth then
		return out
	end
	local ok, children = pcall(function()
		return root:GetChildren()
	end)
	if not ok then
		return out
	end
	for _, c in ipairs(children) do
		if #out >= 300 then
			out[#out + 1] = "... (truncated)"
			return out
		end
		out[#out + 1] = string.rep("  ", depth)
			.. cleanText(c.Name, 80)
			.. " ["
			.. cleanText(c.ClassName, 60)
			.. "]"
		treeLines(c, depth + 1, maxDepth, out)
	end
	return out
end

function M.inspectInstance(inst)
	if not inst then
		return "Instance not found"
	end
	local lines = {
		"Name: " .. cleanText(inst.Name, 120),
		"Class: " .. cleanText(inst.ClassName, 80),
		"Path: " .. cleanText(inst:GetFullName(), 300),
	}
	local parentOk, parent = pcall(function()
		return inst.Parent and inst.Parent:GetFullName() or "nil"
	end)
	lines[#lines + 1] = "Parent: " .. cleanText(parentOk and parent or "?", 300)
	local attrs = {}
	local okA, list = pcall(function()
		return inst:GetAttributes()
	end)
	if okA and type(list) == "table" then
		for k, v in pairs(list) do
			attrs[#attrs + 1] = cleanText(k, 80) .. "=" .. M.describe(v)
		end
	end
	if #attrs > 0 then
		lines[#lines + 1] = "Attributes: " .. table.concat(attrs, ", ")
	end
	local props = {
		"Position", "Size", "CFrame", "Anchored", "CanCollide", "Transparency",
		"Visible", "Text", "TextColor3", "BackgroundColor3", "BackgroundTransparency", "Value",
	}
	local found = {}
	for _, prop in ipairs(props) do
		local ok, v = pcall(function()
			return inst[prop]
		end)
		if ok and v ~= nil then
			found[#found + 1] = prop .. "=" .. M.describe(v)
		end
	end
	if #found > 0 then
		lines[#lines + 1] = "Properties: " .. table.concat(found, ", ")
	end
	lines[#lines + 1] = "Children: " .. tostring(#inst:GetChildren())
	return table.concat(lines, "\n")
end

function M.environmentSummary()
	local lines = {}
	local lp = Players.LocalPlayer
	local cam = workspace.CurrentCamera
	lines[#lines + 1] = "PlaceId: " .. tostring(game.PlaceId)
	lines[#lines + 1] = "Session: " .. (RunService:IsStudio() and "Studio" or "Client")
	lines[#lines + 1] = "LocalPlayer: " .. (lp and lp.Name or "?")
	lines[#lines + 1] = "Workspace children: " .. tostring(#workspace:GetChildren())
	lines[#lines + 1] = "Players: " .. tostring(#Players:GetPlayers())
	if cam then
		lines[#lines + 1] = "Camera: " .. tostring(cam.CFrame.Position)
		lines[#lines + 1] = "Viewport: " .. tostring(cam.ViewportSize)
	end
	return table.concat(lines, "\n")
end

function M.splitFences(text)
	text = tostring(text or "")
	local s, e = string.find(text, "```", 1, true)
	if not s then
		return trim(text), ""
	end
	local newline = string.find(text, "\n", e + 1, true)
	local bodyStart = newline or e
	local close = string.find(text, "```", bodyStart + 1, true)
	local code = close and string.sub(text, bodyStart + 1, close - 1) or string.sub(text, bodyStart + 1)
	local before = string.sub(text, 1, s - 1)
	local after = close and string.sub(text, close + 3) or ""
	code = string.gsub(code, "\r", "")
	code = string.gsub(code, "^%s*\n", "")
	return trim(before .. "\n" .. after), trim(code)
end

function M.runLuau(code, cfg, skillsModule)
	code = tostring(code or "")
	if #code == 0 then
		return false, "Empty code block"
	end

	local loader = loadstring
	if type(loader) ~= "function" and type(getgenv) == "function" then
		local okG, g = pcall(getgenv)
		if okG and type(g) == "table" then
			loader = g.loadstring
		end
	end
	if type(loader) ~= "function" then
		return false, "loadstring is not available in this runtime environment."
	end

	local out = {}
	local started = os.clock()

	local env = setmetatable({
		print = function(...)
			local parts = {}
			for i = 1, select("#", ...) do
				parts[#parts + 1] = tostring(select(i, ...))
			end
			appendOut(out, table.concat(parts, " "))
		end,
		warn = function(...)
			local parts = {}
			for i = 1, select("#", ...) do
				parts[#parts + 1] = tostring(select(i, ...))
			end
			appendOut(out, "warn: " .. table.concat(parts, " "))
		end,
		players = Players,
		player = Players.LocalPlayer,
		camera = workspace.CurrentCamera,
		services = setmetatable({}, {
			__index = function(_, k)
				local ok, svc = pcall(function()
					return game:GetService(k)
				end)
				return ok and svc or nil
			end,
		}),
		describe = M.describe,
		resolve = M.resolvePath,
		inspect = function(path)
			return M.inspectInstance(M.resolvePath(path))
		end,
		tree = function(path, depth)
			local root = path and M.resolvePath(path) or workspace
			if not root then
				return "Path not found: " .. tostring(path)
			end
			return table.concat(treeLines(root, 0, depth or 2), "\n")
		end,
		find = function(name, limit)
			name = cleanText(name, 120)
			limit = limit or 50
			local hits = {}
			for _, inst in ipairs(game:GetDescendants()) do
				if inst.Name == name then
					hits[#hits + 1] = cleanText(inst:GetFullName(), 300)
					if #hits >= limit then
						break
					end
				end
			end
			if #hits == 0 then
				return "Nothing found named " .. name
			end
			return table.concat(hits, "\n")
		end,
		notify = function(msg)
			pcall(function()
				game:GetService("StarterGui"):SetCore("SendNotification", {
					Title = "GhostCode",
					Text = tostring(msg),
					Duration = 4,
				})
			end)
		end,
		readSkill = function(id)
			if skillsModule and skillsModule.readContent then
				return skillsModule.readContent(id)
			end
			return nil
		end,
		ghost = {
			provider = cfg and cfg.provider or "unknown",
			model = cfg and cfg.model or "unknown",
		},
	}, { __index = getfenv and getfenv(0) or _G })

	local ok, err = pcall(function()
		local chunk, compileErr = loader(code)
		if not chunk then
			error("Syntax error: " .. tostring(compileErr), 0)
		end
		if setfenv then
			setfenv(chunk, env)
		end
		local ret = chunk()
		if ret ~= nil then
			appendOut(out, "return: " .. M.describe(ret))
		end
	end)

	local elapsed = string.format("%.2fs", os.clock() - started)
	local text = table.concat(out, "\n")
	if #text > MAX_OUTPUT then
		text = string.sub(text, 1, MAX_OUTPUT) .. "\n... (truncated)"
	end
	if not ok then
		return false, "Error: " .. tostring(err) .. (text ~= "" and ("\n" .. text) or "") .. "\n[" .. elapsed .. "]"
	end
	return true, (text ~= "" and (text .. "\n") or "") .. "[" .. elapsed .. "]"
end

return M
