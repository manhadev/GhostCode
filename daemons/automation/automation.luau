--!nocheck
-- GhostCode project automation driver.
-- Loads automation.json, connects the skill registry, runs allowlisted steps,
-- executes Luau in a sandbox, and delivers results through the GitHub API.

local HttpService = game:GetService("HttpService")

local M = {}

local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end

local function nowClock()
	if os and os.clock then
		return os.clock()
	end
	return tick()
end

local function nowIso()
	local ok, value = pcall(function()
		return os.date("%Y-%m-%dT%H:%M:%SZ", os.time())
	end)
	if ok and type(value) == "string" then
		return value
	end
	return tostring(nowClock())
end

local function encodeJson(value)
	return HttpService:JSONEncode(value)
end

local function decodeJson(raw)
	local ok, data = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	if ok then
		return data
	end
	return nil
end

local function base64Decode(value)
	return HttpService:Base64Decode(string.gsub(value or "", "%s", ""))
end

local function redactString(value)
	local s = tostring(value or "")
	local markers = { "ghp_", "github_pat_", "sk-", "xoxb-" }
	for _, marker in ipairs(markers) do
		local start = string.find(s, marker, 1, true)
		if start then
			local rest = string.sub(s, start)
			local cut = string.find(rest, "%s", 1, true)
			if cut then
				rest = string.sub(rest, 1, cut - 1)
			end
			s = string.sub(s, 1, start - 1) .. "***" .. rest
		end
	end
	return s
end

local function redactValue(value)
	if type(value) == "string" then
		return redactString(value)
	elseif type(value) == "table" then
		local out = {}
		for key, item in pairs(value) do
			local lowerKey = type(key) == "string" and string.lower(key) or ""
			if string.find(lowerKey, "token", 1, true)
				or string.find(lowerKey, "secret", 1, true)
				or string.find(lowerKey, "apikey", 1, true)
				or string.find(lowerKey, "password", 1, true)
			then
				out[key] = "***"
			else
				out[key] = redactValue(item)
			end
		end
		return out
	end
	return value
end

local function appendLog(log, entry)
	log[#log + 1] = redactValue(entry)
end

local function containsSecret(value)
	local s = tostring(value or "")
	local markers = { "ghp_", "github_pat_", "sk-", "xoxb-" }
	for _, marker in ipairs(markers) do
		if string.find(s, marker, 1, true) then
			return true
		end
	end
	return false
end

local function matchesPattern(path, pattern)
	path = tostring(path or "")
	pattern = tostring(pattern or "")
	local luaPattern = pattern:gsub("%*%*", ".*"):gsub("%*", "[^/]*"):gsub("%?", ".")
	return string.find(path, "^" .. luaPattern .. "$") ~= nil
end

local function pathAllowed(path, patterns)
	for _, pattern in ipairs(patterns or {}) do
		if matchesPattern(path, pattern) then
			return true
		end
	end
	return false
end

local function compileOk(code)
	local chunk = loadstring(tostring(code or ""), "=verify")
	return chunk ~= nil
end

local function buildSummary(ctx)
	local lines = {
		"GhostCode automation run " .. ctx.runId,
		"Status: " .. (ctx.ok and "success" or "failed"),
		"Goal: " .. (ctx.goal or "none"),
		"Branch: " .. (ctx.branch or "none"),
		"Pull request: " .. (ctx.prUrl or "none"),
		"",
		"Steps:",
	}
	for _, step in ipairs(ctx.steps) do
		lines[#lines + 1] = string.format("- %s (%s): %s", step.id, step.status, step.detail or "")
	end
	return table.concat(lines, "\n")
end

-- HTTP ------------------------------------------------------------------

local function httpRequest(method, url, headers, body)
	headers = headers or {}

	local function call()
		if type(HttpService.RequestAsync) == "function" then
			local ok, res = pcall(function()
				return HttpService:RequestAsync({
					Url = url,
					Method = method,
					Headers = headers,
					Body = body,
				})
			end)
			if ok and type(res) == "table" then
				return tonumber(res.StatusCode) or 0, tostring(res.Body or "")
			end
			return 0, "HTTP request failed: " .. tostring(res)
		end

		local genv = _G
		if type(getgenv) == "function" then
			local ok, g = pcall(getgenv)
			if ok and type(g) == "table" then
				genv = g
			end
		end
		local backend = genv.request
			or (type(genv.syn) == "table" and genv.syn.request)
			or (type(genv.http) == "table" and genv.http.request)
			or genv.http_request
		if type(backend) ~= "function" then
			return 0, "No HTTP backend available"
		end
		local ok, res = pcall(backend, {
			Url = url,
			Method = method,
			Headers = headers,
			Body = body,
			Timeout = 30,
		})
		if ok and type(res) == "table" then
			return tonumber(res.StatusCode or res.Status or res.status) or 0,
				tostring(res.Body or res.body or "")
		end
		return 0, tostring(res)
	end

	local status, text = call()
	if #text > 200000 then
		text = string.sub(text, 1, 200000) .. "\n... (truncated)"
	end
	return status, text
end

-- GitHub ----------------------------------------------------------------

local GitHub = {}

function GitHub.repoPath(config)
	return tostring(config.github.owner) .. "/" .. tostring(config.github.repo)
end

function GitHub.token(config)
	local getenv = os and os.getenv
	if type(getenv) == "function" then
		for _, key in ipairs(config.github.token_env or {}) do
			local ok, value = pcall(getenv, key)
			if ok and type(value) == "string" and value ~= "" then
				return value
			end
		end
	end
	if type(_G.GHOSTCODE_GH_TOKEN) == "string" and _G.GHOSTCODE_GH_TOKEN ~= "" then
		return _G.GHOSTCODE_GH_TOKEN
	end
	if type(readfile) == "function" and type(isfile) == "function" and type(config.github.token_file) == "string" then
		local ok, raw = pcall(readfile, config.github.token_file)
		if ok and type(raw) == "string" and raw ~= "" then
			return trim(raw)
		end
	end
	return nil
end

function GitHub.request(config, method, path, body)
	local token = GitHub.token(config)
	if not token then
		return 0, "GitHub token not set. Configure GH_TOKEN or GITHUB_TOKEN."
	end
	local headers = {
		Accept = "application/vnd.github+json",
		Authorization = "Bearer " .. token,
		["X-GitHub-Api-Version"] = "2022-11-28",
		["User-Agent"] = "GhostCodeAutomation/1.0",
	}
	local url = (config.github.api_base_url or "https://api.github.com") .. path
	local payload = body and HttpService:JSONEncode(body) or nil
	local status, raw = httpRequest(method, url, headers, payload)
	if status == 401 then
		return 0, "GitHub token is invalid or expired."
	end
	if status == 403 and string.find(string.lower(raw or ""), "rate limit", 1, true) then
		return 429, raw
	end
	return status, raw
end

function GitHub.raw(config, path)
	local branch = config.github.branch or "main"
	local url = string.format(
		"https://raw.githubusercontent.com/%s/%s/%s/%s",
		config.github.owner,
		config.github.repo,
		branch,
		path
	)
	local status, body = httpRequest("GET", url, { Accept = "application/vnd.github.raw" }, nil)
	if status == 200 then
		return body
	end
	return nil
end

function GitHub.getFile(config, path, ref)
	local repo = GitHub.repoPath(config)
	local suffix = ref and ("?ref=" .. ref) or ""
	local status, raw = GitHub.request(config, "GET", "/repos/" .. repo .. "/contents/" .. path .. suffix)
	if status ~= 200 then
		return nil, "Unable to read " .. path .. " (HTTP " .. tostring(status) .. ")"
	end
	local data = decodeJson(raw)
	if type(data) ~= "table" then
		return nil, "Invalid GitHub file response"
	end
	local ok, content = pcall(base64Decode, data.content)
	if not ok then
		return nil, "Unable to decode file content"
	end
	return content, data.sha
end

function GitHub.putFile(config, path, content, message, branch)
	local repo = GitHub.repoPath(config)
	local body = {
		message = message or ("update " .. path),
		content = HttpService:Base64Encode(content),
		branch = branch,
	}
	local oldStatus, oldRaw = GitHub.request(config, "GET", "/repos/" .. repo .. "/contents/" .. path .. "?ref=" .. branch)
	if oldStatus == 200 then
		local data = decodeJson(oldRaw)
		if type(data) == "table" and data.sha then
			body.sha = data.sha
		end
	end
	local status, raw = GitHub.request(config, "PUT", "/repos/" .. repo .. "/contents/" .. path, body)
	return status == 200 or status == 201, raw, status
end

function GitHub.createBranch(config, branch)
	local repo = GitHub.repoPath(config)
	local base = config.github.branch or "main"
	local status, raw = GitHub.request(config, "GET", "/repos/" .. repo .. "/git/ref/heads/" .. base)
	if status ~= 200 then
		return false, "Unable to read " .. base .. " ref (HTTP " .. tostring(status) .. ")"
	end
	local data = decodeJson(raw)
	if type(data) ~= "table" or type(data.object) ~= "table" or not data.object.sha then
		return false, "Invalid base ref response"
	end
	local createStatus, createRaw = GitHub.request(config, "POST", "/repos/" .. repo .. "/git/refs", {
		ref = "refs/heads/" .. branch,
		sha = data.object.sha,
	})
	if createStatus == 201 or createStatus == 422 then
		return true, branch
	end
	return false, "Unable to create branch " .. branch .. " (HTTP " .. tostring(createStatus) .. ")"
end

function GitHub.createPullRequest(config, head, base, title, body)
	local repo = GitHub.repoPath(config)
	local status, raw = GitHub.request(config, "POST", "/repos/" .. repo .. "/pulls", {
		title = title,
		body = body,
		head = head,
		base = base,
	})
	if status == 201 then
		local data = decodeJson(raw)
		if type(data) == "table" and data.html_url then
			return true, data.html_url
		end
		return true, "Pull request created."
	end
	return false, "Unable to create pull request (HTTP " .. tostring(status) .. "): " .. trim(raw)
end

function GitHub.listContents(config, path)
	local repo = GitHub.repoPath(config)
	local status, raw = GitHub.request(
		config,
		"GET",
		"/repos/" .. repo .. "/contents/" .. path .. "?ref=" .. (config.github.branch or "main")
	)
	if status ~= 200 then
		return nil, "Unable to list " .. path .. " (HTTP " .. tostring(status) .. ")"
	end
	local data = decodeJson(raw)
	if type(data) ~= "table" then
		return nil, "Invalid contents response"
	end
	if data.name then
		return { data.path or data.name }
	end
	local out = {}
	for _, item in ipairs(data) do
		out[#out + 1] = item.path or item.name
	end
	return out
end

-- Skills ----------------------------------------------------------------

local Skills = {}

local function readLocalFile(path)
	if type(readfile) == "function" and type(isfile) == "function" and isfile(path) then
		local ok, raw = pcall(readfile, path)
		if ok and type(raw) == "string" then
			return raw
		end
	end
	return nil
end

function Skills.load(config)
	local source = readLocalFile(config.skills.registry)
	if not source then
		source = GitHub.raw(config, config.skills.registry)
	end
	if not source then
		return nil, "Unable to load skill registry: " .. tostring(config.skills.registry)
	end

	local chunk, err = loadstring(source, "=skills.lua")
	if not chunk then
		return nil, "Skill registry syntax error: " .. tostring(err)
	end
	local ok, registry = pcall(chunk)
	if not ok or type(registry) ~= "table" then
		return nil, "Skill registry failed to load"
	end

	local originalRead = registry.readContent
	registry.readContent = function(id, maxChars)
		local skill = registry.getById(id)
		if not skill then
			return nil
		end
		local path = skill.file or ("skills/" .. id .. ".md")
		local content = readLocalFile(path) or GitHub.raw(config, path)
		if not content and originalRead then
			return originalRead(id, maxChars)
		end
		if not content then
			return nil
		end
		maxChars = maxChars or 3500
		if #content > maxChars then
			content = string.sub(content, 1, maxChars) .. "\n... (truncated)"
		end
		return content
	end

	Skills.registry = registry
	Skills.config = config
	return registry
end

function Skills.readContent(config, id, maxChars)
	if not Skills.registry then
		Skills.load(config)
	end
	if Skills.registry and Skills.registry.readContent then
		return Skills.registry.readContent(id, maxChars)
	end
	return nil
end

-- Sandbox ---------------------------------------------------------------

local Sandbox = {}

local function appendOutput(out, text, maxOutput)
	text = tostring(text or "")
	local room = maxOutput - (out.bytes or 0)
	if room <= 0 then
		return
	end
	if #text > room then
		text = string.sub(text, 1, room) .. "\n... (truncated)"
	end
	out[#out + 1] = text
	out.bytes = (out.bytes or 0) + #text
end

function Sandbox.run(code, options)
	options = options or {}
	local maxInstructions = options.maxInstructions or 500000
	local maxSeconds = options.maxWallSeconds or 20
	local maxOutput = options.maxOutputChars or 12000

	local out = {}
	local started = nowClock()
	local env = {
		print = function(...)
			local parts = {}
			for index = 1, select("#", ...) do
				parts[#parts + 1] = tostring(select(index, ...))
			end
			appendOutput(out, table.concat(parts, " "), maxOutput)
		end,
		warn = function(...)
			local parts = {}
			for index = 1, select("#", ...) do
				parts[#parts + 1] = tostring(select(index, ...))
			end
			appendOutput(out, "warn: " .. table.concat(parts, " "), maxOutput)
		end,
		game = game,
		workspace = workspace,
		Players = game:GetService("Players"),
		ReplicatedStorage = game:GetService("ReplicatedStorage"),
		RunService = game:GetService("RunService"),
		TweenService = game:GetService("TweenService"),
		Debris = game:GetService("Debris"),
		string = string,
		table = table,
		math = math,
		utf8 = utf8,
		Vector3 = Vector3,
		CFrame = CFrame,
		Color3 = Color3,
		UDim2 = UDim2,
		task = { wait = task.wait },
		describe = function(value)
			return tostring(value)
		end,
	}

	local chunk, compileError = loadstring(tostring(code or ""), "=automation-sandbox")
	if not chunk then
		return false, "Syntax error: " .. tostring(compileError)
	end
	if setfenv then
		setfenv(chunk, env)
	else
		return false, "setfenv is unavailable; refusing to run unsandboxed code."
	end

	local steps = 0
	if debug and debug.sethook and options.instructionHook ~= false then
		local hook = function(event)
			if event == "count" then
				steps += 1
				if steps * 1000 >= maxInstructions then
					error("Instruction limit exceeded", 0)
				end
				if nowClock() - started > maxSeconds then
					error("Time limit exceeded", 0)
				end
			end
		end
		pcall(debug.sethook, hook, "count", 1000)
	end

	local ok, result = pcall(chunk)
	if debug and debug.sethook then
		pcall(debug.sethook, nil)
	end

	local text = table.concat(out, "\n")
	if #text > maxOutput then
		text = string.sub(text, 1, maxOutput) .. "\n... (truncated)"
	end
	if not ok then
		return false, "Error: " .. tostring(result) .. (text ~= "" and "\n" .. text or "")
	end
	if text ~= "" then
		text = text .. "\n"
	end
	return true, text .. "[" .. string.format("%.2fs", nowClock() - started) .. "]"
end

-- LLM -------------------------------------------------------------------

local LLM = {}

function LLM.complete(config, systemPrompt, userPrompt)
	local llm = config.llm or {}
	if llm.enabled == false then
		return nil, "LLM disabled"
	end
	local getenv = os and os.getenv
	local apiKey
	if type(getenv) == "function" then
		local ok, value = pcall(getenv, llm.api_key_env or "GHOSTCODE_LLM_API_KEY")
		if ok then
			apiKey = value
		end
	end
	if not apiKey and type(_G.GHOSTCODE_LLM_API_KEY) == "string" then
		apiKey = _G.GHOSTCODE_LLM_API_KEY
	end
	if not apiKey or apiKey == "" then
		return nil, "LLM API key not set"
	end
	local base = llm.base_url ~= "" and llm.base_url or "https://api.openai.com/v1"
	local body = {
		model = llm.model or "gpt-4o-mini",
		messages = {
			{ role = "system", content = systemPrompt },
			{ role = "user", content = userPrompt },
		},
		max_tokens = llm.max_tokens or 1800,
	}
	local status, raw = httpRequest("POST", base .. "/chat/completions", {
		["Content-Type"] = "application/json",
		Authorization = "Bearer " .. apiKey,
	}, HttpService:JSONEncode(body))
	if status ~= 200 then
		return nil, "LLM HTTP " .. tostring(status)
	end
	local data = decodeJson(raw)
	if type(data) ~= "table" then
		return nil, "Invalid LLM response"
	end
	local message = data.choices and data.choices[1] and data.choices[1].message
	if type(message) ~= "table" or type(message.content) ~= "string" then
		return nil, "LLM response has no content"
	end
	return message.content
end

-- Actions ----------------------------------------------------------------

local Actions = {}

function Actions.read_skill(ctx, step)
	local chunks = {}
	for _, id in ipairs(step.skills or {}) do
		local content = Skills.readContent(ctx.config, id, 6000)
		if content then
			chunks[#chunks + 1] = "=== " .. id .. " ===\n" .. content
		else
			chunks[#chunks + 1] = "=== " .. id .. " ===\n[skill not found]"
		end
	end
	ctx.skills = chunks
	return true, table.concat(chunks, "\n\n")
end

function Actions.list_files(ctx, step)
	local path = step.path or "."
	local localOk, localList = pcall(function()
		if type(listfiles) == "function" then
			return listfiles(path)
		end
	end)
	if localOk and type(localList) == "table" then
		ctx.touchedPaths = ctx.touchedPaths or {}
		for _, item in ipairs(localList) do
			ctx.touchedPaths[#ctx.touchedPaths + 1] = item
		end
		return true, table.concat(localList, "\n")
	end

	local ok, entries = GitHub.listContents(ctx.config, path)
	if not ok then
		return false, entries
	end
	ctx.touchedPaths = ctx.touchedPaths or {}
	for _, entry in ipairs(entries) do
		ctx.touchedPaths[#ctx.touchedPaths + 1] = entry
	end
	return true, table.concat(entries, "\n")
end

function Actions.read_file(ctx, step)
	local path = step.path
	if not path then
		return false, "read_file requires path"
	end
	local content = readLocalFile(path) or GitHub.raw(ctx.config, path)
	if not content then
		return false, "Unable to read " .. path
	end
	ctx.touchedPaths = ctx.touchedPaths or {}
	ctx.touchedPaths[#ctx.touchedPaths + 1] = path
	return true, content
end

function Actions.llm_plan(ctx, step)
	local systemPrompt = table.concat({
		"You are GhostCode's planning engine.",
		"Return 3-6 plan lines using exactly this format:",
		"id | action | args",
		"Allowed actions: read_skill, list_files, read_file, llm_plan, run_luau, verify, github_branch, github_commit_to_branch, github_pull_request, notify, log, stop.",
		"Use only skills and paths in the project scope. Do not propose merges, deletions, or secret access.",
	}, "\n")
	local userPrompt = step.prompt or "Create a plan."
	if ctx.goal and ctx.goal ~= "" then
		userPrompt = userPrompt .. "\n\nGOAL: " .. ctx.goal
	end
	local skillContext = ctx.skills and table.concat(ctx.skills, "\n\n") or ""
	if #skillContext > 8000 then
		skillContext = string.sub(skillContext, 1, 8000) .. "\n... (truncated)"
	end
	if skillContext ~= "" then
		userPrompt = userPrompt .. "\n\nSKILL CONTEXT:\n" .. skillContext
	end
	local ok, result = LLM.complete(ctx.config, systemPrompt, userPrompt)
	if not ok then
		if step.fallback_plan then
			return true, table.concat(step.fallback_plan, "\n")
		end
		return false, "Planning failed: " .. tostring(result)
	end
	ctx.plan = result
	return true, result
end

function Actions.run_luau(ctx, step)
	local code = step.code
	if not code and step.code_ref then
		code = readLocalFile(step.code_ref) or GitHub.raw(ctx.config, step.code_ref)
	end
	if not code and step.handler then
		local handler = Actions[step.handler]
		if handler then
			local ok, result = pcall(handler, ctx, step)
			if ok then
				return true, result
			end
			return false, tostring(result)
		end
		return false, "Unknown handler: " .. tostring(step.handler)
	end
	if not code then
		return false, "run_luau requires code, code_ref, or handler"
	end

	local sandbox = (ctx.config.security and ctx.config.security.sandbox) or {}
	local budget = (ctx.config.autonomy and ctx.config.autonomy.budget) or {}
	local sandboxOptions = {
		instructionHook = sandbox.instructionHook ~= false,
		maxInstructions = sandbox.max_instructions or 500000,
		maxWallSeconds = sandbox.max_wall_seconds or 20,
		maxOutputChars = budget.max_output_chars or 12000,
	}
	local ok, output = Sandbox.run(code, sandboxOptions)
	ctx.lastCode = code
	ctx.lastOutput = output
	ctx.lastOk = ok
	if step.paths then
		ctx.touchedPaths = step.paths
	end
	if not ok then
		return false, output
	end
	return true, output
end

local function checkScope(ctx)
	local scope = (ctx.config.autonomy and ctx.config.autonomy.boundaries and ctx.config.autonomy.boundaries.scope) or {}
	local allowed = (ctx.config.github and ctx.config.github.allow_paths) or {}
	for _, path in ipairs(ctx.touchedPaths or {}) do
		if not (pathAllowed(path, scope.paths) or pathAllowed(path, allowed)) then
			return false, "Path outside scope: " .. path
		end
	end
	return true
end

function Actions.verify(ctx, step)
	local checks = step.checks or { "syntax", "scope", "secrets", "output" }
	local failures = {}
	for _, check in ipairs(checks) do
		if check == "syntax" then
			if not ctx.lastCode or not compileOk(ctx.lastCode) then
				failures[#failures + 1] = "syntax"
			end
		elseif check == "scope" then
			local ok, err = checkScope(ctx)
			if not ok then
				failures[#failures + 1] = err
			end
		elseif check == "secrets" then
			if containsSecret(ctx.lastOutput or "") then
				failures[#failures + 1] = "secret detected in output"
			end
		elseif check == "output" then
			if ctx.lastOk == false then
				failures[#failures + 1] = "previous execution failed"
			end
		end
	end
	if #failures > 0 then
		return false, "Verification failed: " .. table.concat(failures, "; ")
	end
	return true, "Verification passed"
end

function Actions.github_branch(ctx, step)
	local branch = step.branch or ""
	branch = string.gsub(branch, "{run_id}", ctx.runId)
	local ok, result = GitHub.createBranch(ctx.config, branch)
	if not ok then
		return false, result
	end
	ctx.branch = branch
	return true, branch
end

local function resolveContent(ctx, ref)
	if ref == "run_log" then
		return encodeJson(redactValue({
			runId = ctx.runId,
			started = ctx.startedIso,
			finished = ctx.finishedIso,
			ok = ctx.ok,
			goal = ctx.goal,
			plan = ctx.plan,
			steps = ctx.steps,
			log = ctx.log,
			prUrl = ctx.prUrl,
			branch = ctx.branch,
		}))
	elseif ref == "run_summary" then
		return buildSummary(ctx)
	elseif type(ref) == "string" and ref:sub(1, 5) == "ctx." then
		return ctx[ref:sub(5)]
	end
	return ref
end

function Actions.github_commit_to_branch(ctx, step)
	local branch = ctx.branch
	if not branch then
		return false, "No automation branch"
	end
	local content = resolveContent(ctx, step.content_ref)
	if type(content) ~= "string" then
		content = tostring(content or "")
	end
	local ok, raw, status = GitHub.putFile(ctx.config, step.path, content, step.commit_message, branch)
	if not ok then
		return false, "Commit failed (HTTP " .. tostring(status) .. "): " .. trim(raw)
	end
	ctx.committedPath = step.path
	return true, "Committed " .. step.path .. " to " .. branch
end

function Actions.github_pull_request(ctx, step)
	if not ctx.branch then
		return false, "No automation branch"
	end
	local title = step.title or ("automation: run " .. ctx.runId)
	title = string.gsub(title, "{run_id}", ctx.runId)
	local body = resolveContent(ctx, step.body_ref)
	if type(body) ~= "string" then
		body = tostring(body or "")
	end
	local ok, result = GitHub.createPullRequest(
		ctx.config,
		ctx.branch,
		ctx.config.github.branch or "main",
		title,
		body
	)
	if not ok then
		return false, result
	end
	ctx.prUrl = result
	return true, result
end

function Actions.notify(ctx, step)
	local message = step.message or "Automation run finished."
	message = string.gsub(tostring(message), "{run_id}", ctx.runId)
	appendLog(ctx.log, { level = "info", message = message })
	print("[GhostCode Automation] " .. message)
	pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", {
			Title = "GhostCode Automation",
			Text = string.sub(message, 1, 300),
			Duration = 6,
		})
	end)
	return true, message
end

function Actions.log(ctx, step)
	local message = step.message or step.action or "log"
	message = string.gsub(tostring(message), "{run_id}", ctx.runId)
	appendLog(ctx.log, { level = step.level or "info", message = message })
	print("[GhostCode Automation] " .. message)
	return true, message
end

function Actions.stop(ctx, step)
	return true, { stop = true, reason = step.reason or "stop" }
end

-- Policy and runner ------------------------------------------------------

local function inList(list, value)
	if type(list) ~= "table" then
		return false
	end
	for _, item in ipairs(list) do
		if item == value then
			return true
		end
	end
	return false
end

local function policy(ctx, step)
	local approval = (ctx.config.autonomy and ctx.config.autonomy.approval) or {}
	local action = step.action
	local auto = inList(approval.auto_approve, action)
	local required = inList(approval.require_approval, action)

	if step.approval == "auto" then
		return true
	end
	if step.approval == "required" then
		return false, "approval_required"
	end
	if step.approval == "policy" then
		if auto then
			return true
		end
		if required then
			return false, "approval_required"
		end
		local ok, allowed = pcall(ctx.requestApproval, step, action)
		if ok and allowed then
			return true
		end
		return false, "approval_required"
	end
	if auto then
		return true
	end
	local ok, allowed = pcall(ctx.requestApproval, step, action)
	if ok and allowed then
		return true
	end
	return false, "approval_required"
end

local function resolveConfig(input)
	if type(input) == "table" then
		return input
	end
	local text = type(input) == "string" and input or nil
	if text and type(isfile) == "function" and type(readfile) == "function" and isfile(text) then
		local ok, raw = pcall(readfile, text)
		if ok then
			text = raw
		end
	end
	if not text then
		local candidates = { "daemons/automation/automation.json", "automation.json" }
		for _, path in ipairs(candidates) do
			local raw = readLocalFile(path)
			if raw then
				text = raw
				break
			end
		end
	end
	if not text then
		return nil, "Unable to locate automation.json. Pass the JSON content or a readable path."
	end
	local data = decodeJson(text)
	if type(data) ~= "table" then
		return nil, "Invalid automation.json"
	end
	return data
end

function M.run(input, options)
	options = options or {}
	local config, err = resolveConfig(input)
	if not config then
		return { ok = false, error = err }
	end

	local runId = options.runId or string.format("run-%d-%d", os.time and os.time() or 0, math.random(1000, 9999))
	local ctx = {
		config = config,
		runId = runId,
		goal = options.goal,
		steps = {},
		log = {},
		startTime = nowClock(),
		startedIso = nowIso(),
		ok = false,
	}

	local skillsOk, skillsErr = Skills.load(config)
	if not skillsOk then
		appendLog(ctx.log, { level = "error", message = "Skill registry failed: " .. tostring(skillsErr) })
		return { ok = false, runId = runId, error = skillsErr, log = ctx.log }
	end

	local hasToken = GitHub.token(config) ~= nil
	appendLog(ctx.log, {
		level = "info",
		message = "Run " .. runId .. " started (github_token=" .. (hasToken and "yes" or "no") .. ")",
	})

	local budget = (config.autonomy and config.autonomy.budget) or {}
	local maxSteps = tonumber(budget.max_steps) or 12
	local maxSeconds = tonumber(budget.max_runtime_seconds) or 300
	local maxOutput = tonumber(budget.max_output_chars) or 12000
	local stopReason = nil

	for index, step in ipairs(config.steps or {}) do
		if index > maxSteps then
			stopReason = "step_limit_reached"
			break
		end
		if nowClock() - ctx.startTime > maxSeconds then
			stopReason = "runtime_limit_exceeded"
			break
		end
		if #ctx.log > maxOutput then
			stopReason = "budget_exceeded"
			break
		end

		local allowed, reason = policy(ctx, step)
		if not allowed then
			appendLog(ctx.log, { level = "error", message = "Blocked " .. tostring(step.id) .. ": " .. tostring(reason) })
			stopReason = "approval_denied"
			break
		end

		local record = {
			id = step.id,
			action = step.action,
			status = "running",
			started = nowIso(),
		}
		ctx.steps[#ctx.steps + 1] = record

		if string.find(step.action, "^github_") then
			ctx.ok = true
			ctx.finishedIso = nowIso()
		end

		local action = Actions[step.action]
		if not action then
			record.status = "failed"
			record.detail = "Unknown action: " .. tostring(step.action)
			appendLog(ctx.log, { level = "error", message = "Unknown action: " .. tostring(step.action) })
			stopReason = "step_failed"
			break
		end

		local callOk, ok, detail = pcall(action, ctx, step)
		if not callOk then
			record.status = "failed"
			record.detail = tostring(detail)
			appendLog(ctx.log, { level = "error", message = "Step " .. tostring(step.id) .. " crashed: " .. tostring(detail) })
			stopReason = "step_failed"
			break
		end

		if ok == false then
			record.status = "failed"
			record.detail = tostring(detail)
			appendLog(ctx.log, { level = "error", message = "Step " .. tostring(step.id) .. " failed: " .. tostring(detail) })
			stopReason = "step_failed"
			break
		end

		if type(detail) == "table" and detail.stop then
			record.status = "stopped"
			record.detail = tostring(detail.reason or "stopped")
			stopReason = detail.reason or "stopped"
			break
		end

		record.status = "done"
		record.detail = tostring(detail or "")
		record.finished = nowIso()
		appendLog(ctx.log, { level = "info", message = "Step " .. tostring(step.id) .. " done" })
	end

	ctx.finishedIso = nowIso()
	ctx.ok = stopReason == nil
	if stopReason then
		appendLog(ctx.log, { level = "error", message = "Run stopped: " .. stopReason })
	else
		appendLog(ctx.log, { level = "info", message = "Run completed" })
	end

	local summary = buildSummary(ctx)
	print("[GhostCode Automation] " .. summary)
	return {
		ok = ctx.ok,
		runId = runId,
		stopReason = stopReason,
		branch = ctx.branch,
		prUrl = ctx.prUrl,
		log = ctx.log,
		steps = ctx.steps,
		summary = summary,
	}
end

if _G.GHOSTCODE_AUTOMATION_AUTOSTART ~= false then
	task.spawn(function()
		local result = M.run()
		print("[GhostCode Automation] " .. (result.ok and "completed" or "failed") .. " run=" .. tostring(result.runId))
	end)
end

return M