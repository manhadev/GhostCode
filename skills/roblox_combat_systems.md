# Roblox Combat Systems Skill

## Overview
This skill covers server-authoritative Roblox combat patterns including hit detection, validation, VFX replication, and anti-exploit measures.

## Core Principle
**Clients send intents; server validates and applies damage.**

## Architecture

### Shared Config
```lua
-- ReplicatedStorage/Shared/Config/Weapons.lua
return {
    Sword = { 
        damage = 25, 
        cooldown = 0.6, 
        range = 8,
        arcAngle = 90,
        knockback = 20
    },
    Bow = { 
        damage = 15, 
        cooldown = 0.9, 
        range = 80,
        projectileSpeed = 100
    },
}
```

### Client (Intent Only)
```lua
-- StarterPlayerScripts/Controllers/CombatController.lua
local CombatController = {}

function CombatController.Init(deps)
    local remotes = deps.Remotes
    local input = deps.InputController
    
    input.OnAttack:Connect(function(weaponName)
        -- Local animation/sound
        playSwingAnimation(weaponName)
        playSwingSound(weaponName)
        
        -- Send intent to server
        remotes.Swing:FireServer(weaponName)
    end)
end

return CombatController
```

### Server (Validation & Application)
```lua
-- ServerScriptService/Services/CombatService.lua
local CombatService = {}

function CombatService.Init(deps)
    CombatService.playerData = deps.PlayerDataService
    CombatService.remotes = deps.Remotes
    CombatService.weaponConfig = require(ReplicatedStorage.Shared.Config.Weapons)
    CombatService.cooldowns = {}
end

function CombatService:checkCooldown(player, weaponName): boolean
    local key = player.UserId .. "_" .. weaponName
    local config = self.weaponConfig[weaponName]
    if not config then return false end
    
    local lastSwing = self.cooldowns[key]
    if lastSwing and tick() - lastSwing < config.cooldown then
        return false
    end
    
    self.cooldowns[key] = tick()
    return true
end

function CombatService:inArc(attacker: Player, target: Instance, weaponName: string): boolean
    local config = self.weaponConfig[weaponName]
    if not config then return false end
    
    local attackerChar = attacker.Character
    local attackerHrp = attackerChar and attackerChar:FindFirstChild("HumanoidRootPart")
    local targetHrp = target:FindFirstChild("HumanoidRootPart")
    
    if not attackerHrp or not targetHrp then return false end
    
    -- Distance check
    local distance = (attackerHrp.Position - targetHrp.Position).Magnitude
    if distance > config.range then return false end
    
    -- Arc check
    local toTarget = (targetHrp.Position - attackerHrp.Position).Unit
    local lookDir = attackerHrp.CFrame.LookVector
    local angle = math.deg(math.acos(lookDir:Dot(toTarget)))
    
    return angle <= config.arcAngle / 2
end

function CombatService:processSwing(player: Player, weaponName: string)
    if not self:checkCooldown(player, weaponName) then return end
    
    local config = self.weaponConfig[weaponName]
    if not config then return end
    
    -- Find targets in arc
    local targets = self:getTargetsInArc(player, weaponName)
    
    for _, target in ipairs(targets) do
        local humanoid = target:FindFirstChild("Humanoid")
        if humanoid and humanoid.Health > 0 then
            -- Apply damage
            humanoid:TakeDamage(config.damage)
            
            -- Track for kill feed
            humanoid:SetAttribute("LastAttacker", player.UserId)
            humanoid:SetAttribute("LastWeapon", weaponName)
            
            -- Knockback
            if config.knockback then
                local attackerHrp = player.Character.HumanoidRootPart
                local targetHrp = target.HumanoidRootPart
                local dir = (targetHrp.Position - attackerHrp.Position).Unit
                targetHrp.AssemblyLinearVelocity += dir * config.knockback
            end
        end
    end
    
    -- Replicate VFX
    self.remotes.HitFx:FireAllClients(player, weaponName, targets)
end

function CombatService:getTargetsInArc(player: Player, weaponName: string): {Instance}
    local config = self.weaponConfig[weaponName]
    local attackerChar = player.Character
    local attackerHrp = attackerChar and attackerChar:FindFirstChild("HumanoidRootPart")
    
    if not attackerHrp then return {} end
    
    local targets = {}
    local params = OverlapParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = {attackerChar}
    params.MaxParts = 20
    
    local parts = workspace:GetPartBoundsInBox(
        attackerHrp.CFrame * CFrame.new(0, 0, -config.range / 2),
        Vector3.new(config.arcAngle / 2, 10, config.range),
        params
    )
    
    for _, part in ipairs(parts) do
        local character = part:FindFirstAncestorWhichIsA("Model")
        local humanoid = character and character:FindFirstChild("Humanoid")
        
        if humanoid and humanoid.Health > 0 and character ~= attackerChar then
            if self:inArc(player, character, weaponName) then
                table.insert(targets, character)
            end
        end
    end
    
    return targets
end

return CombatService
```

## Hit Detection Methods

| Method | Use Case |
|--------|----------|
| Magnitude + arc | Melee swords |
| Raycast | Guns, precise melee |
| `GetPartBoundsInBox` | Large AoE |
| Client hitbox + server validate | Fast-paced |

### Raycast Example (Guns)
```lua
function CombatService:fireProjectile(player: Player, weaponName: string, origin: Vector3, direction: Vector3)
    local config = self.weaponConfig[weaponName]
    
    local raycastParams = RaycastParams.new()
    raycastParams.FilterType = Enum.RaycastFilterType.Exclude
    raycastParams.FilterDescendantsInstances = {player.Character}
    raycastParams.IgnoreWater = true
    
    local result = workspace:Raycast(origin, direction * config.range, raycastParams)
    
    if result and result.Instance then
        local character = result.Instance:FindFirstAncestorWhichIsA("Model")
        local humanoid = character and character:FindFirstChild("Humanoid")
        
        if humanoid and humanoid.Health > 0 then
            humanoid:TakeDamage(config.damage)
            humanoid:SetAttribute("LastAttacker", player.UserId)
        end
    end
    
    -- Replicate
    self.remotes.ProjectileFx:FireAllClients(player, weaponName, origin, direction, result)
end
```

## Anti-Exploit Measures

### Server-Enforced Cooldowns
```lua
-- Already implemented in checkCooldown()
```

### Damage Caps
```lua
function CombatService:applyDamage(target: Instance, damage: number, damageType: string)
    local humanoid = target:FindFirstChild("Humanoid")
    if not humanoid then return end
    
    -- Cap damage
    damage = math.min(damage, 1000)
    
    -- Type-specific reduction
    if damageType == "physical" then
        local armor = target:GetAttribute("Armor") or 0
        damage = damage * (100 / (100 + armor))
    end
    
    humanoid:TakeDamage(damage)
end
```

### Character/Health Checks
```lua
function CombatService:validateCombatant(character: Model): boolean
    if not character then return false end
    local humanoid = character:FindFirstChild("Humanoid")
    if not humanoid then return false end
    if humanoid.Health <= 0 then return false end
    if humanoid:GetState() == Enum.HumanoidStateType.Dead then return false end
    return true
end
```

## VFX Replication

```lua
-- Server fires replication events; clients play particles/sounds locally
-- Avoid server-parented emitters for high fire rates

-- Server
self.remotes.HitFx:FireAllClients(player, weaponName, targets)

-- Client (CombatController)
remotes.HitFx.OnClientEvent:Connect(function(attacker, weaponName, targets)
    for _, target in ipairs(targets) do
        playHitEffect(target, weaponName)
    end
end)
```

## Kill Feed Integration

```lua
-- On death
humanoid.Died:Connect(function()
    local killerId = humanoid:GetAttribute("LastAttacker")
    local weapon = humanoid:GetAttribute("LastWeapon")
    
    if killerId then
        local killer = Players:GetPlayerByUserId(killerId)
        if killer then
            -- Award XP, update stats
            EconomyService.AddXP(killer, 50)
            -- Fire kill feed event
            remotes.KillFeed:FireAllClients(killer.Name, humanoid.Parent.Name, weapon)
        end
    end
end)
```

## Advanced: Lag Compensation (Optional)

```lua
-- For high-precision competitive games
-- Store recent positions for rewind validation

local positionHistory = {}

RunService.Heartbeat:Connect(function()
    for _, player in ipairs(Players:GetPlayers()) do
        local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if hrp then
            positionHistory[player] = positionHistory[player] or {}
            table.insert(positionHistory[player], 1, {
                position = hrp.Position,
                cframe = hrp.CFrame,
                time = tick()
            })
            
            -- Keep last 2 seconds
            while #positionHistory[player] > 120 do
                table.remove(positionHistory[player])
            end
        end
    end
end)

function CombatService:getHistoricalPosition(player: Player, timestamp: number): CFrame?
    local history = positionHistory[player]
    if not history then return nil end
    
    -- Find closest entry
    local closest = history[1]
    for _, entry in ipairs(history) do
        if math.abs(entry.time - timestamp) < math.abs(closest.time - timestamp) then
            closest = entry
        end
    end
    
    return closest.cframe
end
```

## References
- Client-server boundaries → `roblox_client_server`
- Secure networking → `roblox_networking`
- Module architecture → `roblox_modules_architecture`