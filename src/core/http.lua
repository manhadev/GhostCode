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
