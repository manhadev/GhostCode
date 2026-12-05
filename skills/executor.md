# Executor Skill Reference

## Overview
The Executor skill runs arbitrary Luau code with configurable sandboxing, timeout protection, and output capture. Essential for dynamic code execution in GhostCode.

## Architecture

```lua
local Executor = {}
Executor.__index = Executor

function Executor.new(config: ExecutorConfig?)
    local self = setmetatable({}, Executor)
    self.config = config or {}
    self.sandbox = self.config.sandbox or Executor.DefaultSandbox
    self.timeout = self.config.timeout or 5
    self.maxOutputLength = self.config.maxOutputLength or 10000
    self.history = {}
    self.logger = Logger.new("Executor")
    return self
end

-- Default sandbox configuration
Executor.DefaultSandbox = {
    -- Global access
    allowGame = true,
    allowWorkspace = true,
    allowPlayers = true,
    allowReplicatedStorage = true,
    allowRunService = true,
    allowUserInputService = true,
    allowTweenService = true,
    allowHttpService = false,
    allowDataStoreService = false,
    allowMarketplaceService = false,
    allowTeleportService = false,
    
    -- Dangerous functions
    allowLoadstring = false,
    allowRequire = false,
    allowGetfenv = false,
    allowSetfenv = false,
    allowDebug = false,
    allowOs = false,
    allowIo = false,
    
    -- Instance creation
    allowInstanceNew = true,
    allowedInstanceTypes = {"Part", "Frame", "TextLabel", "TextButton", "Script", "LocalScript", "ModuleScript", "RemoteEvent", "RemoteFunction", "Folder", "Model"},
    
    -- Property access
    allowSetParent = true,
    allowDestroy = true,
    
    -- Networking
    allowFireServer = false,
    allowInvokeServer = false,
    
    -- Custom globals
    customGlobals = {}
}
```

## Environment Creation

```lua
function Executor:createEnvironment(overrides: SandboxConfig?): table
    local sandbox = merge(self.sandbox, overrides or {})
    local env = {}
    
    -- Safe globals
    local safeGlobals = {
        -- Basic Lua
        assert = assert,
        error = error,
        ipairs = ipairs,
        next = next,
        pairs = pairs,
        pcall = pcall,
        xpcall = xpcall,
        rawequal = rawequal,
        rawget = rawget,
        rawset = rawset,
        select = select,
        tonumber = tonumber,
        tostring = tostring,
        type = type,
        unpack = table.unpack,
        _VERSION = _VERSION,
        
        -- Math
        math = {
            abs = math.abs,
            acos = math.acos,
            asin = math.asin,
            atan = math.atan,
            atan2 = math.atan2,
            ceil = math.ceil,
            cos = math.cos,
            cosh = math.cosh,
            deg = math.deg,
            exp = math.exp,
            floor = math.floor,
            fmod = math.fmod,
            frexp = math.frexp,
            huge = math.huge,
            ldexp = math.ldexp,
            log = math.log,
            log10 = math.log10,
            max = math.max,
            min = math.min,
            modf = math.modf,
            pi = math.pi,
            pow = math.pow,
            rad = math.rad,
            random = math.random,
            randomseed = math.randomseed,
            sin = math.sin,
            sinh = math.sinh,
            sqrt = math.sqrt,
            tan = math.tan,
            tanh = math.tanh,
            clamp = math.clamp,
            sign = math.sign,
            round = math.round,
        },
        
        -- String
        string = {
            byte = string.byte,
            char = string.char,
            dump = string.dump,
            find = string.find,
            format = string.format,
            gmatch = string.gmatch,
            gsub = string.gsub,
            len = string.len,
            lower = string.lower,
            match = string.match,
            rep = string.rep,
            reverse = string.reverse,
            sub = string.sub,
            upper = string.upper,
            split = string.split,
            pack = string.pack,
            unpack = string.unpack,
        },
        
        -- Table
        table = {
            concat = table.concat,
            insert = table.insert,
            remove = table.remove,
            sort = table.sort,
            pack = table.pack,
            unpack = table.unpack,
            move = table.move,
            create = table.create,
            find = table.find,
            foreach = table.foreach,
            foreachi = table.foreachi,
            getn = table.getn,
            maxn = table.maxn,
        },
        
        -- Coroutine
        coroutine = {
            create = coroutine.create,
            resume = coroutine.resume,
            running = coroutine.running,
            status = coroutine.status,
            wrap = coroutine.wrap,
            yield = coroutine.yield,
            isyieldable = coroutine.isyieldable,
        },
        
        -- Bit32
        bit32 = bit32,
        
        -- Vector/Math types
        Vector2 = Vector2,
        Vector3 = Vector3,
        Vector3int16 = Vector3int16,
        CFrame = CFrame,
        Color3 = Color3,
        ColorSequence = ColorSequence,
        ColorSequenceKeypoint = ColorSequenceKeypoint,
        NumberRange = NumberRange,
        NumberSequence = NumberSequence,
        NumberSequenceKeypoint = NumberSequenceKeypoint,
        Rect = Rect,
        Region3 = Region3,
        Region3int16 = Region3int16,
        UDim = UDim,
        UDim2 = UDim2,
        Ray = Ray,
        Faces = Faces,
        Axes = Axes,
        BrickColor = BrickColor,
        Enum = Enum,
        
        -- Instance
        Instance = sandbox.allowInstanceNew and Instance or nil,
        
        -- Task library
        task = {
            wait = task.wait,
            spawn = task.spawn,
            delay = task.delay,
            defer = task.defer,
            synchronize = task.synchronize,
            deserialize = task.deserialize,
            cancel = task.cancel,
        },
        
        -- Custom print/warn/error with capture
        print = function(...)
            return self:captureOutput("print", ...)
        end,
        warn = function(...)
            return self:captureOutput("warn", ...)
        end,
        error = function(msg, level)
            return self:captureOutput("error", msg, level)
        end,
    }
    
    -- Merge safe globals
    for k, v in pairs(safeGlobals) do
        env[k] = v
    end
    
    -- Roblox services (conditional)
    if sandbox.allowGame then env.game = game end
    if sandbox.allowWorkspace then env.workspace = workspace end
    if sandbox.allowPlayers then env.Players = game:GetService("Players") end
    if sandbox.allowReplicatedStorage then env.ReplicatedStorage = game:GetService("ReplicatedStorage") end
    if sandbox.allowRunService then env.RunService = game:GetService("RunService") end
    if sandbox.allowUserInputService then env.UserInputService = game:GetService("UserInputService") end
    if sandbox.allowTweenService then env.TweenService = game:GetService("TweenService") end
    if sandbox.allowHttpService then env.HttpService = game:GetService("HttpService") end
    if sandbox.allowDataStoreService then env.DataStoreService = game:GetService("DataStoreService") end
    if sandbox.allowMarketplaceService then env.MarketplaceService = game:GetService("MarketplaceService") end
    if sandbox.allowTeleportService then env.TeleportService = game:GetService("TeleportService") end
    
    -- Dangerous functions (conditional)
    if sandbox.allowLoadstring then env.loadstring = loadstring end
    if sandbox.allowRequire then env.require = require end
    if sandbox.allowGetfenv then env.getfenv = getfenv end
    if sandbox.allowSetfenv then env.setfenv = setfenv end
    if sandbox.allowDebug then env.debug = debug end
    
    -- Restricted Instance.new
    if sandbox.allowInstanceNew and sandbox.allowedInstanceTypes then
        local allowedTypes = {}
        for _, t in ipairs(sandbox.allowedInstanceTypes) do
            allowedTypes[t] = true
        end
        env.Instance = {
            new = function(className: string, parent: Instance?)
                if not allowedTypes[className] then
                    error("Instance type not allowed: " .. className, 2)
                end
                return Instance.new(className, parent)
            end
        }
    end
    
    -- Restricted parenting
    if not sandbox.allowSetParent then
        -- Override Parent setter
        local originalParent = nil
        -- Would need metatable magic to fully restrict
    end
    
    -- Custom globals
    for k, v in pairs(sandbox.customGlobals) do
        env[k] = v
    end
    
    -- Script reference
    env.script = script
    
    return env
end
```

## Code Execution

```lua
function Executor:execute(code: string, envOverrides: SandboxConfig?): ExecutionResult
    local startTime = os.clock()
    local result = {
        success = false,
        output = "",
        error = nil,
        returnValue = nil,
        duration = 0,
        truncated = false
    }
    
    -- Compile
    local fn, compileErr = loadstring(code)
    if not fn then
        result.error = "Compile error: " .. compileErr
        result.duration = os.clock() - startTime
        self:addToHistory(code, result)
        return result
    end
    
    -- Set environment
    local env = self:createEnvironment(envOverrides)
    setfenv(fn, env)
    
    -- Capture output
    local outputBuffer = {}
    local originalPrint = print
    local originalWarn = warn
    local originalError = error
    
    -- Execute with timeout
    local thread = coroutine.create(fn)
    local timeoutThread = task.delay(self.timeout, function()
        if coroutine.status(thread) ~= "dead" then
            task.cancel(thread)
            result.error = "Execution timeout (" .. self.timeout .. "s)"
        end
    end)
    
    local success, err = coroutine.resume(thread)
    task.cancel(timeoutThread)
    
    result.duration = os.clock() - startTime
    
    if success then
        result.success = true
        result.returnValue = err -- Return value from coroutine
        result.output = table.concat(outputBuffer, "\n")
    else
        result.error = err
        result.output = table.concat(outputBuffer, "\n")
    end
    
    -- Truncate output if too long
    if #result.output > self.maxOutputLength then
        result.output = result.output:sub(1, self.maxOutputLength) .. "\n... [truncated]"
        result.truncated = true
    end
    
    self:addToHistory(code, result)
    return result
end

function Executor:captureOutput(level: string, ...): ()
    local args = {...}
    local strs = {}
    for _, v in ipairs(args) do
        table.insert(strs, tostring(v))
    end
    table.insert(self._outputBuffer, "[" .. level:upper() .. "] " .. table.concat(strs, "\t"))
end

function Executor:executeAsync(code: string, callback: (ExecutionResult) -> ())
    task.spawn(function()
        local result = self:execute(code)
        callback(result)
    end)
end

function Executor:executeWithPromise(code: string): Promise
    return Promise.new(function(resolve, reject)
        self:executeAsync(code, function(result)
            if result.success then
                resolve(result)
            else
                reject(result.error)
            end
        end)
    end)
end
```

## REPL Support

```lua
function Executor:createREPL(): REPL
    local repl = {
        history = {},
        historyIndex = 0,
        multiline = false,
        buffer = "",
        executor = self
    }
    
    function repl:eval(line: string): ExecutionResult
        if self.multiline then
            self.buffer = self.buffer .. "\n" .. line
            -- Check if block is complete
            if self:isBlockComplete(self.buffer) then
                self.multiline = false
                local code = self.buffer
                self.buffer = ""
                return self.executor:execute(code)
            else
                return {success = true, output = "...", multiline = true}
            end
        else
            -- Check if starts a block
            if self:startsBlock(line) then
                self.multiline = true
                self.buffer = line
                return {success = true, output = "...", multiline = true}
            else
                table.insert(self.history, line)
                self.historyIndex = #self.history + 1
                return self.executor:execute(line)
            end
        end
    end
    
    function repl:startsBlock(line: string): boolean
        local blockStarters = {"function", "if", "for", "while", "repeat", "do", "then", "else", "elseif"}
        for _, starter in ipairs(blockStarters) do
            if line:match("^%s*" .. starter) then return true end
        end
        return line:sub(-1) == "\\" -- Line continuation
    end
    
    function repl:isBlockComplete(code: string): boolean
        -- Simple heuristic: count ends vs starts
        local starts = 0
        local ends = 0
        for word in code:gmatch("%w+") do
            if word == "function" or word == "if" or word == "for" or word == "while" or word == "repeat" or word == "do" then
                starts += 1
            elseif word == "end" or word == "until" then
                ends += 1
            end
        end
        return ends >= starts
    end
    
    function repl:up(): string?
        if self.historyIndex > 1 then
            self.historyIndex -= 1
            return self.history[self.historyIndex]
        end
    end
    
    function repl:down(): string?
        if self.historyIndex < #self.history then
            self.historyIndex += 1
            return self.history[self.historyIndex]
        end
    end
    
    return repl
end
```

## Script Execution

```lua
function Executor:runScript(scriptInstance: BaseScript): ExecutionResult
    if not scriptInstance.Source or scriptInstance.Source == "" then
        return {success = false, error = "Script is empty"}
    end
    
    -- For LocalScripts, run in client context
    -- For Scripts, would need server context (not possible from client)
    if scriptInstance:IsA("LocalScript") then
        return self:execute(scriptInstance.Source)
    else
        return {success = false, error = "Cannot run server Script from client"}
    end
end

function Executor:runModule(moduleScript: ModuleScript): any
    if not moduleScript.Source or moduleScript.Source == "" then
        return nil, "ModuleScript is empty"
    end
    
    local result = self:execute(moduleScript.Source)
    if result.success and result.returnValue then
        return result.returnValue
    end
    return nil, result.error
end
```

## Safety & Monitoring

```lua
function Executor:setTimeout(seconds: number)
    self.timeout = math.max(0.1, seconds)
end

function Executor:setMaxOutputLength(length: number)
    self.maxOutputLength = math.max(100, length)
end

function Executor:addAllowedInstanceType(className: string)
    if self.sandbox.allowedInstanceTypes then
        table.insert(self.sandbox.allowedInstanceTypes, className)
    end
end

function Executor:removeAllowedInstanceType(className: string)
    if self.sandbox.allowedInstanceTypes then
        for i, t in ipairs(self.sandbox.allowedInstanceTypes) do
            if t == className then
                table.remove(self.sandbox.allowedInstanceTypes, i)
                break
            end
        end
    end
end

function Executor:setCustomGlobal(name: string, value: any)
    self.sandbox.customGlobals[name] = value
end

function Executor:removeCustomGlobal(name: string)
    self.sandbox.customGlobals[name] = nil
end

function Executor:getHistory(limit: number?): {ExecutionHistoryEntry}
    limit = limit or #self.history
    local start = math.max(1, #self.history - limit + 1)
    local result = {}
    for i = start, #self.history do
        table.insert(result, self.history[i])
    end
    return result
end

function Executor:clearHistory()
    self.history = {}
end

function Executor:addToHistory(code: string, result: ExecutionResult)
    table.insert(self.history, {
        code = code,
        result = result,
        timestamp = tick()
    })
    
    -- Limit history size
    if #self.history > 1000 then
        table.remove(self.history, 1)
    end
end
```

## Security Analysis

```lua
function Executor:analyzeCode(code: string): SecurityAnalysis
    local analysis = {
        riskLevel = "LOW",
        issues = {},
        blocked = false
    }
    
    -- Check for dangerous patterns
    local dangerousPatterns = {
        {pattern = "loadstring", risk = "HIGH", desc = "Dynamic code execution"},
        {pattern = "require%s*%(", risk = "HIGH", desc = "Module loading"},
        {pattern = "getfenv", risk = "HIGH", desc = "Environment access"},
        {pattern = "setfenv", risk = "HIGH", desc = "Environment manipulation"},
        {pattern = "debug%s*%.", risk = "HIGH", desc = "Debug library access"},
        {pattern = "os%s*%.", risk = "HIGH", desc = "OS library access"},
        {pattern = "io%s*%.", risk = "HIGH", desc = "IO library access"},
        {pattern = "HttpService", risk = "MEDIUM", desc = "HTTP requests"},
        {pattern = "DataStoreService", risk = "MEDIUM", desc = "Data persistence"},
        {pattern = "TeleportService", risk = "MEDIUM", desc = "Teleportation"},
        {pattern = "MarketplaceService", risk = "MEDIUM", desc = "Purchases"},
        {pattern = "FireServer", risk = "MEDIUM", desc = "Remote event firing"},
        {pattern = "InvokeServer", risk = "MEDIUM", desc = "Remote function invocation"},
        {pattern = "Instance%.new%s*%(", risk = "LOW", desc = "Instance creation"},
        {pattern = "Parent%s*=", risk = "LOW", desc = "Parent modification"},
        {pattern = "Destroy%s*%(", risk = "LOW", desc = "Instance destruction"},
    }
    
    for _, check in ipairs(dangerousPatterns) do
        if code:match(check.pattern) then
            table.insert(analysis.issues, {
                pattern = check.pattern,
                risk = check.risk,
                description = check.desc
            })
            if check.risk == "HIGH" then
                analysis.riskLevel = "HIGH"
                analysis.blocked = not self.sandbox.allowLoadstring -- Example blocking logic
            elseif check.risk == "MEDIUM" and analysis.riskLevel == "LOW" then
                analysis.riskLevel = "MEDIUM"
            end
        end
    end
    
    return analysis
end

function Executor:safeExecute(code: string): ExecutionResult
    local analysis = self:analyzeCode(code)
    if analysis.blocked then
        return {
            success = false,
            error = "Code blocked by security policy: " .. analysis.riskLevel .. " risk",
            analysis = analysis
        }
    end
    
    return self:execute(code)
end
```

## Configuration

```lua
type ExecutorConfig = {
    sandbox: SandboxConfig?,
    timeout: number?,
    maxOutputLength: number?
}

type SandboxConfig = {
    allowGame: boolean?,
    allowWorkspace: boolean?,
    allowPlayers: boolean?,
    allowReplicatedStorage: boolean?,
    allowRunService: boolean?,
    allowUserInputService: boolean?,
    allowTweenService: boolean?,
    allowHttpService: boolean?,
    allowDataStoreService: boolean?,
    allowMarketplaceService: boolean?,
    allowTeleportService: boolean?,
    allowLoadstring: boolean?,
    allowRequire: boolean?,
    allowGetfenv: boolean?,
    allowSetfenv: boolean?,
    allowDebug: boolean?,
    allowOs: boolean?,
    allowIo: boolean?,
    allowInstanceNew: boolean?,
    allowedInstanceTypes: {string}?,
    allowSetParent: boolean?,
    allowDestroy: boolean?,
    allowFireServer: boolean?,
    allowInvokeServer: boolean?,
    customGlobals: {[string]: any}?
}

type ExecutionResult = {
    success: boolean,
    output: string,
    error: string?,
    returnValue: any?,
    duration: number,
    truncated: boolean?,
    analysis: SecurityAnalysis?
}

type SecurityAnalysis = {
    riskLevel: "LOW" | "MEDIUM" | "HIGH",
    issues: {{pattern: string, risk: string, description: string}},
    blocked: boolean
}

type REPL = {
    eval: (line: string) -> ExecutionResult,
    up: () -> string?,
    down: () -> string?,
    history: {string},
    multiline: boolean,
    buffer: string
}

type ExecutionHistoryEntry = {
    code: string,
    result: ExecutionResult,
    timestamp: number
}
```

## Usage Example

```lua
local Executor = require(path.to.Executor)

-- Create executor with custom sandbox
local executor = Executor.new({
    timeout = 3,
    maxOutputLength = 5000,
    sandbox = {
        allowGame = true,
        allowWorkspace = true,
        allowHttpService = false,
        allowDataStoreService = false,
        allowLoadstring = false,
        allowRequire = false,
        allowDebug = false,
        allowedInstanceTypes = {"Part", "Frame", "TextLabel", "TextButton", "Script", "LocalScript"},
        customGlobals = {
            GhostCode = _G.GhostCode, -- Expose GhostCode API
            Utils = require(path.to.Utils)
        }
    }
})

-- Execute code
local result = executor:execute([[
    local part = Instance.new("Part")
    part.Size = Vector3.new(4, 4, 4)
    part.Position = Vector3.new(0, 10, 0)
    part.BrickColor = BrickColor.new("Bright red")
    part.Parent = workspace
    print("Created part at", part.Position)
    return part
]])

if result.success then
    print("Output:", result.output)
    print("Returned:", result.returnValue)
else
    print("Error:", result.error)
end

-- Safe execute (analyzes first)
local safeResult = executor:safeExecute([[
    loadstring("print('hacked')")()
]])

-- REPL
local repl = executor:createREPL()
print(repl:eval("print('Hello')")) -- {success=true, output="Hello"}
print(repl:eval("for i = 1, 3 do")) -- {success=true, output="...", multiline=true}
print(repl:eval("    print(i)")) -- {success=true, output="...", multiline=true}
print(repl:eval("end")) -- {success=true, output="1\n2\n3"}

-- Run LocalScript
local myScript = game.StarterPlayerScripts:FindFirstChild("MyScript")
if myScript then
    local scriptResult = executor:runScript(myScript)
end

-- History
for _, entry in ipairs(executor:getHistory(10)) do
    print(entry.timestamp, entry.result.success and "OK" or "ERR", entry.code:sub(1, 50))
end
```