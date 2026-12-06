--[[
	GhostCode v3.0 - Autonomous AI for Roblox
	Beautiful black/white UI with neural visualization, multi-provider API support
	Universal exploit compatibility with runtime detection
]]

local GhostCode = {}
GhostCode.VERSION = "3.0.0"
GhostCode.AUTHOR = "moonfederal"

--------------------------------------------------------------------
-- EXPLOIT API DETECTION (Universal)
--------------------------------------------------------------------
local ExploitAPI = {}

function ExploitAPI.detect()
	local api = {}
	
	-- loadstring / load
	api.loadstring = loadstring or load
	
	-- getgenv / getfenv
	api.getgenv = getgenv or function() return _G end
	api.getfenv = getfenv or function() return _G end
	
	-- HttpService
	local httpService = game:GetService("HttpService")
	api.HttpService = httpService
	api.JSONEncode = httpService.JSONEncode
	api.JSONDecode = httpService.JSONDecode
	
	-- request / http_request / syn.request
	api.request = request 
		or http_request 
		or (syn and syn.request)
		or (fluxus and fluxus.request)
		or (krnl and krnl.request)
		or function(opts)
			if opts.Method == "GET" then
				return httpService:GetAsync(opts.Url, true)
			elseif opts.Method == "POST" then
				return httpService:PostAsync(opts.Url, opts.Body or "", Enum.HttpContentType.ApplicationJson, false, opts.Headers)
			end
		end
	
	-- identifyexecutor / identify_executor
	api.executorName = identifyexecutor 
		or identify_executor 
		or (syn and "Synapse X")
		or (fluxus and "Fluxus")
		or (krnl and "Krnl")
		or (electron and "Electron")
		or "Unknown"
	
	-- queue_on_teleport
	api.queue_on_teleport = queue_on_teleport 
		or (syn and syn.queue_on_teleport)
		or (fluxus and fluxus.queue_on_teleport)
	
	-- isfile / readfile / writefile / delfile / listfiles
	api.isfile = isfile
	api.readfile = readfile
	api.writefile = writefile
	api.delfile = delfile
	api.listfiles = listfiles
	
	-- getcustomasset / getsynasset
	api.getcustomasset = getcustomasset or getsynasset
	
	-- Drawing API
	api.Drawing = Drawing
	
	-- Clipboard
	api.setclipboard = setclipboard or toclipboard
	
	-- Console
	api.rconsoleprint = rconsoleprint or print
	api.rconsolewarn = rconsolewarn or warn
	api.rconsoleerr = rconsoleerr or error
	
	return api
end

local API = ExploitAPI.detect()

--------------------------------------------------------------------
-- PROVIDERS CONFIGURATION
--------------------------------------------------------------------
local PROVIDERS = {
	Claude = {
		name = "Claude (Anthropic)",
		baseUrl = "https://api.anthropic.com/v1/messages",
		models = {
			"claude-3-5-sonnet-20241022",
			"claude-3-5-haiku-20241022",
			"claude-3-opus-20240229",
			"claude-3-sonnet-20240229",
			"claude-3-haiku-20240307"
		},
		headers = function(key) return {
			["x-api-key"] = key,
			["anthropic-version"] = "2023-06-01",
			["content-type"] = "application/json"
		} end,
		payload = function(model, messages, opts)
			return {
				model = model,
				max_tokens = opts.maxTokens or 4096,
				temperature = opts.temperature or 0.7,
				messages = messages,
				system = opts.system
			}
		end,
		parse = function(body)
			local data = API.JSONDecode(body)
			return data.content and data.content[1] and data.content[1].text or ""
		end
	},
	OpenAI = {
		name = "OpenAI",
		baseUrl = "https://api.openai.com/v1/chat/completions",
		models = {
			"gpt-4o",
			"gpt-4o-mini",
			"gpt-4-turbo",
			"gpt-4",
			"gpt-3.5-turbo"
		},
		headers = function(key) return {
			["Authorization"] = "Bearer " .. key,
			["Content-Type"] = "application/json"
		} end,
		payload = function(model, messages, opts)
			return {
				model = model,
				messages = messages,
				max_tokens = opts.maxTokens or 4096,
				temperature = opts.temperature or 0.7,
				top_p = opts.topP or 1
			}
		end,
		parse = function(body)
			local data = API.JSONDecode(body)
			return data.choices and data.choices[1] and data.choices[1].message and data.choices[1].message.content or ""
		end
	},
	Mistral = {
		name = "Mistral AI",
		baseUrl = "https://api.mistral.ai/v1/chat/completions",
		models = {
			"mistral-large-latest",
			"mistral-medium-latest",
			"mistral-small-latest",
			"codestral-latest",
			"open-mistral-7b",
			"open-mixtral-8x7b"
		},
		headers = function(key) return {
			["Authorization"] = "Bearer " .. key,
			["Content-Type"] = "application/json"
		} end,
		payload = function(model, messages, opts)
			return {
				model = model,
				messages = messages,
				max_tokens = opts.maxTokens or 4096,
				temperature = opts.temperature or 0.7
			}
		end,
		parse = function(body)
			local data = API.JSONDecode(body)
			return data.choices and data.choices[1] and data.choices[1].message and data.choices[1].message.content or ""
		end
	},
	Groq = {
		name = "Groq",
		baseUrl = "https://api.groq.com/openai/v1/chat/completions",
		models = {
			"llama-3.3-70b-versatile",
			"llama-3.1-70b-versatile",
			"llama-3.1-8b-instant",
			"mixtral-8x7b-32768",
			"gemma2-9b-it"
		},
		headers = function(key) return {
			["Authorization"] = "Bearer " .. key,
			["Content-Type"] = "application/json"
		} end,
		payload = function(model, messages, opts)
			return {
				model = model,
				messages = messages,
				max_tokens = opts.maxTokens or 4096,
				temperature = opts.temperature or 0.7
			}
		end,
		parse = function(body)
			local data = API.JSONDecode(body)
			return data.choices and data.choices[1] and data.choices[1].message and data.choices[1].message.content or ""
		end
	},
	NVIDIA = {
		name = "NVIDIA (Nemotron)",
		baseUrl = "https://integrate.api.nvidia.com/v1/chat/completions",
		models = {
			"nvidia/nemotron-3-ultra",
			"nvidia/llama-3.1-nemotron-70b-instruct",
			"nvidia/llama-3.1-nemotron-51b-instruct",
			"nvidia/nemotron-4-340b-instruct"
		},
		headers = function(key) return {
			["Authorization"] = "Bearer " .. key,
			["Content-Type"] = "application/json"
		} end,
		payload = function(model, messages, opts)
			return {
				model = model,
				messages = messages,
				max_tokens = opts.maxTokens or 4096,
				temperature = opts.temperature or 0.7
			}
		end,
		parse = function(body)
			local data = API.JSONDecode(body)
			return data.choices and data.choices[1] and data.choices[1].message and data.choices[1].message.content or ""
		end
	},
	OpenRouter = {
		name = "OpenRouter",
		baseUrl = "https://openrouter.ai/api/v1/chat/completions",
		models = {
			"anthropic/claude-3.5-sonnet",
			"anthropic/claude-3-opus",
			"openai/gpt-4o",
			"openai/gpt-4o-mini",
			"mistralai/mistral-large",
			"meta-llama/llama-3.1-70b-instruct",
			"meta-llama/llama-3.1-405b-instruct",
			"google/gemini-pro-1.5",
			"qwen/qwen-2.5-72b-instruct",
			"deepseek/deepseek-chat"
		},
		headers = function(key) return {
			["Authorization"] = "Bearer " .. key,
			["Content-Type"] = "application/json",
			["HTTP-Referer"] = "https://github.com/moonfederal/GhostCode",
			["X-Title"] = "GhostCode"
		} end,
		payload = function(model, messages, opts)
			return {
				model = model,
				messages = messages,
				max_tokens = opts.maxTokens or 4096,
				temperature = opts.temperature or 0.7
			}
		end,
		parse = function(body)
			local data = API.JSONDecode(body)
			return data.choices and data.choices[1] and data.choices[1].message and data.choices[1].message.content or ""
		end
	},
	DeepSeek = {
		name = "DeepSeek",
		baseUrl = "https://api.deepseek.com/chat/completions",
		models = {
			"deepseek-chat",
			"deepseek-coder"
		},
		headers = function(key) return {
			["Authorization"] = "Bearer " .. key,
			["Content-Type"] = "application/json"
		} end,
		payload = function(model, messages, opts)
			return {
				model = model,
				messages = messages,
				max_tokens = opts.maxTokens or 4096,
				temperature = opts.temperature or 0.7
			}
		end,
		parse = function(body)
			local data = API.JSONDecode(body)
			return data.choices and data.choices[1] and data.choices[1].message and data.choices[1].message.content or ""
		end
	},
	Google = {
		name = "Google (Gemini)",
		baseUrl = "https://generativelanguage.googleapis.com/v1beta/models",
		models = {
			"gemini-1.5-pro",
			"gemini-1.5-flash",
			"gemini-1.0-pro"
		},
		headers = function(key) return {
			["x-goog-api-key"] = key,
			["Content-Type"] = "application/json"
		} end,
		payload = function(model, messages, opts)
			local contents = {}
			for _, msg in ipairs(messages) do
				table.insert(contents, {
					role = msg.role == "assistant" and "model" or "user",
					parts = {{text = msg.content}}
				})
			end
			return {
				contents = contents,
				generationConfig = {
					maxOutputTokens = opts.maxTokens or 4096,
					temperature = opts.temperature or 0.7
				}
			}
		end,
		parse = function(body)
			local data = API.JSONDecode(body)
			return data.candidates and data.candidates[1] and data.candidates[1].content and data.candidates[1].content.parts and data.candidates[1].content.parts[1] and data.candidates[1].content.parts[1].text or ""
		end,
		customUrl = function(model) return "https://generativelanguage.googleapis.com/v1beta/models/" .. model .. ":generateContent" end
	},
	Cohere = {
		name = "Cohere",
		baseUrl = "https://api.cohere.ai/v1/chat",
		models = {
			"command-r-plus",
			"command-r",
			"command-light"
		},
		headers = function(key) return {
			["Authorization"] = "Bearer " .. key,
			["Content-Type"] = "application/json"
		} end,
		payload = function(model, messages, opts)
			local message = messages[#messages] and messages[#messages].content or ""
			local chatHistory = {}
			for i = 1, #messages - 1 do
				table.insert(chatHistory, {
					role = messages[i].role == "assistant" and "CHATBOT" or "USER",
					message = messages[i].content
				})
			end
			return {
				model = model,
				message = message,
				chat_history = chatHistory,
				max_tokens = opts.maxTokens or 4096,
				temperature = opts.temperature or 0.7
			}
		end,
		parse = function(body)
			local data = API.JSONDecode(body)
			return data.text or ""
		end
	},
	Perplexity = {
		name = "Perplexity",
		baseUrl = "https://api.perplexity.ai/chat/completions",
		models = {
			"llama-3.1-sonar-large-128k-online",
			"llama-3.1-sonar-small-128k-online",
			"llama-3.1-sonar-large-128k-chat",
			"llama-3.1-sonar-small-128k-chat"
		},
		headers = function(key) return {
			["Authorization"] = "Bearer " .. key,
			["Content-Type"] = "application/json"
		} end,
		payload = function(model, messages, opts)
			return {
				model = model,
				messages = messages,
				max_tokens = opts.maxTokens or 4096,
				temperature = opts.temperature or 0.7
			}
		end,
		parse = function(body)
			local data = API.JSONDecode(body)
			return data.choices and data.choices[1] and data.choices[1].message and data.choices[1].message.content or ""
		end
	},
	Together = {
		name = "Together AI",
		baseUrl = "https://api.together.xyz/v1/chat/completions",
		models = {
			"meta-llama/Meta-Llama-3.1-405B-Instruct-Turbo",
			"meta-llama/Meta-Llama-3.1-70B-Instruct-Turbo",
			"meta-llama/Meta-Llama-3.1-8B-Instruct-Turbo",
			"mistralai/Mixtral-8x7B-Instruct-v0.1",
			"NousResearch/Nous-Hermes-2-Mixtral-8x7B-DPO"
		},
		headers = function(key) return {
			["Authorization"] = "Bearer " .. key,
			["Content-Type"] = "application/json"
		} end,
		payload = function(model, messages, opts)
			return {
				model = model,
				messages = messages,
				max_tokens = opts.maxTokens or 4096,
				temperature = opts.temperature or 0.7
			}
		end,
		parse = function(body)
			local data = API.JSONDecode(body)
			return data.choices and data.choices[1] and data.choices[1].message and data.choices[1].message.content or ""
		end
	},
	Fireworks = {
		name = "Fireworks AI",
		baseUrl = "https://api.fireworks.ai/inference/v1/chat/completions",
		models = {
			"accounts/fireworks/models/llama-v3p1-405b-instruct",
			"accounts/fireworks/models/llama-v3p1-70b-instruct",
			"accounts/fireworks/models/llama-v3p1-8b-instruct",
			"accounts/fireworks/models/mixtral-8x7b-instruct"
		},
		headers = function(key) return {
			["Authorization"] = "Bearer " .. key,
			["Content-Type"] = "application/json"
		} end,
		payload = function(model, messages, opts)
			return {
				model = model,
				messages = messages,
				max_tokens = opts.maxTokens or 4096,
				temperature = opts.temperature or 0.7
			}
		end,
		parse = function(body)
			local data = API.JSONDecode(body)
			return data.choices and data.choices[1] and data.choices[1].message and data.choices[1].message.content or ""
		end
	}
}

--------------------------------------------------------------------
-- NEURAL VISUALIZATION (2D Canvas/SurfaceGui)
--------------------------------------------------------------------
local NeuralVisualizer = {}
NeuralVisualizer.__index = NeuralVisualizer

function NeuralVisualizer.new(parent, size)
	local self = setmetatable({}, NeuralVisualizer)
	self.size = size or Vector2.new(400, 300)
	self.neurons = {}
	self.connections = {}
	self.time = 0
	self.animationSpeed = 1
	
	-- Create SurfaceGui with Canvas
	self.surfaceGui = Instance.new("SurfaceGui")
	self.surfaceGui.Name = "NeuralCanvas"
	self.surfaceGui.Face = Enum.NormalId.Front
	self.surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	self.surfaceGui.CanvasSize = self.size
	self.surfaceGui.AlwaysOnTop = true
	self.surfaceGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	
	-- Create a part to hold the surface gui
	self.part = Instance.new("Part")
	self.part.Name = "NeuralCanvasPart"
	self.part.Size = Vector3.new(self.size.X / 100, self.size.Y / 100, 0.01)
	self.part.Transparency = 1
	self.part.CanCollide = false
	self.part.Anchored = true
	self.part.CFrame = CFrame.new(0, 0, -10)
	self.part.Parent = workspace.CurrentCamera
	
	self.surfaceGui.Adornee = self.part
	self.surfaceGui.Parent = parent
	
	-- Canvas Frame
	self.canvas = Instance.new("Frame")
	self.canvas.Name = "Canvas"
	self.canvas.Size = UDim2.new(1, 0, 1, 0)
	self.canvas.BackgroundTransparency = 1
	self.canvas.ClipsDescendants = true
	self.canvas.Parent = self.surfaceGui
	
	-- Drawing container
	self.drawLayer = Instance.new("Frame")
	self.drawLayer.Name = "DrawLayer"
	self.drawLayer.Size = UDim2.new(1, 0, 1, 0)
	self.drawLayer.BackgroundTransparency = 1
	self.drawLayer.Parent = self.canvas
	
	-- Input handling
	self.canvas.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self.dragging = true
			self.dragStart = input.Position
			self.cameraStart = self.cameraOffset or Vector2.new(0, 0)
		end
	end)
	
	self.canvas.InputChanged:Connect(function(input)
		if self.dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - self.dragStart
			self.cameraOffset = self.cameraStart + Vector2.new(delta.X, delta.Y)
			self:render()
		end
	end)
	
	self.canvas.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self.dragging = false
		end
	end)
	
	-- Scroll zoom
	self.canvas.MouseWheelForward:Connect(function()
		self.zoom = math.min((self.zoom or 1) * 1.1, 3)
		self:render()
	end)
	
	self.canvas.MouseWheelBackward:Connect(function()
		self.zoom = math.max((self.zoom or 1) / 1.1, 0.3)
		self:render()
	end)
	
	self.zoom = 1
	self.cameraOffset = Vector2.new(0, 0)
	
	return self
end

function NeuralVisualizer:addNeuron(id, position, neuronType, skillName)
	local neuron = {
		id = id,
		basePosition = position,
		position = position,
		type = neuronType or "hidden",
		skillName = skillName or "Unknown",
		activation = 0,
		targetActivation = 0,
		color = self:getTypeColor(neuronType),
		size = 8,
		pulse = 0,
		connections = {}
	}
	self.neurons[id] = neuron
	return neuron
end

function NeuralVisualizer:getTypeColor(neuronType)
	local colors = {
		input = Color3.fromRGB(100, 200, 255),
		hidden = Color3.fromRGB(200, 200, 200),
		output = Color3.fromRGB(255, 150, 100),
		skill = Color3.fromRGB(255, 255, 100),
		memory = Color3.fromRGB(200, 100, 255),
		attention = Color3.fromRGB(100, 255, 150)
	}
	return colors[neuronType] or colors.hidden
end

function NeuralVisualizer:connect(fromId, toId, weight)
	local from = self.neurons[fromId]
	local to = self.neurons[toId]
	if from and to then
		table.insert(from.connections, {to = toId, weight = weight or 1})
		table.insert(self.connections, {from = fromId, to = toId, weight = weight or 1, flow = 0})
	end
end

function NeuralVisualizer:setActivation(id, value)
	local neuron = self.neurons[id]
	if neuron then
		neuron.targetActivation = math.clamp(value, 0, 1)
	end
end

function NeuralVisualizer:triggerPulse(id)
	local neuron = self.neurons[id]
	if neuron then
		neuron.pulse = 1
	end
end

function NeuralVisualizer:update(dt)
	self.time = self.time + dt * self.animationSpeed
	
	-- Smooth activation transitions
	for _, neuron in pairs(self.neurons) do
		neuron.activation = neuron.activation + (neuron.targetActivation - neuron.activation) * math.min(dt * 8, 1)
		neuron.pulse = math.max(neuron.pulse - dt * 3, 0)
	end
	
	-- Connection flow animation
	for _, conn in ipairs(self.connections) do
		local from = self.neurons[conn.from]
		local to = self.neurons[conn.to]
		if from and to and from.activation > 0.5 then
			conn.flow = math.min(conn.flow + dt * 5 * conn.weight, 1)
			if conn.flow >= 1 then
				conn.flow = 0
				to.targetActivation = math.min(to.targetActivation + 0.3 * conn.weight, 1)
				self:triggerPulse(conn.to)
			end
		else
			conn.flow = math.max(conn.flow - dt * 2, 0)
		end
	end
	
	-- Subtle position drift for organic feel
	for _, neuron in pairs(self.neurons) do
		local drift = math.sin(self.time * 0.5 + neuron.id * 1.3) * 2
		neuron.position = neuron.basePosition + Vector2.new(
			math.sin(self.time * 0.3 + neuron.id) * 1.5,
			math.cos(self.time * 0.4 + neuron.id * 0.7) * 1.5
		)
	end
	
	self:render()
end

function NeuralVisualizer:render()
	-- Clear previous drawings
	for _, child in ipairs(self.drawLayer:GetChildren()) do
		child:Destroy()
	end
	
	local center = Vector2.new(self.size.X / 2, self.size.Y / 2)
	local zoom = self.zoom
	local offset = self.cameraOffset or Vector2.new(0, 0)
	
	local function worldToScreen(pos)
		return Vector2.new(
			center.X + (pos.X - center.X) * zoom + offset.X,
			center.Y + (pos.Y - center.Y) * zoom + offset.Y
		)
	end
	
	-- Draw connections first (behind neurons)
	for _, conn in ipairs(self.connections) do
		local from = self.neurons[conn.from]
		local to = self.neurons[conn.to]
		if from and to then
			local p1 = worldToScreen(from.position)
			local p2 = worldToScreen(to.position)
			
			local line = Instance.new("Frame")
			line.Name = "Connection"
			line.BackgroundColor3 = Color3.fromRGB(80, 80, 80)
			line.BorderSizePixel = 0
			line.ZIndex = 1
			
			local dist = (p2 - p1).Magnitude
			local angle = math.atan2(p2.Y - p1.Y, p2.X - p1.X)
			
			line.Size = UDim2.new(0, dist, 0, math.max(1, 2 * zoom * conn.weight))
			line.Position = UDim2.new(0, p1.X, 0, p1.Y)
			line.Rotation = math.deg(angle)
			line.AnchorPoint = Vector2.new(0, 0.5)
			
			-- Flow animation
			if conn.flow > 0 then
				local flowPart = Instance.new("Frame")
				flowPart.Name = "Flow"
				flowPart.BackgroundColor3 = Color3.fromRGB(150, 200, 255)
				flowPart.BorderSizePixel = 0
				flowPart.Size = UDim2.new(conn.flow, 0, 1, 0)
				flowPart.BackgroundTransparency = 1 - conn.flow * 0.8
				flowPart.Parent = line
				
				local gradient = Instance.new("UIGradient")
				gradient.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0),
					NumberSequenceKeypoint.new(1, 1)
				})
				gradient.Parent = flowPart
			end
			
			line.Parent = self.drawLayer
		end
	end
	
	-- Draw neurons
	for _, neuron in pairs(self.neurons) do
		local screenPos = worldToScreen(neuron.position)
		local size = neuron.size * zoom
		
		-- Main neuron circle
		local circle = Instance.new("Frame")
		circle.Name = "Neuron_" .. neuron.id
		circle.Size = UDim2.new(0, size, 0, size)
		circle.Position = UDim2.new(0, screenPos.X - size/2, 0, screenPos.Y - size/2)
		circle.BackgroundColor3 = neuron.color
		circle.BorderSizePixel = 0
		circle.ZIndex = 2
		circle.AnchorPoint = Vector2.new(0, 0)
		
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = circle
		
		-- Activation glow
		if neuron.activation > 0 then
			local glow = Instance.new("Frame")
			glow.Name = "Glow"
			glow.Size = UDim2.new(1, 0, 1, 0)
			glow.BackgroundColor3 = neuron.color
			glow.BackgroundTransparency = 1 - neuron.activation * 0.6
			glow.BorderSizePixel = 0
			glow.ZIndex = 1
			
			local glowCorner = Instance.new("UICorner")
			glowCorner.CornerRadius = UDim.new(1, 0)
			glowCorner.Parent = glow
			glow.Parent = circle
			
			-- Pulse ring
			if neuron.pulse > 0 then
				local pulse = Instance.new("Frame")
				pulse.Name = "Pulse"
				pulse.Size = UDim2.new(1 + neuron.pulse * 2, 0, 1 + neuron.pulse * 2, 0)
				pulse.Position = UDim2.new(0.5, 0, 0.5, 0)
				pulse.AnchorPoint = Vector2.new(0.5, 0.5)
				pulse.BackgroundTransparency = 1
				pulse.BorderSizePixel = 0
				pulse.ZIndex = 0
				
				local pulseStroke = Instance.new("UIStroke")
				pulseStroke.Color = neuron.color
				pulseStroke.Thickness = 2 * neuron.pulse
				pulseStroke.Transparency = 1 - neuron.pulse * 0.8
				pulseStroke.Parent = pulse
				
				local pulseCorner = Instance.new("UICorner")
				pulseCorner.CornerRadius = UDim.new(1, 0)
				pulseCorner.Parent = pulse
				pulse.Parent = circle
			end
		end
		
		-- Skill label
		if neuron.skillName and neuron.skillName ~= "Unknown" then
			local label = Instance.new("TextLabel")
			label.Name = "Label"
			label.Size = UDim2.new(0, 120, 0, 18)
			label.Position = UDim2.new(0.5, 0, 1, 4)
			label.AnchorPoint = Vector2.new(0.5, 0)
			label.BackgroundTransparency = 1
			label.Text = neuron.skillName
			label.TextColor3 = Color3.fromRGB(200, 200, 200)
			label.TextSize = 10 * zoom
			label.Font = Enum.Font.GothamMedium
			label.TextXAlignment = Enum.TextXAlignment.Center
			label.ZIndex = 3
			label.Parent = circle
		end
		
		-- Type indicator
		local typeLabel = Instance.new("TextLabel")
		typeLabel.Name = "TypeLabel"
		typeLabel.Size = UDim2.new(0, 50, 0, 14)
		typeLabel.Position = UDim2.new(0.5, 0, 0, -18)
		typeLabel.AnchorPoint = Vector2.new(0.5, 1)
		typeLabel.BackgroundTransparency = 1
		typeLabel.Text = neuron.type:upper()
		typeLabel.TextColor3 = Color3.fromRGB(120, 120, 120)
		typeLabel.TextSize = 8 * zoom
		typeLabel.Font = Enum.Font.GothamBold
		typeLabel.TextXAlignment = Enum.TextXAlignment.Center
		typeLabel.ZIndex = 3
		typeLabel.Parent = circle
		
		circle.Parent = self.drawLayer
	end
	
	-- Background grid
	self:drawGrid()
end

function NeuralVisualizer:drawGrid()
	local center = Vector2.new(self.size.X / 2, self.size.Y / 2)
	local zoom = self.zoom
	local offset = self.cameraOffset or Vector2.new(0, 0)
	local gridSize = 50 * zoom
	
	if gridSize < 20 then return end
	
	for x = -self.size.X, self.size.X * 2, gridSize do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(1, 0, 0, 1)
		line.Position = UDim2.new(0, 0, 0, center.Y + x + offset.Y)
		line.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
		line.BorderSizePixel = 0
		line.ZIndex = 0
		line.Parent = self.drawLayer
	end
	
	for y = -self.size.Y, self.size.Y * 2, gridSize do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(0, 1, 1, 0)
		line.Position = UDim2.new(0, center.X + y + offset.X, 0, 0)
		line.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
		line.BorderSizePixel = 0
		line.ZIndex = 0
		line.Parent = self.drawLayer
	end
end

function NeuralVisualizer:generateFromSkills(skills)
	-- Clear existing
	self.neurons = {}
	self.connections = {}
	
	local skillList = {}
	for name, _ in pairs(skills) do
		table.insert(skillList, name)
	end
	
	-- Input layer
	local inputCount = 5
	for i = 1, inputCount do
		local angle = (i - 1) * (math.pi * 2 / inputCount) - math.pi / 2
		local radius = 120
		self:addNeuron("input_" .. i, Vector2.new(
			self.size.X / 2 + math.cos(angle) * radius,
			self.size.Y / 2 + math.sin(angle) * radius
		), "input", "Input " .. i)
	end
	
	-- Hidden layers (2 layers)
	local hidden1Count = 8
	for i = 1, hidden1Count do
		local angle = (i - 1) * (math.pi * 2 / hidden1Count)
		local radius = 60
		self:addNeuron("hidden1_" .. i, Vector2.new(
			self.size.X / 2 + math.cos(angle) * radius,
			self.size.Y / 2 + math.sin(angle) * radius
		), "hidden", "H1-" .. i)
	end
	
	local hidden2Count = 6
	for i = 1, hidden2Count do
		local angle = (i - 1) * (math.pi * 2 / hidden2Count)
		local radius = 30
		self:addNeuron("hidden2_" .. i, Vector2.new(
			self.size.X / 2 + math.cos(angle) * radius,
			self.size.Y / 2 + math.sin(angle) * radius
		), "hidden", "H2-" .. i)
	end
	
	-- Skill neurons (output layer)
	for i, skillName in ipairs(skillList) do
		local angle = (i - 1) * (math.pi * 2 / #skillList) + math.pi / 2
		local radius = 100
		self:addNeuron("skill_" .. skillName, Vector2.new(
			self.size.X / 2 + math.cos(angle) * radius,
			self.size.Y / 2 + math.sin(angle) * radius
		), "skill", skillName)
	end
	
	-- Memory neurons
	for i = 1, 4 do
		local angle = (i - 1) * (math.pi * 2 / 4)
		local radius = 150
		self:addNeuron("memory_" .. i, Vector2.new(
			self.size.X / 2 + math.cos(angle) * radius,
			self.size.Y / 2 + math.sin(angle) * radius
		), "memory", "Memory " .. i)
	end
	
	-- Attention neurons
	for i = 1, 3 do
		local angle = (i - 1) * (math.pi * 2 / 3) + math.pi / 6
		local radius = 90
		self:addNeuron("attention_" .. i, Vector2.new(
			self.size.X / 2 + math.cos(angle) * radius,
			self.size.Y / 2 + math.sin(angle) * radius
		), "attention", "Attn " .. i)
	end
	
	-- Connect input -> hidden1
	for i = 1, inputCount do
		for j = 1, hidden1Count do
			self:connect("input_" .. i, "hidden1_" .. j, math.random() * 0.5 + 0.3)
		end
	end
	
	-- Connect hidden1 -> hidden2
	for i = 1, hidden1Count do
		for j = 1, hidden2Count do
			self:connect("hidden1_" .. i, "hidden2_" .. j, math.random() * 0.5 + 0.3)
		end
	end
	
	-- Connect hidden2 -> skills
	for i = 1, hidden2Count do
		for _, skillName in ipairs(skillList) do
			self:connect("hidden2_" .. i, "skill_" .. skillName, math.random() * 0.5 + 0.3)
		end
	end
	
	-- Connect memory -> hidden2
	for i = 1, 4 do
		for j = 1, hidden2Count do
			self:connect("memory_" .. i, "hidden2_" .. j, math.random() * 0.3 + 0.2)
		end
	end
	
	-- Connect attention -> all hidden
	for i = 1, 3 do
		for j = 1, hidden1Count do
			self:connect("attention_" .. i, "hidden1_" .. j, math.random() * 0.4 + 0.2)
		end
		for j = 1, hidden2Count do
			self:connect("attention_" .. i, "hidden2_" .. j, math.random() * 0.3 + 0.2)
		end
	end
	
	-- Recurrent connections in hidden layers
	for i = 1, hidden1Count do
		local nextIdx = (i % hidden1Count) + 1
		self:connect("hidden1_" .. i, "hidden1_" .. nextIdx, 0.2)
	end
	for i = 1, hidden2Count do
		local nextIdx = (i % hidden2Count) + 1
		self:connect("hidden2_" .. i, "hidden2_" .. nextIdx, 0.15)
	end
end

function NeuralVisualizer:destroy()
	if self.part then self.part:Destroy() end
	if self.surfaceGui then self.surfaceGui:Destroy() end
end

--------------------------------------------------------------------
-- UI SYSTEM (Beautiful Black/White with Gradients, Waves, Lines)
--------------------------------------------------------------------
local UI = {}
UI.__index = UI

local TWEEN_INFO = {
	fast = TweenInfo.new(0.15, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	normal = TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	slow = TweenInfo.new(0.5, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	bounce = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	elastic = TweenInfo.new(0.6, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out)
}

local COLORS = {
	bg = Color3.fromRGB(8, 8, 10),
	bgSecondary = Color3.fromRGB(14, 14, 18),
	bgTeritary = Color3.fromRGB(20, 20, 26),
	surface = Color3.fromRGB(26, 26, 32),
	surfaceHover = Color3.fromRGB(32, 32, 40),
	border = Color3.fromRGB(40, 40, 50),
	borderLight = Color3.fromRGB(60, 60, 75),
	text = Color3.fromRGB(240, 240, 245),
	textSecondary = Color3.fromRGB(160, 160, 170),
	textMuted = Color3.fromRGB(100, 100, 115),
	accent = Color3.fromRGB(255, 255, 255),
	accentDim = Color3.fromRGB(200, 200, 210),
	success = Color3.fromRGB(80, 220, 140),
	warning = Color3.fromRGB(255, 200, 80),
	error = Color3.fromRGB(255, 100, 120),
	info = Color3.fromRGB(100, 180, 255)
}

function UI.createGradient(colors, rotation)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(colors)
	gradient.Rotation = rotation or 0
	return gradient
end

function UI.createStroke(color, thickness, transparency)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or COLORS.border
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	return stroke
end

function UI.createCorner(radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 8)
	return corner
end

function UI.createPadding(padding)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, padding or 12)
	pad.PaddingBottom = UDim.new(0, padding or 12)
	pad.PaddingLeft = UDim.new(0, padding or 12)
	pad.PaddingRight = UDim.new(0, padding or 12)
	return pad
end

function UI.createListLayout(padding, fillDirection, horizontalAlignment, verticalAlignment)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, padding or 8)
	layout.FillDirection = fillDirection or Enum.FillDirection.Vertical
	layout.HorizontalAlignment = horizontalAlignment or Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = verticalAlignment or Enum.VerticalAlignment.Top
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	return layout
end

function UI.createGridLayout(cellSize, cellPadding, fillDirection, horizontalAlignment, verticalAlignment)
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = cellSize or UDim2.new(0, 120, 0, 40)
	layout.CellPadding = cellPadding or UDim2.new(0, 8, 0, 8)
	layout.FillDirection = fillDirection or Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = horizontalAlignment or Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = verticalAlignment or Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	return layout
end

function UI.tween(object, properties, info)
	local tween = game:GetService("TweenService"):Create(object, info or TWEEN_INFO.normal, properties)
	tween:Play()
	return tween
end

function UI.addHoverEffect(button, hoverColor, originalColor)
	button.MouseEnter:Connect(function()
		UI.tween(button, {BackgroundColor3 = hoverColor or COLORS.surfaceHover}, TWEEN_INFO.fast)
	end)
	button.MouseLeave:Connect(function()
		UI.tween(button, {BackgroundColor3 = originalColor or COLORS.surface}, TWEEN_INFO.fast)
	end)
end

function UI.addPressEffect(button)
	button.MouseButton1Down:Connect(function()
		UI.tween(button, {Size = UDim2.new(button.Size.X.Scale, button.Size.X.Offset - 4, button.Size.Y.Scale, button.Size.Y.Offset - 4)}, TWEEN_INFO.fast)
	end)
	button.MouseButton1Up:Connect(function()
		UI.tween(button, {Size = UDim2.new(button.Size.X.Scale, button.Size.X.Offset + 4, button.Size.Y.Scale, button.Size.Y.Offset + 4)}, TWEEN_INFO.fast)
	end)
end

-- Wave background element
function UI.createWaveBackground(parent, color, speed, amplitude, frequency)
	local wave = Instance.new("Frame")
	wave.Name = "WaveBackground"
	wave.Size = UDim2.new(1, 0, 1, 0)
	wave.BackgroundTransparency = 1
	wave.ClipsDescendants = true
	wave.ZIndex = 0
	wave.Parent = parent
	
	local time = 0
	game:GetService("RunService").RenderStepped:Connect(function(dt)
		time = time + dt * (speed or 0.3)
		for _, child in ipairs(wave:GetChildren()) do
			if child:IsA("Frame") and child.Name:find("WaveLayer") then
				local layerIndex = tonumber(child.Name:match("%d+")) or 1
				local phase = time * (1 + layerIndex * 0.3)
				local yOffset = math.sin(phase) * (amplitude or 20) * layerIndex
				child.Position = UDim2.new(0, 0, 0.5, yOffset)
			end
		end
	end)
	
	-- Create multiple wave layers
	for layer = 1, 4 do
		local layerFrame = Instance.new("Frame")
		layerFrame.Name = "WaveLayer" .. layer
		layerFrame.Size = UDim2.new(1, 0, 0, 200)
		layerFrame.Position = UDim2.new(0, 0, 0.5, 0)
		layerFrame.BackgroundTransparency = 1
		layerFrame.ClipsDescendants = true
		layerFrame.ZIndex = layer
		layerFrame.Parent = wave
		
		local canvas = Instance.new("CanvasGroup")
		canvas.Size = UDim2.new(1, 0, 1, 0)
		canvas.BackgroundTransparency = 1
		canvas.Parent = layerFrame
		
		-- Draw wave using multiple thin frames
		for i = 1, 40 do
			local segment = Instance.new("Frame")
			segment.Size = UDim2.new(0, 2, 0, 2)
			segment.Position = UDim2.new(i / 40, -1, 0.5, 0)
			segment.AnchorPoint = Vector2.new(0.5, 0.5)
			segment.BackgroundColor3 = color or Color3.fromRGB(40, 40, 50)
			segment.BackgroundTransparency = 0.9 - layer * 0.1
			segment.BorderSizePixel = 0
			segment.Parent = canvas
			
			task.spawn(function()
				while segment.Parent do
					task.wait(0.05)
					if not segment.Parent then break end
					local t = time + i * 0.1
					local y = math.sin(t * (0.5 + layer * 0.2) + i * (frequency or 0.3)) * (amplitude or 15) * (layer / 4)
					segment.Position = UDim2.new(i / 40, -1, 0.5, y)
				end
			end)
		end
	end
	
	return wave
end

-- Line grid background
function UI.createLineGrid(parent, color, spacing, speed)
	local grid = Instance.new("Frame")
	grid.Name = "LineGrid"
	grid.Size = UDim2.new(1, 0, 1, 0)
	grid.BackgroundTransparency = 1
	grid.ClipsDescendants = true
	grid.ZIndex = 0
	grid.Parent = parent
	
	local lines = {}
	local time = 0
	
	-- Vertical lines
	for i = 0, 20 do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(0, 1, 1, 0)
		line.Position = UDim2.new(i / 20, 0, 0, 0)
		line.BackgroundColor3 = color or Color3.fromRGB(30, 30, 40)
		line.BackgroundTransparency = 0.85
		line.BorderSizePixel = 0
		line.ZIndex = 1
		line.Parent = grid
		table.insert(lines, {obj = line, axis = "x", index = i})
	end
	
	-- Horizontal lines
	for i = 0, 15 do
		local line = Instance.new("Frame")
		line.Size = UDim2.new(1, 0, 0, 1)
		line.Position = UDim2.new(0, 0, i / 15, 0)
		line.BackgroundColor3 = color or Color3.fromRGB(30, 30, 40)
		line.BackgroundTransparency = 0.85
		line.BorderSizePixel = 0
		line.ZIndex = 1
		line.Parent = grid
		table.insert(lines, {obj = line, axis = "y", index = i})
	end
	
	game:GetService("RunService").RenderStepped:Connect(function(dt)
		time = time + dt * (speed or 0.1)
		for _, lineData in ipairs(lines) do
			local alpha = (math.sin(time + lineData.index * 0.5) + 1) / 2
			lineData.obj.BackgroundTransparency = 0.95 - alpha * 0.15
		end
	end)
	
	return grid
end

-- Particle field background
function UI.createParticleField(parent, count, color)
	local field = Instance.new("Frame")
	field.Name = "ParticleField"
	field.Size = UDim2.new(1, 0, 1, 0)
	field.BackgroundTransparency = 1
	field.ClipsDescendants = true
	field.ZIndex = 0
	field.Parent = parent
	
	local particles = {}
	for i = 1, count do
		local p = Instance.new("Frame")
		p.Size = UDim2.new(0, math.random(1, 3), 0, math.random(1, 3))
		p.Position = UDim2.new(math.random(), 0, math.random(), 0)
		p.BackgroundColor3 = color or Color3.fromRGB(100, 100, 120)
		p.BackgroundTransparency = math.random() * 0.5 + 0.3
		p.BorderSizePixel = 0
		p.ZIndex = 1
		p.Parent = field
		
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = p
		
		table.insert(particles, {
			obj = p,
			x = p.Position.X.Scale,
			y = p.Position.Y.Scale,
			vx = (math.random() - 0.5) * 0.0002,
			vy = (math.random() - 0.5) * 0.0002,
			size = p.Size.X.Offset
		})
	end
	
	game:GetService("RunService").RenderStepped:Connect(function(dt)
		for _, p in ipairs(particles) do
			p.x = p.x + p.vx * dt * 60
			p.y = p.y + p.vy * dt * 60
			
			if p.x < 0 then p.x = 1 elseif p.x > 1 then p.x = 0 end
			if p.y < 0 then p.y = 1 elseif p.y > 1 then p.y = 0 end
			
			p.obj.Position = UDim2.new(p.x, 0, p.y, 0)
			
			-- Subtle size pulsing
			local pulse = math.sin(tick() * 2 + p.x * 10) * 0.3 + 0.7
			p.obj.Size = UDim2.new(0, p.size * pulse, 0, p.size * pulse)
		end
	end)
	
	return field
end

-- Main UI Builder
function UI.buildMainUI(parent, config)
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "GhostCodeUI"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.DisplayOrder = 100
	screenGui.Parent = parent
	
	-- Main container
	local mainFrame = Instance.new("Frame")
	mainFrame.Name = "MainFrame"
	mainFrame.Size = UDim2.new(1, 0, 1, 0)
	mainFrame.BackgroundColor3 = COLORS.bg
	mainFrame.BorderSizePixel = 0
	mainFrame.ClipsDescendants = true
	mainFrame.Parent = screenGui
	
	-- Background layers
	UI.createParticleField(mainFrame, 60, COLORS.accent)
	UI.createLineGrid(mainFrame, COLORS.border, 50, 0.05)
	UI.createWaveBackground(mainFrame, COLORS.accent, 0.2, 30, 0.4)
	
	-- Gradient overlay
	local gradientOverlay = Instance.new("Frame")
	gradientOverlay.Name = "GradientOverlay"
	gradientOverlay.Size = UDim2.new(1, 0, 1, 0)
	gradientOverlay.BackgroundColor3 = COLORS.bg
	gradientOverlay.BackgroundTransparency = 0
	gradientOverlay.BorderSizePixel = 0
	gradientOverlay.ZIndex = 1
	gradientOverlay.Parent = mainFrame
	
	local mainGradient = UI.createGradient({
		ColorSequenceKeypoint.new(0, COLORS.bg),
		ColorSequenceKeypoint.new(0.3, COLORS.bgSecondary),
		ColorSequenceKeypoint.new(0.7, COLORS.bgTeritary),
		ColorSequenceKeypoint.new(1, COLORS.bg)
	}, 45)
	mainGradient.Parent = gradientOverlay
	
	-- Top bar
	local topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.Size = UDim2.new(1, 0, 0, 56)
	topBar.Position = UDim2.new(0, 0, 0, 0)
	topBar.BackgroundColor3 = COLORS.bgSecondary
	topBar.BackgroundTransparency = 0.3
	topBar.BorderSizePixel = 0
	topBar.ZIndex = 10
	topBar.Parent = mainFrame
	
	local topBarStroke = UI.createStroke(COLORS.border, 1)
	topBarStroke.Parent = topBar
	
	local topBarGradient = UI.createGradient({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(20, 20, 28)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(14, 14, 20))
	}, 90)
	topBarGradient.Parent = topBar
	
	-- Logo/Title
	local logo = Instance.new("TextLabel")
	logo.Name = "Logo"
	logo.Size = UDim2.new(0, 180, 1, 0)
	logo.Position = UDim2.new(0, 20, 0, 0)
	logo.BackgroundTransparency = 1
	logo.Text = "GHOSTCODE"
	logo.TextColor3 = COLORS.text
	logo.TextSize = 20
	logo.Font = Enum.Font.GothamBlack
	logo.TextXAlignment = Enum.TextXAlignment.Left
	logo.ZIndex = 11
	logo.Parent = topBar
	
	local logoAccent = Instance.new("TextLabel")
	logoAccent.Name = "LogoAccent"
	logoAccent.Size = UDim2.new(0, 60, 1, 0)
	logoAccent.Position = UDim2.new(0, 170, 0, 0)
	logoAccent.BackgroundTransparency = 1
	logoAccent.Text = "v3.0"
	logoAccent.TextColor3 = COLORS.textMuted
	logoAccent.TextSize = 12
	logoAccent.Font = Enum.Font.GothamBold
	logoAccent.TextXAlignment = Enum.TextXAlignment.Left
	logoAccent.ZIndex = 11
	logoAccent.Parent = topBar
	
	-- Version badge
	local versionBadge = Instance.new("Frame")
	versionBadge.Name = "VersionBadge"
	versionBadge.Size = UDim2.new(0, 44, 0, 18)
	versionBadge.Position = UDim2.new(0, 220, 0.5, -9)
	versionBadge.BackgroundColor3 = COLORS.accent
	versionBadge.BackgroundTransparency = 0.9
	versionBadge.BorderSizePixel = 0
	versionBadge.ZIndex = 11
	versionBadge.Parent = topBar
	
	local badgeCorner = UI.createCorner(9)
	badgeCorner.Parent = versionBadge
	
	local badgeStroke = UI.createStroke(COLORS.borderLight, 0.5)
	badgeStroke.Parent = versionBadge
	
	local badgeText = Instance.new("TextLabel")
	badgeText.Size = UDim2.new(1, 0, 1, 0)
	badgeText.BackgroundTransparency = 1
	badgeText.Text = "BETA"
	badgeText.TextColor3 = COLORS.textMuted
	badgeText.TextSize = 8
	badgeText.Font = Enum.Font.GothamBold
	badgeText.ZIndex = 12
	badgeText.Parent = versionBadge
	
	-- Status indicator
	local statusDot = Instance.new("Frame")
	statusDot.Name = "StatusDot"
	statusDot.Size = UDim2.new(0, 8, 0, 8)
	statusDot.Position = UDim2.new(1, -120, 0.5, -4)
	statusDot.BackgroundColor3 = COLORS.success
	statusDot.BorderSizePixel = 0
	statusDot.ZIndex = 11
	statusDot.Parent = topBar
	
	local dotCorner = UI.createCorner(4)
	dotCorner.Parent = statusDot
	
	-- Pulsing animation
	task.spawn(function()
		while statusDot.Parent do
			task.wait(2)
			if not statusDot.Parent then break end
			UI.tween(statusDot, {BackgroundTransparency = 0.7}, TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
			task.wait(1)
			if not statusDot.Parent then break end
			UI.tween(statusDot, {BackgroundTransparency = 0}, TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
		end
	end)
	
	local statusText = Instance.new("TextLabel")
	statusText.Name = "StatusText"
	statusText.Size = UDim2.new(0, 100, 1, 0)
	statusText.Position = UDim2.new(1, -110, 0, 0)
	statusText.BackgroundTransparency = 1
	statusText.Text = "READY"
	statusText.TextColor3 = COLORS.success
	statusText.TextSize = 11
	statusText.Font = Enum.Font.GothamMedium
	statusText.TextXAlignment = Enum.TextXAlignment.Right
	statusText.ZIndex = 11
	statusText.Parent = topBar
	
	-- Close button
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.Size = UDim2.new(0, 36, 0, 36)
	closeBtn.Position = UDim2.new(1, -44, 0.5, -18)
	closeBtn.BackgroundColor3 = COLORS.surface
	closeBtn.BackgroundTransparency = 0.5
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = ""
	closeBtn.ZIndex = 11
	closeBtn.Parent = topBar
	
	local closeCorner = UI.createCorner(8)
	closeCorner.Parent = closeBtn
	
	local closeStroke = UI.createStroke(COLORS.border, 0.5)
	closeStroke.Parent = closeBtn
	
	local closeIcon = Instance.new("ImageLabel")
	closeIcon.Size = UDim2.new(0, 16, 0, 16)
	closeIcon.Position = UDim2.new(0.5, -8, 0.5, -8)
	closeIcon.BackgroundTransparency = 1
	closeIcon.Image = "rbxassetid://3926305904"
	closeIcon.ImageRectOffset = Vector2.new(284, 4)
	closeIcon.ImageRectSize = Vector2.new(24, 24)
	closeIcon.ImageColor3 = COLORS.textSecondary
	closeIcon.ZIndex = 12
	closeIcon.Parent = closeBtn
	
	UI.addHoverEffect(closeBtn, COLORS.error, COLORS.surface)
	
	-- Main content area
	local contentArea = Instance.new("Frame")
	contentArea.Name = "ContentArea"
	contentArea.Size = UDim2.new(1, 0, 1, -56)
	contentArea.Position = UDim2.new(0, 0, 0, 56)
	contentArea.BackgroundTransparency = 1
	contentArea.ZIndex = 5
	contentArea.Parent = mainFrame
	
	-- Left sidebar
	local sidebar = Instance.new("Frame")
	sidebar.Name = "Sidebar"
	sidebar.Size = UDim2.new(0, 260, 1, 0)
	sidebar.Position = UDim2.new(0, 0, 0, 0)
	sidebar.BackgroundColor3 = COLORS.bgSecondary
	sidebar.BackgroundTransparency = 0.2
	sidebar.BorderSizePixel = 0
	sidebar.ZIndex = 5
	sidebar.Parent = contentArea
	
	local sidebarStroke = UI.createStroke(COLORS.border, 1)
	sidebarStroke.Parent = sidebar
	sidebarStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	
	local sidebarGradient = UI.createGradient({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(18, 18, 24)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 12, 16))
	}, 180)
	sidebarGradient.Parent = sidebar
	
	-- Sidebar content
	local sidebarContent = Instance.new("ScrollingFrame")
	sidebarContent.Name = "SidebarContent"
	sidebarContent.Size = UDim2.new(1, 0, 1, -80)
	sidebarContent.Position = UDim2.new(0, 0, 0, 70)
	sidebarContent.BackgroundTransparency = 1
	sidebarContent.BorderSizePixel = 0
	sidebarContent.ScrollBarThickness = 4
	sidebarContent.ScrollBarImageColor3 = COLORS.borderLight
	sidebarContent.ScrollBarImageTransparency = 0.5
	sidebarContent.CanvasSize = UDim2.new(0, 0, 0, 0)
	sidebarContent.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sidebarContent.ZIndex = 6
	sidebarContent.Parent = sidebar
	
	local sidebarLayout = UI.createListLayout(4, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Top)
	sidebarLayout.Parent = sidebarContent
	
	local sidebarPadding = UI.createPadding(16)
	sidebarPadding.Parent = sidebarContent
	
	-- Sidebar title
	local sidebarTitle = Instance.new("TextLabel")
	sidebarTitle.Name = "SidebarTitle"
	sidebarTitle.Size = UDim2.new(1, -32, 0, 60)
	sidebarTitle.Position = UDim2.new(0, 16, 0, 0)
	sidebarTitle.BackgroundTransparency = 1
	sidebarTitle.Text = "SKILLS"
	sidebarTitle.TextColor3 = COLORS.textMuted
	sidebarTitle.TextSize = 11
	sidebarTitle.Font = Enum.Font.GothamBlack
	sidebarTitle.TextXAlignment = Enum.TextXAlignment.Left
	sidebarTitle.TextYAlignment = Enum.TextYAlignment.Bottom
	sidebarTitle.ZIndex = 6
	sidebarTitle.Parent = sidebar
	
	-- Main panel (center)
	local mainPanel = Instance.new("Frame")
	mainPanel.Name = "MainPanel"
	mainPanel.Size = UDim2.new(1, -520, 1, 0)
	mainPanel.Position = UDim2.new(0, 260, 0, 0)
	mainPanel.BackgroundTransparency = 1
	mainPanel.ZIndex = 5
	mainPanel.Parent = contentArea
	
	-- Right panel (neural visualizer)
	local rightPanel = Instance.new("Frame")
	rightPanel.Name = "RightPanel"
	rightPanel.Size = UDim2.new(0, 260, 1, 0)
	rightPanel.Position = UDim2.new(1, -260, 0, 0)
	rightPanel.BackgroundColor3 = COLORS.bgSecondary
	rightPanel.BackgroundTransparency = 0.2
	rightPanel.BorderSizePixel = 0
	rightPanel.ZIndex = 5
	rightPanel.Parent = contentArea
	
	local rightStroke = UI.createStroke(COLORS.border, 1)
	rightStroke.Parent = rightPanel
	rightStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	
	local rightGradient = UI.createGradient({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(18, 18, 24)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 12, 16))
	}, 180)
	rightGradient.Parent = rightPanel
	
	-- Right panel title
	local rightTitle = Instance.new("TextLabel")
	rightTitle.Name = "RightTitle"
	rightTitle.Size = UDim2.new(1, -32, 0, 60)
	rightTitle.Position = UDim2.new(0, 16, 0, 0)
	rightTitle.BackgroundTransparency = 1
	rightTitle.Text = "NEURAL NETWORK"
	rightTitle.TextColor3 = COLORS.textMuted
	rightTitle.TextSize = 11
	rightTitle.Font = Enum.Font.GothamBlack
	rightTitle.TextXAlignment = Enum.TextXAlignment.Left
	rightTitle.TextYAlignment = Enum.TextYAlignment.Bottom
	rightTitle.ZIndex = 6
	rightTitle.Parent = rightPanel
	
	-- Neural canvas container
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
	
	local neuralCorner = UI.createCorner(12)
	neuralCorner.Parent = neuralContainer
	
	local neuralStroke = UI.createStroke(COLORS.border, 1)
	neuralStroke.Parent = neuralContainer
	
	-- Chat/Console area in main panel
	local chatContainer = Instance.new("Frame")
	chatContainer.Name = "ChatContainer"
	chatContainer.Size = UDim2.new(1, -32, 1, -160)
	chatContainer.Position = UDim2.new(0, 16, 0, 16)
	chatContainer.BackgroundColor3 = COLORS.bgSecondary
	chatContainer.BackgroundTransparency = 0.3
	chatContainer.BorderSizePixel = 0
	chatContainer.ClipsDescendants = true
	chatContainer.ZIndex = 6
	chatContainer.Parent = mainPanel
	
	local chatCorner = UI.createCorner(16)
	chatCorner.Parent = chatContainer
	
	local chatStroke = UI.createStroke(COLORS.border, 1)
	chatStroke.Parent = chatContainer
	
	-- Chat messages area
	local messagesArea = Instance.new("ScrollingFrame")
	messagesArea.Name = "MessagesArea"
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
	
	local messagesLayout = UI.createListLayout(12, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top)
	messagesLayout.Parent = messagesArea
	
	-- Input area
	local inputContainer = Instance.new("Frame")
	inputContainer.Name = "InputContainer"
	inputContainer.Size = UDim2.new(1, -32, 0, 120)
	inputContainer.Position = UDim2.new(0, 16, 1, -136)
	inputContainer.BackgroundColor3 = COLORS.bgTeritary
	inputContainer.BorderSizePixel = 0
	inputContainer.ZIndex = 6
	inputContainer.Parent = mainPanel
	
	local inputCorner = UI.createCorner(16)
	inputCorner.Parent = inputContainer
	
	local inputStroke = UI.createStroke(COLORS.borderLight, 1)
	inputStroke.Parent = inputContainer
	
	-- Input text box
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
	inputBox.TextXAlignment = Enum.TextXAlignment.Left
	inputBox.ZIndex = 7
	inputBox.Parent = inputContainer
	
	-- Send button
	local sendBtn = Instance.new("TextButton")
	sendBtn.Name = "SendButton"
	sendBtn.Size = UDim2.new(0, 72, 0, 72)
	sendBtn.Position = UDim2.new(1, -88, 0.5, -36)
	sendBtn.BackgroundColor3 = COLORS.accent
	sendBtn.BackgroundTransparency = 0.1
	sendBtn.BorderSizePixel = 0
	sendBtn.Text = ""
	sendBtn.ZIndex = 7
	sendBtn.Parent = inputContainer
	
	local sendCorner = UI.createCorner(12)
	sendCorner.Parent = sendBtn
	
	local sendStroke = UI.createStroke(COLORS.accent, 1)
	sendStroke.Transparency = 0.3
	sendStroke.Parent = sendBtn
	
	local sendIcon = Instance.new("ImageLabel")
	sendIcon.Size = UDim2.new(0, 24, 0, 24)
	sendIcon.Position = UDim2.new(0.5, -12, 0.5, -12)
	sendIcon.BackgroundTransparency = 1
	sendIcon.Image = "rbxassetid://3926305904"
	sendIcon.ImageRectOffset = Vector2.new(324, 4)
	sendIcon.ImageRectSize = Vector2.new(24, 24)
	sendIcon.ImageColor3 = COLORS.bg
	sendIcon.ZIndex = 8
	sendIcon.Parent = sendBtn
	
	UI.addHoverEffect(sendBtn, COLORS.accent, COLORS.accent)
	
	-- Settings panel (initially hidden)
	local settingsPanel = Instance.new("Frame")
	settingsPanel.Name = "SettingsPanel"
	settingsPanel.Size = UDim2.new(1, 0, 1, 0)
	settingsPanel.Position = UDim2.new(1, 0, 0, 0)
	settingsPanel.BackgroundColor3 = COLORS.bg
	settingsPanel.BorderSizePixel = 0
	settingsPanel.ZIndex = 20
	settingsPanel.Visible = false
	settingsPanel.Parent = mainFrame
	
	-- Build settings UI
	UI.buildSettingsPanel(settingsPanel, config)
	
	-- Settings toggle button in top bar
	local settingsBtn = Instance.new("TextButton")
	settingsBtn.Name = "SettingsButton"
	settingsBtn.Size = UDim2.new(0, 36, 0, 36)
	settingsBtn.Position = UDim2.new(1, -88, 0.5, -18)
	settingsBtn.BackgroundColor3 = COLORS.surface
	settingsBtn.BackgroundTransparency = 0.5
	settingsBtn.BorderSizePixel = 0
	settingsBtn.Text = ""
	settingsBtn.ZIndex = 11
	settingsBtn.Parent = topBar
	
	local settingsCorner = UI.createCorner(8)
	settingsCorner.Parent = settingsBtn
	
	local settingsStroke = UI.createStroke(COLORS.border, 0.5)
	settingsStroke.Parent = settingsBtn
	
	local settingsIcon = Instance.new("ImageLabel")
	settingsIcon.Size = UDim2.new(0, 18, 0, 18)
	settingsIcon.Position = UDim2.new(0.5, -9, 0.5, -9)
	settingsIcon.BackgroundTransparency = 1
	settingsIcon.Image = "rbxassetid://3926305904"
	settingsIcon.ImageRectOffset = Vector2.new(76, 4)
	settingsIcon.ImageRectSize = Vector2.new(24, 24)
	settingsIcon.ImageColor3 = COLORS.textSecondary
	settingsIcon.ZIndex = 12
	settingsIcon.Parent = settingsBtn
	
	UI.addHoverEffect(settingsBtn, COLORS.surfaceHover, COLORS.surface)
	
	-- Mobile responsive
	local function updateLayout()
		local viewport = workspace.CurrentCamera.ViewportSize
		local isMobile = viewport.X < 800
		
		if isMobile then
			sidebar.Size = UDim2.new(0, 200, 1, 0)
			rightPanel.Size = UDim2.new(0, 200, 1, 0)
			mainPanel.Size = UDim2.new(1, -400, 1, 0)
			mainPanel.Position = UDim2.new(0, 200, 0, 0)
			rightPanel.Position = UDim2.new(1, -200, 0, 0)
		else
			sidebar.Size = UDim2.new(0, 260, 1, 0)
			rightPanel.Size = UDim2.new(0, 260, 1, 0)
			mainPanel.Size = UDim2.new(1, -520, 1, 0)
			mainPanel.Position = UDim2.new(0, 260, 0, 0)
			rightPanel.Position = UDim2.new(1, -260, 0, 0)
		end
	end
	
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateLayout)
	updateLayout()
	
	-- Return UI components
	return {
		screenGui = screenGui,
		mainFrame = mainFrame,
		topBar = topBar,
		sidebar = sidebar,
		sidebarContent = sidebarContent,
		mainPanel = mainPanel,
		rightPanel = rightPanel,
		neuralContainer = neuralContainer,
		chatContainer = chatContainer,
		messagesArea = messagesArea,
		inputContainer = inputContainer,
		inputBox = inputBox,
		sendBtn = sendBtn,
		settingsPanel = settingsPanel,
		settingsBtn = settingsBtn,
		closeBtn = closeBtn,
		statusText = statusText,
		statusDot = statusDot,
		updateLayout = updateLayout
	}
end

function UI.buildSettingsPanel(parent, config)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "SettingsScroll"
	scroll.Size = UDim2.new(1, 0, 1, 0)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = COLORS.borderLight
	scroll.ScrollBarImageTransparency = 0.3
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ZIndex = 21
	scroll.Parent = parent
	
	local layout = UI.createListLayout(24, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Top)
	layout.Parent = scroll
	
	local padding = UI.createPadding(32)
	padding.Parent = scroll
	
	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, -64, 0, 80)
	header.BackgroundTransparency = 1
	header.ZIndex = 22
	header.Parent = scroll
	
	local headerLayout = UI.createListLayout(8, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top)
	headerLayout.Parent = header
	
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 40)
	title.BackgroundTransparency = 1
	title.Text = "SETTINGS"
	title.TextColor3 = COLORS.text
	title.TextSize = 28
	title.Font = Enum.Font.GothamBlack
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = 22
	title.Parent = header
	
	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, 0, 0, 24)
	subtitle.BackgroundTransparency = 1
	subtitle.Text = "Configure AI providers, models, and behavior"
	subtitle.TextColor3 = COLORS.textMuted
	subtitle.TextSize = 14
	subtitle.Font = Enum.Font.GothamMedium
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.ZIndex = 22
	subtitle.Parent = header
	
	-- Provider selection section
	local providerSection = UI.createSection(scroll, "AI PROVIDER", 22)
	
	local providerDropdown = UI.createDropdown(providerSection.content, "Select Provider", {
		"Claude (Anthropic)",
		"OpenAI",
		"Mistral AI",
		"Groq",
		"NVIDIA",
		"OpenRouter",
		"DeepSeek",
		"Google (Gemini)",
		"Cohere",
		"Perplexity",
		"Together AI",
		"Fireworks AI"
	}, config.provider or 1, function(index)
		config.provider = index
		UI.updateModelDropdown(config)
	end)
	providerDropdown.frame.LayoutOrder = 1
	
	-- Model selection
	local modelSection = UI.createSection(scroll, "MODEL", 22)
	config.modelDropdown = UI.createDropdown(modelSection.content, "Select Model", PROVIDERS[getProviderKey(config.provider)].models, config.modelIndex or 1, function(index)
		config.modelIndex = index
	end)
	config.modelDropdown.frame.LayoutOrder = 1
	
	-- API Key input
	local apiSection = UI.createSection(scroll, "API KEY", 22)
	
	local apiInput = Instance.new("TextBox")
	apiInput.Name = "APIKeyInput"
	apiInput.Size = UDim2.new(1, 0, 0, 48)
	apiInput.BackgroundColor3 = COLORS.bgTeritary
	apiInput.BackgroundTransparency = 0.3
	apiInput.BorderSizePixel = 0
	apiInput.Text = config.apiKey or ""
	apiInput.PlaceholderText = "Enter your API key..."
	apiInput.PlaceholderColor3 = COLORS.textMuted
	apiInput.TextColor3 = COLORS.text
	apiInput.TextSize = 14
	apiInput.Font = Enum.Font.GothamMedium
	apiInput.TextXAlignment = Enum.TextXAlignment.Left
	apiInput.ClearTextOnFocus = false
	apiInput.ZIndex = 22
	apiInput.Parent = apiSection.content
	
	local apiCorner = UI.createCorner(10)
	apiCorner.Parent = apiInput
	
	local apiStroke = UI.createStroke(COLORS.border, 1)
	apiStroke.Parent = apiInput
	
	local apiPadding = UI.createPadding(16)
	apiPadding.Parent = apiInput
	
	-- Show/hide toggle
	local showKeyBtn = Instance.new("TextButton")
	showKeyBtn.Name = "ShowKeyButton"
	showKeyBtn.Size = UDim2.new(0, 80, 0, 32)
	showKeyBtn.Position = UDim2.new(1, -90, 0.5, -16)
	showKeyBtn.BackgroundColor3 = COLORS.surface
	showKeyBtn.BackgroundTransparency = 0.3
	showKeyBtn.BorderSizePixel = 0
	showKeyBtn.Text = "SHOW"
	showKeyBtn.TextColor3 = COLORS.textSecondary
	showKeyBtn.TextSize = 11
	showKeyBtn.Font = Enum.Font.GothamBold
	showKeyBtn.ZIndex = 23
	showKeyBtn.Parent = apiInput
	
	local showKeyCorner = UI.createCorner(6)
	showKeyCorner.Parent = showKeyBtn
	
	local showing = false
	showKeyBtn.MouseButton1Click:Connect(function()
		showing = not showing
		apiInput.Text = showing and config.apiKey or string.rep("•", #config.apiKey)
		showKeyBtn.Text = showing and "HIDE" or "SHOW"
	end)
	
	apiInput.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			config.apiKey = apiInput.Text
		end
	end)
	
	-- Parameters section
	local paramsSection = UI.createSection(scroll, "PARAMETERS", 22)
	
	local tempSlider = UI.createSlider(paramsSection.content, "Temperature", 0, 2, config.temperature or 0.7, 0.1, function(value)
		config.temperature = value
	end)
	tempSlider.frame.LayoutOrder = 1
	
	local tokensSlider = UI.createSlider(paramsSection.content, "Max Tokens", 512, 8192, config.maxTokens or 4096, 256, function(value)
		config.maxTokens = value
	end)
	tokensSlider.frame.LayoutOrder = 2
	
	local topPSlider = UI.createSlider(paramsSection.content, "Top P", 0, 1, config.topP or 1, 0.05, function(value)
		config.topP = value
	end)
	topPSlider.frame.LayoutOrder = 3
	
	-- System prompt
	local systemSection = UI.createSection(scroll, "SYSTEM PROMPT", 22)
	
	local systemInput = Instance.new("TextBox")
	systemInput.Name = "SystemPromptInput"
	systemInput.Size = UDim2.new(1, 0, 0, 120)
	systemInput.BackgroundColor3 = COLORS.bgTeritary
	systemInput.BackgroundTransparency = 0.3
	systemInput.BorderSizePixel = 0
	systemInput.Text = config.systemPrompt or "You are GhostCode, an autonomous AI agent running inside Roblox. You have full access to the Roblox client API and can execute Luau code, create GUIs, manipulate instances, and analyze the game environment. Be helpful, precise, and demonstrate your capabilities through action."
	systemInput.PlaceholderText = "System prompt..."
	systemInput.PlaceholderColor3 = COLORS.textMuted
	systemInput.TextColor3 = COLORS.text
	systemInput.TextSize = 13
	systemInput.Font = Enum.Font.GothamMedium
	systemInput.TextXAlignment = Enum.TextXAlignment.Left
	systemInput.TextYAlignment = Enum.TextYAlignment.Top
	systemInput.TextWrapped = true
	systemInput.ClearTextOnFocus = false
	systemInput.MultiLine = true
	systemInput.ZIndex = 22
	systemInput.Parent = systemSection.content
	
	local sysCorner = UI.createCorner(10)
	sysCorner.Parent = systemInput
	
	local sysStroke = UI.createStroke(COLORS.border, 1)
	sysStroke.Parent = systemInput
	
	local sysPadding = UI.createPadding(12)
	sysPadding.Parent = systemInput
	
	systemInput.FocusLost:Connect(function()
		config.systemPrompt = systemInput.Text
	end)
	
	-- Action buttons
	local actionSection = UI.createSection(scroll, "ACTIONS", 22)
	
	local saveBtn = UI.createButton(actionSection.content, "SAVE CONFIGURATION", function()
		saveConfig(config)
		UI.toast("Configuration saved!", "success")
	end, "primary")
	saveBtn.frame.Size = UDim2.new(1, 0, 0, 48)
	saveBtn.frame.LayoutOrder = 1
	
	local testBtn = UI.createButton(actionSection.content, "TEST CONNECTION", function()
		testConnection(config)
	end, "secondary")
	testBtn.frame.Size = UDim2.new(1, 0, 0, 48)
	testBtn.frame.LayoutOrder = 2
	
	local clearBtn = UI.createButton(actionSection.content, "CLEAR CHAT", function()
		clearChat(config)
	end, "ghost")
	clearBtn.frame.Size = UDim2.new(1, 0, 0, 48)
	clearBtn.frame.LayoutOrder = 3
	
	return settingsPanel
end

function UI.createSection(parent, title, titleSize)
	local section = Instance.new("Frame")
	section.Name = title:gsub("%s+", "") .. "Section"
	section.Size = UDim2.new(1, -64, 0, 0)
	section.BackgroundTransparency = 1
	section.AutomaticSize = Enum.AutomaticSize.Y
	section.ZIndex = 22
	section.Parent = parent
	
	local layout = UI.createListLayout(12, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top)
	layout.Parent = section
	
	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.Size = UDim2.new(1, 0, 0, titleSize + 4)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = title
	titleLabel.TextColor3 = COLORS.textMuted
	titleLabel.TextSize = titleSize
	titleLabel.Font = Enum.Font.GothamBlack
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.ZIndex = 22
	titleLabel.Parent = section
	
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.new(1, 0, 0, 0)
	content.BackgroundTransparency = 1
	content.AutomaticSize = Enum.AutomaticSize.Y
	content.ZIndex = 22
	content.Parent = section
	
	local contentLayout = UI.createListLayout(12, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top)
	contentLayout.Parent = content
	
	return {frame = section, content = content, title = titleLabel}
end

function UI.createDropdown(parent, placeholder, options, defaultIndex, callback)
	local frame = Instance.new("Frame")
	frame.Name = "Dropdown"
	frame.Size = UDim2.new(1, 0, 0, 48)
	frame.BackgroundColor3 = COLORS.bgTeritary
	frame.BackgroundTransparency = 0.3
	frame.BorderSizePixel = 0
	frame.ZIndex = 22
	frame.Parent = parent
	
	local corner = UI.createCorner(10)
	corner.Parent = frame
	
	local stroke = UI.createStroke(COLORS.border, 1)
	stroke.Parent = frame
	
	local button = Instance.new("TextButton")
	button.Name = "Button"
	button.Size = UDim2.new(1, 0, 1, 0)
	button.BackgroundTransparency = 1
	button.Text = options[defaultIndex] or placeholder
	button.TextColor3 = COLORS.text
	button.TextSize = 14
	button.Font = Enum.Font.GothamMedium
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.ZIndex = 23
	button.Parent = frame
	
	local btnPadding = UI.createPadding(16)
	btnPadding.Parent = button
	
	local arrow = Instance.new("ImageLabel")
	arrow.Name = "Arrow"
	arrow.Size = UDim2.new(0, 20, 0, 20)
	arrow.Position = UDim2.new(1, -36, 0.5, -10)
	arrow.BackgroundTransparency = 1
	arrow.Image = "rbxassetid://3926305904"
	arrow.ImageRectOffset = Vector2.new(564, 284)
	arrow.ImageRectSize = Vector2.new(20, 20)
	arrow.ImageColor3 = COLORS.textMuted
	arrow.Rotation = -90
	arrow.ZIndex = 23
	arrow.Parent = frame
	
	local dropdownList = Instance.new("Frame")
	dropdownList.Name = "List"
	dropdownList.Size = UDim2.new(1, 0, 0, 0)
	dropdownList.Position = UDim2.new(0, 0, 1, 4)
	dropdownList.BackgroundColor3 = COLORS.bgSecondary
	dropdownList.BackgroundTransparency = 0.1
	dropdownList.BorderSizePixel = 0
	dropdownList.ClipsDescendants = true
	dropdownList.Visible = false
	dropdownList.ZIndex = 30
	dropdownList.Parent = frame
	
	local listCorner = UI.createCorner(10)
	listCorner.Parent = dropdownList
	
	local listStroke = UI.createStroke(COLORS.border, 1)
	listStroke.Parent = dropdownList
	
	local listLayout = UI.createListLayout(0, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top)
	listLayout.Parent = dropdownList
	
	for i, option in ipairs(options) do
		local optBtn = Instance.new("TextButton")
		optBtn.Name = "Option_" .. i
		optBtn.Size = UDim2.new(1, 0, 0, 40)
		optBtn.BackgroundColor3 = COLORS.bgTeritary
		optBtn.BackgroundTransparency = 1
		optBtn.BorderSizePixel = 0
		optBtn.Text = option
		optBtn.TextColor3 = i == defaultIndex and COLORS.accent or COLORS.text
		optBtn.TextSize = 13
		optBtn.Font = Enum.Font.GothamMedium
		optBtn.TextXAlignment = Enum.TextXAlignment.Left
		optBtn.ZIndex = 31
		optBtn.Parent = dropdownList
		
		local optPadding = UI.createPadding(16)
		optPadding.Parent = optBtn
		
		optBtn.MouseEnter:Connect(function()
			UI.tween(optBtn, {BackgroundTransparency = 0.7}, TWEEN_INFO.fast)
		end)
		optBtn.MouseLeave:Connect(function()
			UI.tween(optBtn, {BackgroundTransparency = 1}, TWEEN_INFO.fast)
		end)
		
		optBtn.MouseButton1Click:Connect(function()
			button.Text = option
			dropdownList.Visible = false
			arrow.Rotation = -90
			UI.tween(arrow, {Rotation = -90}, TWEEN_INFO.fast)
			callback(i)
		end)
	end
	
	local isOpen = false
	button.MouseButton1Click:Connect(function()
		isOpen = not isOpen
		dropdownList.Visible = isOpen
		UI.tween(arrow, {Rotation = isOpen and 90 or -90}, TWEEN_INFO.fast)
		
		if isOpen then
			local height = math.min(#options * 40, 200)
			UI.tween(dropdownList, {Size = UDim2.new(1, 0, 0, height)}, TWEEN_INFO.normal)
		else
			UI.tween(dropdownList, {Size = UDim2.new(1, 0, 0, 0)}, TWEEN_INFO.normal)
		end
	end)
	
	return {frame = frame, button = button, list = dropdownList, arrow = arrow}
end

function UI.createSlider(parent, label, min, max, default, step, callback)
	local frame = Instance.new("Frame")
	frame.Name = label .. "Slider"
	frame.Size = UDim2.new(1, 0, 0, 60)
	frame.BackgroundTransparency = 1
	frame.ZIndex = 22
	frame.Parent = parent
	
	local layout = UI.createListLayout(8, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top)
	layout.Parent = frame
	
	local labelFrame = Instance.new("Frame")
	labelFrame.Size = UDim2.new(1, 0, 0, 20)
	labelFrame.BackgroundTransparency = 1
	labelFrame.ZIndex = 22
	labelFrame.Parent = frame
	
	local labelText = Instance.new("TextLabel")
	labelText.Size = UDim2.new(0.7, 0, 1, 0)
	labelText.BackgroundTransparency = 1
	labelText.Text = label
	labelText.TextColor3 = COLORS.textSecondary
	labelText.TextSize = 13
	labelText.Font = Enum.Font.GothamMedium
	labelText.TextXAlignment = Enum.TextXAlignment.Left
	labelText.ZIndex = 22
	labelText.Parent = labelFrame
	
	local valueText = Instance.new("TextLabel")
	valueText.Name = "Value"
	valueText.Size = UDim2.new(0.3, 0, 1, 0)
	valueText.BackgroundTransparency = 1
	valueText.Text = tostring(default)
	valueText.TextColor3 = COLORS.accent
	valueText.TextSize = 13
	valueText.Font = Enum.Font.GothamBold
	valueText.TextXAlignment = Enum.TextXAlignment.Right
	valueText.ZIndex = 22
	valueText.Parent = labelFrame
	
	local sliderTrack = Instance.new("Frame")
	sliderTrack.Name = "Track"
	sliderTrack.Size = UDim2.new(1, 0, 0, 6)
	sliderTrack.BackgroundColor3 = COLORS.bgTeritary
	sliderTrack.BackgroundTransparency = 0.3
	sliderTrack.BorderSizePixel = 0
	sliderTrack.ZIndex = 22
	sliderTrack.Parent = frame
	
	local trackCorner = UI.createCorner(3)
	trackCorner.Parent = sliderTrack
	
	local sliderFill = Instance.new("Frame")
	sliderFill.Name = "Fill"
	sliderFill.Size = UDim2.new((default - min) / (max - min), 0, 1, 0)
	sliderFill.BackgroundColor3 = COLORS.accent
	sliderFill.BackgroundTransparency = 0.3
	sliderFill.BorderSizePixel = 0
	sliderFill.ZIndex = 23
	sliderFill.Parent = sliderTrack
	
	local fillCorner = UI.createCorner(3)
	fillCorner.Parent = sliderFill
	
	local sliderHandle = Instance.new("Frame")
	sliderHandle.Name = "Handle"
	sliderHandle.Size = UDim2.new(0, 18, 0, 18)
	sliderHandle.Position = UDim2.new((default - min) / (max - min), -9, 0.5, -9)
	sliderHandle.BackgroundColor3 = COLORS.accent
	sliderHandle.BorderSizePixel = 0
	sliderHandle.ZIndex = 24
	sliderHandle.Parent = sliderTrack
	
	local handleCorner = UI.createCorner(9)
	handleCorner.Parent = sliderHandle
	
	local dragging = false
	
	local function updateSlider(input)
		local relativeX = math.clamp((input.Position.X - sliderTrack.AbsolutePosition.X) / sliderTrack.AbsoluteSize.X, 0, 1)
		local value = min + relativeX * (max - min)
		value = math.floor(value / step + 0.5) * step
		value = math.clamp(value, min, max)
		
		local fillScale = (value - min) / (max - min)
		sliderFill.Size = UDim2.new(fillScale, 0, 1, 0)
		sliderHandle.Position = UDim2.new(fillScale, -9, 0.5, -9)
		valueText.Text = tostring(value)
		callback(value)
	end
	
	sliderHandle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
		end
	end)
	
	sliderTrack.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			updateSlider(input)
		end
	end)
	
	game:GetService("UserInputService").InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			updateSlider(input)
		end
	end)
	
	game:GetService("UserInputService").InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
	
	return {frame = frame, track = sliderTrack, fill = sliderFill, handle = sliderHandle}
end

function UI.createButton(parent, text, callback, style)
	local frame = Instance.new("Frame")
	frame.Name = text:gsub("%s+", "") .. "Button"
	frame.Size = UDim2.new(1, 0, 0, 48)
	frame.BackgroundTransparency = 1
	frame.ZIndex = 22
	frame.Parent = parent
	
	local button = Instance.new("TextButton")
	button.Name = "Button"
	button.Size = UDim2.new(1, 0, 1, 0)
	button.BackgroundColor3 = style == "primary" and COLORS.accent or (style == "secondary" and COLORS.surface or COLORS.bgTeritary)
	button.BackgroundTransparency = style == "primary" and 0.1 or (style == "secondary" and 0.3 or 0.5)
	button.BorderSizePixel = 0
	button.Text = text
	button.TextColor3 = style == "primary" and COLORS.bg or COLORS.text
	button.TextSize = 13
	button.Font = Enum.Font.GothamBold
	button.ZIndex = 23
	button.Parent = frame
	
	local corner = UI.createCorner(10)
	corner.Parent = button
	
	local stroke = UI.createStroke(
		style == "primary" and COLORS.accent or (style == "secondary" and COLORS.borderLight or COLORS.border),
		1,
		style == "primary" and 0.3 or 0
	)
	stroke.Parent = button
	
	UI.addHoverEffect(button, 
		style == "primary" and COLORS.accent or (style == "secondary" and COLORS.surfaceHover or COLORS.surface),
		style == "primary" and COLORS.accent or (style == "secondary" and COLORS.surface or COLORS.bgTeritary)
	)
	
	button.MouseButton1Click:Connect(callback)
	
	return {frame = frame, button = button}
end

function UI.addMessage(parent, role, content, timestamp)
	local msgFrame = Instance.new("Frame")
	msgFrame.Name = "Message_" .. role
	msgFrame.Size = UDim2.new(1, 0, 0, 0)
	msgFrame.BackgroundTransparency = 1
	msgFrame.AutomaticSize = Enum.AutomaticSize.Y
	msgFrame.ZIndex = 7
	msgFrame.Parent = parent
	
	local layout = UI.createListLayout(8, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Top)
	layout.Parent = msgFrame
	
	local isUser = role == "user"
	
	-- Header
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 24)
	header.BackgroundTransparency = 1
	header.ZIndex = 8
	header.Parent = msgFrame
	
	local avatar = Instance.new("Frame")
	avatar.Size = UDim2.new(0, 24, 0, 24)
	avatar.Position = UDim2.new(0, 0, 0, 0)
	avatar.BackgroundColor3 = isUser and COLORS.accent or COLORS.info
	avatar.BackgroundTransparency = 0.3
	avatar.BorderSizePixel = 0
	avatar.ZIndex = 8
	avatar.Parent = header
	
	local avatarCorner = UI.createCorner(12)
	avatarCorner.Parent = avatar
	
	local avatarIcon = Instance.new("ImageLabel")
	avatarIcon.Size = UDim2.new(0, 14, 0, 14)
	avatarIcon.Position = UDim2.new(0.5, -7, 0.5, -7)
	avatarIcon.BackgroundTransparency = 1
	avatarIcon.Image = isUser and "rbxassetid://3926305904" or "rbxassetid://3926305904"
	avatarIcon.ImageRectOffset = isUser and Vector2.new(164, 4) or Vector2.new(84, 4)
	avatarIcon.ImageRectSize = Vector2.new(24, 24)
	avatarIcon.ImageColor3 = isUser and COLORS.bg or COLORS.info
	avatarIcon.ZIndex = 9
	avatarIcon.Parent = avatar
	
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(0, 100, 1, 0)
	nameLabel.Position = UDim2.new(0, 30, 0, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = isUser and "YOU" or "GHOSTCODE"
	nameLabel.TextColor3 = COLORS.text
	nameLabel.TextSize = 11
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.ZIndex = 8
	nameLabel.Parent = header
	
	local timeLabel = Instance.new("TextLabel")
	timeLabel.Size = UDim2.new(0, 80, 1, 0)
	timeLabel.Position = UDim2.new(1, -80, 0, 0)
	timeLabel.BackgroundTransparency = 1
	timeLabel.Text = timestamp or os.date("%H:%M:%S")
	timeLabel.TextColor3 = COLORS.textMuted
	timeLabel.TextSize = 10
	timeLabel.Font = Enum.Font.GothamMedium
	timeLabel.TextXAlignment = Enum.TextXAlignment.Right
	timeLabel.ZIndex = 8
	timeLabel.Parent = header
	
	-- Content
	local contentLabel = Instance.new("TextLabel")
	contentLabel.Size = UDim2.new(1, -30, 0, 0)
	contentLabel.Position = UDim2.new(0, 30, 0, 0)
	contentLabel.BackgroundTransparency = 1
	contentLabel.Text = content
	contentLabel.TextColor3 = COLORS.text
	contentLabel.TextSize = 14
	contentLabel.Font = Enum.Font.GothamMedium
	contentLabel.TextXAlignment = Enum.TextXAlignment.Left
	contentLabel.TextYAlignment = Enum.TextYAlignment.Top
	contentLabel.TextWrapped = true
	contentLabel.AutomaticSize = Enum.AutomaticSize.Y
	contentLabel.ZIndex = 8
	contentLabel.Parent = msgFrame
	
	-- Code block detection and formatting
	if content:find("```") then
		contentLabel.RichText = true
		-- Simple code block formatting
		local formatted = content:gsub("```(%w*)\n(.-)\n```", function(lang, code)
			return '<font color="rgb(160,160,170)">```' .. lang .. '</font>\n<font color="rgb(200,200,210)">' .. code:gsub("<", "&lt;"):gsub(">", "&gt;") .. '</font>\n<font color="rgb(160,160,170)">```</font>'
		end)
		contentLabel.Text = formatted
	end
	
	-- Animate in
	msgFrame.Size = UDim2.new(1, 0, 0, 0)
	UI.tween(msgFrame, {Size = UDim2.new(1, 0, 0, msgFrame.AbsoluteSize.Y)}, TWEEN_INFO.elastic)
	
	return msgFrame
end

function UI.toast(message, type)
	-- Simple toast notification
	local screenGui = game:GetService("CoreGui"):FindFirstChild("GhostCodeUI") or game:GetService("Players").LocalPlayer.PlayerGui:FindFirstChild("GhostCodeUI")
	if not screenGui then return end
	
	local toast = Instance.new("Frame")
	toast.Size = UDim2.new(0, 300, 0, 56)
	toast.Position = UDim2.new(1, -320, 1, -80)
	toast.BackgroundColor3 = type == "success" and COLORS.success or (type == "error" and COLORS.error or COLORS.info)
	toast.BackgroundTransparency = 0.1
	toast.BorderSizePixel = 0
	toast.ZIndex = 100
	toast.Parent = screenGui
	
	local corner = UI.createCorner(12)
	corner.Parent = toast
	
	local stroke = UI.createStroke(COLORS.accent, 1)
	stroke.Transparency = 0.5
	stroke.Parent = toast
	
	local text = Instance.new("TextLabel")
	text.Size = UDim2.new(1, -24, 1, 0)
	text.Position = UDim2.new(0, 12, 0, 0)
	text.BackgroundTransparency = 1
	text.Text = message
	text.TextColor3 = COLORS.bg
	text.TextSize = 13
	text.Font = Enum.Font.GothamBold
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.ZIndex = 101
	text.Parent = toast
	
	-- Animate in
	toast.Position = UDim2.new(1, 20, 1, -80)
	UI.tween(toast, {Position = UDim2.new(1, -320, 1, -80)}, TWEEN_INFO.bounce)
	
	task.delay(3, function()
		if toast.Parent then
			UI.tween(toast, {Position = UDim2.new(1, 20, 1, -80)}, TWEEN_INFO.normal)
			task.wait(0.3)
			toast:Destroy()
		end
	end)
end

--------------------------------------------------------------------
-- AI BRAIN (Remote API Integration)
--------------------------------------------------------------------
local AIBrain = {}
AIBrain.__index = AIBrain

function AIBrain.new(config)
	local self = setmetatable({}, AIBrain)
	self.config = config
	self.history = {}
	self.skills = {}
	self.tools = {}
	self.working = false
	return self
end

function AIBrain:registerSkill(name, skill)
	self.skills[name] = skill
end

function AIBrain:registerTool(name, tool)
	self.tools[name] = tool
end

function AIBrain:getProvider()
	local keys = {}
	for k, _ in pairs(PROVIDERS) do table.insert(keys, k) end
	table.sort(keys)
	return PROVIDERS[keys[self.config.provider or 1]]
end

function AIBrain:getModel()
	local provider = self:getProvider()
	return provider.models[self.config.modelIndex or 1]
end

function AIBrain:buildMessages(prompt)
	local messages = {}
	
	-- System prompt
	if self.config.systemPrompt then
		table.insert(messages, {role = "system", content = self.config.systemPrompt})
	end
	
	-- History
	for _, msg in ipairs(self.history) do
		table.insert(messages, {role = msg.role, content = msg.content})
	end
	
	-- Current prompt
	table.insert(messages, {role = "user", content = prompt})
	
	return messages
end

function AIBrain:sendRequest(prompt, callback)
	if self.working then return end
	self.working = true
	
	local provider = self:getProvider()
	local model = self:getModel()
	local messages = self:buildMessages(prompt)
	
	local url = provider.customUrl and provider.customUrl(model) or provider.baseUrl
	local headers = provider.headers(self.config.apiKey)
	local payload = provider.payload(model, messages, {
		maxTokens = self.config.maxTokens or 4096,
		temperature = self.config.temperature or 0.7,
		topP = self.config.topP or 1,
		system = self.config.systemPrompt
	})
	
	local body = API.JSONEncode(payload)
	
	task.spawn(function()
		local success, response = pcall(function()
			return API.request({
				Url = url,
				Method = "POST",
				Headers = headers,
				Body = body
			})
		end)
		
		self.working = false
		
		if not success then
			callback(false, "Request failed: " .. tostring(response))
			return
		end
		
		local responseBody = response.Body or response
		local statusCode = response.StatusCode or response.Status or 200
		
		if statusCode >= 400 then
			callback(false, "API Error " .. statusCode .. ": " .. responseBody)
			return
		end
		
		local content = provider.parse(responseBody)
		
		if content and #content > 0 then
			table.insert(self.history, {role = "user", content = prompt})
			table.insert(self.history, {role = "assistant", content = content})
			callback(true, content)
		else
			callback(false, "Empty response from API")
		end
	end)
end

function AIBrain:executeCode(code, callback)
	-- Execute Luau code in the Roblox environment
	local success, result = pcall(function()
		local fn = API.loadstring(code)
		if fn then
			return fn()
		end
		return "No loadstring available"
	end)
	
	callback(success, result)
end

function AIBrain:clearHistory()
	self.history = {}
end

--------------------------------------------------------------------
-- SKILLS SYSTEM
--------------------------------------------------------------------
local Skills = {}

-- Explorer Skill - Navigate DataModel
Skills.Explorer = {}
function Skills.Explorer.new()
	local self = {}
	self.name = "Explorer"
	self.description = "Navigate and inspect the Roblox DataModel"
	
	function self:explore(path, depth)
		depth = depth or 0
		if depth > 3 then return "..." end
		
		local obj = path and game:FindFirstChild(path) or game
		if not obj then return "Not found: " .. tostring(path) end
		
		local result = string.rep("  ", depth) .. obj.ClassName .. " [" .. obj.Name .. "]\n"
		for _, child in ipairs(obj:GetChildren()) do
			result = result .. self:explore(obj:GetFullName() .. "." .. child.Name, depth + 1)
		end
		return result
	end
	
	function self:search(query)
		local results = {}
		for _, obj in ipairs(game:GetDescendants()) do
			if obj.Name:lower():find(query:lower()) or obj.ClassName:lower():find(query:lower()) then
				table.insert(results, obj:GetFullName() .. " [" .. obj.ClassName .. "]")
			end
		end
		return table.concat(results, "\n")
	end
	
	function self:getProperties(instancePath)
		local obj = game:FindFirstChild(instancePath)
		if not obj then return "Instance not found" end
		
		local props = {}
		for _, prop in ipairs(obj:GetProperties()) do
			local success, value = pcall(function() return obj[prop] end)
			if success then
				table.insert(props, prop .. " = " .. tostring(value))
			end
		end
		return table.concat(props, "\n")
	end
	
	return self
end

-- Executor Skill - Run arbitrary code
Skills.Executor = {}
function Skills.Executor.new()
	local self = {}
	self.name = "Executor"
	self.description = "Execute Luau code with sandbox options"
	
	function self:execute(code, env)
		env = env or {}
		local sandbox = setmetatable({
			game = game,
			workspace = workspace,
			Players = game:GetService("Players"),
			LocalPlayer = game:GetService("Players").LocalPlayer,
			print = print,
			warn = warn,
			error = error,
			pairs = pairs,
			ipairs = ipairs,
			next = next,
			type = type,
			tostring = tostring,
			tonumber = tonumber,
			math = math,
			string = string,
			table = table,
			os = {clock = os.clock, time = os.time, date = os.date},
			task = task,
			Vector3 = Vector3,
			CFrame = CFrame,
			Color3 = Color3,
			UDim2 = UDim2,
			UDim = UDim,
			Enum = Enum,
			Instance = Instance,
			ColorSequence = ColorSequence,
			NumberSequence = NumberSequence,
			Rect = Rect,
			Ray = Ray,
			Region3 = Region3,
			BrickColor = BrickColor,
			NumberRange = NumberRange,
			PhysicalProperties = PhysicalProperties,
			RaycastParams = RaycastParams,
			OverlapParams = OverlapParams,
			PathfindingService = game:GetService("PathfindingService"),
			TweenService = game:GetService("TweenService"),
			Debris = game:GetService("Debris"),
			RunService = game:GetService("RunService"),
			UserInputService = game:GetService("UserInputService"),
			HttpService = game:GetService("HttpService"),
			CollectionService = game:GetService("CollectionService"),
		}, {__index = _G})
		
		for k, v in pairs(env) do
			sandbox[k] = v
		end
		
		local fn, err = loadstring(code)
		if not fn then return false, "Compile error: " .. err end
		
		setfenv(fn, sandbox)
		local success, result = pcall(fn)
		return success, result
	end
	
	return self
end

-- UIBuilder Skill - Create GUIs
Skills.UIBuilder = {}
function Skills.UIBuilder.new()
	local self = {}
	self.name = "UIBuilder"
	self.description = "Create and manipulate GUI elements"
	self.createdGuis = {}
	
	function self:createScreenGui(name, parent)
		local sg = Instance.new("ScreenGui")
		sg.Name = name or "GhostCodeGui_" .. #self.createdGuis + 1
		sg.ResetOnSpawn = false
		sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
		sg.Parent = parent or game:GetService("Players").LocalPlayer.PlayerGui
		table.insert(self.createdGuis, sg)
		return sg
	end
	
	function self:createFrame(props)
		local frame = Instance.new("Frame")
		for k, v in pairs(props) do
			if k ~= "Parent" then frame[k] = v end
		end
		if props.Parent then frame.Parent = props.Parent end
		return frame
	end
	
	function self:createButton(props)
		local btn = Instance.new("TextButton")
		for k, v in pairs(props) do
			if k ~= "Parent" then btn[k] = v end
		end
		if props.Parent then btn.Parent = props.Parent end
		return btn
	end
	
	function self:createLabel(props)
		local lbl = Instance.new("TextLabel")
		for k, v in pairs(props) do
			if k ~= "Parent" then lbl[k] = v end
		end
		if props.Parent then lbl.Parent = props.Parent end
		return lbl
	end
	
	function self:createInput(props)
		local inp = Instance.new("TextBox")
		for k, v in pairs(props) do
			if k ~= "Parent" then inp[k] = v end
		end
		if props.Parent then inp.Parent = props.Parent end
		return inp
	end
	
	function self:destroyGui(name)
		for i, gui in ipairs(self.createdGuis) do
			if gui.Name == name then
				gui:Destroy()
				table.remove(self.createdGuis, i)
				return true
			end
		end
		return false
	end
	
	function self:destroyAll()
		for _, gui in ipairs(self.createdGuis) do
			gui:Destroy()
		end
		self.createdGuis = {}
	end
	
	return self
end

-- RemoteSpy Skill
Skills.RemoteSpy = {}
function Skills.RemoteSpy.new()
	local self = {}
	self.name = "RemoteSpy"
	self.description = "Monitor and intercept RemoteEvents/Functions"
	self.logs = {}
	self.hooks = {}
	
	function self:start()
		self.logs = {}
		-- Hook RemoteEvent.FireServer
		local oldFireServer = Instance.new("RemoteEvent").FireServer
		-- Note: Actual hooking requires exploit-level access
		return "RemoteSpy started (requires exploit hooks for full functionality)"
	end
	
	function self:stop()
		self.hooks = {}
		return "RemoteSpy stopped"
	end
	
	function self:getLogs()
		return self.logs
	end
	
	return self
end

-- VulnScanner Skill
Skills.VulnScanner = {}
function Skills.VulnScanner.new()
	local self = {}
	self.name = "VulnScanner"
	self.description = "Scan for security vulnerabilities"
	
	function self:scanRemotes()
		local results = {}
		for _, obj in ipairs(game:GetDescendants()) do
			if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
				local info = {
					path = obj:GetFullName(),
					type = obj.ClassName,
					parent = obj.Parent.ClassName,
					unprotected = true -- Would need server-side analysis
				}
				table.insert(results, info)
			end
		end
		return results
	end
	
	function self:scanDataStores()
		-- DataStore scanning requires server context
		return {"DataStore scan requires server-side execution"}
	end
	
	function self:fullScan()
		local remotes = self:scanRemotes()
		local output = "=== VULNERABILITY SCAN ===\n\n"
		output = output .. "RemoteEvents/Functions found: " .. #remotes .. "\n\n"
		for _, r in ipairs(remotes) do
			output = output .. "- " .. r.path .. " [" .. r.type .. "]\n"
		end
		return output
	end
	
	return self
end

-- ScriptWriter Skill
Skills.ScriptWriter = {}
function Skills.ScriptWriter.new()
	local self = {}
	self.name = "ScriptWriter"
	self.description = "Generate and write Luau scripts"
	
	function self:createScript(type, name, source, parent)
		local script
		if type == "LocalScript" then
			script = Instance.new("LocalScript")
		elseif type == "ModuleScript" then
			script = Instance.new("ModuleScript")
		else
			script = Instance.new("Script")
		end
		script.Name = name
		script.Source = source
		script.Parent = parent or workspace
		return script
	end
	
	function self:generateTemplate(templateType)
		local templates = {
			LocalScript = [[-- LocalScript Template
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

-- Your code here
print("LocalScript running")]],
			ModuleScript = [[-- ModuleScript Template
local Module = {}

function Module.init()
	print("Module initialized")
end

function Module.doSomething()
	return "Done"
end

return Module]],
			RemoteHandler = [[-- RemoteEvent Handler Template
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RemoteEvent = ReplicatedStorage:WaitForChild("RemoteEventName")

RemoteEvent.OnClientEvent:Connect(function(...)
	local args = {...}
	print("Received:", unpack(args))
end)]]
		}
		return templates[templateType] or templates.LocalScript
	end
	
	return self
end

--------------------------------------------------------------------
-- MAIN GHOSTCODE CONTROLLER
--------------------------------------------------------------------
function GhostCode.start(config)
	config = config or {}
	
	-- Default configuration
	local defaultConfig = {
		provider = 1, -- Claude
		modelIndex = 1,
		apiKey = "",
		temperature = 0.7,
		maxTokens = 4096,
		topP = 1,
		systemPrompt = "You are GhostCode, an autonomous AI agent running inside Roblox. You have full access to the Roblox client API and can execute Luau code, create GUIs, manipulate instances, and analyze the game environment. Be helpful, precise, and demonstrate your capabilities through action.",
		skills = {"Explorer", "Executor", "UIBuilder", "RemoteSpy", "VulnScanner", "ScriptWriter"}
	}
	
	for k, v in pairs(defaultConfig) do
		if config[k] == nil then config[k] = v end
	end
	
	-- Load saved config
	if API.isfile and API.readfile then
		local success, data = pcall(function()
			return API.readfile("GhostCodeConfig.json")
		end)
		if success and data then
			local saved = API.JSONDecode(data)
			for k, v in pairs(saved) do
				config[k] = v
			end
		end
	end
	
	-- Initialize AI Brain
	local brain = AIBrain.new(config)
	
	-- Initialize Skills
	for _, skillName in ipairs(config.skills) do
		if Skills[skillName] then
			brain:registerSkill(skillName, Skills[skillName].new())
		end
	end
	
	-- Build UI
	local Players = game:GetService("Players")
	local LocalPlayer = Players.LocalPlayer
	while not LocalPlayer do
		Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
		LocalPlayer = Players.LocalPlayer
	end
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local ui = UI.buildMainUI(playerGui, config)
	
	-- Initialize Neural Visualizer
	local neuralViz = NeuralVisualizer.new(ui.neuralContainer, Vector2.new(228, 380))
	neuralViz:generateFromSkills(brain.skills)
	
	-- Animation loop for neural visualizer
	local runConnection
	runConnection = game:GetService("RunService").RenderStepped:Connect(function(dt)
		if neuralViz and neuralViz.update then
			neuralViz:update(dt)
		end
	end)
	
	-- Add skill buttons to sidebar
	for skillName, skill in pairs(brain.skills) do
		local btn = Instance.new("TextButton")
		btn.Name = skillName .. "Button"
		btn.Size = UDim2.new(1, -24, 0, 44)
		btn.BackgroundColor3 = COLORS.surface
		btn.BackgroundTransparency = 0.5
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.ZIndex = 7
		btn.Parent = ui.sidebarContent
		
		local btnCorner = UI.createCorner(10)
		btnCorner.Parent = btn
		
		local btnStroke = UI.createStroke(COLORS.border, 0.5)
		btnStroke.Parent = btn
		
		local skillIcon = Instance.new("ImageLabel")
		skillIcon.Size = UDim2.new(0, 20, 0, 20)
		skillIcon.Position = UDim2.new(0, 16, 0.5, -10)
		skillIcon.BackgroundTransparency = 1
		skillIcon.Image = "rbxassetid://3926305904"
		skillIcon.ImageRectOffset = Vector2.new(44, 4)
		skillIcon.ImageRectSize = Vector2.new(24, 24)
		skillIcon.ImageColor3 = COLORS.textSecondary
		skillIcon.ZIndex = 8
		skillIcon.Parent = btn
		
		local skillLabel = Instance.new("TextLabel")
		skillLabel.Size = UDim2.new(1, -56, 1, 0)
		skillLabel.Position = UDim2.new(0, 44, 0, 0)
		skillLabel.BackgroundTransparency = 1
		skillLabel.Text = skillName
		skillLabel.TextColor3 = COLORS.text
		skillLabel.TextSize = 13
		skillLabel.Font = Enum.Font.GothamMedium
		skillLabel.TextXAlignment = Enum.TextXAlignment.Left
		skillLabel.ZIndex = 8
		skillLabel.Parent = btn
		
		local skillDesc = Instance.new("TextLabel")
		skillDesc.Size = UDim2.new(1, -56, 0, 16)
		skillDesc.Position = UDim2.new(0, 44, 0, 20)
		skillDesc.BackgroundTransparency = 1
		skillDesc.Text = skill.description or ""
		skillDesc.TextColor3 = COLORS.textMuted
		skillDesc.TextSize = 9
		skillDesc.Font = Enum.Font.GothamMedium
		skillDesc.TextXAlignment = Enum.TextXAlignment.Left
		skillDesc.ZIndex = 8
		skillDesc.Parent = btn
		
		UI.addHoverEffect(btn, COLORS.surfaceHover, COLORS.surface)
		
		btn.MouseButton1Click:Connect(function()
			UI.addMessage(ui.messagesArea, "system", "Skill selected: " .. skillName .. "\n" .. (skill.description or ""), os.date("%H:%M:%S"))
			-- Highlight corresponding neuron
			if neuralViz.neurons["skill_" .. skillName] then
				neuralViz:triggerPulse("skill_" .. skillName)
				neuralViz:setActivation("skill_" .. skillName, 1)
			end
		end)
	end
	
	-- Settings panel toggle
	ui.settingsBtn.MouseButton1Click:Connect(function()
		ui.settingsPanel.Visible = not ui.settingsPanel.Visible
		if ui.settingsPanel.Visible then
			ui.settingsPanel.Position = UDim2.new(1, 0, 0, 0)
			UI.tween(ui.settingsPanel, {Position = UDim2.new(0, 0, 0, 0)}, TWEEN_INFO.normal)
		else
			UI.tween(ui.settingsPanel, {Position = UDim2.new(1, 0, 0, 0)}, TWEEN_INFO.normal)
		end
	end)
	
	-- Close button
	ui.closeBtn.MouseButton1Click:Connect(function()
		runConnection:Disconnect()
		neuralViz:destroy()
		ui.screenGui:Destroy()
	end)
	
	-- Send message handler
	local function sendMessage()
		local text = ui.inputBox.Text
		if not text or #text == 0 then return end
		
		ui.inputBox.Text = ""
		
		-- Add user message
		UI.addMessage(ui.messagesArea, "user", text, os.date("%H:%M:%S"))
		
		-- Scroll to bottom
		ui.messagesArea.CanvasPosition = Vector2.new(0, ui.messagesArea.AbsoluteCanvasSize.Y)
		
		-- Update status
		ui.statusText.Text = "THINKING..."
		ui.statusText.TextColor3 = COLORS.warning
		ui.statusDot.BackgroundColor3 = COLORS.warning
		
		-- Trigger neural activity
		for _, neuron in pairs(neuralViz.neurons) do
			if neuron.type == "input" then
				neuralViz:setActivation(neuron.id, 1)
				neuralViz:triggerPulse(neuron.id)
			end
		end
		
		-- Send to AI
		brain:sendRequest(text, function(success, response)
			if success then
				UI.addMessage(ui.messagesArea, "assistant", response, os.date("%H:%M:%S"))
				ui.statusText.Text = "READY"
				ui.statusText.TextColor3 = COLORS.success
				ui.statusDot.BackgroundColor3 = COLORS.success
				
				-- Trigger output neurons
				for _, neuron in pairs(neuralViz.neurons) do
					if neuron.type == "skill" or neuron.type == "output" then
						neuralViz:setActivation(neuron.id, 0.8)
						neuralViz:triggerPulse(neuron.id)
					end
				end
			else
				UI.addMessage(ui.messagesArea, "assistant", "Error: " .. response, os.date("%H:%M:%S"))
				ui.statusText.Text = "ERROR"
				ui.statusText.TextColor3 = COLORS.error
				ui.statusDot.BackgroundColor3 = COLORS.error
			end
			
			ui.messagesArea.CanvasPosition = Vector2.new(0, ui.messagesArea.AbsoluteCanvasSize.Y)
		end)
	end
	
	ui.sendBtn.MouseButton1Click:Connect(sendMessage)
	
	ui.inputBox.FocusLost:Connect(function(enterPressed, inputObject)
		if enterPressed and (inputObject.KeyCode == Enum.KeyCode.Return or inputObject.KeyCode == Enum.KeyCode.KeypadEnter) then
			if game:GetService("UserInputService"):IsKeyDown(Enum.KeyCode.LeftControl) or game:GetService("UserInputService"):IsKeyDown(Enum.KeyCode.RightControl) then
				sendMessage()
			end
		end
	end)
	
	-- Auto-focus input
	ui.inputBox:CaptureFocus()
	
	-- Welcome message
	UI.addMessage(ui.messagesArea, "assistant", "👻 GhostCode v" .. GhostCode.VERSION .. " initialized.\n\nAvailable skills: " .. table.concat(config.skills, ", ") .. "\n\nProvider: " .. (PROVIDERS[getProviderKey(config.provider)] and PROVIDERS[getProviderKey(config.provider)].name or "Unknown") .. "\nModel: " .. brain:getModel() .. "\n\nType a message or use the skills sidebar to interact with the Roblox environment.", os.date("%H:%M:%S"))
	
	-- Save config function
	local function saveConfig()
		if API.writefile then
			local data = API.JSONEncode(config)
			pcall(function() API.writefile("GhostCodeConfig.json", data) end)
		end
	end
	
	-- Return controller
	return {
		brain = brain,
		ui = ui,
		neuralViz = neuralViz,
		config = config,
		saveConfig = saveConfig,
		destroy = function()
			runConnection:Disconnect()
			neuralViz:destroy()
			ui.screenGui:Destroy()
		end
	}
end

function getProviderKey(index)
	local keys = {}
	for k, _ in pairs(PROVIDERS) do table.insert(keys, k) end
	table.sort(keys)
	return keys[index]
end

--------------------------------------------------------------------
-- LOADSTRING ENTRY POINT
--------------------------------------------------------------------
local function loadGhostCode(options)
	options = options or {}
	return GhostCode.start(options)
end

-- Export for loadstring
_G.GhostCode = GhostCode
_G.loadGhostCode = loadGhostCode

-- Auto-start when executed via loadstring
task.defer(function()
	local success, err = pcall(function()
		GhostCode.start()
	end)
	if not success then
		warn("[GhostCode] Auto-start failed: " .. tostring(err))
		-- Fallback: expose start function globally
		_G.GhostCodeStart = GhostCode.start
	end
end)

return GhostCode