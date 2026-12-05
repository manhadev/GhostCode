# RemoteSpy Skill Reference

## Overview
The RemoteSpy skill intercepts, logs, analyzes, and manipulates RemoteEvent/RemoteFunction traffic for security auditing and debugging.

## Architecture

### Core Components

```lua
local RemoteSpy = {}
RemoteSpy.__index = RemoteSpy

function RemoteSpy.new(config: RemoteSpyConfig?)
    local self = setmetatable({}, RemoteSpy)
    self.config = config or {}
    self.logs = {}
    self.filters = {}
    self.hooks = {}
    self.running = false
    self.logger = Logger.new("RemoteSpy")
    return self
end

function RemoteSpy:start()
    self.running = true
    self:hookRemotes()
    self.logger:info("RemoteSpy started")
end

function RemoteSpy:stop()
    self.running = false
    self:unhookRemotes()
    self.logger:info("RemoteSpy stopped")
end
```

### Remote Hooking

```lua
function RemoteSpy:hookRemotes()
    local function hookRemote(remote: Instance)
        if remote:IsA("RemoteEvent") then
            self:hookRemoteEvent(remote)
        elseif remote:IsA("RemoteFunction") then
            self:hookRemoteFunction(remote)
        end
    end
    
    -- Scan existing remotes
    local function scan(parent: Instance)
        for _, child in ipairs(parent:GetChildren()) do
            hookRemote(child)
            scan(child)
        end
    end
    
    scan(game:GetService("ReplicatedStorage"))
    scan(workspace)
    scan(game:GetService("StarterGui"))
    scan(game:GetService("StarterPlayer"))
    
    -- Hook new remotes
    self.hooks.descendantAdded = game.DescendantAdded:Connect(function(inst)
        if self.running then
            hookRemote(inst)
        end
    end)
end

function RemoteSpy:hookRemoteEvent(remote: RemoteEvent)
    local name = InstanceSearch.getPath(remote)
    
    -- Hook FireServer (client -> server)
    local originalFireServer = remote.FireServer
    remote.FireServer = function(self, ...)
        self:log("FireServer", name, {...})
        return originalFireServer(self, ...)
    end
    
    -- Hook OnServerEvent (server receives)
    -- Note: Can't directly hook OnServerEvent from client
    -- Use connection monitoring instead
end

function RemoteSpy:hookRemoteFunction(remote: RemoteFunction)
    local name = InstanceSearch.getPath(remote)
    
    -- Hook InvokeServer (client -> server)
    local originalInvokeServer = remote.InvokeServer
    remote.InvokeServer = function(self, ...)
        local args = {...}
        local startTime = tick()
        local result = {originalInvokeServer(self, ...)}
        local duration = tick() - startTime
        
        self:log("InvokeServer", name, args, result, duration)
        return unpack(result)
    end
    
    -- Hook OnClientInvoke (client receives)
    local originalOnClientInvoke = remote.OnClientInvoke
    remote.OnClientInvoke = function(...)
        local args = {...}
        self:log("OnClientInvoke", name, args)
        if originalOnClientInvoke then
            return originalOnClientInvoke(...)
        end
    end
end
```

### Logging System

```lua
function RemoteSpy:log(eventType: string, remotePath: string, args: {any}, result: {any}?, duration: number?)
    local entry = {
        timestamp = tick(),
        datetime = os.date("%H:%M:%S"),
        type = eventType,
        remote = remotePath,
        args = args,
        result = result,
        duration = duration,
        stack = debug.traceback("", 2),
        caller = self:getCallerInfo()
    }
    
    table.insert(self.logs, entry)
    
    -- Apply filters
    if self:shouldLog(entry) then
        self:outputLog(entry)
    end
    
    -- Limit log size
    if #self.logs > (self.config.maxLogs or 10000) then
        table.remove(self.logs, 1)
    end
    
    self:emit("log", entry)
end

function RemoteSpy:shouldLog(entry: LogEntry): boolean
    for _, filter in ipairs(self.filters) do
        if not filter(entry) then return false end
    end
    return true
end

function RemoteSpy:addFilter(filter: (LogEntry) -> boolean)
    table.insert(self.filters, filter)
end

function RemoteSpy:clearFilters()
    self.filters = {}
end

-- Preset filters
RemoteSpy.Filters = {
    byRemoteName = function(pattern: string)
        return function(entry)
            return entry.remote:lower():find(pattern:lower()) ~= nil
        end
    end,
    
    byEventType = function(...)
        local types = {...}
        return function(entry)
            return table.find(types, entry.type) ~= nil
        end
    end,
    
    byArgCount = function(min: number, max: number?)
        return function(entry)
            local count = #entry.args
            return count >= min and (not max or count <= max)
        end
    end,
    
    ignoreHeartbeat = function()
        return function(entry)
            return not entry.remote:lower():find("heartbeat")
        end
    end
}
```

### Log Output & Analysis

```lua
function RemoteSpy:outputLog(entry: LogEntry)
    local argsStr = Serialize.toString(entry.args)
    local resultStr = entry.result and Serialize.toString(entry.result) or "void"
    local durationStr = entry.duration and string.format(" (%.3fms)", entry.duration * 1000) or ""
    
    print(string.format(
        "[%s] %s %s%s\n  Args: %s\n  Result: %s",
        entry.datetime,
        entry.type,
        entry.remote,
        durationStr,
        argsStr,
        resultStr
    ))
end

function RemoteSpy:getLogs(filter: (LogEntry) -> boolean?): {LogEntry}
    if not filter then return self.logs end
    
    local filtered = {}
    for _, entry in ipairs(self.logs) do
        if filter(entry) then
            table.insert(filtered, entry)
        end
    end
    return filtered
end

function RemoteSpy:exportLogs(format: "json" | "lua" | "csv"?): string
    format = format or "json"
    
    if format == "json" then
        return JSON.encode(self.logs)
    elseif format == "lua" then
        return "return " .. Serialize.toString(self.logs)
    elseif format == "csv" then
        local lines = {"timestamp,type,remote,argCount,resultCount,duration"}
        for _, entry in ipairs(self.logs) do
            table.insert(lines, string.format(
                "%f,%s,%s,%d,%d,%s",
                entry.timestamp,
                entry.type,
                entry.remote,
                #entry.args,
                entry.result and #entry.result or 0,
                entry.duration or ""
            ))
        end
        return table.concat(lines, "\n")
    end
end

function RemoteSpy:analyze(): AnalysisResult
    local stats = {
        total = #self.logs,
        byType = {},
        byRemote = {},
        argCounts = {},
        durations = {}
    }
    
    for _, entry in ipairs(self.logs) do
        stats.byType[entry.type] = (stats.byType[entry.type] or 0) + 1
        stats.byRemote[entry.remote] = (stats.byRemote[entry.remote] or 0) + 1
        stats.argCounts[#entry.args] = (stats.argCounts[#entry.args] or 0) + 1
        if entry.duration then
            table.insert(stats.durations, entry.duration)
        end
    end
    
    -- Find suspicious patterns
    local suspicious = {}
    for remote, count in pairs(stats.byRemote) do
        if count > 100 then
            table.insert(suspicious, {type = "HIGH_FREQUENCY", remote = remote, count = count})
        end
    end
    
    return {stats = stats, suspicious = suspicious}
end
```

### Replay & Fuzzing

```lua
function RemoteSpy:replay(entry: LogEntry, modifications: {any}?): any
    local remote = self:findRemote(entry.remote)
    if not remote then
        return {success = false, error = "Remote not found"}
    end
    
    local args = modifications or entry.args
    
    if entry.type == "FireServer" and remote:IsA("RemoteEvent") then
        remote:FireServer(unpack(args))
        return {success = true}
    elseif entry.type == "InvokeServer" and remote:IsA("RemoteFunction") then
        local result = {remote:InvokeServer(unpack(args))}
        return {success = true, result = result}
    end
    
    return {success = false, error = "Unsupported replay type"}
end

function RemoteSpy:replayAll(filter: (LogEntry) -> boolean?, delay: number?)
    delay = delay or 0.1
    local entries = self:getLogs(filter)
    
    for i, entry in ipairs(entries) do
        self:replay(entry)
        if i < #entries then
            task.wait(delay)
        end
    end
end

function RemoteSpy:fuzz(remote: RemoteEvent | RemoteFunction, fuzzConfig: FuzzConfig)
    local results = {}
    
    for _, strategy in ipairs(fuzzConfig.strategies or {"overflow", "type_confusion", "nil_injection", "large_strings"}) do
        local testCases = self:generateFuzzCases(strategy, fuzzConfig)
        
        for _, testCase in ipairs(testCases) do
            local result = self:replay({
                type = remote:IsA("RemoteEvent") and "FireServer" or "InvokeServer",
                remote = InstanceSearch.getPath(remote),
                args = testCase
            })
            
            table.insert(results, {
                strategy = strategy,
                input = testCase,
                result = result
            })
            
            if fuzzConfig.delay then task.wait(fuzzConfig.delay) end
        end
    end
    
    return results
end

function RemoteSpy:generateFuzzCases(strategy: string, config: FuzzConfig): {{any}}
    local cases = {}
    
    if strategy == "overflow" then
        for _, v in ipairs({-math.huge, math.huge, 2^53, -2^53, 1e308, -1e308}) do
            table.insert(cases, {v})
        end
    elseif strategy == "type_confusion" then
        table.insert(cases, {"string_instead_of_number"})
        table.insert(cases, {{}})
        table.insert(cases, {function() end})
        table.insert(cases, {Instance.new("Part")})
    elseif strategy == "nil_injection" then
        table.insert(cases, {nil})
        table.insert(cases, {1, nil, 3})
        table.insert(cases, {a = nil})
    elseif strategy == "large_strings" then
        table.insert(cases, {string.rep("A", 10000)})
        table.insert(cases, {string.rep("A", 100000)})
    end
    
    return cases
end
```

### UI Integration

```lua
function RemoteSpy:createUI(): ScreenGui
    local gui = InstanceUtils.create("ScreenGui", {
        Name = "RemoteSpyUI",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    })
    
    local frame = InstanceUtils.create("Frame", {
        Size = UDim2.new(0, 800, 0, 600),
        Position = UDim2.new(0.5, -400, 0.5, -300),
        BackgroundColor3 = Color3.fromRGB(30, 30, 35),
        BorderSizePixel = 0
    }, {gui})
    
    InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, 8)}, {frame})
    
    -- Toolbar
    local toolbar = InstanceUtils.create("Frame", {
        Size = UDim2.new(1, 0, 0, 40),
        BackgroundColor3 = Color3.fromRGB(40, 40, 45),
        BorderSizePixel = 0
    }, {frame})
    
    InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, 8)}, {toolbar})
    
    -- Log list
    local scrollFrame = InstanceUtils.create("ScrollingFrame", {
        Size = UDim2.new(1, -20, 1, -60),
        Position = UDim2.new(0, 10, 0, 50),
        BackgroundTransparency = 1,
        ScrollBarThickness = 8,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticCanvasSize.Y
    }, {frame})
    
    local listLayout = InstanceUtils.create("UIListLayout", {
        Padding = UDim.new(0, 4),
        SortOrder = Enum.SortOrder.LayoutOrder
    }, {scrollFrame})
    
    -- Update UI with logs
    self:on("log", function(entry)
        local logEntry = InstanceUtils.create("TextButton", {
            Size = UDim2.new(1, 0, 0, 60),
            BackgroundColor3 = Color3.fromRGB(45, 45, 50),
            Text = "",
            AutoButtonColor = true,
            LayoutOrder = #self.logs
        }, {scrollFrame})
        
        InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, 4)}, {logEntry})
        
        local typeLabel = InstanceUtils.create("TextLabel", {
            Size = UDim2.new(0, 100, 1, 0),
            BackgroundTransparency = 1,
            Text = entry.type,
            TextColor3 = entry.type == "FireServer" and Color3.fromRGB(100, 200, 100) or Color3.fromRGB(200, 100, 100),
            TextSize = 12,
            Font = Enum.Font.Code,
            TextXAlignment = Enum.TextXAlignment.Left
        }, {logEntry})
        
        local remoteLabel = InstanceUtils.create("TextLabel", {
            Size = UDim2.new(1, -110, 0, 20),
            Position = UDim2.new(0, 110, 0, 0),
            BackgroundTransparency = 1,
            Text = entry.remote,
            TextColor3 = Color3.fromRGB(200, 200, 200),
            TextSize = 11,
            Font = Enum.Font.Code,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd
        }, {logEntry})
        
        local argsLabel = InstanceUtils.create("TextLabel", {
            Size = UDim2.new(1, -110, 0, 35),
            Position = UDim2.new(0, 110, 0, 22),
            BackgroundTransparency = 1,
            Text = Serialize.toString(entry.args):sub(1, 200),
            TextColor3 = Color3.fromRGB(150, 150, 150),
            TextSize = 10,
            Font = Enum.Font.Code,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            TextWrapped = true
        }, {logEntry})
        
        logEntry.MouseButton1Click:Connect(function()
            self:showDetail(entry)
        end)
    end)
    
    return gui
end

function RemoteSpy:showDetail(entry: LogEntry)
    -- Create detail popup
end
```

## Configuration

```lua
type RemoteSpyConfig = {
    maxLogs: number?,
    autoStart: boolean?,
    logToConsole: boolean?,
    logToFile: boolean?,
    filePath: string?,
    filters: {Filter}?
}

type Filter = (LogEntry) -> boolean

type LogEntry = {
    timestamp: number,
    datetime: string,
    type: "FireServer" | "FireClient" | "FireAllClients" | "InvokeServer" | "OnServerInvoke" | "OnClientInvoke",
    remote: string,
    args: {any},
    result: {any}?,
    duration: number?,
    stack: string,
    caller: string?
}

type AnalysisResult = {
    stats: {
        total: number,
        byType: {[string]: number},
        byRemote: {[string]: number},
        argCounts: {[number]: number},
        durations: {number}
    },
    suspicious: {{type: string, remote: string, count: number}}
}

type FuzzConfig = {
    strategies: {"overflow" | "type_confusion" | "nil_injection" | "large_strings"}?,
    delay: number?
}
```

## Usage Example

```lua
local RemoteSpy = require(path.to.RemoteSpy)

local spy = RemoteSpy.new({
    maxLogs = 5000,
    logToConsole = true
})

-- Add filters
spy:addFilter(RemoteSpy.Filters.byRemoteName("Money"))
spy:addFilter(RemoteSpy.Filters.byEventType("FireServer", "InvokeServer"))
spy:addFilter(RemoteSpy.Filters.ignoreHeartbeat())

-- Start spying
spy:start()

-- Later: analyze
local analysis = spy:analyze()
print("Total calls:", analysis.stats.total)
print("Suspicious:", #analysis.suspicious)

-- Export
local json = spy:exportLogs("json")
writefile("remotespy_logs.json", json)

-- Replay specific calls
local moneyCalls = spy:getLogs(function(entry)
    return entry.remote:lower():find("money")
end)

for _, entry in ipairs(moneyCalls) do
    spy:replay(entry, {999999}) -- Modify args
end

-- Fuzz a remote
local vulnerableRemote = game.ReplicatedStorage:FindFirstChild("GiveItem")
if vulnerableRemote then
    local fuzzResults = spy:fuzz(vulnerableRemote, {
        strategies = {"overflow", "type_confusion", "nil_injection"},
        delay = 0.5
    })
end

-- UI
local ui = spy:createUI()
ui.Parent = game:GetService("CoreGui")
```

## Integration with VulnScanner

```lua
-- RemoteSpy feeds data to VulnScanner
local function integrateWithVulnScanner(spy: RemoteSpy, scanner: VulnScanner)
    spy:on("log", function(entry)
        scanner:analyzeRemoteCall(entry)
    end)
end
```