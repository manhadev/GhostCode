local M = {}

function M.create(parent, winRef, theme)
	local C = theme.COLORS
	local BASE = theme.BASE
	local new = theme.new
	local round = theme.round
	local stroke = theme.stroke
	local bind = theme.bind
	local textSize = theme.textSize
	local padS = theme.padS

	local log = new("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = C.SOFT,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, parent)
	local logList = new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, log)
	bind(log, function(s)
		log.Size = UDim2.new(1, 0, 1, -BASE.DOCK * s)
		logList.Padding = UDim.new(0, 12 * s)
	end)
	padS(log, 6, 8, BASE.PAD, BASE.PAD)

	local welcome = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundTransparency = 1,
	}, parent)
	bind(welcome, function(s)
		welcome.Position = UDim2.new(0, BASE.PAD * s, 0.5, -BASE.DOCK * s / 2)
		welcome.Size = UDim2.new(1, -2 * BASE.PAD * s, 0, (BASE.WLOGO + 8) * s)
	end)
	local wList = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, welcome)
	bind(wList, function(s)
		wList.Padding = UDim.new(0, BASE.GAP * s)
	end)

	local wlogo = theme.makeImage({ LayoutOrder = 1 }, welcome)
	bind(wlogo, function(s)
		wlogo.Size = UDim2.fromOffset(BASE.WLOGO * s, BASE.WLOGO * s)
	end)

	local hello = new("TextLabel", {
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.BLACK,
		BorderSizePixel = 0,
		Font = theme.FONT_PIXEL,
		Text = "hello i am ghostcode",
		TextColor3 = C.WHITE,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, welcome)
	round(hello, UDim.new(0, 14))
	stroke(hello, C.GRAY)
	padS(hello, 9, 9, 13, 13)
	textSize(hello, BASE.TEXT)
	bind(hello, function(s)
		hello.Size = UDim2.new(1, -(BASE.WLOGO + BASE.GAP) * s - 2, 0, 0)
	end)

	local dock = new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
	}, parent)
	bind(dock, function(s)
		dock.Size = UDim2.new(1, 0, 0, BASE.DOCK * s)
	end)

	local pill = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = C.BLACK,
		BorderSizePixel = 0,
	}, dock)
	round(pill, UDim.new(1, 0))
	stroke(pill, C.GRAY)
	bind(pill, function(s)
		pill.Position = UDim2.new(0.5, 0, 0, 8 * s)
		pill.Size = UDim2.new(1, -2 * BASE.PAD * s, 0, BASE.PILL * s)
	end)

	local inputBox = new("TextBox", {
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Font = theme.FONT,
		Text = "",
		PlaceholderText = "Type a command or ask GhostCode...",
		PlaceholderColor3 = C.SOFT,
		TextColor3 = C.WHITE,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, pill)
	bind(inputBox, function(s)
		inputBox.Position = UDim2.fromOffset(18 * s, 0)
		inputBox.Size = UDim2.new(1, -56 * s, 1, 0)
		inputBox.TextSize = BASE.TEXT * s
	end)

	local stopBtn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundColor3 = C.HOVER,
		BorderSizePixel = 0,
		Font = theme.FONT_BOLD,
		Text = "■",
		TextColor3 = C.WHITE,
		Visible = false,
		AutoButtonColor = false,
	}, pill)
	round(stopBtn, UDim.new(0, 8))
	bind(stopBtn, function(s)
		stopBtn.Size = UDim2.fromOffset(26 * s, 26 * s)
		stopBtn.Position = UDim2.new(1, -9 * s, 0.5, 0)
		stopBtn.TextSize = 10 * s
	end)

	local footer = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Font = theme.FONT,
		Text = "GhostCode is ready. Type /help for commands.",
		TextColor3 = C.SOFT,
	}, dock)
	bind(footer, function(s)
		footer.Position = UDim2.new(0.5, 0, 0, (8 + BASE.PILL + 5) * s)
		footer.Size = UDim2.new(1, 0, 0, 14 * s)
		footer.TextSize = BASE.SMALL * s
	end)

	local order = 0
	local function nextOrder()
		order += 1
		return order
	end

	local function toBottom()
		task.delay(0.05, function()
			log.CanvasPosition = Vector2.new(0, 1e6)
		end)
	end

	local view = {}
	local approvalDecision = nil

	function view.setFooter(text, color)
		footer.Text = text
		footer.TextColor3 = color or C.SOFT
	end

	function view.setBusy(busy)
		stopBtn.Visible = busy
		if not busy then
			view.setFooter("GhostCode is ready. Type /help for commands.", C.SOFT)
		end
	end

	function view.clear()
		for _, child in ipairs(log:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		order = 0
		welcome.Visible = true
	end

	function view.addUser(text)
		welcome.Visible = false
		local row = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, log)
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
		}, row)
		local b = new("TextLabel", {
			Size = UDim2.new(0, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.XY,
			BackgroundColor3 = C.BLACK,
			BorderSizePixel = 0,
			Font = theme.FONT,
			Text = text,
			TextColor3 = C.WHITE,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, row)
		round(b, UDim.new(0, 16))
		stroke(b, C.GRAY)
		padS(b, 8, 8, 13, 13)
		textSize(b, BASE.TEXT)
		local limit = new("UISizeConstraint", {}, b)
		bind(limit, function()
			limit.MaxSize = Vector2.new(math.max(winRef.AbsoluteSize.X * 0.78, 120), math.huge)
		end)
		toBottom()
		return b
	end

	function view.addBotRow()
		welcome.Visible = false
		local row = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, log)
		local rl = new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, row)
		bind(rl, function(s)
			rl.Padding = UDim.new(0, BASE.GAP * s)
		end)

		local av = theme.makeImage({ LayoutOrder = 1 }, row)
		bind(av, function(s)
			av.Size = UDim2.fromOffset(BASE.AVATAR * s, BASE.AVATAR * s)
		end)

		local content = new("Frame", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
		}, row)
		local cl = new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, content)
		bind(cl, function(s)
			cl.Padding = UDim.new(0, 6 * s)
		end)
		bind(content, function(s)
			content.Size = UDim2.new(1, -(BASE.AVATAR + BASE.GAP) * s - 2, 0, 0)
		end)
		toBottom()
		return content
	end

	function view.addBotText(content, text)
		local l = new("TextLabel", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = theme.FONT,
			Text = text,
			TextColor3 = C.WHITE,
			TextWrapped = true,
			LineHeight = 1.2,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Top,
		}, content)
		padS(l, 2, 0, 0, 0)
		textSize(l, BASE.TEXT)
		toBottom()
		return l
	end

	function view.addThinking(content, text)
		local box = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = C.THINK_BG,
			BorderSizePixel = 0,
		}, content)
		round(box, UDim.new(0, 8))
		stroke(box, C.THINK_STROKE)
		padS(box, 6, 6, 9, 9)
		local list = new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, box)

		local expanded = true
		local bodyLbl = new("TextLabel", {
			LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = theme.FONT_CODE,
			Text = string.sub(text, 1, 1400),
			TextColor3 = Color3.fromRGB(165, 190, 235),
			TextWrapped = true,
			LineHeight = 1.15,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, box)
		textSize(bodyLbl, 10)

		local toggleBtn = new("TextButton", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 16),
			BackgroundTransparency = 1,
			Font = theme.FONT_BOLD,
			Text = "REASONING  [-]",
			TextColor3 = C.SUBWAY_CYAN,
			TextXAlignment = Enum.TextXAlignment.Left,
			AutoButtonColor = false,
		}, box)
		textSize(toggleBtn, 10)

		toggleBtn.MouseButton1Click:Connect(function()
			expanded = not expanded
			bodyLbl.Visible = expanded
			toggleBtn.Text = expanded and "REASONING  [-]" or "REASONING  [+]"
		end)

		toBottom()
		return box
	end

	function view.addTool(content, titleText, detailText, failed)
		local box = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = C.PANEL,
			BorderSizePixel = 0,
		}, content)
		round(box, UDim.new(0, 8))
		stroke(box, failed and C.BAD_RED or Color3.fromRGB(65, 65, 90))
		padS(box, 6, 6, 9, 9)
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3) }, box)

		local hdr = new("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = theme.FONT_BOLD,
			Text = "TOOL · " .. titleText,
			TextColor3 = failed and C.BAD_RED or C.AMBER,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, box)
		textSize(hdr, 10)

		if detailText and detailText ~= "" then
			local det = new("TextLabel", {
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				Font = theme.FONT_CODE,
				Text = string.sub(detailText, 1, 900),
				TextColor3 = C.SOFT,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
			}, box)
			textSize(det, 10)
		end
		toBottom()
	end

	function view.addNote(content, text, mono)
		local l = new("TextLabel", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = mono and theme.FONT_CODE or theme.FONT,
			Text = text,
			TextColor3 = mono and C.BAD_RED or C.SOFT,
			TextWrapped = true,
			LineHeight = 1.15,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, content)
		textSize(l, mono and 11 or BASE.SMALL)
		toBottom()
	end

	local function actionButton(row, label, primary, onClick)
		local b = new("TextButton", {
			Size = UDim2.new(0, 0, 0, 24),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = primary and C.WHITE or C.BLACK,
			BackgroundTransparency = primary and 0 or 1,
			BorderSizePixel = 0,
			Font = theme.FONT_BOLD,
			Text = label,
			TextColor3 = primary and C.BLACK or C.WHITE,
			AutoButtonColor = false,
		}, row)
		round(b, UDim.new(0, 7))
		if not primary then
			stroke(b, C.GRAY)
		end
		padS(b, 0, 0, 10, 10)
		textSize(b, 10)
		b.MouseButton1Click:Connect(onClick)
		return b
	end

	function view.addCode(content, code, interactive, onAlways)
		local box = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = C.CODE_BG,
			BorderSizePixel = 0,
		}, content)
		round(box, UDim.new(0, 10))
		stroke(box, Color3.fromRGB(45, 45, 45))
		padS(box, 8, 8, 10, 10)
		new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, box)

		local lbl = new("TextLabel", {
			LayoutOrder = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = theme.FONT_CODE,
			Text = string.gsub(code, "\t", "    "),
			TextColor3 = Color3.fromRGB(220, 220, 220),
			TextWrapped = true,
			LineHeight = 1.1,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, box)
		textSize(lbl, 11)

		if interactive then
			local row = new("Frame", {
				LayoutOrder = 2,
				Size = UDim2.new(1, 0, 0, 26),
				BackgroundTransparency = 1,
			}, box)
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}, row)

			local function decide(v)
				approvalDecision = v
				for _, ch in ipairs(row:GetChildren()) do
					if ch:IsA("TextButton") then
						ch.Active = false
						ch.TextTransparency = 0.5
					end
				end
			end

			actionButton(row, "Run", true, function()
				decide("yes")
			end)
			actionButton(row, "Always", false, function()
				if onAlways then
					onAlways()
				end
				decide("yes")
			end)
			actionButton(row, "Skip", false, function()
				decide("no")
			end)
		end

		toBottom()
		return box
	end

	function view.addOutput(content, text, failed)
		local box = new("Frame", {
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Color3.fromRGB(12, 12, 12),
			BorderSizePixel = 0,
		}, content)
		round(box, UDim.new(0, 8))
		stroke(box, failed and Color3.fromRGB(80, 40, 40) or Color3.fromRGB(36, 48, 36))
		padS(box, 7, 7, 9, 9)
		local l = new("TextLabel", {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = theme.FONT_CODE,
			Text = string.sub(text, 1, 1500),
			TextColor3 = failed and C.BAD_RED or Color3.fromRGB(150, 200, 150),
			TextWrapped = true,
			LineHeight = 1.1,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, box)
		textSize(l, 10)
		toBottom()
	end

	function view.addNotice(text)
		local c = view.addBotRow()
		view.addBotText(c, text)
	end

	function view.awaitApproval(content, code, onAlways, cancelCheck)
		approvalDecision = nil
		view.addCode(content, code, true, onAlways)
		while approvalDecision == nil and not (cancelCheck and cancelCheck()) do
			task.wait(0.08)
		end
		return approvalDecision == "yes"
	end

	function view.cancelApproval()
		approvalDecision = "no"
	end

	function view.loadSessionMessages(messages)
		view.clear()
		if not messages or #messages == 0 then
			welcome.Visible = true
			return
		end
		welcome.Visible = false
		for _, m in ipairs(messages) do
			if m.role == "user" then
				view.addUser(m.content or "")
			else
				local c = view.addBotRow()
				if m.reasoning and m.reasoning ~= "" then
					view.addThinking(c, m.reasoning)
				end
				if m.content and m.content ~= "" then
					view.addBotText(c, m.content)
				end
				if m.code and m.code ~= "" then
					view.addCode(c, m.code, false)
				end
				if m.output and m.output ~= "" then
					view.addOutput(c, m.output, m.failed)
				end
			end
		end
	end

	view.inputBox = inputBox
	view.stopBtn = stopBtn
	return view
end

return M
