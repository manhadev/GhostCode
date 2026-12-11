--!nocheck
--[[
    GhostCode Gateway client for Luau.

    Talks to the local Python gateway (`python/run_ai.py --gateway`) using either:
      * an executor HTTP global (request / http_request / syn.request)
      * Roblox HttpService:RequestAsync
      * a custom backend you provide with Gateway.setHttpBackend

    Example (Roblox/executor):
        local Gateway = require(path.to.gateway_client)
        Gateway.configure({ baseUrl = "http://127.0.0.1:8000", model = "llama3.2:1b" })
        local reply, err = Gateway.generate("Say hello in five words.")
        print(reply or err)

    Example (Lune / Termux):
        local Gateway = require("../src/gateway_client")
        Gateway.setHttpBackend(require("../src/hosts/lune/gateway_http"))
        Gateway.configure({ baseUrl = "http://127.0.0.1:8000" })
        local reply, err = Gateway.generate("Hello from Luau.")

    The gateway exposes:
        GET  /api/health
        GET  /api/models
        POST /api/chat
        POST /v1/chat/completions
        GET  /v1/models
]]

local Gateway = {}

local DEFAULT_CONFIG = {
	baseUrl = "http://127.0.0.1:8000",
	model = "llama3.2:1b",
	token = "",
	temperature = 0.3,
	maxTokens = 512,
	timeout = 60,
}

local config = {
	baseUrl = DEFAULT_CONFIG.baseUrl,
	model = DEFAULT_CONFIG.model,
	token = DEFAULT_CONFIG.token,
	temperature = DEFAULT_CONFIG.temperature,
	maxTokens = DEFAULT_CONFIG.maxTokens,
	timeout = DEFAULT_CONFIG.timeout,
}

local httpBackend = nil
local jsonEncode = nil
local jsonDecode = nil

local function trim(value)
	return (string.gsub(tostring(value or ""), "^%s*(.-)%s*$", "%1"))
end

local function resolveJson()
	if jsonEncode and jsonDecode then
		return jsonEncode, jsonDecode
	end

	local okSerde, serde = pcall(require, "@lune/serde")
	if okSerde and type(serde) == "table" and type(serde.encode) == "function" then
		jsonEncode = function(value)
			return serde.encode("json", value)
		end
		jsonDecode = function(text)
			return serde.decode("json", text)
		end
		return jsonEncode, jsonDecode
	end

	if type(_G.json) == "table" and type(_G.json.encode) == "function" then
		jsonEncode = _G.json.encode
		jsonDecode = _G.json.decode
		return jsonEncode, jsonDecode
	end

	local okHttp, HttpService = pcall(function()
		return game:GetService("HttpService")
	end)
	if okHttp and HttpService then
		jsonEncode = function(value)
			return HttpService:JSONEncode(value)
		end
		jsonDecode = function(text)
			return HttpService:JSONDecode(text)
		end
		return jsonEncode, jsonDecode
	end

	error("No JSON codec found. Use the Lune backend or run inside Roblox/executors.")
end

local function resolveHttp()
	if httpBackend then
		return httpBackend
	end

	local candidates = {
		_G.request,
		_G.http_request,
		type(_G.syn) == "table" and _G.syn.request,
		type(_G.http) == "table" and _G.http.request,
	}
	for _, fn in ipairs(candidates) do
		if type(fn) == "function" then
			return fn
		end
	end

	local okHttp, HttpService = pcall(function()
		return game:GetService("HttpService")
	end)
	if okHttp and HttpService then
		return function(request)
			local okCall, response = pcall(function()
				return HttpService:RequestAsync({
					Url = request.Url,
					Method = request.Method or "GET",
					Headers = request.Headers or {},
					Body = request.Body,
					Timeout = request.Timeout or 30,
				})
			end)
			if not okCall then
				return { status = 0, body = tostring(response) }
			end
			return {
				status = tonumber(response.StatusCode) or 0,
				body = response.Body or "",
			}
		end
	end

	return nil
end

local function validateUrl(url)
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

local function ensureJson()
	if jsonEncode and jsonDecode then
		return
	end
	jsonEncode, jsonDecode = resolveJson()
end

local function encode(value)
	ensureJson()
	return jsonEncode(value)
end

local function decode(text)
	ensureJson()
	return jsonDecode(text)
end

-- Public -----------------------------------------------------------------

function Gateway.configure(configPatch)
	for key, value in pairs(configPatch or {}) do
		config[key] = value
	end
	config.baseUrl = trim(string.gsub(config.baseUrl, "/+$", ""))
	return config
end

function Gateway.getConfig()
	local copy = {}
	for key, value in pairs(config) do
		copy[key] = value
	end
	return copy
end

function Gateway.setHttpBackend(fn)
	if type(fn) ~= "function" then
		error("Gateway.setHttpBackend expects a function.")
	end
	httpBackend = fn
	return fn
end

function Gateway.request(method, url, headers, body)
	local http = resolveHttp()
	assert(http, "No HTTP backend found. Call Gateway.setHttpBackend(...) for Lune/Termux.")

	local safeUrl, urlError = validateUrl(url)
	if not safeUrl then
		return 0, urlError
	end

	local payload = {
		Url = safeUrl,
		Method = method or "GET",
		Headers = headers or {},
		Body = body,
	}
	if (method or "GET") ~= "GET" then
		payload.Timeout = config.timeout
	end

	local ok, response = pcall(http, payload)
	if not ok then
		return 0, tostring(response)
	end
	if type(response) ~= "table" then
		return 0, "Unexpected HTTP response: " .. tostring(response)
	end

	local status = tonumber(response.status or response.StatusCode or response.Status or 0) or 0
	local text = response.body or response.Body or response.Content or ""
	if type(text) ~= "string" then
		text = tostring(text)
	end
	if #text > 200000 then
		text = string.sub(text, 1, 200000) .. "\n... (truncated)"
	end
	return status, text
end

function Gateway.health()
	local status, text = Gateway.request("GET", config.baseUrl .. "/api/health", {})
	if status ~= 200 then
		return nil, string.format("HTTP %d: %s", status, text)
	end
	local ok, data = pcall(decode, text)
	if not ok then
		return nil, "Invalid JSON from gateway"
	end
	return data, nil
end

function Gateway.listModels()
	local status, text = Gateway.request("GET", config.baseUrl .. "/api/models", {})
	if status ~= 200 then
		return nil, string.format("HTTP %d: %s", status, text)
	end
	local ok, data = pcall(decode, text)
	if not ok then
		return nil, "Invalid JSON from gateway"
	end
	local models = {}
	for _, model in ipairs(data.models or {}) do
		local name = model.name or model.id
		if name then
			table.insert(models, name)
		end
	end
	return models, nil, data
end

-- messages: array of { role = "system|user|assistant", content = string }
-- options: optional { model =, temperature =, maxTokens = }
-- returns: reply, err, raw
function Gateway.chat(messages, options)
	options = options or {}
	if type(messages) ~= "table" or #messages == 0 then
		return nil, "messages must be a non-empty array"
	end

	local body = {
		model = options.model or config.model,
		messages = messages,
		temperature = options.temperature or config.temperature,
		max_tokens = options.maxTokens or config.maxTokens,
		stream = false,
	}

	local headers = { ["Content-Type"] = "application/json" }
	if config.token and config.token ~= "" then
		headers["Authorization"] = "Bearer " .. config.token
	end

	local status, text = Gateway.request(
		"POST",
		config.baseUrl .. "/v1/chat/completions",
		headers,
		encode(body)
	)
	if status ~= 200 then
		return nil, string.format("HTTP %d: %s", status, text)
	end

	local ok, data = pcall(decode, text)
	if not ok then
		return nil, "Invalid JSON from gateway"
	end
	if type(data) ~= "table" then
		return nil, "Malformed response: expected a JSON object"
	end
	if data.error then
		local message = data.error.message or data.error.type or tostring(data.error)
		return nil, tostring(message)
	end

	local choice = data.choices and data.choices[1]
	if not choice then
		return nil, "Malformed response: no choices"
	end
	local message = choice.message or {}
	return message.content or "", nil, data
end

function Gateway.generate(prompt, options)
	if type(prompt) ~= "string" or prompt == "" then
		return nil, "prompt must be a non-empty string"
	end
	return Gateway.chat({ { role = "user", content = prompt } }, options)
end

return Gateway