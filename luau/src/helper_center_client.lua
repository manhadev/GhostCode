-- GhostCode Helper Center client for Roblox.
--
-- Load it with loadstring, edit the CONFIG table in your script, and call:
--   local reply, err = helper:run(CONFIG)
--
-- The client talks to the local Python gateway (`python python/run_ai.py --gateway`).
-- Keep the gateway on 127.0.0.1 for Roblox HttpService compatibility.

local HttpService = game:GetService("HttpService")

local BANNER = [[
  ____ _               _    ____          _
 / ___| |__   ___  ___| |_ / ___|___   __| | ___
| |  _| '_ \ / _ \/ __| __| | _ \ \ / / |/ _ \
| |_| | | | |  __/ (__| |_| |   / V  V /|  __/
 \____|_| |_|\___/|___/\__/_|_|_\_/\_/|_|\___|
]]

local M = {}

local function postJson(url, body, token)
	local headers = {
		["Content-Type"] = "application/json",
	}
	if token and token ~= "" then
		headers["X-GhostCode-Token"] = token
	end

	if type(HttpService.RequestAsync) == "function" then
		local ok, response = pcall(HttpService.RequestAsync, {
			Url = url,
			Method = "POST",
			Headers = headers,
			Body = body,
		})
		if ok then
			return response
		end
	end

	local ok, response = pcall(HttpService.PostAsync, url, body, Enum.HttpContentType.ApplicationJson)
	if ok then
		return { Body = response, SuccessCode = 200 }
	end
	return nil
end

function M.run(selfOrConfig, maybeConfig)
	local config = nil
	if type(selfOrConfig) == "table" and maybeConfig == nil then
		config = selfOrConfig
	else
		config = maybeConfig or selfOrConfig
	end
	config = config or {}

	local task = config.task or config.prompt or config.message
	if type(task) ~= "string" or task == "" then
		return nil, "config.task is required"
	end

	local baseUrl = config.baseUrl or "http://127.0.0.1:8765"
	baseUrl = string.gsub(baseUrl, "/+$", "")
	local model = config.model or "llama3.2:1b"
	local token = config.token or ""

	local payload = HttpService:JSONEncode({
		model = model,
		messages = {
			{ role = "user", content = task },
		},
		stream = false,
	})

	local response = postJson(baseUrl .. "/api/chat", payload, token)
	if not response then
		return nil, "could not reach " .. baseUrl .. " — start `python python/run_ai.py --gateway` first"
	end

	local ok, data = pcall(function()
		return HttpService:JSONDecode(response.Body)
	end)
	if not ok or type(data) ~= "table" then
		return nil, "invalid gateway response: " .. tostring(response.Body)
	end

	local reply = data.response or data.reply or data.message or data.content
	if type(reply) ~= "string" then
		return nil, "gateway response has no reply"
	end

	print(BANNER)
	print("[GhostCode] " .. reply)
	return reply, nil
end

function M.help()
	return table.concat({
		"GhostCode Helper Center",
		"",
		"Edit CONFIG.task and call helper:run(CONFIG).",
		"The local gateway must be running on 127.0.0.1:8765.",
	}, "\n")
end

return M