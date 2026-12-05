# Luau Patterns for GhostCode Skills

## Overview
Common patterns and utilities used across GhostCode skills for autonomous operation in Roblox.

## Skill Architecture

### Base Skill Class
```lua
local Skill = {}
Skill.__index = Skill

function Skill.new(name: string, config: SkillConfig?)
    local self = setmetatable({}, Skill)
    self.name = name
    self.enabled = true
    self.config = config or {}
    self.dependencies = {}
    self.state = {}
    self.events = {}
    return self
end

function Skill:enable()
    self.enabled = true
    self:onEnable()
end

function Skill:disable()
    self.enabled = false
    self:onDisable()
end

function Skill:onEnable() end
function Skill:onDisable() end

function Skill:execute(...)
    if not self.enabled then return end
    return self:run(...)
end

function Skill:run(...)
    error("Skill:run() must be implemented by subclass")
end

function Skill:emit(event: string, ...)
    local listeners = self.events[event]
    if listeners then
        for _, callback in ipairs(listeners) do
            callback(...)
        end
    end
end

function Skill:on(event: string, callback: (...any) -> ())
    self.events[event] = self.events[event] or {}
    table.insert(self.events[event], callback)
end

return Skill
```

### Skill Manager
```lua
local SkillManager = {}
SkillManager.__index = SkillManager

function SkillManager.new()
    local self = setmetatable({}, SkillManager)
    self.skills = {}
    self.executionOrder = {}
    self.running = false
    return self
end

function SkillManager:register(skill: Skill)
    self.skills[skill.name] = skill
    table.insert(self.executionOrder, skill.name)
end

function SkillManager:unregister(name: string)
    self.skills[name] = nil
    for i, n in ipairs(self.executionOrder) do
        if n == name then
            table.remove(self.executionOrder, i)
            break
        end
    end
end

function SkillManager:get(name: string): Skill?
    return self.skills[name]
end

function SkillManager:execute(name: string, ...)
    local skill = self.skills[name]
    if skill and skill.enabled then
        return skill:execute(...)
    end
end

function SkillManager:executeAll(...)
    local results = {}
    for _, name in ipairs(self.executionOrder) do
        local skill = self.skills[name]
        if skill and skill.enabled then
            results[name] = skill:execute(...)
        end
    end
    return results
end

function SkillManager:start()
    self.running = true
    task.spawn(function()
        while self.running do
            self:executeAll()
            task.wait(self.config?.interval or 1)
        end
    end)
end

function SkillManager:stop()
    self.running = false
end

return SkillManager
```

## Roblox Instance Utilities

### Instance Creation Helpers
```lua
local InstanceUtils = {}

function InstanceUtils.create(className: string, properties: {[string]: any}, children: {Instance}?): Instance
    local instance = Instance.new(className)
    
    for prop, value in pairs(properties) do
        instance[prop] = value
    end
    
    if children then
        for _, child in ipairs(children) do
            child.Parent = instance
        end
    end
    
    return instance
end

function InstanceUtils.createUI(className: string, props: {[string]: any}): Instance
    return InstanceUtils.create(className, props)
end

-- Fluent-style builder
function InstanceUtils.builder(className: string)
    local instance = Instance.new(className)
    local builder = {}
    
    setmetatable(builder, {
        __index = function(_, key)
            return function(value)
                instance[key] = value
                return builder
            end
        end,
        __call = function(_, children)
            if children then
                for _, child in ipairs(children) do
                    child.Parent = instance
                end
            end
            return instance
        end
    })
    
    return builder
end

-- Usage:
-- local frame = InstanceUtils.builder("Frame")
--     .Size(UDim2.new(1, 0, 1, 0))
--     .BackgroundColor3(Color3.new(0, 0, 0))
--     .BackgroundTransparency(0.5)
--     {
--         InstanceUtils.builder("TextLabel")
--             .Text("Hello")
--             .Size(UDim2.new(1, 0, 0, 50))
--             ()
--     }

return InstanceUtils
```

### Instance Search & Traversal
```lua
local InstanceSearch = {}

function InstanceSearch.findFirstAncestorOfClass(instance: Instance, className: string): Instance?
    local current = instance.Parent
    while current do
        if current:IsA(className) then
            return current
        end
        current = current.Parent
    end
    return nil
end

function InstanceSearch.findAllDescendants(instance: Instance, predicate: (Instance) -> boolean): {Instance}
    local results = {}
    local function search(inst)
        if predicate(inst) then
            table.insert(results, inst)
        end
        for _, child in ipairs(inst:GetChildren()) do
            search(child)
        end
    end
    search(instance)
    return results
end

function InstanceSearch.findByName(instance: Instance, name: string): Instance?
    return instance:FindFirstChild(name, true)
end

function InstanceSearch.findByClass(instance: Instance, className: string): {Instance}
    return InstanceSearch.findAllDescendants(instance, function(inst)
        return inst:IsA(className)
    end)
end

function InstanceSearch.getPath(instance: Instance): string
    local parts = {}
    local current = instance
    while current and current ~= game do
        table.insert(parts, 1, current.Name)
        current = current.Parent
    end
    return "game." .. table.concat(parts, ".")
end

return InstanceSearch
```

## Data Serialization

### Table Serialization
```lua
local Serialize = {}

function Serialize.toString(value: any, depth: number?): string
    depth = depth or 0
    if depth > 10 then return "<max depth>" end
    
    local t = type(value)
    
    if t == "nil" then
        return "nil"
    elseif t == "boolean" or t == "number" then
        return tostring(value)
    elseif t == "string" then
        return string.format("%q", value)
    elseif t == "table" then
        local parts = {"{"}
        local isArray = #value > 0
        local maxKey = 0
        
        for k, v in pairs(value) do
            if type(k) == "number" and k > maxKey then
                maxKey = k
            end
        end
        
        if isArray and maxKey == #value then
            for i, v in ipairs(value) do
                table.insert(parts, Serialize.toString(v, depth + 1))
                if i < #value then table.insert(parts, ", ") end
            end
        else
            local first = true
            for k, v in pairs(value) do
                if not first then table.insert(parts, ", ") end
                first = false
                
                local keyStr
                if type(k) == "string" and k:match("^[%a_][%w_]*$") then
                    keyStr = k
                else
                    keyStr = "[" .. Serialize.toString(k, depth + 1) .. "]"
                end
                
                table.insert(parts, keyStr .. " = " .. Serialize.toString(v, depth + 1))
            end
        end
        
        table.insert(parts, "}")
        return table.concat(parts)
    elseif t == "function" then
        return "<function>"
    elseif t == "userdata" then
        return "<userdata: " .. tostring(value) .. ">"
    else
        return "<" .. t .. ">"
    end
end

function Serialize.toCode(value: any): string
    return "return " .. Serialize.toString(value)
end

function Serialize.load(code: string): any
    local fn, err = loadstring(code)
    if not fn then error(err) end
    return fn()
end

return Serialize
```

### JSON Helpers
```lua
local HttpService = game:GetService("HttpService")
local JSON = {}

function JSON.encode(data: any): string
    return HttpService:JSONEncode(data)
end

function JSON.decode(str: string): any
    local success, result = pcall(function()
        return HttpService:JSONDecode(str)
    end)
    if not success then
        warn("JSON decode failed:", result)
        return nil
    end
    return result
end

function JSON.pretty(data: any): string
    -- Custom pretty print for debugging
    return Serialize.toString(data)
end

return JSON
```

## Event Handling

### Signal Wrapper
```lua
local Signal = {}
Signal.__index = Signal

function Signal.new()
    return setmetatable({_callbacks = {}}, Signal)
end

function Signal:connect(callback: (...any) -> ()): RBXScriptConnection
    local connection = {}
    connection._callback = callback
    connection._connected = true
    
    table.insert(self._callbacks, connection)
    
    function connection:Disconnect()
        self._connected = false
        for i, conn in ipairs(self._callbacks) do
            if conn == self then
                table.remove(self._callbacks, i)
                break
            end
        end
    end
    
    return connection
end

function Signal:fire(...)
    for _, conn in ipairs(self._callbacks) do
        if conn._connected then
            task.spawn(conn._callback, ...)
        end
    end
end

function Signal:wait()
    local thread = coroutine.running()
    local conn
    conn = self:connect(function(...)
        conn:Disconnect()
        task.spawn(thread, ...)
    end)
    return coroutine.yield()
end

function Signal:once(callback)
    local conn
    conn = self:connect(function(...)
        conn:Disconnect()
        callback(...)
    end)
end

return Signal
```

### Event Bus (Global Events)
```lua
local EventBus = {}
EventBus.__index = EventBus
EventBus._channels = {}

function EventBus.getChannel(name: string): Signal
    EventBus._channels[name] = EventBus._channels[name] or Signal.new()
    return EventBus._channels[name]
end

function EventBus.publish(channel: string, ...)
    local ch = EventBus._channels[channel]
    if ch then ch:fire(...) end
end

function EventBus.subscribe(channel: string, callback: (...any) -> ()): RBXScriptConnection
    return EventBus.getChannel(channel):connect(callback)
end

function EventBus.once(channel: string, callback: (...any) -> ())
    EventBus.getChannel(channel):once(callback)
end

return EventBus
```

## State Management

### Simple State Machine
```lua
local StateMachine = {}
StateMachine.__index = StateMachine

function StateMachine.new(initialState: string, states: {[string]: StateDefinition})
    local self = setmetatable({}, StateMachine)
    self.currentState = initialState
    self.states = states
    self.stateData = {}
    self.transitions = {}
    return self
end

function StateMachine:transition(toState: string, ...)
    local fromState = self.currentState
    local fromDef = self.states[fromState]
    local toDef = self.states[toState]
    
    if not toDef then
        warn("Unknown state: " .. toState)
        return false
    end
    
    -- Check if transition allowed
    if fromDef.transitions and not table.find(fromDef.transitions, toState) then
        warn("Invalid transition: " .. fromState .. " -> " .. toState)
        return false
    end
    
    -- Exit current state
    if fromDef.onExit then
        fromDef.onExit(self, self.stateData)
    end
    
    -- Enter new state
    self.currentState = toState
    if toDef.onEnter then
        toDef.onEnter(self, self.stateData, ...)
    end
    
    -- Fire transition event
    if self.onTransition then
        self.onTransition(fromState, toState)
    end
    
    return true
end

function StateMachine:update(dt: number)
    local stateDef = self.states[self.currentState]
    if stateDef and stateDef.onUpdate then
        stateDef.onUpdate(self, self.stateData, dt)
    end
end

function StateMachine:getState(): string
    return self.currentState
end

function StateMachine:setData(key: string, value: any)
    self.stateData[key] = value
end

function StateMachine:getData(key: string): any
    return self.stateData[key]
end

-- State definition:
-- {
--     onEnter = function(self, data, ...) end,
--     onExit = function(self, data) end,
--     onUpdate = function(self, data, dt) end,
--     transitions = {"StateA", "StateB"} -- allowed transitions
-- }

return StateMachine
```

## Async Patterns

### Promise-like Pattern
```lua
local Promise = {}
Promise.__index = Promise

function Promise.new(executor: (resolve: (value: any) -> (), reject: (error: any) -> ()) -> ())
    local self = setmetatable({}, Promise)
    self._state = "pending"
    self._value = nil
    self._error = nil
    self._callbacks = {}
    
    local function resolve(value)
        if self._state ~= "pending" then return end
        self._state = "resolved"
        self._value = value
        for _, cb in ipairs(self._callbacks) do
            if cb.onResolve then
                task.spawn(cb.onResolve, value)
            end
        end
        self._callbacks = {}
    end
    
    local function reject(error)
        if self._state ~= "pending" then return end
        self._state = "rejected"
        self._error = error
        for _, cb in ipairs(self._callbacks) do
            if cb.onReject then
                task.spawn(cb.onReject, error)
            end
        end
        self._callbacks = {}
    end
    
    task.spawn(function()
        local success, err = pcall(executor, resolve, reject)
        if not success then
            reject(err)
        end
    end)
    
    return self
end

function Promise:then(onResolve: (value: any) -> any, onReject: (error: any) -> any?): Promise
    return Promise.new(function(resolve, reject)
        local function handle()
            if self._state == "resolved" then
                if onResolve then
                    local success, result = pcall(onResolve, self._value)
                    if success then resolve(result) else reject(result) end
                else
                    resolve(self._value)
                end
            elseif self._state == "rejected" then
                if onReject then
                    local success, result = pcall(onReject, self._error)
                    if success then resolve(result) else reject(result) end
                else
                    reject(self._error)
                end
            else
                table.insert(self._callbacks, {onResolve = onResolve, onReject = onReject})
            end
        end
        handle()
    end)
end

function Promise:catch(onReject: (error: any) -> any): Promise
    return self:then(nil, onReject)
end

function Promise:finally(onFinally: () -> ()): Promise
    return self:then(
        function(v) onFinally() return v end,
        function(e) onFinally() return Promise.reject(e) end
    )
end

function Promise.resolve(value: any): Promise
    return Promise.new(function(resolve) resolve(value) end)
end

function Promise.reject(error: any): Promise
    return Promise.new(function(_, reject) reject(error) end)
end

function Promise.all(promises: {Promise}): Promise
    return Promise.new(function(resolve, reject)
        local results = {}
        local completed = 0
        for i, p in ipairs(promises) do
            p:then(function(v)
                results[i] = v
                completed += 1
                if completed == #promises then
                    resolve(results)
                end
            end):catch(reject)
        end
    end)
end

function Promise.race(promises: {Promise}): Promise
    return Promise.new(function(resolve, reject)
        for _, p in ipairs(promises) do
            p:then(resolve):catch(reject)
        end
    end)
end

return Promise
```

### Task Scheduler
```lua
local Scheduler = {}
Scheduler.__index = Scheduler

function Scheduler.new()
    local self = setmetatable({}, Scheduler)
    self.tasks = {}
    self.running = true
    return self
end

function Scheduler:schedule(delay: number, callback: () -> (), recurring: boolean?): number
    local id = #self.tasks + 1
    local task = {
        id = id,
        delay = delay,
        callback = callback,
        recurring = recurring or false,
        nextRun = tick() + delay
    }
    self.tasks[id] = task
    return id
end

function Scheduler:cancel(id: number)
    self.tasks[id] = nil
end

function Scheduler:update()
    local now = tick()
    for id, task in pairs(self.tasks) do
        if now >= task.nextRun then
            local success, err = pcall(task.callback)
            if not success then
                warn("Scheduled task error:", err)
            end
            
            if task.recurring then
                task.nextRun = now + task.delay
            else
                self.tasks[id] = nil
            end
        end
    end
end

function Scheduler:start()
    self.running = true
    task.spawn(function()
        while self.running do
            self:update()
            task.wait(0.1)
        end
    end)
end

function Scheduler:stop()
    self.running = false
end

return Scheduler
```

## Remote Communication

### Remote Wrapper
```lua
local Remote = {}
Remote.__index = Remote

function Remote.createEvent(name: string, parent: Instance?): RemoteEvent
    local remote = Instance.new("RemoteEvent")
    remote.Name = name
    parent = parent or game:GetService("ReplicatedStorage")
    remote.Parent = parent
    return remote
end

function Remote.createFunction(name: string, parent: Instance?): RemoteFunction
    local remote = Instance.new("RemoteFunction")
    remote.Name = name
    parent = parent or game:GetService("ReplicatedStorage")
    remote.Parent = parent
    return remote
end

function Remote.getEvent(name: string): RemoteEvent?
    return game:GetService("ReplicatedStorage"):FindFirstChild(name, true)
end

function Remote.getFunction(name: string): RemoteFunction?
    return game:GetService("ReplicatedStorage"):FindFirstChild(name, true)
end

-- Client-side fire with promise
function Remote.fireServer(event: RemoteEvent, ...): Promise
    return Promise.new(function(resolve, reject)
        local conn
        conn = event.OnClientEvent:Connect(function(...)
            conn:Disconnect()
            resolve(...)
        end)
        
        event:FireServer(...)
        
        -- Timeout
        task.delay(5, function()
            if conn.Connected then
                conn:Disconnect()
                reject("Remote timeout")
            end
        end)
    end)
end

function Remote.invokeServer(func: RemoteFunction, ...): Promise
    return Promise.new(function(resolve, reject)
        task.spawn(function()
            local success, result = pcall(function()
                return func:InvokeServer(...)
            end)
            if success then
                resolve(result)
            else
                reject(result)
            end
        end)
    end)
end

return Remote
```

## Logging & Debugging

### Logger
```lua
local Logger = {}
Logger.__index = Logger
Logger.LEVELS = {DEBUG = 1, INFO = 2, WARN = 3, ERROR = 4}

function Logger.new(name: string, minLevel: number?)
    return setmetatable({
        name = name,
        minLevel = minLevel or Logger.LEVELS.INFO
    }, Logger)
end

function Logger:log(level: number, message: string, ...)
    if level < self.minLevel then return end
    
    local levelNames = {"DEBUG", "INFO", "WARN", "ERROR"}
    local timestamp = os.date("%H:%M:%S")
    local formatted = string.format("[%s] [%s] [%s] %s", timestamp, levelNames[level], self.name, message:format(...))
    
    if level >= Logger.LEVELS.ERROR then
        error(formatted, 2)
    elseif level >= Logger.LEVELS.WARN then
        warn(formatted)
    else
        print(formatted)
    end
end

function Logger:debug(msg, ...) self:log(Logger.LEVELS.DEBUG, msg, ...) end
function Logger:info(msg, ...) self:log(Logger.LEVELS.INFO, msg, ...) end
function Logger:warn(msg, ...) self:log(Logger.LEVELS.WARN, msg, ...) end
function Logger:error(msg, ...) self:log(Logger.LEVELS.ERROR, msg, ...) end

return Logger
```

## Math & Geometry Helpers

### Vector3 Extensions
```lua
local Vector3Utils = {}

function Vector3Utils.lerp(a: Vector3, b: Vector3, t: number): Vector3
    return a + (b - a) * t
end

function Vector3Utils.clamp(v: Vector3, min: Vector3, max: Vector3): Vector3
    return Vector3.new(
        math.clamp(v.X, min.X, max.X),
        math.clamp(v.Y, min.Y, max.Y),
        math.clamp(v.Z, min.Z, max.Z)
    )
end

function Vector3Utils.round(v: Vector3, precision: number?): Vector3
    precision = precision or 1
    return Vector3.new(
        math.round(v.X / precision) * precision,
        math.round(v.Y / precision) * precision,
        math.round(v.Z / precision) * precision
    )
end

function Vector3Utils.distance(a: Vector3, b: Vector3): number
    return (a - b).Magnitude
end

function Vector3Utils.distance2D(a: Vector3, b: Vector3): number
    return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

function Vector3Utils.flat(v: Vector3): Vector3
    return Vector3.new(v.X, 0, v.Z)
end

return Vector3Utils
```

### CFrame Helpers
```lua
local CFrameUtils = {}

function CFrameUtils.lookAt(from: Vector3, to: Vector3, up: Vector3?): CFrame
    up = up or Vector3.new(0, 1, 0)
    return CFrame.lookAt(from, to, up)
end

function CFrameUtils.lerp(a: CFrame, b: CFrame, t: number): CFrame
    return a:Lerp(b, t)
end

function CFrameUtils.getYaw(cframe: CFrame): number
    local _, y, _ = cframe:ToEulerAnglesYXZ()
    return y
end

function CFrameUtils.setYaw(cframe: CFrame, yaw: number): CFrame
    local _, p, r = cframe:ToEulerAnglesYXZ()
    return CFrame.fromEulerAnglesYXZ(p, yaw, r) + cframe.Position
end

function CFrameUtils.offset(cframe: CFrame, offset: Vector3): CFrame
    return cframe * CFrame.new(offset)
end

return CFrameUtils
```

## Common Skill Templates

### Scanner Skill Template
```lua
-- Template for scanning/auditing skills
local ScannerSkill = {}
ScannerSkill.__index = ScannerSkill
setmetatable(ScannerSkill, Skill)

function ScannerSkill.new(name: string, scanTargets: {Instance})
    local self = Skill.new(name)
    setmetatable(self, ScannerSkill)
    self.scanTargets = scanTargets or {game:GetService("ReplicatedStorage"), workspace}
    self.results = {}
    self.callbacks = {}
    return self
end

function ScannerSkill:addTarget(target: Instance)
    table.insert(self.scanTargets, target)
end

function ScannerSkill:registerCheck(name: string, callback: (Instance) -> (boolean, string?))
    self.callbacks[name] = callback
end

function ScannerSkill:scan(): ScanResults
    self.results = {}
    
    for _, target in ipairs(self.scanTargets) do
        self:scanInstance(target)
    end
    
    return self.results
end

function ScannerSkill:scanInstance(instance: Instance)
    for checkName, callback in pairs(self.callbacks) do
        local success, issue = pcall(callback, instance)
        if success and issue then
            table.insert(self.results, {
                instance = instance,
                path = InstanceSearch.getPath(instance),
                check = checkName,
                issue = issue,
                timestamp = tick()
            })
        end
    end
    
    for _, child in ipairs(instance:GetChildren()) do
        self:scanInstance(child)
    end
end

function ScannerSkill:run()
    return self:scan()
end

return ScannerSkill
```

### Executor Skill Template
```lua
-- Template for code execution skills
local ExecutorSkill = {}
ExecutorSkill.__index = ExecutorSkill
setmetatable(ExecutorSkill, Skill)

function ExecutorSkill.new(name: string, sandboxConfig: SandboxConfig?)
    local self = Skill.new(name)
    setmetatable(self, ExecutorSkill)
    self.sandbox = sandboxConfig or {}
    self.environment = self:createEnvironment()
    self.history = {}
    return self
end

function ExecutorSkill:createEnvironment(): table
    local env = {
        print = print,
        warn = warn,
        error = error,
        pcall = pcall,
        xpcall = xpcall,
        type = type,
        tostring = tostring,
        tonumber = tonumber,
        math = math,
        string = string,
        table = table,
        pairs = pairs,
        ipairs = ipairs,
        next = next,
        select = select,
        unpack = table.unpack,
        Vector3 = Vector3,
        Vector2 = Vector2,
        CFrame = CFrame,
        Color3 = Color3,
        UDim2 = UDim2,
        UDim = UDim,
        BrickColor = BrickColor,
        Enum = Enum,
        Instance = Instance,
        game = game,
        workspace = workspace,
        script = script,
        -- Restricted: require, loadstring, getfenv, setfenv, debug
    }
    
    -- Apply sandbox restrictions
    if self.sandbox.disableRequire then env.require = nil end
    if self.sandbox.disableLoadstring then env.loadstring = nil end
    if self.sandbox.disableDebug then env.debug = nil end
    
    return env
end

function ExecutorSkill:execute(code: string): ExecutionResult
    local fn, compileErr = loadstring(code)
    if not fn then
        return {success = false, error = compileErr, type = "compile"}
    end
    
    setfenv(fn, self.environment)
    
    local success, result = pcall(fn)
    local execResult = {
        success = success,
        result = result,
        error = success and nil or result,
        type = success and "success" or "runtime",
        timestamp = tick()
    }
    
    table.insert(self.history, {code = code, result = execResult})
    return execResult
end

function ExecutorSkill:run(code: string)
    return self:execute(code)
end

return ExecutorSkill
```