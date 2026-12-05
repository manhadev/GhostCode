# Roblox Security & Vulnerability Reference

## Overview
This document covers common security vulnerabilities in Roblox games, how to detect them, and how GhostCode's skills can audit for them. **For educational/defensive purposes only.**

## RemoteEvent/RemoteFunction Vulnerabilities

### 1. Missing Server-Side Validation
```lua
-- VULNERABLE: Server trusts client input
-- Server Script
RemoteEvent.OnServerEvent:Connect(function(player, amount)
    player.leaderstats.Money.Value += amount  -- Client controls amount!
end)

-- SECURE: Validate on server
RemoteEvent.OnServerEvent:Connect(function(player, amount)
    if type(amount) ~= "number" or amount < 0 or amount > 1000 then
        return -- Reject invalid input
    end
    -- Verify player can actually earn this amount
    if player:GetAttribute("CanEarnMoney") then
        player.leaderstats.Money.Value += math.min(amount, 100)
    end
end)
```

### 2. Unprotected RemoteEvents (No Authentication)
```lua
-- VULNERABLE: Anyone can fire
RemoteEvent.OnServerEvent:Connect(function(player, targetPlayer, damage)
    targetPlayer:TakeDamage(damage)
end)

-- SECURE: Check permissions
RemoteEvent.OnServerEvent:Connect(function(player, targetPlayer, damage)
    -- Verify player owns the weapon/tool
    local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
    if not tool or tool:GetAttribute("Damage") ~= damage then
        return -- Invalid request
    end
    -- Check distance (anti-range exploit)
    if (player.Character.HumanoidRootPart.Position - targetPlayer.Character.HumanoidRootPart.Position).Magnitude > 20 then
        return
    end
    targetPlayer:TakeDamage(damage)
end)
```

### 3. DataStore Key Manipulation
```lua
-- VULNERABLE: Client controls DataStore key
RemoteFunction.OnServerInvoke = function(player, key, value)
    DataStore:SetAsync(key, value)  -- Client can write to ANY key!
end

-- SECURE: Server controls keys
RemoteFunction.OnServerInvoke = function(player, action, data)
    local userId = player.UserId
    if action == "saveInventory" then
        local key = "inventory_" .. userId
        DataStore:UpdateAsync(key, function(old)
            return validateInventory(data) and data or old
        end)
    end
end
```

### 4. Argument Injection / Type Confusion
```lua
-- VULNERABLE: No type checking
RemoteEvent.OnServerEvent:Connect(function(player, itemId, quantity, price)
    giveItem(player, itemId, quantity)
    chargePlayer(player, price)
end)

-- SECURE: Strict validation
local ITEM_DEFINITIONS = {
    [1] = {name = "Sword", maxStack = 1, price = 100},
    [2] = {name = "Potion", maxStack = 99, price = 10},
}

RemoteEvent.OnServerEvent:Connect(function(player, itemId, quantity)
    local def = ITEM_DEFINITIONS[itemId]
    if not def then return end
    
    quantity = math.clamp(tonumber(quantity) or 0, 1, def.maxStack)
    if not playerCanAfford(player, def.price * quantity) then return end
    
    giveItem(player, itemId, quantity)
    chargePlayer(player, def.price * quantity)
end)
```

## Client-Side Authority Issues

### 1. Physics Exploits
```lua
-- VULNERABLE: Client controls character physics
-- LocalScript (exploit)
workspace.Gravity = 0
player.Character.Humanoid.WalkSpeed = 100
player.Character.Humanoid.JumpPower = 200

-- DETECTION: Server-side validation
RunService.Heartbeat:Connect(function()
    for _, player in pairs(Players:GetPlayers()) do
        local char = player.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local humanoid = char and char:FindFirstChild("Humanoid")
        
        if hrp and humanoid then
            -- Check for impossible speeds
            local speed = hrp.AssemblyLinearVelocity.Magnitude
            if speed > humanoid.WalkSpeed + 10 then
                flagExploit(player, "Speed hack", speed)
            end
            
            -- Check for noclip
            if humanoid:GetState() == Enum.HumanoidStateType.PlatformStand then
                flagExploit(player, "Noclip")
            end
        end
    end
end)
```

### 2. Inventory/Currency Manipulation
```lua
-- VULNERABLE: Client manages inventory
-- Exploit: Modify client-side inventory UI, fire RemoteEvent with fake data

-- SECURE: Server-authoritative inventory
local playerInventories = {}

function getInventory(player)
    return playerInventories[player.UserId] or {}
end

RemoteFunction.OnServerInvoke = function(player, action, ...)
    local inv = getInventory(player)
    if action == "addItem" then
        local itemId, qty = ...
        inv[itemId] = (inv[itemId] or 0) + qty
    elseif action == "removeItem" then
        local itemId, qty = ...
        inv[itemId] = math.max(0, (inv[itemId] or 0) - qty)
    end
    return inv
end
```

### 3. UI/Client-Side Checks Only
```lua
-- VULNERABLE: Only client checks permissions
-- LocalScript
if player:GetRankInGroup(12345) > 10 then
    adminButton.Visible = true
end
RemoteEvent:FireServer("giveAdminItem")

-- SECURE: Server verifies everything
RemoteEvent.OnServerEvent:Connect(function(player, action)
    if action == "giveAdminItem" then
        if player:GetRankInGroup(12345) <= 10 then
            return -- Not authorized
        end
        giveAdminItem(player)
    end
end)
```

## DataStore Vulnerabilities

### 1. Unprotected DataStores
```lua
-- VULNERABLE: Predictable keys, no scoping
DataStore:SetAsync("money_" .. player.Name, amount)  -- Name can change!
DataStore:SetAsync("player_" .. player.UserId, data)  -- No game-specific scope

-- SECURE: Scoped, versioned keys
local function getDataStoreKey(player, dataType)
    return string.format("%s_%d_v2", dataType, player.UserId)
end

DataStore:SetAsync(getDataStoreKey(player, "money"), amount)
DataStore:SetAsync(getDataStoreKey(player, "inventory"), inventory)
```

### 2. No Data Validation on Load
```lua
-- VULNERABLE: Trusts saved data blindly
local data = DataStore:GetAsync(key)
player.leaderstats.Money.Value = data.money  -- Could be corrupted/malicious

-- SECURE: Validate all loaded data
local function validatePlayerData(data)
    if type(data) ~= "table" then return nil end
    data.money = math.clamp(tonumber(data.money) or 0, 0, 1000000)
    data.level = math.clamp(tonumber(data.level) or 1, 1, 100)
    data.inventory = validateInventory(data.inventory) or {}
    return data
end
```

## Anti-Cheat Patterns

### Server-Side Validation Checklist
```lua
local function validateRemoteCall(player, action, data)
    -- 1. Rate limiting
    if not rateLimiter:check(player, action) then return false end
    
    -- 2. Type validation
    if not validateTypes(data, actionSchema[action]) then return false end
    
    -- 3. Range/value validation
    if not validateRanges(data, action) then return false end
    
    -- 4. State validation (player can actually do this?)
    if not validatePlayerState(player, action) then return false end
    
    -- 5. Ownership validation
    if not validateOwnership(player, data.itemId) then return false end
    
    return true
end
```

### Exploit Detection Patterns
```lua
local exploitFlags = {}

local function flagExploit(player, exploitType, evidence)
    local key = player.UserId .. "_" .. exploitType
    exploitFlags[key] = (exploitFlags[key] or 0) + 1
    
    if exploitFlags[key] >= 3 then
        -- Log for review
        logExploit(player, exploitType, evidence)
        -- Kick or ban
        player:Kick("Exploit detected: " .. exploitType)
    end
end

-- Common checks
RunService.Heartbeat:Connect(function(dt)
    for _, player in pairs(Players:GetPlayers()) do
        local char = player.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local humanoid = char and char:FindFirstChild("Humanoid")
        
        if hrp and humanoid then
            -- Speed check
            local velocity = hrp.AssemblyLinearVelocity
            local horizontalSpeed = Vector2.new(velocity.X, velocity.Z).Magnitude
            if horizontalSpeed > humanoid.WalkSpeed + 5 then
                flagExploit(player, "SpeedHack", horizontalSpeed)
            end
            
            -- Fly check
            if velocity.Y > 50 and humanoid:GetState() ~= Enum.HumanoidStateType.Jumping then
                flagExploit(player, "FlyHack", velocity.Y)
            end
            
            -- Noclip check
            local ray = workspace:Raycast(hrp.Position, Vector3.new(0, -3, 0), RaycastParams.new())
            if not ray and humanoid:GetState() ~= Enum.HumanoidStateType.Freefall then
                flagExploit(player, "Noclip")
            end
        end
    end
end)
```

## RemoteEvent/Function Enumeration (For Auditing)

### GhostCode VulnScanner Approach
```lua
-- Enumerate all Remotes in game
local function findAllRemotes()
    local remotes = {events = {}, functions = {}}
    
    local function scan(instance)
        if instance:IsA("RemoteEvent") then
            table.insert(remotes.events, instance)
        elseif instance:IsA("RemoteFunction") then
            table.insert(remotes.functions, instance)
        end
        for _, child in pairs(instance:GetChildren()) do
            scan(child)
        end
    end
    
    scan(game.ReplicatedStorage)
    scan(game.Workspace)
    scan(game.StarterGui)
    scan(game.StarterPlayer)
    
    return remotes
end

-- Analyze Remote for vulnerabilities
local function analyzeRemote(remote)
    local issues = {}
    
    -- Check if protected
    local hasProtection = false
    for _, conn in pairs(getconnections(remote.OnServerEvent)) do
        if conn.Function then
            -- Check for validation patterns in bytecode
            hasProtection = true
        end
    end
    
    if not hasProtection and remote:IsA("RemoteEvent") then
        table.insert(issues, "UNPROTECTED_REMOTE_EVENT")
    end
    
    -- Check for dangerous names
    local dangerousPatterns = {"Admin", "Give", "Set", "Delete", "Remove", "Ban", "Kick", "Money", "Cash", "Gold", "Gem"}
    for _, pattern in pairs(dangerousPatterns) do
        if remote.Name:lower():find(pattern:lower()) then
            table.insert(issues, "DANGEROUS_NAME_PATTERN: " .. pattern)
        end
    end
    
    -- Check for args validation
    -- (Would need bytecode analysis)
    
    return issues
end
```

## Common Exploit Categories

| Category | Description | Detection |
|----------|-------------|-----------|
| **Speed/Fly** | Modified WalkSpeed, JumpPower, gravity | Server velocity checks |
| **Noclip** | CanCollide disabled, walking through walls | Raycast validation |
| **Aimbot/ESP** | Modified camera, seeing through walls | Input analysis, snap detection |
| **Infinite Yield** | Script execution, command injection | Script monitoring |
| **Remote Spy** | Logging/firing Remotes | Connection monitoring |
| **Dex/Explorer** | Instance tree access | Memory scanning |
| **Auto-Farm** | Automated gameplay | Behavioral analysis |
| **Dupe/Inventory** | Item duplication | Server-authoritative inventory |

## Secure Coding Guidelines

### 1. Never Trust the Client
```lua
-- ALWAYS validate on server
-- Client can send ANY data, ANY time
```

### 2. Use Rate Limiting
```lua
local RateLimiter = {}
RateLimiter.__index = RateLimiter

function RateLimiter.new(maxCalls, window)
    return setmetatable({maxCalls = maxCalls, window = window, calls = {}}, RateLimiter)
end

function RateLimiter:check(key)
    local now = tick()
    self.calls[key] = self.calls[key] or {}
    local calls = self.calls[key]
    
    -- Remove old calls
    for i = #calls, 1, -1 do
        if now - calls[i] > self.window then
            table.remove(calls, i)
        end
    end
    
    if #calls >= self.maxCalls then
        return false
    end
    
    table.insert(calls, now)
    return true
end
```

### 3. Sanitize All Inputs
```lua
local function sanitizeInput(input, expectedType, constraints)
    if type(input) ~= expectedType then return nil end
    
    if expectedType == "number" then
        input = math.clamp(input, constraints.min or -math.huge, constraints.max or math.huge)
        if constraints.integer then input = math.floor(input) end
    elseif expectedType == "string" then
        input = input:sub(1, constraints.maxLen or 1000)
        if constraints.pattern then
            if not input:match(constraints.pattern) then return nil end
        end
    elseif expectedType == "table" then
        -- Recursively sanitize
        for k, v in pairs(input) do
            input[k] = sanitizeInput(v, type(v), constraints.fields?[k] or {})
        end
    end
    
    return input
end
```

### 4. Use Secure Communication
```lua
-- For sensitive operations, use RemoteFunction with verification
RemoteFunction.OnServerInvoke = function(player, token, action, data)
    -- Verify session token
    if not verifySessionToken(player, token) then
        return {success = false, error = "Invalid session"}
    end
    
    -- Process action with full validation
    return processAction(player, action, data)
end
```

## Audit Checklist for GhostCode

### RemoteEvent/Function Audit
- [ ] List all RemoteEvents in ReplicatedStorage
- [ ] List all RemoteFunctions in ReplicatedStorage
- [ ] Check for Remotes in Workspace/StarterGui
- [ ] Identify Remotes with dangerous names (Admin, Give, Money, etc.)
- [ ] Verify server-side validation exists
- [ ] Check for rate limiting
- [ ] Verify argument type checking
- [ ] Confirm ownership/permission checks

### DataStore Audit
- [ ] List all DataStores used
- [ ] Verify key scoping (per-player, versioned)
- [ ] Check for data validation on load
- [ ] Verify no client-controlled keys
- [ ] Check for proper error handling

### Client Authority Audit
- [ ] Identify client-side physics/currency/inventory control
- [ ] Verify server-authoritative systems
- [ ] Check for client-side permission checks only
- [ ] Identify exploitable LocalScripts

### Anti-Cheat Audit
- [ ] Check for server-side exploit detection
- [ ] Verify velocity/position validation
- [ ] Check for rate limiting on Remotes
- [ ] Look for behavioral analysis
- [ ] Verify logging/monitoring

## Resources

- Roblox Security Documentation: https://create.roblox.com/docs/production/security
- OWASP Top 10 for Games: https://owasp.org/www-project-top-10-for-games/
- Luau Type Checking: https://luau-lang.org/type-checking