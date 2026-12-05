# SoundManager Skill Reference

## Overview
The SoundManager skill provides comprehensive audio management including spatial sound, music systems, sound groups, and dynamic audio mixing.

## Architecture

```lua
local SoundManager = {}
SoundManager.__index = SoundManager

function SoundManager.new(config: SoundManagerConfig?)
    local self = setmetatable({}, SoundManager)
    self.config = config or {}
    self.sounds = {}
    self.groups = {}
    self.music = nil
    self.logger = Logger.new("SoundManager")
    return self
end
```

## Sound Creation & Management

```lua
function SoundManager:createSound(soundId: string, props: SoundProps?): Sound
    local sound = Instance.new("Sound")
    sound.SoundId = soundId
    sound.Volume = props and props.volume or 1
    sound.Pitch = props and props.pitch or 1
    sound.Looped = props and props.looped or false
    sound.RollOffMode = props and props.rollOffMode or Enum.RollOffMode.Linear
    sound.RollOffMinDistance = props and props.minDistance or 10
    sound.RollOffMaxDistance = props and props.maxDistance or 100
    sound.EmitterSize = props and props.emitterSize or 5
    sound.PlaybackRegion = props and props.playbackRegion or NumberRange.new(0)
    
    if props and props.parent then
        sound.Parent = props.parent
    end
    
    if props and props.group then
        self:assignToGroup(sound, props.group)
    end
    
    return sound
end

function SoundManager:play(soundId: string, props: PlayProps?): Sound
    local sound = self:createSound(soundId, props)
    sound:Play()
    
    if props and props.destroyOnEnd then
        sound.Ended:Connect(function()
            sound:Destroy()
        end)
    end
    
    return sound
end

function SoundManager:playAtPosition(soundId: string, position: Vector3, props: PlayProps?): Sound
    local attachment = Instance.new("Attachment")
    attachment.Position = position
    attachment.Parent = workspace.Terrain
    
    local sound = self:createSound(soundId, props)
    sound.Parent = attachment
    sound:Play()
    
    if props and props.destroyOnEnd then
        sound.Ended:Connect(function()
            attachment:Destroy()
        end)
    end
    
    return sound
end

function SoundManager:attachToInstance(soundId: string, instance: Instance, props: SoundProps?): Sound
    local sound = self:createSound(soundId, props)
    sound.Parent = instance
    return sound
end
```

## Sound Groups & Mixing

```lua
function SoundManager:createGroup(name: string, props: GroupProps?): SoundGroup
    local group = Instance.new("SoundGroup")
    group.Name = name
    group.Volume = props and props.volume or 1
    group.Parent = game:GetService("SoundService")
    
    self.groups[name] = group
    return group
end

function SoundManager:getGroup(name: string): SoundGroup?
    return self.groups[name]
end

function SoundManager:assignToGroup(sound: Sound, groupName: string)
    local group = self.groups[groupName] or self:createGroup(groupName)
    sound.SoundGroup = group
end

function SoundManager:setGroupVolume(groupName: string, volume: number, fadeTime: number?)
    local group = self.groups[groupName]
    if group then
        if fadeTime and fadeTime > 0 then
            TweenService:Create(group, TweenInfo.new(fadeTime), {Volume = volume}):Play()
        else
            group.Volume = volume
        end
    end
end

function SoundManager:setMasterVolume(volume: number)
    game:GetService("SoundService").Volume = volume
end
```

## Music System

```lua
function SoundManager:playMusic(soundId: string, props: MusicProps?): Sound
    if self.music then
        self:stopMusic(props and props.fadeTime or 1)
    end
    
    self.music = self:createSound(soundId, {
        volume = props and props.volume or 0.5,
        looped = true,
        group = "Music"
    })
    self.music.Parent = game:GetService("SoundService")
    self.music:Play()
    
    if props and props.fadeIn then
        self.music.Volume = 0
        TweenService:Create(self.music, TweenInfo.new(props.fadeIn), {Volume = props.volume or 0.5}):Play()
    end
    
    return self.music
end

function SoundManager:stopMusic(fadeTime: number?)
    if self.music then
        if fadeTime and fadeTime > 0 then
            TweenService:Create(self.music, TweenInfo.new(fadeTime), {Volume = 0}):Play()
            task.delay(fadeTime, function()
                if self.music then self.music:Stop() end
            end)
        else
            self.music:Stop()
        end
        self.music = nil
    end
end

function SoundManager:crossfade(newMusicId: string, duration: number?, props: MusicProps?)
    duration = duration or 2
    local newMusic = self:createSound(newMusicId, {
        volume = 0,
        looped = true,
        group = "Music"
    })
    newMusic.Parent = game:GetService("SoundService")
    newMusic:Play()
    
    if self.music then
        TweenService:Create(self.music, TweenInfo.new(duration), {Volume = 0}):Play()
    end
    TweenService:Create(newMusic, TweenInfo.new(duration), {Volume = props and props.volume or 0.5}):Play()
    
    task.delay(duration, function()
        if self.music then self.music:Destroy() end
        self.music = newMusic
    end)
end

function SoundManager:pauseMusic()
    if self.music then self.music:Pause() end
end

function SoundManager:resumeMusic()
    if self.music then self.music:Resume() end
end
```

## Spatial Audio

```lua
function SoundManager:createSpatialSound(soundId: string, position: Vector3, props: SpatialProps?): Sound
    local part = Instance.new("Part")
    part.Size = Vector3.new(1, 1, 1)
    part.Transparency = 1
    part.CanCollide = false
    part.Anchored = true
    part.Position = position
    part.Parent = workspace
    
    local sound = self:createSound(soundId, {
        volume = props and props.volume or 1,
        rollOffMode = props and props.rollOffMode or Enum.RollOffMode.Inverse,
        minDistance = props and props.minDistance or 10,
        maxDistance = props and props.maxDistance or 100,
        emitterSize = props and props.emitterSize or 5
    })
    sound.Parent = part
    
    if props and props.followTarget then
        local connection
        connection = game:GetService("RunService").Heartbeat:Connect(function()
            if props.followTarget and props.followTarget.Parent then
                part.Position = props.followTarget.Position
            else
                connection:Disconnect()
            end
        end)
    end
    
    return sound
end

function SoundManager:createListener(position: Vector3?, props: ListenerProps?)
    local SoundService = game:GetService("SoundService")
    SoundService:SetListener(props and props.listenerType or Enum.ListenerType.ObjectPosition, position and Instance.new("Attachment", workspace.Terrain) or nil)
    if position then
        local attachment = Instance.new("Attachment", workspace.Terrain)
        attachment.Position = position
        SoundService:SetListener(Enum.ListenerType.ObjectPosition, attachment)
    end
end
```

## Dynamic Audio

```lua
function SoundManager:createDynamicLayer(layers: {DynamicLayer}): DynamicAudio
    local audio = {
        layers = {},
        playing = false
    }
    
    for _, layer in ipairs(layers) do
        local sound = self:createSound(layer.soundId, {
            volume = 0,
            looped = true,
            group = "Dynamic"
        })
        sound.Parent = game:GetService("SoundService")
        table.insert(audio.layers, {sound = sound, intensity = layer.intensity or 1})
    end
    
    function audio:setIntensity(layerName: string, intensity: number)
        for _, layer in ipairs(self.layers) do
            if layer.sound.Name == layerName then
                layer.intensity = math.clamp(intensity, 0, 1)
                layer.sound.Volume = layer.intensity
            end
        end
    end
    
    function audio:play()
        self.playing = true
        for _, layer in ipairs(self.layers) do
            layer.sound:Play()
        end
    end
    
    function audio:stop()
        self.playing = false
        for _, layer in ipairs(self.layers) do
            layer.sound:Stop()
        end
    end
    
    return audio
end

function SoundManager:applyEffect(sound: Sound, effectType: Enum.EffectType, props: EffectProps)
    local effect = Instance.new(effectType)
    for prop, value in pairs(props) do
        effect[prop] = value
    end
    effect.Parent = sound
    return effect
end

function SoundManager:createReverbZone(position: Vector3, size: Vector3, props: ReverbProps): Part
    local zone = Instance.new("Part")
    zone.Size = size
    zone.Position = position
    zone.Transparency = 1
    zone.CanCollide = false
    zone.Anchored = true
    zone.Parent = workspace
    
    local reverb = Instance.new("ReverbSoundEffect")
    for prop, value in pairs(props) do
        reverb[prop] = value
    end
    reverb.Parent = zone
    
    return zone
end
```

## Configuration

```lua
type SoundManagerConfig = {
    defaultVolume: number?,
    defaultGroup: string?
}

type SoundProps = {
    volume: number?,
    pitch: number?,
    looped: boolean?,
    rollOffMode: Enum.RollOffMode?,
    minDistance: number?,
    maxDistance: number?,
    emitterSize: number?,
    playbackRegion: NumberRange?,
    parent: Instance?,
    group: string?
}

type PlayProps = {
    volume: number?,
    pitch: number?,
    looped: boolean?,
    destroyOnEnd: boolean?,
    fadeIn: number?,
    group: string?
}

type GroupProps = {
    volume: number?
}

type MusicProps = {
    volume: number?,
    fadeIn: number?,
    fadeTime: number?
}

type SpatialProps = {
    volume: number?,
    rollOffMode: Enum.RollOffMode?,
    minDistance: number?,
    maxDistance: number?,
    emitterSize: number?,
    followTarget: Instance?,
    destroyOnEnd: boolean?
}

type ListenerProps = {
    listenerType: Enum.ListenerType?
}

type DynamicLayer = {
    soundId: string,
    intensity: number?
}

type DynamicAudio = {
    layers: {{sound: Sound, intensity: number}},
    playing: boolean,
    setIntensity: (layerName: string, intensity: number) -> (),
    play: () -> (),
    stop: () -> ()
}

type EffectProps = {
    [string]: any
}

type ReverbProps = {
    Density: number?,
    Diffusion: number?,
    DryLevel: number?,
    WetLevel: number?,
    RoomSize: number?
}
```

## Usage Example

```lua
local SoundManager = require(path.to.SoundManager)

local soundManager = SoundManager.new()

-- Create groups
soundManager:createGroup("SFX", {volume = 0.8})
soundManager:createGroup("Music", {volume = 0.5})
soundManager:createGroup("Ambient", {volume = 0.3})
soundManager:createGroup("UI", {volume = 0.6})

-- Play sounds
soundManager:play("rbxassetid://123456", {group = "SFX", volume = 0.7})
soundManager:playAtPosition("rbxassetid://789012", Vector3.new(0, 5, 0), {group = "SFX"})

-- Music
soundManager:playMusic("rbxassetid://345678", {volume = 0.4, fadeIn = 2})
task.wait(30)
soundManager:crossfade("rbxassetid://901234", 3)

-- Spatial sound
local engineSound = soundManager:createSpatialSound("rbxassetid://567890", Vector3.new(10, 0, 10), {
    volume = 0.8,
    minDistance = 5,
    maxDistance = 50,
    followTarget = workspace.Vehicle
})
engineSound:Play()

-- Dynamic audio (combat music layers)
local combatAudio = soundManager:createDynamicLayer({
    {soundId = "rbxassetid://111111", intensity = 0}, -- Low intensity
    {soundId = "rbxassetid://222222", intensity = 0}, -- Medium
    {soundId = "rbxassetid://333333", intensity = 0}  -- High
})
combatAudio:play()

-- During combat
combatAudio:setIntensity("Low", 1)
task.wait(10)
combatAudio:setIntensity("Medium", 0.8)
combatAudio:setIntensity("Low", 0.2)

-- Reverb zone
soundManager:createReverbZone(Vector3.new(0, 10, 0), Vector3.new(50, 20, 50), {
    Density = 0.8,
    Diffusion = 0.5,
    DryLevel = -6,
    WetLevel = 0,
    RoomSize = 50
})

-- Volume control
soundManager:setGroupVolume("SFX", 0.5, 1) -- Fade SFX over 1 second
soundManager:setMasterVolume(0.8)
```