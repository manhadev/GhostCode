# Roblox Advanced GUI Skill

## Overview
This skill covers production-grade Roblox GUI systems including themes, draggable windows, animated dropdowns, bounding boxes with snap guides, virtualized explorers, undo/redo, schema-driven properties, and Gui2Lua export.

## Core Architecture

```lua
-- Three shared tables
local UI = {}      -- GuiObject references
local State = {}   -- Runtime state, themes, history
local F = {}       -- Functions

-- Root ScreenGui
UI.ScreenGui = Instance.new("ScreenGui")
UI.ScreenGui.Name = "GuiBuilderTool"
UI.ScreenGui.IgnoreGuiInset = true
UI.ScreenGui.DisplayOrder = 1000
UI.ScreenGui.ResetOnSpawn = false
UI.ScreenGui.Parent = game:GetService("CoreGui")
```

## Theme System

```lua
State.THEMES = {
    Dark = {
        Background = Color3.fromRGB(30, 30, 35),
        Surface = Color3.fromRGB(40, 40, 45),
        Primary = Color3.fromRGB(0, 170, 127),
        Text = Color3.fromRGB(255, 255, 255),
        TextMuted = Color3.fromRGB(150, 150, 160),
        Border = Color3.fromRGB(60, 60, 70),
        Hover = Color3.fromRGB(50, 50, 55),
    },
    Light = {
        Background = Color3.fromRGB(245, 245, 250),
        Surface = Color3.fromRGB(255, 255, 255),
        Primary = Color3.fromRGB(0, 120, 90),
        Text = Color3.fromRGB(30, 30, 30),
        TextMuted = Color3.fromRGB(100, 100, 110),
        Border = Color3.fromRGB(200, 200, 210),
        Hover = Color3.fromRGB(235, 235, 240),
    }
}

State.currentTheme = "Dark"

function F.applyTheme()
    local theme = State.THEMES[State.currentTheme]
    for _, window in pairs(UI.Windows or {}) do
        window.BackgroundColor3 = theme.Surface
        -- Apply to all children...
    end
end
```

## Draggable Windows

```lua
function F.makeDraggable(window: Frame, handle: TextButton)
    local dragging = false
    local dragStart, startPos
    
    handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            dragStart = input.Position
            startPos = window.Position
        end
    end)
    
    game:GetService("UserInputService").InputChanged:Connect(function(input)
        if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
            local delta = input.Position - dragStart
            window.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
        end
    end)
    
    game:GetService("UserInputService").InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = false
        end
    end)
end
```

## Animated Dropdowns

```lua
State.activeDropdown = nil

function F.createDropdown(button: TextButton, options: {string}, onSelect: (string) -> ())
    local dropdown = Instance.new("Frame")
    dropdown.Name = "Dropdown"
    dropdown.Size = UDim2.new(0, button.AbsoluteSize.X, 0, 0)
    dropdown.Position = UDim2.new(0, 0, 1, 2)
    dropdown.BackgroundColor3 = State.THEMES[State.currentTheme].Surface
    dropdown.ClipsDescendants = true
    dropdown.Visible = false
    dropdown.Parent = button
    
    local layout = Instance.new("UIListLayout")
    layout.Parent = dropdown
    
    for _, option in ipairs(options) do
        local optBtn = Instance.new("TextButton")
        optBtn.Size = UDim2.new(1, 0, 0, 30)
        optBtn.Text = option
        optBtn.BackgroundTransparency = 1
        optBtn.TextColor3 = State.THEMES[State.currentTheme].Text
        optBtn.Font = Enum.Font.Gotham
        optBtn.TextSize = 14
        optBtn.Parent = dropdown
        
        optBtn.MouseButton1Click:Connect(function()
            onSelect(option)
            F.closeDropdown()
        end)
        
        optBtn.MouseEnter:Connect(function()
            optBtn.BackgroundTransparency = 0.9
        end)
        optBtn.MouseLeave:Connect(function()
            optBtn.BackgroundTransparency = 1
        end)
    end
    
    button.MouseButton1Click:Connect(function()
        if State.activeDropdown == dropdown then
            F.closeDropdown()
        else
            F.openDropdown(dropdown)
        end
    end)
end

function F.openDropdown(dropdown: Frame)
    if State.activeDropdown then
        F.closeDropdown()
    end
    
    State.activeDropdown = dropdown
    dropdown.Visible = true
    
    -- Animate
    local targetHeight = dropdown.UIListLayout.AbsoluteContentSize.Y
    dropdown.Size = UDim2.new(dropdown.Size.X.Scale, dropdown.Size.X.Offset, 0, 0)
    
    game:GetService("TweenService"):Create(dropdown, TweenInfo.new(0.2, Enum.EasingStyle.Quad), {
        Size = UDim2.new(dropdown.Size.X.Scale, dropdown.Size.X.Offset, 0, targetHeight)
    }):Play()
end

function F.closeDropdown()
    if State.activeDropdown then
        game:GetService("TweenService"):Create(State.activeDropdown, TweenInfo.new(0.15), {
            Size = UDim2.new(State.activeDropdown.Size.X.Scale, State.activeDropdown.Size.X.Offset, 0, 0)
        }):Play()
        
        task.delay(0.15, function()
            if State.activeDropdown then
                State.activeDropdown.Visible = false
            end
        end)
        
        State.activeDropdown = nil
    end
end
```

## Bounding Box + Snap Guides

```lua
function F.createBoundingBox(instance: GuiObject): Frame
    local box = Instance.new("Frame")
    box.Name = "__BoundingBox_" .. instance:GetDebugId()
    box.BackgroundTransparency = 1
    box.Size = UDim2.new(1, 0, 1, 0)
    box.Position = UDim2.new(0, 0, 0, 0)
    box.ZIndex = instance.ZIndex + 100
    box.Parent = instance.Parent
    
    -- 8 handles
    local handlePositions = {
        TL = UDim2.new(0, -4, 0, -4),
        TR = UDim2.new(1, 0, 0, -4),
        BL = UDim2.new(0, -4, 1, 0),
        BR = UDim2.new(1, 0, 1, 0),
        T = UDim2.new(0.5, -4, 0, -4),
        B = UDim2.new(0.5, -4, 1, 0),
        L = UDim2.new(0, -4, 0.5, -4),
        R = UDim2.new(1, 0, 0.5, -4)
    }
    
    for name, pos in pairs(handlePositions) do
        local handle = Instance.new("Frame")
        handle.Name = "Handle_" .. name
        handle.Size = UDim2.new(0, 8, 0, 8)
        handle.Position = pos
        handle.AnchorPoint = Vector2.new(0.5, 0.5)
        handle.BackgroundColor3 = Color3.fromRGB(0, 170, 255)
        handle.BorderSizePixel = 1
        handle.BorderColor3 = Color3.fromRGB(255, 255, 255)
        handle.ZIndex = box.ZIndex + 1
        handle.Parent = box
        
        F.makeHandleResizable(handle, instance, name)
    end
    
    return box
end

function F.snapToGuides(instance: GuiObject)
    local parent = instance.Parent
    if not parent then return end
    
    local inset = F.getInsetCorrection()
    local snapThreshold = 6
    local guides = {}
    
    -- Check against parent edges/center
    local function addGuide(pos, axis, label)
        table.insert(guides, {position = pos, axis = axis, label = label})
    end
    
    addGuide(0, "X", "Parent Left")
    addGuide(parent.AbsoluteSize.X, "X", "Parent Right")
    addGuide(parent.AbsoluteSize.X / 2, "X", "Parent Center X")
    addGuide(0, "Y", "Parent Top")
    addGuide(parent.AbsoluteSize.Y, "Y", "Parent Bottom")
    addGuide(parent.AbsoluteSize.Y / 2, "Y", "Parent Center Y")
    
    -- Check against siblings
    for _, sibling in ipairs(parent:GetChildren()) do
        if sibling ~= instance and sibling:IsA("GuiObject") then
            addGuide(sibling.AbsolutePosition.X - parent.AbsolutePosition.X, "X", "Sibling Left")
            addGuide(sibling.AbsolutePosition.X + sibling.AbsoluteSize.X - parent.AbsolutePosition.X, "X", "Sibling Right")
            addGuide(sibling.AbsolutePosition.Y - parent.AbsolutePosition.Y, "Y", "Sibling Top")
            addGuide(sibling.AbsolutePosition.Y + sibling.AbsoluteSize.Y - parent.AbsolutePosition.Y, "Y", "Sibling Bottom")
        end
    end
    
    -- Apply snap
    for _, guide in ipairs(guides) do
        local instancePos = guide.axis == "X" and instance.Position.X.Offset or instance.Position.Y.Offset
        local diff = guide.position - instancePos
        
        if math.abs(diff) < snapThreshold then
            if guide.axis == "X" then
                instance.Position = UDim2.new(instance.Position.X.Scale, guide.position, instance.Position.Y.Scale, instance.Position.Y.Offset)
            else
                instance.Position = UDim2.new(instance.Position.X.Scale, instance.Position.X.Offset, instance.Position.Y.Scale, guide.position)
            end
            
            -- Show magenta alignment line
            F.showSnapGuide(guide)
        end
    end
end

function F.getInsetCorrection(): Vector2
    local guiService = game:GetService("GuiService")
    local inset = guiService:GetGuiInset()
    return Vector2.new(inset.X, inset.Y)
end
```

## Virtualized Explorer

```lua
State.EXPLORER_ROW_H = 24
State.explorerRows = {}

function F.createExplorer(parent: Frame, rootInstance: Instance)
    local scrollFrame = Instance.new("ScrollingFrame")
    scrollFrame.Size = UDim2.new(1, 0, 1, 0)
    scrollFrame.BackgroundTransparency = 1
    scrollFrame.ScrollBarThickness = 6
    scrollFrame.CanvasSize = UDim2.new(0, 0, 0, 0)
    scrollFrame.AutomaticCanvasSize = Enum.AutomaticCanvasSize.Y
    scrollFrame.Parent = parent
    
    local layout = Instance.new("UIListLayout")
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Padding = UDim.new(0, 1)
    layout.Parent = scrollFrame
    
    -- Row pool
    local function getRow()
        for _, row in ipairs(State.explorerRows) do
            if not row.inUse then
                row.inUse = true
                return row.frame
            end
        end
        
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, State.EXPLORER_ROW_H)
        row.BackgroundTransparency = 1
        
        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, -8, 1, 0)
        label.Position = UDim2.new(0, 8, 0, 0)
        label.BackgroundTransparency = 1
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.Font = Enum.Font.Gotham
        label.TextSize = 13
        label.TextColor3 = Color3.fromRGB(220, 220, 220)
        label.Parent = row
        
        local expandBtn = Instance.new("TextButton")
        expandBtn.Size = UDim2.new(0, 16, 0, 16)
        expandBtn.Position = UDim2.new(0, -20, 0, 4)
        expandBtn.Text = "▶"
        expandBtn.BackgroundTransparency = 1
        expandBtn.TextColor3 = Color3.fromRGB(150, 150, 150)
        expandBtn.Font = Enum.Font.Gotham
        expandBtn.TextSize = 12
        expandBtn.Parent = row
        
        table.insert(State.explorerRows, {frame = row, inUse = true, instance = nil, expanded = false})
        return row
    end
    
    local function populate(instance: Instance, depth: number)
        local row = getRow()
        row.instance = instance
        row.depth = depth
        
        local label = row:FindFirstChild("TextLabel")
        label.Text = string.rep("  ", depth) .. instance.Name .. " (" .. instance.ClassName .. ")"
        
        local expandBtn = row:FindFirstChild("TextButton")
        if #instance:GetChildren() > 0 then
            expandBtn.Visible = true
            expandBtn.Text = row.expanded and "▼" or "▶"
            expandBtn.MouseButton1Click:Connect(function()
                row.expanded = not row.expanded
                expandBtn.Text = row.expanded and "▼" or "▶"
                F.refreshExplorer()
            end)
        else
            expandBtn.Visible = false
        end
        
        row.Parent = scrollFrame
        row.LayoutOrder = #scrollFrame:GetChildren()
        
        if row.expanded then
            for _, child in ipairs(instance:GetChildren()) do
                populate(child, depth + 1)
            end
        end
    end
    
    F.refreshExplorer = function()
        -- Release all rows
        for _, rowData in ipairs(State.explorerRows) do
            rowData.inUse = false
            rowData.frame.Parent = nil
        end
        
        populate(rootInstance, 0)
    end
    
    F.refreshExplorer()
end
```

## Undo/Redo

```lua
State.undoStack = {}
State.redoStack = {}
State.maxHistory = 100

function F.recordAction(undoFn: () -> (), redoFn: () -> ())
    table.insert(State.undoStack, {undo = undoFn, redo = redoFn})
    
    if #State.undoStack > State.maxHistory then
        table.remove(State.undoStack, 1)
    end
    
    State.redoStack = {}
end

function F.undo()
    local action = table.remove(State.undoStack)
    if action then
        action.undo()
        table.insert(State.redoStack, action)
    end
end

function F.redo()
    local action = table.remove(State.redoStack)
    if action then
        action.redo()
        table.insert(State.undoStack, action)
    end
end

-- Example: Delete with undo
function F.deleteWithUndo(instance: Instance)
    local parent = instance.Parent
    local children = {}
    
    for _, child in ipairs(instance:GetChildren()) do
        table.insert(children, child)
    end
    
    F.recordAction(
        function() -- undo
            instance.Parent = parent
            for _, child in ipairs(children) do
                child.Parent = instance
            end
        end,
        function() -- redo
            instance.Parent = nil
        end
    )
    
    instance.Parent = nil
end
```

## Schema-Driven Properties

```lua
State.PROPERTY_SCHEMA = {
    {key = "Name", label = "Name", type = "string"},
    {key = "Size", label = "Size", type = "udim2"},
    {key = "Position", label = "Position", type = "udim2"},
    {key = "BackgroundColor3", label = "Background Color", type = "color"},
    {key = "BackgroundTransparency", label = "Transparency", type = "number", min = 0, max = 1},
    {key = "BorderSizePixel", label = "Border Size", type = "number", min = 0},
    {key = "Visible", label = "Visible", type = "bool"},
    {key = "ZIndex", label = "Z-Index", type = "number"},
    {key = "Text", label = "Text", type = "string", class = "TextLabel|TextButton|TextBox"},
    {key = "TextSize", label = "Text Size", type = "number", class = "TextLabel|TextButton|TextBox"},
    {key = "Font", label = "Font", type = "enum", enum = "Font", class = "TextLabel|TextButton|TextBox"},
    {key = "TextColor3", label = "Text Color", type = "color", class = "TextLabel|TextButton|TextBox"},
    {key = "Image", label = "Image", type = "string", class = "ImageLabel|ImageButton"},
    {key = "CanvasSize", label = "Canvas Size", type = "udim2", class = "ScrollingFrame"},
    {key = "ScrollBarThickness", label = "Scrollbar Thickness", type = "number", class = "ScrollingFrame"},
}

function F.createPropertyEditor(instance: Instance)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.new(1, 0, 1, 0)
    frame.BackgroundTransparency = 1
    
    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 4)
    layout.Parent = frame
    
    for _, prop in ipairs(State.PROPERTY_SCHEMA) do
        if prop.class and not instance:IsA(prop.class:gsub("|", "") ...) then continue end
        
        local value = instance[prop.key]
        if value == nil then continue end
        
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 24)
        row.BackgroundTransparency = 1
        row.Parent = frame
        
        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(0, 120, 1, 0)
        label.Text = prop.label
        label.TextSize = 12
        label.TextColor3 = Color3.fromRGB(180, 180, 180)
        label.Font = Enum.Font.Gotham
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.BackgroundTransparency = 1
        label.Parent = row
        
        local editor = F.createPropertyInput(prop.type, value, function(newValue)
            instance[prop.key] = newValue
        end)
        editor.Size = UDim2.new(1, -125, 1, 0)
        editor.Position = UDim2.new(0, 125, 0, 0)
        editor.Parent = row
    end
    
    return frame
end
```

## Gui2Lua Export

```lua
local EXPORTABLE_PROPS = {
    Frame = {"Name", "Size", "Position", "BackgroundColor3", "BackgroundTransparency", "BorderSizePixel", "BorderColor3", "Visible", "ZIndex", "ClipsDescendants", "Rotation", "AnchorPoint"},
    TextButton = {"Name", "Size", "Position", "BackgroundColor3", "BackgroundTransparency", "Text", "TextSize", "Font", "TextColor3", "TextXAlignment", "TextYAlignment", "AutoButtonColor", "Visible", "ZIndex"},
    TextLabel = {"Name", "Size", "Position", "Text", "TextSize", "Font", "TextColor3", "TextXAlignment", "TextYAlignment", "BackgroundTransparency", "Visible", "ZIndex"},
    ScrollingFrame = {"Name", "Size", "Position", "CanvasSize", "ScrollBarThickness", "BackgroundColor3", "BackgroundTransparency", "Visible", "ZIndex"},
    ScreenGui = {"Name", "ResetOnSpawn", "IgnoreGuiInset", "ZIndexBehavior", "DisplayOrder"},
}

function F.luaValue(value: any): string
    if typeof(value) == "string" then
        return string.format("%q", value)
    elseif typeof(value) == "EnumItem" then
        return "Enum." .. tostring(value.EnumType) .. "." .. value.Name
    elseif typeof(value) == "Color3" then
        return string.format("Color3.fromRGB(%d, %d, %d)", value.R * 255, value.G * 255, value.B * 255)
    elseif typeof(value) == "UDim2" then
        return string.format("UDim2.new(%f, %d, %f, %d)", value.X.Scale, value.X.Offset, value.Y.Scale, value.Y.Offset)
    elseif typeof(value) == "UDim" then
        return string.format("UDim.new(%f, %d)", value.Scale, value.Offset)
    elseif typeof(value) == "Vector2" then
        return string.format("Vector2.new(%f, %f)", value.X, value.Y)
    elseif typeof(value) == "NumberSequence" then
        local keypoints = {}
        for _, kp in ipairs(value.Keypoints) do
            table.insert(keypoints, string.format("NumberSequenceKeypoint.new(%f, %f, %f)", kp.Time, kp.Value, kp.Envelope))
        end
        return "NumberSequence.new({" .. table.concat(keypoints, ", ") .. "})"
    elseif typeof(value) == "ColorSequence" then
        local keypoints = {}
        for _, kp in ipairs(value.Keypoints) do
            table.insert(keypoints, string.format("ColorSequenceKeypoint.new(%f, %s)", kp.Time, F.luaValue(kp.Value)))
        end
        return "ColorSequence.new({" .. table.concat(keypoints, ", ") .. "})"
    elseif typeof(value) == "Rect" then
        return string.format("Rect.new(%d, %d, %d, %d)", value.Min.X, value.Min.Y, value.Max.X, value.Max.Y)
    else
        return tostring(value)
    end
end

function F.exportToLua(instance: Instance): string
    local lines = {"--[=[ Exported by GhostCode ]=]", "local G2L = {}"}
    local index = 0
    
    local function walk(inst: Instance, parentVar: string?)
        index += 1
        local varName = inst.ClassName .. "_" .. index
        
        table.insert(lines, string.format('G2L["%s"] = Instance.new("%s", %s)', varName, inst.ClassName, parentVar or "nil"))
        
        local props = EXPORTABLE_PROPS[inst.ClassName]
        if props then
            for _, prop in ipairs(props) do
                local value = inst[prop]
                if value ~= nil then
                    table.insert(lines, string.format('G2L["%s"].%s = %s', varName, prop, F.luaValue(value)))
                end
            end
        end
        
        for _, child in ipairs(inst:GetChildren()) do
            walk(child, varName)
        end
    end
    
    walk(instance)
    table.insert(lines, "return G2L[\"" .. instance.ClassName .. "_1\"]")
    
    return table.concat(lines, "\n")
end
```

## Responsive UIScale

```lua
function F.makeResponsive(window: Frame, baseHeight: number)
    local scale = Instance.new("UIScale")
    scale.Name = "__ResponsiveScale"
    scale.Parent = window
    
    local function updateScale()
        local viewport = workspace.CurrentCamera.ViewportSize
        local scaleValue = math.clamp(viewport.Y / baseHeight, 0.5, 2)
        scale.Scale = scaleValue
    end
    
    updateScale()
    workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
end
```

## Class Defaults + Icon Atlas

```lua
State.CLASS_DEFAULTS = {
    Frame = {
        Size = UDim2.new(0, 150, 0, 50),
        BackgroundColor3 = Color3.fromRGB(50, 50, 55),
        BorderSizePixel = 0
    },
    TextButton = {
        Size = UDim2.new(0, 150, 0, 36),
        BackgroundColor3 = Color3.fromRGB(0, 170, 127),
        Text = "Button",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        Font = Enum.Font.GothamSemibold,
        TextSize = 14,
        AutoButtonColor = true
    },
    TextLabel = {
        Size = UDim2.new(0, 200, 0, 30),
        Text = "Label",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        Font = Enum.Font.Gotham,
        TextSize = 14,
        BackgroundTransparency = 1
    },
    ScrollingFrame = {
        Size = UDim2.new(0, 300, 0, 200),
        CanvasSize = UDim2.new(0, 0, 0, 300),
        ScrollBarThickness = 8,
        BackgroundColor3 = Color3.fromRGB(35, 35, 40),
        BorderSizePixel = 0
    },
    ScreenGui = {
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    }
}

State.CLASS_ICON_ATLAS = "rbxassetid://1234567890" -- Icon atlas asset
```

## Settings Persistence

```lua
function F.saveSettings()
    local settings = {
        theme = State.currentTheme,
        windowPositions = {},
        windowSizes = {}
    }
    
    for _, window in pairs(UI.Windows or {}) do
        settings.windowPositions[window.Name] = {window.Position.X.Scale, window.Position.X.Offset, window.Position.Y.Scale, window.Position.Y.Offset}
        settings.windowSizes[window.Name] = {window.Size.X.Scale, window.Size.X.Offset, window.Size.Y.Scale, window.Size.Y.Offset}
    end
    
    game:GetService("HttpService"):JSONEncode(settings)
    -- Save to DataStore or file
end

function F.loadSettings()
    -- Load and apply
end
```

## References

- UI architecture → `roblox_modules_architecture`
- UI basics → `Skill_interface`
- Gui2Lua → `gui2lua`
- Property schema → `property-schema`