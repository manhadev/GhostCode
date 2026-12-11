--!nocheck
-- GhostCode API Selector
-- Script separado de configuracao: provedor, chave, modelos, GitHub e tools.

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ContentProvider = game:GetService("ContentProvider")

local VERSION = "1.1"
local ASSET = "rbxassetid://134236809965647"
local CONFIG_FILE = "GhostCode/config.json"
local SECRET_FILE = "GhostCode/secret"
local GITHUB_FILE = "GhostCode/github_token"
local KEY_DIR = "GhostCode/keys"

local function trim(s)
	return (string.match(tostring(s or ""), "^%s*(.-)%s*$"))
end

local function pickFont(name, fallback)
	local ok, font = pcall(function()
		return Enum.Font[name]
	end)
	return ok and font or fallback
end

local ENUM_REG = pickFont("Gotham", Enum.Font.SourceSans)
local ENUM_MED = pickFont("GothamMedium", ENUM_REG)
local ENUM_BOLD = pickFont("GothamBold", Enum.Font.SourceSansBold)

local function applyFont(inst, weight)
	local fallback = ENUM_REG
	local fontWeight = Enum.FontWeight and Enum.FontWeight.Regular or nil
	if weight == "medium" then
		fallback = ENUM_MED
		fontWeight = Enum.FontWeight and Enum.FontWeight.Medium or nil
	elseif weight == "bold" then
		fallback = ENUM_BOLD
		fontWeight = Enum.FontWeight and Enum.FontWeight.SemiBold or nil
	end
	inst.Font = fallback
	if Font and Font.new and fontWeight then
		pcall(function()
			inst.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", fontWeight, Enum.FontStyle.Normal)
		end)
	end
end

local PAL = {
	BLACK = Color3.fromRGB(0, 0, 0),
	SURFACE = Color3.fromRGB(14, 14, 14),
	ELEVATED = Color3.fromRGB(22, 22, 22),
	HOVER = Color3.fromRGB(32, 32, 32),
	BORDER = Color3.fromRGB(38, 38, 38),
	SOFT = Color3.fromRGB(58, 58, 58),
	WHITE = Color3.fromRGB(255, 255, 255),
	DIM = Color3.fromRGB(172, 172, 172),
	MUTED = Color3.fromRGB(108, 108, 108),
	BAD = Color3.fromRGB(240, 110, 110),
	OK = Color3.fromRGB(140, 220, 160),
	GRAD_A = Color3.fromRGB(14, 165, 233),
	GRAD_B = Color3.fromRGB(59, 130, 246),
	GRAD_C = Color3.fromRGB(99, 102, 241),
}

local function new(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props or {}) do
		inst[k] = v
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function round(parent, radius)
	return new("UICorner", { CornerRadius = UDim.new(0, radius or 8) }, parent)
end

local function stroke(parent, color)
	return new("UIStroke", {
		Color = color or PAL.BORDER,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function pad(parent, t, b, l, r)
	return new("UIPadding", {
		PaddingTop = UDim.new(0, t or 0),
		PaddingBottom = UDim.new(0, b or t or 0),
		PaddingLeft = UDim.new(0, l or t or 0),
		PaddingRight = UDim.new(0, r or l or t or 0),
	}, parent)
end

local function getViewport()
	local cam = workspace.CurrentCamera
	return (cam and cam.ViewportSize) or Vector2.new(1280, 720)
end

local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
end

local function hasFS()
	return type(writefile) == "function"
		and type(readfile) == "function"
		and type(isfile) == "function"
end

local function ensureFolder(path)
	if type(makefolder) == "function" then
		pcall(makefolder, path)
	end
end

local function readRaw(path)
	if not hasFS() then
		return nil
	end
	local ok, raw = pcall(function()
		if isfile(path) then
			return readfile(path)
		end
	end)
	if ok and type(raw) == "string" then
		return raw
	end
	return nil
end

local function writeRaw(path, text)
	if not hasFS() then
		return false
	end
	local ok = pcall(writefile, path, tostring(text or ""))
	return ok
end

local PROVIDERS = {
	{ id = "openai", name = "OpenAI", kind = "openai", base = "https://api.openai.com/v1",
		models = { "gpt-4o-mini", "gpt-4.1-mini", "gpt-4o", "o4-mini", "gpt-4.1" } },
	{ id = "anthropic", name = "Anthropic", kind = "anthropic", base = "https://api.anthropic.com/v1",
		models = { "claude-sonnet-4-5", "claude-haiku-4-5", "claude-opus-4-1" } },
	{ id = "gemini", name = "Gemini", kind = "gemini", base = "https://generativelanguage.googleapis.com/v1beta",
		models = { "gemini-2.5-flash", "gemini-2.5-pro", "gemini-2.0-flash" } },
	{ id = "openrouter", name = "OpenRouter", kind = "openai", base = "https://openrouter.ai/api/v1",
		models = { "anthropic/claude-sonnet-4.5", "openai/gpt-4o-mini", "deepseek/deepseek-chat", "google/gemini-2.5-flash" } },
	{ id = "groq", name = "Groq", kind = "openai", base = "https://api.groq.com/openai/v1",
		models = { "llama-3.3-70b-versatile", "openai/gpt-oss-120b", "qwen/qwen3-32b" } },
	{ id = "deepseek", name = "DeepSeek", kind = "openai", base = "https://api.deepseek.com/v1",
		models = { "deepseek-chat", "deepseek-reasoner" } },
	{ id = "mistral", name = "Mistral", kind = "openai", base = "https://api.mistral.ai/v1",
		models = { "mistral-large-latest", "mistral-small-latest", "codestral-latest" } },
	{ id = "xai", name = "xAI Grok", kind = "openai", base = "https://api.x.ai/v1",
		models = { "grok-4", "grok-3-mini" } },
	{ id = "ollama_local", name = "Ollama Local Gateway", kind = "openai", base = "http://127.0.0.1:8000/v1",
			models = { "llama3.2:1b" } },
	{ id = "custom", name = "Custom / Local", kind = "openai", base = "http://localhost:11434/v1",
		models = { "llama3.2", "qwen2.5-coder" } },
}

local TOOLS = {
	{ id = "github", name = "GitHub" },
	{ id = "daemon", name = "Daemon" },
	{ id = "vuln", name = "Vuln" },
	{ id = "wikipedia", name = "Wiki" },
	{ id = "duckduckgo", name = "Busca" },
	{ id = "rawFetch", name = "Raw" },
}

local function providerById(id)
	for _, p in ipairs(PROVIDERS) do
		if p.id == id then
			return p
		end
	end
	return PROVIDERS[1]
end

local function getGenv()
	local ok, env = pcall(function()
		return getgenv()
	end)
	if ok and type(env) == "table" then
		return env
	end
	return _G
end

local function resolveHttp()
	local genv = getGenv()
	if type(genv.request) == "function" then
		return genv.request
	end
	if type(genv.http_request) == "function" then
		return genv.http_request
	end
	if type(genv.syn) == "table" and type(genv.syn.request) == "function" then
		return genv.syn.request
	end
	if type(genv.http) == "table" and type(genv.http.request) == "function" then
		return genv.http.request
	end
	return nil
end

local function validateUrl(url)
	url = trim(url)
	if url == "" then
		return nil
	end
	if not string.match(url, "^https?://") then
		return nil
	end
	return url
end

local function fetchText(url, opts)
	opts = opts or {}
	url = validateUrl(url)
	if not url then
		return 0, "URL invalida"
	end
	local headers = {}
	for k, v in pairs(opts.headers or {}) do
		headers[tostring(k)] = tostring(v)
	end
	headers["User-Agent"] = headers["User-Agent"] or "GhostCode-Setup/" .. VERSION
	local method = opts.method or "GET"
	local status, body = 0, ""
	local req = resolveHttp()
	if type(req) == "function" then
		local ok, res = pcall(req, {
			Url = url,
			Method = method,
			Headers = headers,
			Body = opts.body,
			Timeout = 20,
		})
		if ok and type(res) == "table" then
			status = tonumber(res.StatusCode or res.Status or res.status) or 0
			body = tostring(res.Body or res.body or res.Content or "")
		else
			body = tostring(res)
		end
	else
		local ok, res = pcall(function()
			if method == "GET" then
				return HttpService:GetAsync(url, true, headers)
			end
			return HttpService:RequestAsync({ Url = url, Method = method, Headers = headers, Body = opts.body })
		end)
		if ok then
			if type(res) == "table" then
				status = tonumber(res.StatusCode) or 0
				body = tostring(res.Body or "")
			else
				status = 200
				body = tostring(res)
			end
		else
			body = tostring(res)
		end
	end
	if #body > 400000 then
		body = string.sub(body, 1, 400000)
	end
	return status, body
end

local function loadState()
	local state = {
		provider = "openai",
		model = "gpt-4o-mini",
		baseUrl = "",
		githubRepo = "manhadev/GhostCode",
		githubToken = "",
		tools = { github = true, daemon = true, vuln = true, wikipedia = true, duckduckgo = true, rawFetch = true },
		keys = {},
		raw = {},
	}

	local raw = readRaw(CONFIG_FILE)
	if raw then
		local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and type(data) == "table" then
			state.raw = data
			if type(data.provider) == "string" then
				state.provider = data.provider
			end
			if type(data.model) == "string" then
				state.model = data.model
			end
			if type(data.baseUrl) == "string" then
				state.baseUrl = data.baseUrl
			end
			if type(data.githubRepo) == "string" and trim(data.githubRepo) ~= "" then
				state.githubRepo = data.githubRepo
			end
			if type(data.tools) == "table" then
				for key, value in pairs(data.tools) do
					state.tools[key] = value ~= false
				end
			end
		end
	end

	local legacy = readRaw(SECRET_FILE)
	legacy = trim(legacy or "")

	ensureFolder("GhostCode")
	ensureFolder(KEY_DIR)
	for _, p in ipairs(PROVIDERS) do
		local value = trim(readRaw(KEY_DIR .. "/" .. p.id) or "")
		if value == "" and legacy ~= "" and p.id == state.provider then
			value = legacy
		end
		state.keys[p.id] = value
	end
	if trim(state.keys[state.provider] or "") == "" and legacy ~= "" then
		state.keys[state.provider] = legacy
	end

	state.githubToken = trim(readRaw(GITHUB_FILE) or "")
	return state
end

local function saveState(state)
	ensureFolder("GhostCode")
	ensureFolder(KEY_DIR)

	local data = {}
	for k, v in pairs(state.raw or {}) do
		data[k] = v
	end
	data.provider = state.provider
	data.model = state.model
	data.baseUrl = state.baseUrl
	data.githubRepo = state.githubRepo
	data.tools = state.tools
	data.apiKey = ""
	data.githubToken = ""
	writeRaw(CONFIG_FILE, HttpService:JSONEncode(data))

	for _, p in ipairs(PROVIDERS) do
		local key = trim(state.keys[p.id] or "")
		writeRaw(KEY_DIR .. "/" .. p.id, key)
	end
	writeRaw(SECRET_FILE, trim(state.keys[state.provider] or ""))
	writeRaw(GITHUB_FILE, state.githubToken)

	local sharedCfg = {}
	for k, v in pairs(data) do
		sharedCfg[k] = v
	end
	sharedCfg.provider = state.provider
	sharedCfg.model = state.model
	sharedCfg.baseUrl = state.baseUrl
	sharedCfg.githubRepo = state.githubRepo
	sharedCfg.apiKey = trim(state.keys[state.provider] or "")
	sharedCfg.githubToken = state.githubToken
	sharedCfg.tools = state.tools

	if shared then
		shared.GhostCodeConfig = sharedCfg
		local runtime = shared.GhostCodeSetupAI
		if type(runtime) == "table" and type(runtime.apply) == "function" then
			pcall(runtime.apply, sharedCfg)
		end
	end
	return sharedCfg
end

local function modelHeaders(p, key)
	local headers = { ["Content-Type"] = "application/json" }
	if p.kind == "anthropic" then
		if key ~= "" then
			headers["x-api-key"] = key
		end
		headers["anthropic-version"] = "2023-06-01"
	elseif p.kind == "gemini" then
		headers["x-goog-api-key"] = key
	else
		if key ~= "" then
			headers.Authorization = "Bearer " .. key
		end
	end
	return headers
end

local function modelsEndpoint(p, base, key)
	if p.id == "openrouter" then
		return "https://openrouter.ai/api/v1/models"
	end
	if p.kind == "gemini" then
		return base .. "/models?key=" .. HttpService:UrlEncode(key)
	end
	return base .. "/models"
end

local function parseModels(p, body)
	local ok, data = pcall(HttpService.JSONDecode, HttpService, body)
	if not ok or type(data) ~= "table" then
		return {}
	end
	local list = {}
	if type(data.data) == "table" then
		for _, item in ipairs(data.data) do
			if type(item) == "table" then
				local id = item.id or item.name
				if type(id) == "string" and id ~= "" then
					if p.kind == "gemini" then
						id = string.gsub(id, "^models/", "")
					end
					list[#list + 1] = id
				end
			end
		end
	elseif type(data.models) == "table" then
		for _, item in ipairs(data.models) do
			if type(item) == "table" and type(item.name) == "string" then
				list[#list + 1] = string.gsub(item.name, "^models/", "")
			end
		end
	end
	table.sort(list)
	local seen, unique = {}, {}
	for _, id in ipairs(list) do
		if not seen[id] then
			seen[id] = true
			unique[#unique + 1] = id
		end
	end
	return unique
end

local App = { gui = nil }
local State = loadState()

local function openGui()
	if App.gui then
		App.gui:Destroy()
		App.gui = nil
	end

	State = loadState()

	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui", 20) or localPlayer:FindFirstChildOfClass("PlayerGui")
	local old = playerGui:FindFirstChild("GhostCodeSetup")
	if old then
		old:Destroy()
	end

	local gui = new("ScreenGui", {
		Name = "GhostCodeSetup",
		ResetOnSpawn = false,
		DisplayOrder = 70,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = true,
	}, playerGui)
	App.gui = gui

	local BASE_W, BASE_H = 560, 660
	local win = new("Frame", {
		Name = "SetupWindow",
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromOffset(BASE_W, BASE_H),
		BackgroundColor3 = PAL.BLACK,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, gui)
	round(win, 14)
	stroke(win, PAL.SOFT)

	local scaleObj = new("UIScale", {}, win)
	local function updateScale()
		if not win.Parent then
			return
		end
		local vp = getViewport()
		local isMobile = vp.X < 760
		local margin = isMobile and 12 or 28
		local target = math.min((vp.X - margin) / BASE_W, (vp.Y - margin) / BASE_H)
		target = math.clamp(target, 0.56, 1.22)
		scaleObj.Scale = target
		local abs = win.AbsolutePosition
		local size = win.AbsoluteSize
		local nx = math.clamp(abs.X, 4, math.max(4, vp.X - size.X - 4))
		local ny = math.clamp(abs.Y, 4, math.max(4, vp.Y - size.Y - 4))
		win.Position = UDim2.fromOffset(nx, ny)
	end
	updateScale()
	do
		local vp = getViewport()
		local w, h = BASE_W * scaleObj.Scale, BASE_H * scaleObj.Scale
		win.Position = UDim2.fromOffset(math.max(4, (vp.X - w) / 2), math.max(4, (vp.Y - h) / 2))
	end

	local cam = workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	local dragging, dragStart, dragOffset = false, Vector2.zero, Vector2.zero
	local header = new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 56),
		BackgroundColor3 = PAL.BLACK,
		BorderSizePixel = 0,
	}, win)
	new("Frame", {
		Position = UDim2.new(0, 0, 1, -1),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = PAL.BORDER,
		BorderSizePixel = 0,
	}, header)

	header.InputBegan:Connect(function(input)
		if isPress(input) then
			dragging = true
			dragStart = Vector2.new(input.Position.X, input.Position.Y)
			local abs = win.AbsolutePosition
			dragOffset = Vector2.new(abs.X, abs.Y)
			win.AnchorPoint = Vector2.new(0, 0)
			win.Position = UDim2.fromOffset(abs.X, abs.Y)
		end
	end)
	local UIS = game:GetService("UserInputService")
	UIS.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		if input.UserInputType ~= Enum.UserInputType.MouseMovement
			and input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if not win.Parent then
			dragging = false
			return
		end
		local delta = Vector2.new(input.Position.X, input.Position.Y) - dragStart
		local vp = getViewport()
		local size = win.AbsoluteSize
		win.Position = UDim2.fromOffset(
			math.clamp(dragOffset.X + delta.X, 4, math.max(4, vp.X - size.X - 4)),
			math.clamp(dragOffset.Y + delta.Y, 4, math.max(4, vp.Y - 48 - 4))
		)
	end)
	UIS.InputEnded:Connect(function(input)
		if isPress(input) then
			dragging = false
		end
	end)

	local logo = new("ImageLabel", {
		Position = UDim2.fromOffset(16, 17),
		Size = UDim2.fromOffset(24, 24),
		BackgroundTransparency = 1,
		Image = ASSET,
		ScaleType = Enum.ScaleType.Fit,
	}, header)
	pcall(function()
		ContentProvider:PreloadAsync({ logo })
	end)

	local title = new("TextLabel", {
		Position = UDim2.fromOffset(50, 12),
		Size = UDim2.fromOffset(220, 18),
		BackgroundTransparency = 1,
		Text = "API SELECTOR",
		TextColor3 = PAL.WHITE,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, header)
	applyFont(title, "bold")

	local sub = new("TextLabel", {
		Position = UDim2.fromOffset(50, 30),
		Size = UDim2.fromOffset(320, 14),
		BackgroundTransparency = 1,
		Text = "GhostCode · conexao, modelos e ferramentas",
		TextColor3 = PAL.MUTED,
		TextSize = 10,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, header)
	applyFont(sub, "regular")

	local close = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = PAL.SURFACE,
		BorderSizePixel = 0,
		Text = "×",
		TextColor3 = PAL.DIM,
		TextSize = 16,
		AutoButtonColor = false,
	}, header)
	applyFont(close, "medium")
	round(close, 7)
	close.MouseEnter:Connect(function()
		close.BackgroundColor3 = PAL.HOVER
		close.TextColor3 = PAL.WHITE
	end)
	close.MouseLeave:Connect(function()
		close.BackgroundColor3 = PAL.SURFACE
		close.TextColor3 = PAL.DIM
	end)
	close.MouseButton1Click:Connect(function()
		gui:Destroy()
		App.gui = nil
	end)

	local content = new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.new(1, 0, 1, -56 - 62),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = PAL.SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, win)
	new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 14),
	}, content)
	pad(content, 16, 16, 16, 16)

	local function sectionLabel(text, order)
		local label = new("TextLabel", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 16),
			BackgroundTransparency = 1,
			Text = text,
			TextColor3 = PAL.MUTED,
			TextSize = 9,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Bottom,
		}, content)
		applyFont(label, "bold")
		return label
	end

	sectionLabel("PROVEDOR", 1)

	local grid = new("Frame", {
		LayoutOrder = 2,
		Size = UDim2.new(1, 0, 0, 3 * 40 - 6),
		BackgroundTransparency = 1,
	}, content)
	new("UIGridLayout", {
		CellSize = UDim2.new(1 / 3, -8, 0, 34),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)

	local selectedProvider = State.provider
	local providerButtons = {}
	local onProviderChanged

	local function paintProviders()
		for id, button in pairs(providerButtons) do
			local active = id == selectedProvider
			button.BackgroundColor3 = active and PAL.WHITE or PAL.SURFACE
			button.TextColor3 = active and PAL.BLACK or PAL.DIM
		end
	end

	for index, p in ipairs(PROVIDERS) do
		local button = new("TextButton", {
			LayoutOrder = index,
			Size = UDim2.new(1, 0, 1, 0),
			BackgroundColor3 = PAL.SURFACE,
			BorderSizePixel = 0,
			Text = p.name,
			TextColor3 = PAL.DIM,
			TextSize = 10,
			AutoButtonColor = false,
			ClipsDescendants = true,
		}, grid)
		applyFont(button, "medium")
		round(button, 7)
		stroke(button, PAL.BORDER)
		button.MouseButton1Click:Connect(function()
			selectedProvider = p.id
			paintProviders()
			onProviderChanged()
		end)
		button.MouseEnter:Connect(function()
			if selectedProvider ~= p.id then
				button.BackgroundColor3 = PAL.HOVER
			end
		end)
		button.MouseLeave:Connect(function()
			paintProviders()
		end)
		providerButtons[p.id] = button
	end
	paintProviders()

	sectionLabel("CONEXAO", 3)

	local keyBox = new("Frame", {
		LayoutOrder = 4,
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundColor3 = PAL.SURFACE,
		BorderSizePixel = 0,
	}, content)
	round(keyBox, 9)
	stroke(keyBox, PAL.BORDER)

	local keyLabel = new("TextLabel", {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.fromOffset(52, 40),
		BackgroundTransparency = 1,
		Text = "API KEY",
		TextColor3 = PAL.MUTED,
		TextSize = 9,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, keyBox)
	applyFont(keyLabel, "bold")

	local keyInput = new("TextBox", {
		Position = UDim2.fromOffset(64, 0),
		Size = UDim2.new(1, -64 - 76, 1, 0),
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Text = "",
		PlaceholderText = "cole a chave do provedor",
		PlaceholderColor3 = PAL.MUTED,
		TextColor3 = PAL.WHITE,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, keyBox)
	applyFont(keyInput, "regular")
	pad(keyInput, 0, 0, 2, 2)

	local showBtn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(64, 26),
		BackgroundColor3 = PAL.BLACK,
		BorderSizePixel = 0,
		Text = "mostrar",
		TextColor3 = PAL.DIM,
		TextSize = 9,
		AutoButtonColor = false,
	}, keyBox)
	applyFont(showBtn, "medium")
	round(showBtn, 5)
	stroke(showBtn, PAL.BORDER)
	pad(showBtn, 0, 0, 6, 6)

	local baseBox = new("Frame", {
		LayoutOrder = 5,
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = PAL.SURFACE,
		BorderSizePixel = 0,
	}, content)
	round(baseBox, 9)
	stroke(baseBox, PAL.BORDER)
	local baseLabel = new("TextLabel", {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.fromOffset(52, 36),
		BackgroundTransparency = 1,
		Text = "BASE URL",
		TextColor3 = PAL.MUTED,
		TextSize = 9,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, baseBox)
	applyFont(baseLabel, "bold")
	local baseInput = new("TextBox", {
		Position = UDim2.fromOffset(64, 0),
		Size = UDim2.new(1, -76, 1, 0),
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Text = State.baseUrl,
		PlaceholderText = "opcional (proxy ou local)",
		PlaceholderColor3 = PAL.MUTED,
		TextColor3 = PAL.DIM,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, baseBox)
	applyFont(baseInput, "regular")

	sectionLabel("MODELO", 6)

	local modelBar = new("Frame", {
		LayoutOrder = 7,
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
	}, content)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 6),
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, modelBar)

	local filter = new("TextBox", {
		Size = UDim2.new(1, -110, 1, 0),
		BackgroundColor3 = PAL.SURFACE,
		BorderSizePixel = 0,
		ClearTextOnFocus = false,
		Text = "",
		PlaceholderText = "filtrar modelos",
		PlaceholderColor3 = PAL.MUTED,
		TextColor3 = PAL.WHITE,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, modelBar)
	applyFont(filter, "regular")
	round(filter, 8)
	stroke(filter, PAL.BORDER)
	pad(filter, 0, 0, 10, 10)

	local fetchBtn = new("TextButton", {
		Size = UDim2.fromOffset(104, 34),
		BackgroundColor3 = PAL.BLACK,
		BorderSizePixel = 0,
		Text = "Buscar",
		TextColor3 = PAL.WHITE,
		TextSize = 10,
		AutoButtonColor = false,
	}, modelBar)
	applyFont(fetchBtn, "bold")
	round(fetchBtn, 8)
	stroke(fetchBtn, PAL.SOFT)

	local listFrame = new("ScrollingFrame", {
		LayoutOrder = 8,
		Size = UDim2.new(1, 0, 0, 152),
		BackgroundColor3 = PAL.SURFACE,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = PAL.SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, content)
	round(listFrame, 9)
	stroke(listFrame, PAL.BORDER)
	pad(listFrame, 6, 6, 6, 6)
	new("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 3),
	}, listFrame)

	local models = {}
	if type(State.raw.fetchedModels) == "table" then
		models = table.clone(State.raw.fetchedModels)
	end
	if #models == 0 then
		models = table.clone(providerById(State.provider).models)
	end

	local selectedModel = State.model
	local listButtons = {}

	local function renderModels(query)
		for _, child in ipairs(listFrame:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		listButtons = {}
		query = string.lower(trim(query or ""))
		local shown = 0
		for _, id in ipairs(models) do
			if query == "" or string.find(string.lower(id), query, 1, true) then
				shown += 1
				local active = id == selectedModel
				local item = new("TextButton", {
					LayoutOrder = shown,
					Size = UDim2.new(1, 0, 0, 28),
					BackgroundColor3 = active and PAL.WHITE or PAL.ELEVATED,
					BorderSizePixel = 0,
					Text = (active and "✓  " or "") .. id,
					TextColor3 = active and PAL.BLACK or PAL.WHITE,
					TextSize = 10,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					AutoButtonColor = false,
				}, listFrame)
				applyFont(item, active and "bold" or "regular")
				round(item, 6)
				pad(item, 0, 0, 10, 10)
				item.MouseButton1Click:Connect(function()
					selectedModel = id
					State.model = id
					renderModels(filter.Text)
				end)
				listButtons[#listButtons + 1] = item
			end
			if shown >= 300 then
				break
			end
		end
		if shown == 0 then
			local empty = new("TextLabel", {
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, 28),
				BackgroundTransparency = 1,
				Text = "nenhum modelo; use Buscar ou digite no campo",
				TextColor3 = PAL.MUTED,
				TextSize = 10,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, listFrame)
			applyFont(empty, "regular")
		end
	end

	filter:GetPropertyChangedSignal("Text"):Connect(function()
		renderModels(filter.Text)
	end)

	local statusLabel

	local function setStatus(text, color)
		if statusLabel then
			statusLabel.Text = tostring(text or "")
			statusLabel.TextColor3 = color or PAL.MUTED
		end
	end

	local function currentKey()
		return trim(State.keys[selectedProvider] or "")
	end

	local function refreshKeyInput()
		local key = currentKey()
		keyInput.Text = key
		keyInput.TextEditable = true
		showBtn.Text = "ocultar"
	end

	local keyVisible = true
	showBtn.MouseButton1Click:Connect(function()
		keyVisible = not keyVisible
		if keyVisible then
			keyInput.Text = currentKey()
			keyInput.TextEditable = true
			showBtn.Text = "ocultar"
		else
			local key = currentKey()
			keyInput.Text = key ~= "" and string.rep("•", math.min(#key, 40)) or ""
			keyInput.TextEditable = false
			showBtn.Text = "mostrar"
		end
	end)

	keyInput:GetPropertyChangedSignal("Text"):Connect(function()
		if keyInput.TextEditable then
			State.keys[selectedProvider] = keyInput.Text
		end
	end)

	local function setModels(list, source)
		models = list
		State.raw.fetchedModels = list
		State.raw.modelsSource = source or "remoto"
		if #models > 0 then
			local found = false
			for _, id in ipairs(models) do
				if id == selectedModel then
					found = true
					break
				end
			end
			if not found then
				selectedModel = models[1]
				State.model = selectedModel
			end
		end
		renderModels(filter.Text)
	end

	local function fetchModels()
		local p = providerById(selectedProvider)
		local key = currentKey()
		local base = trim(baseInput.Text)
		if base == "" then
			base = p.base
		end
		if key == "" and p.id ~= "openrouter" and p.id ~= "custom" then
			setStatus("informe a API key para buscar modelos", PAL.BAD)
			return
		end
		setStatus("buscando modelos...", PAL.DIM)
		local url = modelsEndpoint(p, base, key)
		local status, body = fetchText(url, { headers = modelHeaders(p, key) })
		if status ~= 200 then
			setStatus("HTTP " .. tostring(status) .. " · " .. string.sub(body, 1, 120), PAL.BAD)
			return
		end
		local list = parseModels(p, body)
		if #list == 0 then
			setStatus("resposta sem modelos", PAL.BAD)
			return
		end
		setModels(list, "remoto")
		setStatus(tostring(#list) .. " modelos encontrados", PAL.OK)
	end

	fetchBtn.MouseButton1Click:Connect(fetchModels)

	onProviderChanged = function()
		local p = providerById(selectedProvider)
		baseInput.Text = p.base
		refreshKeyInput()
		local defaults = table.clone(p.models)
		local found = false
		for _, id in ipairs(defaults) do
			if id == selectedModel then
				found = true
				break
			end
		end
		if not found and #defaults > 0 then
			selectedModel = defaults[1]
			State.model = selectedModel
		end
		models = defaults
		State.raw.fetchedModels = defaults
		State.raw.modelsSource = "lista padrao"
		renderModels(filter.Text)
		setStatus(p.name .. " selecionado", PAL.MUTED)
	end

	sectionLabel("FERRAMENTAS", 9)

	local toolsRow = new("Frame", {
		LayoutOrder = 10,
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundTransparency = 1,
	}, content)
	new("UIGridLayout", {
		CellSize = UDim2.new(1 / 3, -6, 0, 30),
		CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, toolsRow)

	local toolButtons = {}
	local function paintTools()
		for id, button in pairs(toolButtons) do
			local active = State.tools[id] ~= false
			button.BackgroundColor3 = active and PAL.WHITE or PAL.SURFACE
			button.TextColor3 = active and PAL.BLACK or PAL.DIM
			button.Text = (active and "● " or "○ ") .. (button:GetAttribute("Label") or id)
		end
	end
	for index, tool in ipairs(TOOLS) do
		local button = new("TextButton", {
			LayoutOrder = index,
			Text = tool.name,
			BackgroundColor3 = PAL.SURFACE,
			BorderSizePixel = 0,
			TextColor3 = PAL.DIM,
			TextSize = 9,
			AutoButtonColor = false,
		}, toolsRow)
		button:SetAttribute("Label", tool.name)
		applyFont(button, "medium")
		round(button, 6)
		stroke(button, PAL.BORDER)
		button.MouseButton1Click:Connect(function()
			State.tools[tool.id] = State.tools[tool.id] == false
			paintTools()
		end)
		toolButtons[tool.id] = button
	end
	paintTools()

	sectionLabel("GITHUB", 11)

	local ghBox = new("Frame", {
		LayoutOrder = 12,
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = PAL.SURFACE,
		BorderSizePixel = 0,
	}, content)
	round(ghBox, 9)
	stroke(ghBox, PAL.BORDER)
	local ghLabel = new("TextLabel", {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.fromOffset(52, 36),
		BackgroundTransparency = 1,
		Text = "TOKEN",
		TextColor3 = PAL.MUTED,
		TextSize = 9,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, ghBox)
	applyFont(ghLabel, "bold")
	local ghInput = new("TextBox", {
		Position = UDim2.fromOffset(64, 0),
		Size = UDim2.new(1, -76, 1, 0),
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Text = State.githubToken,
		PlaceholderText = "opcional: token para buscar codigo e evitar limite",
		PlaceholderColor3 = PAL.MUTED,
		TextColor3 = PAL.WHITE,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, ghBox)
	applyFont(ghInput, "regular")
	ghInput:GetPropertyChangedSignal("Text"):Connect(function()
		State.githubToken = trim(ghInput.Text)
	end)

	local repoBox = new("Frame", {
		LayoutOrder = 13,
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = PAL.SURFACE,
		BorderSizePixel = 0,
	}, content)
	round(repoBox, 9)
	stroke(repoBox, PAL.BORDER)
	local repoLabel = new("TextLabel", {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.fromOffset(52, 36),
		BackgroundTransparency = 1,
		Text = "REPO",
		TextColor3 = PAL.MUTED,
		TextSize = 9,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, repoBox)
	applyFont(repoLabel, "bold")
	local repoInput = new("TextBox", {
		Position = UDim2.fromOffset(64, 0),
		Size = UDim2.new(1, -76, 1, 0),
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Text = State.githubRepo,
		PlaceholderText = "dono/repositorio",
		PlaceholderColor3 = PAL.MUTED,
		TextColor3 = PAL.WHITE,
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, repoBox)
	applyFont(repoInput, "regular")
	repoInput:GetPropertyChangedSignal("Text"):Connect(function()
		State.githubRepo = trim(repoInput.Text)
	end)

	sectionLabel("ATALHOS", 14)

	local quickRow = new("Frame", {
		LayoutOrder = 15,
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundTransparency = 1,
	}, content)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 6),
	}, quickRow)

	local function quickButton(text, width, onClick)
		local button = new("TextButton", {
			Size = UDim2.fromOffset(width, 30),
			BackgroundColor3 = PAL.SURFACE,
			BorderSizePixel = 0,
			Text = text,
			TextColor3 = PAL.WHITE,
			TextSize = 9,
			AutoButtonColor = false,
		}, quickRow)
		applyFont(button, "bold")
		round(button, 6)
		stroke(button, PAL.BORDER)
		button.MouseButton1Click:Connect(onClick)
		return button
	end

	quickButton("Testar chave", 104, function()
		local p = providerById(selectedProvider)
		local key = currentKey()
		if key == "" then
			setStatus("cole a API key antes de testar", PAL.BAD)
			return
		end
		setStatus("testando " .. p.name .. "...", PAL.DIM)
		local base = trim(baseInput.Text)
		if base == "" then
			base = p.base
		end
		local ok, err
		if p.kind == "anthropic" then
			ok, err = fetchText(base .. "/models", { headers = modelHeaders(p, key) })
		elseif p.kind == "gemini" then
			ok, err = fetchText(base .. "/models?key=" .. HttpService:UrlEncode(key), { headers = modelHeaders(p, key) })
		else
			ok, err = fetchText(base .. "/models", { headers = modelHeaders(p, key) })
		end
		if ok == 200 then
			setStatus("chave valida", PAL.OK)
		else
			setStatus("HTTP " .. tostring(ok) .. " · " .. string.sub(tostring(err), 1, 120), PAL.BAD)
		end
	end)

	quickButton("Abrir GitHub", 104, function()
		local repo = trim(repoInput.Text)
		if repo == "" then
			setStatus("informe dono/repositorio", PAL.BAD)
			return
		end
		local ok = pcall(function()
			local genv = getGenv()
			if type(genv.setclipboard) == "function" then
				genv.setclipboard("https://github.com/" .. repo)
			end
		end)
		setStatus(ok and "link copiado" or ("https://github.com/" .. repo), PAL.DIM)
	end)

	quickButton("Limpar chave", 104, function()
		State.keys[selectedProvider] = ""
		keyInput.Text = ""
		setStatus("chave removida desta sessao; aplique para salvar", PAL.MUTED)
	end)

	local footer = new("Frame", {
		Name = "Footer",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 62),
		BackgroundColor3 = PAL.BLACK,
		BorderSizePixel = 0,
	}, win)
	new("Frame", {
		Position = UDim2.new(0, 0, 1, -62),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = PAL.BORDER,
		BorderSizePixel = 0,
	}, win)

	statusLabel = new("TextLabel", {
		Position = UDim2.fromOffset(16, 12),
		Size = UDim2.new(1, -16 - 140, 0, 38),
		BackgroundTransparency = 1,
		Text = "pronto",
		TextColor3 = PAL.MUTED,
		TextSize = 10,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
	}, footer)
	applyFont(statusLabel, "regular")

	local applyBtn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(120, 38),
		BackgroundColor3 = PAL.WHITE,
		BorderSizePixel = 0,
		Text = "Aplicar",
		TextColor3 = PAL.BLACK,
		TextSize = 11,
		AutoButtonColor = false,
	}, footer)
	applyFont(applyBtn, "bold")
	round(applyBtn, 8)

	applyBtn.MouseButton1Click:Connect(function()
		State.provider = selectedProvider
		State.model = selectedModel or State.model
		State.baseUrl = trim(baseInput.Text)
		State.githubRepo = trim(repoInput.Text)
		State.raw.fetchedModels = models
		local ok = saveState(State)
		if ok then
			setStatus("aplicado · " .. providerById(State.provider).name .. " · " .. State.model, PAL.OK)
		else
			setStatus("nao consegui salvar (executor sem writefile)", PAL.BAD)
		end
	end)

	local function addResizeGrip()
		local grip = new("TextButton", {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, 0, 1, 0),
			Size = UDim2.fromOffset(20, 20),
			BackgroundTransparency = 1,
			Text = "◢",
			TextColor3 = PAL.MUTED,
			TextSize = 11,
			AutoButtonColor = false,
			ZIndex = 40,
		}, win)
		applyFont(grip, "medium")

		local resizing, startPos, startSize = false, Vector2.zero, Vector2.zero
		grip.InputBegan:Connect(function(input)
			if isPress(input) then
				resizing = true
				startPos = Vector2.new(input.Position.X, input.Position.Y)
				startSize = Vector2.new(win.Size.X.Offset, win.Size.Y.Offset)
			end
		end)
		UIS.InputChanged:Connect(function(input)
			if not resizing then
				return
			end
			if input.UserInputType ~= Enum.UserInputType.MouseMovement
				and input.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			if not win.Parent then
				resizing = false
				return
			end
			local delta = (Vector2.new(input.Position.X, input.Position.Y) - startPos) / math.max(scaleObj.Scale, 0.01)
			local vp = getViewport()
			win.Size = UDim2.fromOffset(
				math.clamp(startSize.X + delta.X, 430, math.min(900, (vp.X - 8) / math.max(scaleObj.Scale, 0.01))),
				math.clamp(startSize.Y + delta.Y, 480, math.min(1000, (vp.Y - 8) / math.max(scaleObj.Scale, 0.01)))
			)
		end)
		UIS.InputEnded:Connect(function(input)
			if isPress(input) then
				resizing = false
			end
		end)
	end
	addResizeGrip()

	local function refreshAll()
		baseInput.Text = State.baseUrl ~= "" and State.baseUrl or providerById(selectedProvider).base
		ghInput.Text = State.githubToken
		repoInput.Text = State.githubRepo
		refreshKeyInput()
		models = {}
		if type(State.raw.fetchedModels) == "table" then
			models = table.clone(State.raw.fetchedModels)
		end
		if #models == 0 then
			models = table.clone(providerById(selectedProvider).models)
		end
		renderModels("")
		paintProviders()
		paintTools()
	end

	refreshAll()
	renderModels("")
end

if shared then
	shared.GhostCodeSetup = { open = openGui, version = VERSION }
end

openGui()
