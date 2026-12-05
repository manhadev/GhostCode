# Logger Skill Reference

## Overview
The Logger skill provides structured, leveled logging with multiple outputs (console, file, RemoteEvent, UI). Essential for debugging and monitoring GhostCode skills.

## Architecture

```lua
local Logger = {}
Logger.__index = Logger

Logger.LEVELS = {
    TRACE = 0,
    DEBUG = 1,
    INFO = 2,
    WARN = 3,
    ERROR = 4,
    FATAL = 5
}

Logger.LEVEL_NAMES = {"TRACE", "DEBUG", "INFO", "WARN", "ERROR", "FATAL"}
Logger.LEVEL_COLORS = {
    TRACE = Color3.fromRGB(100, 100, 100),
    DEBUG = Color3.fromRGB(100, 200, 255),
    INFO = Color3.fromRGB(100, 255, 100),
    WARN = Color3.fromRGB(255, 200, 0),
    ERROR = Color3.fromRGB(255, 100, 100),
    FATAL = Color3.fromRGB(255, 0, 0)
}

function Logger.new(name: string, config: LoggerConfig?)
    local self = setmetatable({}, Logger)
    self.name = name
    self.config = config or {}
    self.minLevel = self.config.minLevel or Logger.LEVELS.INFO
    self.outputs = {}
    self.buffer = {}
    self.maxBufferSize = self.config.maxBufferSize or 1000
    self.formatter = self.config.formatter or Logger.defaultFormatter
    return self
end

Logger.defaultFormatter = function(entry: LogEntry): string
    return string.format("[%s] [%s] [%s] %s",
        entry.timestamp,
        Logger.LEVEL_NAMES[entry.level + 1],
        entry.logger,
        entry.message
    )
end
```

## Output Handlers

```lua
function Logger:addOutput(output: LogOutput)
    table.insert(self.outputs, output)
end

function Logger:removeOutput(output: LogOutput)
    for i, o in ipairs(self.outputs) do
        if o == output then
            table.remove(self.outputs, i)
            break
        end
    end
end

-- Console output
Logger.Outputs = {}

Logger.Outputs.console = {
    write = function(entry: LogEntry, formatted: string)
        if entry.level >= Logger.LEVELS.ERROR then
            error(formatted, 0)
        elseif entry.level >= Logger.LEVELS.WARN then
            warn(formatted)
        else
            print(formatted)
        end
    end
}

-- File output
Logger.Outputs.file = function(filePath: string)
    return {
        write = function(entry: LogEntry, formatted: string)
            appendfile(filePath, formatted .. "\n")
        end
    }
end

-- RemoteEvent output (send to server for centralized logging)
Logger.Outputs.remote = function(remoteEvent: RemoteEvent)
    return {
        write = function(entry: LogEntry, formatted: string)
            remoteEvent:FireServer(entry)
        end
    }
end

-- UI output (for in-game log viewer)
Logger.Outputs.ui = function(logUI: LogUI)
    return {
        write = function(entry: LogEntry, formatted: string)
            logUI:addEntry(entry, formatted)
        end
    }
end

-- Discord webhook output
Logger.Outputs.discord = function(webhookUrl: string)
    local HttpService = game:GetService("HttpService")
    return {
        write = function(entry: LogEntry, formatted: string)
            if entry.level >= Logger.LEVELS.WARN then
                HttpService:PostAsync(webhookUrl, HttpService:JSONEncode({
                    content = "**[" .. Logger.LEVEL_NAMES[entry.level + 1] .. "]** " .. formatted
                }))
            end
        end
    }
end
```

## Logging Methods

```lua
function Logger:log(level: number, message: string, ...)
    if level < self.minLevel then return end
    
    local formattedMessage = message:format(...)
    local entry = {
        timestamp = os.date("%Y-%m-%d %H:%M:%S"),
        timestampMs = tick(),
        level = level,
        logger = self.name,
        message = formattedMessage,
        context = self.config.context or {}
    }
    
    -- Format
    local formatted = self.formatter(entry)
    
    -- Buffer
    table.insert(self.buffer, entry)
    if #self.buffer > self.maxBufferSize then
        table.remove(self.buffer, 1)
    end
    
    -- Write to outputs
    for _, output in ipairs(self.outputs) do
        local success, err = pcall(output.write, entry, formatted)
        if not success then
            -- Fallback to console
            warn("Logger output failed: " .. err)
            print(formatted)
        end
    end
    
    return entry
end

function Logger:trace(msg, ...) return self:log(Logger.LEVELS.TRACE, msg, ...) end
function Logger:debug(msg, ...) return self:log(Logger.LEVELS.DEBUG, msg, ...) end
function Logger:info(msg, ...) return self:log(Logger.LEVELS.INFO, msg, ...) end
function Logger:warn(msg, ...) return self:log(Logger.LEVELS.WARN, msg, ...) end
function Logger:error(msg, ...) return self:log(Logger.LEVELS.ERROR, msg, ...) end
function Logger:fatal(msg, ...) return self:log(Logger.LEVELS.FATAL, msg, ...) end

-- Convenience methods
function Logger:logError(err: string, context: {[string]: any}?)
    self:error("%s | Context: %s", err, JSON.encode(context or {}))
end

function Logger:logPerformance(operation: string, duration: number, metadata: {[string]: any}?)
    self:info("PERF | %s took %.3fms | %s", operation, duration * 1000, JSON.encode(metadata or {}))
end

function Logger:logNetwork(direction: string, remote: string, size: number, latency: number?)
    self:debug("NET | %s | %s | %s | %s", direction, remote, size, latency and string.format("%.1fms", latency * 1000) or "N/A")
end
```

## Child Loggers

```lua
function Logger:child(name: string): Logger
    local child = Logger.new(self.name .. "." .. name, {
        minLevel = self.minLevel,
        outputs = self.outputs,
        formatter = self.formatter,
        context = merge(self.config.context or {}, {parent = self.name})
    })
    return child
end
```

## Log UI

```lua
function Logger:createLogUI(): {ScreenGui, LogUI}
    local UIBuilder = require(script.Parent.ui_builder)
    local builder = UIBuilder.new()
    
    local screenGui = builder:createComponent("ScreenGui", {
        Name = "LoggerUI_" .. self.name,
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 100
    })
    
    local frame = builder:card({
        size = UDim2.new(0, 600, 0, 400),
        padding = 0
    }, {screenGui})
    
    frame.Position = UDim2.new(1, -610, 1, -410)
    frame.AnchorPoint = Vector2.new(0, 0)
    
    -- Header
    local header = InstanceUtils.create("Frame", {
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundColor3 = builder.theme.colors.surface,
        BorderSizePixel = 0
    }, {frame})
    
    InstanceUtils.create("TextLabel", {
        Size = UDim2.new(1, -80, 1, 0),
        Position = UDim2.new(0, 12, 0, 0),
        Text = "Logger: " .. self.name,
        TextSize = 14,
        TextColor3 = builder.theme.colors.text,
        Font = builder.theme.fonts.heading,
        TextXAlignment = Enum.TextXAlignment.Left,
        BackgroundTransparency = 1
    }, {header})
    
    -- Level filter
    local levelFilter = InstanceUtils.create("TextButton", {
        Size = UDim2.new(0, 60, 0, 24),
        Position = UDim2.new(1, -70, 0, 6),
        Text = "ALL",
        TextSize = 11,
        BackgroundColor3 = builder.theme.colors.primary,
        TextColor3 = builder.theme.colors.text,
        Font = builder.theme.fonts.body
    }, {header})
    
    -- Clear button
    local clearBtn = InstanceUtils.create("TextButton", {
        Size = UDim2.new(0, 50, 0, 24),
        Position = UDim2.new(1, -120, 0, 6),
        Text = "Clear",
        TextSize = 11,
        BackgroundColor3 = builder.theme.colors.danger,
        TextColor3 = builder.theme.colors.text,
        Font = builder.theme.fonts.body
    }, {header})
    
    -- Log list
    local listFrame = InstanceUtils.create("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, -36),
        Position = UDim2.new(0, 0, 0, 36),
        BackgroundTransparency = 1,
        ScrollBarThickness = 6,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticCanvasSize.Y
    }, {frame})
    
    local listLayout = InstanceUtils.create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 1)
    }, {listFrame})
    
    local logUI = {
        frame = frame,
        listFrame = listFrame,
        filterLevel = Logger.LEVELS.TRACE,
        entries = {}
    }
    
    function logUI:addEntry(entry: LogEntry, formatted: string)
        if entry.level < self.filterLevel then return end
        
        local item = InstanceUtils.create("Frame", {
            Size = UDim2.new(1, -4, 0, 20),
            BackgroundColor3 = entry.level >= Logger.LEVELS.ERROR and Color3.fromRGB(60, 30, 30)
                                or entry.level >= Logger.LEVELS.WARN and Color3.fromRGB(60, 50, 30)
                                or Color3.fromRGB(30, 30, 35),
            BackgroundTransparency = 0.5,
            LayoutOrder = #self.entries + 1
        }, {listFrame})
        
        -- Level badge
        local badge = InstanceUtils.create("TextLabel", {
            Size = UDim2.new(0, 50, 1, 0),
            Text = Logger.LEVEL_NAMES[entry.level + 1],
            TextSize = 10,
            TextColor3 = Logger.LEVEL_COLORS[Logger.LEVEL_NAMES[entry.level + 1]],
            Font = builder.theme.fonts.mono,
            BackgroundTransparency = 1
        }, {item})
        
        -- Message
        InstanceUtils.create("TextLabel", {
            Size = UDim2.new(1, -55, 1, 0),
            Position = UDim2.new(0, 55, 0, 0),
            Text = formatted,
            TextSize = 11,
            TextColor3 = builder.theme.colors.text,
            Font = builder.theme.fonts.mono,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            BackgroundTransparency = 1
        }, {item})
        
        table.insert(self.entries, item)
        
        -- Auto-scroll
        listFrame.CanvasPosition = Vector2.new(0, listFrame.AbsoluteCanvasSize.Y)
    end
    
    clearBtn.MouseButton1Click:Connect(function()
        for _, entry in ipairs(logUI.entries) do
            entry:Destroy()
        end
        logUI.entries = {}
    end)
    
    return screenGui, logUI
end
```

## Configuration

```lua
type LoggerConfig = {
    minLevel: number?,
    maxBufferSize: number?,
    context: {[string]: any}?,
    formatter: (LogEntry) -> string?,
    outputs: {LogOutput}?
}

type LogOutput = {
    write: (entry: LogEntry, formatted: string) -> ()
}

type LogEntry = {
    timestamp: string,
    timestampMs: number,
    level: number,
    logger: string,
    message: string,
    context: {[string]: any}
}

type LogUI = {
    frame: Frame,
    listFrame: ScrollingFrame,
    filterLevel: number,
    entries: {Frame},
    addEntry: (entry: LogEntry, formatted: string) -> ()
}
```

## Usage Example

```lua
local Logger = require(path.to.Logger)

-- Create logger with multiple outputs
local logger = Logger.new("GhostCode", {
    minLevel = Logger.LEVELS.DEBUG,
    context = {version = "1.0.0", session = os.date("%Y%m%d_%H%M%S")}
})

-- Add outputs
logger:addOutput(Logger.Outputs.console)
logger:addOutput(Logger.Outputs.file("logs/ghostcode.log"))
logger:addOutput(Logger.Outputs.discord("https://discord.com/api/webhooks/..."))

-- Child loggers for each skill
local vulnLogger = logger:child("VulnScanner")
local scriptLogger = logger:child("ScriptWriter")

-- Usage
logger:info("GhostCode starting...")
vulnLogger:debug("Scanning ReplicatedStorage...")
scriptLogger:warn("Template not found, using default")

-- Performance logging
local start = tick()
-- ... do work ...
logger:logPerformance("vuln_scan", tick() - start, {targets = 42, findings = 3})

-- Network logging
logger:logNetwork("OUTGOING", "ReplicatedStorage.GiveMoney", 1024, 0.05)

-- UI
local screenGui, logUI = logger:createLogUI()
screenGui.Parent = game:GetService("CoreGui")
```