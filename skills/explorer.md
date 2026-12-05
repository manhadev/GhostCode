# Explorer Skill Reference

## Overview
The Explorer skill navigates, maps, and analyzes the entire Roblox DataModel. Provides tree visualization, instance search, property inspection, and serialization capabilities.

## Architecture

```lua
local Explorer = {}
Explorer.__index = Explorer

function Explorer.new(config: ExplorerConfig?)
    local self = setmetatable({}, Explorer)
    self.config = config or {}
    self.cache = {}
    self.logger = Logger.new("Explorer")
    return self
end
```

## DataModel Mapping

```lua
function Explorer:mapDataModel(root: Instance?): DataModelMap
    root = root or game
    local map = {
        root = root,
        instances = {},
        hierarchy = {},
        byClass = {},
        byName = {},
        paths = {},
        stats = {total = 0, byClass = {}}
    }
    
    local function traverse(instance: Instance, depth: number, path: string)
        map.stats.total += 1
        
        local className = instance.ClassName
        map.byClass[className] = map.byClass[className] or {}
        table.insert(map.byClass[className], instance)
        map.stats.byClass[className] = (map.stats.byClass[className] or 0) + 1
        
        map.byName[instance.Name] = map.byName[instance.Name] or {}
        table.insert(map.byName[instance.Name], instance)
        
        map.paths[instance] = path
        map.instances[instance] = {
            instance = instance,
            className = className,
            name = instance.Name,
            path = path,
            depth = depth,
            parent = instance.Parent,
            children = {},
            properties = self:getProperties(instance),
            attributes = instance:GetAttributes(),
            tags = instance:GetTags()
        }
        
        if instance.Parent then
            local parentData = map.instances[instance.Parent]
            if parentData then
                table.insert(parentData.children, instance)
            end
        end
        
        for _, child in ipairs(instance:GetChildren()) do
            traverse(child, depth + 1, path .. "." .. child.Name)
        end
    end
    
    traverse(root, 0, root:GetFullName())
    self.cache[root] = map
    return map
end

function Explorer:getProperties(instance: Instance): {[string]: any}
    local props = {}
    local success, members = pcall(function()
        return instance:GetProperties()
    end)
    
    if success and members then
        for _, member in ipairs(members) do
            if member.Value ~= nil and member.Value ~= "" then
                props[member.Name] = member.Value
            end
        end
    end
    
    return props
end
```

## Search & Query

```lua
function Explorer:find(query: ExplorerQuery): {Instance}
    local map = self.cache[game] or self:mapDataModel()
    local results = {}
    
    for _, data in pairs(map.instances) do
        if self:matchesQuery(data, query) then
            table.insert(results, data.instance)
        end
    end
    
    return results
end

function Explorer:matchesQuery(data: InstanceData, query: ExplorerQuery): boolean
    if query.className and data.className ~= query.className then
        return false
    end
    
    if query.name then
        if query.exactName and data.name ~= query.name then return false end
        if not query.exactName and not data.name:lower():find(query.name:lower()) then return false end
    end
    
    if query.path and not data.path:lower():find(query.path:lower()) then return false end
    
    if query.hasProperty then
        if data.properties[query.hasProperty] == nil then return false end
        if query.propertyValue and data.properties[query.hasProperty] ~= query.propertyValue then return false end
    end
    
    if query.hasAttribute then
        if data.attributes[query.hasAttribute] == nil then return false end
        if query.attributeValue and data.attributes[query.hasAttribute] ~= query.attributeValue then return false end
    end
    
    if query.hasTag and not table.find(data.tags, query.hasTag) then return false end
    
    if query.depth and data.depth ~= query.depth then return false end
    if query.maxDepth and data.depth > query.maxDepth then return false end
    
    if query.parent then
        if not data.parent or data.parent ~= query.parent then return false end
    end
    
    if query.customFilter and not query.customFilter(data.instance) then return false end
    
    return true
end

function Explorer:findFirst(query: ExplorerQuery): Instance?
    local results = self:find(query)
    return results[1]
end

function Explorer:findByClass(className: string): {Instance}
    local map = self.cache[game] or self:mapDataModel()
    return map.byClass[className] or {}
end

function Explorer:findByName(name: string, exact: boolean?): {Instance}
    local map = self.cache[game] or self:mapDataModel()
    if exact then
        return map.byName[name] or {}
    end
    
    local results = {}
    for n, instances in pairs(map.byName) do
        if n:lower():find(name:lower()) then
            for _, inst in ipairs(instances) do
                table.insert(results, inst)
            end
        end
    end
    return results
end

function Explorer:findByPath(path: string): Instance?
    local map = self.cache[game] or self:mapDataModel()
    for _, data in pairs(map.instances) do
        if data.path == path then
            return data.instance
        end
    end
end
```

## Tree Visualization

```lua
function Explorer:getTree(root: Instance?, maxDepth: number?): TreeNode
    root = root or game
    maxDepth = maxDepth or 5
    
    local function buildNode(instance: Instance, depth: number): TreeNode
        if depth > maxDepth then return nil end
        
        local children = {}
        for _, child in ipairs(instance:GetChildren()) do
            local node = buildNode(child, depth + 1)
            if node then table.insert(children, node) end
        end
        
        return {
            instance = instance,
            name = instance.Name,
            className = instance.ClassName,
            depth = depth,
            path = InstanceSearch.getPath(instance),
            childCount = #instance:GetChildren(),
            children = children,
            isExpanded = depth < 2
        }
    end
    
    return buildNode(root, 0)
end

function Explorer:printTree(root: Instance?, maxDepth: number?, filter: (Instance) -> boolean?)
    root = root or game
    maxDepth = maxDepth or 5
    
    local function printNode(instance: Instance, depth: number, prefix: string)
        if depth > maxDepth then return end
        if filter and not filter(instance) then return end
        
        local marker = #instance:GetChildren() > 0 and "▼ " or "  "
        print(prefix .. marker .. instance.Name .. " (" .. instance.ClassName .. ")")
        
        local children = instance:GetChildren()
        for i, child in ipairs(children) do
            local isLast = i == #children
            local childPrefix = prefix .. (isLast and "    " or "│   ")
            printNode(child, depth + 1, childPrefix)
        end
    end
    
    printNode(root, 0, "")
end
```

## Property Inspection

```lua
function Explorer:inspect(instance: Instance): InspectionResult
    return {
        instance = instance,
        path = InstanceSearch.getPath(instance),
        className = instance.ClassName,
        name = instance.Name,
        properties = self:getProperties(instance),
        attributes = instance:GetAttributes(),
        tags = instance:GetTags(),
        children = instance:GetChildren(),
        childCount = #instance:GetChildren(),
        parent = instance.Parent,
        ancestors = self:getAncestors(instance),
        descendants = instance:GetDescendants(),
        descendantCount = #instance:GetDescendants(),
        memoryUsage = self:estimateMemory(instance)
    }
end

function Explorer:getAncestors(instance: Instance): {Instance}
    local ancestors = {}
    local current = instance.Parent
    while current and current ~= game do
        table.insert(ancestors, 1, current)
        current = current.Parent
    end
    table.insert(ancestors, 1, game)
    return ancestors
end

function Explorer:estimateMemory(instance: Instance): MemoryEstimate
    -- Rough estimation based on instance type and properties
    local baseSizes = {
        Part = 1024,
        MeshPart = 2048,
        UnionOperation = 4096,
        Script = 512,
        LocalScript = 512,
        ModuleScript = 1024,
        Frame = 256,
        TextLabel = 512,
        ImageLabel = 1024,
        ScreenGui = 1024,
        RemoteEvent = 256,
        RemoteFunction = 256,
        Folder = 128,
        Model = 256,
        Tool = 1024,
        Sound = 2048,
        Animation = 1024,
    }
    
    local base = baseSizes[instance.ClassName] or 256
    local propSize = 0
    for _, v in pairs(self:getProperties(instance)) do
        propSize += #tostring(v)
    end
    local attrSize = 0
    for _, v in pairs(instance:GetAttributes()) do
        attrSize += #tostring(v)
    end
    
    return {
        estimated = base + propSize + attrSize,
        base = base,
        properties = propSize,
        attributes = attrSize,
        unit = "bytes"
    }
end
```

## Serialization

```lua
function Explorer:serialize(instance: Instance, options: SerializeOptions?): string
    options = options or {}
    options.maxDepth = options.maxDepth or 10
    options.includeProperties = options.includeProperties ~= false
    options.includeAttributes = options.includeAttributes ~= false
    options.includeChildren = options.includeChildren ~= false
    options.filter = options.filter
    
    local function serializeNode(inst: Instance, depth: number): string
        if depth > options.maxDepth then return "" end
        if options.filter and not options.filter(inst) then return "" end
        
        local lines = {}
        local indent = string.rep("  ", depth)
        
        table.insert(lines, indent .. inst.ClassName .. " " .. inst.Name)
        
        if options.includeProperties then
            local props = self:getProperties(inst)
            for name, value in pairs(props) do
                if not self:isDefaultProperty(inst, name, value) then
                    table.insert(lines, indent .. "  " .. name .. " = " .. self:valueToString(value))
                end
            end
        end
        
        if options.includeAttributes then
            local attrs = inst:GetAttributes()
            for name, value in pairs(attrs) do
                table.insert(lines, indent .. "  @" .. name .. " = " .. self:valueToString(value))
            end
        end
        
        if options.includeChildren then
            for _, child in ipairs(inst:GetChildren()) do
                local childStr = serializeNode(child, depth + 1)
                if childStr ~= "" then
                    table.insert(lines, childStr)
                end
            end
        end
        
        return table.concat(lines, "\n")
    end
    
    return serializeNode(instance, 0)
end

function Explorer:valueToString(value: any): string
    local t = type(value)
    if t == "string" then
        return string.format("%q", value)
    elseif t == "table" then
        if value.X and value.Y and value.Z then
            return string.format("Vector3.new(%s, %s, %s)", value.X, value.Y, value.Z)
        elseif value.X and value.Y then
            return string.format("Vector2.new(%s, %s)", value.X, value.Y)
        elseif value.R and value.G and value.B then
            return string.format("Color3.new(%s, %s, %s)", value.R, value.G, value.B)
        elseif value.Scale and value.Offset then
            return string.format("UDim.new(%s, %s)", value.Scale, value.Offset)
        else
            return "{...}"
        end
    else
        return tostring(value)
    end
end

function Explorer:isDefaultProperty(instance: Instance, name: string, value: any): boolean
    -- Simplified - in practice would compare to default instance
    local defaults = {
        Name = instance.Name,
        ClassName = instance.ClassName,
        Parent = instance.Parent,
        Archived = false,
    }
    return defaults[name] == value
end
```

## Change Tracking

```lua
function Explorer:startTracking(root: Instance?, interval: number?): Tracker
    root = root or game
    interval = interval or 1
    
    local tracker = {
        root = root,
        interval = interval,
        running = false,
        snapshots = {},
        callbacks = {},
        lastSnapshot = nil
    }
    
    function tracker:start()
        self.running = true
        self.lastSnapshot = Explorer:captureSnapshot(root)
        
        task.spawn(function()
            while self.running do
                task.wait(self.interval)
                if not self.running then break end
                
                local current = Explorer:captureSnapshot(root)
                local changes = self:diff(self.lastSnapshot, current)
                
                if #changes > 0 then
                    for _, cb in ipairs(self.callbacks) do
                        cb(changes)
                    end
                end
                
                self.lastSnapshot = current
            end
        end)
    end
    
    function tracker:stop()
        self.running = false
    end
    
    function tracker:onChange(callback: (changes: {Change}) -> ())
        table.insert(self.callbacks, callback)
    end
    
    function tracker:captureSnapshot(root: Instance): Snapshot
        local snapshot = {}
        local function capture(inst: Instance)
            snapshot[inst] = {
                name = inst.Name,
                parent = inst.Parent,
                properties = Explorer.getProperties(inst),
                children = {}
            }
            for _, child in ipairs(inst:GetChildren()) do
                capture(child)
            end
        end
        capture(root)
        return snapshot
    end
    
    function tracker:diff(old: Snapshot, new: Snapshot): {Change}
        local changes = {}
        
        -- Check for added/removed/modified
        for inst, data in pairs(new) do
            if not old[inst] then
                table.insert(changes, {type = "ADDED", instance = inst, data = data})
            else
                local oldData = old[inst]
                if data.parent ~= oldData.parent then
                    table.insert(changes, {type = "REPARENTED", instance = inst, oldParent = oldData.parent, newParent = data.parent})
                end
                if data.name ~= oldData.name then
                    table.insert(changes, {type = "RENAMED", instance = inst, oldName = oldData.name, newName = data.name})
                end
                -- Property changes
                for prop, value in pairs(data.properties) do
                    if oldData.properties[prop] ~= value then
                        table.insert(changes, {type = "PROPERTY_CHANGED", instance = inst, property = prop, oldValue = oldData.properties[prop], newValue = value})
                    end
                end
            end
        end
        
        for inst, data in pairs(old) do
            if not new[inst] then
                table.insert(changes, {type = "REMOVED", instance = inst, data = data})
            end
        end
        
        return changes
    end
    
    return tracker
end
```

## UI Integration

```lua
function Explorer:createExplorerUI(): {ScreenGui, Frame}
    local UIBuilder = require(script.Parent.ui_builder)
    local builder = UIBuilder.new()
    
    local screenGui = builder:createComponent("ScreenGui", {
        Name = "ExplorerUI",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    })
    
    local mainFrame = builder:card({
        size = UDim2.new(0, 400, 1, -20),
        padding = 0
    }, {screenGui})
    
    mainFrame.Position = UDim2.new(0, 10, 0, 10)
    mainFrame.AnchorPoint = Vector2.new(0, 0)
    
    -- Toolbar
    local toolbar = InstanceUtils.create("Frame", {
        Size = UDim2.new(1, 0, 0, 40),
        BackgroundColor3 = builder.theme.colors.surface,
        BorderSizePixel = 0
    }, {mainFrame})
    
    local searchBox = builder:input({
        placeholder = "Search instances...",
        size = UDim2.new(1, -20, 0, 32),
        onChange = function(text)
            self:filterTree(text)
        end
    }, {toolbar})
    
    searchBox.Position = UDim2.new(0, 10, 0, 4)
    
    -- Tree view
    local treeFrame = InstanceUtils.create("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, -50),
        Position = UDim2.new(0, 0, 0, 50),
        BackgroundTransparency = 1,
        ScrollBarThickness = 6,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticCanvasSize.Y
    }, {mainFrame})
    
    local treeLayout = InstanceUtils.create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 1)
    }, {treeFrame})
    
    -- Populate tree
    self:populateTree(treeFrame, game, 0)
    
    return screenGui, mainFrame
end

function Explorer:populateTree(parent: Instance, root: Instance, depth: number)
    local UIBuilder = require(script.Parent.ui_builder)
    local builder = UIBuilder.new()
    
    for _, child in ipairs(root:GetChildren()) do
        local item = InstanceUtils.create("TextButton", {
            Size = UDim2.new(1, -10, 0, 24),
            Text = string.rep("  ", depth) .. (depth > 0 and "└ " or "") .. child.Name .. " (" .. child.ClassName .. ")",
            TextSize = 12,
            TextColor3 = builder.theme.colors.text,
            Font = builder.theme.fonts.mono,
            TextXAlignment = Enum.TextXAlignment.Left,
            BackgroundTransparency = 1,
            LayoutOrder = depth * 1000 + child:GetDebugId()
        }, {parent})
        
        item.MouseButton1Click:Connect(function()
            self:selectInstance(child)
        end)
        
        item.MouseButton2Click:Connect(function()
            self:showContextMenu(child, item.AbsolutePosition)
        end)
        
        if #child:GetChildren() > 0 then
            self:populateTree(parent, child, depth + 1)
        end
    end
end

function Explorer:selectInstance(instance: Instance)
    self:emit("selectionChanged", instance)
    print("Selected:", InstanceSearch.getPath(instance))
end

function Explorer:showContextMenu(instance: Instance, position: Vector2)
    local UIBuilder = require(script.Parent.ui_builder)
    local builder = UIBuilder.new()
    
    local menu = InstanceUtils.create("Frame", {
        Size = UDim2.new(0, 200, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Position = UDim2.fromOffset(position.X, position.Y),
        BackgroundColor3 = builder.theme.colors.surface,
        ZIndex = 1000
    })
    
    InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, 6)}, {menu})
    
    local actions = {
        {"Copy Path", function() 
            local path = InstanceSearch.getPath(instance)
            print("Path:", path)
        end},
        {"Inspect", function() 
            local insp = self:inspect(instance)
            print(insp)
        end},
        {"Serialize", function() 
            local code = self:serialize(instance)
            print(code)
        end},
        {"Delete", function() 
            instance:Destroy()
        end, "danger"},
    }
    
    for _, action in ipairs(actions) do
        local btn = builder:button({
            text = action[1],
            variant = action[3] or "secondary",
            size = UDim2.new(1, -8, 0, 32),
            onClick = function()
                action[2]()
                menu:Destroy()
            end
        }, {menu})
        btn.Position = UDim2.new(0, 4, 0, (#menu:GetChildren() - 1) * 36 + 4)
    end
    
    menu.Parent = game:GetService("CoreGui")
    
    -- Close on click outside
    local conn
    conn = game:GetService("UserInputService").InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            if not menu:IsAncestorOf(game:GetService("Players").LocalPlayer:GetMouse().Target) then
                menu:Destroy()
                conn:Disconnect()
            end
        end
    end)
end
```

## Configuration

```lua
type ExplorerConfig = {
    cacheEnabled: boolean?,
    maxDepth: number?
}

type ExplorerQuery = {
    className: string?,
    name: string?,
    exactName: boolean?,
    path: string?,
    hasProperty: string?,
    propertyValue: any?,
    hasAttribute: string?,
    attributeValue: any?,
    hasTag: string?,
    depth: number?,
    maxDepth: number?,
    parent: Instance?,
    customFilter: (Instance) -> boolean?
}

type DataModelMap = {
    root: Instance,
    instances: {[Instance]: InstanceData},
    hierarchy: {Instance},
    byClass: {[string]: {Instance}},
    byName: {[string]: {Instance}},
    paths: {[Instance]: string},
    stats: {total: number, byClass: {[string]: number}}
}

type InstanceData = {
    instance: Instance,
    className: string,
    name: string,
    path: string,
    depth: number,
    parent: Instance?,
    children: {Instance},
    properties: {[string]: any},
    attributes: {[string]: any},
    tags: {string}
}

type TreeNode = {
    instance: Instance,
    name: string,
    className: string,
    depth: number,
    path: string,
    childCount: number,
    children: {TreeNode},
    isExpanded: boolean
}

type InspectionResult = {
    instance: Instance,
    path: string,
    className: string,
    name: string,
    properties: {[string]: any},
    attributes: {[string]: any},
    tags: {string},
    children: {Instance},
    childCount: number,
    parent: Instance?,
    ancestors: {Instance},
    descendants: {Instance},
    descendantCount: number,
    memoryUsage: MemoryEstimate
}

type MemoryEstimate = {
    estimated: number,
    base: number,
    properties: number,
    attributes: number,
    unit: string
}

type SerializeOptions = {
    maxDepth: number?,
    includeProperties: boolean?,
    includeAttributes: boolean?,
    includeChildren: boolean?,
    filter: (Instance) -> boolean?
}

type Snapshot = {
    [Instance]: {
        name: string,
        parent: Instance?,
        properties: {[string]: any},
        children: {Instance}
    }
}

type Change = {
    type: "ADDED" | "REMOVED" | "REPARENTED" | "RENAMED" | "PROPERTY_CHANGED",
    instance: Instance,
    [string]: any
}

type Tracker = {
    start: () -> (),
    stop: () -> (),
    onChange: (callback: (changes: {Change}) -> ()) -> ()
}
```

## Usage Example

```lua
local Explorer = require(path.to.Explorer)

local explorer = Explorer.new()

-- Map entire DataModel
local map = explorer:mapDataModel()
print("Total instances:", map.stats.total)
print("By class:", map.stats.byClass)

-- Find all RemoteEvents
local remotes = explorer:findByClass("RemoteEvent")
for _, remote in ipairs(remotes) do
    print("Remote:", InstanceSearch.getPath(remote))
end

-- Search with query
local moneyScripts = explorer:find({
    className = "Script",
    name = "money",
    hasProperty = "Source",
    customFilter = function(inst)
        return inst.Source and inst.Source:lower():find("money")
    end
})

-- Print tree
explorer:printTree(workspace, 3, function(inst)
    return inst:IsA("BasePart") or inst:IsA("Model")
end)

-- Inspect instance
local part = workspace:FindFirstChild("Baseplate")
if part then
    local inspection = explorer:inspect(part)
    print("Properties:", inspection.properties)
    print("Memory:", inspection.memoryUsage)
end

-- Serialize
local code = explorer:serialize(game.ReplicatedStorage, {
    maxDepth = 3,
    filter = function(inst) return inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction") end
})
print(code)

-- Track changes
local tracker = explorer:startTracking(workspace, 0.5)
tracker:onChange(function(changes)
    for _, change in ipairs(changes) do
        print("Change:", change.type, InstanceSearch.getPath(change.instance))
    end
end)

-- UI
local screenGui, frame = explorer:createExplorerUI()
screenGui.Parent = game:GetService("CoreGui")
```