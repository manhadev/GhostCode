local M = {}

M["src/loader.lua"] = function()
local M = {}

local BASE_RAW = "https://raw.githubusercontent.com/manhadev/GhostCode/main/"
local CACHE = {}

local function resolveModuleScript(path)
	if not script or not script.Parent then
		return nil
	end
	local cur = script.Parent
	for part in string.gmatch(path, "[^/]+") do
		local name = string.gsub(part, "%.lua$", "")
		if name ~= "src" then
			cur = cur and cur:FindFirstChild(name)
		end
	end
	if cur and cur:IsA("ModuleScript") then
		return cur
	end
	return nil
end

local function compileSource(src, chunkName)
	local loader = loadstring
	if type(loader) ~= "function" and type(getgenv) == "function" then
		local okG, g = pcall(getgenv)
		if okG and type(g) == "table" then
			loader = g.loadstring
		end
	end
	if type(loader) ~= "function" then
		error("Cannot load module " .. chunkName .. ": loadstring unavailable", 0)
	end
	local fn, err = loader(src, "=" .. chunkName)
	if not fn then
		error("Syntax error in " .. chunkName .. ": " .. tostring(err), 0)
	end
	return fn()
end

function M.load(path, inlineRegistry)
	if CACHE[path] ~= nil then
		return CACHE[path]
	end
	if inlineRegistry and type(inlineRegistry[path]) == "function" then
		CACHE[path] = inlineRegistry[path]()
		return CACHE[path]
	end
	local ms = resolveModuleScript(path)
	if ms then
		CACHE[path] = require(ms)
		return CACHE[path]
	end
	if type(isfile) == "function" and type(readfile) == "function" and isfile(path) then
		local ok, src = pcall(readfile, path)
		if ok and type(src) == "string" then
			CACHE[path] = compileSource(src, path)
			return CACHE[path]
		end
	end
	local okHttp, src = pcall(function()
		return game:HttpGet(BASE_RAW .. path)
	end)
	if okHttp and type(src) == "string" and src ~= "" then
		CACHE[path] = compileSource(src, path)
		return CACHE[path]
	end
	error("Unable to load GhostCode module: " .. tostring(path), 0)
end

return M

end

M["src/core/art.lua"] = function()
-- ASCII banner shown when the Luau entry point starts.

local M = {}

M.BANNER = [[
  ____ _               _    ____          _
 / ___| |__   ___  ___| |_ / ___|___   __| | ___
| |  _| '_ \ / _ \/ __| __| | _ \ \ / / |/ _ \
| |_| | | | |  __/ (__| |_| |   / V  V /|  __/
 \____|_| |_|\___/|___/\__/_|_|_\_/\_/|_|\___|
]]

M.GHOST = [[
       .-""-.
      /  _  \
     |  (_)  |
      \     /
       `---'
]]

function M.print()
	print(M.BANNER)
	print(M.GHOST)
end

return M
end

M["src/core/config.lua"] = function()
local HttpService = game:GetService("HttpService")

local M = {}

M.VERSION = "4.2.0"
M.CONFIG_FILE = "GhostCode/config.json"
M.SECRET_FILE = "GhostCode/secret"
M.HISTORY_FILE = "GhostCode/history.json"
M.TASKS_FILE = "GhostCode/tasks.json"
local SECRET_MASK = 0x5D

M.DEFAULTS = {
	aiMode = "api",
	provider = "deepseek",
	model = "deepseek-chat",
	apiKey = "",
	baseUrl = "",
	searchProvider = "duckduckgo",
	searchApiKey = "",
	searchEndpoint = "",
	temperature = 0.3,
	maxSteps = 8,
	autoRun = true,
	autonomy = false,
	showThinking = true,
	missionSteps = 10,
	autoMissions = 3,
}

M.Config = {}
for k, v in pairs(M.DEFAULTS) do
	M.Config[k] = v
end

M.State = {
	busy = false,
	cancelRequested = false,
}

function M.trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end

function M.cleanText(value, maxLen)
	local s = tostring(value or "")
	s = string.gsub(s, "[%z\1-\8\11\12\14-\31\127]", "")
	s = string.gsub(s, "```", "'''")
	maxLen = maxLen or 400
	if #s > maxLen then
		s = string.sub(s, 1, maxLen) .. "... (truncated)"
	end
	return s
end

function M.hasFS()
	return type(writefile) == "function"
		and type(readfile) == "function"
		and type(isfile) == "function"
end

function M.ensureDir(path)
	if type(isfolder) == "function" and type(makefolder) == "function" then
		if not isfolder(path) then
			pcall(makefolder, path)
		end
	end
end

local function xorByte(a, b)
	if type(bit32) == "table" and type(bit32.bxor) == "function" then
		return bit32.bxor(a, b)
	end
	local result, bit = 0, 1
	for _ = 1, 8 do
		local x, y = a % 2, b % 2
		if x ~= y then
			result += bit
		end
		a, b, bit = math.floor(a / 2), math.floor(b / 2), bit * 2
	end
	return result
end

local function encodeSecret(value)
	value = tostring(value or "")
	if value == "" then
		return ""
	end
	local bytes = {}
	for i = 1, #value do
		bytes[i] = xorByte(string.byte(value, i), SECRET_MASK)
	end
	local ok, encoded = pcall(function()
		return HttpService:Base64Encode(string.char(table.unpack(bytes)))
	end)
	if ok and type(encoded) == "string" then
		return "b64:" .. encoded
	end
	return "raw:" .. value
end

local function decodeSecret(value)
	if type(value) ~= "string" or value == "" then
		return ""
	end
	if string.sub(value, 1, 4) == "raw:" then
		return string.sub(value, 5)
	end
	if string.sub(value, 1, 4) == "b64:" then
		local ok, raw = pcall(function()
			return HttpService:Base64Decode(string.sub(value, 5))
		end)
		if ok and type(raw) == "string" then
			local out = {}
			for i = 1, #raw do
				out[i] = string.char(xorByte(string.byte(raw, i), SECRET_MASK))
			end
			return table.concat(out)
		end
	end
	return value
end

function M.loadConfig()
	if not M.hasFS() then
		return
	end
	if isfile(M.CONFIG_FILE) then
		local ok, raw = pcall(readfile, M.CONFIG_FILE)
		if ok and type(raw) == "string" and raw ~= "" then
			local okJ, data = pcall(HttpService.JSONDecode, HttpService, raw)
			if okJ and type(data) == "table" then
				for k, v in pairs(M.DEFAULTS) do
					if data[k] ~= nil then
						M.Config[k] = data[k]
					else
						M.Config[k] = v
					end
				end
			end
		end
	end
	if isfile(M.SECRET_FILE) then
		local okS, rawS = pcall(readfile, M.SECRET_FILE)
		if okS and type(rawS) == "string" and rawS ~= "" then
			local okJ, sec = pcall(HttpService.JSONDecode, HttpService, rawS)
			if okJ and type(sec) == "table" then
				M.Config.apiKey = decodeSecret(sec.apiKey or "")
				M.Config.searchApiKey = decodeSecret(sec.searchApiKey or "")
			else
				M.Config.apiKey = decodeSecret(M.trim(rawS))
			end
		end
	end
end

function M.saveConfig()
	if not M.hasFS() then
		return false
	end
	M.ensureDir("GhostCode")
	local public = {}
	for k, _ in pairs(M.DEFAULTS) do
		if k ~= "apiKey" and k ~= "searchApiKey" then
			public[k] = M.Config[k]
		end
	end
	local ok1 = pcall(writefile, M.CONFIG_FILE, HttpService:JSONEncode(public))
	local secretPayload = HttpService:JSONEncode({
		apiKey = encodeSecret(M.Config.apiKey),
		searchApiKey = encodeSecret(M.Config.searchApiKey),
	})
	local ok2 = pcall(writefile, M.SECRET_FILE, secretPayload)
	return ok1 and ok2
end

return M

end

M["src/core/http.lua"] = function()
local HttpService = game:GetService("HttpService")

local M = {}

local function getGenv()
	if type(getgenv) == "function" then
		local ok, env = pcall(getgenv)
		if ok and type(env) == "table" then
			return env
		end
	end
	return _G
end

function M.resolveHttp()
	local genv = getGenv()
	local list = {
		genv.request,
		type(genv.syn) == "table" and genv.syn.request,
		type(genv.http) == "table" and genv.http.request,
		genv.http_request,
		type(genv.fluxus) == "table" and genv.fluxus.request,
	}
	for _, f in ipairs(list) do
		if type(f) == "function" then
			return f
		end
	end
	return nil
end

local HttpBackend = M.resolveHttp()

function M.validateUrl(url)
	url = tostring(url or "")
	local lower = string.lower(url)
	if string.sub(lower, 1, 8) == "https://" then
		return url
	end
	local host = string.match(lower, "^http://([^/:]+)")
	if host == "localhost" or host == "127.0.0.1" or host == "[::1]" then
		return url
	end
	return nil, "Blocked URL: only https:// is allowed (http:// is allowed only for localhost)."
end

function M.formatError(status, raw)
	if tonumber(status) == 0 then
		return "Network error: " .. tostring(raw)
	end
	local msg = raw
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if ok and type(data) == "table" then
		local e = data.error
		if type(e) == "table" then
			msg = e.message or e.type or raw
		elseif e then
			msg = e
		elseif data.message then
			msg = data.message
		end
	end
	return string.format("HTTP %d: %s", tonumber(status) or 0, tostring(msg):sub(1, 400))
end

function M.request(method, url, headers, body, cancelCheck)
	local safeUrl, urlErr = M.validateUrl(url)
	if not safeUrl then
		return 0, urlErr
	end
	headers = headers or {}
	local status, text = 0, ""

	local function doCall()
		if HttpBackend then
			local ok, res = pcall(HttpBackend, {
				Url = safeUrl,
				Method = method,
				Headers = headers,
				Body = body,
				Timeout = 30,
			})
			if ok and type(res) == "table" then
				return tonumber(res.StatusCode or res.Status or res.status) or 0,
					tostring(res.Body or res.body or res.Content or "")
			end
			return 0, "HTTP backend error: " .. tostring(res)
		end
		local ok, res = pcall(function()
			return HttpService:RequestAsync({
				Url = safeUrl,
				Method = method,
				Headers = headers,
				Body = body,
			})
		end)
		if ok and type(res) == "table" then
			return tonumber(res.StatusCode) or 0, tostring(res.Body or "")
		end
		return 0, "HTTP unavailable: " .. tostring(res)
	end

	status, text = doCall()
	if #text > 200000 then
		text = string.sub(text, 1, 200000) .. "\n... (truncated)"
	end
	if cancelCheck and cancelCheck() then
		return status, text
	end
	if status == 429 or status >= 500 then
		task.wait(1.5)
		if cancelCheck and cancelCheck() then
			return status, text
		end
		local st, tx = doCall()
		if st ~= 0 then
			status, text = st, tx
		end
		if #text > 200000 then
			text = string.sub(text, 1, 200000) .. "\n... (truncated)"
		end
	end
	return status, text
end

function M.postJson(url, headers, bodyTable, cancelCheck)
	headers = headers or {}
	headers["Content-Type"] = "application/json"
	local encoded = HttpService:JSONEncode(bodyTable)
	return M.request("POST", url, headers, encoded, cancelCheck)
end

function M.get(url, headers, cancelCheck)
	return M.request("GET", url, headers, nil, cancelCheck)
end

return M

end

M["src/core/providers.lua"] = function()
local HttpService = game:GetService("HttpService")

local M = {}

M.PROVIDERS = {
	{
		id = "deepseek",
		name = "DeepSeek",
		kind = "openai",
		base = "https://api.deepseek.com/v1",
		requiresKey = true,
		models = { "deepseek-chat", "deepseek-reasoner" },
	},
	{
		id = "nvidia",
		name = "NVIDIA NIM",
		kind = "openai",
		base = "https://integrate.api.nvidia.com/v1",
		requiresKey = true,
		models = {
			"meta/llama-3.3-70b-instruct",
			"deepseek-ai/deepseek-r1",
			"qwen/qwen2.5-coder-32b-instruct",
			"nvidia/llama-3.1-nemotron-70b-instruct",
		},
	},
	{
		id = "kimi",
		name = "Kimi (Moonshot)",
		kind = "openai",
		base = "https://api.moonshot.cn/v1",
		requiresKey = true,
		models = { "kimi-latest", "moonshot-v1-8k", "moonshot-v1-32k", "moonshot-v1-128k" },
	},
	{
		id = "gemini",
		name = "Google Gemini",
		kind = "gemini",
		base = "https://generativelanguage.googleapis.com/v1beta",
		requiresKey = true,
		models = { "gemini-2.5-flash", "gemini-2.5-pro", "gemini-2.0-flash" },
	},
	{
		id = "openai",
		name = "OpenAI",
		kind = "openai",
		base = "https://api.openai.com/v1",
		requiresKey = true,
		models = { "gpt-4o-mini", "gpt-4.1-mini", "gpt-4o", "o3-mini" },
	},
	{
		id = "anthropic",
		name = "Anthropic",
		kind = "anthropic",
		base = "https://api.anthropic.com/v1",
		requiresKey = true,
		models = { "claude-sonnet-4-5", "claude-haiku-4-5" },
	},
	{
		id = "openrouter",
		name = "OpenRouter",
		kind = "openai",
		base = "https://openrouter.ai/api/v1",
		requiresKey = true,
		models = {
			"deepseek/deepseek-chat",
			"google/gemini-2.5-flash",
			"anthropic/claude-sonnet-4.5",
			"openai/gpt-4o-mini",
		},
	},
	{
		id = "groq",
		name = "Groq",
		kind = "openai",
		base = "https://api.groq.com/openai/v1",
		requiresKey = true,
		models = { "llama-3.3-70b-versatile", "qwen-qwq-32b", "openai/gpt-oss-120b" },
	},
	{
		id = "mistral",
		name = "Mistral",
		kind = "openai",
		base = "https://api.mistral.ai/v1",
		requiresKey = true,
		models = { "mistral-large-latest", "codestral-latest", "mistral-small-latest" },
	},
	{
		id = "xai",
		name = "xAI Grok",
		kind = "openai",
		base = "https://api.x.ai/v1",
		requiresKey = true,
		models = { "grok-4", "grok-3-mini" },
	},
	{
		id = "local_neural",
		name = "Local Neural (LuauNet)",
		kind = "local",
		base = "",
		requiresKey = false,
		models = { "luau-net-v1" },
	},
	{
			id = "ollama_local",
			name = "Ollama (Local Gateway)",
			kind = "openai",
			base = "http://127.0.0.1:8000/v1",
			requiresKey = false,
			models = { "llama3.2:1b" },
		},
		{
			id = "custom",
			name = "Custom (OpenAI API)",
		kind = "openai",
		base = "",
		requiresKey = false,
		models = {},
	},
}

local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end

function M.byId(id)
	for _, p in ipairs(M.PROVIDERS) do
		if p.id == id then
			return p
		end
	end
	return M.PROVIDERS[1]
end

function M.nameOf(id)
	return M.byId(id).name
end

function M.baseUrlOf(cfg, p)
	local base = trim(cfg.baseUrl)
	if base == "" then
		base = p.base
	end
	return (string.gsub(base, "/+$", ""))
end

local function splitThinkTags(text)
	text = tostring(text or "")
	local thoughts = {}
	local cleaned = string.gsub(text, "<think>(.-)</think>", function(inner)
		local t = trim(inner)
		if t ~= "" then
			thoughts[#thoughts + 1] = t
		end
		return ""
	end)
	return trim(cleaned), table.concat(thoughts, "\n")
end

local function headersFor(p, cfg)
	local h = {}
	if p.id == "openrouter" then
		h["HTTP-Referer"] = "https://github.com/manhadev/GhostCode"
		h["X-Title"] = "GhostCode"
	end
	if p.kind == "anthropic" then
		h["x-api-key"] = cfg.apiKey
		h["anthropic-version"] = "2023-06-01"
	elseif p.kind ~= "gemini" and trim(cfg.apiKey) ~= "" then
		h["Authorization"] = "Bearer " .. cfg.apiKey
	end
	return h
end

local function callOpenAI(http, p, cfg, system, history, cancelCheck)
	local base = M.baseUrlOf(cfg, p)
	if base == "" then
		return nil, "Configure the provider base URL."
	end
	local msgs = { { role = "system", content = system } }
	for _, m in ipairs(history) do
		msgs[#msgs + 1] = {
			role = m.role == "assistant" and "assistant" or "user",
			content = m.content,
		}
	end
	local status, raw = http.postJson(base .. "/chat/completions", headersFor(p, cfg), {
		model = cfg.model,
		messages = msgs,
		temperature = tonumber(cfg.temperature) or 0.3,
		max_tokens = 1800,
	}, cancelCheck)

	if status < 200 or status >= 300 then
		return nil, http.formatError(status, raw)
	end

	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" then
		return nil, "Provider response is not valid JSON."
	end
	local choice = data.choices and data.choices[1]
	local msg = choice and choice.message
	if not msg then
		return nil, "Provider returned no message."
	end

	local text = msg.content
	if type(text) == "table" then
		local parts = {}
		for _, part in ipairs(text) do
			if type(part) == "table" and part.text then
				parts[#parts + 1] = part.text
			end
		end
		text = table.concat(parts, "\n")
	end

	local reasoning = trim(msg.reasoning_content or msg.reasoning or "")
	local cleanText, tagThoughts = splitThinkTags(text or "")
	if tagThoughts ~= "" then
		reasoning = reasoning ~= "" and (reasoning .. "\n" .. tagThoughts) or tagThoughts
	end
	if cleanText == "" and reasoning ~= "" then
		cleanText = reasoning
		reasoning = ""
	end
	return { text = cleanText, reasoning = reasoning }, nil
end

local function callAnthropic(http, p, cfg, system, history, cancelCheck)
	local base = M.baseUrlOf(cfg, p)
	if base == "" then
		return nil, "Configure the provider base URL."
	end
	local msgs = {}
	for _, m in ipairs(history) do
		local role = m.role == "assistant" and "assistant" or "user"
		local last = msgs[#msgs]
		if last and last.role == role then
			last.content = last.content .. "\n\n" .. m.content
		else
			msgs[#msgs + 1] = { role = role, content = m.content }
		end
	end
	local status, raw = http.postJson(base .. "/messages", headersFor(p, cfg), {
		model = cfg.model,
		max_tokens = 1800,
		temperature = tonumber(cfg.temperature) or 0.3,
		system = system,
		messages = msgs,
	}, cancelCheck)

	if status < 200 or status >= 300 then
		return nil, http.formatError(status, raw)
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" then
		return nil, "Provider response is not valid JSON."
	end
	local parts, thoughts = {}, {}
	for _, block in ipairs(data.content or {}) do
		if type(block) == "table" then
			if block.type == "thinking" and block.thinking then
				thoughts[#thoughts + 1] = block.thinking
			elseif block.type == "text" and block.text then
				parts[#parts + 1] = block.text
			end
		end
	end
	local cleanText, tagThoughts = splitThinkTags(table.concat(parts, "\n"))
	local reasoning = table.concat(thoughts, "\n")
	if tagThoughts ~= "" then
		reasoning = reasoning ~= "" and (reasoning .. "\n" .. tagThoughts) or tagThoughts
	end
	return { text = cleanText, reasoning = reasoning }, nil
end

local function callGemini(http, p, cfg, system, history, cancelCheck)
	local base = M.baseUrlOf(cfg, p)
	if base == "" then
		return nil, "Configure the provider base URL."
	end
	local contents = {}
	for _, m in ipairs(history) do
		contents[#contents + 1] = {
			role = m.role == "assistant" and "model" or "user",
			parts = { { text = m.content } },
		}
	end
	local url = base .. "/models/" .. cfg.model .. ":generateContent?key=" .. HttpService:UrlEncode(cfg.apiKey)
	local status, raw = http.postJson(url, {}, {
		systemInstruction = { parts = { { text = system } } },
		contents = contents,
		generationConfig = {
			temperature = tonumber(cfg.temperature) or 0.3,
			maxOutputTokens = 1800,
		},
	}, cancelCheck)

	if status < 200 or status >= 300 then
		return nil, http.formatError(status, raw)
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" then
		return nil, "Provider response is not valid JSON."
	end
	local cand = data.candidates and data.candidates[1]
	local content = cand and cand.content
	local parts, thoughts = {}, {}
	for _, part in ipairs((content and content.parts) or {}) do
		if type(part) == "table" and part.text then
			if part.thought then
				thoughts[#thoughts + 1] = part.text
			else
				parts[#parts + 1] = part.text
			end
		end
	end
	local cleanText, tagThoughts = splitThinkTags(table.concat(parts, "\n"))
	local reasoning = table.concat(thoughts, "\n")
	if tagThoughts ~= "" then
		reasoning = reasoning ~= "" and (reasoning .. "\n" .. tagThoughts) or tagThoughts
	end
	return { text = cleanText, reasoning = reasoning }, nil
end

local localModelCache = nil
local function loadLocalNeural()
	if localModelCache ~= nil then
		return localModelCache
	end
	if type(isfile) == "function" and type(readfile) == "function" and isfile("src/neural/LuauNet.lua") then
		local okR, src = pcall(readfile, "src/neural/LuauNet.lua")
		if okR and type(src) == "string" and type(loadstring) == "function" then
			local fn = loadstring(src)
			if fn then
				local okRun, mod = pcall(fn)
				if okRun and type(mod) == "table" then
					localModelCache = mod
					return localModelCache
				end
			end
		end
	end
	localModelCache = false
	return false
end

local function callLocalNeural(history)
	local lastUser = ""
	for i = #history, 1, -1 do
		if history[i].role == "user" then
			lastUser = history[i].content
			break
		end
	end
	local ai = loadLocalNeural()
	local reasoning = "Local Neural Mode (LuauNet): analyzing tokens and intent locally without an external API key."
	if ai and type(ai.Reply) == "function" then
		local ok, reply = pcall(ai.Reply, lastUser)
		if ok and trim(reply) ~= "" then
			return { text = trim(reply), reasoning = reasoning }, nil
		end
	elseif ai and type(ai.Ask) == "function" then
		local ok, reply = pcall(ai.Ask, lastUser)
		if ok and trim(reply) ~= "" then
			return { text = trim(reply), reasoning = reasoning }, nil
		end
	end

	local lower = string.lower(lastUser)
	if string.find(lower, "sky") or string.find(lower, "lighting") then
		return {
			reasoning = reasoning .. "\nMatched lighting intent; generating Luau lighting snippet.",
			text = "Updating workspace lighting.\n```lua\nlocal L = game:GetService(\"Lighting\")\nL.ClockTime = 0\nL.Ambient = Color3.fromRGB(90, 70, 140)\nprint(\"Lighting updated\")\n```",
		}, nil
	elseif string.find(lower, "tree") or string.find(lower, "inspect") or string.find(lower, "workspace") then
		return {
			reasoning = reasoning .. "\nMatched workspace inspection intent; running tree().",
			text = "Inspecting Workspace hierarchy.\n```lua\nprint(tree(\"Workspace\", 2))\n```",
		}, nil
	elseif string.find(lower, "player") then
		return {
			reasoning = reasoning .. "\nMatched player inspection intent.",
			text = "Checking active players.\n```lua\nfor _, p in ipairs(players:GetPlayers()) do\n\tprint(p.Name, p.UserId)\nend\n```",
		}, nil
	end

	return {
		reasoning = reasoning,
		text = "Local Neural (LuauNet) is active. Teach patterns with custom Luau code or switch to an API key provider in Settings for full LLM generation. Try: `inspect workspace`, `update sky lighting`, or `/run print(game.PlaceId)`.",
	}, nil
end

function M.call(http, cfg, system, history, cancelCheck)
	if cfg.aiMode == "local" or cfg.provider == "local_neural" then
		return callLocalNeural(history)
	end
	local p = M.byId(cfg.provider)
	if p.requiresKey and trim(cfg.apiKey) == "" then
		return nil, "Missing API key. Open Settings or switch AI Mode to Local Neural (LuauNet)."
	end
	if trim(cfg.model) == "" then
		return nil, "No model selected. Choose a model in Settings."
	end
	if p.kind == "anthropic" then
		return callAnthropic(http, p, cfg, system, history, cancelCheck)
	elseif p.kind == "gemini" then
		return callGemini(http, p, cfg, system, history, cancelCheck)
	end
	return callOpenAI(http, p, cfg, system, history, cancelCheck)
end

function M.testConnection(http, cfg)
	if cfg.aiMode == "local" or cfg.provider == "local_neural" then
		local res = callLocalNeural({ { role = "user", content = "ping" } })
		return true, "Local Neural ready (" .. (loadLocalNeural() and "LuauNet loaded" or "fallback active") .. ")"
	end
	local res, err = M.call(http, cfg, "Reply with only: ok", {
		{ role = "user", content = "ping" },
	})
	if res and res.text then
		return true, trim(res.text)
	end
	return false, err or "No response"
end

return M

end

M["src/core/search.lua"] = function()
local HttpService = game:GetService("HttpService")

local M = {}

M.PROVIDERS = {
	{
		id = "duckduckgo",
		name = "DuckDuckGo",
		requiresKey = false,
		endpoint = "https://api.duckduckgo.com/",
		description = "Zero-key DuckDuckGo Instant Answer and HTML search",
	},
	{
		id = "wikipedia",
		name = "Wikipedia",
		requiresKey = false,
		endpoint = "https://en.wikipedia.org/w/api.php",
		description = "English Wikipedia OpenSearch and summary extracts",
	},
	{
		id = "github",
		name = "GitHub",
		requiresKey = false,
		endpoint = "https://api.github.com/search/repositories",
		description = "GitHub repository search (stars, description, language)",
	},
	{
		id = "tavily",
		name = "Tavily Search",
		requiresKey = true,
		endpoint = "https://api.tavily.com/search",
		description = "AI-optimized web search API",
	},
	{
		id = "brave",
		name = "Brave Search",
		requiresKey = true,
		endpoint = "https://api.search.brave.com/res/v1/web/search",
		description = "Brave web search REST API",
	},
	{
		id = "serper",
		name = "Serper (Google)",
		requiresKey = true,
		endpoint = "https://google.serper.dev/search",
		description = "Google SERP JSON API via Serper",
	},
	{
		id = "custom_search",
		name = "Custom Search API",
		requiresKey = false,
		endpoint = "",
		description = "Custom GET/POST JSON search URL ({query} supported)",
	},
}

local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end

local function stripHtml(s)
	s = tostring(s or "")
	s = string.gsub(s, "<[^>]+>", " ")
	s = string.gsub(s, "&amp;", "&")
	s = string.gsub(s, "&quot;", "\"")
	s = string.gsub(s, "&#39;", "'")
	s = string.gsub(s, "&lt;", "<")
	s = string.gsub(s, "&gt;", ">")
	s = string.gsub(s, "%s+", " ")
	return trim(s)
end

function M.byId(id)
	for _, p in ipairs(M.PROVIDERS) do
		if p.id == id then
			return p
		end
	end
	return M.PROVIDERS[1]
end

local function searchDuckDuckGo(http, query, cancelCheck)
	local encoded = HttpService:UrlEncode(query)
	local apiUrl = "https://api.duckduckgo.com/?q=" .. encoded .. "&format=json&no_html=1&skip_disambig=1"
	local status, raw = http.get(apiUrl, {}, cancelCheck)
	local results = {}

	if status >= 200 and status < 300 then
		local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and type(data) == "table" then
			if trim(data.AbstractText) ~= "" then
				results[#results + 1] = {
					title = data.Heading or query,
					snippet = data.AbstractText,
					url = data.AbstractURL or "",
				}
			end
			for _, topic in ipairs(data.RelatedTopics or {}) do
				if #results >= 5 then
					break
				end
				if type(topic) == "table" and trim(topic.Text) ~= "" then
					results[#results + 1] = {
						title = topic.FirstURL or "Related",
						snippet = topic.Text,
						url = topic.FirstURL or "",
					}
				elseif type(topic) == "table" and type(topic.Topics) == "table" then
					for _, sub in ipairs(topic.Topics) do
						if #results >= 5 then
							break
						end
						if type(sub) == "table" and trim(sub.Text) ~= "" then
							results[#results + 1] = {
								title = sub.FirstURL or "Related",
								snippet = sub.Text,
								url = sub.FirstURL or "",
							}
						end
					end
				end
			end
		end
	end

	if #results == 0 then
		local htmlUrl = "https://html.duckduckgo.com/html/?q=" .. encoded
		local st2, html = http.get(htmlUrl, {
			["User-Agent"] = "GhostCode/4.2",
		}, cancelCheck)
		if st2 >= 200 and st2 < 300 and type(html) == "string" then
			for titleHtml, snippetHtml in string.gmatch(html, 'class="result__a"[^>]*>(.-)</a>.-class="result__snippet"[^>]*>(.-)</') do
				if #results >= 5 then
					break
				end
				local t = stripHtml(titleHtml)
				local sn = stripHtml(snippetHtml)
				if t ~= "" and sn ~= "" then
					results[#results + 1] = {
						title = t,
						snippet = sn,
						url = "",
					}
				end
			end
		end
	end

	return results
end

local function searchWikipedia(http, query, cancelCheck)
	local url = "https://en.wikipedia.org/w/api.php?action=query&list=search&srsearch="
		.. HttpService:UrlEncode(query)
		.. "&srlimit=5&format=json"
	local status, raw = http.get(url, {}, cancelCheck)
	if status < 200 or status >= 300 then
		return nil, http.formatError(status, raw)
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" then
		return nil, "Invalid Wikipedia JSON response."
	end
	local results = {}
	local items = data.query and data.query.search or {}
	for _, item in ipairs(items) do
		results[#results + 1] = {
			title = item.title or "",
			snippet = stripHtml(item.snippet or ""),
			url = "https://en.wikipedia.org/wiki/" .. HttpService:UrlEncode((item.title or ""):gsub(" ", "_")),
		}
	end
	return results
end

local function searchGitHub(http, cfg, query, cancelCheck)
	local token = trim(cfg.githubToken)
	local url = "https://api.github.com/search/repositories?q=" .. HttpService:UrlEncode(query)
		.. "&sort=stars&order=desc&per_page=5"
	local headers = {
		Accept = "application/vnd.github+json",
		["User-Agent"] = "GhostCode/4.2",
	}
	if token ~= "" then
		headers.Authorization = "Bearer " .. token
	end
	local status, raw = http.get(url, headers, cancelCheck)
	if status < 200 or status >= 300 then
		return nil, http.formatError(status, raw)
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" then
		return nil, "Invalid GitHub JSON response."
	end
	local results = {}
	for _, item in ipairs(data.items or {}) do
		local meta = {}
		if item.language and item.language ~= "" then
			table.insert(meta, item.language)
		end
		table.insert(meta, tostring(item.stargazers_count or 0) .. " stars")
		results[#results + 1] = {
			title = item.full_name or item.name or "",
			snippet = string.format(
				"%s (%s)",
				item.description and item.description ~= "" and item.description or "No description",
				table.concat(meta, ", ")
			),
			url = item.html_url or "",
		}
	end
	return results
end

local function searchTavily(http, cfg, query, cancelCheck)
	local key = trim(cfg.searchApiKey)
	if key == "" then
		return nil, "Missing Search API key for Tavily."
	end
	local status, raw = http.postJson("https://api.tavily.com/search", {}, {
		api_key = key,
		query = query,
		max_results = 5,
		include_answer = true,
	}, cancelCheck)
	if status < 200 or status >= 300 then
		return nil, http.formatError(status, raw)
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" then
		return nil, "Invalid Tavily JSON response."
	end
	local results = {}
	if trim(data.answer) ~= "" then
		results[#results + 1] = { title = "Summary", snippet = data.answer, url = "" }
	end
	for _, r in ipairs(data.results or {}) do
		results[#results + 1] = {
			title = r.title or "",
			snippet = r.content or "",
			url = r.url or "",
		}
	end
	return results
end

local function searchBrave(http, cfg, query, cancelCheck)
	local key = trim(cfg.searchApiKey)
	if key == "" then
		return nil, "Missing Search API key for Brave Search."
	end
	local url = "https://api.search.brave.com/res/v1/web/search?q=" .. HttpService:UrlEncode(query) .. "&count=5"
	local status, raw = http.get(url, {
		["X-Subscription-Token"] = key,
		["Accept"] = "application/json",
	}, cancelCheck)
	if status < 200 or status >= 300 then
		return nil, http.formatError(status, raw)
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" then
		return nil, "Invalid Brave JSON response."
	end
	local results = {}
	local web = data.web and data.web.results or {}
	for _, r in ipairs(web) do
		results[#results + 1] = {
			title = r.title or "",
			snippet = r.description or "",
			url = r.url or "",
		}
	end
	return results
end

local function searchSerper(http, cfg, query, cancelCheck)
	local key = trim(cfg.searchApiKey)
	if key == "" then
		return nil, "Missing Search API key for Serper."
	end
	local status, raw = http.postJson("https://google.serper.dev/search", {
		["X-API-KEY"] = key,
	}, { q = query, num = 5 }, cancelCheck)
	if status < 200 or status >= 300 then
		return nil, http.formatError(status, raw)
	end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(data) ~= "table" then
		return nil, "Invalid Serper JSON response."
	end
	local results = {}
	for _, r in ipairs(data.organic or {}) do
		results[#results + 1] = {
			title = r.title or "",
			snippet = r.snippet or "",
			url = r.link or "",
		}
	end
	return results
end

local function searchCustom(http, cfg, query, cancelCheck)
	local ep = trim(cfg.searchEndpoint)
	if ep == "" then
		return nil, "Configure a Custom Search endpoint in Settings."
	end
	local url = ep
	if string.find(url, "{query}", 1, true) then
		url = string.gsub(url, "{query}", HttpService:UrlEncode(query))
	else
		local sep = string.find(url, "?", 1, true) and "&" or "?"
		url = url .. sep .. "q=" .. HttpService:UrlEncode(query)
	end
	local headers = {}
	if trim(cfg.searchApiKey) ~= "" then
		headers["Authorization"] = "Bearer " .. trim(cfg.searchApiKey)
	end
	local status, raw = http.get(url, headers, cancelCheck)
	if status < 200 or status >= 300 then
		return nil, http.formatError(status, raw)
	end
	return {
		{ title = "Custom Search Response", snippet = string.sub(raw, 1, 2000), url = url },
	}
end

function M.run(http, cfg, query, cancelCheck)
	query = trim(query)
	if query == "" then
		return false, "Search query cannot be empty."
	end
	local id = cfg.searchProvider or "duckduckgo"
	local results, err
	if id == "wikipedia" then
		results, err = searchWikipedia(http, query, cancelCheck)
	elseif id == "github" then
		results, err = searchGitHub(http, cfg, query, cancelCheck)
	elseif id == "tavily" then
		results, err = searchTavily(http, cfg, query, cancelCheck)
	elseif id == "brave" then
		results, err = searchBrave(http, cfg, query, cancelCheck)
	elseif id == "serper" then
		results, err = searchSerper(http, cfg, query, cancelCheck)
	elseif id == "custom_search" then
		results, err = searchCustom(http, cfg, query, cancelCheck)
	else
		results = searchDuckDuckGo(http, query, cancelCheck)
	end

	if not results then
		return false, err or "Search failed."
	end
	if #results == 0 then
		return true, "No search results found for: " .. query
	end

	local lines = { string.format("Search results (%s) for %q:", M.byId(id).name, query) }
	for i, r in ipairs(results) do
		lines[#lines + 1] = string.format("%d. %s\n   %s%s",
			i,
			r.title ~= "" and r.title or "Result",
			r.snippet,
			r.url ~= "" and ("\n   " .. r.url) or ""
		)
	end
	return true, table.concat(lines, "\n")
end

return M

end

M["src/core/skills.lua"] = function()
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

end

M["src/core/executor.lua"] = function()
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

end

M["src/core/history.lua"] = function()
local HttpService = game:GetService("HttpService")

local M = {}

local MAX_SESSIONS = 20
local MAX_MESSAGES = 40

local Sessions = {}
local ActiveSession = nil
local Listeners = {}

local function notify()
	for _, fn in ipairs(Listeners) do
		pcall(fn, Sessions, ActiveSession)
	end
end

local function makeId()
	return tostring(os.time()) .. "_" .. tostring(math.random(1000, 9999))
end

local function ensureActive()
	if not ActiveSession then
		ActiveSession = {
			id = makeId(),
			title = "New Chat",
			updatedAt = os.time(),
			messages = {},
			llmHistory = {},
		}
		table.insert(Sessions, 1, ActiveSession)
	end
	return ActiveSession
end

function M.onChange(fn)
	table.insert(Listeners, fn)
end

function M.load(configMod)
	if not configMod.hasFS() or not isfile(configMod.HISTORY_FILE) then
		ensureActive()
		return
	end
	local ok, raw = pcall(readfile, configMod.HISTORY_FILE)
	if ok and type(raw) == "string" and raw ~= "" then
		local okJ, data = pcall(HttpService.JSONDecode, HttpService, raw)
		if okJ and type(data) == "table" and type(data.sessions) == "table" then
			Sessions = data.sessions
			if #Sessions > 0 then
				ActiveSession = Sessions[1]
			end
		end
	end
	ensureActive()
end

function M.save(configMod)
	if not configMod or not configMod.hasFS() then
		return
	end
	configMod.ensureDir("GhostCode")
	while #Sessions > MAX_SESSIONS do
		table.remove(Sessions)
	end
	pcall(writefile, configMod.HISTORY_FILE, HttpService:JSONEncode({
		sessions = Sessions,
	}))
end

function M.newSession(configMod)
	if ActiveSession and #ActiveSession.messages == 0 then
		return ActiveSession
	end
	ActiveSession = {
		id = makeId(),
		title = "New Chat",
		updatedAt = os.time(),
		messages = {},
		llmHistory = {},
	}
	table.insert(Sessions, 1, ActiveSession)
	M.save(configMod)
	notify()
	return ActiveSession
end

function M.getActive()
	return ensureActive()
end

function M.listSessions()
	return Sessions
end

function M.selectSession(id)
	for _, s in ipairs(Sessions) do
		if s.id == id then
			ActiveSession = s
			notify()
			return s
		end
	end
	return nil
end

function M.deleteSession(id, configMod)
	for i, s in ipairs(Sessions) do
		if s.id == id then
			table.remove(Sessions, i)
			if ActiveSession and ActiveSession.id == id then
				ActiveSession = Sessions[1]
			end
			ensureActive()
			M.save(configMod)
			notify()
			return true
		end
	end
	return false
end

function M.addMessage(entry, configMod)
	local s = ensureActive()
	entry.timestamp = os.time()
	table.insert(s.messages, entry)
	if s.title == "New Chat" and entry.role == "user" and type(entry.content) == "string" then
		local clean = string.gsub(entry.content, "\n", " ")
		if #clean > 36 then
			clean = string.sub(clean, 1, 36) .. "..."
		end
		if clean ~= "" then
			s.title = clean
		end
	end
	while #s.messages > MAX_MESSAGES do
		table.remove(s.messages, 1)
	end
	s.updatedAt = os.time()
	M.save(configMod)
	notify()
end

function M.pushLLM(role, content)
	local s = ensureActive()
	content = tostring(content or "")
	if #content > 8000 then
		content = string.sub(content, 1, 8000) .. "\n... (truncated)"
	end
	table.insert(s.llmHistory, {
		role = role == "assistant" and "assistant" or "user",
		content = content,
	})
	while #s.llmHistory > 24 do
		table.remove(s.llmHistory, 1)
	end
	while #s.llmHistory > 0 and s.llmHistory[1].role ~= "user" do
		table.remove(s.llmHistory, 1)
	end
end

function M.getLLMHistory()
	return ensureActive().llmHistory
end

function M.clearLLM(configMod)
	local s = ensureActive()
	s.llmHistory = {}
	M.save(configMod)
	notify()
end

return M

end

M["src/core/tasks.lua"] = function()
local HttpService = game:GetService("HttpService")

local M = {}

local Tasks = {}
local Listeners = {}
local nextId = 1

local function notify()
	for _, fn in ipairs(Listeners) do
		pcall(fn, Tasks)
	end
end

function M.onChange(fn)
	table.insert(Listeners, fn)
end

function M.load(configMod)
	if not configMod.hasFS() or not isfile(configMod.TASKS_FILE) then
		return
	end
	local ok, raw = pcall(readfile, configMod.TASKS_FILE)
	if ok and type(raw) == "string" and raw ~= "" then
		local okJ, data = pcall(HttpService.JSONDecode, HttpService, raw)
		if okJ and type(data) == "table" then
			Tasks = data
			for _, t in ipairs(Tasks) do
				local n = tonumber(string.match(tostring(t.id), "%d+")) or 0
				if n >= nextId then
					nextId = n + 1
				end
			end
		end
	end
end

function M.save(configMod)
	if not configMod or not configMod.hasFS() then
		return
	end
	configMod.ensureDir("GhostCode")
	pcall(writefile, configMod.TASKS_FILE, HttpService:JSONEncode(Tasks))
end

function M.getAll()
	return Tasks
end

function M.add(title, status, note, configMod)
	local item = {
		id = "T" .. tostring(nextId),
		title = tostring(title or "Untitled Task"),
		status = status or "pending",
		note = note,
	}
	nextId += 1
	table.insert(Tasks, item)
	M.save(configMod)
	notify()
	return item
end

function M.setStatus(idOrIndex, status, note, configMod)
	for idx, t in ipairs(Tasks) do
		if t.id == idOrIndex or idx == idOrIndex then
			t.status = status
			if note ~= nil then
				t.note = note
			end
			M.save(configMod)
			notify()
			return t
		end
	end
	return nil
end

function M.remove(id, configMod)
	for i, t in ipairs(Tasks) do
		if t.id == id then
			table.remove(Tasks, i)
			M.save(configMod)
			notify()
			return true
		end
	end
	return false
end

function M.clear(configMod)
	Tasks = {}
	M.save(configMod)
	notify()
end

function M.summaryText()
	if #Tasks == 0 then
		return "No tasks in queue."
	end
	local lines = {}
	for _, t in ipairs(Tasks) do
		lines[#lines + 1] = string.format("[%s] %s: %s", string.upper(t.status), t.id, t.title)
	end
	return table.concat(lines, "\n")
end

local TASK_GEN_PROMPT = [==[
You are GhostCode Task Planner. Given a user goal and Roblox client state, output 3 to 6 actionable, verifiable client-side tasks, one per line, numbered (1. ...).
Rules:
- Keep each task concise and directly executable in Roblox Luau.
- Do not include markdown formatting or code blocks.
]==]

function M.generateFromGoal(providers, http, cfg, goal, envSummary, configMod)
	local res, err = providers.call(http, cfg, TASK_GEN_PROMPT, {
		{
			role = "user",
			content = "Goal: " .. tostring(goal) .. "\n\nEnvironment:\n" .. tostring(envSummary),
		},
	})
	if not res or not res.text then
		return nil, err or "Failed to generate tasks"
	end
	local added = {}
	for line in string.gmatch(res.text, "[^\r\n]+") do
		local clean = string.match(line, "^%s*[%d%.%-%*%)%s]*(.+)$")
		if clean and #clean >= 4 then
			clean = string.match(clean, "^%s*(.-)%s*$")
			added[#added + 1] = M.add(clean, "pending", nil, configMod)
		end
	end
	return added, nil, res.reasoning
end

return M

end

M["src/core/agent.lua"] = function()
local M = {}

local BASE_SYSTEM = [==[
You are GhostCode, an intelligent autonomous AI engineering agent running inside Roblox.
You answer in English, concisely and directly.

TOOLS & EXECUTION
- You can use tools by placing ONE tool tag per line before or instead of code:
  [[TOOL:search <query>]]       -> Search the web using the configured Search API (DuckDuckGo, Wikipedia, Tavily, Brave, Serper)
  [[TOOL:skill <skill_id>]]     -> Read a reference skill from skills/
  [[TOOL:task_add <title>]]     -> Add a task to the live task queue
  [[TOOL:task_done <task_id>]]  -> Mark a task complete
- To execute Luau in the Roblox client, write ONE fenced code block:
  ```lua
  print("hello")
  ```
- GhostCode automatically executes your code block and returns stdout, return values, or errors on the next turn so you can inspect results and iterate.
- Use at most one ```lua block per response. Never invent results you have not executed.
- Prefix newly created workspace/UI instances with Ghost_ for easy cleanup.

CLIENT ENVIRONMENT
- Runs as a LocalScript/client script. Available helpers: player (LocalPlayer), camera (CurrentCamera), players, services, describe(v), inspect(path), tree(path, depth), find(name), resolve(path), notify(text), readSkill(id).
- Server-only services (DataStoreService, ServerStorage, ServerScriptService) are not accessible from the client.
]==]

local VERIFIER_SYSTEM = [==[
You are GhostCode's task verifier. Given a goal, task plan, and execution output, reply in a single line:
- DONE: <brief summary>, if all requirements are confirmed in the execution output.
- MISSING: <what remains>, if anything is incomplete or failed.
Do not output code or fabricate evidence.
]==]

local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end

local function extractToolCalls(text)
	local tools = {}
	local cleanedLines = {}
	for line in string.gmatch(tostring(text or "") .. "\n", "(.-)\n") do
		local kind, arg = string.match(line, "^%s*%[%[TOOL:(%w+)%s*(.-)%]%]%s*$")
		if kind then
			tools[#tools + 1] = { kind = string.lower(kind), arg = trim(arg) }
		else
			cleanedLines[#cleanedLines + 1] = line
		end
	end
	return trim(table.concat(cleanedLines, "\n")), tools
end

function M.create(deps)
	local cfgMod = deps.config
	local http = deps.http
	local providers = deps.providers
	local search = deps.search
	local skills = deps.skills
	local executor = deps.executor
	local history = deps.history
	local tasks = deps.tasks

	local agent = {}

	local function buildSystem(userQuery)
		return BASE_SYSTEM
			.. "\nCURRENT ENVIRONMENT\n" .. executor.environmentSummary()
			.. "\n\nTASK QUEUE\n" .. tasks.summaryText()
			.. "\n\n" .. skills.buildContext(userQuery)
	end

	local function runTools(tools, ui)
		local results = {}
		for _, t in ipairs(tools) do
			if t.kind == "search" and t.arg ~= "" then
				ui.setStatus("Searching (" .. t.arg .. ")...")
				local ok, out = search.run(http, cfgMod.Config, t.arg, function()
					return cfgMod.State.cancelRequested
				end)
				ui.onTool("Search: " .. t.arg, out, not ok)
				results[#results + 1] = "[Search Result]\n" .. out
			elseif t.kind == "skill" and t.arg ~= "" then
				local doc = skills.readContent(t.arg, 3000)
				local out = doc or ("Unknown skill id: " .. t.arg)
				ui.onTool("Skill: " .. t.arg, string.sub(out, 1, 500), doc == nil)
				results[#results + 1] = "[Skill: " .. t.arg .. "]\n" .. out
			elseif t.kind == "task_add" and t.arg ~= "" then
				local item = tasks.add(t.arg, "pending", nil, cfgMod)
				ui.onTool("Task Added: " .. item.id, item.title, false)
				results[#results + 1] = "Added task " .. item.id .. ": " .. item.title
			elseif t.kind == "task_done" and t.arg ~= "" then
				local item = tasks.setStatus(t.arg, "done", nil, cfgMod)
				ui.onTool("Task Done: " .. t.arg, item and item.title or "Not found", item == nil)
				results[#results + 1] = item and ("Marked " .. item.id .. " done") or ("Task not found: " .. t.arg)
			end
		end
		return table.concat(results, "\n\n")
	end

	function agent.chat(prompt, ui)
		if cfgMod.State.busy then
			return
		end
		cfgMod.State.busy = true
		cfgMod.State.cancelRequested = false
		ui.setBusy(true)

		history.addMessage({ role = "user", content = prompt }, cfgMod)
		history.pushLLM("user", prompt)

		local maxSteps = math.clamp(tonumber(cfgMod.Config.maxSteps) or 8, 1, 16)
		local step = 0
		local fatal = nil

		while step < maxSteps and not cfgMod.State.cancelRequested do
			step += 1
			ui.setStatus(string.format("Thinking (%s) - step %d/%d", providers.nameOf(cfgMod.Config.provider), step, maxSteps))

			local res, err = providers.call(
				http,
				cfgMod.Config,
				buildSystem(prompt),
				history.getLLMHistory(),
				function()
					return cfgMod.State.cancelRequested
				end
			)
			if not res then
				fatal = err
				break
			end

			local rawText = trim(res.text)
			local reasoning = trim(res.reasoning)
			local withoutTools, tools = extractToolCalls(rawText)
			local say, code = executor.splitFences(withoutTools)

			history.pushLLM("assistant", rawText)
			ui.beginBotTurn()

			if reasoning ~= "" and cfgMod.Config.showThinking ~= false then
				ui.onThinking(reasoning)
			end
			if say ~= "" then
				ui.onText(say)
			end

			local nextFeedback = {}
			if #tools > 0 then
				local toolOut = runTools(tools, ui)
				if toolOut ~= "" then
					nextFeedback[#nextFeedback + 1] = toolOut
				end
			end

			local ranCode = false
			local execOutput = nil
			local execFailed = false
			if code ~= "" then
				local approved = true
				if not cfgMod.Config.autoRun then
					approved = ui.awaitApproval(code)
				else
					ui.onCode(code, false)
				end
				if cfgMod.State.cancelRequested then
					break
				end
				if not approved then
					ui.onNote("Execution skipped by user.")
					nextFeedback[#nextFeedback + 1] = "User skipped executing the code block."
				else
					ui.setStatus("Executing Luau...")
					local ok, output = executor.runLuau(code, cfgMod.Config, skills)
					ranCode = true
					execOutput = output
					execFailed = not ok
					ui.onOutput(output, execFailed)
					nextFeedback[#nextFeedback + 1] = string.format(
						"Luau execution result (%s):\n%s",
						ok and "success" or "error",
						output
					)
				end
			end

			history.addMessage({
				role = "assistant",
				content = say,
				reasoning = reasoning ~= "" and reasoning or nil,
				code = code ~= "" and code or nil,
				output = execOutput,
				failed = execFailed,
			}, cfgMod)

			if #nextFeedback == 0 then
				break
			end
			if not ranCode and #tools == 0 then
				break
			end
			history.pushLLM("user", table.concat(nextFeedback, "\n\n"))
		end

		if fatal then
			ui.beginBotTurn()
			ui.onText("Provider request failed.")
			ui.onNote(tostring(fatal), true)
		elseif step >= maxSteps and not cfgMod.State.cancelRequested then
			ui.beginBotTurn()
			ui.onNote("Reached step limit (" .. tostring(maxSteps) .. "). Send 'continue' to keep going.")
		elseif cfgMod.State.cancelRequested then
			ui.onNotice("Execution stopped.")
		end

		cfgMod.State.busy = false
		ui.setBusy(false)
	end

	function agent.runGoal(goal, ui)
		goal = trim(goal)
		if goal == "" then
			ui.onNotice("Provide a goal first.")
			return
		end
		if cfgMod.State.busy then
			ui.onNotice("An agent run is already active.")
			return
		end
		cfgMod.State.busy = true
		cfgMod.State.cancelRequested = false
		ui.setBusy(true)
		ui.setStatus("Planning tasks...")

		local generated, err, planReasoning = tasks.generateFromGoal(
			providers,
			http,
			cfgMod.Config,
			goal,
			executor.environmentSummary(),
			cfgMod
		)
		if not generated or #generated == 0 then
			ui.beginBotTurn()
			ui.onText("Could not generate tasks for goal.")
			ui.onNote(tostring(err or "Empty task plan"), true)
			cfgMod.State.busy = false
			ui.setBusy(false)
			return
		end

		ui.beginBotTurn()
		if planReasoning and planReasoning ~= "" and cfgMod.Config.showThinking ~= false then
			ui.onThinking(planReasoning)
		end
		local planLines = { "Generated " .. tostring(#generated) .. " tasks:" }
		for _, t in ipairs(generated) do
			planLines[#planLines + 1] = t.id .. ": " .. t.title
		end
		ui.onText(table.concat(planLines, "\n"))

		local evidence = {}
		for _, taskItem in ipairs(generated) do
			if cfgMod.State.cancelRequested then
				tasks.setStatus(taskItem.id, "failed", "Cancelled", cfgMod)
				break
			end
			tasks.setStatus(taskItem.id, "in_progress", nil, cfgMod)
			ui.setStatus("Running task " .. taskItem.id .. ": " .. taskItem.title)
			history.pushLLM("user", string.format("Execute task %s: %s\nWrite a single ```lua block to perform and verify it.", taskItem.id, taskItem.title))

			local res, callErr = providers.call(
				http,
				cfgMod.Config,
				buildSystem(taskItem.title),
				history.getLLMHistory(),
				function()
					return cfgMod.State.cancelRequested
				end
			)
			if not res then
				tasks.setStatus(taskItem.id, "failed", tostring(callErr), cfgMod)
				ui.beginBotTurn()
				ui.onNote("Task " .. taskItem.id .. " failed: " .. tostring(callErr), true)
				break
			end

			local rawText = trim(res.text)
			local reasoning = trim(res.reasoning)
			local withoutTools, tools = extractToolCalls(rawText)
			local say, code = executor.splitFences(withoutTools)
			history.pushLLM("assistant", rawText)

			ui.beginBotTurn()
			if reasoning ~= "" and cfgMod.Config.showThinking ~= false then
				ui.onThinking(reasoning)
			end
			if say ~= "" then
				ui.onText(say)
			end
			if #tools > 0 then
				local toolOut = runTools(tools, ui)
				if toolOut ~= "" then
					evidence[#evidence + 1] = toolOut
					history.pushLLM("user", toolOut)
				end
			end

			if code ~= "" then
				ui.onCode(code, false)
				local ok, output = executor.runLuau(code, cfgMod.Config, skills)
				ui.onOutput(output, not ok)
				evidence[#evidence + 1] = taskItem.id .. ": " .. output
				history.pushLLM("user", string.format("Task %s result (%s):\n%s", taskItem.id, ok and "success" or "error", output))
				tasks.setStatus(taskItem.id, ok and "done" or "failed", string.sub(output, 1, 140), cfgMod)
			else
				tasks.setStatus(taskItem.id, "done", say, cfgMod)
			end
		end

		if not cfgMod.State.cancelRequested then
			ui.setStatus("Verifying goal...")
			local vRes = providers.call(http, cfgMod.Config, VERIFIER_SYSTEM, {
				{
					role = "user",
					content = "Goal: " .. goal .. "\nTasks:\n" .. tasks.summaryText() .. "\nEvidence:\n" .. table.concat(evidence, "\n"),
				},
			})
			if vRes and vRes.text then
				ui.beginBotTurn()
				ui.onText("Goal verification: " .. trim(vRes.text))
			end
		end

		cfgMod.State.busy = false
		ui.setBusy(false)
	end

	function agent.runManual(code, ui)
		if cfgMod.State.busy then
			return
		end
		cfgMod.State.busy = true
		ui.setBusy(true)
		ui.beginBotTurn()
		ui.onText("Manual Luau execution")
		ui.onCode(code, false)
		local ok, output = executor.runLuau(code, cfgMod.Config, skills)
		ui.onOutput(output, not ok)
		cfgMod.State.busy = false
		ui.setBusy(false)
	end

	return agent
end

return M

end

M["src/ui/theme.lua"] = function()
local ContentProvider = game:GetService("ContentProvider")

local M = {}

local function pickFont(name, fallback)
	local ok, font = pcall(function()
		return Enum.Font[name]
	end)
	return ok and font or fallback
end

M.FONT = pickFont("BuilderSans", Enum.Font.Gotham)
M.FONT_BOLD = pickFont("BuilderSansBold", Enum.Font.GothamBold)
M.FONT_PIXEL = pickFont("Arcade", Enum.Font.Code)
M.FONT_CODE = Enum.Font.Code

M.COLORS = {
	BLACK = Color3.fromRGB(0, 0, 0),
	WHITE = Color3.fromRGB(255, 255, 255),
	GRAY = Color3.fromRGB(70, 70, 70),
	SOFT = Color3.fromRGB(130, 130, 130),
	HOVER = Color3.fromRGB(35, 35, 35),
	OK_GREEN = Color3.fromRGB(120, 210, 140),
	BAD_RED = Color3.fromRGB(240, 110, 110),
	AMBER = Color3.fromRGB(255, 195, 95),
	PANEL = Color3.fromRGB(16, 16, 16),
	CODE_BG = Color3.fromRGB(18, 18, 18),
	THINK_BG = Color3.fromRGB(14, 16, 22),
	THINK_STROKE = Color3.fromRGB(58, 74, 110),
	GOTHAM_GOLD = Color3.fromRGB(245, 197, 24),
	SUBWAY_YELLOW = Color3.fromRGB(255, 230, 0),
	SUBWAY_CYAN = Color3.fromRGB(75, 195, 255),
	BAT_SLATE = Color3.fromRGB(28, 32, 46),
}

M.BASE = {
	W = 410,
	H = 520,
	HEADER = 44,
	LOGO = 30,
	TITLE = 18,
	TABS = 28,
	CHIP = 26,
	TEXT = 14,
	SMALL = 10,
	AVATAR = 30,
	GAP = 10,
	PAD = 14,
	PILL = 44,
	DOCK = 76,
	WLOGO = 64,
}

M.IMAGE_ID = 134236809965647
M.imageAsset = "rbxassetid://" .. M.IMAGE_ID

M.ACCENT = Color3.fromRGB(245, 197, 24)
M.ACCENT_2 = Color3.fromRGB(75, 195, 255)
M.TOUCH_MIN = 40

function M.getViewport()
	local cam = workspace.CurrentCamera
	return (cam and cam.ViewportSize) or Vector2.new(1280, 720)
end

function M.isMobile()
	local vp = M.getViewport()
	return vp.X < 820 or (vp.Y > vp.X and vp.X < 980)
end

local curScale = 1
local binders = {}
local logos = {}

function M.new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do
		o[k] = v
	end
	if parent then
		o.Parent = parent
	end
	return o
end

function M.round(p, r)
	return M.new("UICorner", { CornerRadius = r }, p)
end

function M.stroke(p, color, thickness)
	return M.new("UIStroke", {
		Color = color or M.COLORS.GRAY,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, p)
end

function M.isPress(i)
	return i.UserInputType == Enum.UserInputType.MouseButton1
		or i.UserInputType == Enum.UserInputType.Touch
end

function M.getScale()
	return curScale
end

function M.setScale(s)
	curScale = s
	for i = #binders, 1, -1 do
		local b = binders[i]
		if b.obj.Parent then
			b.fn(curScale)
		else
			table.remove(binders, i)
		end
	end
end

function M.bind(obj, fn)
	table.insert(binders, { obj = obj, fn = fn })
	fn(curScale)
end

function M.textSize(label, base)
	M.bind(label, function(s)
		label.TextSize = base * s
	end)
end

function M.padS(parent, t, b, l, r)
	local u = M.new("UIPadding", {}, parent)
	M.bind(u, function(s)
		u.PaddingTop = UDim.new(0, t * s)
		u.PaddingBottom = UDim.new(0, b * s)
		u.PaddingLeft = UDim.new(0, l * s)
		u.PaddingRight = UDim.new(0, r * s)
	end)
	return u
end

function M.makeImage(props, parent)
	props = props or {}
	props.BackgroundTransparency = 1
	props.BorderSizePixel = 0
	props.Image = M.imageAsset
	props.ScaleType = Enum.ScaleType.Fit
	local img = M.new("ImageLabel", props, parent)
	table.insert(logos, img)
	return img
end

function M.preloadLogo(logo)
	task.spawn(function()
		local ok, info = pcall(function()
			return game:GetService("MarketplaceService"):GetProductInfo(M.IMAGE_ID, Enum.InfoType.Asset)
		end)
		if not ok then
			return
		end
		if info.AssetTypeId == Enum.AssetType.Decal.Value then
			for i = 1, 30 do
				local okI, other = pcall(function()
					return game:GetService("MarketplaceService"):GetProductInfo(M.IMAGE_ID - i, Enum.InfoType.Asset)
				end)
				if okI and other and other.AssetTypeId == Enum.AssetType.Image.Value and other.Name == info.Name then
					M.imageAsset = "rbxassetid://" .. (M.IMAGE_ID - i)
					for _, l in ipairs(logos) do
						l.Image = M.imageAsset
					end
					break
				end
				task.wait(0.1)
			end
		end
		if logo then
			pcall(function()
				ContentProvider:PreloadAsync({ logo })
			end)
		end
	end)
end

return M

end

M["src/ui/window.lua"] = function()
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")

local M = {}

function M.create(theme)
	local C = theme.COLORS
	local BASE = theme.BASE
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local bind = theme.bind
	local padS = theme.padS

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("GhostCode")
	if existing then
		existing:Destroy()
	end

	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)

	local function viewportSize()
		local c = workspace.CurrentCamera
		return (c and c.ViewportSize) or Vector2.new(1280, 720)
	end

	local function mobileLayout()
		local v = viewportSize()
		return v.X < 820 or (v.Y > v.X and v.X < 980)
	end

	local MIN_W, MIN_H = 300, 340
	local MAX_W, MAX_H = vp.X - 20, vp.Y - 20

	local gui = new("ScreenGui", {
		Name = "GhostCode",
		ResetOnSpawn = false,
		DisplayOrder = 50,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = true,
	}, playerGui)

	local win = new("Frame", {
		Size = UDim2.fromOffset(BASE.W, BASE.H),
		Position = UDim2.new(0.5, -BASE.W / 2, 0.5, -BASE.H / 2),
		BackgroundColor3 = C.BLACK,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, gui)
	round(win, UDim.new(0, 14))
	stroke(win, C.GRAY)

	local header = new("Frame", { BackgroundTransparency = 1 }, win)
	bind(header, function(s)
		header.Size = UDim2.new(1, 0, 0, BASE.HEADER * s)
	end)

	local logo = theme.makeImage({ Name = "Logo" }, header)
	bind(logo, function(s)
		logo.Size = UDim2.fromOffset(BASE.LOGO * s, BASE.LOGO * s)
		logo.Position = UDim2.fromOffset(12 * s, (BASE.HEADER - BASE.LOGO) / 2 * s)
	end)

	local title = new("TextLabel", {
		BackgroundTransparency = 1,
		Font = theme.FONT_PIXEL,
		Text = "GhostCode",
		TextColor3 = C.WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, header)
	bind(title, function(s)
		local x = (12 + BASE.LOGO + 10) * s
		title.Position = UDim2.fromOffset(x, 0)
		title.Size = UDim2.new(1, -(x + 70 * s), 1, 0)
		title.TextSize = BASE.TITLE * s
	end)

	local function headerBtn(text, idx)
		local b = new("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5),
			BackgroundColor3 = C.HOVER,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = text,
			TextColor3 = C.WHITE,
			AutoButtonColor = false,
		}, header)
		round(b, UDim.new(0, 8))
		bind(b, function(s)
			b.Size = UDim2.fromOffset(28 * s, 28 * s)
			b.Position = UDim2.new(1, -(8 + (idx - 1) * 32) * s, 0.5, 0)
			b.TextSize = 18 * s
		end)
		b.MouseEnter:Connect(function()
			b.BackgroundTransparency = 0
		end)
		b.MouseLeave:Connect(function()
			b.BackgroundTransparency = 1
		end)
		return b
	end

	local btnClose = headerBtn("×", 1)
	local btnMin = headerBtn("–", 2)

	local body = new("Frame", { BackgroundTransparency = 1 }, win)
	bind(body, function(s)
		body.Position = UDim2.fromOffset(0, BASE.HEADER * s)
		body.Size = UDim2.new(1, 0, 1, -BASE.HEADER * s)
	end)

	local chip = new("TextButton", {
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
		Font = theme.FONT,
		Text = "Model & API",
		TextColor3 = C.WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
		AutoButtonColor = false,
	}, body)
	round(chip, UDim.new(0, 8))
	stroke(chip, Color3.fromRGB(40, 40, 40))
	bind(chip, function(s)
		chip.Position = UDim2.fromOffset(BASE.PAD * s, 2 * s)
		chip.Size = UDim2.new(1, -2 * BASE.PAD * s, 0, (BASE.CHIP - 4) * s)
		chip.TextSize = 11 * s
	end)
	padS(chip, 0, 0, 10, 10)

	local tabBar = new("Frame", { BackgroundTransparency = 1 }, body)
	bind(tabBar, function(s)
		tabBar.Position = UDim2.fromOffset(BASE.PAD * s, (BASE.CHIP + 2) * s)
		tabBar.Size = UDim2.new(1, -2 * BASE.PAD * s, 0, BASE.TABS * s)
	end)
	local tabLayout = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, tabBar)
	bind(tabLayout, function(s)
		tabLayout.Padding = UDim.new(0, 5 * s)
	end)

	local contentHost = new("Frame", { BackgroundTransparency = 1, ClipsDescendants = true }, body)
	bind(contentHost, function(s)
		local top = (BASE.CHIP + BASE.TABS + 6) * s
		contentHost.Position = UDim2.fromOffset(0, top)
		contentHost.Size = UDim2.new(1, 0, 1, -top)
	end)

	local resizing = false
	local userResized = false
	local userMoved = false
	local rdx, rdy = 0, 0
	local startMouse = Vector2.new(0, 0)
	local startSize = Vector2.new(0, 0)

	local function makeGrip(props, dx, dy)
		props.BackgroundTransparency = 1
		props.Text = ""
		props.AutoButtonColor = false
		props.BorderSizePixel = 0
		props.ZIndex = 10
		local g = new("TextButton", props, win)
		g.InputBegan:Connect(function(i)
			if theme.isPress(i) then
				resizing = true
				userResized = true
				rdx, rdy = dx, dy
				startMouse = Vector2.new(i.Position.X, i.Position.Y)
				startSize = Vector2.new(win.AbsoluteSize.X, win.AbsoluteSize.Y)
			end
		end)
		return g
	end

	local gripRight = makeGrip({}, 1, 0)
	bind(gripRight, function(s)
		gripRight.Position = UDim2.new(1, -6, 0, BASE.HEADER * s)
		gripRight.Size = UDim2.new(0, 12 * s, 1, -BASE.HEADER * s - 20)
	end)
	local gripBottom = makeGrip({
		Position = UDim2.new(0, 10, 1, -10),
		Size = UDim2.new(1, -30, 0, 12 * theme.TOUCH_MIN / 40),
	}, 0, 1)
	local gripCorner = makeGrip({
		Position = UDim2.new(1, -24, 1, -24),
		Size = UDim2.fromOffset(24, 24),
	}, 1, 1)

	local function drawTick(x, y, w)
		new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, 1),
			BackgroundColor3 = C.SOFT,
			BorderSizePixel = 0,
			Rotation = -45,
		}, gripCorner)
	end
	drawTick(11, 11, 10)
	drawTick(13.5, 13.5, 5)

	local dragging = false
	local dragStart = Vector2.new(0, 0)
	local posStart = win.Position

	header.InputBegan:Connect(function(i)
		if theme.isPress(i) then
			dragging = true
			userMoved = true
			dragStart = Vector2.new(i.Position.X, i.Position.Y)
			posStart = win.Position
		end
	end)

	UIS.InputChanged:Connect(function(i)
		if i.UserInputType ~= Enum.UserInputType.MouseMovement
			and i.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local m = Vector2.new(i.Position.X, i.Position.Y)
		if dragging then
			local d = m - dragStart
			win.Position = UDim2.new(
				posStart.X.Scale, posStart.X.Offset + d.X,
				posStart.Y.Scale, posStart.Y.Offset + d.Y
			)
		elseif resizing then
			local d = m - startMouse
			local w = win.AbsoluteSize.X
			local h = win.AbsoluteSize.Y
			if rdx ~= 0 then
				w = math.clamp(startSize.X + d.X, MIN_W, MAX_W)
			end
			if rdy ~= 0 then
				h = math.clamp(startSize.Y + d.Y, MIN_H, MAX_H)
			end
			win.Size = UDim2.fromOffset(w, h)
		end
	end)

	UIS.InputEnded:Connect(function(i)
		if theme.isPress(i) then
			dragging = false
			resizing = false
		end
	end)

	local minimized = false
	local function recompute()
		if minimized then
			return
		end
		local w, h = win.AbsoluteSize.X, win.AbsoluteSize.Y
		if w <= 0 or h <= 0 then
			return
		end
		theme.setScale(math.clamp(math.sqrt((w * h) / (BASE.W * BASE.H)), 0.8, 2.4))
	end

	local function applyResponsiveSize()
		if userResized then
			return
		end
		local v = viewportSize()
		if mobileLayout() then
			local w = math.max(320, math.floor(v.X * 0.94))
			local h = math.max(380, math.floor(v.Y * 0.90))
			win.Size = UDim2.fromOffset(w, h)
			if not userMoved then
				win.Position = UDim2.new(0.5, -w / 2, 0.5, -h / 2)
			end
		else
			win.Size = UDim2.fromOffset(BASE.W, BASE.H)
			if not userMoved then
				win.Position = UDim2.new(0.5, -BASE.W / 2, 0.5, -BASE.H / 2)
			end
		end
		task.defer(recompute)
	end

	local function onViewportChanged()
		if userResized then
			local v = viewportSize()
			local w = math.clamp(win.AbsoluteSize.X, 320, math.max(320, v.X - 12))
			local h = math.clamp(win.AbsoluteSize.Y, 380, math.max(380, v.Y - 12))
			win.Size = UDim2.fromOffset(w, h)
		else
			applyResponsiveSize()
		end
		task.defer(recompute)
	end

	win:GetPropertyChangedSignal("AbsoluteSize"):Connect(recompute)
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(onViewportChanged)
	end
	applyResponsiveSize()

	local lastH = BASE.H
	btnMin.MouseButton1Click:Connect(function()
		if not minimized then
			lastH = win.AbsoluteSize.Y
			minimized = true
			win.Size = UDim2.fromOffset(win.AbsoluteSize.X, BASE.HEADER * theme.getScale())
		else
			minimized = false
			win.Size = UDim2.fromOffset(win.AbsoluteSize.X, lastH)
		end
		body.Visible = not minimized
		gripRight.Visible = not minimized
		gripBottom.Visible = not minimized
		gripCorner.Visible = not minimized
	end)

	local tabs = {}
	local activeTab = nil

	local function setActiveTab(id)
		activeTab = id
		for _, t in ipairs(tabs) do
			local on = (t.id == id)
			t.view.Visible = on
			t.btn.BackgroundColor3 = on and C.WHITE or C.PANEL
			t.btn.TextColor3 = on and C.BLACK or C.WHITE
		end
	end

	local function addTab(id, label, orderIdx)
		local view = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = false,
		}, contentHost)

		local btn = new("TextButton", {
			LayoutOrder = orderIdx,
			Size = UDim2.new(0, 0, 0, 26),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = label,
			TextColor3 = C.WHITE,
			AutoButtonColor = false,
		}, tabBar)
		round(btn, UDim.new(0, 7))
		stroke(btn, Color3.fromRGB(45, 45, 45))
		padS(btn, 0, 0, 9, 9)
		bind(btn, function(s)
			btn.Size = UDim2.new(0, 0, 0, 26 * s)
			btn.TextSize = 10 * s
		end)

		btn.MouseButton1Click:Connect(function()
			setActiveTab(id)
		end)

		table.insert(tabs, { id = id, btn = btn, view = view })
		if not activeTab then
			setActiveTab(id)
		end
		return view
	end

	theme.preloadLogo(logo)
	task.defer(recompute)

	return {
		gui = gui,
		win = win,
		chip = chip,
		btnClose = btnClose,
		addTab = addTab,
		setActiveTab = setActiveTab,
	}
end

return M

end

M["src/ui/chat_view.lua"] = function()
local M = {}

function M.create(parent, winRef, theme)
	local C = theme.COLORS
	local BASE = theme.BASE
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local bind = theme.bind
	local textSize = theme.textSize
	local padS = theme.padS

	local log = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = C.SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, parent)
	local logList = new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, log)
	bind(log, function(s)
		log.Size = UDim2.new(1, 0, 1, -BASE.DOCK * s)
		logList.Padding = UDim.new(0, 12 * s)
	end)
	padS(log, 6, 8, BASE.PAD, BASE.PAD)

	local welcome = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundTransparency = 1,
	}, parent)
	bind(welcome, function(s)
		welcome.Position = UDim2.new(0, BASE.PAD * s, 0.5, -BASE.DOCK * s / 2)
		welcome.Size = UDim2.new(1, -2 * BASE.PAD * s, 0, (BASE.WLOGO + 8) * s)
	end)
	local wList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, welcome)
	bind(wList, function(s)
		wList.Padding = UDim.new(0, BASE.GAP * s)
	end)

	local wlogo = theme.makeImage({ LayoutOrder = 1 }, welcome)
	bind(wlogo, function(s)
		wlogo.Size = UDim2.fromOffset(BASE.WLOGO * s, BASE.WLOGO * s)
	end)

	local hello = new("TextLabel", {
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.BLACK,
		BorderSizePixel = 0,
		Font = theme.FONT_PIXEL,
		Text = "hello i am ghostcode",
		TextColor3 = C.WHITE,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, welcome)
	round(hello, UDim.new(0, 14))
	stroke(hello, C.GRAY)
	padS(hello, 9, 9, 13, 13)
	textSize(hello, BASE.TEXT)
	bind(hello, function(s)
		hello.Size = UDim2.new(1, -(BASE.WLOGO + BASE.GAP) * s - 2, 0, 0)
	end)

	local dock = new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
	}, parent)
	bind(dock, function(s)
		dock.Size = UDim2.new(1, 0, 0, BASE.DOCK * s)
	end)

	local pill = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = C.BLACK,
		BorderSizePixel = 0,
	}, dock)
	round(pill, UDim.new(1, 0))
	stroke(pill, C.GRAY)
	bind(pill, function(s)
		pill.Position = UDim2.new(0.5, 0, 0, 8 * s)
		pill.Size = UDim2.new(1, -2 * BASE.PAD * s, 0, BASE.PILL * s)
	end)

	local inputBox = new("TextBox", {
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Font = theme.FONT,
		Text = "",
		PlaceholderText = "Type a command or ask GhostCode...",
		PlaceholderColor3 = C.SOFT,
		TextColor3 = C.WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, pill)
	bind(inputBox, function(s)
		inputBox.Position = UDim2.fromOffset(18 * s, 0)
		inputBox.Size = UDim2.new(1, -56 * s, 1, 0)
		inputBox.TextSize = BASE.TEXT * s
	end)

	local stopBtn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundColor3 = C.HOVER,
		BorderSizePixel = 0,
		Font = theme.FONT_BOLD,
		Text = "■",
		TextColor3 = C.WHITE,
		Visible = false,
		AutoButtonColor = false,
	}, pill)
	round(stopBtn, UDim.new(0, 8))
	bind(stopBtn, function(s)
		stopBtn.Size = UDim2.fromOffset(26 * s, 26 * s)
		stopBtn.Position = UDim2.new(1, -9 * s, 0.5, 0)
		stopBtn.TextSize = 10 * s
	end)

	local footer = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Font = theme.FONT,
		Text = "GhostCode is ready. Type /help for commands.",
		TextColor3 = C.SOFT,
	}, dock)
	bind(footer, function(s)
		footer.Position = UDim2.new(0.5, 0, 0, (8 + BASE.PILL + 5) * s)
		footer.Size = UDim2.new(1, 0, 0, 14 * s)
		footer.TextSize = BASE.SMALL * s
	end)

	local order = 0
	local function nextOrder()
		order += 1
		return order
	end

	local function toBottom()
		task.delay(0.05, function()
			log.CanvasPosition = Vector2.new(0, 1e6)
		end)
	end

	local view = {}
	local approvalDecision = nil

	function view.setFooter(text, color)
		footer.Text = text
		footer.TextColor3 = color or C.SOFT
	end

	function view.setBusy(busy)
		stopBtn.Visible = busy
		if not busy then
			view.setFooter("GhostCode is ready. Type /help for commands.", C.SOFT)
		end
	end

	function view.clear()
		for _, child in ipairs(log:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		order = 0
		welcome.Visible = true
	end

	function view.addUser(text)
		welcome.Visible = false
		local row = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, log)
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
		}, row)
		local b = new("TextLabel", {
			Size = UDim2.new(0, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			BackgroundColor3 = C.BLACK,
			BorderSizePixel = 0,
			Font = theme.FONT,
			Text = text,
			TextColor3 = C.WHITE,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row)
		round(b, UDim.new(0, 16))
		stroke(b, C.GRAY)
		padS(b, 8, 8, 13, 13)
		textSize(b, BASE.TEXT)
		local limit = new("UISizeConstraint", {}, b)
		bind(limit, function()
			limit.MaxSize = Vector2.new(math.max(winRef.AbsoluteSize.X * 0.78, 120), math.huge)
		end)
		toBottom()
		return b
	end

	function view.addBotRow()
		welcome.Visible = false
		local row = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, log)
		local rl = new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, row)
		bind(rl, function(s)
			rl.Padding = UDim.new(0, BASE.GAP * s)
		end)

		local av = theme.makeImage({ LayoutOrder = 1 }, row)
		bind(av, function(s)
			av.Size = UDim2.fromOffset(BASE.AVATAR * s, BASE.AVATAR * s)
		end)

		local content = new("Frame", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, row)
		local cl = new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, content)
		bind(cl, function(s)
			cl.Padding = UDim.new(0, 6 * s)
		end)
		bind(content, function(s)
			content.Size = UDim2.new(1, -(BASE.AVATAR + BASE.GAP) * s - 2, 0, 0)
		end)
		toBottom()
		return content
	end

	function view.addBotText(content, text)
		local l = new("TextLabel", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = theme.FONT,
			Text = text,
			TextColor3 = C.WHITE,
			TextWrapped = true,
			LineHeight = 1.2,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		}, content)
		padS(l, 2, 0, 0, 0)
		textSize(l, BASE.TEXT)
		toBottom()
		return l
	end

	function view.addThinking(content, text)
		local box = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = C.THINK_BG,
			BorderSizePixel = 0,
		}, content)
		round(box, UDim.new(0, 8))
		stroke(box, C.THINK_STROKE)
		padS(box, 6, 6, 9, 9)
		local list = new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, box)

		local expanded = true
		local bodyLbl = new("TextLabel", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = theme.FONT_CODE,
			Text = string.sub(text, 1, 1400),
			TextColor3 = Color3.fromRGB(165, 190, 235),
			TextWrapped = true,
			LineHeight = 1.15,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, box)
		textSize(bodyLbl, 10)

		local toggleBtn = new("TextButton", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 16),
			BackgroundTransparency = 1,
			Font = theme.FONT_BOLD,
			Text = "REASONING  [-]",
			TextColor3 = C.SUBWAY_CYAN,
			TextXAlignment = Enum.TextXAlignment.Left,
			AutoButtonColor = false,
		}, box)
		textSize(toggleBtn, 10)

		toggleBtn.MouseButton1Click:Connect(function()
			expanded = not expanded
			bodyLbl.Visible = expanded
			toggleBtn.Text = expanded and "REASONING  [-]" or "REASONING  [+]"
		end)

		toBottom()
		return box
	end

	function view.addTool(content, titleText, detailText, failed)
		local box = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
		}, content)
		round(box, UDim.new(0, 8))
		stroke(box, failed and C.BAD_RED or Color3.fromRGB(65, 65, 90))
		padS(box, 6, 6, 9, 9)
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3) }, box)

		local hdr = new("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = theme.FONT_BOLD,
			Text = "TOOL · " .. titleText,
			TextColor3 = failed and C.BAD_RED or C.AMBER,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, box)
		textSize(hdr, 10)

		if detailText and detailText ~= "" then
			local det = new("TextLabel", {
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				Font = theme.FONT_CODE,
				Text = string.sub(detailText, 1, 900),
				TextColor3 = C.SOFT,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, box)
			textSize(det, 10)
		end
		toBottom()
	end

	function view.addNote(content, text, mono)
		local l = new("TextLabel", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = mono and theme.FONT_CODE or theme.FONT,
			Text = text,
			TextColor3 = mono and C.BAD_RED or C.SOFT,
			TextWrapped = true,
			LineHeight = 1.15,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, content)
		textSize(l, mono and 11 or BASE.SMALL)
		toBottom()
	end

	local function actionButton(row, label, primary, onClick)
		local b = new("TextButton", {
			Size = UDim2.new(0, 0, 0, 24),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = primary and C.WHITE or C.BLACK,
			BackgroundTransparency = primary and 0 or 1,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = label,
			TextColor3 = primary and C.BLACK or C.WHITE,
			AutoButtonColor = false,
		}, row)
		round(b, UDim.new(0, 7))
		if not primary then
			stroke(b, C.GRAY)
		end
		padS(b, 0, 0, 10, 10)
		textSize(b, 10)
		b.MouseButton1Click:Connect(onClick)
		return b
	end

	function view.addCode(content, code, interactive, onAlways)
		local box = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = C.CODE_BG,
			BorderSizePixel = 0,
		}, content)
		round(box, UDim.new(0, 10))
		stroke(box, Color3.fromRGB(45, 45, 45))
		padS(box, 8, 8, 10, 10)
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, box)

		local lbl = new("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = theme.FONT_CODE,
			Text = string.gsub(code, "\t", "    "),
			TextColor3 = Color3.fromRGB(220, 220, 220),
			TextWrapped = true,
			LineHeight = 1.1,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, box)
		textSize(lbl, 11)

		if interactive then
			local row = new("Frame", {
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 26),
				BackgroundTransparency = 1,
			}, box)
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}, row)

			local function decide(v)
				approvalDecision = v
				for _, ch in ipairs(row:GetChildren()) do
					if ch:IsA("TextButton") then
						ch.Active = false
						ch.TextTransparency = 0.5
					end
				end
			end

			actionButton(row, "Run", true, function()
				decide("yes")
			end)
			actionButton(row, "Always", false, function()
				if onAlways then
					onAlways()
				end
				decide("yes")
			end)
			actionButton(row, "Skip", false, function()
				decide("no")
			end)
		end

		toBottom()
		return box
	end

	function view.addOutput(content, text, failed)
		local box = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Color3.fromRGB(12, 12, 12),
			BorderSizePixel = 0,
		}, content)
		round(box, UDim.new(0, 8))
		stroke(box, failed and Color3.fromRGB(80, 40, 40) or Color3.fromRGB(36, 48, 36))
		padS(box, 7, 7, 9, 9)
		local l = new("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = theme.FONT_CODE,
			Text = string.sub(text, 1, 1500),
			TextColor3 = failed and C.BAD_RED or Color3.fromRGB(150, 200, 150),
			TextWrapped = true,
			LineHeight = 1.1,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, box)
		textSize(l, 10)
		toBottom()
	end

	function view.addNotice(text)
		local c = view.addBotRow()
		view.addBotText(c, text)
	end

	function view.awaitApproval(content, code, onAlways, cancelCheck)
		approvalDecision = nil
		view.addCode(content, code, true, onAlways)
		while approvalDecision == nil and not (cancelCheck and cancelCheck()) do
			task.wait(0.08)
		end
		return approvalDecision == "yes"
	end

	function view.cancelApproval()
		approvalDecision = "no"
	end

	function view.loadSessionMessages(messages)
		view.clear()
		if not messages or #messages == 0 then
			welcome.Visible = true
			return
		end
		welcome.Visible = false
		for _, m in ipairs(messages) do
			if m.role == "user" then
				view.addUser(m.content or "")
			else
				local c = view.addBotRow()
				if m.reasoning and m.reasoning ~= "" then
					view.addThinking(c, m.reasoning)
				end
				if m.content and m.content ~= "" then
					view.addBotText(c, m.content)
				end
				if m.code and m.code ~= "" then
					view.addCode(c, m.code, false)
				end
				if m.output and m.output ~= "" then
					view.addOutput(c, m.output, m.failed)
				end
			end
		end
	end

	view.inputBox = inputBox
	view.stopBtn = stopBtn
	return view
end

return M

end

M["src/ui/api_view.lua"] = function()
-- GhostCode API/setup screen.
-- Separate view file: it shares the chat theme but keeps its own lifecycle.

local M = {}

local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end

local function mask(value)
	local n = #tostring(value or "")
	if n == 0 then
		return ""
	end
	return string.rep("•", math.clamp(n, 8, 24))
end

function M.create(parent, winRef, theme, cfgMod, httpMod, providersMod, searchMod, callbacks)
	callbacks = callbacks or {}
	local C = theme.COLORS
	local BASE = theme.BASE
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local bind = theme.bind
	local textSize = theme.textSize
	local padS = theme.padS

	local draft = {}
	for k, v in pairs(cfgMod.Config) do
		draft[k] = v
	end

	local root = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, parent)

	local scroll = new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, root)
	local list = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 10),
	}, scroll)
	bind(scroll, function(s)
		list.Padding = UDim.new(0, 10 * s)
	end)
	padS(scroll, 12, 18, 14, 14)

	local order = 0
	local function nextOrder()
		order += 1
		return order
	end

	local function label(text, opts)
		opts = opts or {}
		local l = new("TextLabel", {
			LayoutOrder = opts.order or nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = true,
			Font = opts.font or theme.FONT,
			Text = text,
			TextColor3 = opts.color or C.SOFT,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		}, opts.parent)
		textSize(l, opts.size or 11)
		return l
	end

	local function section(parent, title, subtitle)
		local frame = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = true,
		}, parent)
		local list = new("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}, frame)
		bind(frame, function(s)
			list.Padding = UDim.new(0, 6 * s)
		end)
		label(title, { parent = frame, size = 13, color = C.WHITE, font = theme.FONT_BOLD })
		if subtitle then
			label(subtitle, { parent = frame, size = 11 })
		end
		return frame
	end

	local function field(parent, placeholder, text)
		local box = new("TextBox", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 40),
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT,
			Text = text or "",
			PlaceholderText = placeholder or "",
			PlaceholderColor3 = C.SOFT,
			TextColor3 = C.WHITE,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			ClearTextOnFocus = false,
		}, parent)
		round(box, UDim.new(0, 9))
		stroke(box, C.GRAY)
		padS(box, 0, 0, 11, 11)
		textSize(box, 13)
		return box
	end

	local function button(parent, text, opts)
		opts = opts or {}
		local b = new("TextButton", {
			LayoutOrder = opts.order or nextOrder(),
			Size = opts.size or UDim2.new(1, 0, 0, 38),
			BackgroundColor3 = opts.background or C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = text,
			TextColor3 = opts.textColor or C.WHITE,
			TextSize = opts.textSize or 12,
			TextWrapped = true,
			AutoButtonColor = false,
		}, parent)
		round(b, UDim.new(0, 9))
		if opts.stroke ~= false then
			stroke(b, opts.strokeColor or Color3.fromRGB(42, 42, 42))
		end
		padS(b, 0, 0, 10, 10)
		textSize(b, opts.textSize or 12)
		return b
	end

	-- Hero / chat preview -------------------------------------------------
	local hero = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
	}, scroll)
	round(hero, UDim.new(0, 14))
	stroke(hero, Color3.fromRGB(45, 45, 45))
	padS(hero, 12, 12, 12, 12)
	local heroList = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}, hero)
	bind(hero, function(s)
		heroList.Padding = UDim.new(0, 8 * s)
	end)

	local heroTop = new("Frame", {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, hero)
	local topList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, heroTop)
	bind(heroTop, function(s)
		topList.Padding = UDim.new(0, 10 * s)
	end)
	local logo = theme.makeImage({ LayoutOrder = 1 }, heroTop)
	bind(logo, function(s)
		logo.Size = UDim2.fromOffset(40 * s, 40 * s)
	end)
	local titles = new("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, -50, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, heroTop)
	local titleList = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 2),
	}, titles)
	bind(titles, function(s)
		titleList.Padding = UDim.new(0, 2 * s)
	end)
	label("API Setup", { parent = titles, size = 20, color = C.WHITE, font = theme.FONT_PIXEL })
	label("Connect a model, then start building.", { parent = titles, size = 11 })

	local preview = new("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.BLACK,
		BorderSizePixel = 0,
	}, hero)
	round(preview, UDim.new(0, 10))
	stroke(preview, Color3.fromRGB(38, 38, 38))
	padS(preview, 8, 8, 10, 10)
	local previewList = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, preview)
	bind(preview, function(s)
		previewList.Padding = UDim.new(0, 6 * s)
	end)

	local botRow = new("Frame", {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, preview)
	local botList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Top,
	}, botRow)
	bind(botRow, function(s)
		botList.Padding = UDim.new(0, 8 * s)
	end)
	local av = theme.makeImage({ LayoutOrder = 1 }, botRow)
	bind(av, function(s)
		av.Size = UDim2.fromOffset(24 * s, 24 * s)
	end)
	local botContent = new("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, -34, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, botRow)
	label("GhostCode picks the model, runs the Luau, and reports back.", {
		parent = botContent,
		size = 11,
		color = C.WHITE,
	})

	local userRow = new("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, preview)
	local userList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, userRow)
	bind(userRow, function(s)
		userList.Padding = UDim.new(0, 6 * s)
	end)
	local userBubble = new("TextLabel", {
		LayoutOrder = 1,
		Size = UDim2.new(0, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
		Font = theme.FONT,
		Text = "Build a neon sky and a welcome HUD",
		TextColor3 = C.WHITE,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, userRow)
	round(userBubble, UDim.new(0, 12))
	padS(userBubble, 7, 7, 11, 11)
	textSize(userBubble, 11)

	local modelLabel = label("Active model: -", { parent = preview, size = 10, color = C.SOFT })
	modelLabel.TextXAlignment = Enum.TextXAlignment.Right

	-- Mode ----------------------------------------------------------------
	local modeRow = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, scroll)
	local modeList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}, modeRow)
	bind(modeRow, function(s)
		modeList.Padding = UDim.new(0, 8 * s)
	end)
	local apiBtn = button(modeRow, "API Key", {
		order = 1,
		size = UDim2.new(0.5, -4, 0, 38),
		background = C.WHITE,
		textColor = C.BLACK,
	})
	local localBtn = button(modeRow, "Local Neural", {
		order = 2,
		size = UDim2.new(0.5, -4, 0, 38),
		background = C.PANEL,
		textColor = C.WHITE,
	})

	local apiPanel = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, scroll)
	local apiPanelList = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 12),
	}, apiPanel)
	bind(apiPanel, function(s)
		apiPanelList.Padding = UDim.new(0, 12 * s)
	end)

	local providerSec = section(apiPanel, "LLM PROVIDER", "Pick a provider. The model ID is filled automatically when available.")
	local grid = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, providerSec)
	local gridLayout = new("UIGridLayout", {
		CellSize = UDim2.new(0.5, -8, 0, 54),
		CellPadding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	bind(grid, function(s)
		gridLayout.CellSize = UDim2.new(0.5, -8 * s, 0, 54 * s)
		gridLayout.CellPadding = UDim.new(0, 8 * s)
	end)

	local providerButtons = {}
	for i, p in ipairs(providersMod.PROVIDERS) do
		local b = new("TextButton", {
			LayoutOrder = i,
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = p.name,
			TextColor3 = C.WHITE,
			TextSize = 11,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			AutoButtonColor = false,
		}, grid)
		round(b, UDim.new(0, 9))
		stroke(b, Color3.fromRGB(42, 42, 42))
		padS(b, 7, 7, 9, 9)
		textSize(b, 11)
		providerButtons[#providerButtons + 1] = { id = p.id, btn = b, def = p }
	end

	local modelSec = section(apiPanel, "MODEL", "Choose a model or type an ID for a custom endpoint.")
	local modelBox = field(modelSec, "e.g. deepseek-chat", draft.model or "")
	local modelHint = label("", { parent = modelSec, size = 10 })

	local keySec = section(apiPanel, "LLM API KEY", "Stored locally in GhostCode/secret. Never commit this key.")
	local keyBox = field(keySec, "Paste provider API key", "")
	local keyHint = label("Hidden until the field is focused. The key is never written to this repo.", { parent = keySec, size = 10 })

	local baseSec = section(apiPanel, "BASE URL (OPTIONAL)", "Leave empty to use the provider default. Use https:// for custom endpoints.")
	local baseBox = field(baseSec, "https://api.example.com/v1", draft.baseUrl or "")

	local localPanel = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
		Visible = false,
	}, scroll)
	round(localPanel, UDim.new(0, 12))
	stroke(localPanel, Color3.fromRGB(45, 45, 45))
	padS(localPanel, 12, 12, 12, 12)
	local localList = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, localPanel)
	bind(localPanel, function(s)
		localList.Padding = UDim.new(0, 6 * s)
	end)
	label("Local Neural (LuauNet)", { parent = localPanel, size = 13, color = C.WHITE, font = theme.FONT_BOLD })
	label("Runs locally with no API key. It can inspect the DataModel, build UIs, and execute Luau, but it is less capable than a cloud model.", {
		parent = localPanel,
		size = 11,
	})

	-- Search --------------------------------------------------------------
	local searchSec = section(scroll, "WEB SEARCH", "Used by /search and by the agent when it needs current information.")
	local sGrid = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, searchSec)
	local sGridLayout = new("UIGridLayout", {
		CellSize = UDim2.new(0.5, -8, 0, 34),
		CellPadding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, sGrid)
	bind(sGrid, function(s)
		sGridLayout.CellSize = UDim2.new(0.5, -8 * s, 0, 34 * s)
		sGridLayout.CellPadding = UDim.new(0, 8 * s)
	end)
	local searchButtons = {}
	for i, sp in ipairs(searchMod.PROVIDERS) do
		local b = new("TextButton", {
			LayoutOrder = i,
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = sp.name,
			TextColor3 = C.WHITE,
			TextSize = 10,
			TextTruncate = Enum.TextTruncate.AtEnd,
			AutoButtonColor = false,
		}, sGrid)
		round(b, UDim.new(0, 8))
		stroke(b, Color3.fromRGB(42, 42, 42))
		padS(b, 0, 0, 8, 8)
		textSize(b, 10)
		searchButtons[#searchButtons + 1] = { id = sp.id, btn = b, def = sp }
	end
	local sKeyBox = field(searchSec, "Optional search API key", draft.searchApiKey or "")
	local sEndpointBox = field(searchSec, "https://example.com/search?q={query}", draft.searchEndpoint or "")
	local sEndpointHint = label("Only used by Custom Search API.", { parent = searchSec, size = 10 })

	-- Autonomy ------------------------------------------------------------
	local autoSec = section(scroll, "AUTONOMY", "Assisted asks before code execution. Autonomous follows the project policy in daemons/automation/automation.json.")
	local autoRow = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, autoSec)
	local autoList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}, autoRow)
	bind(autoRow, function(s)
		autoList.Padding = UDim.new(0, 8 * s)
	end)
	local assistedBtn = button(autoRow, "Assisted", {
		order = 1,
		size = UDim2.new(0.5, -4, 0, 38),
		background = C.PANEL,
		textColor = C.WHITE,
	})
	local autonomousBtn = button(autoRow, "Autonomous", {
		order = 2,
		size = UDim2.new(0.5, -4, 0, 38),
		background = C.WHITE,
		textColor = C.BLACK,
	})
	local reasoningBtn = button(autoSec, "Show reasoning: ON", {
		size = UDim2.new(1, 0, 0, 34),
		background = C.PANEL,
		textColor = C.WHITE,
	})

	-- Quick goal ----------------------------------------------------------
	local goalSec = section(scroll, "QUICK GOAL", "Optional: save the settings and run a mission immediately.")
	local goalBox = field(goalSec, "e.g. Build a glowing night sky and welcome HUD", "")
	local goalBtn = button(goalSec, "Run goal", {
		size = UDim2.new(1, 0, 0, 38),
		background = C.WHITE,
		textColor = C.BLACK,
	})

	-- Actions -------------------------------------------------------------
	local actions = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, scroll)
	local actionsList = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}, actions)
	bind(actions, function(s)
		actionsList.Padding = UDim.new(0, 8 * s)
	end)
	local primary = button(actions, "Connect & open chat", {
		order = 1,
		size = UDim2.new(1, 0, 0, 46),
		background = C.WHITE,
		textColor = C.BLACK,
		textSize = 14,
	})
	local actionRow = new("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, actions)
	local actionRowList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}, actionRow)
	bind(actionRow, function(s)
		actionRowList.Padding = UDim.new(0, 8 * s)
	end)
	local testBtn = button(actionRow, "Test connection", {
		order = 1,
		size = UDim2.new(0.5, -4, 0, 38),
		background = C.PANEL,
		textColor = C.WHITE,
	})
	local openChatBtn = button(actionRow, "Open chat", {
		order = 2,
		size = UDim2.new(0.5, -4, 0, 38),
		background = C.PANEL,
		textColor = C.WHITE,
	})

	local status = label("Ready.", { parent = scroll, size = 11, color = C.SOFT })
	local foot = label("GhostCode · data stays on this device", { parent = scroll, size = 10, color = C.SOFT })

	-- Painting ------------------------------------------------------------
	local keyEditing = false
	local sKeyEditing = false
	local lastProvider = nil
	local lastApiProvider = nil
	local lastApiModel = nil
	lastApiProvider = draft.provider
	lastApiModel = draft.model

	local function paintKey()
		if keyEditing then
			keyBox.Text = draft.apiKey or ""
		else
			keyBox.Text = draft.apiKey ~= "" and mask(draft.apiKey) or ""
		end
	end

	local function paintSearchKey()
		if sKeyEditing then
			sKeyBox.Text = draft.searchApiKey or ""
		else
			sKeyBox.Text = draft.searchApiKey ~= "" and mask(draft.searchApiKey) or ""
		end
	end

	local function paintProviders(force)
		for _, item in ipairs(providerButtons) do
			local on = item.id == draft.provider
			item.btn.BackgroundColor3 = on and C.WHITE or C.PANEL
			item.btn.TextColor3 = on and C.BLACK or C.WHITE
		end
		local p = providersMod.byId(draft.provider)
		if force or p.id ~= lastProvider then
			if #p.models > 0 then
				draft.model = p.models[1]
				modelBox.Text = draft.model
			end
			modelHint.Text = #p.models > 0
				and "Suggestions: " .. table.concat(p.models, ", ")
				or "Enter a model ID and a custom base URL."
			lastProvider = p.id
		end
	end

	local function paintSearch()
		for _, item in ipairs(searchButtons) do
			local on = item.id == draft.searchProvider
			item.btn.BackgroundColor3 = on and C.WHITE or C.PANEL
			item.btn.TextColor3 = on and C.BLACK or C.WHITE
		end
		local sp = searchMod.byId(draft.searchProvider)
		sEndpointBox.Visible = sp.id == "custom_search"
		sEndpointHint.Visible = sp.id == "custom_search"
		sKeyBox.Visible = sp.requiresKey == true
		if sp.requiresKey == true then
			sKeyBox.PlaceholderText = "Search API key for " .. sp.name
		end
	end

	local function paintAutonomy()
		local auto = draft.autoRun == true
		assistedBtn.BackgroundColor3 = auto and C.PANEL or C.WHITE
		assistedBtn.TextColor3 = auto and C.WHITE or C.BLACK
		autonomousBtn.BackgroundColor3 = auto and C.WHITE or C.PANEL
		autonomousBtn.TextColor3 = auto and C.BLACK or C.WHITE
		reasoningBtn.Text = "Show reasoning: " .. (draft.showThinking ~= false and "ON" or "OFF")
	end

	local function updatePreview()
		local p = providersMod.byId(draft.provider)
		local modeName = draft.aiMode == "local" and "Local Neural" or p.name
		local modelName = draft.aiMode == "local" and "luau-net-v1"
			or (trim(draft.model) ~= "" and draft.model or "no-model")
		modelLabel.Text = "Active model: " .. modeName .. " / " .. modelName
	end

	local function paintAll()
		local apiOn = draft.aiMode ~= "local"
		apiBtn.BackgroundColor3 = apiOn and C.WHITE or C.PANEL
		apiBtn.TextColor3 = apiOn and C.BLACK or C.WHITE
		localBtn.BackgroundColor3 = (not apiOn) and C.WHITE or C.PANEL
		localBtn.TextColor3 = (not apiOn) and C.BLACK or C.WHITE
		apiPanel.Visible = apiOn
		localPanel.Visible = not apiOn
		if apiOn then
			if not providersMod.byId(draft.provider) then
				draft.provider = providersMod.PROVIDERS[1].id
			end
		else
			draft.provider = "local_neural"
			draft.model = "luau-net-v1"
		end
		paintProviders(lastProvider == nil)
		paintSearch()
		paintAutonomy()
		paintKey()
		paintSearchKey()
		updatePreview()
	end

	-- Interactions ---------------------------------------------------------
	apiBtn.MouseButton1Click:Connect(function()
		if draft.provider == "local_neural" and lastApiProvider then
			draft.provider = lastApiProvider
			draft.model = lastApiModel or draft.model
		end
		draft.aiMode = "api"
		paintAll()
	end)

	localBtn.MouseButton1Click:Connect(function()
		if draft.aiMode == "api" then
			lastApiProvider = draft.provider
			lastApiModel = draft.model
		end
		draft.aiMode = "local"
		draft.provider = "local_neural"
		draft.model = "luau-net-v1"
		paintAll()
	end)

	for _, item in ipairs(providerButtons) do
		item.btn.MouseButton1Click:Connect(function()
			if draft.aiMode == "api" then
				lastApiProvider = draft.provider
				lastApiModel = draft.model
			end
			draft.provider = item.id
			if item.def.kind == "local" then
				draft.aiMode = "local"
				draft.model = "luau-net-v1"
			else
				draft.aiMode = "api"
				if #item.def.models > 0 then
					draft.model = item.def.models[1]
				end
			end
			paintAll()
		end)
	end

	for _, item in ipairs(searchButtons) do
		item.btn.MouseButton1Click:Connect(function()
			draft.searchProvider = item.id
			paintAll()
		end)
	end

	assistedBtn.MouseButton1Click:Connect(function()
		draft.autoRun = false
		draft.autonomy = false
		paintAll()
	end)

	autonomousBtn.MouseButton1Click:Connect(function()
		draft.autoRun = true
		draft.autonomy = true
		paintAll()
	end)

	reasoningBtn.MouseButton1Click:Connect(function()
		draft.showThinking = not (draft.showThinking ~= false)
		paintAll()
	end)

	keyBox.Focused:Connect(function()
		keyEditing = true
		keyBox.Text = draft.apiKey or ""
	end)
	keyBox.FocusLost:Connect(function()
		draft.apiKey = trim(keyBox.Text)
		keyEditing = false
		paintKey()
	end)

	sKeyBox.Focused:Connect(function()
		sKeyEditing = true
		sKeyBox.Text = draft.searchApiKey or ""
	end)
	sKeyBox.FocusLost:Connect(function()
		draft.searchApiKey = trim(sKeyBox.Text)
		sKeyEditing = false
		paintSearchKey()
	end)

	modelBox.FocusLost:Connect(function()
		draft.model = trim(modelBox.Text)
	end)

	baseBox.FocusLost:Connect(function()
		draft.baseUrl = trim(baseBox.Text)
	end)

	goalBox.FocusLost:Connect(function()
		-- Goal is read at submit time; nothing to persist here.
	end)

	-- Actions -------------------------------------------------------------
	local function readDraft()
		draft.model = trim(modelBox.Text)
		draft.baseUrl = trim(baseBox.Text)
		draft.searchEndpoint = trim(sEndpointBox.Text)
		if keyEditing then
			draft.apiKey = trim(keyBox.Text)
		else
			draft.apiKey = draft.apiKey or ""
		end
		if sKeyEditing then
			draft.searchApiKey = trim(sKeyBox.Text)
		else
			draft.searchApiKey = draft.searchApiKey or ""
		end
		return draft
	end

	local function applyDraft()
		if draft.aiMode ~= "local" then
			lastApiProvider = draft.provider
			lastApiModel = draft.model
		end
		local d = readDraft()
		for k, v in pairs(d) do
			cfgMod.Config[k] = v
		end
		cfgMod.saveConfig()
		return d
	end

	local function setStatus(text, color)
		status.Text = text
		status.TextColor3 = color or C.SOFT
	end

	local function testConnection()
		applyDraft()
		setStatus("Testing connection...", C.SOFT)
		task.spawn(function()
			local ok, msg = providersMod.testConnection(httpMod, cfgMod.Config)
			if ok then
				setStatus("Connected: " .. tostring(msg):sub(1, 140), C.OK_GREEN)
			else
				setStatus("Failed: " .. tostring(msg):sub(1, 180), C.BAD_RED)
			end
		end)
	end

	local function connect()
		local d = applyDraft()
		if d.aiMode ~= "local" then
			local p = providersMod.byId(d.provider)
			if p.requiresKey and trim(d.apiKey) == "" then
				setStatus("Add an API key or choose Local Neural.", C.BAD_RED)
				return
			end
			if trim(d.model) == "" then
				setStatus("Enter a model ID.", C.BAD_RED)
				return
			end
		end
		setStatus("Connecting...", C.SOFT)
		task.spawn(function()
			local ok, msg = providersMod.testConnection(httpMod, cfgMod.Config)
			if not ok then
				setStatus("Connection failed: " .. tostring(msg):sub(1, 180), C.BAD_RED)
				return
			end
			setStatus("Connected. Opening chat...", C.OK_GREEN)
			if callbacks.onConnected then
				callbacks.onConnected(cfgMod.Config)
			end
		end)
	end

	local function startGoal()
		local d = applyDraft()
		local goal = trim(goalBox.Text)
		if goal == "" then
			setStatus("Enter a goal first.", C.BAD_RED)
			return
		end
		setStatus("Starting goal...", C.SOFT)
		if callbacks.onStartGoal then
			callbacks.onStartGoal(goal)
		end
	end

	local function openChat()
		if callbacks.onOpenChat then
			callbacks.onOpenChat()
		end
	end

	primary.MouseButton1Click:Connect(connect)
	testBtn.MouseButton1Click:Connect(testConnection)
	openChatBtn.MouseButton1Click:Connect(openChat)
	goalBtn.MouseButton1Click:Connect(startGoal)

	paintAll()

	return {
		root = root,
		setStatus = setStatus,
	}
end

return M
end

M["src/ui/tasks_view.lua"] = function()
local M = {}

function M.create(parent, theme, tasksMod, cfgMod, onRunGoal)
	local C = theme.COLORS
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local padS = theme.padS
	local textSize = theme.textSize

	padS(parent, 8, 10, 14, 14)

	local topBar = new("Frame", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
	}, parent)

	local goalBox = new("TextBox", {
		Size = UDim2.new(1, -134, 1, 0),
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
		Font = theme.FONT,
		Text = "",
		PlaceholderText = "Describe a goal to generate & run tasks...",
		PlaceholderColor3 = C.SOFT,
		TextColor3 = C.WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
	}, topBar)
	round(goalBox, UDim.new(0, 8))
	stroke(goalBox, C.GRAY)
	padS(goalBox, 0, 0, 10, 10)
	textSize(goalBox, 11)

	local genBtn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -56, 0, 0),
		Size = UDim2.new(0, 72, 1, 0),
		BackgroundColor3 = C.WHITE,
		BorderSizePixel = 0,
		Font = theme.FONT_BOLD,
		Text = "Run Goal",
		TextColor3 = C.BLACK,
		AutoButtonColor = false,
	}, topBar)
	round(genBtn, UDim.new(0, 8))
	textSize(genBtn, 11)

	local clearBtn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 50, 1, 0),
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
		Font = theme.FONT_BOLD,
		Text = "Clear",
		TextColor3 = C.WHITE,
		AutoButtonColor = false,
	}, topBar)
	round(clearBtn, UDim.new(0, 8))
	stroke(clearBtn, C.GRAY)
	textSize(clearBtn, 10)

	local listScroll = new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 42),
		Size = UDim2.new(1, 0, 1, -42),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = C.SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, parent)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, listScroll)

	local function statusColor(st)
		if st == "done" then
			return C.OK_GREEN
		elseif st == "in_progress" then
			return C.AMBER
		elseif st == "failed" then
			return C.BAD_RED
		end
		return C.SOFT
	end

	local function render(tasks)
		for _, ch in ipairs(listScroll:GetChildren()) do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
		if #tasks == 0 then
			local empty = new("TextLabel", {
				Size = UDim2.new(1, 0, 0, 40),
				BackgroundTransparency = 1,
				Font = theme.FONT,
				Text = "No tasks yet. Enter a goal above or use /goal in Chat.",
				TextColor3 = C.SOFT,
				TextWrapped = true,
			}, listScroll)
			textSize(empty, 11)
			return
		end

		for idx, item in ipairs(tasks) do
			local card = new("Frame", {
				LayoutOrder = idx,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundColor3 = C.PANEL,
				BorderSizePixel = 0,
			}, listScroll)
			round(card, UDim.new(0, 9))
			stroke(card, Color3.fromRGB(45, 45, 45))
			padS(card, 7, 7, 10, 10)
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, card)

			local header = new("Frame", {
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, 18),
				BackgroundTransparency = 1,
			}, card)

			local badge = new("TextLabel", {
				Size = UDim2.new(0.7, 0, 1, 0),
				BackgroundTransparency = 1,
				Font = theme.FONT_BOLD,
				Text = item.id .. " · " .. string.upper(item.status),
				TextColor3 = statusColor(item.status),
				TextXAlignment = Enum.TextXAlignment.Left,
			}, header)
			textSize(badge, 10)

			local doneBtn = new("TextButton", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, 0),
				Size = UDim2.fromOffset(48, 18),
				BackgroundColor3 = C.BLACK,
				BorderSizePixel = 0,
				Font = theme.FONT_BOLD,
				Text = item.status == "done" and "Reopen" or "Done",
				TextColor3 = C.WHITE,
				AutoButtonColor = false,
			}, header)
			round(doneBtn, UDim.new(0, 5))
			stroke(doneBtn, C.GRAY)
			textSize(doneBtn, 9)
			doneBtn.MouseButton1Click:Connect(function()
				local nxt = item.status == "done" and "pending" or "done"
				tasksMod.setStatus(item.id, nxt, nil, cfgMod)
			end)

			local titleLbl = new("TextLabel", {
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				Font = theme.FONT,
				Text = item.title,
				TextColor3 = C.WHITE,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, card)
			textSize(titleLbl, 11)

			if item.note and item.note ~= "" then
				local noteLbl = new("TextLabel", {
					LayoutOrder = 3,
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
					Font = theme.FONT_CODE,
					Text = item.note,
					TextColor3 = C.SOFT,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
				}, card)
				textSize(noteLbl, 9)
			end
		end
	end

	genBtn.MouseButton1Click:Connect(function()
		local g = cfgMod.trim(goalBox.Text)
		if g ~= "" and onRunGoal then
			goalBox.Text = ""
			onRunGoal(g)
		end
	end)

	clearBtn.MouseButton1Click:Connect(function()
		tasksMod.clear(cfgMod)
	end)

	tasksMod.onChange(render)
	render(tasksMod.getAll())
end

return M

end

M["src/ui/skills_3d_view.lua"] = function()
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")

local M = {}

function M.create(parent, theme, skillsMod, onUseSkill)
	local C = theme.COLORS
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local padS = theme.padS
	local textSize = theme.textSize

	padS(parent, 6, 8, 12, 12)

	local topBar = new("Frame", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
	}, parent)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, topBar)

	local autoSpin = true
	local activeCategory = nil
	local selectedSkill = skillsMod.getById("ai_brain") or skillsMod.getAll()[1]
	local yaw, pitch, zoom = 0.4, 0.28, 1.0

	local function smallBtn(txt, w)
		local b = new("TextButton", {
			Size = UDim2.new(0, w or 54, 1, 0),
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = txt,
			TextColor3 = C.WHITE,
			AutoButtonColor = false,
		}, topBar)
		round(b, UDim.new(0, 6))
		stroke(b, C.GRAY)
		textSize(b, 10)
		return b
	end

	local spinBtn = smallBtn("Orbit: ON", 68)
	local zoomInBtn = smallBtn("+", 28)
	local zoomOutBtn = smallBtn("-", 28)
	local resetBtn = smallBtn("Reset", 48)
	local countLbl = new("TextLabel", {
		Size = UDim2.new(0, 120, 1, 0),
		BackgroundTransparency = 1,
		Font = theme.FONT,
		Text = tostring(#skillsMod.getAll()) .. " skills · 3D",
		TextColor3 = C.SOFT,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, topBar)
	textSize(countLbl, 10)

	local catBar = new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 30),
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.X,
	}, parent)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 5),
	}, catBar)

	local catButtons = {}
	local function addCatChip(id, label, color)
		local b = new("TextButton", {
			Size = UDim2.new(0, 0, 1, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = label,
			TextColor3 = color or C.WHITE,
			AutoButtonColor = false,
		}, catBar)
		round(b, UDim.new(0, 6))
		stroke(b, Color3.fromRGB(45, 45, 45))
		padS(b, 0, 0, 8, 8)
		textSize(b, 9)
		catButtons[#catButtons + 1] = { id = id, btn = b, color = color }
		b.MouseButton1Click:Connect(function()
			activeCategory = id
			for _, item in ipairs(catButtons) do
				local on = (item.id == activeCategory)
				item.btn.BackgroundColor3 = on and C.WHITE or C.PANEL
				item.btn.TextColor3 = on and C.BLACK or (item.color or C.WHITE)
			end
		end)
	end

	addCatChip(nil, "All", C.WHITE)
	for _, c in ipairs(skillsMod.getCategories()) do
		addCatChip(c.id, c.label, c.color)
	end

	local canvas = new("Frame", {
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 1, -148),
		BackgroundColor3 = Color3.fromRGB(8, 10, 14),
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, parent)
	round(canvas, UDim.new(0, 10))
	stroke(canvas, Color3.fromRGB(42, 46, 58))

	local hintLbl = new("TextLabel", {
		Position = UDim2.fromOffset(8, 4),
		Size = UDim2.new(1, -16, 0, 14),
		BackgroundTransparency = 1,
		Font = theme.FONT,
		Text = "Drag to rotate 3D mind map · Click any node",
		TextColor3 = C.SOFT,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 300,
	}, canvas)
	textSize(hintLbl, 9)

	local infoBox = new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 84),
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
	}, parent)
	round(infoBox, UDim.new(0, 10))
	stroke(infoBox, Color3.fromRGB(48, 48, 48))
	padS(infoBox, 7, 7, 10, 10)

	local infoTitle = new("TextLabel", {
		Size = UDim2.new(1, -86, 0, 16),
		BackgroundTransparency = 1,
		Font = theme.FONT_BOLD,
		Text = "",
		TextColor3 = C.WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, infoBox)
	textSize(infoTitle, 12)

	local infoPath = new("TextLabel", {
		Position = UDim2.fromOffset(0, 17),
		Size = UDim2.new(1, -86, 0, 13),
		BackgroundTransparency = 1,
		Font = theme.FONT_CODE,
		Text = "",
		TextColor3 = C.SUBWAY_CYAN,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, infoBox)
	textSize(infoPath, 9)

	local infoDesc = new("TextLabel", {
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, -86, 0, 38),
		BackgroundTransparency = 1,
		Font = theme.FONT,
		Text = "",
		TextColor3 = C.SOFT,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, infoBox)
	textSize(infoDesc, 10)

	local askBtn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(78, 30),
		BackgroundColor3 = C.WHITE,
		BorderSizePixel = 0,
		Font = theme.FONT_BOLD,
		Text = "Use Skill",
		TextColor3 = C.BLACK,
		AutoButtonColor = false,
	}, infoBox)
	round(askBtn, UDim.new(0, 8))
	textSize(askBtn, 10)

	local function refreshInspector()
		if not selectedSkill then
			return
		end
		infoTitle.Text = selectedSkill.name .. "  [" .. string.upper(selectedSkill.category) .. "]"
		infoTitle.TextColor3 = selectedSkill.color
		infoPath.Text = selectedSkill.file
		infoDesc.Text = selectedSkill.summary
	end
	refreshInspector()

	askBtn.MouseButton1Click:Connect(function()
		if selectedSkill and onUseSkill then
			onUseSkill(selectedSkill)
		end
	end)

	local skills = skillsMod.getAll()
	local edgePairs = {}
	local seenEdge = {}
	for _, s in ipairs(skills) do
		for _, targetId in ipairs(s.links or {}) do
			local target = skillsMod.getById(targetId)
			if target then
				local a, b = s.id, target.id
				if a > b then
					a, b = b, a
				end
				local key = a .. "|" .. b
				if not seenEdge[key] then
					seenEdge[key] = true
					local line = new("Frame", {
						AnchorPoint = Vector2.new(0.5, 0.5),
						BackgroundColor3 = Color3.fromRGB(70, 80, 100),
						BorderSizePixel = 0,
						ZIndex = 2,
					}, canvas)
					edgePairs[#edgePairs + 1] = { a = s, b = target, frame = line }
				end
			end
		end
	end

	local nodeWidgets = {}
	for _, s in ipairs(skills) do
		local holder = new("TextButton", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(12, 12),
			BackgroundColor3 = s.color,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 10,
		}, canvas)
		round(holder, UDim.new(1, 0))
		local st = stroke(holder, C.BLACK, 1.5)

		local lbl = new("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, 2),
			Size = UDim2.fromOffset(96, 14),
			BackgroundTransparency = 1,
			Font = theme.FONT_BOLD,
			Text = s.name,
			TextColor3 = C.WHITE,
			TextSize = 9,
			ZIndex = 11,
		}, holder)

		holder.MouseButton1Click:Connect(function()
			selectedSkill = s
			refreshInspector()
		end)

		nodeWidgets[s.id] = {
			skill = s,
			btn = holder,
			stroke = st,
			lbl = lbl,
			sx = 0,
			sy = 0,
			scale = 1,
			depth = 0,
			visible = true,
		}
	end

	local dragOrbit = false
	local lastMouse = Vector2.new(0, 0)

	canvas.InputBegan:Connect(function(i)
		if theme.isPress(i) then
			dragOrbit = true
			lastMouse = Vector2.new(i.Position.X, i.Position.Y)
		end
	end)

	UIS.InputChanged:Connect(function(i)
		if not dragOrbit then
			return
		end
		if i.UserInputType == Enum.UserInputType.MouseMovement
			or i.UserInputType == Enum.UserInputType.Touch then
			local cur = Vector2.new(i.Position.X, i.Position.Y)
			local delta = cur - lastMouse
			lastMouse = cur
			yaw += delta.X * 0.012
			pitch = math.clamp(pitch + delta.Y * 0.012, -1.35, 1.35)
		end
	end)

	UIS.InputEnded:Connect(function(i)
		if theme.isPress(i) then
			dragOrbit = false
		end
	end)

	spinBtn.MouseButton1Click:Connect(function()
		autoSpin = not autoSpin
		spinBtn.Text = autoSpin and "Orbit: ON" or "Orbit: OFF"
	end)
	zoomInBtn.MouseButton1Click:Connect(function()
		zoom = math.clamp(zoom + 0.15, 0.55, 2.0)
	end)
	zoomOutBtn.MouseButton1Click:Connect(function()
		zoom = math.clamp(zoom - 0.15, 0.55, 2.0)
	end)
	resetBtn.MouseButton1Click:Connect(function()
		yaw, pitch, zoom = 0.4, 0.28, 1.0
	end)

	RunService.RenderStepped:Connect(function(dt)
		if not parent.Parent or not parent.Visible then
			return
		end
		if autoSpin and not dragOrbit then
			yaw += dt * 0.28
		end

		local w = canvas.AbsoluteSize.X
		local h = canvas.AbsoluteSize.Y
		if w <= 10 or h <= 10 then
			return
		end

		local cosY, sinY = math.cos(yaw), math.sin(yaw)
		local cosP, sinP = math.cos(pitch), math.sin(pitch)
		local focal = math.min(w, h) * 0.55 * zoom

		for _, s in ipairs(skills) do
			local p = s.pos
			local x1 = p.X * cosY - p.Z * sinY
			local z1 = p.X * sinY + p.Z * cosY
			local y2 = p.Y * cosP - z1 * sinP
			local z2 = p.Y * sinP + z1 * cosP

			local camZ = z2 + 4.0
			local persp = focal / math.max(camZ, 0.8)
			local sx = w * 0.5 + x1 * persp
			local sy = h * 0.5 - y2 * persp
			local depthScale = math.clamp(3.6 / math.max(camZ, 1.0), 0.5, 1.45)

			local nw = nodeWidgets[s.id]
			local matchesCat = (activeCategory == nil) or (s.category == activeCategory)
			local isSel = selectedSkill and (selectedSkill.id == s.id)
			nw.sx, nw.sy, nw.scale, nw.depth, nw.visible = sx, sy, depthScale, camZ, matchesCat

			local dotSize = (isSel and 16 or 11) * depthScale
			nw.btn.Position = UDim2.fromOffset(sx, sy)
			nw.btn.Size = UDim2.fromOffset(dotSize, dotSize)
			local zi = math.clamp(math.floor(150 - camZ * 20), 10, 220)
			nw.btn.ZIndex = isSel and 250 or zi
			nw.lbl.ZIndex = nw.btn.ZIndex + 1

			local alpha = matchesCat and math.clamp(1 - (camZ - 2.0) * 0.14, 0.25, 1) or 0.14
			nw.btn.BackgroundTransparency = 1 - alpha
			nw.lbl.TextTransparency = isSel and 0 or (matchesCat and math.clamp(1 - alpha, 0, 0.65) or 0.85)
			nw.lbl.TextSize = math.clamp(math.floor(9 * depthScale), 7, 13)
			nw.stroke.Color = isSel and C.WHITE or C.BLACK
		end

		for _, e in ipairs(edgePairs) do
			local na = nodeWidgets[e.a.id]
			local nb = nodeWidgets[e.b.id]
			local dx = nb.sx - na.sx
			local dy = nb.sy - na.sy
			local len = math.sqrt(dx * dx + dy * dy)
			local isRelated = selectedSkill and (e.a.id == selectedSkill.id or e.b.id == selectedSkill.id)
			local show = (na.visible or nb.visible) and len > 2
			e.frame.Visible = show
			if show then
				e.frame.Position = UDim2.fromOffset((na.sx + nb.sx) * 0.5, (na.sy + nb.sy) * 0.5)
				e.frame.Size = UDim2.fromOffset(len, isRelated and 2 or 1)
				e.frame.Rotation = math.deg(math.atan2(dy, dx))
				e.frame.BackgroundColor3 = isRelated and selectedSkill.color or Color3.fromRGB(58, 66, 86)
				e.frame.BackgroundTransparency = isRelated and 0.15 or 0.65
			end
		end
	end)
end

return M

end

M["src/ui/history_view.lua"] = function()
local M = {}

function M.create(parent, theme, historyMod, cfgMod, onSelectSession, onNewSession)
	local C = theme.COLORS
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local padS = theme.padS
	local textSize = theme.textSize

	padS(parent, 8, 10, 14, 14)

	local topBar = new("Frame", {
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundTransparency = 1,
	}, parent)

	local heading = new("TextLabel", {
		Size = UDim2.new(1, -100, 1, 0),
		BackgroundTransparency = 1,
		Font = theme.FONT_BOLD,
		Text = "Chat History",
		TextColor3 = C.WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, topBar)
	textSize(heading, 13)

	local newBtn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 92, 1, 0),
		BackgroundColor3 = C.WHITE,
		BorderSizePixel = 0,
		Font = theme.FONT_BOLD,
		Text = "+ New Chat",
		TextColor3 = C.BLACK,
		AutoButtonColor = false,
	}, topBar)
	round(newBtn, UDim.new(0, 8))
	textSize(newBtn, 11)

	local scroll = new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 1, -40),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = C.SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, parent)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, scroll)

	local function render(sessions, active)
		for _, ch in ipairs(scroll:GetChildren()) do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
		for idx, s in ipairs(sessions) do
			local isCurrent = active and (active.id == s.id)
			local card = new("Frame", {
				LayoutOrder = idx,
				Size = UDim2.new(1, 0, 0, 46),
				BackgroundColor3 = isCurrent and Color3.fromRGB(26, 28, 36) or C.PANEL,
				BorderSizePixel = 0,
			}, scroll)
			round(card, UDim.new(0, 9))
			stroke(card, isCurrent and C.WHITE or Color3.fromRGB(45, 45, 45))
			padS(card, 6, 6, 10, 10)

			local openBtn = new("TextButton", {
				Size = UDim2.new(1, -56, 1, 0),
				BackgroundTransparency = 1,
				Font = theme.FONT_BOLD,
				Text = s.title or "Untitled Chat",
				TextColor3 = C.WHITE,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				TextTruncate = Enum.TextTruncate.AtEnd,
				AutoButtonColor = false,
			}, card)
			textSize(openBtn, 11)

			local countLbl = new("TextLabel", {
				Position = UDim2.fromOffset(0, 18),
				Size = UDim2.new(1, -56, 0, 14),
				BackgroundTransparency = 1,
				Font = theme.FONT,
				Text = tostring(#(s.messages or {})) .. " messages" .. (isCurrent and " · Active" or ""),
				TextColor3 = C.SOFT,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, card)
			textSize(countLbl, 9)

			local delBtn = new("TextButton", {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(44, 24),
				BackgroundColor3 = C.BLACK,
				BorderSizePixel = 0,
				Font = theme.FONT_BOLD,
				Text = "Del",
				TextColor3 = C.BAD_RED,
				AutoButtonColor = false,
			}, card)
			round(delBtn, UDim.new(0, 6))
			stroke(delBtn, Color3.fromRGB(70, 40, 40))
			textSize(delBtn, 9)

			openBtn.MouseButton1Click:Connect(function()
				local loaded = historyMod.selectSession(s.id)
				if loaded and onSelectSession then
					onSelectSession(loaded)
				end
			end)

			delBtn.MouseButton1Click:Connect(function()
				historyMod.deleteSession(s.id, cfgMod)
				if onSelectSession then
					onSelectSession(historyMod.getActive())
				end
			end)
		end
	end

	newBtn.MouseButton1Click:Connect(function()
		local created = historyMod.newSession(cfgMod)
		if onNewSession then
			onNewSession(created)
		end
	end)

	historyMod.onChange(render)
	render(historyMod.listSessions(), historyMod.getActive())
end

return M

end

M["src/ui/credits_view.lua"] = function()
local RunService = game:GetService("RunService")

local M = {}

function M.create(parent, theme)
	local C = theme.COLORS
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local padS = theme.padS
	local textSize = theme.textSize

	padS(parent, 12, 12, 14, 14)

	local container = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(10, 11, 16),
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, parent)
	round(container, UDim.new(0, 12))
	stroke(container, Color3.fromRGB(55, 58, 72))
	padS(container, 14, 14, 14, 14)

	local bgGrad = new("UIGradient", {
		Rotation = 135,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(16, 18, 28)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(8, 9, 13)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(22, 20, 12)),
		}),
	}, container)

	local stripeTop = new("Frame", {
		Size = UDim2.new(1, 0, 0, 4),
		BackgroundColor3 = C.WHITE,
		BorderSizePixel = 0,
	}, container)
	round(stripeTop, UDim.new(1, 0))
	new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, C.SUBWAY_YELLOW),
			ColorSequenceKeypoint.new(0.5, C.GOTHAM_GOLD),
			ColorSequenceKeypoint.new(1, C.SUBWAY_CYAN),
		}),
	}, stripeTop)

	local badge = new("TextLabel", {
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		Font = theme.FONT_BOLD,
		Text = "GOTHAM · SUBWAY EDITION",
		TextColor3 = C.SOFT,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, container)
	textSize(badge, 10)

	local heroCard = new("Frame", {
		Position = UDim2.fromOffset(0, 44),
		Size = UDim2.new(1, 0, 0, 96),
		BackgroundColor3 = Color3.fromRGB(14, 15, 22),
		BorderSizePixel = 0,
	}, container)
	round(heroCard, UDim.new(0, 12))
	local heroStroke = stroke(heroCard, C.GOTHAM_GOLD, 1.5)
	new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, C.GOTHAM_GOLD),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(60, 68, 92)),
			ColorSequenceKeypoint.new(1, C.SUBWAY_CYAN),
		}),
	}, heroStroke)

	local creditLabel = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -20, 1, -12),
		BackgroundTransparency = 1,
		Font = theme.FONT_PIXEL,
		Text = "made by ninjateam/moondevluz",
		TextColor3 = C.WHITE,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	}, heroCard)
	textSize(creditLabel, 20)

	local textGrad = new("UIGradient", {
		Rotation = 15,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, C.SUBWAY_YELLOW),
			ColorSequenceKeypoint.new(0.32, C.GOTHAM_GOLD),
			ColorSequenceKeypoint.new(0.65, C.WHITE),
			ColorSequenceKeypoint.new(1, C.SUBWAY_CYAN),
		}),
	}, creditLabel)

	local shadowStroke = new("UIStroke", {
		Color = Color3.fromRGB(12, 14, 20),
		Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
	}, creditLabel)
	shadowStroke.Transparency = 0.15

	local section = new("Frame", {
		Position = UDim2.fromOffset(0, 156),
		Size = UDim2.new(1, 0, 1, -162),
		BackgroundColor3 = Color3.fromRGB(14, 14, 18),
		BorderSizePixel = 0,
	}, container)
	round(section, UDim.new(0, 10))
	stroke(section, Color3.fromRGB(45, 48, 60))
	padS(section, 10, 10, 12, 12)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, section)

	local function addLine(order, txt, col, bold)
		local l = new("TextLabel", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = bold and theme.FONT_BOLD or theme.FONT,
			Text = txt,
			TextColor3 = col or C.WHITE,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, section)
		textSize(l, bold and 12 or 11)
	end

	addLine(1, "Core Team & Contributors", C.GOTHAM_GOLD, true)
	addLine(2, "ninjateam / moondevluz  —  Design, AI Architecture & Modules", C.WHITE, false)
	addLine(3, "moonfederal  —  GhostCode Core & Agent Framework", C.SOFT, false)
	addLine(4, "moonskzkey  —  Core Contributor", C.SOFT, false)
	addLine(5, "BahServerSide  —  LuauNet Neural Engine & Wikipedia API", C.SOFT, false)
	addLine(6, "33 Skills · 3D Mind Map · Multi-Provider AI · Web Search", C.SUBWAY_CYAN, false)

	local phase = 0
	RunService.RenderStepped:Connect(function(dt)
		if not parent.Parent or not parent.Visible then
			return
		end
		phase += dt * 1.4
		local offsetX = math.sin(phase) * 0.45
		textGrad.Offset = Vector2.new(offsetX, 0)
		bgGrad.Rotation = 135 + math.sin(phase * 0.5) * 18
	end)
end

return M

end

M["src/ui/intro.lua"] = function()
-- GhostCode intro: a short Opencode-style welcome with an entrance and exit animation.
-- The image id is configurable; the default uses the project logo asset. Replace
-- opts.imageId with your own Opencode image/decal id if you want a different art.

local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

local M = {}

local DEFAULT_IMAGE_ID = 134236809965647
local DEFAULT_DURATION = 3.4

local function new(class, props, parent)
	local object = Instance.new(class)
	for key, value in pairs(props or {}) do
		object[key] = value
	end
	if parent then
		object.Parent = parent
	end
	return object
end

local function tween(object, props, duration, style, direction)
	local info = TweenInfo.new(
		duration or 0.35,
		style or Enum.EasingStyle.Quad,
		direction or Enum.EasingDirection.Out
	)
	local animation = TweenService:Create(object, info, props)
	animation:Play()
	return animation
end

local function pickFont(name, fallback)
	local ok, font = pcall(function()
		return Enum.Font[name]
	end)
	return ok and font or fallback
end

local UNDERTALE_FONT = pickFont("Papyrus", pickFont("Code", Enum.Font.Gotham))
local PIXEL_FONT = pickFont("Arcade", Enum.Font.Code)

local function makeUi(objectClass, props, parent)
	return new(objectClass, props, parent)
end

function M.show(options)
	options = options or {}
	local duration = tonumber(options.duration) or DEFAULT_DURATION
	local imageId = options.imageId
	if not imageId then
		imageId = (options.theme and options.theme.imageAsset) or ("rbxassetid://" .. DEFAULT_IMAGE_ID)
	end

	local player = Players.LocalPlayer
	if not player then
		return nil
	end

	local playerGui = player:FindFirstChild("PlayerGui") or player:WaitForChild("PlayerGui", 10)
	if not playerGui then
		return nil
	end

	local existing = playerGui:FindFirstChild("GhostCodeIntro")
	if existing then
		existing:Destroy()
	end

	local gui = makeUi("ScreenGui", {
		Name = "GhostCodeIntro",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 1000,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, playerGui)

	local backdrop = makeUi("Frame", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(6, 8, 14),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 1,
	}, gui)

	local glow = makeUi("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(620, 520),
		BackgroundColor3 = Color3.fromRGB(65, 120, 255),
		BackgroundTransparency = 0.9,
		BorderSizePixel = 0,
		ZIndex = 1,
	}, gui)
	makeUi("UICorner", { CornerRadius = UDim.new(1, 0) }, glow)

	local panel = makeUi("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.54, 0),
		Size = UDim2.fromScale(0.9, 0.84),
		BackgroundColor3 = Color3.fromRGB(16, 19, 28),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, gui)
	makeUi("UICorner", { CornerRadius = UDim.new(0, 26) }, panel)

	local stroke = makeUi("UIStroke", {
		Color = Color3.fromRGB(92, 170, 255),
		Thickness = 2,
		Transparency = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, panel)

	makeUi("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(28, 34, 52)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 14, 22)),
		}),
		Rotation = 90,
	}, panel)

	local kicker = makeUi("TextLabel", {
		Name = "Kicker",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 34),
		Size = UDim2.new(1, -120, 0, 34),
		BackgroundTransparency = 1,
		Font = PIXEL_FONT,
		Text = "OPENCODE",
		TextSize = 22,
		TextColor3 = Color3.fromRGB(110, 210, 255),
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 4,
	}, panel)

	local image = makeUi("ImageLabel", {
		Name = "Logo",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 76),
		Size = UDim2.fromOffset(280, 190),
		BackgroundTransparency = 1,
		Image = imageId,
		ImageTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 4,
	}, panel)

	local title = makeUi("TextLabel", {
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.63, 0),
		Size = UDim2.new(1, -90, 0, 110),
		BackgroundTransparency = 1,
		Font = UNDERTALE_FONT,
		Text = "Thanks for using ghostcode",
		TextSize = 34,
		TextColor3 = Color3.fromRGB(255, 224, 120),
		TextTransparency = 1,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 5,
	}, panel)

	local subtitle = makeUi("TextLabel", {
		Name = "Subtitle",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.86, 0),
		Size = UDim2.new(1, -120, 0, 30),
		BackgroundTransparency = 1,
		Font = PIXEL_FONT,
		Text = "local  ·  offline  ·  luau",
		TextSize = 18,
		TextColor3 = Color3.fromRGB(150, 165, 200),
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 4,
	}, panel)

	local skip = makeUi("TextButton", {
		Name = "Skip",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -24),
		Size = UDim2.fromOffset(84, 32),
		BackgroundColor3 = Color3.fromRGB(30, 36, 52),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Font = PIXEL_FONT,
		Text = "SKIP",
		TextSize = 18,
		TextColor3 = Color3.fromRGB(190, 205, 235),
		TextTransparency = 1,
		ZIndex = 6,
	}, panel)
	makeUi("UICorner", { CornerRadius = UDim.new(0, 12) }, skip)

	local finished = false

	local function finish()
		if finished then
			return
		end
		finished = true

		tween(backdrop, { BackgroundTransparency = 1 }, 0.45)
		tween(glow, { BackgroundTransparency = 1 }, 0.45)
		tween(panel, {
			Position = UDim2.new(0.5, 0, 0.62, 0),
			Size = UDim2.fromScale(0.96, 0.9),
			BackgroundTransparency = 1,
		}, 0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(stroke, { Transparency = 1 }, 0.5)
		tween(kicker, { TextTransparency = 1 }, 0.4)
		tween(image, { ImageTransparency = 1 }, 0.45)
		tween(title, { TextTransparency = 1 }, 0.4)
		tween(subtitle, { TextTransparency = 1 }, 0.4)
		tween(skip, { BackgroundTransparency = 1, TextTransparency = 1 }, 0.35)

		task.delay(0.65, function()
			if gui then
				gui:Destroy()
			end
		end)
	end

	skip.Activated:Connect(finish)

	-- Entrance: everything starts hidden/small and settles into the frame.
	panel.Position = UDim2.new(0.5, 0, 0.58, 0)
	panel.Size = UDim2.fromScale(0.82, 0.72)
	panel.BackgroundTransparency = 1
	stroke.Transparency = 1
	backdrop.BackgroundTransparency = 1
	glow.BackgroundTransparency = 1
	kicker.TextTransparency = 1
	image.ImageTransparency = 1
	image.Size = UDim2.fromOffset(210, 145)
	title.TextTransparency = 1
	subtitle.TextTransparency = 1
	skip.Visible = false
	skip.BackgroundTransparency = 1
	skip.TextTransparency = 1

	task.delay(0.08, function()
		tween(backdrop, { BackgroundTransparency = 0.15 }, 0.55)
		tween(glow, { BackgroundTransparency = 0.9 }, 0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		tween(panel, {
			Position = UDim2.new(0.5, 0, 0.5, 0),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 0.02,
		}, 0.75, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		tween(stroke, { Transparency = 0.15 }, 0.8)
		tween(kicker, { TextTransparency = 0 }, 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		tween(image, { ImageTransparency = 0, Size = UDim2.fromOffset(280, 190) }, 0.85, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		tween(title, { TextTransparency = 0 }, 0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		tween(subtitle, { TextTransparency = 0 }, 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

		task.delay(0.65, function()
			skip.Visible = true
			tween(skip, { BackgroundTransparency = 0.1, TextTransparency = 0 }, 0.35)
		end)

		-- Gentle breathing on the image while the message is readable.
		local baseSize = image.Size
		task.spawn(function()
			local t = 0
			while gui.Parent and not finished do
				t += 0.08
				local breathe = 1 + math.sin(t * 2.2) * 0.018
				image.Size = UDim2.fromOffset(280 * breathe, 190 * breathe)
				task.wait(0.08)
			end
			image.Size = baseSize
		end)

		task.wait(math.max(0.8, duration - 1.1))
		finish()
	end)

	return gui
end

function M.hide()
	local existing = Players.LocalPlayer and Players.LocalPlayer:FindFirstChild("PlayerGui")
	local gui = existing and existing:FindFirstChild("GhostCodeIntro")
	if gui then
		gui:Destroy()
	end
end

return M
end

_G.__GHOSTCODE_INLINE_MODULES__ = M

local INLINE_MODULES = rawget(_G, "__GHOSTCODE_INLINE_MODULES__")

local function loadLoader()
	if INLINE_MODULES and type(INLINE_MODULES["src/loader.lua"]) == "function" then
		return INLINE_MODULES["src/loader.lua"]()
	end
	if script and script.Parent and script.Parent:FindFirstChild("loader") then
		return require(script.Parent.loader)
	end
	if type(isfile) == "function" and type(readfile) == "function" and isfile("src/loader.lua") then
		local fn = loadstring(readfile("src/loader.lua"), "=src/loader.lua")
		return fn()
	end
	local src = game:HttpGet("https://raw.githubusercontent.com/manhadev/GhostCode/main/src/loader.lua")
	local fn = loadstring(src, "=src/loader.lua")
	return fn()
end

local Loader = loadLoader()
local function use(path)
	return Loader.load(path, INLINE_MODULES)
end

local UIS = game:GetService("UserInputService")

local ConfigMod = use("src/core/config.lua")
local HttpMod = use("src/core/http.lua")
local ProvidersMod = use("src/core/providers.lua")
local SearchMod = use("src/core/search.lua")
local SkillsMod = use("src/core/skills.lua")
local ExecutorMod = use("src/core/executor.lua")
local HistoryMod = use("src/core/history.lua")
local TasksMod = use("src/core/tasks.lua")
local AgentMod = use("src/core/agent.lua")
local ArtMod = use("src/core/art.lua")

local ThemeMod = use("src/ui/theme.lua")
local WindowMod = use("src/ui/window.lua")
local ChatViewMod = use("src/ui/chat_view.lua")
local ApiViewMod = use("src/ui/api_view.lua")
local TasksViewMod = use("src/ui/tasks_view.lua")
local Skills3DViewMod = use("src/ui/skills_3d_view.lua")
local HistoryViewMod = use("src/ui/history_view.lua")
local CreditsViewMod = use("src/ui/credits_view.lua")
local IntroMod = use("src/ui/intro.lua")

ConfigMod.loadConfig()
ArtMod.print()
HistoryMod.load(ConfigMod)
TasksMod.load(ConfigMod)

local winUI = WindowMod.create(ThemeMod)
local apiTab = winUI.addTab("api", "API", 0)
local chatTab = winUI.addTab("chat", "Chat", 1)
local tasksTab = winUI.addTab("tasks", "Tasks", 2)
local skillsTab = winUI.addTab("skills3d", "Skills 3D", 3)
local historyTab = winUI.addTab("history", "History", 4)
local creditsTab = winUI.addTab("credits", "Credits", 5)

local chatUI = ChatViewMod.create(chatTab, winUI.win, ThemeMod)

pcall(function()
	IntroMod.show({ theme = ThemeMod, duration = 3.4 })
end)

local function updateChip()
	local cfg = ConfigMod.Config
	local p = ProvidersMod.byId(cfg.provider)
	local sp = SearchMod.byId(cfg.searchProvider)
	local modeLabel = (cfg.aiMode == "local" or p.kind == "local") and "Local Neural" or p.name
	local model = ConfigMod.trim(cfg.model)
	if model == "" then
		model = "no-model"
	end
	local keyBadge = (p.requiresKey and cfg.aiMode ~= "local" and ConfigMod.trim(cfg.apiKey) == "") and " · No Key" or ""
	winUI.chip.Text = modeLabel .. " · " .. model .. " · Search: " .. sp.name .. keyBadge .. "  ›"
	winUI.chip.TextColor3 = keyBadge ~= "" and ThemeMod.COLORS.AMBER or ThemeMod.COLORS.WHITE
end
updateChip()

local activeBotContent = nil
local agentCallbacks = {
	setBusy = function(b)
		chatUI.setBusy(b)
		updateChip()
	end,
	setStatus = function(txt)
		chatUI.setFooter(txt, ThemeMod.COLORS.SOFT)
	end,
	beginBotTurn = function()
		activeBotContent = chatUI.addBotRow()
	end,
	onThinking = function(txt)
		if activeBotContent then
			chatUI.addThinking(activeBotContent, txt)
		end
	end,
	onText = function(txt)
		if activeBotContent then
			chatUI.addBotText(activeBotContent, txt)
		end
	end,
	onTool = function(titleText, detailText, failed)
		if activeBotContent then
			chatUI.addTool(activeBotContent, titleText, detailText, failed)
		end
	end,
	onCode = function(code, interactive)
		if activeBotContent then
			chatUI.addCode(activeBotContent, code, interactive)
		end
	end,
	awaitApproval = function(code)
		if not activeBotContent then
			activeBotContent = chatUI.addBotRow()
		end
		return chatUI.awaitApproval(activeBotContent, code, function()
			ConfigMod.Config.autoRun = true
			ConfigMod.saveConfig()
		end, function()
			return ConfigMod.State.cancelRequested
		end)
	end,
	onOutput = function(output, failed)
		if activeBotContent then
			chatUI.addOutput(activeBotContent, output, failed)
		end
	end,
	onNote = function(txt, mono)
		if activeBotContent then
			chatUI.addNote(activeBotContent, txt, mono)
		end
	end,
	onNotice = function(txt)
		chatUI.addNotice(txt)
	end,
}

local agent = AgentMod.create({
	config = ConfigMod,
	http = HttpMod,
	providers = ProvidersMod,
	search = SearchMod,
	skills = SkillsMod,
	executor = ExecutorMod,
	history = HistoryMod,
	tasks = TasksMod,
})

local function startGoal(goal)
	winUI.setActiveTab("chat")
	task.spawn(function()
		agent.runGoal(goal, agentCallbacks)
	end)
end

local function openApi()
	winUI.setActiveTab("api")
end

local apiUI = ApiViewMod.create(apiTab, winUI.win, ThemeMod, ConfigMod, HttpMod, ProvidersMod, SearchMod, {
	onConnected = function()
		updateChip()
		winUI.setActiveTab("chat")
		chatUI.addNotice("Connected: " .. ProvidersMod.nameOf(ConfigMod.Config.provider) .. " / " .. ConfigMod.Config.model .. " (Search: " .. SearchMod.byId(ConfigMod.Config.searchProvider).name .. ")")
	end,
	onOpenChat = function()
		winUI.setActiveTab("chat")
	end,
	onStartGoal = function(goal)
		winUI.setActiveTab("chat")
		startGoal(goal)
	end,
})
winUI.setActiveTab("api")

winUI.chip.MouseButton1Click:Connect(openApi)

TasksViewMod.create(tasksTab, ThemeMod, TasksMod, ConfigMod, startGoal)

Skills3DViewMod.create(skillsTab, ThemeMod, SkillsMod, function(skill)
	winUI.setActiveTab("chat")
	chatUI.inputBox.Text = "Use skill [" .. skill.id .. "] to help me with: "
	pcall(function()
		chatUI.inputBox:CaptureFocus()
	end)
end)

HistoryViewMod.create(historyTab, ThemeMod, HistoryMod, ConfigMod, function(session)
	chatUI.loadSessionMessages(session and session.messages or {})
	winUI.setActiveTab("chat")
end, function(session)
	chatUI.loadSessionMessages(session and session.messages or {})
	winUI.setActiveTab("chat")
end)

CreditsViewMod.create(creditsTab, ThemeMod)

local activeSession = HistoryMod.getActive()
if activeSession and activeSession.messages and #activeSession.messages > 0 then
	chatUI.loadSessionMessages(activeSession.messages)
end

local HELP_TEXT = table.concat({
	"Commands:",
	"/goal <objective> - generate & execute tasks autonomously",
	"/search <query> - search the web via DuckDuckGo or configured Search API",
	"/mode api|local - switch between API Key mode and Local Neural (LuauNet)",
	"/tasks - print current task queue",
	"/run <code> - execute Luau directly",
	"/config - open AI, Provider & Search settings",
		"/intro - replay the GhostCode intro",
		"/model <id> - switch current model",
	"/clear - clear visible chat log",
	"/reset - start a fresh chat session",
	"/stop - stop current execution",
	"/help - show commands",
}, "\n")

local function handleCommand(text)
	local cmd, rest = string.match(text, "^/(%S+)%s*(.*)$")
	cmd = string.lower(cmd or "")
	rest = ConfigMod.trim(rest)

	if cmd == "config" or cmd == "settings" then
			openApi()
		elseif cmd == "intro" then
			pcall(function()
				IntroMod.show({ theme = ThemeMod, duration = 3.4 })
			end)
			chatUI.addNotice("Replaying the GhostCode intro.")
		elseif cmd == "help" then
			local c = chatUI.addBotRow()
			chatUI.addBotText(c, HELP_TEXT)
	elseif cmd == "goal" then
		if rest == "" then
			chatUI.addNotice("Usage: /goal <objective>")
		else
			startGoal(rest)
		end
	elseif cmd == "search" then
		if rest == "" then
			chatUI.addNotice("Usage: /search <query>")
		else
			chatUI.addUser("/search " .. rest)
			task.spawn(function()
				local ok, out = SearchMod.run(HttpMod, ConfigMod.Config, rest)
				local c = chatUI.addBotRow()
				chatUI.addTool(c, "Search: " .. rest, out, not ok)
			end)
		end
	elseif cmd == "mode" then
		if rest == "local" then
			ConfigMod.Config.aiMode = "local"
			ConfigMod.Config.provider = "local_neural"
			ConfigMod.Config.model = "luau-net-v1"
		else
			ConfigMod.Config.aiMode = "api"
			if ConfigMod.Config.provider == "local_neural" then
				ConfigMod.Config.provider = "deepseek"
				ConfigMod.Config.model = "deepseek-chat"
			end
		end
		ConfigMod.saveConfig()
		updateChip()
		chatUI.addNotice("AI Mode set to: " .. ConfigMod.Config.aiMode)
	elseif cmd == "tasks" then
		chatUI.addNotice(TasksMod.summaryText())
	elseif cmd == "run" then
		if rest == "" then
			chatUI.addNotice("Usage: /run <Luau code>")
		else
			chatUI.addUser("/run")
			task.spawn(function()
				agent.runManual(rest, agentCallbacks)
			end)
		end
	elseif cmd == "model" then
		if rest == "" then
			openApi()
		else
			ConfigMod.Config.model = rest
			ConfigMod.saveConfig()
			updateChip()
			chatUI.addNotice("Model set to: " .. rest)
		end
	elseif cmd == "clear" then
		chatUI.clear()
	elseif cmd == "reset" then
		local created = HistoryMod.newSession(ConfigMod)
		chatUI.loadSessionMessages(created.messages)
		chatUI.addNotice("Started new chat session.")
	elseif cmd == "stop" then
		ConfigMod.State.cancelRequested = true
		chatUI.cancelApproval()
		chatUI.addNotice("Stopping execution...")
	else
		chatUI.addNotice("Unknown command: /" .. cmd .. ". Type /help.")
	end
end

local function submit(q)
	q = ConfigMod.trim(q)
	if q == "" then
		return
	end
	if string.sub(q, 1, 1) == "/" then
		handleCommand(q)
		return
	end
	if ConfigMod.State.busy then
		chatUI.addNotice("GhostCode is currently busy. Click Stop or type /stop.")
		return
	end
	chatUI.addUser(q)
	task.spawn(function()
		agent.chat(q, agentCallbacks)
	end)
end

chatUI.inputBox.FocusLost:Connect(function(enter)
	if enter then
		local text = chatUI.inputBox.Text
		chatUI.inputBox.Text = ""
		submit(text)
		pcall(function()
			chatUI.inputBox:CaptureFocus()
		end)
	end
end)

chatUI.stopBtn.MouseButton1Click:Connect(function()
	ConfigMod.State.cancelRequested = true
	chatUI.cancelApproval()
	chatUI.setFooter("Stopping...", ThemeMod.COLORS.SOFT)
end)

winUI.btnClose.MouseButton1Click:Connect(function()
	ConfigMod.State.cancelRequested = true
	chatUI.cancelApproval()
	winUI.gui:Destroy()
end)

UIS.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.G then
		local ctrl = UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.RightControl)
		if ctrl then
			openApi()
		end
	end
end)

shared.GhostCode = {
	version = ConfigMod.VERSION,
	open = openApi,
	showIntro = function()
		pcall(function()
			IntroMod.show({ theme = ThemeMod, duration = 3.4 })
		end)
	end,
	status = function()
		return {
			version = ConfigMod.VERSION,
			aiMode = ConfigMod.Config.aiMode,
			provider = ConfigMod.Config.provider,
			model = ConfigMod.Config.model,
			searchProvider = ConfigMod.Config.searchProvider,
			busy = ConfigMod.State.busy,
			tasks = #TasksMod.getAll(),
		}
	end,
}

task.delay(0.5, function()
	local cfg = ConfigMod.Config
	local p = ProvidersMod.byId(cfg.provider)
	if cfg.aiMode ~= "local" and p.requiresKey and ConfigMod.trim(cfg.apiKey) == "" then
		chatUI.addNotice("Welcome to GhostCode. Choose API Key or Local Neural mode in the API tab.")
		openApi()
	else
		chatUI.addNotice("Ready: " .. ProvidersMod.nameOf(cfg.provider) .. " / " .. cfg.model .. " · Search: " .. SearchMod.byId(cfg.searchProvider).name)
	end
end)

print("[GhostCode] v" .. ConfigMod.VERSION .. " loaded. Press Ctrl+G for Settings.")
