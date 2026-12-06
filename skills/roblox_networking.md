# Roblox Networking Skill

## Overview
This skill covers secure networking patterns for Roblox including argument validation, rate limiting, sanitization, distance checks, and client prediction.

## Core Principle
**"Every `OnServerEvent` is a public API surface that exploiters can call with any arguments at any rate."**

## Validation

### Type Checking
```lua
-- Server Script
RemoteEvent.OnServerEvent:Connect(function(player, action, ...)
    -- Always validate argument types first
    if typeof(action) ~= "string" then return end
    
    local args = {...}
    if action == "purchase" then
        local itemId = args[1]
        local quantity = args[2]
        
        if typeof(itemId) ~= "string" or typeof(quantity) ~= "number" then
            return
        end
        
        -- Proceed with validation...
    end
end)
```

### Range Validation
```lua
function validateRange(value: number, min: number, max: number): boolean
    return value >= min and value <= max
end

-- Usage
if not validateRange(damage, 0, 1000) then return end
if not validateRange(position.Magnitude, 0, 10000) then return end
```

## Rate Limiting

### Per-Player Token Bucket
```lua
-- Shared/RateLimiter.lua
local RateLimiter = {}
RateLimiter.__index = RateLimiter

function RateLimiter.new(maxTokens: number, refillRate: number)
    local self = setmetatable({}, RateLimiter)
    self.maxTokens = maxTokens
    self.refillRate = refillRate
    self.buckets = {}
    return self
end

function RateLimiter:consume(player: Player, tokens: number?): boolean
    tokens = tokens or 1
    local bucket = self.buckets[player]
    local now = tick()
    
    if not bucket then
        bucket = {tokens = self.maxTokens, lastRefill = now}
        self.buckets[player] = bucket
    end
    
    -- Refill
    local elapsed = now - bucket.lastRefill
    bucket.tokens = math.min(self.maxTokens, bucket.tokens + elapsed * self.refillRate)
    bucket.lastRefill = now
    
    if bucket.tokens >= tokens then
        bucket.tokens -= tokens
        return true
    end
    
    return false
end

function RateLimiter:cleanup(player: Player)
    self.buckets[player] = nil
end

return RateLimiter
```

### Usage
```lua
local RateLimiter = require(ReplicatedStorage.Shared.RateLimiter)

-- Different limiters for different actions
local swingLimiter = RateLimiter.new(5, 2)     -- 5 swings, 2/sec refill
local chatLimiter = RateLimiter.new(10, 5)     -- 10 messages, 5/sec refill
local tradeLimiter = RateLimiter.new(3, 0.5)   -- 3 trades, 1 per 2 sec

SwingRemote.OnServerEvent:Connect(function(player, weaponName)
    if not swingLimiter:consume(player) then return end
    -- Process swing
end)

game:GetService("Players").PlayerRemoving:Connect(function(player)
    swingLimiter:cleanup(player)
    chatLimiter:cleanup(player)
    tradeLimiter:cleanup(player)
end)
```

## Sanitization

### String Sanitization
```lua
function sanitizeString(input: string, maxLength: number?): string
    maxLength = maxLength or 100
    -- Strip non-alphanumeric (keep spaces, basic punctuation)
    local clean = input:gsub("[^%w%s%p]", "")
    return clean:sub(1, maxLength)
end

function sanitizeUsername(input: string): string
    return input:gsub("[^%w_]", ""):sub(1, 20)
end
```

## Distance Checks

### Server-Side Position Verification
```lua
function validateDistance(player: Player, targetPosition: Vector3, maxDistance: number): boolean
    local character = player.Character
    local hrp = character and character:FindFirstChild("HumanoidRootPart")
    
    if not hrp then return false end
    
    local distance = (hrp.Position - targetPosition).Magnitude
    return distance <= maxDistance
end

-- Usage in RemoteEvent
RemoteEvent.OnServerEvent:Connect(function(player, targetPos)
    if not validateDistance(player, targetPos, 20) then
        return -- Too far, possible exploit
    end
    
    -- Process action
end)
```

### Hit Detection with Distance
```lua
function validateMeleeHit(attacker: Player, target: Instance, maxRange: number): boolean
    local attackerChar = attacker.Character
    local attackerHrp = attackerChar and attackerChar:FindFirstChild("HumanoidRootPart")
    local targetHrp = target:FindFirstChild("HumanoidRootPart")
    
    if not attackerHrp or not targetHrp then return false end
    
    local distance = (attackerHrp.Position - targetHrp.Position).Magnitude
    return distance <= maxRange
end
```

## Client Prediction

### Optimistic UI Pattern
```lua
-- Client Controller
local function attemptPurchase(itemId: string, price: number)
    -- 1. Immediate local feedback
    playPurchaseSound()
    showPurchaseAnimation()
    
    -- 2. Send intent to server
    local success = PurchaseRemote:InvokeServer(itemId)
    
    if not success then
        -- 3. Rollback on failure
        undoPurchaseAnimation()
        showError("Purchase failed")
    end
end

-- Server
PurchaseRemote.OnServerInvoke = function(player, itemId)
    -- Validate everything
    if not validatePurchase(player, itemId) then return false end
    
    -- Apply changes
    local data = PlayerDataService.Get(player)
    data.inventory[itemId] = (data.inventory[itemId] or 0) + 1
    data.coins -= getItemPrice(itemId)
    
    return true
end
```

### Movement Prediction
```lua
-- Client sends input intent
local function sendMovementInput(direction: Vector3, isJumping: boolean)
    MovementRemote:FireServer(direction, isJumping, tick())
end

-- Server validates and applies
MovementRemote.OnServerEvent:Connect(function(player, direction, isJumping, clientTime)
    local character = player.Character
    local humanoid = character and character:FindFirstChild("Humanoid")
    
    if not humanoid or humanoid.Health <= 0 then return end
    
    -- Validate direction magnitude
    if direction.Magnitude > 1.1 then return end
    
    -- Apply movement
    humanoid:Move(direction, false)
    
    if isJumping then
        humanoid.Jump = true
    end
end)
```

## UnreliableRemoteEvent

### High-Frequency Non-Critical Data
```lua
-- For mouse position, vehicle state, etc.
local MousePositionRemote = ReplicatedStorage.Remotes.MousePosition
-- Use UnreliableRemoteEvent for high-frequency updates

-- Client
RunService.RenderStepped:Connect(function()
    MousePositionRemote:FireServer(mouse.Hit.Position)
end)

-- Server - still validate!
MousePositionRemote.OnServerEvent:Connect(function(player, position)
    if not validateDistance(player, position, 500) then return end
    
    -- Broadcast to other players for rendering
    MousePositionRemote:FireAllClients(player, position)
end)
```

## Anti-Exploit Patterns

### Comprehensive Remote Handler Template
```lua
local function createSecureHandler(validator: (player: Player, args: {any}) -> boolean, handler: (player: Player, args: {any}) -> ())
    return function(player: Player, ...)
        local args = {...}
        
        -- 1. Basic validation
        if not player or not player.Parent then return end
        if player:GetAttribute("Banned") then return end
        
        -- 2. Rate limiting
        if not rateLimiter:consume(player) then return end
        
        -- 3. Custom validation
        if not validator(player, args) then return end
        
        -- 4. Execute handler
        local success, err = pcall(handler, player, args)
        if not success then
            warn("Handler error:", err)
        end
    end
end

-- Usage
local swingValidator = function(player, args)
    local weaponName = args[1]
    return typeof(weaponName) == "string" and WeaponConfig[weaponName] ~= nil
end

local swingHandler = function(player, args)
    local weaponName = args[1]
    CombatService.Swing(player, weaponName)
end

SwingRemote.OnServerEvent:Connect(createSecureHandler(swingValidator, swingHandler))
```

## Summary Checklist
- [ ] Type-check every argument (`typeof`)
- [ ] Range-check numeric values
- [ ] Rate-limit all remotes (token bucket)
- [ ] Sanitize strings (length, characters)
- [ ] Verify positions server-side (distance checks)
- [ ] Use client prediction for responsive feel
- [ ] Use UnreliableRemoteEvent for high-frequency non-critical data
- [ ] Keep validation logic centralized and reusable