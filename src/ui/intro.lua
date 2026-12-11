-- GhostCode intro: a short Opencode-style welcome with an entrance and exit animation.
-- The image id is configurable; the default uses the project logo asset. Replace
-- opts.imageId with your own Opencode image/decal id if you want a different art.

local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")

local M = {}

local DEFAULT_IMAGE_ID = 134236809965647
local DEFAULT_DURATION = 3.4

local function new(class, props, parent)
	local object = Instance.new(class)
	for key, value in pairs(props or {}) do
		object[key] = value
	end
	if parent then
		object.Parent = parent
	end
	return object
end

local function tween(object, props, duration, style, direction)
	local info = TweenInfo.new(
		duration or 0.35,
		style or Enum.EasingStyle.Quad,
		direction or Enum.EasingDirection.Out
	)
	local animation = TweenService:Create(object, info, props)
	animation:Play()
	return animation
end

local function pickFont(name, fallback)
	local ok, font = pcall(function()
		return Enum.Font[name]
	end)
	return ok and font or fallback
end

local UNDERTALE_FONT = pickFont("Papyrus", pickFont("Code", Enum.Font.Gotham))
local PIXEL_FONT = pickFont("Arcade", Enum.Font.Code)

local function makeUi(objectClass, props, parent)
	return new(objectClass, props, parent)
end

function M.show(options)
	options = options or {}
	local duration = tonumber(options.duration) or DEFAULT_DURATION
	local imageId = options.imageId
	if not imageId then
		imageId = (options.theme and options.theme.imageAsset) or ("rbxassetid://" .. DEFAULT_IMAGE_ID)
	end

	local player = Players.LocalPlayer
	if not player then
		return nil
	end

	local playerGui = player:FindFirstChild("PlayerGui") or player:WaitForChild("PlayerGui", 10)
	if not playerGui then
		return nil
	end

	local existing = playerGui:FindFirstChild("GhostCodeIntro")
	if existing then
		existing:Destroy()
	end

	local gui = makeUi("ScreenGui", {
		Name = "GhostCodeIntro",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 1000,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, playerGui)

	local backdrop = makeUi("Frame", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(6, 8, 14),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 1,
	}, gui)

	local glow = makeUi("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(620, 520),
		BackgroundColor3 = Color3.fromRGB(65, 120, 255),
		BackgroundTransparency = 0.9,
		BorderSizePixel = 0,
		ZIndex = 1,
	}, gui)
	makeUi("UICorner", { CornerRadius = UDim.new(1, 0) }, glow)

	local panel = makeUi("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.54, 0),
		Size = UDim2.fromScale(0.9, 0.84),
		BackgroundColor3 = Color3.fromRGB(16, 19, 28),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, gui)
	makeUi("UICorner", { CornerRadius = UDim.new(0, 26) }, panel)

	local stroke = makeUi("UIStroke", {
		Color = Color3.fromRGB(92, 170, 255),
		Thickness = 2,
		Transparency = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, panel)

	makeUi("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(28, 34, 52)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(12, 14, 22)),
		}),
		Rotation = 90,
	}, panel)

	local kicker = makeUi("TextLabel", {
		Name = "Kicker",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 34),
		Size = UDim2.new(1, -120, 0, 34),
		BackgroundTransparency = 1,
		Font = PIXEL_FONT,
		Text = "OPENCODE",
		TextSize = 22,
		TextColor3 = Color3.fromRGB(110, 210, 255),
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 4,
	}, panel)

	local image = makeUi("ImageLabel", {
		Name = "Logo",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 76),
		Size = UDim2.fromOffset(280, 190),
		BackgroundTransparency = 1,
		Image = imageId,
		ImageTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 4,
	}, panel)

	local title = makeUi("TextLabel", {
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.63, 0),
		Size = UDim2.new(1, -90, 0, 110),
		BackgroundTransparency = 1,
		Font = UNDERTALE_FONT,
		Text = "Thanks for using ghostcode",
		TextSize = 34,
		TextColor3 = Color3.fromRGB(255, 224, 120),
		TextTransparency = 1,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 5,
	}, panel)

	local subtitle = makeUi("TextLabel", {
		Name = "Subtitle",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.86, 0),
		Size = UDim2.new(1, -120, 0, 30),
		BackgroundTransparency = 1,
		Font = PIXEL_FONT,
		Text = "local  ·  offline  ·  luau",
		TextSize = 18,
		TextColor3 = Color3.fromRGB(150, 165, 200),
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 4,
	}, panel)

	local skip = makeUi("TextButton", {
		Name = "Skip",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -24),
		Size = UDim2.fromOffset(84, 32),
		BackgroundColor3 = Color3.fromRGB(30, 36, 52),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Font = PIXEL_FONT,
		Text = "SKIP",
		TextSize = 18,
		TextColor3 = Color3.fromRGB(190, 205, 235),
		TextTransparency = 1,
		ZIndex = 6,
	}, panel)
	makeUi("UICorner", { CornerRadius = UDim.new(0, 12) }, skip)

	local finished = false

	local function finish()
		if finished then
			return
		end
		finished = true

		tween(backdrop, { BackgroundTransparency = 1 }, 0.45)
		tween(glow, { BackgroundTransparency = 1 }, 0.45)
		tween(panel, {
			Position = UDim2.new(0.5, 0, 0.62, 0),
			Size = UDim2.fromScale(0.96, 0.9),
			BackgroundTransparency = 1,
		}, 0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween(stroke, { Transparency = 1 }, 0.5)
		tween(kicker, { TextTransparency = 1 }, 0.4)
		tween(image, { ImageTransparency = 1 }, 0.45)
		tween(title, { TextTransparency = 1 }, 0.4)
		tween(subtitle, { TextTransparency = 1 }, 0.4)
		tween(skip, { BackgroundTransparency = 1, TextTransparency = 1 }, 0.35)

		task.delay(0.65, function()
			if gui then
				gui:Destroy()
			end
		end)
	end

	skip.Activated:Connect(finish)

	-- Entrance: everything starts hidden/small and settles into the frame.
	panel.Position = UDim2.new(0.5, 0, 0.58, 0)
	panel.Size = UDim2.fromScale(0.82, 0.72)
	panel.BackgroundTransparency = 1
	stroke.Transparency = 1
	backdrop.BackgroundTransparency = 1
	glow.BackgroundTransparency = 1
	kicker.TextTransparency = 1
	image.ImageTransparency = 1
	image.Size = UDim2.fromOffset(210, 145)
	title.TextTransparency = 1
	subtitle.TextTransparency = 1
	skip.Visible = false
	skip.BackgroundTransparency = 1
	skip.TextTransparency = 1

	task.delay(0.08, function()
		tween(backdrop, { BackgroundTransparency = 0.15 }, 0.55)
		tween(glow, { BackgroundTransparency = 0.9 }, 0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		tween(panel, {
			Position = UDim2.new(0.5, 0, 0.5, 0),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 0.02,
		}, 0.75, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		tween(stroke, { Transparency = 0.15 }, 0.8)
		tween(kicker, { TextTransparency = 0 }, 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		tween(image, { ImageTransparency = 0, Size = UDim2.fromOffset(280, 190) }, 0.85, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		tween(title, { TextTransparency = 0 }, 0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		tween(subtitle, { TextTransparency = 0 }, 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

		task.delay(0.65, function()
			skip.Visible = true
			tween(skip, { BackgroundTransparency = 0.1, TextTransparency = 0 }, 0.35)
		end)

		-- Gentle breathing on the image while the message is readable.
		local baseSize = image.Size
		task.spawn(function()
			local t = 0
			while gui.Parent and not finished do
				t += 0.08
				local breathe = 1 + math.sin(t * 2.2) * 0.018
				image.Size = UDim2.fromOffset(280 * breathe, 190 * breathe)
				task.wait(0.08)
			end
			image.Size = baseSize
		end)

		task.wait(math.max(0.8, duration - 1.1))
		finish()
	end)

	return gui
end

function M.hide()
	local existing = Players.LocalPlayer and Players.LocalPlayer:FindFirstChild("PlayerGui")
	local gui = existing and existing:FindFirstChild("GhostCodeIntro")
	if gui then
		gui:Destroy()
	end
end

return M