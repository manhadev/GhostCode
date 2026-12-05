# CombatSystem Skill Reference

## Overview
The CombatSystem skill provides a comprehensive combat framework including damage calculation, hitboxes, combos, abilities, and combat state management.

## Architecture

```lua
local CombatSystem = {}
CombatSystem.__index = CombatSystem

function CombatSystem.new(config: CombatSystemConfig?)
    local self = setmetatable({}, CombatSystem)
    self.config = config or {}
    self.weapons = {}
    self.abilities = {}
    self.combos = {}
    self.combatants = {}
    self.logger = Logger.new("CombatSystem")
    return self
end
```

## Combatant Management

```lua
function CombatSystem:registerCombatant(entity: Instance, stats: CombatantStats): Combatant
    local combatant = {
        entity = entity,
        humanoid = entity:FindFirstChild("Humanoid"),
        stats = stats,
        state = "idle",
        currentCombo = 0,
        comboTimer = 0,
        cooldowns = {},
        tags = {},
        metadata = {}
    }
    
    -- Add combat tag
    if entity:IsA("Model") then
        local tag = Instance.new("BoolValue")
        tag.Name = "InCombat"
        tag.Value = false
        tag.Parent = entity
    end
    
    self.combatants[entity] = combatant
    return combatant
end

function CombatSystem:getCombatant(entity: Instance): Combatant?
    return self.combatants[entity]
end

function CombatSystem:unregisterCombatant(entity: Instance)
    self.combatants[entity] = nil
end

function CombatSystem:isInCombat(entity: Instance): boolean
    local combatant = self.combatants[entity]
    return combatant and combatant.state ~= "idle"
end
```

## Damage System

```lua
function CombatSystem:dealDamage(attacker: Instance, target: Instance, damageData: DamageData): DamageResult
    local targetCombatant = self:getCombatant(target)
    local attackerCombatant = self:getCombatant(attacker)
    
    if not targetCombatant or not targetCombatant.humanoid then
        return {success = false, error = "Invalid target"}
    end
    
    local humanoid = targetCombatant.humanoid
    local baseDamage = damageData.damage or 10
    local damageType = damageData.type or "physical"
    local element = damageData.element
    
    -- Calculate final damage
    local finalDamage = self:calculateDamage(attackerCombatant, targetCombatant, baseDamage, damageType, element, damageData)
    
    -- Apply damage
    local actualDamage = math.min(finalDamage, humanoid.Health)
    humanoid:TakeDamage(actualDamage)
    
    -- Update combat state
    targetCombatant.state = "combat"
    targetCombatant.inCombatTag.Value = true
    
    if attackerCombatant then
        attackerCombatant.state = "combat"
        attackerCombatant.inCombatTag.Value = true
    end
    
    -- Hit effects
    self:onHit(attacker, target, actualDamage, damageData)
    
    -- Check death
    if humanoid.Health <= 0 then
        self:onDeath(attacker, target)
    end
    
    return {
        success = true,
        damage = actualDamage,
        isCritical = damageData.critical or false,
        killed = humanoid.Health <= 0
    }
end

function CombatSystem:calculateDamage(attacker: Combatant?, target: Combatant, baseDamage: number, damageType: string, element: string?, data: DamageData): number
    local damage = baseDamage
    
    -- Attacker stats
    if attacker and attacker.stats then
        damage *= (attacker.stats.attackPower or 1)
        if damageType == "physical" then
            damage *= (attacker.stats.physicalDamageBonus or 1)
        elseif damageType == "magical" then
            damage *= (attacker.stats.magicalDamageBonus or 1)
        end
        
        -- Critical chance
        if math.random() < (attacker.stats.critChance or 0) then
            damage *= (attacker.stats.critDamage or 1.5)
            data.critical = true
        end
    end
    
    -- Target defenses
    if target.stats then
        if damageType == "physical" then
            local armor = target.stats.armor or 0
            damage = damage * (100 / (100 + armor))
        elseif damageType == "magical" then
            local resist = target.stats.magicResist or 0
            damage = damage * (100 / (100 + resist))
        end
    end
    
    -- Elemental modifiers
    if element and target.stats and target.stats.elementalResist then
        local resist = target.stats.elementalResist[element] or 0
        damage = damage * (1 - resist)
    end
    
    -- Damage variance (±10%)
    damage = damage * (0.9 + math.random() * 0.2)
    
    return math.max(1, math.floor(damage))
end

function CombatSystem:heal(target: Instance, amount: number, source: Instance?): HealResult
    local combatant = self:getCombatant(target)
    if not combatant or not combatant.humanoid then
        return {success = false, error = "Invalid target"}
    end
    
    local humanoid = combatant.humanoid
    local missingHealth = humanoid.MaxHealth - humanoid.Health
    local actualHeal = math.min(amount, missingHealth)
    
    humanoid.Health += actualHeal
    
    self:onHeal(source, target, actualHeal)
    
    return {success = true, healed = actualHeal}
end
```

## Hitbox System

```lua
function CombatSystem:createHitbox(attacker: Instance, config: HitboxConfig): Hitbox
    local hitbox = Instance.new("Part")
    hitbox.Name = "Hitbox_" .. (config.name or "Attack")
    hitbox.Size = config.size or Vector3.new(4, 4, 4)
    hitbox.Transparency = config.debug and 0.5 or 1
    hitbox.CanCollide = false
    hitbox.Anchored = true
    hitbox.Massless = true
    hitbox.Color = config.debug and Color3.fromRGB(255, 0, 0) or Color3.new(1, 1, 1)
    hitbox.Material = Enum.Material.ForceField
    
    -- Position relative to attacker
    local hrp = attacker:FindFirstChild("HumanoidRootPart")
    if hrp then
        hitbox.CFrame = hrp.CFrame * (config.offset or CFrame.new(0, 0, -3))
    end
    
    hitbox.Parent = workspace
    
    -- Touch detection
    local hitEntities = {}
    local connection
    
    connection = hitbox.Touched:Connect(function(hit)
        local character = hit.Parent
        local humanoid = character:FindFirstChild("Humanoid")
        
        if humanoid and character ~= attacker and not hitEntities[character] then
            hitEntities[character] = true
            
            local result = self:dealDamage(attacker, character, {
                damage = config.damage,
                type = config.damageType or "physical",
                element = config.element,
                knockback = config.knockback,
                stun = config.stun
            })
            
            if config.onHit then
                config.onHit(attacker, character, result)
            end
            
            -- Max hits
            if config.maxHits and #hitEntities >= config.maxHits then
                connection:Disconnect()
                hitbox:Destroy()
            end
        end
    end)
    
    -- Auto-destroy
    task.delay(config.duration or 0.2, function()
        connection:Disconnect()
        hitbox:Destroy()
    end)
    
    return hitbox
end

function CombatSystem:createRaycastHitbox(attacker: Instance, config: RaycastHitboxConfig): RaycastHitbox
    local hrp = attacker:FindFirstChild("HumanoidRootPart")
    if not hrp then return nil end
    
    local origin = hrp.Position + (config.offset or Vector3.new(0, 0, 0))
    local direction = hrp.CFrame.LookVector * (config.range or 10)
    
    local raycastParams = RaycastParams.new()
    raycastParams.FilterType = Enum.RaycastFilterType.Exclude
    raycastParams.FilterDescendantsInstances = {attacker}
    raycastParams.IgnoreWater = true
    
    local result = workspace:Raycast(origin, direction, raycastParams)
    
    if result and result.Instance then
        local character = result.Instance:FindFirstAncestorWhichIsA("Model")
        local humanoid = character and character:FindFirstChild("Humanoid")
        
        if humanoid and character ~= attacker then
            return self:dealDamage(attacker, character, {
                damage = config.damage,
                type = config.damageType or "physical",
                element = config.element
            })
        end
    end
    
    -- Visualize
    if config.debug then
        local part = Instance.new("Part")
        part.Size = Vector3.new(0.2, 0.2, direction.Magnitude)
        part.CFrame = CFrame.lookAt(origin + direction/2, origin + direction)
        part.Anchored = true
        part.CanCollide = false
        part.Transparency = 0.5
        part.Color = Color3.fromRGB(255, 0, 0)
        part.Parent = workspace
        game:GetService("Debris"):AddItem(part, 0.1)
    end
    
    return nil
end
```

## Combo System

```lua
function CombatSystem:registerCombo(name: string, config: ComboConfig)
    self.combos[name] = {
        name = name,
        steps = config.steps or {},
        maxTime = config.maxTime or 1.5,
        resetOnMiss = config.resetOnMiss ~= false,
        onComplete = config.onComplete
    }
end

function CombatSystem:attemptCombo(attacker: Instance, input: string): ComboResult
    local combatant = self:getCombatant(attacker)
    if not combatant then return {success = false} end
    
    local now = tick()
    
    -- Check if combo window expired
    if now - combatant.comboTimer > 1.5 then
        combatant.currentCombo = 0
    end
    
    combatant.comboTimer = now
    
    -- Find matching combo
    for name, combo in pairs(self.combos) do
        local nextStep = combo.steps[combatant.currentCombo + 1]
        if nextStep and nextStep.input == input then
            combatant.currentCombo += 1
            
            -- Execute step
            if nextStep.execute then
                nextStep.execute(attacker)
            end
            
            -- Check if combo complete
            if combatant.currentCombo >= #combo.steps then
                if combo.onComplete then
                    combo.onComplete(attacker)
                end
                combatant.currentCombo = 0
                return {success = true, combo = name, complete = true}
            end
            
            return {success = true, combo = name, step = combatant.currentCombo}
        end
    end
    
    -- No match - reset if configured
    if self.combos[combatant.currentCombo] and self.combos[combatant.currentCombo].resetOnMiss then
        combatant.currentCombo = 0
    end
    
    return {success = false}
end

function CombatSystem:registerAbility(name: string, config: AbilityConfig)
    self.abilities[name] = {
        name = name,
        cooldown = config.cooldown or 0,
        manaCost = config.manaCost or 0,
        castTime = config.castTime or 0,
        range = config.range or 10,
        targetType = config.targetType or "enemy",
        execute = config.execute,
        onCooldown = config.onCooldown
    }
end

function CombatSystem:useAbility(attacker: Instance, abilityName: string, target: Instance?): AbilityResult
    local combatant = self:getCombatant(attacker)
    local ability = self.abilities[abilityName]
    
    if not combatant or not ability then
        return {success = false, error = "Invalid ability or combatant"}
    end
    
    -- Check cooldown
    local cooldownKey = "ability_" .. abilityName
    if combatant.cooldowns[cooldownKey] and combatant.cooldowns[cooldownKey] > tick() then
        local remaining = combatant.cooldowns[cooldownKey] - tick()
        return {success = false, error = "On cooldown: " .. string.format("%.1f", remaining) .. "s"}
    end
    
    -- Check mana
    if ability.manaCost > 0 and combatant.stats.mana then
        if combatant.stats.mana < ability.manaCost then
            return {success = false, error = "Not enough mana"}
        end
        combatant.stats.mana -= ability.manaCost
    end
    
    -- Check range
    if target and ability.range > 0 then
        local attackerPos = attacker:FindFirstChild("HumanoidRootPart")?.Position
        local targetPos = target:FindFirstChild("HumanoidRootPart")?.Position
        if attackerPos and targetPos and (attackerPos - targetPos).Magnitude > ability.range then
            return {success = false, error = "Out of range"}
        end
    end
    
    -- Cast time
    if ability.castTime > 0 then
        combatant.state = "casting"
        task.wait(ability.castTime)
        if combatant.state ~= "casting" then return {success = false, error = "Interrupted"} end
    end
    
    -- Execute
    local result = {success = true}
    if ability.execute then
        result = ability.execute(attacker, target, combatant) or {success = true}
    end
    
    -- Set cooldown
    combatant.cooldowns[cooldownKey] = tick() + ability.cooldown
    
    if ability.onCooldown then
        ability.onCooldown(attacker, ability.cooldown)
    end
    
    return result
end
```

## Weapon System

```lua
function CombatSystem:registerWeapon(name: string, config: WeaponConfig)
    self.weapons[name] = {
        name = name,
        damage = config.damage or 10,
        damageType = config.damageType or "physical",
        attackSpeed = config.attackSpeed or 1,
        range = config.range or 5,
        animId = config.animId,
        soundId = config.soundId,
        onHit = config.onHit,
        specialAttack = config.specialAttack
    }
end

function CombatSystem:equipWeapon(combatant: Combatant, weaponName: string)
    local weapon = self.weapons[weaponName]
    if not weapon then return false end
    
    combatant.currentWeapon = weaponName
    combatant.weaponData = weapon
    
    -- Apply weapon stats
    if weapon.damage then
        combatant.stats.weaponDamage = weapon.damage
    end
    
    return true
end

function CombatSystem:attack(combatant: Combatant, target: Instance): AttackResult
    if not combatant or not combatant.weaponData then
        return {success = false, error = "No weapon equipped"}
    end
    
    local weapon = combatant.weaponData
    local now = tick()
    
    -- Check attack speed
    if combatant.lastAttack and now - combatant.lastAttack < 1 / weapon.attackSpeed then
        return {success = false, error = "Attack on cooldown"}
    end
    
    combatant.lastAttack = now
    
    -- Play animation
    if weapon.animId and combatant.humanoid then
        local anim = Instance.new("Animation")
        anim.AnimationId = weapon.animId
        local track = combatant.humanoid:LoadAnimation(anim)
        track:Play()
    end
    
    -- Play sound
    if weapon.soundId then
        local sound = Instance.new("Sound")
        sound.SoundId = weapon.soundId
        sound.Parent = combatant.entity
        sound:Play()
    end
    
    -- Deal damage
    local result = self:dealDamage(combatant.entity, target, {
        damage = weapon.damage,
        type = weapon.damageType
    })
    
    if weapon.onHit then
        weapon.onHit(combatant.entity, target, result)
    end
    
    return {success = true, result = result}
end
```

## Status Effects

```lua
function CombatSystem:applyStatusEffect(target: Instance, effect: StatusEffect): StatusResult
    local combatant = self:getCombatant(target)
    if not combatant then return {success = false} end
    
    local effectName = effect.name
    local existing = combatant.tags[effectName]
    
    if existing then
        -- Refresh or stack
        if effect.stacking then
            existing.stacks = (existing.stacks or 1) + 1
            existing.duration = effect.duration
        else
            existing.duration = math.max(existing.duration, effect.duration)
        end
    else
        combatant.tags[effectName] = {
            name = effectName,
            duration = effect.duration,
            stacks = 1,
            data = effect.data or {},
            onTick = effect.onTick,
            onExpire = effect.onExpire
        }
        
        -- Start ticker
        task.spawn(function()
            local tag = combatant.tags[effectName]
            local startTime = tick()
            
            while tag and combatant.tags[effectName] == tag do
                local elapsed = tick() - startTime
                if elapsed >= tag.duration then break end
                
                if tag.onTick then
                    tag.onTick(target, tag)
                end
                
                task.wait(1)
            end
            
            if tag.onExpire then
                tag.onExpire(target, tag)
            end
            
            combatant.tags[effectName] = nil
        end)
    end
    
    return {success = true, effect = effectName}
end

function CombatSystem:removeStatusEffect(target: Instance, effectName: string): boolean
    local combatant = self:getCombatant(target)
    if not combatant then return false end
    
    local effect = combatant.tags[effectName]
    if effect and effect.onExpire then
        effect.onExpire(target, effect)
    end
    
    combatant.tags[effectName] = nil
    return true
end

function CombatSystem:hasStatusEffect(target: Instance, effectName: string): boolean
    local combatant = self:getCombatant(target)
    return combatant and combatant.tags[effectName] ~= nil
end

function CombatSystem:getStatusEffect(target: Instance, effectName: string): StatusEffectData?
    local combatant = self:getCombatant(target)
    return combatant and combatant.tags[effectName]
end
```

## Configuration

```lua
type CombatSystemConfig = {
    defaultHealth: number?,
    defaultMana: number?
}

type CombatantStats = {
    health: number?,
    maxHealth: number?,
    mana: number?,
    maxMana: number?,
    attackPower: number?,
    physicalDamageBonus: number?,
    magicalDamageBonus: number?,
    armor: number?,
    magicResist: number?,
    critChance: number?,
    critDamage: number?,
    elementalResist: {[string]: number}?
}

type Combatant = {
    entity: Instance,
    humanoid: Humanoid?,
    stats: CombatantStats,
    state: string,
    currentCombo: number,
    comboTimer: number,
    cooldowns: {[string]: number},
    tags: {[string]: StatusEffectData},
    metadata: {[string]: any},
    currentWeapon: string?,
    weaponData: WeaponConfig?,
    lastAttack: number?,
    inCombatTag: BoolValue?
}

type DamageData = {
    damage: number,
    type: "physical" | "magical" | "true"?,
    element: string?,
    critical: boolean?,
    knockback: Vector3?,
    stun: number?
}

type DamageResult = {
    success: boolean,
    damage: number?,
    isCritical: boolean?,
    killed: boolean?,
    error: string?
}

type HealResult = {
    success: boolean,
    healed: number?,
    error: string?
}

type HitboxConfig = {
    name: string?,
    size: Vector3?,
    offset: CFrame?,
    damage: number,
    damageType: string?,
    element: string?,
    knockback: Vector3?,
    stun: number?,
    duration: number?,
    maxHits: number?,
    debug: boolean?,
    onHit: (attacker: Instance, target: Instance, result: DamageResult) -> ()?
}

type RaycastHitboxConfig = {
    offset: Vector3?,
    range: number?,
    damage: number,
    damageType: string?,
    element: string?,
    debug: boolean?
}

type ComboConfig = {
    steps: {ComboStep},
    maxTime: number?,
    resetOnMiss: boolean?,
    onComplete: (attacker: Instance) -> ()?
}

type ComboStep = {
    input: string,
    execute: (attacker: Instance) -> ()?
}

type ComboResult = {
    success: boolean,
    combo: string?,
    step: number?,
    complete: boolean?
}

type AbilityConfig = {
    cooldown: number?,
    manaCost: number?,
    castTime: number?,
    range: number?,
    targetType: "enemy" | "ally" | "self" | "ground"?,
    execute: (attacker: Instance, target: Instance?, combatant: Combatant) -> AbilityResult?,
    onCooldown: (attacker: Instance, cooldown: number) -> ()?
}

type AbilityResult = {
    success: boolean,
    error: string?,
    [string]: any
}

type WeaponConfig = {
    damage: number?,
    damageType: string?,
    attackSpeed: number?,
    range: number?,
    animId: string?,
    soundId: string?,
    onHit: (attacker: Instance, target: Instance, result: DamageResult) -> ()?,
    specialAttack: (attacker: Instance, target: Instance) -> ()?
}

type AttackResult = {
    success: boolean,
    result: DamageResult?,
    error: string?
}

type StatusEffect = {
    name: string,
    duration: number,
    stacking: boolean?,
    data: {[string]: any}?,
    onTick: (target: Instance, effect: StatusEffectData) -> ()?,
    onExpire: (target: Instance, effect: StatusEffectData) -> ()?
}

type StatusEffectData = {
    name: string,
    duration: number,
    stacks: number,
    data: {[string]: any},
    onTick: (target: Instance, effect: StatusEffectData) -> ()?,
    onExpire: (target: Instance, effect: StatusEffectData) -> ()?
}

type StatusResult = {
    success: boolean,
    effect: string?
}
```

## Usage Example

```lua
local CombatSystem = require(path.to.CombatSystem)

local combat = CombatSystem.new()

-- Register combatants
local player = game:GetService("Players").LocalPlayer
local combatant = combat:registerCombatant(player.Character, {
    health = 100,
    maxHealth = 100,
    mana = 50,
    maxMana = 50,
    attackPower = 1.2,
    armor = 10,
    magicResist = 5,
    critChance = 0.15,
    critDamage = 2.0
})

-- Register weapon
combat:registerWeapon("Sword", {
    damage = 25,
    damageType = "physical",
    attackSpeed = 1.5,
    range = 5,
    animId = "rbxassetid://507770453",
    soundId = "rbxassetid://12222225"
})

combat:equipWeapon(combatant, "Sword")

-- Register ability
combat:registerAbility("Fireball", {
    cooldown = 5,
    manaCost = 15,
    castTime = 0.5,
    range = 20,
    targetType = "enemy",
    execute = function(attacker, target, combatant)
        -- Create fireball projectile
        local fireball = Instance.new("Part")
        fireball.Size = Vector3.new(2, 2, 2)
        fireball.Shape = Enum.PartType.Ball
        fireball.Material = Enum.Material.Neon
        fireball.Color = Color3.fromRGB(255, 100, 0)
        fireball.CFrame = attacker.Character.HumanoidRootPart.CFrame * CFrame.new(0, 0, -5)
        fireball.Parent = workspace
        
        local bodyVelocity = Instance.new("BodyVelocity")
        bodyVelocity.Velocity = (target.Character.HumanoidRootPart.Position - fireball.Position).Unit * 50
        bodyVelocity.Parent = fireball
        
        fireball.Touched:Connect(function(hit)
            local char = hit.Parent
            local hum = char:FindFirstChild("Humanoid")
            if hum and char ~= attacker.Character then
                combat:dealDamage(attacker.Character, char, {
                    damage = 40,
                    type = "magical",
                    element = "fire"
                })
            end
            fireball:Destroy()
        end)
        
        game:GetService("Debris"):AddItem(fireball, 3)
    end
})

-- Register combo
combat:registerCombo("SwordCombo", {
    steps = {
        {input = "M1", execute = function(a) print("Swing 1") end},
        {input = "M1", execute = function(a) print("Swing 2") end},
        {input = "M1", execute = function(a) print("Finisher") end}
    },
    maxTime = 1.5,
    onComplete = function(attacker)
        print("Combo finished!")
    end
})

-- Status effects
combat:applyStatusEffect(target.Character, {
    name = "Burn",
    duration = 5,
    stacking = true,
    onTick = function(target, effect)
        combat:dealDamage(player.Character, target, {
            damage = 5 * effect.stacks,
            type = "magical",
            element = "fire"
        })
    end
})

-- Attack
local result = combat:attack(combatant, target.Character)
print("Damage dealt:", result.result.damage)

-- Use ability
local abilityResult = combat:useAbility(player.Character, "Fireball", target.Character)
```