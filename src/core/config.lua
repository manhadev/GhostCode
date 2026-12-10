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
