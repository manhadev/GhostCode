local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")

local M = {}

function M.create(theme)
	local C = theme.COLORS
	local BASE = theme.BASE
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local bind = theme.bind
	local padS = theme.padS

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("GhostCode")
	if existing then
		existing:Destroy()
	end

	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)

	local function viewportSize()
		local c = workspace.CurrentCamera
		return (c and c.ViewportSize) or Vector2.new(1280, 720)
	end

	local function mobileLayout()
		local v = viewportSize()
		return v.X < 820 or (v.Y > v.X and v.X < 980)
	end

	local MIN_W, MIN_H = 300, 340
	local MAX_W, MAX_H = vp.X - 20, vp.Y - 20

	local gui = new("ScreenGui", {
		Name = "GhostCode",
		ResetOnSpawn = false,
		DisplayOrder = 50,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = true,
	}, playerGui)

	local win = new("Frame", {
		Size = UDim2.fromOffset(BASE.W, BASE.H),
		Position = UDim2.new(0.5, -BASE.W / 2, 0.5, -BASE.H / 2),
		BackgroundColor3 = C.BLACK,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, gui)
	round(win, UDim.new(0, 14))
	stroke(win, C.GRAY)

	local header = new("Frame", { BackgroundTransparency = 1 }, win)
	bind(header, function(s)
		header.Size = UDim2.new(1, 0, 0, BASE.HEADER * s)
	end)

	local logo = theme.makeImage({ Name = "Logo" }, header)
	bind(logo, function(s)
		logo.Size = UDim2.fromOffset(BASE.LOGO * s, BASE.LOGO * s)
		logo.Position = UDim2.fromOffset(12 * s, (BASE.HEADER - BASE.LOGO) / 2 * s)
	end)

	local title = new("TextLabel", {
		BackgroundTransparency = 1,
		Font = theme.FONT_PIXEL,
		Text = "GhostCode",
		TextColor3 = C.WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, header)
	bind(title, function(s)
		local x = (12 + BASE.LOGO + 10) * s
		title.Position = UDim2.fromOffset(x, 0)
		title.Size = UDim2.new(1, -(x + 70 * s), 1, 0)
		title.TextSize = BASE.TITLE * s
	end)

	local function headerBtn(text, idx)
		local b = new("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5),
			BackgroundColor3 = C.HOVER,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = text,
			TextColor3 = C.WHITE,
			AutoButtonColor = false,
		}, header)
		round(b, UDim.new(0, 8))
		bind(b, function(s)
			b.Size = UDim2.fromOffset(28 * s, 28 * s)
			b.Position = UDim2.new(1, -(8 + (idx - 1) * 32) * s, 0.5, 0)
			b.TextSize = 18 * s
		end)
		b.MouseEnter:Connect(function()
			b.BackgroundTransparency = 0
		end)
		b.MouseLeave:Connect(function()
			b.BackgroundTransparency = 1
		end)
		return b
	end

	local btnClose = headerBtn("×", 1)
	local btnMin = headerBtn("–", 2)

	local body = new("Frame", { BackgroundTransparency = 1 }, win)
	bind(body, function(s)
		body.Position = UDim2.fromOffset(0, BASE.HEADER * s)
		body.Size = UDim2.new(1, 0, 1, -BASE.HEADER * s)
	end)

	local chip = new("TextButton", {
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
		Font = theme.FONT,
		Text = "Model & API",
		TextColor3 = C.WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
		AutoButtonColor = false,
	}, body)
	round(chip, UDim.new(0, 8))
	stroke(chip, Color3.fromRGB(40, 40, 40))
	bind(chip, function(s)
		chip.Position = UDim2.fromOffset(BASE.PAD * s, 2 * s)
		chip.Size = UDim2.new(1, -2 * BASE.PAD * s, 0, (BASE.CHIP - 4) * s)
		chip.TextSize = 11 * s
	end)
	padS(chip, 0, 0, 10, 10)

	local tabBar = new("Frame", { BackgroundTransparency = 1 }, body)
	bind(tabBar, function(s)
		tabBar.Position = UDim2.fromOffset(BASE.PAD * s, (BASE.CHIP + 2) * s)
		tabBar.Size = UDim2.new(1, -2 * BASE.PAD * s, 0, BASE.TABS * s)
	end)
	local tabLayout = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, tabBar)
	bind(tabLayout, function(s)
		tabLayout.Padding = UDim.new(0, 5 * s)
	end)

	local contentHost = new("Frame", { BackgroundTransparency = 1, ClipsDescendants = true }, body)
	bind(contentHost, function(s)
		local top = (BASE.CHIP + BASE.TABS + 6) * s
		contentHost.Position = UDim2.fromOffset(0, top)
		contentHost.Size = UDim2.new(1, 0, 1, -top)
	end)

	local resizing = false
	local userResized = false
	local userMoved = false
	local rdx, rdy = 0, 0
	local startMouse = Vector2.new(0, 0)
	local startSize = Vector2.new(0, 0)

	local function makeGrip(props, dx, dy)
		props.BackgroundTransparency = 1
		props.Text = ""
		props.AutoButtonColor = false
		props.BorderSizePixel = 0
		props.ZIndex = 10
		local g = new("TextButton", props, win)
		g.InputBegan:Connect(function(i)
			if theme.isPress(i) then
				resizing = true
				userResized = true
				rdx, rdy = dx, dy
				startMouse = Vector2.new(i.Position.X, i.Position.Y)
				startSize = Vector2.new(win.AbsoluteSize.X, win.AbsoluteSize.Y)
			end
		end)
		return g
	end

	local gripRight = makeGrip({}, 1, 0)
	bind(gripRight, function(s)
		gripRight.Position = UDim2.new(1, -6, 0, BASE.HEADER * s)
		gripRight.Size = UDim2.new(0, 12 * s, 1, -BASE.HEADER * s - 20)
	end)
	local gripBottom = makeGrip({
		Position = UDim2.new(0, 10, 1, -10),
		Size = UDim2.new(1, -30, 0, 12 * theme.TOUCH_MIN / 40),
	}, 0, 1)
	local gripCorner = makeGrip({
		Position = UDim2.new(1, -24, 1, -24),
		Size = UDim2.fromOffset(24, 24),
	}, 1, 1)

	local function drawTick(x, y, w)
		new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, 1),
			BackgroundColor3 = C.SOFT,
			BorderSizePixel = 0,
			Rotation = -45,
		}, gripCorner)
	end
	drawTick(11, 11, 10)
	drawTick(13.5, 13.5, 5)

	local dragging = false
	local dragStart = Vector2.new(0, 0)
	local posStart = win.Position

	header.InputBegan:Connect(function(i)
		if theme.isPress(i) then
			dragging = true
			userMoved = true
			dragStart = Vector2.new(i.Position.X, i.Position.Y)
			posStart = win.Position
		end
	end)

	UIS.InputChanged:Connect(function(i)
		if i.UserInputType ~= Enum.UserInputType.MouseMovement
			and i.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local m = Vector2.new(i.Position.X, i.Position.Y)
		if dragging then
			local d = m - dragStart
			win.Position = UDim2.new(
				posStart.X.Scale, posStart.X.Offset + d.X,
				posStart.Y.Scale, posStart.Y.Offset + d.Y
			)
		elseif resizing then
			local d = m - startMouse
			local w = win.AbsoluteSize.X
			local h = win.AbsoluteSize.Y
			if rdx ~= 0 then
				w = math.clamp(startSize.X + d.X, MIN_W, MAX_W)
			end
			if rdy ~= 0 then
				h = math.clamp(startSize.Y + d.Y, MIN_H, MAX_H)
			end
			win.Size = UDim2.fromOffset(w, h)
		end
	end)

	UIS.InputEnded:Connect(function(i)
		if theme.isPress(i) then
			dragging = false
			resizing = false
		end
	end)

	local minimized = false
	local function recompute()
		if minimized then
			return
		end
		local w, h = win.AbsoluteSize.X, win.AbsoluteSize.Y
		if w <= 0 or h <= 0 then
			return
		end
		theme.setScale(math.clamp(math.sqrt((w * h) / (BASE.W * BASE.H)), 0.8, 2.4))
	end

	local function applyResponsiveSize()
		if userResized then
			return
		end
		local v = viewportSize()
		if mobileLayout() then
			local w = math.max(320, math.floor(v.X * 0.94))
			local h = math.max(380, math.floor(v.Y * 0.90))
			win.Size = UDim2.fromOffset(w, h)
			if not userMoved then
				win.Position = UDim2.new(0.5, -w / 2, 0.5, -h / 2)
			end
		else
			win.Size = UDim2.fromOffset(BASE.W, BASE.H)
			if not userMoved then
				win.Position = UDim2.new(0.5, -BASE.W / 2, 0.5, -BASE.H / 2)
			end
		end
		task.defer(recompute)
	end

	local function onViewportChanged()
		if userResized then
			local v = viewportSize()
			local w = math.clamp(win.AbsoluteSize.X, 320, math.max(320, v.X - 12))
			local h = math.clamp(win.AbsoluteSize.Y, 380, math.max(380, v.Y - 12))
			win.Size = UDim2.fromOffset(w, h)
		else
			applyResponsiveSize()
		end
		task.defer(recompute)
	end

	win:GetPropertyChangedSignal("AbsoluteSize"):Connect(recompute)
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(onViewportChanged)
	end
	applyResponsiveSize()

	local lastH = BASE.H
	btnMin.MouseButton1Click:Connect(function()
		if not minimized then
			lastH = win.AbsoluteSize.Y
			minimized = true
			win.Size = UDim2.fromOffset(win.AbsoluteSize.X, BASE.HEADER * theme.getScale())
		else
			minimized = false
			win.Size = UDim2.fromOffset(win.AbsoluteSize.X, lastH)
		end
		body.Visible = not minimized
		gripRight.Visible = not minimized
		gripBottom.Visible = not minimized
		gripCorner.Visible = not minimized
	end)

	local tabs = {}
	local activeTab = nil

	local function setActiveTab(id)
		activeTab = id
		for _, t in ipairs(tabs) do
			local on = (t.id == id)
			t.view.Visible = on
			t.btn.BackgroundColor3 = on and C.WHITE or C.PANEL
			t.btn.TextColor3 = on and C.BLACK or C.WHITE
		end
	end

	local function addTab(id, label, orderIdx)
		local view = new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Visible = false,
		}, contentHost)

		local btn = new("TextButton", {
			LayoutOrder = orderIdx,
			Size = UDim2.new(0, 0, 0, 26),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = label,
			TextColor3 = C.WHITE,
			AutoButtonColor = false,
		}, tabBar)
		round(btn, UDim.new(0, 7))
		stroke(btn, Color3.fromRGB(45, 45, 45))
		padS(btn, 0, 0, 9, 9)
		bind(btn, function(s)
			btn.Size = UDim2.new(0, 0, 0, 26 * s)
			btn.TextSize = 10 * s
		end)

		btn.MouseButton1Click:Connect(function()
			setActiveTab(id)
		end)

		table.insert(tabs, { id = id, btn = btn, view = view })
		if not activeTab then
			setActiveTab(id)
		end
		return view
	end

	theme.preloadLogo(logo)
	task.defer(recompute)

	return {
		gui = gui,
		win = win,
		chip = chip,
		btnClose = btnClose,
		addTab = addTab,
		setActiveTab = setActiveTab,
	}
end

return M
