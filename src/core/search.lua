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
