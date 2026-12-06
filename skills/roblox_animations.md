# Roblox Animations Skill

## Overview
This skill covers the core animation workflow in Roblox including Animator, AnimationTrack, markers, priorities, and replication patterns.

## Core Workflow

```lua
-- 1. Get Animator (create if needed)
local humanoid = character:FindFirstChild("Humanoid")
local animator = humanoid:FindFirstChild("Animator") or Instance.new("Animator", humanoid)

-- 2. Load Animation
local animation = Instance.new("Animation")
animation.AnimationId = "rbxassetid://1234567890"
local track = animator:LoadAnimation(animation)

-- 3. Play/Control
track:Play(0.15)           -- fade in time
track:Stop(0.2)            -- fade out time
track:AdjustSpeed(1.5)     -- playback speed
track:AdjustWeight(1, 0.3) -- blend weight
```

## Priority Hierarchy

| Priority | Value | Use Case |
|----------|-------|----------|
| Core | 0 | Internal (don't use) |
| Idle | 1 | Breathing, idle stance |
| Movement | 2 | Walk, run, swim |
| Action | 3 | Attacks, interactions |
| Action2 | 4 | Secondary actions |
| Action3 | 5 | Tertiary actions |
| Action4 | 6 | Highest gameplay priority |

**Same priority tracks blend** unless weights are managed explicitly.

## Animation Markers

Add markers in Animation Editor (e.g., "Hit", "Footstep", "Land"):

```lua
-- Connect to markers
track:GetMarkerReachedSignal("Hit"):Connect(function(param)
    -- param contains marker value if set
    playHitEffect()
    playHitSound()
end)

track:GetMarkerReachedSignal("Footstep"):Connect(function()
    playFootstepSound()
end)
```

**Use markers for VFX/sounds — NOT for damage authorization.**

## Client vs Server

### Visual-Only (Emotes, Cosmetic)
```lua
-- Client plays locally
local track = animator:LoadAnimation(emoteAnimation)
track:Play()
```

### Gameplay-Critical (Combat, Movement)
```lua
-- Option 1: Server plays on character (replicates automatically)
-- Server
local track = animator:LoadAnimation(combatAnimation)
track:Play()

-- Option 2: Server fires remote for local playback (smoother)
-- Server
HitFxRemote:FireAllClients(attacker, "SwordHit")

-- Client
HitFxRemote.OnClientEvent:Connect(function(attacker, effectName)
    local track = attacker.Animator:LoadAnimation(effects[effectName])
    track:Play()
end)
```

## Caching Tracks

```lua
local AnimationCache = {}
AnimationCache.__index = AnimationCache

function AnimationCache.new()
    local self = setmetatable({}, AnimationCache)
    self.tracks = {}
    return self
end

function AnimationCache:get(animator: Animator, animationId: string): AnimationTrack
    local key = animator .. "_" .. animationId
    if not self.tracks[key] then
        local animation = Instance.new("Animation")
        animation.AnimationId = animationId
        self.tracks[key] = animator:LoadAnimation(animation)
    end
    return self.tracks[key]
end

function AnimationCache:clear(animator: Animator?)
    if animator then
        for key, track in pairs(self.tracks) do
            if key:find(tostring(animator)) then
                track:Stop()
                self.tracks[key] = nil
            end
        end
    else
        self.tracks = {}
    end
end
```

## Tool Animations

```lua
-- Stop prior action tracks on Equip/Activate
tool.Equipped:Connect(function()
    stopActionTracks(humanoid)
end)

tool.Activated:Connect(function()
    stopActionTracks(humanoid)
    
    local track = animator:LoadAnimation(tool.SwingAnim)
    track:Play(0.15)  -- fade in
    
    track.Stopped:Connect(function()
        -- Resume idle
    end)
end)

function stopActionTracks(humanoid: Humanoid)
    local animator = humanoid:FindFirstChild("Animator")
    if animator then
        for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
            if track.Priority >= Enum.AnimationPriority.Action then
                track:Stop(0.2)
            end
        end
    end
end
```

## Animate Script Customization

Fork the default Animate script for custom locomotion, or layer Action tracks atop default walk/idle:

```lua
-- Custom movement
RunService.Heartbeat:Connect(function()
    local speed = humanoid.WalkSpeed
    local moveDir = humanoid.MoveDirection.Magnitude
    
    if moveDir > 0 then
        walkTrack:AdjustSpeed(speed / 16)
        if not walkTrack.IsPlaying then walkTrack:Play(0.1) end
    else
        walkTrack:Stop(0.1)
    end
end)
```

## Best Practices Checklist

- [ ] Use `Animator:LoadAnimation` (not deprecated `humanoid:LoadAnimation`)
- [ ] Set `Priority` explicitly on AnimationTrack
- [ ] Cache frequent tracks per character
- [ ] Validate server-side for damage (markers ≠ authorization)
- [ ] Clean up tracks on respawn (`animator:Destroy()` or cache clear)
- [ ] Use `AdjustWeight` for smooth blending
- [ ] Keep animation IDs in shared config for easy updates

## References

- Combat integration → `roblox_combat_systems`
- Module architecture → `roblox_modules_architecture`