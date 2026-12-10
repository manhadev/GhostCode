local M = {}

local BASE_SYSTEM = [==[
You are GhostCode, an intelligent autonomous AI engineering agent running inside Roblox.
You answer in English, concisely and directly.

TOOLS & EXECUTION
- You can use tools by placing ONE tool tag per line before or instead of code:
  [[TOOL:search <query>]]       -> Search the web using the configured Search API (DuckDuckGo, Wikipedia, Tavily, Brave, Serper)
  [[TOOL:skill <skill_id>]]     -> Read a reference skill from skills/
  [[TOOL:task_add <title>]]     -> Add a task to the live task queue
  [[TOOL:task_done <task_id>]]  -> Mark a task complete
- To execute Luau in the Roblox client, write ONE fenced code block:
  ```lua
  print("hello")
  ```
- GhostCode automatically executes your code block and returns stdout, return values, or errors on the next turn so you can inspect results and iterate.
- Use at most one ```lua block per response. Never invent results you have not executed.
- Prefix newly created workspace/UI instances with Ghost_ for easy cleanup.

CLIENT ENVIRONMENT
- Runs as a LocalScript/client script. Available helpers: player (LocalPlayer), camera (CurrentCamera), players, services, describe(v), inspect(path), tree(path, depth), find(name), resolve(path), notify(text), readSkill(id).
- Server-only services (DataStoreService, ServerStorage, ServerScriptService) are not accessible from the client.
]==]

local VERIFIER_SYSTEM = [==[
You are GhostCode's task verifier. Given a goal, task plan, and execution output, reply in a single line:
- DONE: <brief summary>, if all requirements are confirmed in the execution output.
- MISSING: <what remains>, if anything is incomplete or failed.
Do not output code or fabricate evidence.
]==]

local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end

local function extractToolCalls(text)
	local tools = {}
	local cleanedLines = {}
	for line in string.gmatch(tostring(text or "") .. "\n", "(.-)\n") do
		local kind, arg = string.match(line, "^%s*%[%[TOOL:(%w+)%s*(.-)%]%]%s*$")
		if kind then
			tools[#tools + 1] = { kind = string.lower(kind), arg = trim(arg) }
		else
			cleanedLines[#cleanedLines + 1] = line
		end
	end
	return trim(table.concat(cleanedLines, "\n")), tools
end

function M.create(deps)
	local cfgMod = deps.config
	local http = deps.http
	local providers = deps.providers
	local search = deps.search
	local skills = deps.skills
	local executor = deps.executor
	local history = deps.history
	local tasks = deps.tasks

	local agent = {}

	local function buildSystem(userQuery)
		return BASE_SYSTEM
			.. "\nCURRENT ENVIRONMENT\n" .. executor.environmentSummary()
			.. "\n\nTASK QUEUE\n" .. tasks.summaryText()
			.. "\n\n" .. skills.buildContext(userQuery)
	end

	local function runTools(tools, ui)
		local results = {}
		for _, t in ipairs(tools) do
			if t.kind == "search" and t.arg ~= "" then
				ui.setStatus("Searching (" .. t.arg .. ")...")
				local ok, out = search.run(http, cfgMod.Config, t.arg, function()
					return cfgMod.State.cancelRequested
				end)
				ui.onTool("Search: " .. t.arg, out, not ok)
				results[#results + 1] = "[Search Result]\n" .. out
			elseif t.kind == "skill" and t.arg ~= "" then
				local doc = skills.readContent(t.arg, 3000)
				local out = doc or ("Unknown skill id: " .. t.arg)
				ui.onTool("Skill: " .. t.arg, string.sub(out, 1, 500), doc == nil)
				results[#results + 1] = "[Skill: " .. t.arg .. "]\n" .. out
			elseif t.kind == "task_add" and t.arg ~= "" then
				local item = tasks.add(t.arg, "pending", nil, cfgMod)
				ui.onTool("Task Added: " .. item.id, item.title, false)
				results[#results + 1] = "Added task " .. item.id .. ": " .. item.title
			elseif t.kind == "task_done" and t.arg ~= "" then
				local item = tasks.setStatus(t.arg, "done", nil, cfgMod)
				ui.onTool("Task Done: " .. t.arg, item and item.title or "Not found", item == nil)
				results[#results + 1] = item and ("Marked " .. item.id .. " done") or ("Task not found: " .. t.arg)
			end
		end
		return table.concat(results, "\n\n")
	end

	function agent.chat(prompt, ui)
		if cfgMod.State.busy then
			return
		end
		cfgMod.State.busy = true
		cfgMod.State.cancelRequested = false
		ui.setBusy(true)

		history.addMessage({ role = "user", content = prompt }, cfgMod)
		history.pushLLM("user", prompt)

		local maxSteps = math.clamp(tonumber(cfgMod.Config.maxSteps) or 8, 1, 16)
		local step = 0
		local fatal = nil

		while step < maxSteps and not cfgMod.State.cancelRequested do
			step += 1
			ui.setStatus(string.format("Thinking (%s) - step %d/%d", providers.nameOf(cfgMod.Config.provider), step, maxSteps))

			local res, err = providers.call(
				http,
				cfgMod.Config,
				buildSystem(prompt),
				history.getLLMHistory(),
				function()
					return cfgMod.State.cancelRequested
				end
			)
			if not res then
				fatal = err
				break
			end

			local rawText = trim(res.text)
			local reasoning = trim(res.reasoning)
			local withoutTools, tools = extractToolCalls(rawText)
			local say, code = executor.splitFences(withoutTools)

			history.pushLLM("assistant", rawText)
			ui.beginBotTurn()

			if reasoning ~= "" and cfgMod.Config.showThinking ~= false then
				ui.onThinking(reasoning)
			end
			if say ~= "" then
				ui.onText(say)
			end

			local nextFeedback = {}
			if #tools > 0 then
				local toolOut = runTools(tools, ui)
				if toolOut ~= "" then
					nextFeedback[#nextFeedback + 1] = toolOut
				end
			end

			local ranCode = false
			local execOutput = nil
			local execFailed = false
			if code ~= "" then
				local approved = true
				if not cfgMod.Config.autoRun then
					approved = ui.awaitApproval(code)
				else
					ui.onCode(code, false)
				end
				if cfgMod.State.cancelRequested then
					break
				end
				if not approved then
					ui.onNote("Execution skipped by user.")
					nextFeedback[#nextFeedback + 1] = "User skipped executing the code block."
				else
					ui.setStatus("Executing Luau...")
					local ok, output = executor.runLuau(code, cfgMod.Config, skills)
					ranCode = true
					execOutput = output
					execFailed = not ok
					ui.onOutput(output, execFailed)
					nextFeedback[#nextFeedback + 1] = string.format(
						"Luau execution result (%s):\n%s",
						ok and "success" or "error",
						output
					)
				end
			end

			history.addMessage({
				role = "assistant",
				content = say,
				reasoning = reasoning ~= "" and reasoning or nil,
				code = code ~= "" and code or nil,
				output = execOutput,
				failed = execFailed,
			}, cfgMod)

			if #nextFeedback == 0 then
				break
			end
			if not ranCode and #tools == 0 then
				break
			end
			history.pushLLM("user", table.concat(nextFeedback, "\n\n"))
		end

		if fatal then
			ui.beginBotTurn()
			ui.onText("Provider request failed.")
			ui.onNote(tostring(fatal), true)
		elseif step >= maxSteps and not cfgMod.State.cancelRequested then
			ui.beginBotTurn()
			ui.onNote("Reached step limit (" .. tostring(maxSteps) .. "). Send 'continue' to keep going.")
		elseif cfgMod.State.cancelRequested then
			ui.onNotice("Execution stopped.")
		end

		cfgMod.State.busy = false
		ui.setBusy(false)
	end

	function agent.runGoal(goal, ui)
		goal = trim(goal)
		if goal == "" then
			ui.onNotice("Provide a goal first.")
			return
		end
		if cfgMod.State.busy then
			ui.onNotice("An agent run is already active.")
			return
		end
		cfgMod.State.busy = true
		cfgMod.State.cancelRequested = false
		ui.setBusy(true)
		ui.setStatus("Planning tasks...")

		local generated, err, planReasoning = tasks.generateFromGoal(
			providers,
			http,
			cfgMod.Config,
			goal,
			executor.environmentSummary(),
			cfgMod
		)
		if not generated or #generated == 0 then
			ui.beginBotTurn()
			ui.onText("Could not generate tasks for goal.")
			ui.onNote(tostring(err or "Empty task plan"), true)
			cfgMod.State.busy = false
			ui.setBusy(false)
			return
		end

		ui.beginBotTurn()
		if planReasoning and planReasoning ~= "" and cfgMod.Config.showThinking ~= false then
			ui.onThinking(planReasoning)
		end
		local planLines = { "Generated " .. tostring(#generated) .. " tasks:" }
		for _, t in ipairs(generated) do
			planLines[#planLines + 1] = t.id .. ": " .. t.title
		end
		ui.onText(table.concat(planLines, "\n"))

		local evidence = {}
		for _, taskItem in ipairs(generated) do
			if cfgMod.State.cancelRequested then
				tasks.setStatus(taskItem.id, "failed", "Cancelled", cfgMod)
				break
			end
			tasks.setStatus(taskItem.id, "in_progress", nil, cfgMod)
			ui.setStatus("Running task " .. taskItem.id .. ": " .. taskItem.title)
			history.pushLLM("user", string.format("Execute task %s: %s\nWrite a single ```lua block to perform and verify it.", taskItem.id, taskItem.title))

			local res, callErr = providers.call(
				http,
				cfgMod.Config,
				buildSystem(taskItem.title),
				history.getLLMHistory(),
				function()
					return cfgMod.State.cancelRequested
				end
			)
			if not res then
				tasks.setStatus(taskItem.id, "failed", tostring(callErr), cfgMod)
				ui.beginBotTurn()
				ui.onNote("Task " .. taskItem.id .. " failed: " .. tostring(callErr), true)
				break
			end

			local rawText = trim(res.text)
			local reasoning = trim(res.reasoning)
			local withoutTools, tools = extractToolCalls(rawText)
			local say, code = executor.splitFences(withoutTools)
			history.pushLLM("assistant", rawText)

			ui.beginBotTurn()
			if reasoning ~= "" and cfgMod.Config.showThinking ~= false then
				ui.onThinking(reasoning)
			end
			if say ~= "" then
				ui.onText(say)
			end
			if #tools > 0 then
				local toolOut = runTools(tools, ui)
				if toolOut ~= "" then
					evidence[#evidence + 1] = toolOut
					history.pushLLM("user", toolOut)
				end
			end

			if code ~= "" then
				ui.onCode(code, false)
				local ok, output = executor.runLuau(code, cfgMod.Config, skills)
				ui.onOutput(output, not ok)
				evidence[#evidence + 1] = taskItem.id .. ": " .. output
				history.pushLLM("user", string.format("Task %s result (%s):\n%s", taskItem.id, ok and "success" or "error", output))
				tasks.setStatus(taskItem.id, ok and "done" or "failed", string.sub(output, 1, 140), cfgMod)
			else
				tasks.setStatus(taskItem.id, "done", say, cfgMod)
			end
		end

		if not cfgMod.State.cancelRequested then
			ui.setStatus("Verifying goal...")
			local vRes = providers.call(http, cfgMod.Config, VERIFIER_SYSTEM, {
				{
					role = "user",
					content = "Goal: " .. goal .. "\nTasks:\n" .. tasks.summaryText() .. "\nEvidence:\n" .. table.concat(evidence, "\n"),
				},
			})
			if vRes and vRes.text then
				ui.beginBotTurn()
				ui.onText("Goal verification: " .. trim(vRes.text))
			end
		end

		cfgMod.State.busy = false
		ui.setBusy(false)
	end

	function agent.runManual(code, ui)
		if cfgMod.State.busy then
			return
		end
		cfgMod.State.busy = true
		ui.setBusy(true)
		ui.beginBotTurn()
		ui.onText("Manual Luau execution")
		ui.onCode(code, false)
		local ok, output = executor.runLuau(code, cfgMod.Config, skills)
		ui.onOutput(output, not ok)
		cfgMod.State.busy = false
		ui.setBusy(false)
	end

	return agent
end

return M
