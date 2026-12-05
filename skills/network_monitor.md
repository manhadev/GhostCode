# NetworkMonitor Skill Reference

## Overview
The NetworkMonitor skill tracks, analyzes, and visualizes network traffic including RemoteEvents, RemoteFunctions, and HTTP requests. Provides bandwidth monitoring, latency tracking, and anomaly detection.

## Architecture

```lua
local NetworkMonitor = {}
NetworkMonitor.__index = NetworkMonitor

function NetworkMonitor.new(config: NetworkMonitorConfig?)
    local self = setmetatable({}, NetworkMonitor)
    self.config = config or {}
    self.traffic = {}
    self.stats = {
        totalSent = 0,
        totalReceived = 0,
        byRemote = {},
        byType = {},
        latency = {}
    }
    self.logger = Logger.new("NetworkMonitor")
    return self
end
```

## Traffic Capture

```lua
function NetworkMonitor:start()
    self:hookRemotes()
    self:hookHttpService()
    self.logger:info("NetworkMonitor started")
end

function NetworkMonitor:hookRemotes()
    local function hookRemote(remote: Instance)
        if remote:IsA("RemoteEvent") then
            self:hookRemoteEvent(remote)
        elseif remote:IsA("RemoteFunction") then
            self:hookRemoteFunction(remote)
        end
    end
    
    local function scan(parent: Instance)
        for _, child in ipairs(parent:GetChildren()) do
            hookRemote(child)
            scan(child)
        end
    end
    
    scan(game:GetService("ReplicatedStorage"))
    scan(workspace)
end

function NetworkMonitor:hookRemoteEvent(remote: RemoteEvent)
    local path = InstanceSearch.getPath(remote)
    
    -- Hook FireServer (outgoing)
    local originalFireServer = remote.FireServer
    remote.FireServer = function(self, ...)
        local args = {...}
        local size = self:estimateSize(args)
        self:recordTraffic({
            type = "RemoteEvent",
            direction = "OUTGOING",
            remote = path,
            method = "FireServer",
            args = args,
            size = size,
            timestamp = tick()
        })
        return originalFireServer(self, ...)
    end
    
    -- Hook FireClient/FireAllClients (incoming) - server only
    -- OnClientEvent can't be directly hooked from client
end

function NetworkMonitor:hookRemoteFunction(remote: RemoteFunction)
    local path = InstanceSearch.getPath(remote)
    
    local originalInvokeServer = remote.InvokeServer
    remote.InvokeServer = function(self, ...)
        local args = {...}
        local startTime = tick()
        local size = self:estimateSize(args)
        local result = {originalInvokeServer(self, ...)}
        local latency = tick() - startTime
        local resultSize = self:estimateSize(result)
        
        self:recordTraffic({
            type = "RemoteFunction",
            direction = "OUTGOING",
            remote = path,
            method = "InvokeServer",
            args = args,
            size = size,
            resultSize = resultSize,
            latency = latency,
            timestamp = tick()
        })
        return unpack(result)
    end
end

function NetworkMonitor:hookHttpService()
    local HttpService = game:GetService("HttpService")
    
    local originalGetAsync = HttpService.GetAsync
    HttpService.GetAsync = function(self, url, nocache, headers)
        local startTime = tick()
        local result = {originalGetAsync(self, url, nocache, headers)}
        local latency = tick() - startTime
        
        self:recordTraffic({
            type = "HTTP",
            direction = "OUTGOING",
            method = "GET",
            url = url,
            latency = latency,
            responseSize = #(result[1] or ""),
            timestamp = tick()
        })
        return unpack(result)
    end
    
    local originalPostAsync = HttpService.PostAsync
    HttpService.PostAsync = function(self, url, data, contentType, headers)
        local startTime = tick()
        local result = {originalPostAsync(self, url, data, contentType, headers)}
        local latency = tick() - startTime
        
        self:recordTraffic({
            type = "HTTP",
            direction = "OUTGOING",
            method = "POST",
            url = url,
            requestSize = #data,
            latency = latency,
            responseSize = #(result[1] or ""),
            timestamp = tick()
        })
        return unpack(result)
    end
    
    local originalRequestAsync = HttpService.RequestAsync
    HttpService.RequestAsync = function(self, request)
        local startTime = tick()
        local result = {originalRequestAsync(self, request)}
        local latency = tick() - startTime
        
        self:recordTraffic({
            type = "HTTP",
            direction = "OUTGOING",
            method = request.Method,
            url = request.Url,
            requestSize = #(request.Body or ""),
            latency = latency,
            responseSize = #(result[1] and result[1].Body or ""),
            statusCode = result[1] and result[1].StatusCode,
            timestamp = tick()
        })
        return unpack(result)
    end
end
```

## Traffic Recording & Analysis

```lua
function NetworkMonitor:recordTraffic(entry: TrafficEntry)
    table.insert(self.traffic, entry)
    
    -- Update stats
    self.stats.totalSent += entry.size or entry.requestSize or 0
    self.stats.totalReceived += entry.resultSize or entry.responseSize or 0
    
    local remoteKey = entry.remote or entry.url or "unknown"
    self.stats.byRemote[remoteKey] = self.stats.byRemote[remoteKey] or {sent = 0, received = 0, count = 0, totalLatency = 0}
    self.stats.byRemote[remoteKey].sent += entry.size or entry.requestSize or 0
    self.stats.byRemote[remoteKey].received += entry.resultSize or entry.responseSize or 0
    self.stats.byRemote[remoteKey].count += 1
    if entry.latency then
        self.stats.byRemote[remoteKey].totalLatency += entry.latency
    end
    
    self.stats.byType[entry.type] = (self.stats.byType[entry.type] or 0) + 1
    
    if entry.latency then
        table.insert(self.stats.latency, entry.latency)
    end
    
    -- Limit history
    if #self.traffic > (self.config.maxHistory or 10000) then
        table.remove(self.traffic, 1)
    end
    
    self:emit("traffic", entry)
end

function NetworkMonitor:estimateSize(value: any): number
    local t = type(value)
    if t == "string" then
        return #value
    elseif t == "number" then
        return 8
    elseif t == "boolean" then
        return 1
    elseif t == "table" then
        local size = 0
        for k, v in pairs(value) do
            size += self:estimateSize(k) + self:estimateSize(v)
        end
        return size
    else
        return 0
    end
end
```

## Statistics & Reporting

```lua
function NetworkMonitor:getStats(): NetworkStats
    local avgLatency = 0
    if #self.stats.latency > 0 then
        local sum = 0
        for _, l in ipairs(self.stats.latency) do sum += l end
        avgLatency = sum / #self.stats.latency
    end
    
    return {
        totalSent = self.stats.totalSent,
        totalReceived = self.stats.totalReceived,
        totalTraffic = self.stats.totalSent + self.stats.totalReceived,
        requestCount = #self.traffic,
        avgLatency = avgLatency,
        byRemote = self.stats.byRemote,
        byType = self.stats.byType,
        bandwidth = self:calculateBandwidth()
    }
end

function NetworkMonitor:calculateBandwidth(): {sent: number, received: number}
    local now = tick()
    local window = 5 -- 5 seconds
    local sent = 0
    local received = 0
    
    for _, entry in ipairs(self.traffic) do
        if now - entry.timestamp <= window then
            sent += entry.size or entry.requestSize or 0
            received += entry.resultSize or entry.responseSize or 0
        end
    end
    
    return {sent = sent / window, received = received / window}
end

function NetworkMonitor:getTrafficByRemote(remote: string): {TrafficEntry}
    local results = {}
    for _, entry in ipairs(self.traffic) do
        if entry.remote == remote or entry.url == remote then
            table.insert(results, entry)
        end
    end
    return results
end

function NetworkMonitor:getTrafficByType(type: string): {TrafficEntry}
    local results = {}
    for _, entry in ipairs(self.traffic) do
        if entry.type == type then
            table.insert(results, entry)
        end
    end
    return results
end

function NetworkMonitor:analyzeAnomalies(): {Anomaly}
    local anomalies = {}
    local stats = self:getStats()
    
    -- High latency
    for remote, data in pairs(stats.byRemote) do
        if data.count > 10 then
            local avgLat = data.totalLatency / data.count
            if avgLat > 1 then -- > 1 second
                table.insert(anomalies, {
                    type = "HIGH_LATENCY",
                    remote = remote,
                    avgLatency = avgLat,
                    count = data.count,
                    severity = avgLat > 5 and "HIGH" or "MEDIUM"
                })
            end
        end
    end
    
    -- High frequency
    for remote, data in pairs(stats.byRemote) do
        if data.count > 100 then
            table.insert(anomalies, {
                type = "HIGH_FREQUENCY",
                remote = remote,
                count = data.count,
                severity = data.count > 1000 and "HIGH" or "MEDIUM"
            })
        end
    end
    
    -- Large payloads
    for _, entry in ipairs(self.traffic) do
        local size = entry.size or entry.requestSize or 0
        if size > 100000 then -- > 100KB
            table.insert(anomalies, {
                type = "LARGE_PAYLOAD",
                remote = entry.remote or entry.url,
                size = size,
                severity = size > 1000000 and "HIGH" or "LOW"
            })
        end
    end
    
    -- Failed requests
    for _, entry in ipairs(self.traffic) do
        if entry.statusCode and entry.statusCode >= 400 then
            table.insert(anomalies, {
                type = "HTTP_ERROR",
                url = entry.url,
                statusCode = entry.statusCode,
                severity = entry.statusCode >= 500 and "HIGH" or "MEDIUM"
            })
        end
    end
    
    return anomalies
end
```

## Visualization

```lua
function NetworkMonitor:createUI(): ScreenGui
    local UIBuilder = require(script.Parent.ui_builder)
    local builder = UIBuilder.new()
    
    local screenGui = builder:createComponent("ScreenGui", {
        Name = "NetworkMonitorUI",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    })
    
    local frame = builder:card({
        size = UDim2.new(0, 800, 0, 600),
        padding = 16
    }, {screenGui})
    
    frame.Position = UDim2.new(0.5, -400, 0.5, -300)
    frame.AnchorPoint = Vector2.new(0.5, 0.5)
    
    -- Stats header
    local statsFrame = InstanceUtils.create("Frame", {
        Size = UDim2.new(1, 0, 0, 100),
        BackgroundTransparency = 1,
        LayoutOrder = 1
    }, {frame})
    
    builder:horizontalLayout()
    
    local stats = self:getStats()
    local statCards = {
        {"Sent", self:formatBytes(stats.totalSent) .. "/s", builder.theme.colors.primary},
        {"Received", self:formatBytes(stats.totalReceived) .. "/s", builder.theme.colors.success},
        {"Requests", tostring(stats.requestCount), builder.theme.colors.secondary},
        {"Avg Latency", string.format("%.0fms", stats.avgLatency * 1000), builder.theme.colors.warning}
    }
    
    for _, stat in ipairs(statCards) do
        local card = InstanceUtils.create("Frame", {
            Size = UDim2.new(0.25, -12, 1, 0),
            BackgroundColor3 = builder.theme.colors.surface,
            LayoutOrder = 1
        }, {statsFrame})
        
        InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, 8)}, {card})
        
        InstanceUtils.create("TextLabel", {
            Size = UDim2.new(1, 0, 0.5, 0),
            Text = stat[1],
            TextSize = 14,
            TextColor3 = builder.theme.colors.textMuted,
            Font = builder.theme.fonts.body,
            BackgroundTransparency = 1
        }, {card})
        
        InstanceUtils.create("TextLabel", {
            Size = UDim2.new(1, 0, 0.5, 0),
            Position = UDim2.new(0, 0, 0.5, 0),
            Text = stat[2],
            TextSize = 24,
            TextColor3 = stat[3],
            Font = builder.theme.fonts.heading,
            BackgroundTransparency = 1
        }, {card})
    end
    
    -- Traffic list
    local listFrame = InstanceUtils.create("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, -120),
        Position = UDim2.new(0, 0, 0, 120),
        BackgroundTransparency = 1,
        ScrollBarThickness = 6,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticCanvasSize.Y,
        LayoutOrder = 2
    }, {frame})
    
    builder:verticalLayout({Padding = UDim.new(0, 4)})
    
    -- Populate with recent traffic
    for i = math.max(1, #self.traffic - 50), #self.traffic do
        local entry = self.traffic[i]
        self:createTrafficEntry(listFrame, entry, i, builder)
    end
    
    -- Auto-update
    self:on("traffic", function(entry)
        self:createTrafficEntry(listFrame, entry, #self.traffic, builder)
    end)
    
    return screenGui
end

function NetworkMonitor:createTrafficEntry(parent: Instance, entry: TrafficEntry, index: number, builder: UIBuilder)
    local colors = {
        OUTGOING = builder.theme.colors.primary,
        INCOMING = builder.theme.colors.success,
        HTTP = builder.theme.colors.secondary
    }
    
    local item = InstanceUtils.create("Frame", {
        Size = UDim2.new(1, 0, 0, 40),
        BackgroundColor3 = builder.theme.colors.surface,
        BackgroundTransparency = 0.5,
        LayoutOrder = index
    }, {parent})
    
    InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, 4)}, {item})
    
    -- Direction indicator
    local dirColor = colors[entry.direction] or builder.theme.colors.text
    InstanceUtils.create("Frame", {
        Size = UDim2.new(0, 4, 1, 0),
        BackgroundColor3 = dirColor,
        BorderSizePixel = 0
    }, {item})
    
    InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, 4)}, {item:GetChildren()[1]})
    
    -- Remote/URL
    InstanceUtils.create("TextLabel", {
        Size = UDim2.new(0.5, -20, 1, 0),
        Position = UDim2.new(0, 10, 0, 0),
        Text = entry.remote or entry.url or "unknown",
        TextSize = 12,
        TextColor3 = builder.theme.colors.text,
        Font = builder.theme.fonts.mono,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        BackgroundTransparency = 1
    }, {item})
    
    -- Method
    InstanceUtils.create("TextLabel", {
        Size = UDim2.new(0.15, 0, 1, 0),
        Position = UDim2.new(0.5, 10, 0, 0),
        Text = entry.method or "",
        TextSize = 11,
        TextColor3 = builder.theme.colors.textMuted,
        Font = builder.theme.fonts.body,
        BackgroundTransparency = 1
    }, {item})
    
    -- Size
    local size = entry.size or entry.requestSize or 0
    InstanceUtils.create("TextLabel", {
        Size = UDim2.new(0.15, 0, 1, 0),
        Position = UDim2.new(0.65, 0, 0, 0),
        Text = self:formatBytes(size),
        TextSize = 11,
        TextColor3 = builder.theme.colors.textMuted,
        Font = builder.theme.fonts.mono,
        TextXAlignment = Enum.TextXAlignment.Right,
        BackgroundTransparency = 1
    }, {item})
    
    -- Latency
    if entry.latency then
        InstanceUtils.create("TextLabel", {
            Size = UDim2.new(0.15, 0, 1, 0),
            Position = UDim2.new(0.8, 0, 0, 0),
            Text = string.format("%.1fms", entry.latency * 1000),
            TextSize = 11,
            TextColor3 = entry.latency > 0.5 and builder.theme.colors.danger or builder.theme.colors.success,
            Font = builder.theme.fonts.mono,
            TextXAlignment = Enum.TextXAlignment.Right,
            BackgroundTransparency = 1
        }, {item})
    end
end

function NetworkMonitor:formatBytes(bytes: number): string
    if bytes < 1024 then return bytes .. " B" end
    if bytes < 1024^2 then return string.format("%.1f KB", bytes / 1024) end
    if bytes < 1024^3 then return string.format("%.1f MB", bytes / 1024^2) end
    return string.format("%.1f GB", bytes / 1024^3)
end
```

## Export & Integration

```lua
function NetworkMonitor:export(format: "json" | "csv" | "har"?): string
    format = format or "json"
    
    if format == "json" then
        return JSON.encode(self.traffic)
    elseif format == "csv" then
        local lines = {"timestamp,type,direction,remote,method,size,latency,statusCode"}
        for _, entry in ipairs(self.traffic) do
            table.insert(lines, string.format(
                "%f,%s,%s,%s,%s,%d,%.3f,%s",
                entry.timestamp,
                entry.type,
                entry.direction,
                entry.remote or entry.url or "",
                entry.method or "",
                entry.size or entry.requestSize or 0,
                entry.latency or 0,
                entry.statusCode or ""
            ))
        end
        return table.concat(lines, "\n")
    elseif format == "har" then
        -- HAR format for browser dev tools
        local har = {
            log = {
                version = "1.2",
                creator = {name = "GhostCode NetworkMonitor", version = "1.0"},
                entries = {}
            }
        }
        for _, entry in ipairs(self.traffic) do
            if entry.type == "HTTP" then
                table.insert(har.log.entries, {
                    startedDateTime = os.date("!%Y-%m-%dT%H:%M:%S.000Z", entry.timestamp),
                    time = (entry.latency or 0) * 1000,
                    request = {
                        method = entry.method,
                        url = entry.url,
                        headers = entry.headers or {},
                        bodySize = entry.requestSize or 0
                    },
                    response = {
                        status = entry.statusCode or 200,
                        bodySize = entry.responseSize or 0
                    }
                })
            end
        end
        return JSON.encode(har)
    end
end

function NetworkMonitor:integrateWithRemoteSpy(remoteSpy: RemoteSpy)
    remoteSpy:on("log", function(entry)
        self:recordTraffic({
            type = entry.type:gsub("Server", ""),
            direction = entry.type:find("Server") and "OUTGOING" or "INCOMING",
            remote = entry.remote,
            method = entry.type,
            args = entry.args,
            size = self:estimateSize(entry.args),
            timestamp = entry.timestamp
        })
    end)
end
```

## Configuration

```lua
type NetworkMonitorConfig = {
    maxHistory: number?,
    trackHttp: boolean?,
    trackRemotes: boolean?
}

type TrafficEntry = {
    timestamp: number,
    type: "RemoteEvent" | "RemoteFunction" | "HTTP",
    direction: "OUTGOING" | "INCOMING",
    remote: string?,
    url: string?,
    method: string,
    args: {any}?,
    size: number?,
    requestSize: number?,
    resultSize: number?,
    responseSize: number?,
    latency: number?,
    statusCode: number?
}

type NetworkStats = {
    totalSent: number,
    totalReceived: number,
    totalTraffic: number,
    requestCount: number,
    avgLatency: number,
    byRemote: {[string]: {sent: number, received: number, count: number, totalLatency: number}},
    byType: {[string]: number},
    bandwidth: {sent: number, received: number}
}

type Anomaly = {
    type: "HIGH_LATENCY" | "HIGH_FREQUENCY" | "LARGE_PAYLOAD" | "HTTP_ERROR",
    remote: string?,
    url: string?,
    avgLatency: number?,
    count: number?,
    size: number?,
    statusCode: number?,
    severity: "LOW" | "MEDIUM" | "HIGH"
}
```

## Usage Example

```lua
local NetworkMonitor = require(path.to.NetworkMonitor)

local monitor = NetworkMonitor.new({
    maxHistory = 5000,
    trackHttp = true,
    trackRemotes = true
})

monitor:start()

-- Get real-time stats
task.spawn(function()
    while true do
        task.wait(2)
        local stats = monitor:getStats()
        print(string.format("Bandwidth: %.1f KB/s up, %.1f KB/s down", 
            stats.bandwidth.sent / 1024, stats.bandwidth.received / 1024))
        print(string.format("Requests: %d, Avg Latency: %.1fms", 
            stats.requestCount, stats.avgLatency * 1000))
    end
end)

-- Check anomalies
task.spawn(function()
    while true do
        task.wait(30)
        local anomalies = monitor:analyzeAnomalies()
        for _, anomaly in ipairs(anomalies) do
            warn("ANOMALY:", anomaly.type, anomaly.remote or anomaly.url, anomaly.severity)
        end
    end
end)

-- Export for analysis
local json = monitor:export("json")
writefile("network_traffic.json", json)

-- HAR export for Chrome DevTools
local har = monitor:export("har")
writefile("network_traffic.har", har)

-- UI
local ui = monitor:createUI()
ui.Parent = game:GetService("CoreGui")
```