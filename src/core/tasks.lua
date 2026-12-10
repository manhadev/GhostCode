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
