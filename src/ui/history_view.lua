local M = {}

function M.create(parent, theme, historyMod, cfgMod, onSelectSession, onNewSession)
	local C = theme.COLORS
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local padS = theme.padS
	local textSize = theme.textSize

	padS(parent, 8, 10, 14, 14)

	local topBar = new("Frame", {
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundTransparency = 1,
	}, parent)

	local heading = new("TextLabel", {
		Size = UDim2.new(1, -100, 1, 0),
		BackgroundTransparency = 1,
		Font = theme.FONT_BOLD,
		Text = "Chat History",
		TextColor3 = C.WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, topBar)
	textSize(heading, 13)

	local newBtn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 92, 1, 0),
		BackgroundColor3 = C.WHITE,
		BorderSizePixel = 0,
		Font = theme.FONT_BOLD,
		Text = "+ New Chat",
		TextColor3 = C.BLACK,
		AutoButtonColor = false,
	}, topBar)
	round(newBtn, UDim.new(0, 8))
	textSize(newBtn, 11)

	local scroll = new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 1, -40),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = C.SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, parent)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, scroll)

	local function render(sessions, active)
		for _, ch in ipairs(scroll:GetChildren()) do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
		for idx, s in ipairs(sessions) do
			local isCurrent = active and (active.id == s.id)
			local card = new("Frame", {
				LayoutOrder = idx,
				Size = UDim2.new(1, 0, 0, 46),
				BackgroundColor3 = isCurrent and Color3.fromRGB(26, 28, 36) or C.PANEL,
				BorderSizePixel = 0,
			}, scroll)
			round(card, UDim.new(0, 9))
			stroke(card, isCurrent and C.WHITE or Color3.fromRGB(45, 45, 45))
			padS(card, 6, 6, 10, 10)

			local openBtn = new("TextButton", {
				Size = UDim2.new(1, -56, 1, 0),
				BackgroundTransparency = 1,
				Font = theme.FONT_BOLD,
				Text = s.title or "Untitled Chat",
				TextColor3 = C.WHITE,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				TextTruncate = Enum.TextTruncate.AtEnd,
				AutoButtonColor = false,
			}, card)
			textSize(openBtn, 11)

			local countLbl = new("TextLabel", {
				Position = UDim2.fromOffset(0, 18),
				Size = UDim2.new(1, -56, 0, 14),
				BackgroundTransparency = 1,
				Font = theme.FONT,
				Text = tostring(#(s.messages or {})) .. " messages" .. (isCurrent and " · Active" or ""),
				TextColor3 = C.SOFT,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, card)
			textSize(countLbl, 9)

			local delBtn = new("TextButton", {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, 0, 0.5, 0),
				Size = UDim2.fromOffset(44, 24),
				BackgroundColor3 = C.BLACK,
				BorderSizePixel = 0,
				Font = theme.FONT_BOLD,
				Text = "Del",
				TextColor3 = C.BAD_RED,
				AutoButtonColor = false,
			}, card)
			round(delBtn, UDim.new(0, 6))
			stroke(delBtn, Color3.fromRGB(70, 40, 40))
			textSize(delBtn, 9)

			openBtn.MouseButton1Click:Connect(function()
				local loaded = historyMod.selectSession(s.id)
				if loaded and onSelectSession then
					onSelectSession(loaded)
				end
			end)

			delBtn.MouseButton1Click:Connect(function()
				historyMod.deleteSession(s.id, cfgMod)
				if onSelectSession then
					onSelectSession(historyMod.getActive())
				end
			end)
		end
	end

	newBtn.MouseButton1Click:Connect(function()
		local created = historyMod.newSession(cfgMod)
		if onNewSession then
			onNewSession(created)
		end
	end)

	historyMod.onChange(render)
	render(historyMod.listSessions(), historyMod.getActive())
end

return M
