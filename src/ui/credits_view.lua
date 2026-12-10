local RunService = game:GetService("RunService")

local M = {}

function M.create(parent, theme)
	local C = theme.COLORS
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local padS = theme.padS
	local textSize = theme.textSize

	padS(parent, 12, 12, 14, 14)

	local container = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(10, 11, 16),
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, parent)
	round(container, UDim.new(0, 12))
	stroke(container, Color3.fromRGB(55, 58, 72))
	padS(container, 14, 14, 14, 14)

	local bgGrad = new("UIGradient", {
		Rotation = 135,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(16, 18, 28)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(8, 9, 13)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(22, 20, 12)),
		}),
	}, container)

	local stripeTop = new("Frame", {
		Size = UDim2.new(1, 0, 0, 4),
		BackgroundColor3 = C.WHITE,
		BorderSizePixel = 0,
	}, container)
	round(stripeTop, UDim.new(1, 0))
	new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, C.SUBWAY_YELLOW),
			ColorSequenceKeypoint.new(0.5, C.GOTHAM_GOLD),
			ColorSequenceKeypoint.new(1, C.SUBWAY_CYAN),
		}),
	}, stripeTop)

	local badge = new("TextLabel", {
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		Font = theme.FONT_BOLD,
		Text = "GOTHAM · SUBWAY EDITION",
		TextColor3 = C.SOFT,
		TextXAlignment = Enum.TextXAlignment.Center,
	}, container)
	textSize(badge, 10)

	local heroCard = new("Frame", {
		Position = UDim2.fromOffset(0, 44),
		Size = UDim2.new(1, 0, 0, 96),
		BackgroundColor3 = Color3.fromRGB(14, 15, 22),
		BorderSizePixel = 0,
	}, container)
	round(heroCard, UDim.new(0, 12))
	local heroStroke = stroke(heroCard, C.GOTHAM_GOLD, 1.5)
	new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, C.GOTHAM_GOLD),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(60, 68, 92)),
			ColorSequenceKeypoint.new(1, C.SUBWAY_CYAN),
		}),
	}, heroStroke)

	local creditLabel = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -20, 1, -12),
		BackgroundTransparency = 1,
		Font = theme.FONT_PIXEL,
		Text = "made by ninjateam/moondevluz",
		TextColor3 = C.WHITE,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	}, heroCard)
	textSize(creditLabel, 20)

	local textGrad = new("UIGradient", {
		Rotation = 15,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, C.SUBWAY_YELLOW),
			ColorSequenceKeypoint.new(0.32, C.GOTHAM_GOLD),
			ColorSequenceKeypoint.new(0.65, C.WHITE),
			ColorSequenceKeypoint.new(1, C.SUBWAY_CYAN),
		}),
	}, creditLabel)

	local shadowStroke = new("UIStroke", {
		Color = Color3.fromRGB(12, 14, 20),
		Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
	}, creditLabel)
	shadowStroke.Transparency = 0.15

	local section = new("Frame", {
		Position = UDim2.fromOffset(0, 156),
		Size = UDim2.new(1, 0, 1, -162),
		BackgroundColor3 = Color3.fromRGB(14, 14, 18),
		BorderSizePixel = 0,
	}, container)
	round(section, UDim.new(0, 10))
	stroke(section, Color3.fromRGB(45, 48, 60))
	padS(section, 10, 10, 12, 12)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, section)

	local function addLine(order, txt, col, bold)
		local l = new("TextLabel", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = bold and theme.FONT_BOLD or theme.FONT,
			Text = txt,
			TextColor3 = col or C.WHITE,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, section)
		textSize(l, bold and 12 or 11)
	end

	addLine(1, "Core Team & Contributors", C.GOTHAM_GOLD, true)
	addLine(2, "ninjateam / moondevluz  —  Design, AI Architecture & Modules", C.WHITE, false)
	addLine(3, "moonfederal  —  GhostCode Core & Agent Framework", C.SOFT, false)
	addLine(4, "moonskzkey  —  Core Contributor", C.SOFT, false)
	addLine(5, "BahServerSide  —  LuauNet Neural Engine & Wikipedia API", C.SOFT, false)
	addLine(6, "33 Skills · 3D Mind Map · Multi-Provider AI · Web Search", C.SUBWAY_CYAN, false)

	local phase = 0
	RunService.RenderStepped:Connect(function(dt)
		if not parent.Parent or not parent.Visible then
			return
		end
		phase += dt * 1.4
		local offsetX = math.sin(phase) * 0.45
		textGrad.Offset = Vector2.new(offsetX, 0)
		bgGrad.Rotation = 135 + math.sin(phase * 0.5) * 18
	end)
end

return M
