local ContentProvider = game:GetService("ContentProvider")

local M = {}

local function pickFont(name, fallback)
	local ok, font = pcall(function()
		return Enum.Font[name]
	end)
	return ok and font or fallback
end

M.FONT = pickFont("BuilderSans", Enum.Font.Gotham)
M.FONT_BOLD = pickFont("BuilderSansBold", Enum.Font.GothamBold)
M.FONT_PIXEL = pickFont("Arcade", Enum.Font.Code)
M.FONT_CODE = Enum.Font.Code

M.COLORS = {
	BLACK = Color3.fromRGB(0, 0, 0),
	WHITE = Color3.fromRGB(255, 255, 255),
	GRAY = Color3.fromRGB(70, 70, 70),
	SOFT = Color3.fromRGB(130, 130, 130),
	HOVER = Color3.fromRGB(35, 35, 35),
	OK_GREEN = Color3.fromRGB(120, 210, 140),
	BAD_RED = Color3.fromRGB(240, 110, 110),
	AMBER = Color3.fromRGB(255, 195, 95),
	PANEL = Color3.fromRGB(16, 16, 16),
	CODE_BG = Color3.fromRGB(18, 18, 18),
	THINK_BG = Color3.fromRGB(14, 16, 22),
	THINK_STROKE = Color3.fromRGB(58, 74, 110),
	GOTHAM_GOLD = Color3.fromRGB(245, 197, 24),
	SUBWAY_YELLOW = Color3.fromRGB(255, 230, 0),
	SUBWAY_CYAN = Color3.fromRGB(75, 195, 255),
	BAT_SLATE = Color3.fromRGB(28, 32, 46),
}

M.BASE = {
	W = 410,
	H = 520,
	HEADER = 44,
	LOGO = 30,
	TITLE = 18,
	TABS = 28,
	CHIP = 26,
	TEXT = 14,
	SMALL = 10,
	AVATAR = 30,
	GAP = 10,
	PAD = 14,
	PILL = 44,
	DOCK = 76,
	WLOGO = 64,
}

M.IMAGE_ID = 134236809965647
M.imageAsset = "rbxassetid://" .. M.IMAGE_ID

M.ACCENT = Color3.fromRGB(245, 197, 24)
M.ACCENT_2 = Color3.fromRGB(75, 195, 255)
M.TOUCH_MIN = 40

function M.getViewport()
	local cam = workspace.CurrentCamera
	return (cam and cam.ViewportSize) or Vector2.new(1280, 720)
end

function M.isMobile()
	local vp = M.getViewport()
	return vp.X < 820 or (vp.Y > vp.X and vp.X < 980)
end

local curScale = 1
local binders = {}
local logos = {}

function M.new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do
		o[k] = v
	end
	if parent then
		o.Parent = parent
	end
	return o
end

function M.round(p, r)
	return M.new("UICorner", { CornerRadius = r }, p)
end

function M.stroke(p, color, thickness)
	return M.new("UIStroke", {
		Color = color or M.COLORS.GRAY,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, p)
end

function M.isPress(i)
	return i.UserInputType == Enum.UserInputType.MouseButton1
		or i.UserInputType == Enum.UserInputType.Touch
end

function M.getScale()
	return curScale
end

function M.setScale(s)
	curScale = s
	for i = #binders, 1, -1 do
		local b = binders[i]
		if b.obj.Parent then
			b.fn(curScale)
		else
			table.remove(binders, i)
		end
	end
end

function M.bind(obj, fn)
	table.insert(binders, { obj = obj, fn = fn })
	fn(curScale)
end

function M.textSize(label, base)
	M.bind(label, function(s)
		label.TextSize = base * s
	end)
end

function M.padS(parent, t, b, l, r)
	local u = M.new("UIPadding", {}, parent)
	M.bind(u, function(s)
		u.PaddingTop = UDim.new(0, t * s)
		u.PaddingBottom = UDim.new(0, b * s)
		u.PaddingLeft = UDim.new(0, l * s)
		u.PaddingRight = UDim.new(0, r * s)
	end)
	return u
end

function M.makeImage(props, parent)
	props = props or {}
	props.BackgroundTransparency = 1
	props.BorderSizePixel = 0
	props.Image = M.imageAsset
	props.ScaleType = Enum.ScaleType.Fit
	local img = M.new("ImageLabel", props, parent)
	table.insert(logos, img)
	return img
end

function M.preloadLogo(logo)
	task.spawn(function()
		local ok, info = pcall(function()
			return game:GetService("MarketplaceService"):GetProductInfo(M.IMAGE_ID, Enum.InfoType.Asset)
		end)
		if not ok then
			return
		end
		if info.AssetTypeId == Enum.AssetType.Decal.Value then
			for i = 1, 30 do
				local okI, other = pcall(function()
					return game:GetService("MarketplaceService"):GetProductInfo(M.IMAGE_ID - i, Enum.InfoType.Asset)
				end)
				if okI and other and other.AssetTypeId == Enum.AssetType.Image.Value and other.Name == info.Name then
					M.imageAsset = "rbxassetid://" .. (M.IMAGE_ID - i)
					for _, l in ipairs(logos) do
						l.Image = M.imageAsset
					end
					break
				end
				task.wait(0.1)
			end
		end
		if logo then
			pcall(function()
				ContentProvider:PreloadAsync({ logo })
			end)
		end
	end)
end

return M
