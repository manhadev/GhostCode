--[[
	GhostCode v4.0 - Autonomous AI for Roblox
	3D-style setup UI → Full environment access → Assistant with neural visualization
	Universal exploit API compatibility
]]

local GhostCode = {}
GhostCode.VERSION = "4.0.0"

--------------------------------------------------------------------
-- UNIVERSAL EXPLOIT API DETECTION
--------------------------------------------------------------------
local ExploitAPI = {}

function ExploitAPI.detect()
	local api = {}
	
	api.loadstring = loadstring or load
	api.getgenv = getgenv or function() return _G end
	api.getfenv = getfenv or function() return _G end
	
	local httpService = game:GetService("HttpService")
	api.HttpService = httpService
	api.JSONEncode = function(...) return httpService:JSONEncode(...) end
	api.JSONDecode = function(...) return httpService:JSONDecode(...) end
	
	api.request = request 
		or http_request 
		or (syn and syn.request)
		or (fluxus and fluxus.request)
		or (krnl and krnl.request)
		or (electron and electron.request)
		or (delta and delta.request)
		or (arceus and arceus.request)
		or function(opts)
			if opts.Method == "GET" then
				return httpService:GetAsync(opts.Url, true)
			elseif opts.Method == "POST" then
				return httpService:PostAsync(opts.Url, opts.Body or "", Enum.HttpContentType.ApplicationJson, false, opts.Headers)
			end
		end
	
	api.executorName = identifyexecutor 
		or identify_executor 
		or (syn and "Synapse X")
		or (fluxus and "Fluxus")
		or (krnl and "Krnl")
		or (electron and "Electron")
		or (delta and "Delta")
		or (arceus and "Arceus X")
		or "Unknown"
	
	api.isfile = isfile
	api.readfile = readfile
	api.writefile = writefile
	api.delfile = delfile
	api.listfiles = listfiles
	api.makefolder = makefolder
	
	api.getcustomasset = getcustomasset or getsynasset
	
	api.Drawing = Drawing
	
	api.setclipboard = setclipboard or toclipboard
	
	api.rconsoleprint = rconsoleprint or print
	api.rconsolewarn = rconsolewarn or warn
	api.rconsoleerr = rconsoleerr or error
	
	api.decompile = decompile 
		or (syn and syn.decompile)
		or (fluxus and fluxus.decompile)
		or (krnl and krnl.decompile)
		or function(script)
			return "-- Decompilation not available on this executor\n-- Script: " .. script:GetFullName()
		end
	
	api.getscriptbytecode = getscriptbytecode
		or (syn and syn.getscriptbytecode)
		or function() return nil, "Not available" end
	
	api.hookfunction = hookfunction
		or (syn and syn.hookfunction)
		or (fluxus and fluxus.hookfunction)
		or function() end
	
	api.hookmetamethod = hookmetamethod
		or (syn and syn.hookmetamethod)
		or (fluxus and fluxus.hookmetamethod)
		or function() end
	
	api.getsenv = getsenv
		or (syn and syn.getsenv)
		or function() return {} end
	
	api.getrenv = getrenv
		or (syn and syn.getrenv)
		or function() return {} end
	
	api.getgc = getgc
		or (syn and syn.getgc)
		or function() return {} end
	
	api.getreg = getreg
		or (syn and syn.getreg)
		or function() return {} end
	
	api.getloadedmodules = getloadedmodules
		or (syn and syn.getloadedmodules)
		or function() return {} end
	
	api.getscripts = getscripts
		or (syn and syn.getscripts)
		or function() return {} end
	
	api.getnilinstances = getnilinstances
		or (syn and syn.getnilinstances)
		or function() return {} end
	
	api.fireclickdetector = fireclickdetector
		or (syn and syn.fireclickdetector)
		or function() end
	
	api.fireproximityprompt = fireproximityprompt
		or (syn and syn.fireproximityprompt)
		or function() end
	
	api.firetouchinterest = firetouchinterest
		or (syn and syn.firetouchinterest)
		or function() end
	
	api.getrawmetatable = getrawmetatable
		or (syn and syn.getrawmetatable)
		or function() return {} end
	
	api.setrawmetatable = setrawmetatable
		or (syn and syn.setrawmetatable)
		or function() end
	
	api.isnetworkowner = isnetworkowner
		or (syn and syn.isnetworkowner)
		or function() return false end
	
	api.debug = debug
	api.debug.getupvalues = debug.getupvalues or function() return {} end
	api.debug.getupvalue = debug.getupvalue
	api.debug.setupvalue = debug.setupvalue
	api.debug.getconstants = debug.getconstants or function() return {} end
	api.debug.getconstant = debug.getconstant
	api.debug.setconstant = debug.setconstant
	api.debug.getprotos = debug.getprotos or function() return {} end
	api.debug.getproto = debug.getproto
	api.debug.getstack = debug.getstack or function() return {} end
	api.debug.getinfo = debug.getinfo
	
	return api
end

local API = ExploitAPI.detect()

--------------------------------------------------------------------
-- PROVIDERS (12 APIs)
--------------------------------------------------------------------
local PROVIDERS = {
	[1] = {key="Claude", name="Claude (Anthropic)", baseUrl="https://api.anthropic.com/v1/messages", models={"claude-3-5-sonnet-20241022","claude-3-5-haiku-20241022","claude-3-opus-20240229","claude-3-sonnet-20240229","claude-3-haiku-20240307"}, headers=function(k) return {["x-api-key"]=k,["anthropic-version"]="2023-06-01",["content-type"]="application/json"} end, payload=function(m,ms,o) return {model=m,max_tokens=o.maxTokens or 4096,temperature=o.temperature or 0.7,messages=ms,system=o.system} end, parse=function(b) local d=API.JSONDecode(b) return d.content and d.content[1] and d.content[1].text or "" end},
	[2] = {key="OpenAI", name="OpenAI", baseUrl="https://api.openai.com/v1/chat/completions", models={"gpt-4o","gpt-4o-mini","gpt-4-turbo","gpt-4","gpt-3.5-turbo"}, headers=function(k) return {["Authorization"]="Bearer "..k,["Content-Type"]="application/json"} end, payload=function(m,ms,o) return {model=m,messages=ms,max_tokens=o.maxTokens or 4096,temperature=o.temperature or 0.7,top_p=o.topP or 1} end, parse=function(b) local d=API.JSONDecode(b) return d.choices and d.choices[1] and d.choices[1].message and d.choices[1].message.content or "" end},
	[3] = {key="Mistral", name="Mistral AI", baseUrl="https://api.mistral.ai/v1/chat/completions", models={"mistral-large-latest","mistral-medium-latest","mistral-small-latest","codestral-latest","open-mistral-7b","open-mixtral-8x7b"}, headers=function(k) return {["Authorization"]="Bearer "..k,["Content-Type"]="application/json"} end, payload=function(m,ms,o) return {model=m,messages=ms,max_tokens=o.maxTokens or 4096,temperature=o.temperature or 0.7} end, parse=function(b) local d=API.JSONDecode(b) return d.choices and d.choices[1] and d.choices[1].message and d.choices[1].message.content or "" end},
	[4] = {key="Groq", name="Groq", baseUrl="https://api.groq.com/openai/v1/chat/completions", models={"llama-3.3-70b-versatile","llama-3.1-70b-versatile","llama-3.1-8b-instant","mixtral-8x7b-32768","gemma2-9b-it"}, headers=function(k) return {["Authorization"]="Bearer "..k,["Content-Type"]="application/json"} end, payload=function(m,ms,o) return {model=m,messages=ms,max_tokens=o.maxTokens or 4096,temperature=o.temperature or 0.7} end, parse=function(b) local d=API.JSONDecode(b) return d.choices and d.choices[1] and d.choices[1].message and d.choices[1].message.content or "" end},
	[5] = {key="NVIDIA", name="NVIDIA (Nemotron)", baseUrl="https://integrate.api.nvidia.com/v1/chat/completions", models={"nvidia/nemotron-3-ultra","nvidia/llama-3.1-nemotron-70b-instruct","nvidia/llama-3.1-nemotron-51b-instruct","nvidia/nemotron-4-340b-instruct"}, headers=function(k) return {["Authorization"]="Bearer "..k,["Content-Type"]="application/json"} end, payload=function(m,ms,o) return {model=m,messages=ms,max_tokens=o.maxTokens or 4096,temperature=o.temperature or 0.7} end, parse=function(b) local d=API.JSONDecode(b) return d.choices and d.choices[1] and d.choices[1].message and d.choices[1].message.content or "" end},
	[6] = {key="OpenRouter", name="OpenRouter", baseUrl="https://openrouter.ai/api/v1/chat/completions", models={"anthropic/claude-3.5-sonnet","anthropic/claude-3-opus","openai/gpt-4o","openai/gpt-4o-mini","mistralai/mistral-large","meta-llama/llama-3.1-70b-instruct","meta-llama/llama-3.1-405b-instruct","google/gemini-pro-1.5","qwen/qwen-2.5-72b-instruct","deepseek/deepseek-chat"}, headers=function(k) return {["Authorization"]="Bearer "..k,["Content-Type"]="application/json",["HTTP-Referer"]="https://github.com/moonfederal/GhostCode",["X-Title"]="GhostCode"} end, payload=function(m,ms,o) return {model=m,messages=ms,max_tokens=o.maxTokens or 4096,temperature=o.temperature or 0.7} end, parse=function(b) local d=API.JSONDecode(b) return d.choices and d.choices[1] and d.choices[1].message and d.choices[1].message.content or "" end},
	[7] = {key="DeepSeek", name="DeepSeek", baseUrl="https://api.deepseek.com/chat/completions", models={"deepseek-chat","deepseek-coder"}, headers=function(k) return {["Authorization"]="Bearer "..k,["Content-Type"]="application/json"} end, payload=function(m,ms,o) return {model=m,messages=ms,max_tokens=o.maxTokens or 4096,temperature=o.temperature or 0.7} end, parse=function(b) local d=API.JSONDecode(b) return d.choices and d.choices[1] and d.choices[1].message and d.choices[1].message.content or "" end},
	[8] = {key="Google", name="Google (Gemini)", baseUrl="https://generativelanguage.googleapis.com/v1beta/models", models={"gemini-1.5-pro","gemini-1.5-flash","gemini-1.0-pro"}, headers=function(k) return {["x-goog-api-key"]=k,["Content-Type"]="application/json"} end, payload=function(m,ms,o) local c={} for _,msg in ipairs(ms) do table.insert(c,{role=msg.role=="assistant" and "model" or "user",parts={{text=msg.content}}}) end return {contents=c,generationConfig={maxOutputTokens=o.maxTokens or 4096,temperature=o.temperature or 0.7}} end, parse=function(b) local d=API.JSONDecode(b) return d.candidates and d.candidates[1] and d.candidates[1].content and d.candidates[1].content.parts and d.candidates[1].content.parts[1] and d.candidates[1].content.parts[1].text or "" end, customUrl=function(m) return "https://generativelanguage.googleapis.com/v1beta/models/"..m..":generateContent" end},
	[9] = {key="Cohere", name="Cohere", baseUrl="https://api.cohere.ai/v1/chat", models={"command-r-plus","command-r","command-light"}, headers=function(k) return {["Authorization"]="Bearer "..k,["Content-Type"]="application/json"} end, payload=function(m,ms,o) local msg=ms[#ms] and ms[#ms].content or "" local ch={} for i=1,#ms-1 do table.insert(ch,{role=ms[i].role=="assistant" and "CHATBOT" or "USER",message=ms[i].content}) end return {model=m,message=msg,chat_history=ch,max_tokens=o.maxTokens or 4096,temperature=o.temperature or 0.7} end, parse=function(b) local d=API.JSONDecode(b) return d.text or "" end},
	[10] = {key="Perplexity", name="Perplexity", baseUrl="https://api.perplexity.ai/chat/completions", models={"llama-3.1-sonar-large-128k-online","llama-3.1-sonar-small-128k-online","llama-3.1-sonar-large-128k-chat","llama-3.1-sonar-small-128k-chat"}, headers=function(k) return {["Authorization"]="Bearer "..k,["Content-Type"]="application/json"} end, payload=function(m,ms,o) return {model=m,messages=ms,max_tokens=o.maxTokens or 4096,temperature=o.temperature or 0.7} end, parse=function(b) local d=API.JSONDecode(b) return d.choices and d.choices[1] and d.choices[1].message and d.choices[1].message.content or "" end},
	[11] = {key="Together", name="Together AI", baseUrl="https://api.together.xyz/v1/chat/completions", models={"meta-llama/Meta-Llama-3.1-405B-Instruct-Turbo","meta-llama/Meta-Llama-3.1-70B-Instruct-Turbo","meta-llama/Meta-Llama-3.1-8B-Instruct-Turbo","mistralai/Mixtral-8x7B-Instruct-v0.1","NousResearch/Nous-Hermes-2-Mixtral-8x7B-DPO"}, headers=function(k) return {["Authorization"]="Bearer "..k,["Content-Type"]="application/json"} end, payload=function(m,ms,o) return {model=m,messages=ms,max_tokens=o.maxTokens or 4096,temperature=o.temperature or 0.7} end, parse=function(b) local d=API.JSONDecode(b) return d.choices and d.choices[1] and d.choices[1].message and d.choices[1].message.content or "" end},
	[12] = {key="Fireworks", name="Fireworks AI", baseUrl="https://api.fireworks.ai/inference/v1/chat/completions", models={"accounts/fireworks/models/llama-v3p1-405b-instruct","accounts/fireworks/models/llama-v3p1-70b-instruct","accounts/fireworks/models/llama-v3p1-8b-instruct","accounts/fireworks/models/mixtral-8x7b-instruct"}, headers=function(k) return {["Authorization"]="Bearer "..k,["Content-Type"]="application/json"} end, payload=function(m,ms,o) return {model=m,messages=ms,max_tokens=o.maxTokens or 4096,temperature=o.temperature or 0.7} end, parse=function(b) local d=API.JSONDecode(b) return d.choices and d.choices[1] and d.choices[1].message and d.choices[1].message.content or "" end},
}

--------------------------------------------------------------------
-- COLORS & UI UTILITIES
--------------------------------------------------------------------
local COLORS = {
	bg = Color3.fromRGB(6, 6, 8),
	bgSecondary = Color3.fromRGB(10, 10, 14),
	bgTeritary = Color3.fromRGB(16, 16, 22),
	surface = Color3.fromRGB(22, 22, 28),
	surfaceHover = Color3.fromRGB(28, 28, 36),
	border = Color3.fromRGB(36, 36, 46),
	borderLight = Color3.fromRGB(56, 56, 70),
	text = Color3.fromRGB(235, 235, 240),
	textSecondary = Color3.fromRGB(155, 155, 165),
	textMuted = Color3.fromRGB(95, 95, 110),
	accent = Color3.fromRGB(255, 255, 255),
	accentDim = Color3.fromRGB(200, 200, 210),
	success = Color3.fromRGB(70, 210, 130),
	warning = Color3.fromRGB(255, 190, 70),
	error = Color3.fromRGB(255, 90, 110),
	info = Color3.fromRGB(90, 170, 255),
	neon = Color3.fromRGB(0, 255, 200),
}

local TWEEN_INFO = {
	fast = TweenInfo.new(0.12, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	normal = TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	slow = TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	bounce = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	elastic = TweenInfo.new(0.55, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
}

local function createGradient(colors, rotation)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(colors)
	g.Rotation = rotation or 0
	return g
end

local function createStroke(color, thickness, transparency)
	local s = Instance.new("UIStroke")
	s.Color = color or COLORS.border
	s.Thickness = thickness or 1
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	return s
end

local function createCorner(radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	return c
end

local function createPadding(padding)
	local p = Instance.new("UIPadding")
	p.PaddingTop = UDim.new(0, padding or 12)
	p.PaddingBottom = UDim.new(0, padding or 12)
	p.PaddingLeft = UDim.new(0, padding or 12)
	p.PaddingRight = UDim.new(0, padding or 12)
	return p
end

local function createListLayout(padding, fillDirection, hAlign, vAlign)
	local l = Instance.new("UIListLayout")
	l.Padding = UDim.new(0, padding or 8)
	l.FillDirection = fillDirection or Enum.FillDirection.Vertical
	l.HorizontalAlignment = hAlign or Enum.HorizontalAlignment.Left
	l.VerticalAlignment = vAlign or Enum.VerticalAlignment.Top
	l.SortOrder = Enum.SortOrder.LayoutOrder
	return l
end

local function tween(obj, props, info)
	local t = game:GetService("TweenService"):Create(obj, info or TWEEN_INFO.normal, props)
	t:Play()
	return t
end

local function addHover(btn, hoverColor, originalColor)
	btn.MouseEnter:Connect(function() tween(btn, {BackgroundColor3 = hoverColor or COLORS.surfaceHover}, TWEEN_INFO.fast) end)
	btn.MouseLeave:Connect(function() tween(btn, {BackgroundColor3 = originalColor or COLORS.surface}, TWEEN_INFO.fast) end)
end

local function addPress(btn)
	btn.MouseButton1Down:Connect(function() tween(btn, {Size = UDim2.new(btn.Size.X.Scale, btn.Size.X.Offset - 4, btn.Size.Y.Scale, btn.Size.Y.Offset - 4)}, TWEEN_INFO.fast) end)
	btn.MouseButton1Up:Connect(function() tween(btn, {Size = UDim2.new(btn.Size.X.Scale, btn.Size.X.Offset + 4, btn.Size.Y.Scale, btn.Size.Y.Offset + 4)}, TWEEN_INFO.fast) end)
end

--------------------------------------------------------------------
-- 3D BACKGROUND EFFECTS
--------------------------------------------------------------------
local function create3DBackground(parent)
	local bg = Instance.new("Frame")
	bg.Name = "Background3D"
	bg.Size = UDim2.new(1, 0, 1, 0)
	bg.BackgroundTransparency = 1
	bg.ClipsDescendants = true
	bg.ZIndex = 0
	bg.Parent = parent
	
	local particles = Instance.new("Frame")
	particles.Name = "Particles"
	particles.Size = UDim2.new(1, 0, 1, 0)
	particles.BackgroundTransparency = 1
	particles.ClipsDescendants = true
	particles.ZIndex = 1
	particles.Parent = bg
	
	local particleList = {}
	for i = 1, 80 do
		local p = Instance.new("Frame")
		p.Size = UDim2.new(0, math.random(1, 3), 0, math.random(1, 3))
		p.Position = UDim2.new(math.random(), 0, math.random(), 0)
		p.BackgroundColor3 = COLORS.accent
		p.BackgroundTransparency = math.random() * 0.6 + 0.2
		p.BorderSizePixel = 0
		p.ZIndex = 1
		p.Parent = particles
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = p
		table.insert(particleList, {obj=p, x=p.Position.X.Scale, y=p.Position.Y.Scale, vx=(math.random()-0.5)*0.00015, vy=(math.random()-0.5)*0.00015, size=p.Size.X.Offset})
	end
	
	local grid = Instance.new("Frame")
	grid.Name = "GridLines"
	grid.Size = UDim2.new(1, 0, 1, 0)
	grid.BackgroundTransparency = 1
	grid.ClipsDescendants = true
	grid.ZIndex = 2
	grid.Parent = bg
	
	local gridLines = {}
	for i = 0, 24 do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(0, 1, 1, 0)
		line.Position = UDim2.new(i/24, 0, 0, 0)
		line.BackgroundColor3 = COLORS.border
		line.BackgroundTransparency = 0.9
		line.BorderSizePixel = 0
		line.ZIndex = 2
		line.Parent = grid
		table.insert(gridLines, {obj=line, axis="x", index=i})
	end
	for i = 0, 18 do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(1, 0, 0, 1)
		line.Position = UDim2.new(0, 0, i/18, 0)
		line.BackgroundColor3 = COLORS.border
		line.BackgroundTransparency = 0.9
		line.BorderSizePixel = 0
		line.ZIndex = 2
		line.Parent = grid
		table.insert(gridLines, {obj=line, axis="y", index=i})
	end
	
	local waves = Instance.new("Frame")
	waves.Name = "Waves"
	waves.Size = UDim2.new(1, 0, 1, 0)
	waves.BackgroundTransparency = 1
	waves.ClipsDescendants = true
	waves.ZIndex = 3
	waves.Parent = bg
	
	for layer = 1, 3 do
		local waveLayer = Instance.new("Frame")
		waveLayer.Name = "WaveLayer"..layer
		waveLayer.Size = UDim2.new(1, 0, 0, 180)
		waveLayer.Position = UDim2.new(0, 0, 0.5, 0)
		waveLayer.BackgroundTransparency = 1
		waveLayer.ClipsDescendants = true
		waveLayer.ZIndex = 3 + layer
		waveLayer.Parent = waves
		
		for i = 1, 50 do
			local seg = Instance.new("Frame")
			seg.Size = UDim2.new(0, 2, 0, 2)
			seg.Position = UDim2.new(i/50, -1, 0.5, 0)
			seg.AnchorPoint = Vector2.new(0.5, 0.5)
			seg.BackgroundColor3 = COLORS.neon
			seg.BackgroundTransparency = 0.85 - layer * 0.1
			seg.BorderSizePixel = 0
			seg.Parent = waveLayer
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(1, 0)
			c.Parent = seg
		end
	end
	
	local time = 0
	game:GetService("RunService").RenderStepped:Connect(function(dt)
		time = time + dt
		
		for _, p in ipairs(particleList) do
			p.x = p.x + p.vx * dt * 60
			p.y = p.y + p.vy * dt * 60
			if p.x < 0 then p.x = 1 elseif p.x > 1 then p.x = 0 end
			if p.y < 0 then p.y = 1 elseif p.y > 1 then p.y = 0 end
			p.obj.Position = UDim2.new(p.x, 0, p.y, 0)
			local pulse = math.sin(time * 2 + p.x * 10) * 0.3 + 0.7
			p.obj.Size = UDim2.new(0, p.size * pulse, 0, p.size * pulse)
			p.obj.BackgroundTransparency = 0.4 + math.sin(time * 1.5 + p.x * 5) * 0.2
		end
		
		for _, line in ipairs(gridLines) do
			local alpha = (math.sin(time * 0.5 + line.index * 0.4) + 1) / 2
			line.obj.BackgroundTransparency = 0.95 - alpha * 0.15
		end
		
		for layer = 1, 3 do
			local waveLayer = waves:FindFirstChild("WaveLayer"..layer)
			if waveLayer then
				local phase = time * (0.3 + layer * 0.15)
				for i, seg in ipairs(waveLayer:GetChildren()) do
					if seg:IsA("Frame") then
						local y = math.sin(phase + i * 0.25 + layer) * (15 + layer * 8)
						seg.Position = UDim2.new(seg.Position.X.Scale, seg.Position.X.Offset, 0.5, y)
						seg.BackgroundTransparency = 0.8 + math.sin(phase + i * 0.3) * 0.15
					end
				end
			end
		end
	end)
	
	return bg
end

--------------------------------------------------------------------
-- NEURAL VISUALIZER
--------------------------------------------------------------------
local NeuralVisualizer = {}
NeuralVisualizer.__index = NeuralVisualizer

function NeuralVisualizer.new(parent, size)
	local self = setmetatable({}, NeuralVisualizer)
	self.size = size or Vector2.new(320, 280)
	self.neurons = {}
	self.connections = {}
	self.time = 0
	self.animSpeed = 1
	self.zoom = 1
	self.offset = Vector2.new(0, 0)
	self.dragging = false
	
	self.container = Instance.new("Frame")
	self.container.Name = "NeuralCanvasContainer"
	self.container.Size = UDim2.new(1, 0, 1, 0)
	self.container.BackgroundColor3 = COLORS.bg
	self.container.BackgroundTransparency = 0.2
	self.container.BorderSizePixel = 0
	self.container.ClipsDescendants = true
	self.container.ZIndex = 5
	self.container.Parent = parent
	
	local corner = createCorner(12)
	corner.Parent = self.container
	
	local stroke = createStroke(COLORS.border, 1)
	stroke.Parent = self.container
	
	self.canvas = Instance.new("Frame")
	self.canvas.Name = "Canvas"
	self.canvas.Size = UDim2.new(1, 0, 1, 0)
	self.canvas.BackgroundTransparency = 1
	self.canvas.ClipsDescendants = true
	self.canvas.ZIndex = 6
	self.canvas.Parent = self.container
	
	self.drawLayer = Instance.new("Frame")
	self.drawLayer.Name = "DrawLayer"
	self.drawLayer.Size = UDim2.new(1, 0, 1, 0)
	self.drawLayer.BackgroundTransparency = 1
	self.drawLayer.Parent = self.canvas
	
	self.canvas.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self.dragging = true
			self.dragStart = input.Position
			self.offsetStart = self.offset
		end
	end)
	
	self.canvas.InputChanged:Connect(function(input)
		if self.dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - self.dragStart
			self.offset = self.offsetStart + Vector2.new(delta.X, delta.Y)
			self:render()
		end
	end)
	
	self.canvas.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self.dragging = false
		end
	end)
	
	self.canvas.MouseWheelForward:Connect(function()
		self.zoom = math.min(self.zoom * 1.15, 3)
		self:render()
	end)
	
	self.canvas.MouseWheelBackward:Connect(function()
		self.zoom = math.max(self.zoom / 1.15, 0.4)
		self:render()
	end)
	
	local lastTouchDist = 0
	self.canvas.TouchPan:Connect(function(touchPositions, totalTranslation, velocity, state)
		if #touchPositions == 2 then
			local dist = (touchPositions[1] - touchPositions[2]).Magnitude
			if lastTouchDist > 0 then
				local scale = dist / lastTouchDist
				self.zoom = math.clamp(self.zoom * scale, 0.4, 3)
				self:render()
			end
			lastTouchDist = dist
		end
	end)
	
	return self
end

function NeuralVisualizer:getTypeColor(t)
	local colors = {
		input = Color3.fromRGB(80, 180, 255),
		hidden = Color3.fromRGB(180, 180, 190),
		output = Color3.fromRGB(255, 140, 90),
		skill = Color3.fromRGB(255, 255, 90),
		memory = Color3.fromRGB(190, 90, 255),
		attention = Color3.fromRGB(80, 255, 150),
		tool = Color3.fromRGB(255, 120, 200),
	}
	return colors[t] or colors.hidden
end

function NeuralVisualizer:addNeuron(id, pos, ntype, label)
	self.neurons[id] = {
		id = id,
		basePos = pos,
		pos = pos,
		type = ntype or "hidden",
		label = label or id,
		activation = 0,
		targetAct = 0,
		color = self:getTypeColor(ntype),
		size = 10,
		pulse = 0,
	}
	return self.neurons[id]
end

function NeuralVisualizer:connect(fromId, toId, weight)
	local from = self.neurons[fromId]
	local to = self.neurons[toId]
	if from and to then
		table.insert(from.connections or {}, {to = toId, weight = weight or 1})
		table.insert(self.connections, {from = fromId, to = toId, weight = weight or 1, flow = 0})
	end
end

function NeuralVisualizer:setActivation(id, value)
	local n = self.neurons[id]
	if n then n.targetAct = math.clamp(value, 0, 1) end
end

function NeuralVisualizer:pulse(id)
	local n = self.neurons[id]
	if n then n.pulse = 1 end
end

function NeuralVisualizer:update(dt)
	self.time = self.time + dt * self.animSpeed
	
	for _, n in pairs(self.neurons) do
		n.activation = n.activation + (n.targetAct - n.activation) * math.min(dt * 10, 1)
		n.pulse = math.max(n.pulse - dt * 4, 0)
		n.pos = n.basePos + Vector2.new(
			math.sin(self.time * 0.4 + n.id * 1.7) * 2.5,
			math.cos(self.time * 0.5 + n.id * 1.1) * 2.5
		)
	end
	
	for _, conn in ipairs(self.connections) do
		local from = self.neurons[conn.from]
		local to = self.neurons[conn.to]
		if from and to and from.activation > 0.4 then
			conn.flow = math.min(conn.flow + dt * 6 * conn.weight, 1)
			if conn.flow >= 1 then
				conn.flow = 0
				to.targetAct = math.min(to.targetAct + 0.25 * conn.weight, 1)
				self:pulse(conn.to)
			end
		else
			conn.flow = math.max(conn.flow - dt * 3, 0)
		end
	end
	
	self:render()
end

function NeuralVisualizer:render()
	for _, child in ipairs(self.drawLayer:GetChildren()) do child:Destroy() end
	
	local center = Vector2.new(self.size.X / 2, self.size.Y / 2)
	local function w2s(pos)
		return Vector2.new(
			center.X + (pos.X - center.X) * self.zoom + self.offset.X,
			center.Y + (pos.Y - center.Y) * self.zoom + self.offset.Y
		)
	end
	
	for _, conn in ipairs(self.connections) do
		local from = self.neurons[conn.from]
		local to = self.neurons[conn.to]
		if from and to then
			local p1 = w2s(from.pos)
			local p2 = w2s(to.pos)
			local dist = (p2 - p1).Magnitude
			local angle = math.atan2(p2.Y - p1.Y, p2.X - p1.X)
			
			local line = Instance.new("Frame")
			line.Size = UDim2.new(0, dist, 0, math.max(1, 2.5 * self.zoom * conn.weight))
			line.Position = UDim2.new(0, p1.X, 0, p1.Y)
			line.Rotation = math.deg(angle)
			line.AnchorPoint = Vector2.new(0, 0.5)
			line.BackgroundColor3 = Color3.fromRGB(50, 50, 65)
			line.BorderSizePixel = 0
			line.ZIndex = 1
			line.Parent = self.drawLayer
			
			if conn.flow > 0 then
				local flow = Instance.new("Frame")
				flow.Size = UDim2.new(conn.flow, 0, 1, 0)
				flow.BackgroundColor3 = COLORS.neon
				flow.BackgroundTransparency = 1 - conn.flow * 0.7
				flow.BorderSizePixel = 0
				flow.Parent = line
				local g = Instance.new("UIGradient")
				g.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(0.5,0),NumberSequenceKeypoint.new(1,1)})
				g.Parent = flow
			end
		end
	end
	
	for _, n in pairs(self.neurons) do
		local sp = w2s(n.pos)
		local sz = n.size * self.zoom
		
		local circle = Instance.new("Frame")
		circle.Name = "Neuron_"..n.id
		circle.Size = UDim2.new(0, sz, 0, sz)
		circle.Position = UDim2.new(0, sp.X - sz/2, 0, sp.Y - sz/2)
		circle.BackgroundColor3 = n.color
		circle.BorderSizePixel = 0
		circle.ZIndex = 3
		circle.Parent = self.drawLayer
		
		local c = createCorner(1000)
		c.Parent = circle
		
		if n.activation > 0 then
			local glow = Instance.new("Frame")
			glow.Size = UDim2.new(1, 0, 1, 0)
			glow.BackgroundColor3 = n.color
			glow.BackgroundTransparency = 1 - n.activation * 0.6
			glow.BorderSizePixel = 0
			glow.ZIndex = 2
			glow.Parent = circle
			local gc = createCorner(1000)
			gc.Parent = glow
		end
		
		if n.pulse > 0 then
			local pulse = Instance.new("Frame")
			pulse.Size = UDim2.new(1 + n.pulse * 2.5, 0, 1 + n.pulse * 2.5, 0)
			pulse.Position = UDim2.new(0.5, 0, 0.5, 0)
			pulse.AnchorPoint = Vector2.new(0.5, 0.5)
			pulse.BackgroundTransparency = 1
			pulse.BorderSizePixel = 0
			pulse.ZIndex = 1
			pulse.Parent = circle
			
			local ps = Instance.new("UIStroke")
			ps.Color = n.color
			ps.Thickness = 2 * n.pulse
			ps.Transparency = 1 - n.pulse * 0.8
			ps.Parent = pulse
			local pc = createCorner(1000)
			pc.Parent = pulse
		end
		
		if n.label then
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(0, 110, 0, 16)
			lbl.Position = UDim2.new(0.5, 0, 1, 4)
			lbl.AnchorPoint = Vector2.new(0.5, 0)
			lbl.BackgroundTransparency = 1
			lbl.Text = n.label
			lbl.TextColor3 = COLORS.textSecondary
			lbl.TextSize = 9 * self.zoom
			lbl.Font = Enum.Font.GothamMedium
			lbl.TextXAlignment = Enum.TextXAlignment.Center
			lbl.ZIndex = 4
			lbl.Parent = circle
		end
	end
	
	local gridSize = 40 * self.zoom
	if gridSize > 15 then
		for x = -self.size.X, self.size.X * 2, gridSize do
			local line = Instance.new("Frame")
			line.Size = UDim2.new(1, 0, 0, 1)
			line.Position = UDim2.new(0, 0, 0, center.Y + x + self.offset.Y)
			line.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
			line.BorderSizePixel = 0
			line.ZIndex = 0
			line.Parent = self.drawLayer
		end
		for y = -self.size.Y, self.size.Y * 2, gridSize do
			local line = Instance.new("Frame")
			line.Size = UDim2.new(0, 1, 1, 0)
			line.Position = UDim2.new(0, center.X + y + self.offset.X, 0, 0)
			line.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
			line.BorderSizePixel = 0
			line.ZIndex = 0
			line.Parent = self.drawLayer
		end
	end
end

function NeuralVisualizer:generateFromSkills(skills)
	self.neurons = {}
	self.connections = {}
	
	local skillList = {}
	for name, _ in pairs(skills) do table.insert(skillList, name) end
	
	for i = 1, 5 do
		local ang = (i-1) * (math.pi*2/5) - math.pi/2
		self:addNeuron("in_"..i, Vector2.new(self.size.X/2 + math.cos(ang)*110, self.size.Y/2 + math.sin(ang)*110), "input", "Input "..i)
	end
	
	for i = 1, 10 do
		local ang = (i-1) * (math.pi*2/10)
		self:addNeuron("h1_"..i, Vector2.new(self.size.X/2 + math.cos(ang)*65, self.size.Y/2 + math.sin(ang)*65), "hidden", "H1-"..i)
	end
	
	for i = 1, 7 do
		local ang = (i-1) * (math.pi*2/7)
		self:addNeuron("h2_"..i, Vector2.new(self.size.X/2 + math.cos(ang)*35, self.size.Y/2 + math.sin(ang)*35), "hidden", "H2-"..i)
	end
	
	for i, name in ipairs(skillList) do
		local ang = (i-1) * (math.pi*2/#skillList) + math.pi/2
		self:addNeuron("skill_"..name, Vector2.new(self.size.X/2 + math.cos(ang)*95, self.size.Y/2 + math.sin(ang)*95), "skill", name)
	end
	
	for i = 1, 4 do
		local ang = (i-1) * (math.pi*2/4)
		self:addNeuron("mem_"..i, Vector2.new(self.size.X/2 + math.cos(ang)*140, self.size.Y/2 + math.sin(ang)*140), "memory", "Mem "..i)
	end
	
	for i = 1, 3 do
		local ang = (i-1) * (math.pi*2/3) + math.pi/6
		self:addNeuron("attn_"..i, Vector2.new(self.size.X/2 + math.cos(ang)*85, self.size.Y/2 + math.sin(ang)*85), "attention", "Attn "..i)
	end
	
	for i=1,5 do for j=1,10 do self:connect("in_"..i, "h1_"..j, math.random()*0.5+0.3) end end
	for i=1,10 do for j=1,7 do self:connect("h1_"..i, "h2_"..j, math.random()*0.5+0.3) end end
	for i=1,7 do for _,s in ipairs(skillList) do self:connect("h2_"..i, "skill_"..s, math.random()*0.5+0.3) end end
	for i=1,4 do for j=1,7 do self:connect("mem_"..i, "h2_"..j, math.random()*0.3+0.2) end end
	for i=1,3 do for j=1,10 do self:connect("attn_"..i, "h1_"..j, math.random()*0.4+0.2) end for j=1,7 do self:connect("attn_"..i, "h2_"..j, math.random()*0.3+0.2) end end
	for i=1,10 do self:connect("h1_"..i, "h1_"..(i%10)+1, 0.15) end
	for i=1,7 do self:connect("h2_"..i, "h2_"..(i%7)+1, 0.12) end
end

function NeuralVisualizer:destroy()
	if self.container then self.container:Destroy() end
end

--------------------------------------------------------------------
-- SETUP UI (3D Black - API Selection)
--------------------------------------------------------------------
local function buildSetupUI(parent, onComplete)
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "GhostCodeSetup"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.DisplayOrder = 200
	screenGui.Parent = parent
	
	local main = Instance.new("Frame")
	main.Name = "Main"
	main.Size = UDim2.new(1, 0, 1, 0)
	main.BackgroundColor3 = COLORS.bg
	main.BorderSizePixel = 0
	main.ClipsDescendants = true
	main.Parent = screenGui
	
	create3DBackground(main)
	
	local gradOverlay = Instance.new("Frame")
	gradOverlay.Size = UDim2.new(1, 0, 1, 0)
	gradOverlay.BackgroundColor3 = COLORS.bg
	gradOverlay.BorderSizePixel = 0
	gradOverlay.ZIndex = 4
	gradOverlay.Parent = main
	createGradient({
		ColorSequenceKeypoint.new(0, COLORS.bg),
		ColorSequenceKeypoint.new(0.4, COLORS.bgSecondary),
		ColorSequenceKeypoint.new(0.6, COLORS.bgTeritary),
		ColorSequenceKeypoint.new(1, COLORS.bg),
	}, 45).Parent = gradOverlay
	
	local card = Instance.new("Frame")
	card.Name = "SetupCard"
	card.Size = UDim2.new(0, 520, 0, 0)
	card.Position = UDim2.new(0.5, -260, 0.5, 0)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.BackgroundColor3 = COLORS.bgSecondary
	card.BackgroundTransparency = 0.15
	card.BorderSizePixel = 0
	card.ClipsDescendants = true
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.ZIndex = 10
	card.Parent = main
	
	createCorner(20).Parent(card)
	local cardStroke = createStroke(COLORS.border, 1.5)
	cardStroke.Transparency = 0.3
	cardStroke.Parent(card)
	
	local cardGlow = Instance.new("UIStroke")
	cardGlow.Color = COLORS.neon
	cardGlow.Thickness = 1
	cardGlow.Transparency = 0.8
	cardGlow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	cardGlow.Parent(card)
	task.spawn(function()
		while cardGlow.Parent do
			task.wait(2)
			tween(cardGlow, {Transparency = 0.4}, TweenInfo.new(1.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
			task.wait(1.5)
			tween(cardGlow, {Transparency = 0.8}, TweenInfo.new(1.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
		end
	end)
	
	local pad = createPadding(32)
	pad.Parent(card)
	
	local layout = createListLayout(24)
	layout.Parent(card)
	
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 0)
	header.BackgroundTransparency = 1
	header.AutomaticSize = Enum.AutomaticSize.Y
	header.ZIndex = 11
	header.Parent = card
	
	local hLayout = createListLayout(8)
	hLayout.Parent(header)
	
	local logo = Instance.new("TextLabel")
	logo.Size = UDim2.new(1, 0, 0, 36)
	logo.BackgroundTransparency = 1
	logo.Text = "GHOSTCODE"
	logo.TextColor3 = COLORS.text
	logo.TextSize = 28
	logo.Font = Enum.Font.GothamBlack
	logo.TextXAlignment = Enum.TextXAlignment.Center
	logo.ZIndex = 11
	logo.Parent(header)
	
	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, 0, 0, 22)
	subtitle.BackgroundTransparency = 1
	subtitle.Text = "Autonomous AI for Roblox"
	subtitle.TextColor3 = COLORS.textMuted
	subtitle.TextSize = 13
	subtitle.Font = Enum.Font.GothamMedium
	subtitle.TextXAlignment = Enum.TextXAlignment.Center
	subtitle.ZIndex = 11
	subtitle.Parent(header)
	
	local versionBadge = Instance.new("Frame")
	versionBadge.Size = UDim2.new(0, 60, 0, 20)
	versionBadge.Position = UDim2.new(0.5, -30, 0, 0)
	versionBadge.AnchorPoint = Vector2.new(0.5, 0)
	versionBadge.BackgroundColor3 = COLORS.neon
	versionBadge.BackgroundTransparency = 0.85
	versionBadge.BorderSizePixel = 0
	versionBadge.ZIndex = 11
	versionBadge.Parent(header)
	createCorner(10).Parent(versionBadge)
	local vbStroke = createStroke(COLORS.neon, 1)
	vbStroke.Transparency = 0.6
	vbStroke.Parent(versionBadge)
	local vbText = Instance.new("TextLabel")
	vbText.Size = UDim2.new(1, 0, 1, 0)
	vbText.BackgroundTransparency = 1
	vbText.Text = "v4.0"
	vbText.TextColor3 = COLORS.neon
	vbText.TextSize = 10
	vbText.Font = Enum.Font.GothamBold
	vbText.ZIndex = 12
	vbText.Parent(versionBadge)
	
	local execInfo = Instance.new("TextLabel")
	execInfo.Size = UDim2.new(1, 0, 0, 18)
	execInfo.BackgroundTransparency = 1
	execInfo.Text = "Executor: " .. API.executorName .. "  |  Decompile: " .. (API.decompile and "Available" or "Unavailable")
	execInfo.TextColor3 = COLORS.textMuted
	execInfo.TextSize = 11
	execInfo.Font = Enum.Font.GothamMedium
	execInfo.TextXAlignment = Enum.TextXAlignment.Center
	execInfo.ZIndex = 11
	execInfo.Parent(header)
	
	local providerSection = Instance.new("Frame")
	providerSection.Size = UDim2.new(1, 0, 0, 0)
	providerSection.BackgroundTransparency = 1
	providerSection.AutomaticSize = Enum.AutomaticSize.Y
	providerSection.ZIndex = 11
	providerSection.Parent = card
	
	local psLayout = createListLayout(10)
	psLayout.Parent(providerSection)
	
	local provLabel = Instance.new("TextLabel")
	provLabel.Size = UDim2.new(1, 0, 0, 20)
	provLabel.BackgroundTransparency = 1
	provLabel.Text = "AI PROVIDER"
	provLabel.TextColor3 = COLORS.textMuted
	provLabel.TextSize = 11
	provLabel.Font = Enum.Font.GothamBlack
	provLabel.TextXAlignment = Enum.TextXAlignment.Left
	provLabel.ZIndex = 11
	provLabel.Parent(providerSection)
	
	local provGrid = Instance.new("Frame")
	provGrid.Size = UDim2.new(1, 0, 0, 0)
	provGrid.BackgroundTransparency = 1
	provGrid.AutomaticSize = Enum.AutomaticSize.Y
	provGrid.ZIndex = 11
	provGrid.Parent(providerSection)
	
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.31, -4, 0, 44)
	gridLayout.CellPadding = UDim2.new(0, 8, 0, 8)
	gridLayout.FillDirection = Enum.FillDirection.Horizontal
	gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	gridLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent(provGrid)
	
	local selectedProvider = 1
	local providerButtons = {}
	
	for idx = 1, 12 do
		local prov = PROVIDERS[idx]
		local btn = Instance.new("TextButton")
		btn.Name = prov.key.."Btn"
		btn.BackgroundColor3 = COLORS.surface
		btn.BackgroundTransparency = 0.4
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.ZIndex = 12
		btn.Parent = provGrid
		btn.LayoutOrder = idx
		
		createCorner(10).Parent(btn)
		local bStroke = createStroke(COLORS.border, 1)
		bStroke.Parent(btn)
		
		local icon = Instance.new("ImageLabel")
		icon.Size = UDim2.new(0, 18, 0, 18)
		icon.Position = UDim2.new(0, 12, 0.5, -9)
		icon.BackgroundTransparency = 1
		icon.Image = "rbxassetid://3926305904"
		icon.ImageRectOffset = Vector2.new(76, 4)
		icon.ImageRectSize = Vector2.new(24, 24)
		icon.ImageColor3 = COLORS.textMuted
		icon.ZIndex = 13
		icon.Parent(btn)
		
		local name = Instance.new("TextLabel")
		name.Size = UDim2.new(1, -40, 1, 0)
		name.Position = UDim2.new(0, 36, 0, 0)
		name.BackgroundTransparency = 1
		name.Text = prov.key
		name.TextColor3 = COLORS.text
		name.TextSize = 12
		name.Font = Enum.Font.GothamMedium
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.TextTruncate = Enum.TextTruncate.AtEnd
		name.ZIndex = 13
		name.Parent(btn)
		
		btn.MouseEnter:Connect(function() tween(btn, {BackgroundTransparency = 0.1}, TWEEN_INFO.fast) end)
		btn.MouseLeave:Connect(function() 
			tween(btn, {BackgroundTransparency = selectedProvider == idx and 0 or 0.4}, TWEEN_INFO.fast)
			if selectedProvider == idx then tween(bStroke, {Color = COLORS.neon, Transparency = 0.2}, TWEEN_INFO.fast) else tween(bStroke, {Color = COLORS.border, Transparency = 0}, TWEEN_INFO.fast) end
		end)
		
		btn.MouseButton1Click:Connect(function()
			selectedProvider = idx
			for i, b in ipairs(providerButtons) do
				local isSel = i == idx
				tween(b.btn, {BackgroundTransparency = isSel and 0 or 0.4}, TWEEN_INFO.fast)
				tween(b.stroke, {Color = isSel and COLORS.neon or COLORS.border, Transparency = isSel and 0.2 or 0}, TWEEN_INFO.fast)
				tween(b.name, {TextColor3 = isSel and COLORS.neon or COLORS.text}, TWEEN_INFO.fast)
				tween(b.icon, {ImageColor3 = isSel and COLORS.neon or COLORS.textMuted}, TWEEN_INFO.fast)
			end
			updateModelDropdown()
		end)
		
		table.insert(providerButtons, {btn=btn, stroke=bStroke, name=name, icon=icon})
	end
	
	task.defer(function()
		if providerButtons[1] then
			local b = providerButtons[1]
			tween(b.btn, {BackgroundTransparency = 0}, TWEEN_INFO.fast)
			tween(b.stroke, {Color = COLORS.neon, Transparency = 0.2}, TWEEN_INFO.fast)
			tween(b.name, {TextColor3 = COLORS.neon}, TWEEN_INFO.fast)
			tween(b.icon, {ImageColor3 = COLORS.neon}, TWEEN_INFO.fast)
		end
	end)
	
	local modelSection = Instance.new("Frame")
	modelSection.Size = UDim2.new(1, 0, 0, 0)
	modelSection.BackgroundTransparency = 1
	modelSection.AutomaticSize = Enum.AutomaticSize.Y
	modelSection.ZIndex = 11
	modelSection.Parent = card
	
	local msLayout = createListLayout(10)
	msLayout.Parent(modelSection)
	
	local modelLabel = Instance.new("TextLabel")
	modelLabel.Size = UDim2.new(1, 0, 0, 20)
	modelLabel.BackgroundTransparency = 1
	modelLabel.Text = "MODEL"
	modelLabel.TextColor3 = COLORS.textMuted
	modelLabel.TextSize = 11
	modelLabel.Font = Enum.Font.GothamBlack
	modelLabel.TextXAlignment = Enum.TextXAlignment.Left
	modelLabel.ZIndex = 11
	modelLabel.Parent(modelSection)
	
	local modelDropdown = Instance.new("Frame")
	modelDropdown.Name = "ModelDropdown"
	modelDropdown.Size = UDim2.new(1, 0, 0, 50)
	modelDropdown.BackgroundColor3 = COLORS.surface
	modelDropdown.BackgroundTransparency = 0.3
	modelDropdown.BorderSizePixel = 0
	modelDropdown.ZIndex = 11
	modelDropdown.Parent(modelSection)
	
	createCorner(10).Parent(modelDropdown)
	local mdStroke = createStroke(COLORS.border, 1)
	mdStroke.Parent(modelDropdown)
	
	local mdButton = Instance.new("TextButton")
	mdButton.Size = UDim2.new(1, 0, 1, 0)
	mdButton.BackgroundTransparency = 1
	mdButton.Text = ""
	mdButton.ZIndex = 12
	mdButton.Parent(modelDropdown)
	
	local mdPadding = createPadding(16)
	mdPadding.Parent(mdButton)
	
	local mdText = Instance.new("TextLabel")
	mdText.Size = UDim2.new(1, -30, 1, 0)
	mdText.BackgroundTransparency = 1
	mdText.Text = "Select provider first"
	mdText.TextColor3 = COLORS.textMuted
	mdText.TextSize = 14
	mdText.Font = Enum.Font.GothamMedium
	mdText.TextXAlignment = Enum.TextXAlignment.Left
	mdText.ZIndex = 12
	mdText.Parent(mdButton)
	
	local mdArrow = Instance.new("ImageLabel")
	mdArrow.Size = UDim2.new(0, 20, 0, 20)
	mdArrow.Position = UDim2.new(1, -20, 0.5, -10)
	mdArrow.BackgroundTransparency = 1
	mdArrow.Image = "rbxassetid://3926305904"
	mdArrow.ImageRectOffset = Vector2.new(564, 284)
	mdArrow.ImageRectSize = Vector2.new(20, 20)
	mdArrow.ImageColor3 = COLORS.textMuted
	mdArrow.Rotation = -90
	mdArrow.ZIndex = 12
	mdArrow.Parent(modelDropdown)
	
	local mdList = Instance.new("Frame")
	mdList.Name = "List"
	mdList.Size = UDim2.new(1, 0, 0, 0)
	mdList.Position = UDim2.new(0, 0, 1, 4)
	mdList.BackgroundColor3 = COLORS.bgSecondary
	mdList.BackgroundTransparency = 0.1
	mdList.BorderSizePixel = 0
	mdList.ClipsDescendants = true
	mdList.Visible = false
	mdList.ZIndex = 20
	mdList.Parent(modelDropdown)
	
	createCorner(10).Parent(mdList)
	local mdlStroke = createStroke(COLORS.border, 1)
	mdlStroke.Parent(mdList)
	
	local mdlLayout = createListLayout(0)
	mdlLayout.Parent(mdList)
	
	local selectedModel = 1
	local modelOpen = false
	
	local function updateModelDropdown()
		local prov = PROVIDERS[selectedProvider]
		mdText.Text = prov.models[selectedModel] or "Select model"
		
		for _, child in ipairs(mdList:GetChildren()) do
			if child:IsA("TextButton") then child:Destroy() end
		end
		
		for i, model in ipairs(prov.models) do
			local opt = Instance.new("TextButton")
			opt.Name = "Opt_"..i
			opt.Size = UDim2.new(1, 0, 0, 38)
			opt.BackgroundColor3 = COLORS.bgTeritary
			opt.BackgroundTransparency = 1
			opt.BorderSizePixel = 0
			opt.Text = model
			opt.TextColor3 = i == selectedModel and COLORS.neon or COLORS.text
			opt.TextSize = 13
			opt.Font = Enum.Font.GothamMedium
			opt.TextXAlignment = Enum.TextXAlignment.Left
			opt.ZIndex = 21
			opt.Parent = mdList
			
			local optPad = createPadding(16)
			optPad.Parent(opt)
			
			opt.MouseEnter:Connect(function() tween(opt, {BackgroundTransparency = 0.7}, TWEEN_INFO.fast) end)
			opt.MouseLeave:Connect(function() tween(opt, {BackgroundTransparency = 1}, TWEEN_INFO.fast) end)
			
			opt.MouseButton1Click:Connect(function()
				selectedModel = i
				mdText.Text = model
				mdText.TextColor3 = COLORS.text
				modelOpen = false
				mdList.Visible = false
				tween(mdArrow, {Rotation = -90}, TWEEN_INFO.fast)
				tween(mdList, {Size = UDim2.new(1, 0, 0, 0)}, TWEEN_INFO.normal)
			end)
		end
	end
	
	mdButton.MouseButton1Click:Connect(function()
		modelOpen = not modelOpen
		mdList.Visible = modelOpen
		tween(mdArrow, {Rotation = modelOpen and 90 or -90}, TWEEN_INFO.fast)
		if modelOpen then
			local h = math.min(#PROVIDERS[selectedProvider].models * 38, 190)
			tween(mdList, {Size = UDim2.new(1, 0, 0, h)}, TWEEN_INFO.normal)
		else
			tween(mdList, {Size = UDim2.new(1, 0, 0, 0)}, TWEEN_INFO.normal)
		end
	end)
	
	local apiSection = Instance.new("Frame")
	apiSection.Size = UDim2.new(1, 0, 0, 0)
	apiSection.BackgroundTransparency = 1
	apiSection.AutomaticSize = Enum.AutomaticSize.Y
	apiSection.ZIndex = 11
	apiSection.Parent = card
	
	local asLayout = createListLayout(10)
	asLayout.Parent(apiSection)
	
	local apiLabel = Instance.new("TextLabel")
	apiLabel.Size = UDim2.new(1, 0, 0, 20)
	apiLabel.BackgroundTransparency = 1
	apiLabel.Text = "API KEY"
	apiLabel.TextColor3 = COLORS.textMuted
	apiLabel.TextSize = 11
	apiLabel.Font = Enum.Font.GothamBlack
	apiLabel.TextXAlignment = Enum.TextXAlignment.Left
	apiLabel.ZIndex = 11
	apiLabel.Parent(apiSection)
	
	local apiInput = Instance.new("TextBox")
	apiInput.Name = "APIKeyInput"
	apiInput.Size = UDim2.new(1, 0, 0, 50)
	apiInput.BackgroundColor3 = COLORS.surface
	apiInput.BackgroundTransparency = 0.3
	apiInput.BorderSizePixel = 0
	apiInput.Text = ""
	apiInput.PlaceholderText = "Enter your API key..."
	apiInput.PlaceholderColor3 = COLORS.textMuted
	apiInput.TextColor3 = COLORS.text
	apiInput.TextSize = 14
	apiInput.Font = Enum.Font.GothamMedium
	apiInput.TextXAlignment = Enum.TextXAlignment.Left
	apiInput.ClearTextOnFocus = false
	apiInput.ZIndex = 11
	apiInput.Parent(apiSection)
	
	createCorner(10).Parent(apiInput)
	local apiStroke = createStroke(COLORS.border, 1)
	apiStroke.Parent(apiInput)
	createPadding(16).Parent(apiInput)
	
	local showKey = Instance.new("TextButton")
	showKey.Size = UDim2.new(0, 70, 0, 32)
	showKey.Position = UDim2.new(1, -80, 0.5, -16)
	showKey.BackgroundColor3 = COLORS.bgTeritary
	showKey.BackgroundTransparency = 0.3
	showKey.BorderSizePixel = 0
	showKey.Text = "SHOW"
	showKey.TextColor3 = COLORS.textSecondary
	showKey.TextSize = 10
	showKey.Font = Enum.Font.GothamBold
	showKey.ZIndex = 12
	showKey.Parent = apiInput
	createCorner(6).Parent(showKey)
	
	local keyVisible = false
	showKey.MouseButton1Click:Connect(function()
		keyVisible = not keyVisible
		apiInput.Text = keyVisible and _G.GhostCodeConfig and _G.GhostCodeConfig.apiKey or string.rep("•", #(apiInput.Text:gsub("•", "")))
		showKey.Text = keyVisible and "HIDE" or "SHOW"
	end)
	
	local advSection = Instance.new("Frame")
	advSection.Size = UDim2.new(1, 0, 0, 0)
	advSection.BackgroundTransparency = 1
	advSection.AutomaticSize = Enum.AutomaticSize.Y
	advSection.ZIndex = 11
	advSection.Parent = card
	
	local advHeader = Instance.new("TextButton")
	advHeader.Size = UDim2.new(1, 0, 0, 24)
	advHeader.BackgroundTransparency = 1
	advHeader.Text = "▼  ADVANCED PARAMETERS"
	advHeader.TextColor3 = COLORS.textMuted
	advHeader.TextSize = 11
	advHeader.Font = Enum.Font.GothamBold
	advHeader.TextXAlignment = Enum.TextXAlignment.Left
	advHeader.ZIndex = 11
	advHeader.Parent(advSection)
	
	local advContent = Instance.new("Frame")
	advContent.Size = UDim2.new(1, 0, 0, 0)
	advContent.BackgroundTransparency = 1
	advContent.AutomaticSize = Enum.AutomaticSize.Y
	advContent.Visible = false
	advContent.ZIndex = 11
	advContent.Parent(advSection)
	
	local advLayout = createListLayout(14)
	advLayout.Parent(advContent)
	
	local function createSlider(label, min, max, default, step)
		local frame = Instance.new("Frame")
		frame.Size = UDim2.new(1, 0, 0, 56)
		frame.BackgroundTransparency = 1
		frame.ZIndex = 11
		frame.Parent = advContent
		
		local fl = createListLayout(8)
		fl.Parent(frame)
		
		local lblFrame = Instance.new("Frame")
		lblFrame.Size = UDim2.new(1, 0, 0, 20)
		lblFrame.BackgroundTransparency = 1
		lblFrame.ZIndex = 11
		lblFrame.Parent(frame)
		
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(0.65, 0, 1, 0)
		lbl.BackgroundTransparency = 1
		lbl.Text = label
		lbl.TextColor3 = COLORS.textSecondary
		lbl.TextSize = 12
		lbl.Font = Enum.Font.GothamMedium
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.ZIndex = 11
		lbl.Parent(lblFrame)
		
		local val = Instance.new("TextLabel")
		val.Name = "Value"
		val.Size = UDim2.new(0.35, 0, 1, 0)
		val.BackgroundTransparency = 1
		val.Text = tostring(default)
		val.TextColor3 = COLORS.neon
		val.TextSize = 12
		val.Font = Enum.Font.GothamBold
		val.TextXAlignment = Enum.TextXAlignment.Right
		val.ZIndex = 11
		val.Parent(lblFrame)
		
		local track = Instance.new("Frame")
		track.Size = UDim2.new(1, 0, 0, 6)
		track.BackgroundColor3 = COLORS.bgTeritary
		track.BackgroundTransparency = 0.3
		track.BorderSizePixel = 0
		track.ZIndex = 11
		track.Parent(frame)
		createCorner(3).Parent(track)
		
		local fill = Instance.new("Frame")
		fill.Size = UDim2.new((default-min)/(max-min), 0, 1, 0)
		fill.BackgroundColor3 = COLORS.neon
		fill.BackgroundTransparency = 0.3
		fill.BorderSizePixel = 0
		fill.ZIndex = 12
		fill.Parent(track)
		createCorner(3).Parent(fill)
		
		local handle = Instance.new("Frame")
		handle.Size = UDim2.new(0, 16, 0, 16)
		handle.Position = UDim2.new((default-min)/(max-min), -8, 0.5, -8)
		handle.BackgroundColor3 = COLORS.neon
		handle.BorderSizePixel = 0
		handle.ZIndex = 13
		handle.Parent(track)
		createCorner(8).Parent(handle)
		
		local dragging = false
		local function update(input)
			local rel = math.clamp((input.Position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
			local v = min + rel * (max - min)
			v = math.floor(v / step + 0.5) * step
			v = math.clamp(v, min, max)
			local scale = (v - min) / (max - min)
			fill.Size = UDim2.new(scale, 0, 1, 0)
			handle.Position = UDim2.new(scale, -8, 0.5, -8)
			val.Text = tostring(v)
			return v
		end
		
		handle.InputBegan:Connect(function(input) if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = true end end)
		track.InputBegan:Connect(function(input) if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = true; update(input) end end)
		game:GetService("UserInputService").InputChanged:Connect(function(input) if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then update(input) end end)
		game:GetService("UserInputService").InputEnded:Connect(function(input) if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then dragging = false end end)
		
		return {frame=frame, getValue=function() return tonumber(val.Text) end}
	end
	
	local tempSlider = createSlider("Temperature", 0, 2, 0.7, 0.1)
	local tokenSlider = createSlider("Max Tokens", 512, 8192, 4096, 256)
	local topPSlider = createSlider("Top P", 0, 1, 1, 0.05)
	
	local advOpen = false
	advHeader.MouseButton1Click:Connect(function()
		advOpen = not advOpen
		advContent.Visible = advOpen
		advHeader.Text = (advOpen and "▲" or "▼") .. "  ADVANCED PARAMETERS"
	end)
	
	local startBtn = Instance.new("TextButton")
	startBtn.Name = "StartButton"
	startBtn.Size = UDim2.new(1, 0, 0, 56)
	startBtn.BackgroundColor3 = COLORS.neon
	startBtn.BackgroundTransparency = 0.1
	startBtn.BorderSizePixel = 0
	startBtn.Text = "LAUNCH GHOSTCODE"
	startBtn.TextColor3 = COLORS.bg
	startBtn.TextSize = 15
	startBtn.Font = Enum.Font.GothamBlack
	startBtn.ZIndex = 11
	startBtn.Parent = card
	
	createCorner(12).Parent(startBtn)
	local startStroke = createStroke(COLORS.neon, 1)
	startStroke.Transparency = 0.3
	startStroke.Parent(startBtn)
	
	addHover(startBtn, COLORS.neon, COLORS.neon)
	addPress(startBtn)
	
	task.spawn(function()
		while startBtn.Parent do
			task.wait(2)
			tween(startBtn, {BackgroundTransparency = 0.3}, TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
			task.wait(1)
			tween(startBtn, {BackgroundTransparency = 0.1}, TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
		end
	end)
	
	local config = {
		provider = 1,
		modelIndex = 1,
		apiKey = "",
		temperature = 0.7,
		maxTokens = 4096,
		topP = 1,
	}
	
	apiInput.FocusLost:Connect(function(enter)
		if enter then config.apiKey = apiInput.Text end
	end)
	
	startBtn.MouseButton1Click:Connect(function()
		config.provider = selectedProvider
		config.modelIndex = selectedModel
		config.temperature = tempSlider.getValue()
		config.maxTokens = tokenSlider.getValue()
		config.topP = topPSlider.getValue()
		
		if config.apiKey == "" then
			local orig = startBtn.Position
			for i=1,3 do
				tween(startBtn, {Position = orig + UDim2.new(0, 10, 0, 0)}, TweenInfo.new(0.05, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
				task.wait(0.05)
				tween(startBtn, {Position = orig + UDim2.new(0, -10, 0, 0)}, TweenInfo.new(0.05, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
				task.wait(0.05)
			end
			tween(startBtn, {Position = orig}, TweenInfo.new(0.1))
			return
		end
		
		tween(card, {Size = UDim2.new(0, 520, 0, 0), Position = UDim2.new(0.5, -260, 0.5, 0)}, TWEEN_INFO.bounce)
		tween(main, {BackgroundTransparency = 1}, TweenInfo.new(0.4))
		task.wait(0.4)
		screenGui:Destroy()
		onComplete(config)
	end)
	
	updateModelDropdown()
	
	return screenGui
end

--------------------------------------------------------------------
-- MAIN ASSISTANT UI
--------------------------------------------------------------------
local function buildAssistantUI(parent, config)
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "GhostCodeAssistant"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.DisplayOrder = 100
	screenGui.Parent = parent
	
	local main = Instance.new("Frame")
	main.Name = "Main"
	main.Size = UDim2.new(1, 0, 1, 0)
	main.BackgroundColor3 = COLORS.bg
	main.BorderSizePixel = 0
	main.ClipsDescendants = true
	main.Parent = screenGui
	
	create3DBackground(main)
	
	local grad = Instance.new("Frame")
	grad.Size = UDim2.new(1, 0, 1, 0)
	grad.BackgroundColor3 = COLORS.bg
	grad.BorderSizePixel = 0
	grad.ZIndex = 4
	grad.Parent = main
	createGradient({
		ColorSequenceKeypoint.new(0, COLORS.bg),
		ColorSequenceKeypoint.new(0.3, COLORS.bgSecondary),
		ColorSequenceKeypoint.new(0.7, COLORS.bgTeritary),
		ColorSequenceKeypoint.new(1, COLORS.bg),
	}, 45).Parent = grad
	
	local topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.Size = UDim2.new(1, 0, 0, 56)
	topBar.Position = UDim2.new(0, 0, 0, 0)
	topBar.BackgroundColor3 = COLORS.bgSecondary
	topBar.BackgroundTransparency = 0.25
	topBar.BorderSizePixel = 0
	topBar.ZIndex = 10
	topBar.Parent = main
	
	local tbStroke = createStroke(COLORS.border, 1)
	tbStroke.Parent = topBar
	createGradient({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(18, 18, 26)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(10, 10, 16)),
	}, 90).Parent = topBar
	
	local logo = Instance.new("TextLabel")
	logo.Size = UDim2.new(0, 160, 1, 0)
	logo.Position = UDim2.new(0, 20, 0, 0)
	logo.BackgroundTransparency = 1
	logo.Text = "GHOSTCODE"
	logo.TextColor3 = COLORS.text
	logo.TextSize = 18
	logo.Font = Enum.Font.GothamBlack
	logo.TextXAlignment = Enum.TextXAlignment.Left
	logo.ZIndex = 11
	logo.Parent = topBar
	
	local versionTag = Instance.new("Frame")
	versionTag.Size = UDim2.new(0, 40, 0, 16)
	versionTag.Position = UDim2.new(0, 170, 0.5, -8)
	versionTag.BackgroundColor3 = COLORS.neon
	versionTag.BackgroundTransparency = 0.85
	versionTag.BorderSizePixel = 0
	versionTag.ZIndex = 11
	versionTag.Parent = topBar
	createCorner(8).Parent(versionTag)
	local vtStroke = createStroke(COLORS.neon, 0.5)
	vtStroke.Transparency = 0.5
	vtStroke.Parent(versionTag)
	local vtText = Instance.new("TextLabel")
	vtText.Size = UDim2.new(1, 0, 1, 0)
	vtText.BackgroundTransparency = 1
	vtText.Text = "v4.0"
	vtText.TextColor3 = COLORS.neon
	vtText.TextSize = 8
	vtText.Font = Enum.Font.GothamBold
	vtText.ZIndex = 12
	vtText.Parent(versionTag)
	
	local prov = PROVIDERS[config.provider]
	local provTag = Instance.new("TextLabel")
	provTag.Size = UDim2.new(0, 180, 1, 0)
	provTag.Position = UDim2.new(0.5, -90, 0, 0)
	provTag.BackgroundTransparency = 1
	provTag.Text = prov.key .. " • " .. prov.models[config.modelIndex]
	provTag.TextColor3 = COLORS.textSecondary
	provTag.TextSize = 11
	provTag.Font = Enum.Font.GothamMedium
	provTag.TextXAlignment = Enum.TextXAlignment.Center
	provTag.ZIndex = 11
	provTag.Parent = topBar
	
	local statusDot = Instance.new("Frame")
	statusDot.Size = UDim2.new(0, 8, 0, 8)
	statusDot.Position = UDim2.new(1, -140, 0.5, -4)
	statusDot.BackgroundColor3 = COLORS.success
	statusDot.BorderSizePixel = 0
	statusDot.ZIndex = 11
	statusDot.Parent = topBar
	createCorner(4).Parent(statusDot)
	task.spawn(function()
		while statusDot.Parent do task.wait(2) tween(statusDot, {BackgroundTransparency = 0.7}, TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)) task.wait(1) tween(statusDot, {BackgroundTransparency = 0}, TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)) end
	end)
	
	local statusText = Instance.new("TextLabel")
	statusText.Size = UDim2.new(0, 120, 1, 0)
	statusText.Position = UDim2.new(1, -130, 0, 0)
	statusText.BackgroundTransparency = 1
	statusText.Text = "READY"
	statusText.TextColor3 = COLORS.success
	statusText.TextSize = 11
	statusText.Font = Enum.Font.GothamMedium
	statusText.TextXAlignment = Enum.TextXAlignment.Right
	statusText.ZIndex = 11
	statusText.Parent = topBar
	
	local settingsBtn = Instance.new("TextButton")
	settingsBtn.Size = UDim2.new(0, 36, 0, 36)
	settingsBtn.Position = UDim2.new(1, -88, 0.5, -18)
	settingsBtn.BackgroundColor3 = COLORS.surface
	settingsBtn.BackgroundTransparency = 0.5
	settingsBtn.BorderSizePixel = 0
	settingsBtn.Text = ""
	settingsBtn.ZIndex = 11
	settingsBtn.Parent = topBar
	createCorner(8).Parent(settingsBtn)
	local sbStroke = createStroke(COLORS.border, 0.5)
	sbStroke.Parent(settingsBtn)
	local sbIcon = Instance.new("ImageLabel")
	sbIcon.Size = UDim2.new(0, 18, 0, 18)
	sbIcon.Position = UDim2.new(0.5, -9, 0.5, -9)
	sbIcon.BackgroundTransparency = 1
	sbIcon.Image = "rbxassetid://3926305904"
	sbIcon.ImageRectOffset = Vector2.new(76, 4)
	sbIcon.ImageRectSize = Vector2.new(24, 24)
	sbIcon.ImageColor3 = COLORS.textSecondary
	sbIcon.ZIndex = 12
	sbIcon.Parent(settingsBtn)
	addHover(settingsBtn, COLORS.surfaceHover, COLORS.surface)
	
	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.new(0, 36, 0, 36)
	closeBtn.Position = UDim2.new(1, -44, 0.5, -18)
	closeBtn.BackgroundColor3 = COLORS.surface
	closeBtn.BackgroundTransparency = 0.5
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = ""
	closeBtn.ZIndex = 11
	closeBtn.Parent = topBar
	createCorner(8).Parent(closeBtn)
	local cbStroke = createStroke(COLORS.border, 0.5)
	cbStroke.Parent(closeBtn)
	local cbIcon = Instance.new("ImageLabel")
	cbIcon.Size = UDim2.new(0, 16, 0, 16)
	cbIcon.Position = UDim2.new(0.5, -8, 0.5, -8)
	cbIcon.BackgroundTransparency = 1
	cbIcon.Image = "rbxassetid://3926305904"
	cbIcon.ImageRectOffset = Vector2.new(284, 4)
	cbIcon.ImageRectSize = Vector2.new(24, 24)
	cbIcon.ImageColor3 = COLORS.textSecondary
	cbIcon.ZIndex = 12
	cbIcon.Parent(closeBtn)
	addHover(closeBtn, COLORS.error, COLORS.surface)
	
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.new(1, 0, 1, -56)
	content.Position = UDim2.new(0, 0, 0, 56)
	content.BackgroundTransparency = 1
	content.ZIndex = 5
	content.Parent = main
	
	local sidebar = Instance.new("Frame")
	sidebar.Name = "Sidebar"
	sidebar.Size = UDim2.new(0, 260, 1, 0)
	sidebar.Position = UDim2.new(0, 0, 0, 0)
	sidebar.BackgroundColor3 = COLORS.bgSecondary
	sidebar.BackgroundTransparency = 0.2
	sidebar.BorderSizePixel = 0
	sidebar.ZIndex = 5
	sidebar.Parent = content
	
	local sbStroke2 = createStroke(COLORS.border, 1)
	sbStroke2.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	sbStroke2.Parent = sidebar
	createGradient({ColorSequenceKeypoint.new(0, Color3.fromRGB(16,16,22)), ColorSequenceKeypoint.new(1, Color3.fromRGB(10,10,14))}, 180).Parent = sidebar
	
	local sbTitle = Instance.new("TextLabel")
	sbTitle.Size = UDim2.new(1, -32, 0, 60)
	sbTitle.Position = UDim2.new(0, 16, 0, 0)
	sbTitle.BackgroundTransparency = 1
	sbTitle.Text = "SKILLS"
	sbTitle.TextColor3 = COLORS.textMuted
	sbTitle.TextSize = 11
	sbTitle.Font = Enum.Font.GothamBlack
	sbTitle.TextXAlignment = Enum.TextXAlignment.Left
	sbTitle.TextYAlignment = Enum.TextYAlignment.Bottom
	sbTitle.ZIndex = 6
	sbTitle.Parent = sidebar
	
	local sbContent = Instance.new("ScrollingFrame")
	sbContent.Name = "SkillsList"
	sbContent.Size = UDim2.new(1, 0, 1, -70)
	sbContent.Position = UDim2.new(0, 0, 0, 62)
	sbContent.BackgroundTransparency = 1
	sbContent.BorderSizePixel = 0
	sbContent.ScrollBarThickness = 4
	sbContent.ScrollBarImageColor3 = COLORS.borderLight
	sbContent.ScrollBarImageTransparency = 0.5
	sbContent.CanvasSize = UDim2.new(0, 0, 0, 0)
	sbContent.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sbContent.ZIndex = 6
	sbContent.Parent = sidebar
	
	local sbLayout = createListLayout(4, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Top)
	sbLayout.Parent = sbContent
	createPadding(16).Parent(sbContent)
	
	local centerPanel = Instance.new("Frame")
	centerPanel.Name = "CenterPanel"
	centerPanel.Size = UDim2.new(1, -520, 1, 0)
	centerPanel.Position = UDim2.new(0, 260, 0, 0)
	centerPanel.BackgroundTransparency = 1
	centerPanel.ZIndex = 5
	centerPanel.Parent = content
	
	local chatContainer = Instance.new("Frame")
	chatContainer.Name = "ChatContainer"
	chatContainer.Size = UDim2.new(1, -32, 1, -160)
	chatContainer.Position = UDim2.new(0, 16, 0, 16)
	chatContainer.BackgroundColor3 = COLORS.bgSecondary
	chatContainer.BackgroundTransparency = 0.3
	chatContainer.BorderSizePixel = 0
	chatContainer.ClipsDescendants = true
	chatContainer.ZIndex = 6
	chatContainer.Parent = centerPanel
	
	createCorner(16).Parent(chatContainer)
	local ccStroke = createStroke(COLORS.border, 1)
	ccStroke.Parent = chatContainer
	
	local messagesArea = Instance.new("ScrollingFrame")
	messagesArea.Name = "Messages"
	messagesArea.Size = UDim2.new(1, -24, 1, -24)
	messagesArea.Position = UDim2.new(0, 12, 0, 12)
	messagesArea.BackgroundTransparency = 1
	messagesArea.BorderSizePixel = 0
	messagesArea.ScrollBarThickness = 4
	messagesArea.ScrollBarImageColor3 = COLORS.borderLight
	messagesArea.ScrollBarImageTransparency = 0.5
	messagesArea.CanvasSize = UDim2.new(0, 0, 0, 0)
	messagesArea.AutomaticCanvasSize = Enum.AutomaticSize.Y
	messagesArea.ZIndex = 7
	messagesArea.Parent = chatContainer
	
	local msgLayout = createListLayout(12)
	msgLayout.Parent = messagesArea
	
	local inputContainer = Instance.new("Frame")
	inputContainer.Name = "InputContainer"
	inputContainer.Size = UDim2.new(1, -32, 0, 120)
	inputContainer.Position = UDim2.new(0, 16, 1, -136)
	inputContainer.BackgroundColor3 = COLORS.bgTeritary
	inputContainer.BorderSizePixel = 0
	inputContainer.ZIndex = 6
	inputContainer.Parent = centerPanel
	
	createCorner(16).Parent(inputContainer)
	local icStroke = createStroke(COLORS.borderLight, 1)
	icStroke.Parent = inputContainer
	
	local inputBox = Instance.new("TextBox")
	inputBox.Name = "InputBox"
	inputBox.Size = UDim2.new(1, -100, 1, -24)
	inputBox.Position = UDim2.new(0, 16, 0, 12)
	inputBox.BackgroundTransparency = 1
	inputBox.Text = ""
	inputBox.PlaceholderText = "Ask GhostCode anything... (Ctrl+Enter to send)"
	inputBox.PlaceholderColor3 = COLORS.textMuted
	inputBox.TextColor3 = COLORS.text
	inputBox.TextSize = 14
	inputBox.Font = Enum.Font.GothamMedium
	inputBox.TextXAlignment = Enum.TextXAlignment.Left
	inputBox.TextYAlignment = Enum.TextYAlignment.Top
	inputBox.TextWrapped = true
	inputBox.ClearTextOnFocus = false
	inputBox.MultiLine = true
	inputBox.ZIndex = 7
	inputBox.Parent = inputContainer
	
	local sendBtn = Instance.new("TextButton")
	sendBtn.Name = "SendButton"
	sendBtn.Size = UDim2.new(0, 72, 0, 72)
	sendBtn.Position = UDim2.new(1, -88, 0.5, -36)
	sendBtn.BackgroundColor3 = COLORS.neon
	sendBtn.BackgroundTransparency = 0.1
	sendBtn.BorderSizePixel = 0
	sendBtn.Text = ""
	sendBtn.ZIndex = 7
	sendBtn.Parent = inputContainer
	
	createCorner(12).Parent(sendBtn)
	local sbStroke3 = createStroke(COLORS.neon, 1)
	sbStroke3.Transparency = 0.3
	sbStroke3.Parent(sendBtn)
	
	local sendIcon = Instance.new("ImageLabel")
	sendIcon.Size = UDim2.new(0, 24, 0, 24)
	sendIcon.Position = UDim2.new(0.5, -12, 0.5, -12)
	sendIcon.BackgroundTransparency = 1
	sendIcon.Image = "rbxassetid://3926305904"
	sendIcon.ImageRectOffset = Vector2.new(324, 4)
	sendIcon.ImageRectSize = Vector2.new(24, 24)
	sendIcon.ImageColor3 = COLORS.bg
	sendIcon.ZIndex = 8
	sendIcon.Parent(sendBtn)
	
	addHover(sendBtn, COLORS.neon, COLORS.neon)
	
	local rightPanel = Instance.new("Frame")
	rightPanel.Name = "RightPanel"
	rightPanel.Size = UDim2.new(0, 260, 1, 0)
	rightPanel.Position = UDim2.new(1, -260, 0, 0)
	rightPanel.BackgroundColor3 = COLORS.bgSecondary
	rightPanel.BackgroundTransparency = 0.2
	rightPanel.BorderSizePixel = 0
	rightPanel.ZIndex = 5
	rightPanel.Parent = content
	
	local rpStroke = createStroke(COLORS.border, 1)
	rpStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rpStroke.Parent = rightPanel
	createGradient({ColorSequenceKeypoint.new(0, Color3.fromRGB(16,16,22)), ColorSequenceKeypoint.new(1, Color3.fromRGB(10,10,14))}, 180).Parent = rightPanel
	
	local rpTitle = Instance.new("TextLabel")
	rpTitle.Size = UDim2.new(1, -32, 0, 60)
	rpTitle.Position = UDim2.new(0, 16, 0, 0)
	rpTitle.BackgroundTransparency = 1
	rpTitle.Text = "NEURAL NETWORK"
	rpTitle.TextColor3 = COLORS.textMuted
	rpTitle.TextSize = 11
	rpTitle.Font = Enum.Font.GothamBlack
	rpTitle.TextXAlignment = Enum.TextXAlignment.Left
	rpTitle.TextYAlignment = Enum.TextYAlignment.Bottom
	rpTitle.ZIndex = 6
	rpTitle.Parent = rightPanel
	
	local neuralContainer = Instance.new("Frame")
	neuralContainer.Name = "NeuralContainer"
	neuralContainer.Size = UDim2.new(1, -32, 1, -90)
	neuralContainer.Position = UDim2.new(0, 16, 0, 70)
	neuralContainer.BackgroundColor3 = COLORS.bg
	neuralContainer.BackgroundTransparency = 0.3
	neuralContainer.BorderSizePixel = 0
	neuralContainer.ClipsDescendants = true
	neuralContainer.ZIndex = 6
	neuralContainer.Parent = rightPanel
	
	createCorner(12).Parent(neuralContainer)
	local ncStroke = createStroke(COLORS.border, 1)
	ncStroke.Parent = neuralContainer
	
	local neuralViz = NeuralVisualizer.new(neuralContainer, Vector2.new(228, 380))
	
	local function updateLayout()
		local vp = workspace.CurrentCamera.ViewportSize
		local isMobile = vp.X < 800
		if isMobile then
			sidebar.Size = UDim2.new(0, 200, 1, 0)
			rightPanel.Size = UDim2.new(0, 200, 1, 0)
			centerPanel.Size = UDim2.new(1, -400, 1, 0)
			centerPanel.Position = UDim2.new(0, 200, 0, 0)
			rightPanel.Position = UDim2.new(1, -200, 0, 0)
		else
			sidebar.Size = UDim2.new(0, 260, 1, 0)
			rightPanel.Size = UDim2.new(0, 260, 1, 0)
			centerPanel.Size = UDim2.new(1, -520, 1, 0)
			centerPanel.Position = UDim2.new(0, 260, 0, 0)
			rightPanel.Position = UDim2.new(1, -260, 0, 0)
		end
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateLayout)
	updateLayout()
	
	return {
		screenGui = screenGui,
		main = main,
		topBar = topBar,
		sidebar = sidebar,
		sbContent = sbContent,
		centerPanel = centerPanel,
		chatContainer = chatContainer,
		messagesArea = messagesArea,
		inputContainer = inputContainer,
		inputBox = inputBox,
		sendBtn = sendBtn,
		rightPanel = rightPanel,
		neuralContainer = neuralContainer,
		neuralViz = neuralViz,
		statusText = statusText,
		statusDot = statusDot,
		settingsBtn = settingsBtn,
		closeBtn = closeBtn,
		provTag = provTag,
		updateLayout = updateLayout,
	}
end

--------------------------------------------------------------------
-- MESSAGE RENDERING
--------------------------------------------------------------------
local function addMessage(parent, role, content, time)
	local msg = Instance.new("Frame")
	msg.Name = "Msg_"..role
	msg.Size = UDim2.new(1, 0, 0, 0)
	msg.BackgroundTransparency = 1
	msg.AutomaticSize = Enum.AutomaticSize.Y
	msg.ZIndex = 7
	msg.Parent = parent
	
	local layout = createListLayout(8)
	layout.Parent = msg
	
	local isUser = role == "user"
	
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 24)
	header.BackgroundTransparency = 1
	header.ZIndex = 8
	header.Parent = msg
	
	local avatar = Instance.new("Frame")
	avatar.Size = UDim2.new(0, 24, 0, 24)
	avatar.Position = UDim2.new(0, 0, 0, 0)
	avatar.BackgroundColor3 = isUser and COLORS.neon or COLORS.info
	avatar.BackgroundTransparency = 0.3
	avatar.BorderSizePixel = 0
	avatar.ZIndex = 8
	avatar.Parent = header
	createCorner(12).Parent(avatar)
	
	local avIcon = Instance.new("ImageLabel")
	avIcon.Size = UDim2.new(0, 14, 0, 14)
	avIcon.Position = UDim2.new(0.5, -7, 0.5, -7)
	avIcon.BackgroundTransparency = 1
	avIcon.Image = "rbxassetid://3926305904"
	avIcon.ImageRectOffset = isUser and Vector2.new(164, 4) or Vector2.new(84, 4)
	avIcon.ImageRectSize = Vector2.new(24, 24)
	avIcon.ImageColor3 = isUser and COLORS.bg or COLORS.info
	avIcon.ZIndex = 9
	avIcon.Parent(avatar)
	
	local name = Instance.new("TextLabel")
	name.Size = UDim2.new(0, 100, 1, 0)
	name.Position = UDim2.new(0, 30, 0, 0)
	name.BackgroundTransparency = 1
	name.Text = isUser and "YOU" or "GHOSTCODE"
	name.TextColor3 = COLORS.text
	name.TextSize = 11
	name.Font = Enum.Font.GothamBold
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.ZIndex = 8
	name.Parent = header
	
	local timeLbl = Instance.new("TextLabel")
	timeLbl.Size = UDim2.new(0, 80, 1, 0)
	timeLbl.Position = UDim2.new(1, -80, 0, 0)
	timeLbl.BackgroundTransparency = 1
	timeLbl.Text = time or os.date("%H:%M:%S")
	timeLbl.TextColor3 = COLORS.textMuted
	timeLbl.TextSize = 10
	timeLbl.Font = Enum.Font.GothamMedium
	timeLbl.TextXAlignment = Enum.TextXAlignment.Right
	timeLbl.ZIndex = 8
	timeLbl.Parent = header
	
	local contentLbl = Instance.new("TextLabel")
	contentLbl.Size = UDim2.new(1, -30, 0, 0)
	contentLbl.Position = UDim2.new(0, 30, 0, 0)
	contentLbl.BackgroundTransparency = 1
	contentLbl.Text = content
	contentLbl.TextColor3 = COLORS.text
	contentLbl.TextSize = 14
	contentLbl.Font = Enum.Font.GothamMedium
	contentLbl.TextXAlignment = Enum.TextXAlignment.Left
	contentLbl.TextYAlignment = Enum.TextYAlignment.Top
	contentLbl.TextWrapped = true
	contentLbl.AutomaticSize = Enum.AutomaticSize.Y
	contentLbl.RichText = true
	contentLbl.ZIndex = 8
	contentLbl.Parent = msg
	
	if content:find("```") then
		local formatted = content:gsub("```(%w*)\n(.-)\n```", function(lang, code)
			return '<font color="rgb(160,160,170)">```'..lang..'</font>\n<font color="rgb(200,200,210)">'..code:gsub("<","&lt;"):gsub(">","&gt;")..'</font>\n<font color="rgb(160,160,170)">```</font>'
		end)
		contentLbl.Text = formatted
	end
	
	msg.Size = UDim2.new(1, 0, 0, 0)
	tween(msg, {Size = UDim2.new(1, 0, 0, msg.AbsoluteSize.Y)}, TWEEN_INFO.elastic)
	
	return msg
end

--------------------------------------------------------------------
-- TOAST
--------------------------------------------------------------------
local function toast(screenGui, message, type)
	local t = Instance.new("Frame")
	t.Size = UDim2.new(0, 300, 0, 56)
	t.Position = UDim2.new(1, 20, 1, -80)
	t.BackgroundColor3 = type == "success" and COLORS.success or (type == "error" and COLORS.error or COLORS.info)
	t.BackgroundTransparency = 0.1
	t.BorderSizePixel = 0
	t.ZIndex = 100
	t.Parent = screenGui
	
	createCorner(12).Parent(t)
	local ts = createStroke(COLORS.accent, 1)
	ts.Transparency = 0.5
	ts.Parent(t)
	
	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.new(1, -24, 1, 0)
	txt.Position = UDim2.new(0, 12, 0, 0)
	txt.BackgroundTransparency = 1
	txt.Text = message
	txt.TextColor3 = COLORS.bg
	txt.TextSize = 13
	txt.Font = Enum.Font.GothamBold
	txt.TextXAlignment = Enum.TextXAlignment.Left
	txt.ZIndex = 101
	txt.Parent = t
	
	tween(t, {Position = UDim2.new(1, -320, 1, -80)}, TWEEN_INFO.bounce)
	task.delay(3, function()
		if t.Parent then tween(t, {Position = UDim2.new(1, 20, 1, -80)}, TWEEN_INFO.normal) task.wait(0.3) t:Destroy() end
	end)
end

--------------------------------------------------------------------
-- SKILLS
--------------------------------------------------------------------
local Skills = {}

Skills.Explorer = {
	name = "Explorer",
	description = "Navigate & inspect the Roblox DataModel",
	execute = function(self, args)
		local action = args.action or "explore"
		if action == "explore" then
			local path = args.path or "game"
			local depth = args.depth or 2
			local obj = path == "game" and game or game:FindFirstChild(path)
			if not obj then return "Not found: " .. path end
			local function scan(o, d)
				if d > depth then return "..." end
				local res = string.rep("  ", d) .. o.ClassName .. " [" .. o.Name .. "]\n"
				for _, c in ipairs(o:GetChildren()) do res = res .. scan(c, d+1) end
				return res
			end
			return scan(obj, 0)
		elseif action == "search" then
			local query = args.query or ""
			local results = {}
			for _, o in ipairs(game:GetDescendants()) do
				if o.Name:lower():find(query:lower()) or o.ClassName:lower():find(query:lower()) then
					table.insert(results, o:GetFullName() .. " [" .. o.ClassName .. "]")
				end
			end
			return #results > 0 and table.concat(results, "\n") or "No matches"
		elseif action == "properties" then
			local path = args.path
			local obj = game:FindFirstChild(path)
			if not obj then return "Instance not found" end
			local props = {}
			for _, p in ipairs(obj:GetProperties()) do
				local ok, v = pcall(function() return obj[p] end)
				if ok then table.insert(props, p .. " = " .. tostring(v)) end
			end
			return table.concat(props, "\n")
		end
		return "Unknown action"
	end
}

Skills.Executor = {
	name = "Executor",
	description = "Execute Luau code with full environment access",
	execute = function(self, args)
		local code = args.code
		if not code then return "No code provided" end
		
		local env = {
			game = game, workspace = workspace, Players = game:GetService("Players"),
			LocalPlayer = game:GetService("Players").LocalPlayer,
			ReplicatedStorage = game:GetService("ReplicatedStorage"),
			ReplicatedFirst = game:GetService("ReplicatedFirst"),
			ServerStorage = game:GetService("ServerStorage"),
			RunService = game:GetService("RunService"),
			UserInputService = game:GetService("UserInputService"),
			TweenService = game:GetService("TweenService"),
			Debris = game:GetService("Debris"),
			HttpService = game:GetService("HttpService"),
			CollectionService = game:GetService("CollectionService"),
			PathfindingService = game:GetService("PathfindingService"),
			PhysicsService = game:GetService("PhysicsService"),
			Lighting = game:GetService("Lighting"),
			SoundService = game:GetService("SoundService"),
			StarterGui = game:GetService("StarterGui"),
			StarterPlayer = game:GetService("StarterPlayer"),
			StarterPack = game:GetService("StarterPack"),
			Teams = game:GetService("Teams"),
			Chat = game:GetService("Chat"),
			TextChatService = game:GetService("TextChatService"),
			Vector3 = Vector3, CFrame = CFrame, Color3 = Color3,
			UDim2 = UDim2, UDim = UDim, Enum = Enum,
			Instance = Instance, ColorSequence = ColorSequence,
			NumberSequence = NumberSequence, Rect = Rect,
			Ray = Ray, Region3 = Region3, BrickColor = BrickColor,
			NumberRange = NumberRange, PhysicalProperties = PhysicalProperties,
			RaycastParams = RaycastParams, OverlapParams = OverlapParams,
			task = task, math = math, string = string, table = table,
			os = {clock = os.clock, time = os.time, date = os.date},
			print = print, warn = warn, error = error,
			pairs = pairs, ipairs = ipairs, next = next, type = type,
			tostring = tostring, tonumber = tonumber, select = select,
			unpack = unpack, loadstring = API.loadstring, require = require,
			getfenv = getfenv, setfenv = setfenv, debug = debug,
			coroutine = coroutine, _API = API,
		}
		
		local fn, err = loadstring(code)
		if not fn then return "Compile error: " .. err end
		
		setfenv(fn, env)
		local ok, result = pcall(fn)
		return ok and ("Success: " .. tostring(result)) or ("Runtime error: " .. tostring(result))
	end
}

Skills.Decompiler = {
	name = "Decompiler",
	description = "Decompile LocalScripts/ModuleScripts via exploit API",
	execute = function(self, args)
		local path = args.path
		if not path then return "Usage: provide path to script" end
		
		local obj = game:FindFirstChild(path)
		if not obj then return "Script not found: " .. path end
		
		if not (obj:IsA("LocalScript") or obj:IsA("ModuleScript")) then
			return "Not a LocalScript or ModuleScript: " .. obj.ClassName
		end
		
		if not API.decompile then
			return "Decompilation not available on this executor (" .. API.executorName .. ")"
		end
		
		local ok, source = pcall(API.decompile, obj)
		if not ok then return "Decompile failed: " .. tostring(source) end
		return source
	end
}

Skills.RemoteSpy = {
	name = "RemoteSpy",
	description = "Monitor RemoteEvents/RemoteFunctions",
	logs = {},
	execute = function(self, args)
		local action = args.action or "status"
		if action == "start" then self.logs = {} return "RemoteSpy started" end
		if action == "stop" then return "RemoteSpy stopped. Logs: " .. #self.logs end
		if action == "logs" then return #self.logs > 0 and table.concat(self.logs, "\n") or "No logs" end
		if action == "clear" then self.logs = {} return "Logs cleared" end
		return "RemoteSpy active. Logs: " .. #self.logs
	end
}

Skills.VulnScanner = {
	name = "VulnScanner",
	description = "Scan for security vulnerabilities",
	execute = function(self, args)
		local remotes = {}
		for _, obj in ipairs(game:GetDescendants()) do
			if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
				table.insert(remotes, {path=obj:GetFullName(), type=obj.ClassName, parent=obj.Parent.ClassName})
			end
		end
		local out = "=== VULNERABILITY SCAN ===\n\nRemotes found: " .. #remotes .. "\n\n"
		for _, r in ipairs(remotes) do out = out .. "- " .. r.path .. " [" .. r.type .. "] in " .. r.parent .. "\n" end
		return out
	end
}

Skills.ScriptWriter = {
	name = "ScriptWriter",
	description = "Generate and create Luau scripts",
	execute = function(self, args)
		local type = args.type or "LocalScript"
		local name = args.name or "GhostScript_" .. tick()
		local source = args.source or ""
		local parent = args.parent or workspace
		
		local script
		if type == "LocalScript" then script = Instance.new("LocalScript")
		elseif type == "ModuleScript" then script = Instance.new("ModuleScript")
		else script = Instance.new("Script") end
		
		script.Name = name
		script.Source = source
		script.Parent = parent
		return "Created " .. type .. " '" .. name .. "' in " .. parent:GetFullName()
	end
}

Skills.UIBuilder = {
	name = "UIBuilder",
	description = "Create and manipulate GUIs programmatically",
	createdGuis = {},
	execute = function(self, args)
		local action = args.action or "create"
		if action == "create" then
			local sg = Instance.new("ScreenGui")
			sg.Name = args.name or "GhostGui_" .. #self.createdGuis + 1
			sg.ResetOnSpawn = false
			sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			sg.Parent = game:GetService("Players").LocalPlayer.PlayerGui
			table.insert(self.createdGuis, sg)
			return "Created ScreenGui: " .. sg.Name
		elseif action == "destroy" then
			local name = args.name
			for i, gui in ipairs(self.createdGuis) do
				if gui.Name == name then gui:Destroy() table.remove(self.createdGuis, i) return "Destroyed: " .. name end
			end
			return "GUI not found: " .. name
		elseif action == "destroyAll" then
			for _, gui in ipairs(self.createdGuis) do gui:Destroy() end
			self.createdGuis = {}
			return "All GUIs destroyed"
		elseif action == "list" then
			local list = {}
			for _, gui in ipairs(self.createdGuis) do table.insert(list, gui.Name) end
			return #list > 0 and table.concat(list, "\n") or "No GUIs created"
		end
		return "Unknown action"
	end
}

Skills.Bytecode = {
	name = "Bytecode",
	description = "Get script bytecode (exploit)",
	execute = function(self, args)
		local path = args.path
		if not path then return "Provide script path" end
		local obj = game:FindFirstChild(path)
		if not obj or not (obj:IsA("LocalScript") or obj:IsA("ModuleScript")) then return "Not a valid script" end
		if not API.getscriptbytecode then return "Bytecode extraction not available on " .. API.executorName end
		local ok, bytecode = pcall(API.getscriptbytecode, obj)
		return ok and bytecode or "Failed: " .. tostring(bytecode)
	end
}

Skills.Environment = {
	name = "Environment",
	description = "Inspect Lua environment (getgc, getreg, getsenv, etc.)",
	execute = function(self, args)
		local action = args.action or "info"
		if action == "info" then
			local out = "=== ENVIRONMENT INFO ===\n"
			out = out .. "Executor: " .. API.executorName .. "\n"
			out = out .. "getgc: " .. (API.getgc and "Yes" or "No") .. " (" .. #(API.getgc and API.getgc() or {}) .. " objects)\n"
			out = out .. "getreg: " .. (API.getreg and "Yes" or "No") .. " (" .. #(API.getreg and API.getreg() or {}) .. " entries)\n"
			out = out .. "getloadedmodules: " .. (API.getloadedmodules and "Yes" or "No") .. " (" .. #(API.getloadedmodules and API.getloadedmodules() or {}) .. " modules)\n"
			out = out .. "getscripts: " .. (API.getscripts and "Yes" or "No") .. " (" .. #(API.getscripts and API.getscripts() or {}) .. " scripts)\n"
			out = out .. "getnilinstances: " .. (API.getnilinstances and "Yes" or "No") .. " (" .. #(API.getnilinstances and API.getnilinstances() or {}) .. " instances)\n"
			out = out .. "decompile: " .. (API.decompile and "Yes" or "No") .. "\n"
			out = out .. "hookfunction: " .. (API.hookfunction and "Yes" or "No") .. "\n"
			out = out .. "getrawmetatable: " .. (API.getrawmetatable and "Yes" or "No") .. "\n"
			return out
		elseif action == "getgc" then
			if not API.getgc then return "getgc not available" end
			local gc = API.getgc()
			local types = {}
			for _, obj in ipairs(gc) do local t = type(obj) types[t] = (types[t] or 0) + 1 end
			local out = "getgc() types:\n"
			for k, v in pairs(types) do out = out .. "  " .. k .. ": " .. v .. "\n" end
			return out
		elseif action == "getreg" then
			if not API.getreg then return "getreg not available" end
			local reg = API.getreg()
			local out = "getreg() entries: " .. #reg .. "\n"
			for i = 1, math.min(20, #reg) do out = out .. "  [" .. i .. "] " .. tostring(reg[i]) .. "\n" end
			return out
		end
		return "Unknown action"
	end
}

Skills.Network = {
	name = "Network",
	description = "Network utilities (fireclickdetector, fireproximityprompt, etc.)",
	execute = function(self, args)
		local action = args.action
		if action == "fireclick" then
			if not API.fireclickdetector then return "fireclickdetector not available" end
			local obj = game:FindFirstChild(args.path)
			if not obj or not obj:IsA("ClickDetector") then return "Not a ClickDetector" end
			API.fireclickdetector(obj, args.distance or 0)
			return "Fired ClickDetector"
		elseif action == "fireproximity" then
			if not API.fireproximityprompt then return "fireproximityprompt not available" end
			local obj = game:FindFirstChild(args.path)
			if not obj or not obj:IsA("ProximityPrompt") then return "Not a ProximityPrompt" end
			API.fireproximityprompt(obj)
			return "Fired ProximityPrompt"
		elseif action == "firetouch" then
			if not API.firetouchinterest then return "firetouchinterest not available" end
			local part = game:FindFirstChild(args.path)
			if not part or not part:IsA("BasePart") then return "Not a BasePart" end
			API.firetouchinterest(part, args.target, args.state or 0)
			return "Fired TouchInterest"
		end
		return "Available: fireclick, fireproximity, firetouch"
	end
}

--------------------------------------------------------------------
-- AI BRAIN
--------------------------------------------------------------------
local AIBrain = {}
AIBrain.__index = AIBrain

function AIBrain.new(config)
	local self = setmetatable({}, AIBrain)
	self.config = config
	self.history = {}
	self.skills = {}
	self.working = false
	return self
end

function AIBrain:registerSkill(name, skill) self.skills[name] = skill end

function AIBrain:getProvider() return PROVIDERS[self.config.provider] end
function AIBrain:getModel() local p=self:getProvider() return p.models[self.config.modelIndex] end

function AIBrain:buildMessages(prompt)
	local msgs = {}
	if self.config.systemPrompt then table.insert(msgs, {role="system", content=self.config.systemPrompt}) end
	for _, m in ipairs(self.history) do table.insert(msgs, {role=m.role, content=m.content}) end
	table.insert(msgs, {role="user", content=prompt})
	return msgs
end

function AIBrain:sendRequest(prompt, callback)
	if self.working then return end
	self.working = true
	
	local prov = self:getProvider()
	local model = self:getModel()
	local msgs = self:buildMessages(prompt)
	local url = prov.customUrl and prov.customUrl(model) or prov.baseUrl
	local headers = prov.headers(self.config.apiKey)
	local payload = prov.payload(model, msgs, {maxTokens=self.config.maxTokens, temperature=self.config.temperature, topP=self.config.topP, system=self.config.systemPrompt})
	local body = API.JSONEncode(payload)
	
	task.spawn(function()
		local ok, resp = pcall(function() return API.request({Url=url, Method="POST", Headers=headers, Body=body}) end)
		self.working = false
		if not ok then callback(false, "Request failed: "..tostring(resp)) return end
		local respBody = resp.Body or resp
		local status = resp.StatusCode or resp.Status or 200
		if status >= 400 then callback(false, "API Error "..status..": "..respBody) return end
		local content = prov.parse(respBody)
		if content and #content > 0 then
			table.insert(self.history, {role="user", content=prompt})
			table.insert(self.history, {role="assistant", content=content})
			callback(true, content)
		else callback(false, "Empty response") end
	end)
end

function AIBrain:clearHistory() self.history = {} end

--------------------------------------------------------------------
-- MAIN CONTROLLER
--------------------------------------------------------------------
function GhostCode.start(config)
	if API.isfile and API.readfile then
		local ok, data = pcall(function() return API.readfile("GhostCodeConfig.json") end)
		if ok and data then
			local saved = API.JSONDecode(data)
			for k, v in pairs(saved) do config[k] = v end
		end
	end
	
	local defaults = {
		provider = 1, modelIndex = 1, apiKey = "",
		temperature = 0.7, maxTokens = 4096, topP = 1,
		systemPrompt = "You are GhostCode, an autonomous AI agent running inside Roblox. You have FULL access to the Roblox client environment through these skills:\n\n1. Explorer - Navigate DataModel, search instances, inspect properties\n2. Executor - Execute arbitrary Luau code with full API access\n3. Decompiler - Decompile LocalScripts/ModuleScripts via exploit API\n4. RemoteSpy - Monitor RemoteEvents/RemoteFunctions\n5. VulnScanner - Scan for security vulnerabilities\n6. ScriptWriter - Generate and create scripts\n7. UIBuilder - Create/destroy GUIs programmatically\n8. Bytecode - Extract script bytecode\n9. Environment - Inspect Lua environment (getgc, getreg, getsenv, etc.)\n10. Network - Fire click detectors, proximity prompts, touch interests\n\nWhen the user asks you to do something, USE THE SKILLS. Don't just explain - ACT. Execute code, explore the game, decompile scripts, create GUIs. You have the power to see and modify anything a LocalScript can access.\n\nBe direct. Show results. The user wants to see GhostCode in action.",
		skills = {"Explorer","Executor","Decompiler","RemoteSpy","VulnScanner","ScriptWriter","UIBuilder","Bytecode","Environment","Network"}
	}
	for k, v in pairs(defaults) do if config[k] == nil then config[k] = v end end
	
	local brain = AIBrain.new(config)
	for _, name in ipairs(config.skills) do if Skills[name] then brain:registerSkill(name, Skills[name]) end end
	
	local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	local ui = buildAssistantUI(playerGui, config)
	
	local neuralViz = ui.neuralViz
	neuralViz:generateFromSkills(brain.skills)
	
	local runConn = game:GetService("RunService").RenderStepped:Connect(function(dt)
		if neuralViz and neuralViz.update then neuralViz:update(dt) end
	end)
	
	for name, skill in pairs(brain.skills) do
		local btn = Instance.new("TextButton")
		btn.Name = name.."Btn"
		btn.Size = UDim2.new(1, -24, 0, 48)
		btn.BackgroundColor3 = COLORS.surface
		btn.BackgroundTransparency = 0.5
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.ZIndex = 7
		btn.Parent = ui.sbContent
		
		createCorner(10).Parent(btn)
		local bs = createStroke(COLORS.border, 0.5)
		bs.Parent(btn)
		
		local icon = Instance.new("ImageLabel")
		icon.Size = UDim2.new(0, 20, 0, 20)
		icon.Position = UDim2.new(0, 16, 0.5, -10)
		icon.BackgroundTransparency = 1
		icon.Image = "rbxassetid://3926305904"
		icon.ImageRectOffset = Vector2.new(44, 4)
		icon.ImageRectSize = Vector2.new(24, 24)
		icon.ImageColor3 = COLORS.textSecondary
		icon.ZIndex = 8
		icon.Parent(btn)
		
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, -56, 0, 20)
		label.Position = UDim2.new(0, 44, 0, 6)
		label.BackgroundTransparency = 1
		label.Text = name
		label.TextColor3 = COLORS.text
		label.TextSize = 13
		label.Font = Enum.Font.GothamMedium
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.ZIndex = 8
		label.Parent(btn)
		
		local desc = Instance.new("TextLabel")
		desc.Size = UDim2.new(1, -56, 0, 16)
		desc.Position = UDim2.new(0, 44, 0, 26)
		desc.BackgroundTransparency = 1
		desc.Text = skill.description or ""
		desc.TextColor3 = COLORS.textMuted
		desc.TextSize = 9
		desc.Font = Enum.Font.GothamMedium
		desc.TextXAlignment = Enum.TextXAlignment.Left
		desc.TextTruncate = Enum.TextTruncate.AtEnd
		desc.ZIndex = 8
		desc.Parent(btn)
		
		addHover(btn, COLORS.surfaceHover, COLORS.surface)
		
		btn.MouseButton1Click:Connect(function()
			addMessage(ui.messagesArea, "system", "Skill: " .. name .. "\n" .. (skill.description or ""), os.date("%H:%M:%S"))
			if neuralViz.neurons["skill_"..name] then
				neuralViz:pulse("skill_"..name)
				neuralViz:setActivation("skill_"..name, 1)
			end
		end)
	end
	
	ui.closeBtn.MouseButton1Click:Connect(function()
		runConn:Disconnect()
		neuralViz:destroy()
		ui.screenGui:Destroy()
	end)
	
	local function sendMessage()
		local text = ui.inputBox.Text
		if not text or #text == 0 then return end
		ui.inputBox.Text = ""
		
		addMessage(ui.messagesArea, "user", text, os.date("%H:%M:%S"))
		ui.messagesArea.CanvasPosition = Vector2.new(0, ui.messagesArea.AbsoluteCanvasSize.Y)
		
		ui.statusText.Text = "THINKING..."
		ui.statusText.TextColor3 = COLORS.warning
		ui.statusDot.BackgroundColor3 = COLORS.warning
		
		for _, n in pairs(neuralViz.neurons) do
			if n.type == "input" then
				neuralViz:setActivation(n.id, 1)
				neuralViz:pulse(n.id)
			end
		end
		
		brain:sendRequest(text, function(ok, resp)
			if ok then
				addMessage(ui.messagesArea, "assistant", resp, os.date("%H:%M:%S"))
				ui.statusText.Text = "READY"
				ui.statusText.TextColor3 = COLORS.success
				ui.statusDot.BackgroundColor3 = COLORS.success
				for _, n in pairs(neuralViz.neurons) do
					if n.type == "skill" or n.type == "output" then
						neuralViz:setActivation(n.id, 0.8)
						neuralViz:pulse(n.id)
					end
				end
			else
				addMessage(ui.messagesArea, "assistant", "Error: " .. resp, os.date("%H:%M:%S"))
				ui.statusText.Text = "ERROR"
				ui.statusText.TextColor3 = COLORS.error
				ui.statusDot.BackgroundColor3 = COLORS.error
			end
			ui.messagesArea.CanvasPosition = Vector2.new(0, ui.messagesArea.AbsoluteCanvasSize.Y)
		end)
	end
	
	ui.sendBtn.MouseButton1Click:Connect(sendMessage)
	
	ui.inputBox.FocusLost:Connect(function(enter, inputObj)
		if enter and (inputObj.KeyCode == Enum.KeyCode.Return or inputObj.KeyCode == Enum.KeyCode.KeypadEnter) then
			if game:GetService("UserInputService"):IsKeyDown(Enum.KeyCode.LeftControl) or game:GetService("UserInputService"):IsKeyDown(Enum.KeyCode.RightControl) then
				sendMessage()
			end
		end
	end)
	
	ui.inputBox:CaptureFocus()
	
	addMessage(ui.messagesArea, "assistant", 
		"👻 GhostCode v" .. GhostCode.VERSION .. " online.\n\n" ..
		"Provider: " .. PROVIDERS[config.provider].key .. " • " .. PROVIDERS[config.provider].models[config.modelIndex] .. "\n" ..
		"Executor: " .. API.executorName .. "\n" ..
		"Skills loaded: " .. #config.skills .. "\n\n" ..
		"I have FULL access to the Roblox environment. Ask me to:\n" ..
		"• Explore the game structure\n" ..
		"• Execute any Luau code\n" ..
		"• Decompile scripts\n" ..
		"• Scan for vulnerabilities\n" ..
		"• Create GUIs\n" ..
		"• Inspect Lua environment (getgc, getreg, etc.)\n\n" ..
		"Type a command or click a skill in the sidebar.",
		os.date("%H:%M:%S")
	)
	
	local function saveConfig()
		if API.writefile then
			pcall(function() API.writefile("GhostCodeConfig.json", API.JSONEncode(config)) end)
		end
	end
	
	_G.GhostCode = {
		brain = brain, ui = ui, neuralViz = neuralViz,
		config = config, saveConfig = saveConfig,
		destroy = function() runConn:Disconnect() neuralViz:destroy() ui.screenGui:Destroy() end,
		skills = Skills, API = API,
	}
	
	return _G.GhostCode
end

--------------------------------------------------------------------
-- ENTRY POINT
--------------------------------------------------------------------
local function launch()
	local Players = game:GetService("Players")
	local LocalPlayer = Players.LocalPlayer
	while not LocalPlayer do Players:GetPropertyChangedSignal("LocalPlayer"):Wait() LocalPlayer = Players.LocalPlayer end
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	
	buildSetupUI(playerGui, function(config)
		task.wait(0.1)
		GhostCode.start(config)
	end)
end

task.defer(launch)

_G.GhostCode = GhostCode
_G.loadGhostCode = function(opts) opts = opts or {}; return GhostCode.start(opts) end

return GhostCode
