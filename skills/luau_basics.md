# Luau Basics Reference

## Overview
Luau is the scripting language used by Roblox. It's based on Lua 5.1 with significant performance improvements, type annotations, and Roblox-specific APIs.

## Variables & Types

### Basic Types
```lua
-- Primitive types
local name: string = "GhostCode"
local version: number = 1.0
local isActive: boolean = true
local nothing: nil = nil

-- Type inference (Luau)
local count = 42        -- inferred as number
local message = "Hello" -- inferred as string
```

### Tables (Arrays & Dictionaries)
```lua
-- Array (1-indexed in Lua)
local skills: {string} = {"ScriptWriter", "UIBuilder", "VulnScanner"}
print(skills[1]) -- "ScriptWriter"

-- Dictionary/Map
local config: {[string]: any} = {
    autonomous = true,
    maxRetries = 3,
    ["custom-key"] = "value"
}

-- Mixed table
local agent = {
    name = "GhostCode",
    skills = {"ScriptWriter", "UIBuilder"},
    stats = { scriptsWritten = 0, uisBuilt = 0 }
}
```

### Type Annotations (Luau Feature)
```lua
-- Function type annotations
local function greet(name: string): string
    return "Hello, " .. name
end

-- Generic types
local function first<T>(list: {T}): T?
    return list[1]
end

-- Union types
local id: string | number = "abc" -- or 123

-- Optional types
local optional: string? = nil -- string or nil

-- Table shape
interface AgentConfig {
    name: string,
    skills: {string},
    autonomous: boolean,
    maxRetries?: number -- optional field
}
```

## Control Flow

### Conditionals
```lua
if condition then
    -- code
elseif otherCondition then
    -- code
else
    -- code
end

-- Ternary (Luau)
local result = condition and "yes" or "no"
```

### Loops
```lua
-- While
while condition do
    -- code
end

-- Repeat until
repeat
    -- code
until condition

-- Numeric for
for i = 1, 10 do
    print(i)
end

-- Generic for (iterators)
for index, value in ipairs(array) do
    print(index, value)
end

for key, value in pairs(dictionary) do
    print(key, value)
end
```

## Functions

### Function Declarations
```lua
-- Standard function
local function add(a: number, b: number): number
    return a + b
end

-- Anonymous function / lambda
local multiply = function(a: number, b: number): number
    return a * b
end

-- Methods (colon syntax)
local agent = {}
function agent:run()
    print(self.name .. " is running")
end
```

### Variadic Functions
```lua
local function log(...)
    local args = {...}
    for i, v in ipairs(args) do
        print(i, v)
    end
end

log("ScriptWriter", "started", "writing", "script")
```

### Closures
```lua
local function createCounter()
    local count = 0
    return function()
        count += 1
        return count
    end
end

local counter = createCounter()
print(counter()) -- 1
print(counter()) -- 2
```

## Metatables & OOP

### Metatables
```lua
local vector = {}
vector.__index = vector

function vector.new(x: number, y: number, z: number)
    return setmetatable({x = x, y = y, z = z}, vector)
end

function vector:__add(other)
    return vector.new(self.x + other.x, self.y + other.y, self.z + other.z)
end

function vector:__tostring()
    return string.format("Vector3(%d, %d, %d)", self.x, self.y, self.z)
end

local v1 = vector.new(1, 2, 3)
local v2 = vector.new(4, 5, 6)
print(v1 + v2) -- Vector3(5, 7, 9)
```

### Class-like Patterns
```lua
local Skill = {}
Skill.__index = Skill

function Skill.new(name: string)
    local self = setmetatable({}, Skill)
    self.name = name
    self.enabled = true
    return self
end

function Skill:execute(...)
    if self.enabled then
        print(self.name .. " executing")
    end
end

-- Inheritance
local ScriptWriter = {}
ScriptWriter.__index = ScriptWriter
setmetatable(ScriptWriter, Skill)

function ScriptWriter.new()
    local self = Skill.new("ScriptWriter")
    setmetatable(self, ScriptWriter)
    self.language = "Luau"
    return self
end

function ScriptWriter:writeScript(code: string)
    print("Writing: " .. code)
end
```

## Error Handling

### pcall / xpcall
```lua
local success, result = pcall(function()
    error("Something went wrong")
end)

if success then
    print("Success:", result)
else
    print("Error:", result)
end

-- xpcall with custom error handler
local function errorHandler(err)
    return "Caught: " .. err .. "\n" .. debug.traceback()
end

xpcall(function()
    error("Test error")
end, errorHandler)
```

## Coroutines

```lua
local function task(name: string)
    for i = 1, 3 do
        print(name .. " step " .. i)
        coroutine.yield()
    end
end

local co = coroutine.create(task)
coroutine.resume(co, "GhostCode") -- step 1
coroutine.resume(co)               -- step 2
coroutine.resume(co)               -- step 3
print(coroutine.status(co))        -- dead
```

## Built-in Libraries

### string
```lua
string.len(s) / #s
string.sub(s, i, j)
string.upper(s), string.lower(s)
string.format(fmt, ...)
string.gsub(s, pattern, repl)
string.split(s, sep)
string.match(s, pattern)
```

### table
```lua
table.insert(t, pos, value)
table.remove(t, pos)
table.sort(t, comp)
table.concat(t, sep)
table.move(src, srcStart, srcEnd, destStart, dest)
table.pack(...)
table.unpack(t, i, j)
```

### math
```lua
math.random(m, n)
math.floor(x), math.ceil(x)
math.min(...), math.max(...)
math.clamp(x, min, max) -- Luau
math.lerp(a, b, t)      -- Luau
```

### debug
```lua
debug.traceback()
debug.getinfo(f, what)
debug.getupvalue(f, n)
debug.setupvalue(f, n, value)
```

## Luau-Specific Features

### Type Checking
```lua
-- Strict mode (add at top of file)
--!strict

-- Type checking modes
--!nocheck    -- disable checking
--!nonstrict  -- gradual typing
```

### Native Code Generation
```lua
-- Compile to native for performance
--!native
local function heavyComputation()
    -- runs as native machine code
end
```

### Vectorized Operations
```lua
-- Luau optimizes these automatically
local sum = 0
for i = 1, #array do
    sum += array[i]
end
```

## Performance Tips

1. **Use local variables** - faster than global
2. **Cache globals** - `local workspace = game.Workspace`
3. **Avoid string concatenation in loops** - use `table.concat`
4. **Use `#` for array length** - not `table.getn`
5. **Native compilation** - `--!native` for hot paths
6. **Type annotations** - help optimizer