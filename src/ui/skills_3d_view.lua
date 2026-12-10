local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")

local M = {}

function M.create(parent, theme, skillsMod, onUseSkill)
	local C = theme.COLORS
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local padS = theme.padS
	local textSize = theme.textSize

	padS(parent, 6, 8, 12, 12)

	local topBar = new("Frame", {
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
	}, parent)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, topBar)

	local autoSpin = true
	local activeCategory = nil
	local selectedSkill = skillsMod.getById("ai_brain") or skillsMod.getAll()[1]
	local yaw, pitch, zoom = 0.4, 0.28, 1.0

	local function smallBtn(txt, w)
		local b = new("TextButton", {
			Size = UDim2.new(0, w or 54, 1, 0),
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = txt,
			TextColor3 = C.WHITE,
			AutoButtonColor = false,
		}, topBar)
		round(b, UDim.new(0, 6))
		stroke(b, C.GRAY)
		textSize(b, 10)
		return b
	end

	local spinBtn = smallBtn("Orbit: ON", 68)
	local zoomInBtn = smallBtn("+", 28)
	local zoomOutBtn = smallBtn("-", 28)
	local resetBtn = smallBtn("Reset", 48)
	local countLbl = new("TextLabel", {
		Size = UDim2.new(0, 120, 1, 0),
		BackgroundTransparency = 1,
		Font = theme.FONT,
		Text = tostring(#skillsMod.getAll()) .. " skills · 3D",
		TextColor3 = C.SOFT,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, topBar)
	textSize(countLbl, 10)

	local catBar = new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 30),
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.X,
	}, parent)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 5),
	}, catBar)

	local catButtons = {}
	local function addCatChip(id, label, color)
		local b = new("TextButton", {
			Size = UDim2.new(0, 0, 1, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = label,
			TextColor3 = color or C.WHITE,
			AutoButtonColor = false,
		}, catBar)
		round(b, UDim.new(0, 6))
		stroke(b, Color3.fromRGB(45, 45, 45))
		padS(b, 0, 0, 8, 8)
		textSize(b, 9)
		catButtons[#catButtons + 1] = { id = id, btn = b, color = color }
		b.MouseButton1Click:Connect(function()
			activeCategory = id
			for _, item in ipairs(catButtons) do
				local on = (item.id == activeCategory)
				item.btn.BackgroundColor3 = on and C.WHITE or C.PANEL
				item.btn.TextColor3 = on and C.BLACK or (item.color or C.WHITE)
			end
		end)
	end

	addCatChip(nil, "All", C.WHITE)
	for _, c in ipairs(skillsMod.getCategories()) do
		addCatChip(c.id, c.label, c.color)
	end

	local canvas = new("Frame", {
		Position = UDim2.fromOffset(0, 58),
		Size = UDim2.new(1, 0, 1, -148),
		BackgroundColor3 = Color3.fromRGB(8, 10, 14),
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, parent)
	round(canvas, UDim.new(0, 10))
	stroke(canvas, Color3.fromRGB(42, 46, 58))

	local hintLbl = new("TextLabel", {
		Position = UDim2.fromOffset(8, 4),
		Size = UDim2.new(1, -16, 0, 14),
		BackgroundTransparency = 1,
		Font = theme.FONT,
		Text = "Drag to rotate 3D mind map · Click any node",
		TextColor3 = C.SOFT,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 300,
	}, canvas)
	textSize(hintLbl, 9)

	local infoBox = new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, 0),
		Size = UDim2.new(1, 0, 0, 84),
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
	}, parent)
	round(infoBox, UDim.new(0, 10))
	stroke(infoBox, Color3.fromRGB(48, 48, 48))
	padS(infoBox, 7, 7, 10, 10)

	local infoTitle = new("TextLabel", {
		Size = UDim2.new(1, -86, 0, 16),
		BackgroundTransparency = 1,
		Font = theme.FONT_BOLD,
		Text = "",
		TextColor3 = C.WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, infoBox)
	textSize(infoTitle, 12)

	local infoPath = new("TextLabel", {
		Position = UDim2.fromOffset(0, 17),
		Size = UDim2.new(1, -86, 0, 13),
		BackgroundTransparency = 1,
		Font = theme.FONT_CODE,
		Text = "",
		TextColor3 = C.SUBWAY_CYAN,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, infoBox)
	textSize(infoPath, 9)

	local infoDesc = new("TextLabel", {
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, -86, 0, 38),
		BackgroundTransparency = 1,
		Font = theme.FONT,
		Text = "",
		TextColor3 = C.SOFT,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
	}, infoBox)
	textSize(infoDesc, 10)

	local askBtn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(78, 30),
		BackgroundColor3 = C.WHITE,
		BorderSizePixel = 0,
		Font = theme.FONT_BOLD,
		Text = "Use Skill",
		TextColor3 = C.BLACK,
		AutoButtonColor = false,
	}, infoBox)
	round(askBtn, UDim.new(0, 8))
	textSize(askBtn, 10)

	local function refreshInspector()
		if not selectedSkill then
			return
		end
		infoTitle.Text = selectedSkill.name .. "  [" .. string.upper(selectedSkill.category) .. "]"
		infoTitle.TextColor3 = selectedSkill.color
		infoPath.Text = selectedSkill.file
		infoDesc.Text = selectedSkill.summary
	end
	refreshInspector()

	askBtn.MouseButton1Click:Connect(function()
		if selectedSkill and onUseSkill then
			onUseSkill(selectedSkill)
		end
	end)

	local skills = skillsMod.getAll()
	local edgePairs = {}
	local seenEdge = {}
	for _, s in ipairs(skills) do
		for _, targetId in ipairs(s.links or {}) do
			local target = skillsMod.getById(targetId)
			if target then
				local a, b = s.id, target.id
				if a > b then
					a, b = b, a
				end
				local key = a .. "|" .. b
				if not seenEdge[key] then
					seenEdge[key] = true
					local line = new("Frame", {
						AnchorPoint = Vector2.new(0.5, 0.5),
						BackgroundColor3 = Color3.fromRGB(70, 80, 100),
						BorderSizePixel = 0,
						ZIndex = 2,
					}, canvas)
					edgePairs[#edgePairs + 1] = { a = s, b = target, frame = line }
				end
			end
		end
	end

	local nodeWidgets = {}
	for _, s in ipairs(skills) do
		local holder = new("TextButton", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(12, 12),
			BackgroundColor3 = s.color,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 10,
		}, canvas)
		round(holder, UDim.new(1, 0))
		local st = stroke(holder, C.BLACK, 1.5)

		local lbl = new("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, 2),
			Size = UDim2.fromOffset(96, 14),
			BackgroundTransparency = 1,
			Font = theme.FONT_BOLD,
			Text = s.name,
			TextColor3 = C.WHITE,
			TextSize = 9,
			ZIndex = 11,
		}, holder)

		holder.MouseButton1Click:Connect(function()
			selectedSkill = s
			refreshInspector()
		end)

		nodeWidgets[s.id] = {
			skill = s,
			btn = holder,
			stroke = st,
			lbl = lbl,
			sx = 0,
			sy = 0,
			scale = 1,
			depth = 0,
			visible = true,
		}
	end

	local dragOrbit = false
	local lastMouse = Vector2.new(0, 0)

	canvas.InputBegan:Connect(function(i)
		if theme.isPress(i) then
			dragOrbit = true
			lastMouse = Vector2.new(i.Position.X, i.Position.Y)
		end
	end)

	UIS.InputChanged:Connect(function(i)
		if not dragOrbit then
			return
		end
		if i.UserInputType == Enum.UserInputType.MouseMovement
			or i.UserInputType == Enum.UserInputType.Touch then
			local cur = Vector2.new(i.Position.X, i.Position.Y)
			local delta = cur - lastMouse
			lastMouse = cur
			yaw += delta.X * 0.012
			pitch = math.clamp(pitch + delta.Y * 0.012, -1.35, 1.35)
		end
	end)

	UIS.InputEnded:Connect(function(i)
		if theme.isPress(i) then
			dragOrbit = false
		end
	end)

	spinBtn.MouseButton1Click:Connect(function()
		autoSpin = not autoSpin
		spinBtn.Text = autoSpin and "Orbit: ON" or "Orbit: OFF"
	end)
	zoomInBtn.MouseButton1Click:Connect(function()
		zoom = math.clamp(zoom + 0.15, 0.55, 2.0)
	end)
	zoomOutBtn.MouseButton1Click:Connect(function()
		zoom = math.clamp(zoom - 0.15, 0.55, 2.0)
	end)
	resetBtn.MouseButton1Click:Connect(function()
		yaw, pitch, zoom = 0.4, 0.28, 1.0
	end)

	RunService.RenderStepped:Connect(function(dt)
		if not parent.Parent or not parent.Visible then
			return
		end
		if autoSpin and not dragOrbit then
			yaw += dt * 0.28
		end

		local w = canvas.AbsoluteSize.X
		local h = canvas.AbsoluteSize.Y
		if w <= 10 or h <= 10 then
			return
		end

		local cosY, sinY = math.cos(yaw), math.sin(yaw)
		local cosP, sinP = math.cos(pitch), math.sin(pitch)
		local focal = math.min(w, h) * 0.55 * zoom

		for _, s in ipairs(skills) do
			local p = s.pos
			local x1 = p.X * cosY - p.Z * sinY
			local z1 = p.X * sinY + p.Z * cosY
			local y2 = p.Y * cosP - z1 * sinP
			local z2 = p.Y * sinP + z1 * cosP

			local camZ = z2 + 4.0
			local persp = focal / math.max(camZ, 0.8)
			local sx = w * 0.5 + x1 * persp
			local sy = h * 0.5 - y2 * persp
			local depthScale = math.clamp(3.6 / math.max(camZ, 1.0), 0.5, 1.45)

			local nw = nodeWidgets[s.id]
			local matchesCat = (activeCategory == nil) or (s.category == activeCategory)
			local isSel = selectedSkill and (selectedSkill.id == s.id)
			nw.sx, nw.sy, nw.scale, nw.depth, nw.visible = sx, sy, depthScale, camZ, matchesCat

			local dotSize = (isSel and 16 or 11) * depthScale
			nw.btn.Position = UDim2.fromOffset(sx, sy)
			nw.btn.Size = UDim2.fromOffset(dotSize, dotSize)
			local zi = math.clamp(math.floor(150 - camZ * 20), 10, 220)
			nw.btn.ZIndex = isSel and 250 or zi
			nw.lbl.ZIndex = nw.btn.ZIndex + 1

			local alpha = matchesCat and math.clamp(1 - (camZ - 2.0) * 0.14, 0.25, 1) or 0.14
			nw.btn.BackgroundTransparency = 1 - alpha
			nw.lbl.TextTransparency = isSel and 0 or (matchesCat and math.clamp(1 - alpha, 0, 0.65) or 0.85)
			nw.lbl.TextSize = math.clamp(math.floor(9 * depthScale), 7, 13)
			nw.stroke.Color = isSel and C.WHITE or C.BLACK
		end

		for _, e in ipairs(edgePairs) do
			local na = nodeWidgets[e.a.id]
			local nb = nodeWidgets[e.b.id]
			local dx = nb.sx - na.sx
			local dy = nb.sy - na.sy
			local len = math.sqrt(dx * dx + dy * dy)
			local isRelated = selectedSkill and (e.a.id == selectedSkill.id or e.b.id == selectedSkill.id)
			local show = (na.visible or nb.visible) and len > 2
			e.frame.Visible = show
			if show then
				e.frame.Position = UDim2.fromOffset((na.sx + nb.sx) * 0.5, (na.sy + nb.sy) * 0.5)
				e.frame.Size = UDim2.fromOffset(len, isRelated and 2 or 1)
				e.frame.Rotation = math.deg(math.atan2(dy, dx))
				e.frame.BackgroundColor3 = isRelated and selectedSkill.color or Color3.fromRGB(58, 66, 86)
				e.frame.BackgroundTransparency = isRelated and 0.15 or 0.65
			end
		end
	end)
end

return M
