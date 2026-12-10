local M = {}

function M.create(parent, theme, tasksMod, cfgMod, onRunGoal)
	local C = theme.COLORS
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local padS = theme.padS
	local textSize = theme.textSize

	padS(parent, 8, 10, 14, 14)

	local topBar = new("Frame", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
	}, parent)

	local goalBox = new("TextBox", {
		Size = UDim2.new(1, -134, 1, 0),
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
		Font = theme.FONT,
		Text = "",
		PlaceholderText = "Describe a goal to generate & run tasks...",
		PlaceholderColor3 = C.SOFT,
		TextColor3 = C.WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
		ClearTextOnFocus = false,
	}, topBar)
	round(goalBox, UDim.new(0, 8))
	stroke(goalBox, C.GRAY)
	padS(goalBox, 0, 0, 10, 10)
	textSize(goalBox, 11)

	local genBtn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -56, 0, 0),
		Size = UDim2.new(0, 72, 1, 0),
		BackgroundColor3 = C.WHITE,
		BorderSizePixel = 0,
		Font = theme.FONT_BOLD,
		Text = "Run Goal",
		TextColor3 = C.BLACK,
		AutoButtonColor = false,
	}, topBar)
	round(genBtn, UDim.new(0, 8))
	textSize(genBtn, 11)

	local clearBtn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 50, 1, 0),
		BackgroundColor3 = C.PANEL,
		BorderSizePixel = 0,
		Font = theme.FONT_BOLD,
		Text = "Clear",
		TextColor3 = C.WHITE,
		AutoButtonColor = false,
	}, topBar)
	round(clearBtn, UDim.new(0, 8))
	stroke(clearBtn, C.GRAY)
	textSize(clearBtn, 10)

	local listScroll = new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 42),
		Size = UDim2.new(1, 0, 1, -42),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = C.SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, parent)
	new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, listScroll)

	local function statusColor(st)
		if st == "done" then
			return C.OK_GREEN
		elseif st == "in_progress" then
			return C.AMBER
		elseif st == "failed" then
			return C.BAD_RED
		end
		return C.SOFT
	end

	local function render(tasks)
		for _, ch in ipairs(listScroll:GetChildren()) do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
		if #tasks == 0 then
			local empty = new("TextLabel", {
				Size = UDim2.new(1, 0, 0, 40),
				BackgroundTransparency = 1,
				Font = theme.FONT,
				Text = "No tasks yet. Enter a goal above or use /goal in Chat.",
				TextColor3 = C.SOFT,
				TextWrapped = true,
			}, listScroll)
			textSize(empty, 11)
			return
		end

		for idx, item in ipairs(tasks) do
			local card = new("Frame", {
				LayoutOrder = idx,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundColor3 = C.PANEL,
				BorderSizePixel = 0,
			}, listScroll)
			round(card, UDim.new(0, 9))
			stroke(card, Color3.fromRGB(45, 45, 45))
			padS(card, 7, 7, 10, 10)
			new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, card)

			local header = new("Frame", {
				LayoutOrder = 1,
				Size = UDim2.new(1, 0, 0, 18),
				BackgroundTransparency = 1,
			}, card)

			local badge = new("TextLabel", {
				Size = UDim2.new(0.7, 0, 1, 0),
				BackgroundTransparency = 1,
				Font = theme.FONT_BOLD,
				Text = item.id .. " · " .. string.upper(item.status),
				TextColor3 = statusColor(item.status),
				TextXAlignment = Enum.TextXAlignment.Left,
			}, header)
			textSize(badge, 10)

			local doneBtn = new("TextButton", {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, 0, 0, 0),
				Size = UDim2.fromOffset(48, 18),
				BackgroundColor3 = C.BLACK,
				BorderSizePixel = 0,
				Font = theme.FONT_BOLD,
				Text = item.status == "done" and "Reopen" or "Done",
				TextColor3 = C.WHITE,
				AutoButtonColor = false,
			}, header)
			round(doneBtn, UDim.new(0, 5))
			stroke(doneBtn, C.GRAY)
			textSize(doneBtn, 9)
			doneBtn.MouseButton1Click:Connect(function()
				local nxt = item.status == "done" and "pending" or "done"
				tasksMod.setStatus(item.id, nxt, nil, cfgMod)
			end)

			local titleLbl = new("TextLabel", {
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				Font = theme.FONT,
				Text = item.title,
				TextColor3 = C.WHITE,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, card)
			textSize(titleLbl, 11)

			if item.note and item.note ~= "" then
				local noteLbl = new("TextLabel", {
					LayoutOrder = 3,
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					BackgroundTransparency = 1,
					Font = theme.FONT_CODE,
					Text = item.note,
					TextColor3 = C.SOFT,
					TextWrapped = true,
					TextXAlignment = Enum.TextXAlignment.Left,
				}, card)
				textSize(noteLbl, 9)
			end
		end
	end

	genBtn.MouseButton1Click:Connect(function()
		local g = cfgMod.trim(goalBox.Text)
		if g ~= "" and onRunGoal then
			goalBox.Text = ""
			onRunGoal(g)
		end
	end)

	clearBtn.MouseButton1Click:Connect(function()
		tasksMod.clear(cfgMod)
	end)

	tasksMod.onChange(render)
	render(tasksMod.getAll())
end

return M
