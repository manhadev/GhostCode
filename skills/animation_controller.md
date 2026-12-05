# AnimationController Skill Reference

## Overview
The AnimationController skill manages animations, animation blending, and procedural animation for characters and objects.

## Architecture

```lua
local AnimationController = {}
AnimationController.__index = AnimationController

function AnimationController.new(config: AnimationControllerConfig?)
    local self = setmetatable({}, AnimationController)
    self.config = config or {}
    self.animations = {}
    self.tracks = {}
    self.blendTree = nil
    self.logger = Logger.new("AnimationController")
    return self
end
```

## Animation Loading

```lua
function AnimationController:loadAnimation(animationId: string | Instance, name: string?): AnimationTrack
    local animation
    if type(animationId) == "string" then
        animation = Instance.new("Animation")
        animation.AnimationId = animationId
    else
        animation = animationId
    end
    
    local animator = self:getAnimator()
    if not animator then
        self.logger:error("No animator found")
        return nil
    end
    
    local track = animator:LoadAnimation(animation)
    name = name or animation.AnimationId
    self.animations[name] = track
    self.tracks[name] = {track = track, animation = animation, weight = 0}
    
    return track
end

function AnimationController:getAnimator(): Animator?
    local character = game:GetService("Players").LocalPlayer.Character
    if not character then return nil end
    local humanoid = character:FindFirstChild("Humanoid")
    if not humanoid then return nil end
    return humanoid:FindFirstChild("Animator") or Instance.new("Animator", humanoid)
end

function AnimationController:preload(animationIds: {string})
    for _, id in ipairs(animationIds) do
        self:loadAnimation(id)
    end
end
```

## Playback Control

```lua
function AnimationController:play(name: string, params: PlayParams?): AnimationTrack?
    local data = self.tracks[name]
    if not data then
        self.logger:warn("Animation not loaded: " .. name)
        return nil
    end
    
    params = params or {}
    local track = data.track
    
    -- Stop conflicting animations
    if params.stopOthers then
        self:stopAllExcept(name)
    end
    
    -- Apply params
    track.Priority = params.priority or Enum.AnimationPriority.Action
    track.Looped = params.looped ~= false
    track:Play(params.fadeTime or 0.1, params.weight or 1, params.speed or 1)
    
    data.weight = params.weight or 1
    self:updateBlending()
    
    return track
end

function AnimationController:stop(name: string, fadeTime: number?)
    local data = self.tracks[name]
    if data then
        data.track:Stop(fadeTime or 0.1)
        data.weight = 0
        self:updateBlending()
    end
end

function AnimationController:stopAll(fadeTime: number?)
    for name, data in pairs(self.tracks) do
        data.track:Stop(fadeTime or 0.1)
        data.weight = 0
    end
end

function AnimationController:stopAllExcept(exceptName: string, fadeTime: number?)
    for name, data in pairs(self.tracks) do
        if name ~= exceptName then
            data.track:Stop(fadeTime or 0.1)
            data.weight = 0
        end
    end
    self:updateBlending()
end

function AnimationController:adjustSpeed(name: string, speed: number)
    local data = self.tracks[name]
    if data then
        data.track:AdjustSpeed(speed)
    end
end

function AnimationController:adjustWeight(name: string, weight: number, fadeTime: number?)
    local data = self.tracks[name]
    if data then
        data.track:AdjustWeight(weight, fadeTime or 0.1)
        data.weight = weight
        self:updateBlending()
    end
end
```

## Animation Blending

```lua
function AnimationController:createBlendTree(): BlendTree
    self.blendTree = {
        nodes = {},
        root = nil
    }
    return self.blendTree
end

function AnimationController:addBlendNode(name: string, nodeType: "clip" | "blend1d" | "blend2d", params: BlendNodeParams): BlendNode
    local node = {
        name = name,
        type = nodeType,
        params = params,
        weight = 1
    }
    self.blendTree.nodes[name] = node
    return node
end

function AnimationController:blend1d(parameter: string, clips: {BlendClip}, params: Blend1DParams): BlendNode
    return self:addBlendNode("blend1d_" .. parameter, "blend1d", {
        parameter = parameter,
        clips = clips,
        threshold = params.threshold or 0.01
    })
end

function AnimationController:blend2d(parameterX: string, parameterY: string, clips: {BlendClip2D}, params: Blend2DParams): BlendNode
    return self:addBlendNode("blend2d_" .. parameterX .. "_" .. parameterY, "blend2d", {
        parameterX = parameterX,
        parameterY = parameterY,
        clips = clips
    })
end

function AnimationController:updateBlending()
    if not self.blendTree or not self.blendTree.root then return end
    
    -- Evaluate blend tree
    self:evaluateBlendNode(self.blendTree.root)
end

function AnimationController:evaluateBlendNode(node: BlendNode)
    if node.type == "clip" then
        local data = self.tracks[node.params.animation]
        if data then
            data.track:AdjustWeight(node.weight, 0.1)
        end
    elseif node.type == "blend1d" then
        local param = self:getBlendParameter(node.params.parameter)
        self:calculate1DWeights(node, param)
    elseif node.type == "blend2d" then
        local paramX = self:getBlendParameter(node.params.parameterX)
        local paramY = self:getBlendParameter(node.params.parameterY)
        self:calculate2DWeights(node, paramX, paramY)
    end
    
    for _, child in ipairs(node.children or {}) do
        self:evaluateBlendNode(child)
    end
end

function AnimationController:calculate1DWeights(node: BlendNode, param: number)
    local clips = node.params.clips
    for i, clip in ipairs(clips) do
        local nextClip = clips[i + 1]
        if not nextClip or param <= nextClip.threshold then
            local weight = 1
            if i > 1 then
                local prev = clips[i - 1]
                local range = clip.threshold - prev.threshold
                if range > 0 then
                    weight = (param - prev.threshold) / range
                end
            end
            local data = self.tracks[clip.animation]
            if data then
                data.track:AdjustWeight(weight * node.weight, 0.1)
            end
        end
    end
end

function AnimationController:getBlendParameter(name: string): number
    -- Override to provide custom parameters (speed, direction, etc.)
    return self.config.parameters and self.config.parameters[name] or 0
end
```

## Procedural Animation

```lua
function AnimationController:createProceduralAnimation(name: string, fn: (dt: number, track: AnimationTrack) -> ()): ProceduralAnimation
    local track = Instance.new("Animation")
    track.AnimationId = "rbxassetid://0" -- Dummy
    
    local animator = self:getAnimator()
    local animTrack = animator:LoadAnimation(track)
    
    local procAnim = {
        name = name,
        track = animTrack,
        updateFn = fn,
        running = false,
        connection = nil
    }
    
    self.animations[name] = animTrack
    
    function procAnim:start()
        self.running = true
        self.track:Play(0, 1, 1)
        self.connection = game:GetService("RunService").Heartbeat:Connect(function(dt)
            if self.running then
                self.updateFn(dt, self.track)
            end
        end)
    end
    
    function procAnim:stop()
        self.running = false
        if self.connection then
            self.connection:Disconnect()
        end
        self.track:Stop(0.1)
    end
    
    return procAnim
end

-- Example: Procedural breathing
function AnimationController:createBreathingAnimation(intensity: number, speed: number): ProceduralAnimation
    return self:createProceduralAnimation("breathing", function(dt, track)
        local time = tick() * speed
        local breath = math.sin(time) * intensity
        
        -- Apply to character joints
        local character = game:GetService("Players").LocalPlayer.Character
        if character then
            local upperTorso = character:FindFirstChild("UpperTorso")
            if upperTorso then
                local waist = upperTorso:FindFirstChild("Waist")
                if waist then
                    waist.C0 = waist.C0:Lerp(CFrame.Angles(breath, 0, 0), 0.1)
                end
            end
        end
    end)
end

-- Example: Procedural head look-at
function AnimationController:createHeadLookAt(target: Instance, maxAngle: number): ProceduralAnimation
    return self:createProceduralAnimation("head_look", function(dt, track)
        local character = game:GetService("Players").LocalPlayer.Character
        if not character or not target then return end
        
        local head = character:FindFirstChild("Head")
        local hrp = character:FindFirstChild("HumanoidRootPart")
        if not head or not hrp then return end
        
        local targetPos = target.Position
        local lookDir = (targetPos - head.Position).Unit
        local headCFrame = CFrame.lookAt(head.Position, head.Position + lookDir)
        local relative = hrp.CFrame:ToObjectSpace(headCFrame)
        local _, y, _ = relative:ToEulerAnglesYXZ()
        
        y = math.clamp(y, -maxAngle, maxAngle)
        
        local neck = head:FindFirstChild("Neck")
        if neck then
            neck.C0 = neck.C0:Lerp(CFrame.Angles(0, y, 0), 0.1)
        end
    end)
end
```

## Animation Events

```lua
function AnimationController:onKeyframeReached(name: string, keyframeName: string, callback: () -> ())
    local data = self.tracks[name]
    if data then
        data.track:GetMarkerReachedSignal(keyframeName):Connect(callback)
    end
end

function AnimationController:onStopped(name: string, callback: () -> ())
    local data = self.tracks[name]
    if data then
        data.track.Stopped:Connect(callback)
    end
end

function AnimationController:onLooped(name: string, callback: () -> ())
    local data = self.tracks[name]
    if data then
        data.track.DidLoop:Connect(callback)
    end
end
```

## IK (Inverse Kinematics)

```lua
function AnimationController:setupIK(rigType: Enum.HumanoidRigType): IKController
    local character = game:GetService("Players").LocalPlayer.Character
    if not character then return nil end
    
    local ik = {
        character = character,
        rigType = rigType,
        targets = {}
    }
    
    function ik:addTarget(name: string, effector: BasePart, target: Instance, weight: number?)
        self.targets[name] = {
            effector = effector,
            target = target,
            weight = weight or 1,
            chain = self:buildChain(effector)
        }
    end
    
    function ik:buildChain(effector: BasePart): {BasePart}
        local chain = {}
        local current = effector
        while current and current.Name ~= "HumanoidRootPart" do
            table.insert(chain, 1, current)
            current = current.Parent
        end
        return chain
    end
    
    function ik:update(dt: number)
        for name, targetData in pairs(self.targets) do
            self:solveIK(targetData, dt)
        end
    end
    
    function ik:solveIK(targetData: IKTarget, dt: number)
        local chain = targetData.chain
        local targetPos = targetData.target.Position
        local weight = targetData.weight
        
        -- FABRIK algorithm (simplified)
        for i = #chain, 2, -1 do
            local current = chain[i]
            local parent = chain[i - 1]
            
            if current and parent then
                local dir = (targetPos - current.Position).Unit
                local distance = (targetPos - current.Position).Magnitude
                local maxReach = (current.Size + parent.Size).Magnitude
                
                if distance > maxReach * weight then
                    local newPos = parent.Position + dir * maxReach * weight
                    current.CFrame = CFrame.lookAt(newPos, targetPos)
                end
            end
        end
    end
    
    return ik
end

type IKTarget = {
    effector: BasePart,
    target: Instance,
    weight: number,
    chain: {BasePart}
}

type IKController = {
    addTarget: (name: string, effector: BasePart, target: Instance, weight: number?) -> (),
    update: (dt: number) -> ()
}
```

## Configuration

```lua
type AnimationControllerConfig = {
    defaultPriority: Enum.AnimationPriority?,
    defaultFadeTime: number?,
    parameters: {[string]: number}?
}

type PlayParams = {
    priority: Enum.AnimationPriority?,
    looped: boolean?,
    fadeTime: number?,
    weight: number?,
    speed: number?,
    stopOthers: boolean?
}

type BlendTree = {
    nodes: {[string]: BlendNode},
    root: BlendNode?
}

type BlendNode = {
    name: string,
    type: "clip" | "blend1d" | "blend2d",
    params: BlendNodeParams,
    weight: number,
    children: {BlendNode}?
}

type BlendNodeParams = {
    animation: string?,           -- for clip
    parameter: string?,           -- for blend1d
    parameterX: string?,          -- for blend2d
    parameterY: string?,          -- for blend2d
    clips: {BlendClip}?,          -- for blend1d
    clips: {BlendClip2D}?,        -- for blend2d
    threshold: number?
}

type BlendClip = {
    animation: string,
    threshold: number
}

type BlendClip2D = {
    animation: string,
    position: Vector2
}

type Blend1DParams = {
    threshold: number?
}

type Blend2DParams = {}

type ProceduralAnimation = {
    name: string,
    track: AnimationTrack,
    updateFn: (dt: number, track: AnimationTrack) -> (),
    running: boolean,
    connection: RBXScriptConnection?,
    start: () -> (),
    stop: () -> ()
}
```

## Usage Example

```lua
local AnimationController = require(path.to.AnimationController)

local animController = AnimationController.new()

-- Load animations
animController:loadAnimation("rbxassetid://507771019", "walk")
animController:loadAnimation("rbxassetid://507771675", "run")
animController:loadAnimation("rbxassetid://507770453", "jump")
animController:loadAnimation("rbxassetid://507770818", "idle")

-- Play with blending
animController:play("idle", {looped = true, priority = Enum.AnimationPriority.Idle})

-- Movement-based blending
local humanoid = game:GetService("Players").LocalPlayer.Character.Humanoid
game:GetService("RunService").Heartbeat:Connect(function()
    local speed = humanoid.WalkSpeed
    if speed > 16 then
        animController:play("run", {stopOthers = true})
    elseif speed > 2 then
        animController:play("walk", {stopOthers = true})
    else
        animController:play("idle", {stopOthers = true})
    end
end)

-- Procedural breathing
local breathing = animController:createBreathingAnimation(0.1, 0.5)
breathing:start()

-- Head look-at
local headLook = animController:createHeadLookAt(workspace.Camera, math.rad(45))
headLook:start()

-- Keyframe events
animController:onKeyframeReached("walk", "footstep", function()
    print("Footstep sound!")
end)
```