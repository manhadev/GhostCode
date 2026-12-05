# ParticleSystem Skill Reference

## Overview
The ParticleSystem skill manages particle effects, trails, beams, and visual effects with runtime control and pooling for performance.

## Architecture

```lua
local ParticleSystem = {}
ParticleSystem.__index = ParticleSystem

function ParticleSystem.new(config: ParticleSystemConfig?)
    local self = setmetatable({}, ParticleSystem)
    self.config = config or {}
    self.emitters = {}
    self.pools = {}
    self.activeEffects = {}
    self.logger = Logger.new("ParticleSystem")
    return self
end
```

## Emitter Creation

```lua
function ParticleSystem:createEmitter(props: EmitterProps): ParticleEmitter
    local emitter = Instance.new("ParticleEmitter")
    
    -- Texture
    emitter.Texture = props.texture or "rbxassetid://241647430"
    
    -- Emission
    emitter.Rate = props.rate or 10
    emitter.Enabled = props.enabled ~= false
    emitter.Lifetime = props.lifetime or NumberRange.new(1, 2)
    emitter.Speed = props.speed or NumberRange.new(5, 10)
    emitter.SpreadAngle = props.spreadAngle or Vector2.new(0, 0)
    emitter.EmissionDirection = props.emissionDirection or Enum.NormalId.Top
    
    -- Visual
    emitter.Color = props.color or ColorSequence.new(Color3.fromRGB(255, 255, 255))
    emitter.Size = props.size or NumberSequence.new(1)
    emitter.Transparency = props.transparency or NumberSequence.new(0)
    emitter.Rotation = props.rotation or NumberRange.new(0, 360)
    emitter.RotSpeed = props.rotSpeed or NumberRange.new(-90, 90)
    
    -- Physics
    emitter.Acceleration = props.acceleration or Vector3.new(0, -5, 0)
    emitter.Drag = props.drag or 0
    emitter.VelocitySpread = props.velocitySpread or 0
    
    -- Lighting
    emitter.LightEmission = props.lightEmission or 0
    emitter.LightInfluence = props.lightInfluence or 0
    
    -- Advanced
    emitter.Squash = props.squash or NumberSequence.new(0)
    emitter.ZOffset = props.zOffset or 0
    emitter.Orientation = props.orientation or Enum.ParticleOrientation.FacingCamera
    
    if props.parent then
        emitter.Parent = props.parent
    end
    
    local id = props.id or #self.emitters + 1
    self.emitters[id] = emitter
    
    return emitter
end

function ParticleSystem:createTrail(props: TrailProps): Trail
    local trail = Instance.new("Trail")
    
    trail.Attachment0 = props.attachment0
    trail.Attachment1 = props.attachment1
    trail.Color = props.color or ColorSequence.new(Color3.fromRGB(255, 255, 255))
    trail.Transparency = props.transparency or NumberSequence.new(0)
    trail.Lifetime = props.lifetime or 0.5
    trail.MinLength = props.minLength or 0.1
    trail.MaxLength = props.maxLength or 10
    trail.FaceCamera = props.faceCamera ~= false
    trail.LightEmission = props.lightEmission or 0
    trail.LightInfluence = props.lightInfluence or 0
    trail.Enabled = props.enabled ~= false
    trail.Texture = props.texture
    trail.TextureLength = props.textureLength or 1
    trail.TextureMode = props.textureMode or Enum.TextureMode.Stretch
    
    if props.parent then
        trail.Parent = props.parent
    end
    
    return trail
end

function ParticleSystem:createBeam(props: BeamProps): Beam
    local beam = Instance.new("Beam")
    
    beam.Attachment0 = props.attachment0
    beam.Attachment1 = props.attachment1
    beam.Color = props.color or ColorSequence.new(Color3.fromRGB(255, 255, 255))
    beam.Transparency = props.transparency or NumberSequence.new(0)
    beam.Width0 = props.width0 or 1
    beam.Width1 = props.width1 or 1
    beam.CurveSize0 = props.curveSize0 or 0
    beam.CurveSize1 = props.curveSize1 or 0
    beam.FaceCamera = props.faceCamera ~= false
    beam.LightEmission = props.lightEmission or 1
    beam.LightInfluence = props.lightInfluence or 0
    beam.Enabled = props.enabled ~= false
    beam.Texture = props.texture
    beam.TextureLength = props.textureLength or 1
    beam.TextureMode = props.textureMode or Enum.TextureMode.Stretch
    beam.TextureSpeed = props.textureSpeed or 0
    
    if props.parent then
        beam.Parent = props.parent
    end
    
    return beam
end
```

## Effect Presets

```lua
ParticleSystem.Presets = {}

-- Fire
ParticleSystem.Presets.fire = function(parent: Instance, position: Vector3?): ParticleEmitter
    local attachment = Instance.new("Attachment")
    attachment.Name = "FireEmitter"
    if position then attachment.Position = position end
    attachment.Parent = parent
    
    return ParticleSystem.new():createEmitter({
        parent = attachment,
        texture = "rbxassetid://241647430",
        rate = 50,
        lifetime = NumberRange.new(0.5, 1.5),
        speed = NumberRange.new(2, 5),
        spreadAngle = Vector2.new(45, 45),
        color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 200, 0)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 100, 0)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0))
        }),
        size = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 2),
            NumberSequenceKeypoint.new(1, 0)
        }),
        transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(1, 1)
        }),
        acceleration = Vector3.new(0, 10, 0),
        drag = 2,
        lightEmission = 1,
        lightInfluence = 0
    })
end

-- Smoke
ParticleSystem.Presets.smoke = function(parent: Instance, position: Vector3?): ParticleEmitter
    local attachment = Instance.new("Attachment")
    attachment.Name = "SmokeEmitter"
    if position then attachment.Position = position end
    attachment.Parent = parent
    
    return ParticleSystem.new():createEmitter({
        parent = attachment,
        texture = "rbxassetid://241647430",
        rate = 20,
        lifetime = NumberRange.new(2, 4),
        speed = NumberRange.new(1, 3),
        spreadAngle = Vector2.new(180, 180),
        color = ColorSequence.new(Color3.fromRGB(50, 50, 50)),
        size = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(1, 5)
        }),
        transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.5),
            NumberSequenceKeypoint.new(1, 1)
        }),
        acceleration = Vector3.new(0, 2, 0),
        drag = 1,
        lightEmission = 0,
        lightInfluence = 0
    })
end

-- Sparks
ParticleSystem.Presets.sparks = function(parent: Instance, position: Vector3?): ParticleEmitter
    local attachment = Instance.new("Attachment")
    attachment.Name = "SparksEmitter"
    if position then attachment.Position = position end
    attachment.Parent = parent
    
    return ParticleSystem.new():createEmitter({
        parent = attachment,
        texture = "rbxassetid://241647430",
        rate = 100,
        lifetime = NumberRange.new(0.2, 0.5),
        speed = NumberRange.new(10, 30),
        spreadAngle = Vector2.new(180, 180),
        color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 200)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 150, 0))
        }),
        size = NumberSequence.new(0.2),
        transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(1, 1)
        }),
        acceleration = Vector3.new(0, -20, 0),
        drag = 0,
        velocitySpread = 180,
        lightEmission = 1,
        lightInfluence = 0,
        orientation = Enum.ParticleOrientation.VelocityPerpendicular
    })
end

-- Magic/Spell
ParticleSystem.Presets.magic = function(parent: Instance, color: Color3, position: Vector3?): ParticleEmitter
    local attachment = Instance.new("Attachment")
    attachment.Name = "MagicEmitter"
    if position then attachment.Position = position end
    attachment.Parent = parent
    
    return ParticleSystem.new():createEmitter({
        parent = attachment,
        texture = "rbxassetid://241647430",
        rate = 30,
        lifetime = NumberRange.new(1, 2),
        speed = NumberRange.new(2, 8),
        spreadAngle = Vector2.new(90, 90),
        color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, color:lerp(Color3.new(1,1,1), 0.5)),
            ColorSequenceKeypoint.new(0.5, color),
            ColorSequenceKeypoint.new(1, color:lerp(Color3.new(0,0,0), 0.5))
        }),
        size = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.5),
            NumberSequenceKeypoint.new(0.5, 1.5),
            NumberSequenceKeypoint.new(1, 0)
        }),
        transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(1, 1)
        }),
        acceleration = Vector3.new(0, 5, 0),
        drag = 0.5,
        lightEmission = 0.5,
        lightInfluence = 0.2,
        rotSpeed = NumberRange.new(-180, 180)
    })
end

-- Explosion
ParticleSystem.Presets.explosion = function(position: Vector3): {ParticleEmitter}
    local attachment = Instance.new("Attachment")
    attachment.Position = position
    attachment.Parent = workspace.Terrain
    
    local emitters = {}
    
    -- Main flash
    table.insert(emitters, ParticleSystem.new():createEmitter({
        parent = attachment,
        texture = "rbxassetid://241647430",
        rate = 0,
        lifetime = NumberRange.new(0.1, 0.3),
        speed = NumberRange.new(0, 0),
        color = ColorSequence.new(Color3.fromRGB(255, 255, 200)),
        size = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(0.5, 10),
            NumberSequenceKeypoint.new(1, 0)
        }),
        transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(1, 1)
        }),
        lightEmission = 1
    }))
    emitters[1]:Emit(1)
    
    -- Shockwave
    table.insert(emitters, ParticleSystem.new():createEmitter({
        parent = attachment,
        texture = "rbxassetid://241647430",
        rate = 0,
        lifetime = NumberRange.new(0.3, 0.5),
        speed = NumberRange.new(20, 40),
        spreadAngle = Vector2.new(180, 180),
        color = ColorSequence.new(Color3.fromRGB(255, 200, 100)),
        size = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 2),
            NumberSequenceKeypoint.new(1, 0)
        }),
        transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.5),
            NumberSequenceKeypoint.new(1, 1)
        }),
        acceleration = Vector3.new(0, -5, 0),
        velocitySpread = 180
    }))
    emitters[2]:Emit(20)
    
    -- Debris
    table.insert(emitters, ParticleSystem.new():createEmitter({
        parent = attachment,
        texture = "rbxassetid://241647430",
        rate = 0,
        lifetime = NumberRange.new(1, 3),
        speed = NumberRange.new(5, 15),
        spreadAngle = Vector2.new(180, 180),
        color = ColorSequence.new(Color3.fromRGB(100, 80, 60)),
        size = NumberSequence.new(0.5),
        transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(1, 1)
        }),
        acceleration = Vector3.new(0, -30, 0),
        velocitySpread = 180,
        orientation = Enum.ParticleOrientation.VelocityPerpendicular
    }))
    emitters[3]:Emit(30)
    
    -- Cleanup
    task.delay(3, function()
        attachment:Destroy()
    end)
    
    return emitters
end

-- Healing
ParticleSystem.Presets.heal = function(parent: Instance, position: Vector3?): ParticleEmitter
    local attachment = Instance.new("Attachment")
    attachment.Name = "HealEmitter"
    if position then attachment.Position = position end
    attachment.Parent = parent
    
    return ParticleSystem.new():createEmitter({
        parent = attachment,
        texture = "rbxassetid://241647430",
        rate = 20,
        lifetime = NumberRange.new(1, 2),
        speed = NumberRange.new(1, 3),
        spreadAngle = Vector2.new(45, 45),
        color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(100, 255, 100)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(50, 200, 50))
        }),
        size = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.5),
            NumberSequenceKeypoint.new(1, 0)
        }),
        transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(1, 1)
        }),
        acceleration = Vector3.new(0, 5, 0),
        drag = 0.5,
        lightEmission = 0.5
    })
end
```

## Particle Pooling

```lua
function ParticleSystem:createPool(preset: string, size: number, parent: Instance): ParticlePool
    local pool = {
        preset = preset,
        size = size,
        available = {},
        inUse = {},
        parent = parent
    }
    
    for i = 1, size do
        local emitter = self.Presets[preset](parent)
        emitter.Enabled = false
        table.insert(pool.available, emitter)
    end
    
    function pool:get(): ParticleEmitter?
        local emitter = table.remove(self.available)
        if emitter then
            emitter.Enabled = true
            table.insert(self.inUse, emitter)
            return emitter
        end
        return nil
    end
    
    function pool:release(emitter: ParticleEmitter)
        for i, e in ipairs(self.inUse) do
            if e == emitter then
                table.remove(self.inUse, i)
                emitter.Enabled = false
                table.insert(self.available, emitter)
                break
            end
        end
    end
    
    function pool:emitAll(count: number?)
        for _, emitter in ipairs(self.inUse) do
            emitter:Emit(count or 1)
        end
    end
    
    function pool:clear()
        for _, emitter in ipairs(self.inUse) do
            emitter.Enabled = false
            table.insert(self.available, emitter)
        end
        self.inUse = {}
    end
    
    self.pools[preset] = pool
    return pool
end

function ParticleSystem:getFromPool(preset: string): ParticleEmitter?
    local pool = self.pools[preset]
    if pool then return pool:get() end
    return nil
end
```

## Effect Sequencing

```lua
function ParticleSystem:sequence(effects: {EffectStep}): EffectSequence
    local sequence = {
        effects = effects,
        current = 1,
        running = false
    }
    
    function sequence:play()
        self.running = true
        self:runStep(1)
    end
    
    function sequence:runStep(index: number)
        if not self.running or index > #self.effects then
            self.running = false
            return
        end
        
        local step = self.effects[index]
        local emitter = step.emitter or ParticleSystem.Presets[step.preset](step.parent, step.position)
        
        if step.emit then
            emitter:Emit(step.emit)
        end
        
        if step.duration then
            task.delay(step.duration, function()
                if step.cleanup then
                    emitter:Destroy()
                end
                self:runStep(index + 1)
            end)
        else
            self:runStep(index + 1)
        end
    end
    
    function sequence:stop()
        self.running = false
    end
    
    return sequence
end

type EffectStep = {
    preset: string?,           -- Use built-in preset
    emitter: ParticleEmitter?, -- Or custom emitter
    parent: Instance?,         -- Parent for preset
    position: Vector3?,        -- Position for preset
    emit: number?,             -- Number of particles to emit
    duration: number?,         -- Wait before next step
    cleanup: boolean?          -- Destroy emitter after
}

type EffectSequence = {
    play: () -> (),
    stop: () -> ()
}
```

## Configuration

```lua
type ParticleSystemConfig = {
    maxEmitters: number?
}

type EmitterProps = {
    id: string?,
    parent: Instance?,
    texture: string?,
    rate: number?,
    enabled: boolean?,
    lifetime: NumberRange?,
    speed: NumberRange?,
    spreadAngle: Vector2?,
    emissionDirection: Enum.NormalId?,
    color: ColorSequence?,
    size: NumberSequence?,
    transparency: NumberSequence?,
    rotation: NumberRange?,
    rotSpeed: NumberRange?,
    acceleration: Vector3?,
    drag: number?,
    velocitySpread: number?,
    lightEmission: number?,
    lightInfluence: number?,
    squash: NumberSequence?,
    zOffset: number?,
    orientation: Enum.ParticleOrientation?
}

type TrailProps = {
    attachment0: Attachment,
    attachment1: Attachment,
    color: ColorSequence?,
    transparency: NumberSequence?,
    lifetime: number?,
    minLength: number?,
    maxLength: number?,
    faceCamera: boolean?,
    lightEmission: number?,
    lightInfluence: number?,
    enabled: boolean?,
    texture: string?,
    textureLength: number?,
    textureMode: Enum.TextureMode?,
    parent: Instance?
}

type BeamProps = {
    attachment0: Attachment,
    attachment1: Attachment,
    color: ColorSequence?,
    transparency: NumberSequence?,
    width0: number?,
    width1: number?,
    curveSize0: number?,
    curveSize1: number?,
    faceCamera: boolean?,
    lightEmission: number?,
    lightInfluence: number?,
    enabled: boolean?,
    texture: string?,
    textureLength: number?,
    textureMode: Enum.TextureMode?,
    textureSpeed: number?,
    parent: Instance?
}

type ParticlePool = {
    preset: string,
    size: number,
    available: {ParticleEmitter},
    inUse: {ParticleEmitter},
    get: () -> ParticleEmitter?,
    release: (emitter: ParticleEmitter) -> (),
    emitAll: (count: number?) -> (),
    clear: () -> ()
}
```

## Usage Example

```lua
local ParticleSystem = require(path.to.ParticleSystem)

local particles = ParticleSystem.new()

-- Use presets
local fire = particles.Presets.fire(workspace.Campfire, Vector3.new(0, 2, 0))
local smoke = particles.Presets.smoke(workspace.Campfire, Vector3.new(0, 3, 0))

-- Create custom emitter
local sparkEmitter = particles:createEmitter({
    parent = workspace.Sword.Tip,
    texture = "rbxassetid://241647430",
    rate = 0,
    lifetime = NumberRange.new(0.2, 0.5),
    speed = NumberRange.new(10, 20),
    spreadAngle = Vector2.new(180, 180),
    color = ColorSequence.new(Color3.fromRGB(255, 255, 200)),
    size = NumberSequence.new(0.3),
    acceleration = Vector3.new(0, -20, 0),
    velocitySpread = 180,
    lightEmission = 1
})

-- Emit on hit
workspace.Sword.Touched:Connect(function(hit)
    if hit.Parent:FindFirstChild("Humanoid") then
        sparkEmitter:Emit(10)
    end
end)

-- Explosion
local function createExplosion(position: Vector3)
    particles.Presets.explosion(position)
end

-- Pool for frequent effects
local firePool = particles:createPool("fire", 5, workspace.Effects)

-- Use pool
local fireEmitter = firePool:get()
if fireEmitter then
    fireEmitter.Parent = workspace.Torch
    fireEmitter:Emit(20)
    task.delay(2, function()
        firePool:release(fireEmitter)
    end)
end

-- Sequence
local spellSequence = particles:sequence({
    {preset = "magic", parent = player.Character, position = Vector3.new(0, 2, 0), emit = 10, duration = 0.2},
    {preset = "sparks", parent = player.Character, position = Vector3.new(0, 2, 0), emit = 20, duration = 0.3},
    {preset = "magic", parent = player.Character, position = Vector3.new(0, 2, 0), emit = 15, duration = 0.5, cleanup = true}
})
spellSequence:play()

-- Trail on moving object
local attachment0 = Instance.new("Attachment", workspace.Sword.Tip)
attachment0.Position = Vector3.new(0, -2, 0)
local attachment1 = Instance.new("Attachment", workspace.Sword.Tip)
attachment1.Position = Vector3.new(0, 2, 0)

local trail = particles:createTrail({
    attachment0 = attachment0,
    attachment1 = attachment1,
    color = ColorSequence.new(Color3.fromRGB(0, 100, 255)),
    lifetime = 0.3,
    minLength = 0.5,
    maxLength = 5
})

-- Beam between two points
local beam = particles:createBeam({
    attachment0 = Instance.new("Attachment", workspace.PointA),
    attachment1 = Instance.new("Attachment", workspace.PointB),
    color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, Color3.fromRGB(0, 255, 255)),
        ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 100, 255))
    }),
    width0 = 0.5,
    width1 = 0.1,
    curveSize0 = 2,
    faceCamera = true
})
```