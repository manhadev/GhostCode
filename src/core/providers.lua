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
