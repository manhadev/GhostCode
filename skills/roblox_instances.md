# Roblox Instances Reference

## Overview
Instances are the fundamental building blocks of Roblox games. Every object in the DataModel is an Instance with properties, methods, events, and children.

## Base Instance API

### Properties
```lua
instance.Name              -- string: Name of the instance
instance.ClassName         -- string: Class name (read-only)
instance.Parent            -- Instance: Parent in hierarchy
instance.Archivable        -- boolean: Can be cloned/saved
instance.Attributes        -- Dictionary of custom attributes
```

### Methods
```lua
-- Hierarchy
instance:Clone()                              -- Creates copy
instance:Destroy()                            -- Removes permanently
instance:FindFirstChild(name: string, recursive?: boolean): Instance?
instance:FindFirstChildOfClass(className: string): Instance?
instance:FindFirstChildWhichIsA(className: string): Instance?
instance:GetChildren(): {Instance}
instance:GetDescendants(): {Instance}
instance:GetFullName(): string
instance:IsA(className: string): boolean
instance:IsAncestorOf(descendant: Instance): boolean
instance:WaitForChild(name: string, timeOut?: number): Instance

-- Attributes (Luau)
instance:GetAttribute(name: string): any
instance:SetAttribute(name: string, value: any)
instance:GetAttributes(): {[string]: any}
instance.AttributeChanged: RBXScriptSignal

-- Tags (CollectionService)
instance:AddTag(tag: string)
instance:RemoveTag(tag: string)
instance:HasTag(tag: string): boolean
instance:GetTags(): {string}
```

### Events
```lua
instance.Changed: RBXScriptSignal              -- Property changed
instance.ChildAdded: RBXScriptSignal           -- Child added
instance.ChildRemoved: RBXScriptSignal         -- Child removed
instance.DescendantAdded: RBXScriptSignal      -- Descendant added
instance.DescendantRemoving: RBXScriptSignal   -- Descendant removing
instance.AncestryChanged: RBXScriptSignal      -- Parent changed
instance.AttributeChanged: RBXScriptSignal     -- Attribute changed
```

## Core Instances

### Game (DataModel)
```lua
game.Workspace          -- Workspace
game.Players            -- Players service
game.ReplicatedStorage  -- ReplicatedStorage
game.ServerStorage      -- ServerStorage (server only)
game.StarterGui         -- StarterGui
game.StarterPack        -- StarterPack
game.StarterPlayer      -- StarterPlayer
game.Lighting           -- Lighting
game.SoundService       -- SoundService
game.Chat               -- Chat
game.Teams              -- Teams
game:GetService(name: string): Instance
game:IsLoaded(): boolean
game.Loaded: RBXScriptSignal
game.GameId: number
game.PlaceId: number
game.JobId: string
game.CreatorId: number
game.CreatorType: Enum.CreatorType
```

### Workspace
```lua
workspace.Gravity: number
workspace.FallenPartsDestroyHeight: number
workspace.MaxSlopeAngle: number
workspace.SignalBehavior: Enum.SignalBehavior
workspace.StreamingEnabled: boolean
workspace.StreamingMinRadius: number
workspace.StreamingTargetRadius: number
workspace.Terrain: Terrain

-- Raycasting
workspace:Raycast(origin: Vector3, direction: Vector3, params?: RaycastParams): RaycastResult?
workspace:RaycastAll(origin: Vector3, direction: Vector3, params?: RaycastParams): {RaycastResult}
workspace:Spherecast(origin: Vector3, radius: number, direction: Vector3, params?: RaycastParams): RaycastResult?
workspace:Blockcast(cframe: CFrame, size: Vector3, direction: Vector3, params?: RaycastParams): RaycastResult?
workspace:GetPartsInPart(part: BasePart, params?: OverlapParams): {BasePart}
workspace:GetPartsInRadius(position: Vector3, radius: number, params?: OverlapParams): {BasePart}
workspace:GetPartBoundsInBox(cframe: CFrame, size: Vector3, params?: OverlapParams): {BasePart}
workspace:GetPartBoundsInRadius(position: Vector3, radius: number, params?: OverlapParams): {BasePart}
```

### Players
```lua
players:GetPlayers(): {Player}
players:GetPlayerByUserId(userId: number): Player?
players:GetPlayerFromCharacter(character: Model): Player?
players:CreateHumanoidModelFromDescription(description: HumanoidDescription, rigType: Enum.HumanoidRigType): Model
players.PlayerAdded: RBXScriptSignal
players.PlayerRemoving: RBXScriptSignal
players.CharacterAutoLoads: boolean
players.MaxPlayers: number
players.PreferredPlayers: number
players.RespawnTime: number
```

### Player
```lua
player.Name: string
player.UserId: number
player.DisplayName: string
player.Character: Model?
player.CharacterAppearanceId: number
player.AccountAge: number
player.MembershipType: Enum.MembershipType
player.Team: Team?
player.TeamColor: BrickColor
player.Neutral: boolean
player.Backpack: Backpack
player.PlayerGui: PlayerGui
player.PlayerScripts: PlayerScripts
player:GetMouse(): Mouse
player:GetJoinData(): Dictionary
player:LoadCharacter()
player:LoadCharacterWithHumanoidDescription(description: HumanoidDescription)
player:RequestStreamAroundAsync(position: Vector3, timeOut?: number)
player:Kick(message?: string)
player:BanAsync(reason: string)
player:GetNetworkPing(): number
player.DevComputerMovementMode: Enum.DevComputerMovementMode
player.DevTouchMovementMode: Enum.DevTouchMovementMode
player.DevCameraOcclusionMode: Enum.DevCameraOcclusionMode
player.DevComputerCameraMode: Enum.DevComputerCameraMode
player.DevTouchCameraMode: Enum.DevTouchCameraMode
player.CameraMinZoomDistance: number
player.CameraMaxZoomDistance: number
player.CameraMode: Enum.CameraMode
```

### Character / Humanoid
```lua
-- Model (Character)
character.Humanoid: Humanoid
character.Head: Part
character.Torso: Part / UpperTorso, LowerTorso (R15)
character.LeftArm, RightArm, LeftLeg, RightLeg: Part
character:FindFirstChild("HumanoidRootPart"): Part
character:GetAttribute("Health"): number?
character:BreakJoints()
character:MoveTo(position: Vector3)

-- Humanoid
humanoid.Health: number
humanoid.MaxHealth: number
humanoid.WalkSpeed: number
humanoid.JumpPower: number
humanoid.JumpHeight: number
humanoid.HipHeight: number
humanoid.AutoRotate: boolean
humanoid.PlatformStand: boolean
humanoid.Sit: boolean
humanoid.RigType: Enum.HumanoidRigType
humanoid:GetState(): Enum.HumanoidStateType
humanoid:SetStateEnabled(state: Enum.HumanoidStateType, enabled: boolean)
humanoid:ChangeState(state: Enum.HumanoidStateType)
humanoid:MoveTo(position: Vector3)
humanoid:Move(direction: Vector3, relativeToCamera: boolean)
humanoid:Jump()
humanoid:TakeDamage(amount: number)
humanoid:AddAccessory(accessory: Accessory)
humanoid:RemoveAccessories()
humanoid:GetAccessories(): {Accessory}
humanoid:GetAppliedDescription(): HumanoidDescription
humanoid:ApplyDescription(description: HumanoidDescription)
humanoid.Died: RBXScriptSignal
humanoid.Running: RBXScriptSignal
humanoid.Jumping: RBXScriptSignal
humanoid.Climbing: RBXScriptSignal
humanoid.GettingUp: RBXScriptSignal
humanoid.FallingDown: RBXScriptSignal
humanoid.Seated: RBXScriptSignal
humanoid.PlatformStanding: RBXScriptSignal
humanoid.Swimming: RBXScriptSignal
```

## UI Instances

### ScreenGui
```lua
screenGui.Enabled: boolean
screenGui.DisplayOrder: number
screenGui.ResetOnSpawn: boolean
screenGui.IgnoreGuiInset: boolean
screenGui.ZIndexBehavior: Enum.ZIndexBehavior
screenGui.ScreenInsets: Enum.ScreenInsets
screenGui.SafeAreaCompatibility: Enum.SafeAreaCompatibility
```

### Frame
```lua
frame.Size: UDim2
frame.Position: UDim2
frame.AnchorPoint: Vector2
frame.BackgroundColor3: Color3
frame.BackgroundTransparency: number
frame.BorderColor3: Color3
frame.BorderSizePixel: number
frame.Visible: boolean
frame.ZIndex: number
frame.LayoutOrder: number
frame.ClipsDescendants: boolean
frame.Rotation: number
frame.SizeConstraint: Enum.SizeConstraint
```

### TextLabel / TextButton / TextBox
```lua
textLabel.Text: string
textLabel.TextColor3: Color3
textLabel.TextTransparency: number
textLabel.TextSize: number
textLabel.Font: Enum.Font
textLabel.TextScaled: boolean
textLabel.TextWrapped: boolean
textLabel.TextXAlignment: Enum.TextXAlignment
textLabel.TextYAlignment: Enum.TextYAlignment
textLabel.RichText: boolean
textLabel.LineHeight: number

-- TextButton specific
textButton.Modal: boolean
textButton.Selected: boolean
textButton.AutoButtonColor: boolean

-- TextBox specific
textBox.ClearTextOnFocus: boolean
textBox.MultiLine: boolean
textBox.TextEditable: boolean
textBox.PlaceholderText: string
textBox.PlaceholderColor3: Color3
textBox.Focused: RBXScriptSignal
textBox.FocusLost: RBXScriptSignal(enterPressed: boolean, inputObject: InputObject)
```

### ImageLabel / ImageButton
```lua
imageLabel.Image: string (asset ID)
imageLabel.ImageColor3: Color3
imageLabel.ImageTransparency: number
imageLabel.ImageRectOffset: Vector2
imageLabel.ImageRectSize: Vector2
imageLabel.ScaleType: Enum.ScaleType
imageLabel.SliceCenter: Rect
imageLabel.SliceScale: number
imageLabel.TileSize: UDim2
imageLabel.ResampleMode: Enum.ResampleMode
```

### ScrollingFrame
```lua
scrollingFrame.CanvasSize: UDim2
scrollingFrame.CanvasPosition: Vector2
scrollingFrame.ScrollBarThickness: number
scrollingFrame.ScrollBarImageColor3: Color3
scrollingFrame.ScrollBarImageTransparency: number
scrollingFrame.VerticalScrollBarPosition: Enum.VerticalScrollBarPosition
scrollingFrame.VerticalScrollBarInset: Enum.ScrollBarInset
scrollingFrame.HorizontalScrollBarInset: Enum.ScrollBarInset
scrollingFrame.ScrollingDirection: Enum.ScrollingDirection
scrollingFrame.ScrollingEnabled: boolean
scrollingFrame.ElasticBehavior: Enum.ElasticBehavior
```

### Layouts
```lua
-- UIListLayout
listLayout.FillDirection: Enum.FillDirection
listLayout.HorizontalAlignment: Enum.HorizontalAlignment
listLayout.VerticalAlignment: Enum.VerticalAlignment
listLayout.SortOrder: Enum.SortOrder
listLayout.Padding: UDim
listLayout.ItemLineAlignment: Enum.ItemLineAlignment

-- UIGridLayout
gridLayout.CellSize: UDim2
gridLayout.CellPadding: UDim2
gridLayout.StartCorner: Enum.StartCorner
gridLayout.FillDirection: Enum.FillDirection
gridLayout.FillDirectionMaxCells: number

-- UITableLayout
tableLayout.FillDirection: Enum.FillDirection
tableLayout.HorizontalAlignment: Enum.HorizontalAlignment
tableLayout.VerticalAlignment: Enum.VerticalAlignment
tableLayout.Padding: UDim2
tableLayout.MajorAxis: Enum.TableMajorAxis

-- UIPadding
padding.PaddingTop: UDim
padding.PaddingBottom: UDim
padding.PaddingLeft: UDim
padding.PaddingRight: UDim

-- UICorner
corner.CornerRadius: UDim

-- UIStroke
stroke.Color: Color3
stroke.Thickness: number
stroke.Transparency: number
stroke.LineJoinMode: Enum.LineJoinMode
stroke.ApplyStrokeMode: Enum.ApplyStrokeMode

-- UIScale
scale.Scale: number

-- UIAspectRatioConstraint
aspectRatio.AspectRatio: number
aspectRatio.AspectType: Enum.AspectType
aspectRatio.DominantAxis: Enum.DominantAxis
```

## Parts & Physics

### BasePart
```lua
part.Size: Vector3
part.Position: Vector3
part.CFrame: CFrame
part.Orientation: Vector3
part.Rotation: Vector3
part.Color: Color3
part.Material: Enum.Material
part.MaterialVariant: string
part.Transparency: number
part.Reflectance: number
part.Anchored: boolean
part.CanCollide: boolean
part.CanTouch: boolean
part.CanQuery: boolean
part.Massless: boolean
part.Shape: Enum.PartType
part.TopSurface: Enum.SurfaceType
part.BottomSurface: Enum.SurfaceType
part.FrontSurface: Enum.SurfaceType
part.BackSurface: Enum.SurfaceType
part.LeftSurface: Enum.SurfaceType
part.RightSurface: Enum.SurfaceType
part.CustomPhysicalProperties: PhysicalProperties?
part.AssemblyLinearVelocity: Vector3
part.AssemblyAngularVelocity: Vector3
part.AssemblyCenterOfMass: Vector3
part.AssemblyRootPart: BasePart
part:GetMass(): number
part:GetTouchingParts(): {BasePart}
part:GetConnectedParts(recursive?: boolean): {BasePart}
part:ApplyImpulse(impulse: Vector3)
part:ApplyAngularImpulse(impulse: Vector3)
part:ApplyImpulseAtPosition(impulse: Vector3, position: Vector3)
part:SetNetworkOwner(player?: Player)
part.Touched: RBXScriptSignal
part.TouchEnded: RBXScriptSignal
```

### Specialized Parts
```lua
-- MeshPart
meshPart.MeshId: string
meshPart.TextureId: string
meshPart.DoubleSided: boolean

-- UnionOperation
unionOperation.UsePartColor: boolean
unionOperation:SubtractAsync(parts: {BasePart})
unionOperation:UnionAsync(parts: {BasePart})
unionOperation:IntersectAsync(parts: {BasePart})

-- TrussPart
trussPart.Style: Enum.TrussStyle

-- WedgePart, CornerWedgePart, CylinderPart, BallPart
-- Similar to BasePart with specific shapes
```

### Constraints
```lua
-- HingeConstraint
hingeConstraint.ActuatorType: Enum.ActuatorType
hingeConstraint.MotorMaxTorque: number
hingeConstraint.MotorMaxAcceleration: number
hingeConstraint.AngularSpeed: number
hingeConstraint.TargetAngle: number
hingeConstraint.LimitsEnabled: boolean
hingeConstraint.LowerAngle: number
hingeConstraint.UpperAngle: number
hingeConstraint.ServoMaxTorque: number

-- PrismaticConstraint
prismaticConstraint.ActuatorType: Enum.ActuatorType
prismaticConstraint.MotorMaxForce: number
prismaticConstraint.MotorMaxAcceleration: number
prismaticConstraint.Velocity: number
prismaticConstraint.TargetPosition: number
prismaticConstraint.LimitsEnabled: boolean
prismaticConstraint.LowerLimit: number
prismaticConstraint.UpperLimit: number

-- SpringConstraint
springConstraint.Stiffness: number
springConstraint.Damping: number
springConstraint.FreeLength: number
springConstraint.MinLength: number
springConstraint.MaxLength: number

-- RopeConstraint
ropeConstraint.Length: number
ropeConstraint.LimitsEnabled: boolean
ropeConstraint.Thickness: number
ropeConstraint.Color: Color3
ropeConstraint.Visible: boolean

-- AlignPosition, AlignOrientation, Torque, Force, VectorForce, LineForce
```

## Lighting & Effects

### Lighting
```lua
lighting.Ambient: Color3
lighting.OutdoorAmbient: Color3
lighting.Brightness: number
lighting.ColorShift_Top: Color3
lighting.ColorShift_Bottom: Color3
lighting.EnvironmentDiffuseScale: number
lighting.EnvironmentSpecularScale: number
lighting.ClockTime: number
lighting.GeographicLatitude: number
lighting.TimeOfDay: string
lighting.FogStart: number
lighting.FogEnd: number
lighting.FogColor: Color3
lighting.ExposureCompensation: number
lighting.ShadowSoftness: number
lighting.Technology: Enum.Technology
lighting.GlobalShadows: boolean
lighting.EnvironmentSpecularScale: number
```

### Atmosphere
```lua
atmosphere.Density: number
atmosphere.Offset: number
atmosphere.Color: Color3
atmosphere.Decay: Color3
atmosphere.Glare: number
atmosphere.Haze: number
```

### Sky
```lua
sky.SkyboxBk: string
sky.SkyboxDn: string
sky.SkyboxFt: string
sky.SkyboxLf: string
sky.SkyboxRt: string
sky.SkyboxUp: string
sky.SunTextureId: string
sky.MoonTextureId: string
sky.SunAngularSize: number
sky.MoonAngularSize: number
sky.CelestialBodiesShown: boolean
sky.MoonTextureId: string
```

### PostEffect Instances
```lua
-- BloomEffect
bloom.Intensity: number
bloom.Size: number
bloom.Threshold: number

-- BlurEffect
blur.Size: number

-- ColorCorrectionEffect
colorCorrection.Brightness: number
colorCorrection.Contrast: number
colorCorrection.Saturation: number
colorCorrection.TintColor: Color3

-- SunRaysEffect
sunRays.Intensity: number
sunRays.Spread: number

-- DepthOfFieldEffect
depthOfField.FocusDistance: number
depthOfField.InFocusRadius: number
depthOfField.NearIntensity: number
depthOfField.FarIntensity: number
```

## Networking

### RemoteEvent
```lua
remoteEvent:FireServer(...)
remoteEvent:FireClient(player: Player, ...)
remoteEvent:FireAllClients(...)
remoteEvent:FireAllClientsExcept(excludePlayer: Player, ...)
remoteEvent.OnServerEvent: RBXScriptSignal(player: Player, ...)
remoteEvent.OnClientEvent: RBXScriptSignal(...)
```

### RemoteFunction
```lua
remoteFunction:InvokeServer(...): ...
remoteFunction:InvokeClient(player: Player, ...): ...
remoteFunction.OnServerInvoke = function(player: Player, ...): ...
remoteFunction.OnClientInvoke = function(...): ...
```

### BindableEvent / BindableFunction
```lua
bindableEvent:Fire(...)
bindableEvent.Event: RBXScriptSignal(...)

bindableFunction:Invoke(...): ...
bindableFunction.OnInvoke = function(...): ...
```

## Data Storage

### DataStoreService
```lua
dataStoreService:GetDataStore(name: string, scope?: string): GlobalDataStore
dataStoreService:GetOrderedDataStore(name: string, scope?: string): OrderedDataStore
dataStoreService:GetGlobalDataStore(): GlobalDataStore
dataStoreService:GetDataStore(name: string, scope?: string): GlobalDataStore
dataStoreService:ListDataStoresAsync(): DataStorePages
dataStoreService:ListDataStoresAsync(prefix: string, pageSize?: number): DataStorePages
```

### GlobalDataStore
```lua
dataStore:GetAsync(key: string): any
dataStore:GetAsync(key: string, options: DataStoreGetOptions): any
dataStore:SetAsync(key: string, value: any)
dataStore:SetAsync(key: string, value: any, options: DataStoreSetOptions)
dataStore:UpdateAsync(key: string, transformFunction: (oldValue: any) -> any): any
dataStore:UpdateAsync(key: string, transformFunction: (oldValue: any) -> any, options: DataStoreUpdateOptions): any
dataStore:RemoveAsync(key: string)
dataStore:RemoveAsync(key: string, options: DataStoreRemoveOptions)
dataStore:IncrementAsync(key: string, delta: number): number
dataStore:IncrementAsync(key: string, delta: number, options: DataStoreIncrementOptions): number
dataStore:GetVersionAsync(key: string, versionId: string): DataStoreVersionPages
dataStore:ListVersionsAsync(key: string, pageSize?: number): DataStoreVersionPages
dataStore:OnUpdate(key: string, callback: (value: any, version: string) -> ()): RBXScriptConnection
```

### OrderedDataStore
```lua
orderedDataStore:GetSortedAsync(ascending: boolean, pageSize?: number, minValue?: number, maxValue?: number): DataStorePages
orderedDataStore:SetAsync(key: string, value: number)
orderedDataStore:IncrementAsync(key: string, delta: number): number
```

## Animation

### Animation
```lua
animation.AnimationId: string
animation:GetMarkerReachedSignal(name: string): RBXScriptSignal
animation:GetTimeOfKeyframe(keyframeName: string): number
animation:GetKeyframeNames(): {string}
```

### Animator
```lua
animator:LoadAnimation(animation: Animation): AnimationTrack
animator:GetPlayingAnimationTracks(): {AnimationTrack}
animator.AnimationPlayed: RBXScriptSignal
```

### AnimationTrack
```lua
track.Length: number
track.Speed: number
track.Weight: number
track.Priority: Enum.AnimationPriority
track.Looped: boolean
track.IsPlaying: boolean
track.TimePosition: number
track:Play(fadeTime?: number, weight?: number, speed?: number)
track:Stop(fadeTime?: number)
track:AdjustSpeed(speed: number)
track:AdjustWeight(weight: number, fadeTime?: number)
track:GetTimeOfKeyframe(keyframeName: string): number
track:GetKeyframeNames(): {string}
track.KeyframeReached: RBXScriptSignal
track.Stopped: RBXScriptSignal
track.DidLoop: RBXScriptSignal
```

## Sound

### Sound
```lua
sound.SoundId: string
sound.Volume: number
sound.Pitch: number
sound.Looped: boolean
sound.Playing: boolean
sound.TimePosition: number
sound.TimeLength: number
sound.RollOffMode: Enum.RollOffMode
sound.RollOffMinDistance: number
sound.RollOffMaxDistance: number
sound.EmitterSize: number
sound.PlaybackRegion: NumberRange
sound.PlayOnRemove: boolean
sound:Play()
sound:Pause()
sound:Stop()
sound:Resume()
sound.Ended: RBXScriptSignal
sound.Loaded: RBXScriptSignal
sound.Paused: RBXScriptSignal
sound.Resumed: RBXScriptSignal
```

### SoundGroup
```lua
soundGroup.Volume: number
soundGroup:AddSound(sound: Sound)
soundGroup:RemoveSound(sound: Sound)
```

## Particle Effects

### ParticleEmitter
```lua
particleEmitter.Texture: string
particleEmitter.Color: ColorSequence
particleEmitter.Size: NumberSequence
particleEmitter.Transparency: NumberSequence
particleEmitter.Lifetime: NumberRange
particleEmitter.Rate: number
particleEmitter.SpreadAngle: Vector2
particleEmitter.Speed: NumberRange
particleEmitter.VelocitySpread: number
particleEmitter.Rotation: NumberRange
particleEmitter.RotSpeed: NumberRange
particleEmitter.Acceleration: Vector3
particleEmitter.Drag: number
particleEmitter.EmissionDirection: Enum.NormalId
particleEmitter.Enabled: boolean
particleEmitter.LightEmission: number
particleEmitter.LightInfluence: number
particleEmitter.Orientation: Enum.ParticleOrientation
particleEmitter.Squash: NumberSequence
particleEmitter.ZOffset: number
particleEmitter:Emit(count: number)
particleEmitter:Clear()
```

### Trail
```lua
trail.Attachment0: Attachment
trail.Attachment1: Attachment
trail.Color: ColorSequence
trail.Transparency: NumberSequence
trail.Lifetime: number
trail.MinLength: number
trail.MaxLength: number
trail.FaceCamera: boolean
trail.LightEmission: number
trail.LightInfluence: number
trail.Enabled: boolean
trail.Texture: string
trail.TextureLength: number
trail.TextureMode: Enum.TextureMode
```

## Scripting

### Script / LocalScript / ModuleScript
```lua
script.Source: string (read-only in runtime)
script.Enabled: boolean (Script/LocalScript)
script.Disabled: boolean (deprecated, use Enabled)
script.RunContext: Enum.RunContext (Script)

-- ModuleScript
local module = require(moduleScript) -- returns the table returned by the module
```

## Utility Instances

### Folder / Model / Configuration
```lua
-- Simple containers for organization
folder:GetChildren()
model.PrimaryPart: BasePart?
model:SetPrimaryPartCFrame(cframe: CFrame)
model:MoveTo(position: Vector3)
model:TranslateBy(delta: Vector3)
model:GetBoundingBox(): (CFrame, Vector3)
model:GetExtentsSize(): Vector3
```

### Tool / HopperBin
```lua
tool.RequiresHandle: boolean
tool.CanBeDropped: boolean
tool.ToolTip: string
tool.TextureId: string
tool.Grip: CFrame
tool.GripForward: Vector3
tool.GripRight: Vector3
tool.GripUp: Vector3
tool.Handle: BasePart?
tool:Equip()
tool:Unequip()
tool.Activated: RBXScriptSignal
tool.Deactivated: RBXScriptSignal
tool.Equipped: RBXScriptSignal
tool.Unequipped: RBXScriptSignal
```

### Camera
```lua
camera.CFrame: CFrame
camera.Focus: CFrame
camera.FieldOfView: number
camera.CameraType: Enum.CameraType
camera.CameraSubject: Instance?
camera.HeadLocked: boolean
camera.HeadScale: number
camera.MaxAxisFieldOfView: number
camera.MinAxisFieldOfView: number
camera.DiagonalFieldOfView: number
camera:GetRenderCFrame(): CFrame
camera:ViewportPointToRay(x: number, y: number, depth?: number): Ray
camera:ScreenPointToRay(x: number, y: number, depth?: number): Ray
camera:WorldToViewportPoint(worldPoint: Vector3): (Vector2, boolean)
camera:WorldToScreenPoint(worldPoint: Vector3): (Vector2, boolean)
camera:GetPartsObscuringTarget(castPoints: {Vector3}, ignoreList?: {Instance}): {BasePart}
camera.FieldOfViewChanged: RBXScriptSignal
camera.CameraSubjectChanged: RBXScriptSignal
camera.CameraTypeChanged: RBXScriptSignal
camera.InterpolationFinished: RBXScriptSignal
```