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
