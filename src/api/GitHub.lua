-- GitHub API helper for GhostCode.
-- Drop-in module, similar in shape to api/Wikipedia.
--
-- Usage:
--   local GitHub = loadstring(game:HttpGet("https://raw.githubusercontent.com/manhadev/GhostCode/main/api/GitHub"))()
--   local result = GitHub.search("roblox lua")
--   print(result.answer)
--
-- Repository search is unauthenticated (low rate limit). Pass options.token for
-- a GitHub token to raise the limit, or set _G.GITHUB_TOKEN.

local HttpService = game:GetService("HttpService")

local GitHub = {
	Enabled = true,
	API = "https://api.github.com",
	Limit = 5,
	lastError = nil,
}

local function httpRequest(method, url, headers, body)
	headers = headers or {}
	headers["Accept"] = headers["Accept"] or "application/vnd.github+json"
	headers["User-Agent"] = headers["User-Agent"] or "GhostCode/4.2"

	local req = (syn and syn.request) or (http and http.request) or http_request or request
	if req then
		local ok, res = pcall(req, { Url = url, Method = method, Headers = headers, Body = body })
		if not ok then
			return nil, tostring(res)
		end
		if type(res) == "table" and res.Body
			and (res.StatusCode == nil or (res.StatusCode >= 200 and res.StatusCode < 300)) then
			return res.Body
		end
		return nil, "HTTP " .. tostring(type(res) == "table" and res.StatusCode or "?")
	end

	local ok, res = pcall(function()
		if method == "POST" then
			return HttpService:PostAsync(url, body or "", Enum.HttpContentType.ApplicationJson)
		end
		return HttpService:GetAsync(url)
	end)
	if ok then
		return res
	end
	return nil, tostring(res)
end

local function getJson(url, token)
	local headers = {}
	if token then
		headers.Authorization = "Bearer " .. token
	end
	local body, err = httpRequest("GET", url, headers)
	if not body then
		GitHub.lastError = err
		return nil
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(body)
	end)
	if not ok or type(data) ~= "table" then
		GitHub.lastError = "Invalid GitHub JSON response."
		return nil
	end
	return data
end

-- Search repositories by name/description/readme, sorted by stars.
function GitHub.searchRepositories(query, options)
	options = options or {}
	query = tostring(query or "")
	if query == "" then
		return nil, "Query cannot be empty."
	end

	local limit = math.min(math.max(tonumber(options.limit) or GitHub.Limit, 1), 10)
	local url = string.format(
		"%s/search/repositories?q=%s&sort=stars&order=desc&per_page=%d",
		GitHub.API,
		HttpService:UrlEncode(query),
		limit
	)
	local token = options.token
		or (type(_G.GITHUB_TOKEN) == "string" and _G.GITHUB_TOKEN ~= "" and _G.GITHUB_TOKEN)
		or nil

	local data = getJson(url, token)
	if not data then
		return nil
	end
	if data.message then
		GitHub.lastError = tostring(data.message)
		return nil
	end

	local results = {}
	for _, item in ipairs(data.items or {}) do
		results[#results + 1] = {
			title = item.full_name or item.name or "?",
			description = item.description or "",
			url = item.html_url or "",
			language = item.language or "",
			stars = tonumber(item.stargazers_count) or 0,
		}
	end
	return results
end

-- Human-readable result for the agent/chat.
function GitHub.search(query, options)
	local results, err = GitHub.searchRepositories(query, options)
	if not results then
		return nil, err
	end
	if #results == 0 then
		return {
			kind = "none",
			answer = "No GitHub repositories found for: " .. query,
			results = {},
			confidence = 0,
		}
	end

	local lines = { "GitHub repositories for " .. query .. ":" }
	for i, r in ipairs(results) do
		local meta = {}
		if r.language ~= "" then
			table.insert(meta, r.language)
		end
		table.insert(meta, r.stars .. " stars")
		lines[#lines + 1] = string.format(
			"%d. %s\n   %s\n   %s (%s)",
			i,
			r.title,
			r.description ~= "" and r.description or "No description",
			r.url,
			table.concat(meta, ", ")
		)
	end

	return {
		kind = "github",
		answer = table.concat(lines, "\n"),
		results = results,
		confidence = 1,
	}
end

-- Fetch one repository's metadata.
function GitHub.getRepo(owner, repo, options)
	options = options or {}
	local url = string.format("%s/repos/%s/%s", GitHub.API, owner, repo)
	local data = getJson(url, options.token)
	if not data then
		return nil
	end
	return {
		full_name = data.full_name,
		description = data.description,
		url = data.html_url,
		stars = tonumber(data.stargazers_count) or 0,
		language = data.language,
	}
end

-- Fetch a text file from a repository (contents API returns base64).
function GitHub.readFile(owner, repo, path, ref)
	local suffix = ref and ("?ref=" .. HttpService:UrlEncode(ref)) or ""
	local url = string.format("%s/repos/%s/%s/contents/%s%s", GitHub.API, owner, repo, path, suffix)
	local data = getJson(url, _G.GITHUB_TOKEN)
	if not data then
		return nil
	end
	if type(data) == "table" and data.type == "file" and data.content then
		local ok, decoded = pcall(function()
			return HttpService:Base64Decode(data.content:gsub("%s", ""))
		end)
		if ok then
			return decoded
		end
	end
	GitHub.lastError = "Unable to decode file content."
	return nil
end

return GitHub
