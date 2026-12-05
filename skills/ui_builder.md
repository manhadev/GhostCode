# UIBuilder Skill Reference

## Overview
The UIBuilder skill creates polished, responsive interfaces programmatically. Supports modern UI patterns, animations, theming, and component composition.

## Architecture

```lua
local UIBuilder = {}
UIBuilder.__index = UIBuilder

function UIBuilder.new(config: UIBuilderConfig?)
    local self = setmetatable({}, UIBuilder)
    self.config = config or {}
    self.theme = self.config.theme or UIBuilder.DefaultTheme
    self.components = {}
    self.animations = {}
    self.logger = Logger.new("UIBuilder")
    return self
end

-- Default theme
UIBuilder.DefaultTheme = {
    colors = {
        background = Color3.fromRGB(25, 25, 30),
        surface = Color3.fromRGB(35, 35, 42),
        surfaceHover = Color3.fromRGB(45, 45, 55),
        primary = Color3.fromRGB(0, 170, 127),
        primaryHover = Color3.fromRGB(0, 200, 150),
        secondary = Color3.fromRGB(88, 101, 242),
        danger = Color3.fromRGB(237, 66, 69),
        text = Color3.fromRGB(255, 255, 255),
        textMuted = Color3.fromRGB(150, 150, 160),
        border = Color3.fromRGB(60, 60, 70),
        success = Color3.fromRGB(67, 181, 129),
        warning = Color3.fromRGB(250, 166, 26),
    },
    fonts = {
        heading = Enum.Font.GothamBold,
        body = Enum.Font.Gotham,
        mono = Enum.Font.RobotoMono,
    },
    spacing = {
        xs = 4,
        sm = 8,
        md = 16,
        lg = 24,
        xl = 32,
    },
    radius = {
        sm = 4,
        md = 8,
        lg = 12,
        xl = 16,
        full = 9999,
    },
    shadows = {
        sm = {offset = Vector2.new(0, 1), blur = 4, transparency = 0.8},
        md = {offset = Vector2.new(0, 4), blur = 12, transparency = 0.6},
        lg = {offset = Vector2.new(0, 8), blur = 24, transparency = 0.4},
    },
    animation = {
        fast = 0.15,
        normal = 0.25,
        slow = 0.4,
        easing = Enum.EasingStyle.Quad,
        easingDirection = Enum.EasingDirection.Out,
    }
}
```

## Core Component Creation

### Base Component Factory

```lua
function UIBuilder:createComponent(type: string, props: ComponentProps): Instance
    local component = InstanceUtils.create(type, props)
    
    -- Apply theme defaults
    self:applyThemeDefaults(component, type)
    
    -- Add to registry
    local id = props.id or #self.components + 1
    self.components[id] = component
    
    return component
end

function UIBuilder:applyThemeDefaults(instance: Instance, type: string)
    if type == "Frame" or type == "ScrollingFrame" then
        instance.BackgroundColor3 = instance.BackgroundColor3 or self.theme.colors.surface
        instance.BorderSizePixel = 0
    elseif type == "TextButton" then
        instance.BackgroundColor3 = instance.BackgroundColor3 or self.theme.colors.primary
        instance.TextColor3 = instance.TextColor3 or self.theme.colors.text
        instance.Font = instance.Font or self.theme.fonts.body
        instance.AutoButtonColor = false
        instance.BorderSizePixel = 0
    elseif type == "TextLabel" then
        instance.TextColor3 = instance.TextColor3 or self.theme.colors.text
        instance.Font = instance.Font or self.theme.fonts.body
        instance.BackgroundTransparency = 1
    elseif type == "TextBox" then
        instance.BackgroundColor3 = instance.BackgroundColor3 or self.theme.colors.surface
        instance.TextColor3 = instance.TextColor3 or self.theme.colors.text
        instance.PlaceholderColor3 = instance.PlaceholderColor3 or self.theme.colors.textMuted
        instance.Font = instance.Font or self.theme.fonts.body
        instance.BorderSizePixel = 0
    elseif type == "ImageButton" then
        instance.BackgroundTransparency = 1
        instance.AutoButtonColor = false
    end
    
    -- Apply corner radius if specified
    if instance:IsA("GuiObject") and not instance:FindFirstChild("UICorner") then
        InstanceUtils.create("UICorner", {
            CornerRadius = UDim.new(0, self.theme.radius.md)
        }, {instance})
    end
end
```

### Layout Helpers

```lua
function UIBuilder:verticalLayout(props: LayoutProps?): Instance
    return InstanceUtils.create("UIListLayout", {
        FillDirection = Enum.FillDirection.Vertical,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        VerticalAlignment = Enum.VerticalAlignment.Top,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, self.theme.spacing.md),
        props
    })
end

function UIBuilder:horizontalLayout(props: LayoutProps?): Instance
    return InstanceUtils.create("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, self.theme.spacing.md),
        props
    })
end

function UIBuilder:gridLayout(cellSize: UDim2, props: LayoutProps?): Instance
    return InstanceUtils.create("UIGridLayout", {
        CellSize = cellSize,
        CellPadding = UDim2.new(0, self.theme.spacing.md, 0, self.theme.spacing.md),
        SortOrder = Enum.SortOrder.LayoutOrder,
        props
    })
end

function UIBuilder:padding(props: PaddingProps?): Instance
    return InstanceUtils.create("UIPadding", {
        PaddingTop = UDim.new(0, self.theme.spacing.md),
        PaddingBottom = UDim.new(0, self.theme.spacing.md),
        PaddingLeft = UDim.new(0, self.theme.spacing.md),
        PaddingRight = UDim.new(0, self.theme.spacing.md),
        props
    })
end
```

## Pre-built Components

### Button Component

```lua
function UIBuilder:button(props: ButtonProps): TextButton
    local button = self:createComponent("TextButton", {
        Size = props.size or UDim2.new(0, 200, 0, 44),
        Text = props.text or "Button",
        TextSize = props.textSize or 16,
        Font = self.theme.fonts.body,
        BackgroundColor3 = props.variant == "secondary" and self.theme.colors.secondary 
                          or props.variant == "danger" and self.theme.colors.danger
                          or self.theme.colors.primary,
        LayoutOrder = props.layoutOrder,
        [React.Event.MouseButton1Click] = props.onClick
    })
    
    -- Hover effect
    if props.hoverEffect ~= false then
        local originalColor = button.BackgroundColor3
        local hoverColor = props.variant == "secondary" and self:lightenColor(self.theme.colors.secondary)
                          or props.variant == "danger" and self:lightenColor(self.theme.colors.danger)
                          or self.theme.colors.primaryHover
        
        button.MouseEnter:Connect(function()
            self:tween(button, {BackgroundColor3 = hoverColor}, self.theme.animation.fast)
        end)
        
        button.MouseLeave:Connect(function()
            self:tween(button, {BackgroundColor3 = originalColor}, self.theme.animation.fast)
        end)
        
        button.MouseButton1Down:Connect(function()
            self:tween(button, {BackgroundColor3 = self:darkenColor(originalColor)}, self.theme.animation.fast)
        end)
        
        button.MouseButton1Up:Connect(function()
            self:tween(button, {BackgroundColor3 = hoverColor}, self.theme.animation.fast)
        end)
    end
    
    -- Loading state
    button:SetAttribute("Loading", false)
    function button:setLoading(loading: boolean)
        button:SetAttribute("Loading", loading)
        button.Text = loading and "Loading..." or props.text
        button.Interactable = not loading
        button.BackgroundTransparency = loading and 0.5 or 0
    end
    
    return button
end
```

### Card Component

```lua
function UIBuilder:card(props: CardProps): Frame
    local card = self:createComponent("Frame", {
        Size = props.size or UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = self.theme.colors.surface,
        LayoutOrder = props.layoutOrder
    })
    
    -- Shadow
    if props.shadow ~= false then
        local shadow = InstanceUtils.create("ImageLabel", {
            Name = "Shadow",
            Size = UDim2.new(1, 24, 1, 24),
            Position = UDim2.new(0, -12, 0, -12),
            BackgroundTransparency = 1,
            Image = "rbxassetid://1316045217",
            ImageColor3 = Color3.fromRGB(0, 0, 0),
            ImageTransparency = 0.8,
            ScaleType = Enum.ScaleType.Slice,
            SliceCenter = Rect.new(10, 10, 118, 118),
            ZIndex = card.ZIndex - 1
        }, {card})
    end
    
    -- Padding
    self:padding({PaddingTop = UDim.new(0, props.padding or self.theme.spacing.lg)})
    
    -- Content layout
    self:verticalLayout({HorizontalAlignment = Enum.HorizontalAlignment.Left})
    
    return card
end
```

### Input Field Component

```lua
function UIBuilder:input(props: InputProps): TextBox
    local container = InstanceUtils.create("Frame", {
        Size = props.size or UDim2.new(1, 0, 0, 44),
        BackgroundTransparency = 1,
        LayoutOrder = props.layoutOrder
    })
    
    local label
    if props.label then
        label = InstanceUtils.create("TextLabel", {
            Size = UDim2.new(1, 0, 0, 18),
            Text = props.label,
            TextSize = 14,
            TextColor3 = self.theme.colors.textMuted,
            Font = self.theme.fonts.body,
            TextXAlignment = Enum.TextXAlignment.Left,
            BackgroundTransparency = 1,
            LayoutOrder = 1
        }, {container})
    end
    
    local input = self:createComponent("TextBox", {
        Size = UDim2.new(1, 0, 0, 36),
        PlaceholderText = props.placeholder or "",
        Text = props.value or "",
        TextSize = 16,
        ClearTextOnFocus = props.clearOnFocus ~= false,
        LayoutOrder = label and 2 or 1,
        [React.Event.FocusLost] = function(enterPressed)
            if props.onChange then props.onChange(input.Text, enterPressed) end
        end,
        [React.Event.Focused] = function()
            if props.onFocus then props.onFocus() end
        end
    }, {container})
    
    -- Error state
    local errorLabel = InstanceUtils.create("TextLabel", {
        Size = UDim2.new(1, 0, 0, 16),
        Text = "",
        TextSize = 12,
        TextColor3 = self.theme.colors.danger,
        Font = self.theme.fonts.body,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1,
        Visible = false,
        LayoutOrder = 3
    }, {container})
    
    function input:setError(message: string?)
        errorLabel.Text = message or ""
        errorLabel.Visible = message and true or false
        if message then
            self:tween(input, {BackgroundColor3 = Color3.fromRGB(60, 35, 35)}, self.theme.animation.fast)
        else
            self:tween(input, {BackgroundColor3 = self.theme.colors.surface}, self.theme.animation.fast)
        end
    end
    
    function input:setValue(value: string)
        input.Text = value
    end
    
    return input
end
```

### Modal/Dialog Component

```lua
function UIBuilder:modal(props: ModalProps): {Frame, Frame}
    local screenGui = InstanceUtils.create("ScreenGui", {
        Name = "Modal_" .. (props.id or "Modal"),
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = props.displayOrder or 100,
        IgnoreGuiInset = true
    })
    
    -- Backdrop
    local backdrop = InstanceUtils.create("Frame", {
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundColor3 = Color3.fromRGB(0, 0, 0),
        BackgroundTransparency = 0.5,
        BackgroundTransparency = 1, -- Start invisible for animation
        ZIndex = 1
    }, {screenGui})
    
    -- Modal container
    local container = InstanceUtils.create("Frame", {
        Size = props.size or UDim2.new(0, 400, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Position = UDim2.new(0.5, 0, 0.5, 0),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = self.theme.colors.surface,
        BackgroundTransparency = 1, -- Start invisible for animation
        ZIndex = 2
    }, {screenGui})
    
    -- Animation
    self:tween(backdrop, {BackgroundTransparency = 0.5}, self.theme.animation.fast)
    self:tween(container, {BackgroundTransparency = 0}, self.theme.animation.fast)
    container.Position = UDim2.new(0.5, 0, 0.5, 20)
    self:tween(container, {Position = UDim2.new(0.5, 0, 0.5, 0)}, self.theme.animation.normal, Enum.EasingStyle.Back)
    
    -- Close on backdrop click
    if props.closeOnBackdrop ~= false then
        backdrop.MouseButton1Click:Connect(function()
            self:closeModal(screenGui, backdrop, container)
        end)
    end
    
    -- Content
    if props.title then
        InstanceUtils.create("TextLabel", {
            Size = UDim2.new(1, -40, 0, 30),
            Position = UDim2.new(0, 20, 0, 20),
            Text = props.title,
            TextSize = 20,
            TextColor3 = self.theme.colors.text,
            Font = self.theme.fonts.heading,
            TextXAlignment = Enum.TextXAlignment.Left,
            BackgroundTransparency = 1,
            ZIndex = 3
        }, {container})
    end
    
    if props.content then
        InstanceUtils.create("TextLabel", {
            Size = UDim2.new(1, -40, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Position = UDim2.new(0, 20, 0, props.title and 55 or 20),
            Text = props.content,
            TextSize = 14,
            TextColor3 = self.theme.colors.textMuted,
            Font = self.theme.fonts.body,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextWrapped = true,
            BackgroundTransparency = 1,
            ZIndex = 3
        }, {container})
    end
    
    -- Actions
    if props.actions and #props.actions > 0 then
        local actionContainer = InstanceUtils.create("Frame", {
            Size = UDim2.new(1, -40, 0, 44),
            Position = UDim2.new(0, 20, 1, -60),
            BackgroundTransparency = 1,
            ZIndex = 3
        }, {container})
        
        self:horizontalLayout({HorizontalAlignment = Enum.HorizontalAlignment.Right})
        
        for i, action in ipairs(props.actions) do
            local btn = self:button({
                text = action.text,
                variant = action.variant or (i == #props.actions and "primary" or "secondary"),
                size = UDim2.new(0, 100, 0, 36),
                onClick = function()
                    if action.onClick then action.onClick() end
                    if action.closeOnClick ~= false then
                        self:closeModal(screenGui, backdrop, container)
                    end
                end,
                layoutOrder = i
            }, {actionContainer})
        end
    end
    
    local function close()
        self:closeModal(screenGui, backdrop, container)
        if props.onClose then props.onClose() end
    end
    
    return screenGui, close
end

function UIBuilder:closeModal(screenGui: ScreenGui, backdrop: Frame, container: Frame)
    self:tween(backdrop, {BackgroundTransparency = 1}, self.theme.animation.fast)
    self:tween(container, {BackgroundTransparency = 1, Position = UDim2.new(0.5, 0, 0.5, -20)}, self.theme.animation.fast)
    
    task.delay(self.theme.animation.fast + 0.05, function()
        screenGui:Destroy()
    end)
end
```

### Toast/Notification Component

```lua
function UIBuilder:toast(props: ToastProps): Frame
    local screenGui = InstanceUtils.create("ScreenGui", {
        Name = "ToastContainer",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 200,
        IgnoreGuiInset = true
    })
    
    local container = InstanceUtils.create("Frame", {
        Size = UDim2.new(1, -40, 1, -40),
        Position = UDim2.new(0, 20, 1, -20),
        AnchorPoint = Vector2.new(0, 1),
        BackgroundTransparency = 1
    }, {screenGui})
    
    self:verticalLayout({VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 8)})
    
    local function showToast(message: string, type: "info" | "success" | "warning" | "error")
        local colors = {
            info = self.theme.colors.primary,
            success = self.theme.colors.success,
            warning = self.theme.colors.warning,
            error = self.theme.colors.danger
        }
        
        local icons = {
            info = "ℹ️",
            success = "✅",
            warning = "⚠️",
            error = "❌"
        }
        
        local toast = InstanceUtils.create("Frame", {
            Size = UDim2.new(0, 0, 0, 48),
            AutomaticSize = Enum.AutomaticSize.X,
            BackgroundColor3 = self.theme.colors.surface,
            BackgroundTransparency = 1,
            ZIndex = 2
        }, {container})
        
        InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, self.theme.radius.md)}, {toast})
        
        -- Shadow
        InstanceUtils.create("ImageLabel", {
            Size = UDim2.new(1, 16, 1, 16),
            Position = UDim2.new(0, -8, 0, -8),
            BackgroundTransparency = 1,
            Image = "rbxassetid://1316045217",
            ImageColor3 = Color3.fromRGB(0, 0, 0),
            ImageTransparency = 0.7,
            ScaleType = Enum.ScaleType.Slice,
            SliceCenter = Rect.new(10, 10, 118, 118),
            ZIndex = 1
        }, {toast})
        
        -- Icon
        InstanceUtils.create("TextLabel", {
            Size = UDim2.new(0, 24, 0, 24),
            Position = UDim2.new(0, 12, 0.5, -12),
            Text = icons[type],
            TextSize = 18,
            BackgroundTransparency = 1,
            ZIndex = 3
        }, {toast})
        
        -- Message
        InstanceUtils.create("TextLabel", {
            Size = UDim2.new(0, 0, 1, 0),
            AutomaticSize = Enum.AutomaticSize.X,
            Position = UDim2.new(0, 40, 0, 0),
            Text = message,
            TextSize = 14,
            TextColor3 = self.theme.colors.text,
            Font = self.theme.fonts.body,
            TextXAlignment = Enum.TextXAlignment.Left,
            BackgroundTransparency = 1,
            ZIndex = 3
        }, {toast})
        
        -- Accent bar
        InstanceUtils.create("Frame", {
            Size = UDim2.new(0, 4, 1, 0),
            BackgroundColor3 = colors[type],
            BorderSizePixel = 0,
            ZIndex = 3
        }, {toast})
        
        InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, self.theme.radius.md)}, {toast})
        
        -- Animate in
        toast.Size = UDim2.new(0, 0, 0, 48)
        self:tween(toast, {Size = UDim2.new(0, 300, 0, 48), BackgroundTransparency = 0}, self.theme.animation.normal, Enum.EasingStyle.Back)
        
        -- Auto dismiss
        task.delay(props.duration or 4, function()
            self:tween(toast, {Size = UDim2.new(0, 0, 0, 48), BackgroundTransparency = 1}, self.theme.animation.fast)
            task.wait(self.theme.animation.fast)
            toast:Destroy()
        end)
    end
    
    return screenGui, showToast
end
```

## Theme System

```lua
function UIBuilder:setTheme(theme: Theme)
    self.theme = theme
    -- Update existing components
    for _, component in pairs(self.components) do
        self:applyThemeDefaults(component, component.ClassName)
    end
end

function UIBuilder:getColor(name: string): Color3
    return self.theme.colors[name] or self.theme.colors.text
end

function UIBuilder:lightenColor(color: Color3, amount: number?): Color3
    amount = amount or 0.1
    return Color3.new(
        math.min(1, color.R + amount),
        math.min(1, color.G + amount),
        math.min(1, color.B + amount)
    )
end

function UIBuilder:darkenColor(color: Color3, amount: number?): Color3
    amount = amount or 0.1
    return Color3.new(
        math.max(0, color.R - amount),
        math.max(0, color.G - amount),
        math.max(0, color.B - amount)
    )
end

function UIBuilder:createThemeOverrides(overrides: Partial<Theme>): Theme
    return {
        colors = merge(self.theme.colors, overrides.colors or {}),
        fonts = merge(self.theme.fonts, overrides.fonts or {}),
        spacing = merge(self.theme.spacing, overrides.spacing or {}),
        radius = merge(self.theme.radius, overrides.radius or {}),
        shadows = merge(self.theme.shadows, overrides.shadows or {}),
        animation = merge(self.theme.animation, overrides.animation or {})
    }
end
```

## Animation System

```lua
function UIBuilder:tween(instance: Instance, properties: {[string]: any}, duration: number?, easingStyle: Enum.EasingStyle?, easingDirection: Enum.EasingDirection?): Tween
    local TweenService = game:GetService("TweenService")
    local tweenInfo = TweenInfo.new(
        duration or self.theme.animation.normal,
        easingStyle or self.theme.animation.easing,
        easingDirection or self.theme.animation.easingDirection
    )
    local tween = TweenService:Create(instance, tweenInfo, properties)
    tween:Play()
    return tween
end

function UIBuilder:spring(instance: Instance, properties: {[string]: any}, dampingRatio: number?, frequency: number?)
    local TweenService = game:GetService("TweenService")
    local tweenInfo = TweenInfo.new(
        1 / (frequency or 2),
        Enum.EasingStyle.Quad,
        Enum.EasingDirection.Out,
        0,
        false,
        0,
        dampingRatio or 0.8
    )
    local tween = TweenService:Create(instance, tweenInfo, properties)
    tween:Play()
    return tween
end

function UIBuilder:pulse(instance: Instance, scale: number?, duration: number?)
    scale = scale or 1.05
    duration = duration or 0.5
    
    local originalSize = instance.Size
    local targetSize = UDim2.new(
        originalSize.X.Scale * scale, originalSize.X.Offset * scale,
        originalSize.Y.Scale * scale, originalSize.Y.Offset * scale
    )
    
    self:tween(instance, {Size = targetSize}, duration / 2)
    task.delay(duration / 2, function()
        self:tween(instance, {Size = originalSize}, duration / 2)
    end)
end

function UIBuilder:shake(instance: Instance, intensity: number?, duration: number?)
    intensity = intensity or 5
    duration = duration or 0.3
    
    local originalPos = instance.Position
    local startTime = tick()
    
    local conn
    conn = game:GetService("RunService").RenderStepped:Connect(function()
        local elapsed = tick() - startTime
        if elapsed >= duration then
            conn:Disconnect()
            instance.Position = originalPos
            return
        end
        
        local progress = elapsed / duration
        local decay = 1 - progress
        local offset = math.sin(elapsed * 50) * intensity * decay
        
        instance.Position = originalPos + UDim2.new(0, offset, 0, 0)
    end)
end
```

## Responsive Design

```lua
function UIBuilder:makeResponsive(instance: Instance, breakpoints: BreakpointConfig)
    local function update()
        local viewport = workspace.CurrentCamera.ViewportSize
        
        for breakpointName, config in pairs(breakpoints) do
            if viewport.X <= config.maxWidth then
                for prop, value in pairs(config.properties) do
                    instance[prop] = value
                end
                break
            end
        end
    end
    
    update()
    
    workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
    
    return update
end

UIBuilder.Breakpoints = {
    mobile = {maxWidth = 600},
    tablet = {maxWidth = 900},
    desktop = {maxWidth = 1200},
    wide = {maxWidth = math.huge}
}
```

## Configuration

```lua
type UIBuilderConfig = {
    theme: Theme?,
    defaultParent: Instance?,
    animationEnabled: boolean?
}

type Theme = {
    colors: {[string]: Color3},
    fonts: {[string]: Enum.Font},
    spacing: {[string]: number},
    radius: {[string]: number},
    shadows: {[string]: ShadowConfig},
    animation: AnimationConfig
}

type ShadowConfig = {
    offset: Vector2,
    blur: number,
    transparency: number
}

type AnimationConfig = {
    fast: number,
    normal: number,
    slow: number,
    easing: Enum.EasingStyle,
    easingDirection: Enum.EasingDirection
}

type ButtonProps = {
    text: string?,
    size: UDim2?,
    variant: "primary" | "secondary" | "danger" | "ghost" | "outline"?,
    onClick: (() -> ())?,
    layoutOrder: number?,
    hoverEffect: boolean?,
    textSize: number?
}

type CardProps = {
    size: UDim2?,
    padding: number?,
    shadow: boolean?,
    layoutOrder: number?
}

type InputProps = {
    label: string?,
    placeholder: string?,
    value: string?,
    size: UDim2?,
    onChange: ((text: string, enterPressed: boolean) -> ())?,
    onFocus: (() -> ())?,
    clearOnFocus: boolean?,
    layoutOrder: number?
}

type ModalProps = {
    id: string?,
    title: string?,
    content: string?,
    size: UDim2?,
    actions: {{text: string, variant: string?, onClick: (() -> ())?, closeOnClick: boolean?}}?,
    closeOnBackdrop: boolean?,
    displayOrder: number?,
    onClose: (() -> ())?
}

type ToastProps = {
    duration: number?
}

type BreakpointConfig = {
    [string]: {maxWidth: number, properties: {[string]: any}}
}

type ComponentProps = {
    id: string?,
    [string]: any
}

type LayoutProps = {
    [string]: any
}

type PaddingProps = {
    [string]: any
}
```

## Usage Example

```lua
local UIBuilder = require(path.to.UIBuilder)

local builder = UIBuilder.new({
    theme = UIBuilder.DefaultTheme
})

-- Create a main menu
local screenGui = InstanceUtils.create("ScreenGui", {
    Name = "MainMenu",
    ResetOnSpawn = false,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling
})

local mainFrame = builder:card({
    size = UDim2.new(0, 400, 0, 0),
    padding = 24
}, {screenGui})

mainFrame.Position = UDim2.new(0.5, -200, 0.5, 0)
mainFrame.AnchorPoint = Vector2.new(0.5, 0.5)

-- Title
InstanceUtils.create("TextLabel", {
    Size = UDim2.new(1, 0, 0, 40),
    Text = "GhostCode",
    TextSize = 28,
    TextColor3 = builder.theme.colors.primary,
    Font = builder.theme.fonts.heading,
    BackgroundTransparency = 1,
    LayoutOrder = 1
}, {mainFrame})

-- Subtitle
InstanceUtils.create("TextLabel", {
    Size = UDim2.new(1, 0, 0, 24),
    Text = "Autonomous AI for Roblox",
    TextSize = 14,
    TextColor3 = builder.theme.colors.textMuted,
    Font = builder.theme.fonts.body,
    BackgroundTransparency = 1,
    LayoutOrder = 2
}, {mainFrame})

-- Divider
InstanceUtils.create("Frame", {
    Size = UDim2.new(1, 0, 0, 1),
    BackgroundColor3 = builder.theme.colors.border,
    BackgroundTransparency = 0.5,
    LayoutOrder = 3
}, {mainFrame})

-- Buttons
local actions = {
    {text = "Start", variant = "primary", onClick = function() print("Start clicked") end},
    {text = "Settings", variant = "secondary", onClick = function() print("Settings clicked") end},
    {text = "Exit", variant = "danger", onClick = function() print("Exit clicked") end}
}

for i, action in ipairs(actions) do
    builder:button({
        text = action.text,
        variant = action.variant,
        size = UDim2.new(1, 0, 0, 44),
        onClick = action.onClick,
        layoutOrder = 3 + i
    }, {mainFrame})
end

-- Status indicator
local statusFrame = InstanceUtils.create("Frame", {
    Size = UDim2.new(1, 0, 0, 32),
    BackgroundColor3 = builder.theme.colors.success,
    BackgroundTransparency = 0.9,
    LayoutOrder = 7
}, {mainFrame})

InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, builder.theme.radius.md)}, {statusFrame})

InstanceUtils.create("TextLabel", {
    Size = UDim2.new(1, -16, 1, 0),
    Position = UDim2.new(0, 12, 0, 0),
    Text = "● Ready",
    TextSize = 13,
    TextColor3 = builder.theme.colors.success,
    Font = builder.theme.fonts.mono,
    TextXAlignment = Enum.TextXAlignment.Left,
    BackgroundTransparency = 1
}, {statusFrame})

screenGui.Parent = game:GetService("StarterGui")

-- Toast notifications
local _, showToast = builder:toast({duration = 3})
showToast("GhostCode initialized!", "success")
task.wait(1)
showToast("Scanning for vulnerabilities...", "info")
```