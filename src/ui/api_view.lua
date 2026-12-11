-- GhostCode API/setup screen.
-- Separate view file: it shares the chat theme but keeps its own lifecycle.

local M = {}

local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end

local function mask(value)
	local n = #tostring(value or "")
	if n == 0 then
		return ""
	end
	return string.rep("•", math.clamp(n, 8, 24))
end

function M.create(parent, winRef, theme, cfgMod, httpMod, providersMod, searchMod, callbacks)
	callbacks = callbacks or {}
	local C = theme.COLORS
	local BASE = theme.BASE
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local bind = theme.bind
	local textSize = theme.textSize
	local padS = theme.padS

	local draft = {}
	for k, v in pairs(cfgMod.Config) do
		draft[k] = v
	end

	local root = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, parent)

	local scroll = new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, root)
	local list = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 10),
	}, scroll)
	bind(scroll, function(s)
		list.Padding = UDim.new(0, 10 * s)
	end)
	padS(scroll, 12, 18, 14, 14)

	local order = 0
	local function nextOrder()
		order += 1
		return order
	end

	local function label(text, opts)
		opts = opts or {}
		local l = new("TextLabel", {
			LayoutOrder = opts.order or nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = true,
			Font = opts.font or theme.FONT,
			Text = text,
			TextColor3 = opts.color or C.SOFT,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		}, opts.parent)
		textSize(l, opts.size or 11)
		return l
	end

	local function section(parent, title, subtitle)
		local frame = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = true,
		}, parent)
		local list = new("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}, frame)
		bind(frame, function(s)
			list.Padding = UDim.new(0, 6 * s)
		end)
		label(title, { parent = frame, size = 13, color = C.WHITE, font = theme.FONT_BOLD })
		if subtitle then
			label(subtitle, { parent = frame, size = 11 })
		end
		return frame
	end

	local function field(parent, placeholder, text)
		local box = new("TextBox", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 40),
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT,
			Text = text or "",
			PlaceholderText = placeholder or "",
			PlaceholderColor3 = C.SOFT,
			TextColor3 = C.WHITE,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			ClearTextOnFocus = false,
		}, parent)
		round(box, UDim.new(0, 9))
		stroke(box, C.GRAY)
		padS(box, 0, 0, 11, 11)
		textSize(box, 13)
		return box
	end

	local function button(parent, text, opts)
		opts = opts or {}
		local b = new("TextButton", {
			LayoutOrder = opts.order or nextOrder(),
			Size = opts.size or UDim2.new(1, 0, 0, 38),
			BackgroundColor3 = opts.background or C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = text,
			TextColor3 = opts.textColor or C.WHITE,
			TextSize = opts.textSize or 12,
			TextWrapped = true,
			AutoButtonColor = false,
		}, parent)
		round(b, UDim.new(0, 9))
		if opts.stroke ~= false then
			stroke(b, opts.strokeColor or Color3.fromRGB(42, 42, 42))
		end
		padS(b, 0, 0, 10, 10)
		textSize(b, opts.textSize or 12)
		return b
	end

	-- Hero / chat preview -------------------------------------------------
	local hero = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
	}, scroll)
	round(hero, UDim.new(0, 14))
	stroke(hero, Color3.fromRGB(45, 45, 45))
	padS(hero, 12, 12, 12, 12)
	local heroList = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}, hero)
	bind(hero, function(s)
		heroList.Padding = UDim.new(0, 8 * s)
	end)

	local heroTop = new("Frame", {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, hero)
	local topList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, heroTop)
	bind(heroTop, function(s)
		topList.Padding = UDim.new(0, 10 * s)
	end)
	local logo = theme.makeImage({ LayoutOrder = 1 }, heroTop)
	bind(logo, function(s)
		logo.Size = UDim2.fromOffset(40 * s, 40 * s)
	end)
	local titles = new("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, -50, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, heroTop)
	local titleList = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 2),
	}, titles)
	bind(titles, function(s)
		titleList.Padding = UDim.new(0, 2 * s)
	end)
	label("API Setup", { parent = titles, size = 20, color = C.WHITE, font = theme.FONT_PIXEL })
	label("Connect a model, then start building.", { parent = titles, size = 11 })

	local preview = new("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.BLACK,
		BorderSizePixel = 0,
	}, hero)
	round(preview, UDim.new(0, 10))
	stroke(preview, Color3.fromRGB(38, 38, 38))
	padS(preview, 8, 8, 10, 10)
	local previewList = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, preview)
	bind(preview, function(s)
		previewList.Padding = UDim.new(0, 6 * s)
	end)

	local botRow = new("Frame", {
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, preview)
	local botList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Top,
	}, botRow)
	bind(botRow, function(s)
		botList.Padding = UDim.new(0, 8 * s)
	end)
	local av = theme.makeImage({ LayoutOrder = 1 }, botRow)
	bind(av, function(s)
		av.Size = UDim2.fromOffset(24 * s, 24 * s)
	end)
	local botContent = new("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, -34, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, botRow)
	label("GhostCode picks the model, runs the Luau, and reports back.", {
		parent = botContent,
		size = 11,
		color = C.WHITE,
	})

	local userRow = new("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, preview)
	local userList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, userRow)
	bind(userRow, function(s)
		userList.Padding = UDim.new(0, 6 * s)
	end)
	local userBubble = new("TextLabel", {
		LayoutOrder = 1,
		Size = UDim2.new(0, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
		Font = theme.FONT,
		Text = "Build a neon sky and a welcome HUD",
		TextColor3 = C.WHITE,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, userRow)
	round(userBubble, UDim.new(0, 12))
	padS(userBubble, 7, 7, 11, 11)
	textSize(userBubble, 11)

	local modelLabel = label("Active model: -", { parent = preview, size = 10, color = C.SOFT })
	modelLabel.TextXAlignment = Enum.TextXAlignment.Right

	-- Mode ----------------------------------------------------------------
	local modeRow = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, scroll)
	local modeList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}, modeRow)
	bind(modeRow, function(s)
		modeList.Padding = UDim.new(0, 8 * s)
	end)
	local apiBtn = button(modeRow, "API Key", {
		order = 1,
		size = UDim2.new(0.5, -4, 0, 38),
		background = C.WHITE,
		textColor = C.BLACK,
	})
	local localBtn = button(modeRow, "Local Neural", {
		order = 2,
		size = UDim2.new(0.5, -4, 0, 38),
		background = C.PANEL,
		textColor = C.WHITE,
	})

	local apiPanel = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, scroll)
	local apiPanelList = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 12),
	}, apiPanel)
	bind(apiPanel, function(s)
		apiPanelList.Padding = UDim.new(0, 12 * s)
	end)

	local providerSec = section(apiPanel, "LLM PROVIDER", "Pick a provider. The model ID is filled automatically when available.")
	local grid = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, providerSec)
	local gridLayout = new("UIGridLayout", {
		CellSize = UDim2.new(0.5, -8, 0, 54),
		CellPadding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	bind(grid, function(s)
		gridLayout.CellSize = UDim2.new(0.5, -8 * s, 0, 54 * s)
		gridLayout.CellPadding = UDim.new(0, 8 * s)
	end)

	local providerButtons = {}
	for i, p in ipairs(providersMod.PROVIDERS) do
		local b = new("TextButton", {
			LayoutOrder = i,
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = p.name,
			TextColor3 = C.WHITE,
			TextSize = 11,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			AutoButtonColor = false,
		}, grid)
		round(b, UDim.new(0, 9))
		stroke(b, Color3.fromRGB(42, 42, 42))
		padS(b, 7, 7, 9, 9)
		textSize(b, 11)
		providerButtons[#providerButtons + 1] = { id = p.id, btn = b, def = p }
	end

	local modelSec = section(apiPanel, "MODEL", "Choose a model or type an ID for a custom endpoint.")
	local modelBox = field(modelSec, "e.g. deepseek-chat", draft.model or "")
	local modelHint = label("", { parent = modelSec, size = 10 })

	local keySec = section(apiPanel, "LLM API KEY", "Stored locally in GhostCode/secret. Never commit this key.")
	local keyBox = field(keySec, "Paste provider API key", "")
	local keyHint = label("Hidden until the field is focused. The key is never written to this repo.", { parent = keySec, size = 10 })

	local baseSec = section(apiPanel, "BASE URL (OPTIONAL)", "Leave empty to use the provider default. Use https:// for custom endpoints.")
	local baseBox = field(baseSec, "https://api.example.com/v1", draft.baseUrl or "")

	local localPanel = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
		Visible = false,
	}, scroll)
	round(localPanel, UDim.new(0, 12))
	stroke(localPanel, Color3.fromRGB(45, 45, 45))
	padS(localPanel, 12, 12, 12, 12)
	local localList = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, localPanel)
	bind(localPanel, function(s)
		localList.Padding = UDim.new(0, 6 * s)
	end)
	label("Local Neural (LuauNet)", { parent = localPanel, size = 13, color = C.WHITE, font = theme.FONT_BOLD })
	label("Runs locally with no API key. It can inspect the DataModel, build UIs, and execute Luau, but it is less capable than a cloud model.", {
		parent = localPanel,
		size = 11,
	})

	-- Search --------------------------------------------------------------
	local searchSec = section(scroll, "WEB SEARCH", "Used by /search and by the agent when it needs current information.")
	local sGrid = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, searchSec)
	local sGridLayout = new("UIGridLayout", {
		CellSize = UDim2.new(0.5, -8, 0, 34),
		CellPadding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, sGrid)
	bind(sGrid, function(s)
		sGridLayout.CellSize = UDim2.new(0.5, -8 * s, 0, 34 * s)
		sGridLayout.CellPadding = UDim.new(0, 8 * s)
	end)
	local searchButtons = {}
	for i, sp in ipairs(searchMod.PROVIDERS) do
		local b = new("TextButton", {
			LayoutOrder = i,
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = sp.name,
			TextColor3 = C.WHITE,
			TextSize = 10,
			TextTruncate = Enum.TextTruncate.AtEnd,
			AutoButtonColor = false,
		}, sGrid)
		round(b, UDim.new(0, 8))
		stroke(b, Color3.fromRGB(42, 42, 42))
		padS(b, 0, 0, 8, 8)
		textSize(b, 10)
		searchButtons[#searchButtons + 1] = { id = sp.id, btn = b, def = sp }
	end
	local sKeyBox = field(searchSec, "Optional search API key", draft.searchApiKey or "")
	local sEndpointBox = field(searchSec, "https://example.com/search?q={query}", draft.searchEndpoint or "")
	local sEndpointHint = label("Only used by Custom Search API.", { parent = searchSec, size = 10 })

	-- Autonomy ------------------------------------------------------------
	local autoSec = section(scroll, "AUTONOMY", "Assisted asks before code execution. Autonomous follows the project policy in daemons/automation/automation.json.")
	local autoRow = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, autoSec)
	local autoList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}, autoRow)
	bind(autoRow, function(s)
		autoList.Padding = UDim.new(0, 8 * s)
	end)
	local assistedBtn = button(autoRow, "Assisted", {
		order = 1,
		size = UDim2.new(0.5, -4, 0, 38),
		background = C.PANEL,
		textColor = C.WHITE,
	})
	local autonomousBtn = button(autoRow, "Autonomous", {
		order = 2,
		size = UDim2.new(0.5, -4, 0, 38),
		background = C.WHITE,
		textColor = C.BLACK,
	})
	local reasoningBtn = button(autoSec, "Show reasoning: ON", {
		size = UDim2.new(1, 0, 0, 34),
		background = C.PANEL,
		textColor = C.WHITE,
	})

	-- Quick goal ----------------------------------------------------------
	local goalSec = section(scroll, "QUICK GOAL", "Optional: save the settings and run a mission immediately.")
	local goalBox = field(goalSec, "e.g. Build a glowing night sky and welcome HUD", "")
	local goalBtn = button(goalSec, "Run goal", {
		size = UDim2.new(1, 0, 0, 38),
		background = C.WHITE,
		textColor = C.BLACK,
	})

	-- Actions -------------------------------------------------------------
	local actions = new("Frame", {
		LayoutOrder = nextOrder(),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, scroll)
	local actionsList = new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}, actions)
	bind(actions, function(s)
		actionsList.Padding = UDim.new(0, 8 * s)
	end)
	local primary = button(actions, "Connect & open chat", {
		order = 1,
		size = UDim2.new(1, 0, 0, 46),
		background = C.WHITE,
		textColor = C.BLACK,
		textSize = 14,
	})
	local actionRow = new("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = true,
	}, actions)
	local actionRowList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	}, actionRow)
	bind(actionRow, function(s)
		actionRowList.Padding = UDim.new(0, 8 * s)
	end)
	local testBtn = button(actionRow, "Test connection", {
		order = 1,
		size = UDim2.new(0.5, -4, 0, 38),
		background = C.PANEL,
		textColor = C.WHITE,
	})
	local openChatBtn = button(actionRow, "Open chat", {
		order = 2,
		size = UDim2.new(0.5, -4, 0, 38),
		background = C.PANEL,
		textColor = C.WHITE,
	})

	local status = label("Ready.", { parent = scroll, size = 11, color = C.SOFT })
	local foot = label("GhostCode · data stays on this device", { parent = scroll, size = 10, color = C.SOFT })

	-- Painting ------------------------------------------------------------
	local keyEditing = false
	local sKeyEditing = false
	local lastProvider = nil
	local lastApiProvider = nil
	local lastApiModel = nil
	lastApiProvider = draft.provider
	lastApiModel = draft.model

	local function paintKey()
		if keyEditing then
			keyBox.Text = draft.apiKey or ""
		else
			keyBox.Text = draft.apiKey ~= "" and mask(draft.apiKey) or ""
		end
	end

	local function paintSearchKey()
		if sKeyEditing then
			sKeyBox.Text = draft.searchApiKey or ""
		else
			sKeyBox.Text = draft.searchApiKey ~= "" and mask(draft.searchApiKey) or ""
		end
	end

	local function paintProviders(force)
		for _, item in ipairs(providerButtons) do
			local on = item.id == draft.provider
			item.btn.BackgroundColor3 = on and C.WHITE or C.PANEL
			item.btn.TextColor3 = on and C.BLACK or C.WHITE
		end
		local p = providersMod.byId(draft.provider)
		if force or p.id ~= lastProvider then
			if #p.models > 0 then
				draft.model = p.models[1]
				modelBox.Text = draft.model
			end
			modelHint.Text = #p.models > 0
				and "Suggestions: " .. table.concat(p.models, ", ")
				or "Enter a model ID and a custom base URL."
			lastProvider = p.id
		end
	end

	local function paintSearch()
		for _, item in ipairs(searchButtons) do
			local on = item.id == draft.searchProvider
			item.btn.BackgroundColor3 = on and C.WHITE or C.PANEL
			item.btn.TextColor3 = on and C.BLACK or C.WHITE
		end
		local sp = searchMod.byId(draft.searchProvider)
		sEndpointBox.Visible = sp.id == "custom_search"
		sEndpointHint.Visible = sp.id == "custom_search"
		sKeyBox.Visible = sp.requiresKey == true
		if sp.requiresKey == true then
			sKeyBox.PlaceholderText = "Search API key for " .. sp.name
		end
	end

	local function paintAutonomy()
		local auto = draft.autoRun == true
		assistedBtn.BackgroundColor3 = auto and C.PANEL or C.WHITE
		assistedBtn.TextColor3 = auto and C.WHITE or C.BLACK
		autonomousBtn.BackgroundColor3 = auto and C.WHITE or C.PANEL
		autonomousBtn.TextColor3 = auto and C.BLACK or C.WHITE
		reasoningBtn.Text = "Show reasoning: " .. (draft.showThinking ~= false and "ON" or "OFF")
	end

	local function updatePreview()
		local p = providersMod.byId(draft.provider)
		local modeName = draft.aiMode == "local" and "Local Neural" or p.name
		local modelName = draft.aiMode == "local" and "luau-net-v1"
			or (trim(draft.model) ~= "" and draft.model or "no-model")
		modelLabel.Text = "Active model: " .. modeName .. " / " .. modelName
	end

	local function paintAll()
		local apiOn = draft.aiMode ~= "local"
		apiBtn.BackgroundColor3 = apiOn and C.WHITE or C.PANEL
		apiBtn.TextColor3 = apiOn and C.BLACK or C.WHITE
		localBtn.BackgroundColor3 = (not apiOn) and C.WHITE or C.PANEL
		localBtn.TextColor3 = (not apiOn) and C.BLACK or C.WHITE
		apiPanel.Visible = apiOn
		localPanel.Visible = not apiOn
		if apiOn then
			if not providersMod.byId(draft.provider) then
				draft.provider = providersMod.PROVIDERS[1].id
			end
		else
			draft.provider = "local_neural"
			draft.model = "luau-net-v1"
		end
		paintProviders(lastProvider == nil)
		paintSearch()
		paintAutonomy()
		paintKey()
		paintSearchKey()
		updatePreview()
	end

	-- Interactions ---------------------------------------------------------
	apiBtn.MouseButton1Click:Connect(function()
		if draft.provider == "local_neural" and lastApiProvider then
			draft.provider = lastApiProvider
			draft.model = lastApiModel or draft.model
		end
		draft.aiMode = "api"
		paintAll()
	end)

	localBtn.MouseButton1Click:Connect(function()
		if draft.aiMode == "api" then
			lastApiProvider = draft.provider
			lastApiModel = draft.model
		end
		draft.aiMode = "local"
		draft.provider = "local_neural"
		draft.model = "luau-net-v1"
		paintAll()
	end)

	for _, item in ipairs(providerButtons) do
		item.btn.MouseButton1Click:Connect(function()
			if draft.aiMode == "api" then
				lastApiProvider = draft.provider
				lastApiModel = draft.model
			end
			draft.provider = item.id
			if item.def.kind == "local" then
				draft.aiMode = "local"
				draft.model = "luau-net-v1"
			else
				draft.aiMode = "api"
				if #item.def.models > 0 then
					draft.model = item.def.models[1]
				end
			end
			paintAll()
		end)
	end

	for _, item in ipairs(searchButtons) do
		item.btn.MouseButton1Click:Connect(function()
			draft.searchProvider = item.id
			paintAll()
		end)
	end

	assistedBtn.MouseButton1Click:Connect(function()
		draft.autoRun = false
		draft.autonomy = false
		paintAll()
	end)

	autonomousBtn.MouseButton1Click:Connect(function()
		draft.autoRun = true
		draft.autonomy = true
		paintAll()
	end)

	reasoningBtn.MouseButton1Click:Connect(function()
		draft.showThinking = not (draft.showThinking ~= false)
		paintAll()
	end)

	keyBox.Focused:Connect(function()
		keyEditing = true
		keyBox.Text = draft.apiKey or ""
	end)
	keyBox.FocusLost:Connect(function()
		draft.apiKey = trim(keyBox.Text)
		keyEditing = false
		paintKey()
	end)

	sKeyBox.Focused:Connect(function()
		sKeyEditing = true
		sKeyBox.Text = draft.searchApiKey or ""
	end)
	sKeyBox.FocusLost:Connect(function()
		draft.searchApiKey = trim(sKeyBox.Text)
		sKeyEditing = false
		paintSearchKey()
	end)

	modelBox.FocusLost:Connect(function()
		draft.model = trim(modelBox.Text)
	end)

	baseBox.FocusLost:Connect(function()
		draft.baseUrl = trim(baseBox.Text)
	end)

	goalBox.FocusLost:Connect(function()
		-- Goal is read at submit time; nothing to persist here.
	end)

	-- Actions -------------------------------------------------------------
	local function readDraft()
		draft.model = trim(modelBox.Text)
		draft.baseUrl = trim(baseBox.Text)
		draft.searchEndpoint = trim(sEndpointBox.Text)
		if keyEditing then
			draft.apiKey = trim(keyBox.Text)
		else
			draft.apiKey = draft.apiKey or ""
		end
		if sKeyEditing then
			draft.searchApiKey = trim(sKeyBox.Text)
		else
			draft.searchApiKey = draft.searchApiKey or ""
		end
		return draft
	end

	local function applyDraft()
		if draft.aiMode ~= "local" then
			lastApiProvider = draft.provider
			lastApiModel = draft.model
		end
		local d = readDraft()
		for k, v in pairs(d) do
			cfgMod.Config[k] = v
		end
		cfgMod.saveConfig()
		return d
	end

	local function setStatus(text, color)
		status.Text = text
		status.TextColor3 = color or C.SOFT
	end

	local function testConnection()
		applyDraft()
		setStatus("Testing connection...", C.SOFT)
		task.spawn(function()
			local ok, msg = providersMod.testConnection(httpMod, cfgMod.Config)
			if ok then
				setStatus("Connected: " .. tostring(msg):sub(1, 140), C.OK_GREEN)
			else
				setStatus("Failed: " .. tostring(msg):sub(1, 180), C.BAD_RED)
			end
		end)
	end

	local function connect()
		local d = applyDraft()
		if d.aiMode ~= "local" then
			local p = providersMod.byId(d.provider)
			if p.requiresKey and trim(d.apiKey) == "" then
				setStatus("Add an API key or choose Local Neural.", C.BAD_RED)
				return
			end
			if trim(d.model) == "" then
				setStatus("Enter a model ID.", C.BAD_RED)
				return
			end
		end
		setStatus("Connecting...", C.SOFT)
		task.spawn(function()
			local ok, msg = providersMod.testConnection(httpMod, cfgMod.Config)
			if not ok then
				setStatus("Connection failed: " .. tostring(msg):sub(1, 180), C.BAD_RED)
				return
			end
			setStatus("Connected. Opening chat...", C.OK_GREEN)
			if callbacks.onConnected then
				callbacks.onConnected(cfgMod.Config)
			end
		end)
	end

	local function startGoal()
		local d = applyDraft()
		local goal = trim(goalBox.Text)
		if goal == "" then
			setStatus("Enter a goal first.", C.BAD_RED)
			return
		end
		setStatus("Starting goal...", C.SOFT)
		if callbacks.onStartGoal then
			callbacks.onStartGoal(goal)
		end
	end

	local function openChat()
		if callbacks.onOpenChat then
			callbacks.onOpenChat()
		end
	end

	primary.MouseButton1Click:Connect(connect)
	testBtn.MouseButton1Click:Connect(testConnection)
	openChatBtn.MouseButton1Click:Connect(openChat)
	goalBtn.MouseButton1Click:Connect(startGoal)

	paintAll()

	return {
		root = root,
		setStatus = setStatus,
	}
end

return M