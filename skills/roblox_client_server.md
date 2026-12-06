# Roblox Client-Server Architecture Skill

## Overview
This skill covers the fundamental client-server model in Roblox, establishing secure boundaries and RemoteEvent/Function patterns for server-authoritative gameplay.

## Key Principles

### Never Trust the Client
```lua
-- WRONG: Client calculates damage
-- LocalScript
RemoteEvent:FireServer("dealDamage", target, 50)

-- CORRECT: Server validates everything
-- Server Script
RemoteEvent.OnServerEvent:Connect(function(player, targetName, claimedDamage)
    -- 1. Type validation
    if typeof(targetName) ~= "string" or typeof(claimedDamage) ~= "number" then
        return
    end
    
    -- 2. Find target
    local target = workspace:FindFirstChild(targetName)
    if not target then return end
    
    -- 3. Verify attacker can reach target
    local attacker = player.Character
    local humanoid = attacker and attacker:FindFirstChild("Humanoid")
    local hrp = attacker and attacker:FindFirstChild("HumanoidRootPart")
    local targetHrp = target:FindFirstChild("HumanoidRootPart")
    
    if not hrp or not targetHrp then return end
    
    local distance = (hrp.Position - targetHrp.Position).Magnitude
    if distance > 10 then return end -- Max attack range
    
    -- 4. Server calculates actual damage
    local weapon = getEquippedWeapon(player)
    local actualDamage = calculateDamage(weapon, target)
    
    -- 5. Apply damage
    target.Humanoid:TakeDamage(actualDamage)
end)
```

### FilteringEnabled is Always On
Modern Roblox has `Workspace.FilteringEnabled` permanently enabled. Client changes don't replicate to server.

### Remote Patterns

#### RemoteEvent (Fire-and-Forget)
```lua
-- Client
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SwingRemote = ReplicatedStorage.Remotes.Swing

-- Send intent only
SwingRemote:FireServer("Sword")

-- Server
SwingRemote.OnServerEvent:Connect(function(player, weaponName)
    -- Validate weaponName, cooldown, etc.
    -- Apply effects
end)
```

#### RemoteFunction (Request/Response)
```lua
-- Use sparingly - yields, lag risk
local GetDataRemote = ReplicatedStorage.Remotes.GetData

-- Client
local data = GetDataRemote:InvokeServer("inventory")

-- Server
GetDataRemote.OnServerInvoke = function(player, dataType)
    -- Validate player can access this data
    return getPlayerData(player, dataType)
end
```

## Secure Flow
```
Client sends INTENT only
       ↓
Server VALIDATES (cooldowns, distance, currency, permissions)
       ↓
Server APPLIES changes
       ↓
Server NOTIFIES clients for VFX/UI
```

## Ownership
- Parts default to server ownership
- `BasePart:SetNetworkOwner(player)` grants physics authority
- Avoid for competitive combat (exploit risk)

## Folder Structure
```
ReplicatedStorage/
  Remotes/          -- RemoteEvent/Function instances
  Shared/           -- Safe modules (both sides)
    Config/         -- Shared configs (weapons, etc.)
    Signal.lua      -- Pure Lua signals
    Utils.lua       -- Shared utilities

ServerScriptService/
  Services/         -- Server-only modules
    DataService.lua
    CombatService.lua
    EconomyService.lua

StarterPlayerScripts/
  Controllers/      -- Client-only modules
    UIController.lua
    InputController.lua
    CameraController.lua
```

## Validation Checklist
- [ ] Server decides all outcomes (damage, currency, inventory)
- [ ] Type-check every RemoteEvent/Function argument (`typeof`)
- [ ] Range-check numeric values (damage, position, amounts)
- [ ] Rate-limit remotes (token bucket per player)
- [ ] Keep secrets (DataStore keys, admin logic) out of ReplicatedStorage
- [ ] Use `pcall` for DataStore operations
- [ ] Validate character/humanoid exists and is alive

## Reference Implementation: Token Bucket Rate Limiter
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

## Usage in RemoteEvent
```lua
local RateLimiter = require(ReplicatedStorage.Shared.RateLimiter)
local swingLimiter = RateLimiter.new(5, 2) -- 5 tokens, 2/sec refill

SwingRemote.OnServerEvent:Connect(function(player, weaponName)
    if not swingLimiter:consume(player) then
        return -- Rate limited
    end
    
    -- Process swing
end)

game:GetService("Players").PlayerRemoving:Connect(function(player)
    swingLimiter:cleanup(player)
end)
```