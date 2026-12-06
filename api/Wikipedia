local Wiki = { Enabled = true, Lang = "pt", Learn = true, Limit = 3, lastError = nil }

local AC = {
	["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["ä"] = "a", ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e",
	["í"] = "i", ["ì"] = "i", ["î"] = "i", ["ï"] = "i", ["ó"] = "o", ["ò"] = "o", ["ô"] = "o", ["õ"] = "o", ["ö"] = "o",
	["ú"] = "u", ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["ç"] = "c", ["ñ"] = "n",
	["Á"] = "a", ["À"] = "a", ["Â"] = "a", ["Ã"] = "a", ["Ä"] = "a", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Ë"] = "e",
	["Í"] = "i", ["Ì"] = "i", ["Î"] = "i", ["Ï"] = "i", ["Ó"] = "o", ["Ò"] = "o", ["Ô"] = "o", ["Õ"] = "o", ["Ö"] = "o",
	["Ú"] = "u", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u", ["Ç"] = "c", ["Ñ"] = "n",
}

local function plainText(s)
	for k, v in pairs(AC) do s = s:gsub(k, v) end
	return s:lower()
end

local SYNW = {}
for canon, list in pairs({
	criar = "criou criado criada criador criadora criacao inventou inventado fundou fundado fundada fundador desenvolveu desenvolvido lancou lancado lancada",
	descobrir = "descobriu descoberto descoberta",
	nascer = "nasceu nascido nascida nascimento",
	morrer = "morreu morte falecimento falecido",
	significar = "significa significado",
}) do
	for w in list:gmatch("%S+") do SYNW[w] = canon end
end

local function key(w)
	w = SYNW[w] or w
	if #w > 4 and w:sub(-1) == "s" then w = w:sub(1, -2) end
	return SYNW[w] or w
end

local function tokenKeys(text)
	local out = {}
	for w in plainText(text):gmatch("%w+") do out[#out + 1] = key(w) end
	return out
end

local function same(a, b)
	return a == b or (#a >= 5 and #b >= 5 and a:sub(1, 5) == b:sub(1, 5))
end

local function hasKey(list, k)
	for _, x in ipairs(list) do
		if same(x, k) then return true end
	end
	return false
end

local function sentencesOf(text)
	local out = {}
	for line in text:gmatch("[^\n]+") do
		local pos = 1
		while true do
			local a, b = line:find("[%.!%?]%s+[%u\195]", pos)
			if not a then
				out[#out + 1] = line:sub(pos)
				break
			end
			out[#out + 1] = line:sub(pos, a)
			pos = b
		end
	end
	local clean = {}
	for _, s in ipairs(out) do
		s = s:match("^%s*(.-)%s*$")
		if #s >= 15 then clean[#clean + 1] = s end
	end
	return clean
end

local function searchQueries(cw)
	local list, seen = {}, {}
	local function add(words)
		local q = table.concat(words, " ")
		if q ~= "" and not seen[q] then
			seen[q] = true
			list[#list + 1] = q
		end
	end
	add(cw)
	local byLen = {}
	for i, w in ipairs(cw) do byLen[i] = { w = w, i = i } end
	table.sort(byLen, function(a, b)
		if #a.w ~= #b.w then return #a.w > #b.w end
		return a.i < b.i
	end)
	if #cw > 2 then
		local pick = { byLen[1], byLen[2] }
		table.sort(pick, function(a, b) return a.i < b.i end)
		add({ pick[1].w, pick[2].w })
	end
	add({ byLen[1].w })
	return list
end

local function httpCall(method, url, headers, body)
	local req = (syn and syn.request) or (http and http.request) or http_request or request
	headers = headers or {}
	headers["User-Agent"] = "GhostCodeNet/1.0 (hobby Roblox project)"
	if req then
		local ok, res = pcall(req, { Url = url, Method = method, Headers = headers, Body = body })
		if not ok then return nil, tostring(res) end
		if type(res) == "table" and res.Body and (res.StatusCode == nil or (res.StatusCode >= 200 and res.StatusCode < 300)) then
			return res.Body
		end
		return nil, "HTTP " .. tostring(type(res) == "table" and res.StatusCode or "?")
	end
	local ok, res = pcall(function()
		if method == "POST" then
			return HS:PostAsync(url, body or "", Enum.HttpContentType.ApplicationJson)
		end
		return HS:GetAsync(url)
	end)
	if ok then return res end
	return nil, tostring(res)
end

local function httpGet(url)
	return httpCall("GET", url)
end

local function wikiSearch(query)
	local url = string.format(
		"https://%s.wikipedia.org/w/api.php?action=query&format=json&formatversion=2&generator=search&gsrnamespace=0&gsrlimit=%d&prop=extracts&exintro=1&explaintext=1&exlimit=%d&gsrsearch=%s",
		Wiki.Lang, Wiki.Limit, Wiki.Limit, HS:UrlEncode(query)
	)
	local body, err = httpGet(url)
	if not body then
		Wiki.lastError = err
		return nil
	end
	local ok, data = pcall(function() return HS:JSONDecode(body) end)
	if not ok or type(data) ~= "table" then
		Wiki.lastError = "resposta inválida da Wikipédia"
		return nil
	end
	local pages = data.query and data.query.pages
	if type(pages) ~= "table" then return {} end
	table.sort(pages, function(a, b) return (a.index or 99) < (b.index or 99) end)
	return pages
end

local function wikiLookup(q)
	Wiki.lastError = nil
	local cw = Ai.Content(q)
	if #cw == 0 then return nil end
	local qkeys = {}
	for _, w in ipairs(cw) do
		for _, k in ipairs(tokenKeys(w)) do qkeys[#qkeys + 1] = k end
	end
	if #qkeys == 0 then return nil end

	local pages
	for _, query in ipairs(searchQueries(cw)) do
		pages = wikiSearch(query)
		if Wiki.lastError then return nil end
		if pages and #pages > 0 then break end
	end
	if not pages or #pages == 0 then return nil end

	local best
	for rank, p in ipairs(pages) do
		if type(p.extract) == "string" and p.extract ~= "" then
			local titleKeys = tokenKeys(p.title or "")
			local sents = sentencesOf(p.extract:sub(1, 2500))
			for i, s in ipairs(sents) do
				local sk = tokenKeys(s)
				local found = 0
				for _, k in ipairs(qkeys) do
					if hasKey(titleKeys, k) or hasKey(sk, k) then found += 1 end
				end
				local conf = found / #qkeys * 0.9 * (rank == 1 and 1 or 0.9)
				if not best or conf > best.conf then
					best = { conf = conf, title = p.title or "?", sents = sents, i = i }
				end
			end
		end
	end
	if not best or best.conf < 0.45 then return nil end
	return best
end

local function extractive(best)
	local text = best.sents[best.i]
	local full = best.conf >= 0.8
	if not full and best.sents[best.i + 1] then text = text .. " " .. best.sents[best.i + 1] end
	local n = utf8.len(text)
	if n and n > 400 then text = text:sub(1, utf8.offset(text, 401) - 1) .. "…" end
	local head = full and "" or ("Não achei a resposta exata, mas na Wikipédia (" .. best.title .. ") encontrei: ")
	return {
		kind = full and "wiki" or "wiki_partial",
		answer = head .. text .. "\n(Fonte: Wikipédia — " .. best.title .. ")",
		confidence = best.conf,
		sentence = text,
		source = "https://" .. Wiki.Lang .. ".wikipedia.org/wiki/" .. best.title:gsub(" ", "_"),
	}
end

local function composeWiki(q)
	local ok, best = pcall(wikiLookup, q)
	if not ok then
		Wiki.lastError = tostring(best)
		return nil
	end
	if not best then return nil end
	local list, used, total = {}, {}, 0
	local function add(i)
		local sent = best.sents[i]
		if not sent or used[i] then return end
		local w = select(2, sent:gsub("%S+", ""))
		if #list > 0 and total + w > 70 then return end
		used[i] = true
		total += w
		list[#list + 1] = sent
	end
	add(1)
	add(best.i)
	add(best.i + 1)
	add(best.i + 2)
	local okc, r = pcall(Ai.Compose, q, list)
	if okc and r and r.ok then
		return {
			kind = "compose",
			answer = r.answer .. "\n(Fonte: Wikipédia — " .. best.title .. ")",
			confidence = r.confidence,
		}
	end
	return extractive(best)
end
