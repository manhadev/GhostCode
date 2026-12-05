# Roblox Services Reference

## Overview
Services are global singleton objects that provide core functionality. Access them via `game:GetService("ServiceName")` or `game.ServiceName`.

## Core Services

### RunService
```lua
local RunService = game:GetService("RunService")

-- Events (fire every frame)
RunService.Heartbeat: RBXScriptSignal(deltaTime: number)    -- After physics simulation
RunService.RenderStepped: RBXScriptSignal(deltaTime: number) -- Before rendering (client only)
RunService.Stepped: RBXScriptSignal(deltaTime: number)       -- Before physics simulation

-- State
RunService:IsClient(): boolean
RunService:IsServer(): boolean
RunService:IsRunning(): boolean
RunService:IsEdit(): boolean
RunService:IsStudio(): boolean

-- Time
RunService:GetHeat(): number

-- Client-only
RunService:SetRenderProperty(instance: Instance, property: string, value: any)
RunService:GetRenderProperty(instance: Instance, property: string): any
RunService:IsRenderPropertySupported(instance: Instance, property: string): boolean

-- Server-only
RunService:RunScript(script: string)
RunService:ExecuteScript(script: string)
```

### UserInputService
```lua
local UserInputService = game:GetService("UserInputService")

-- Input State
UserInputService:GetGamepadState(gamepadNum: Enum.UserInputType): {InputObject}
UserInputService:GetKeysPressed(): {InputObject}
UserInputService:GetMouseLocation(): Vector2
UserInputService:GetMouseDelta(): Vector2
UserInputService:GetTouchEvents(): {InputObject}
UserInputService:GetPlatform(): Enum.Platform

-- Input Properties
UserInputService.MouseEnabled: boolean
UserInputService.KeyboardEnabled: boolean
UserInputService.GamepadEnabled: boolean
UserInputService.TouchEnabled: boolean
UserInputService.AccelerometerEnabled: boolean
UserInputService.GyroscopeEnabled: boolean
UserInputService.MouseBehavior: Enum.MouseBehavior
UserInputService.MouseIconEnabled: boolean
UserInputService.MouseDeltaSensitivity: number
UserInputService.TouchEnabled: boolean

-- Events
UserInputService.InputBegan: RBXScriptSignal(input: InputObject, gameProcessedEvent: boolean)
UserInputService.InputChanged: RBXScriptSignal(input: InputObject, gameProcessedEvent: boolean)
UserInputService.InputEnded: RBXScriptSignal(input: InputObject, gameProcessedEvent: boolean)
UserInputService.JumpRequest: RBXScriptSignal
UserInputService.TextBoxFocused: RBXScriptSignal(textbox: TextBox)
UserInputService.TextBoxFocusReleased: RBXScriptSignal(textbox: TextBox)
UserInputService.InputMethodChanged: RBXScriptSignal(lastInputType: Enum.UserInputType)
UserInputService.LastInputTypeChanged: RBXScriptSignal(lastInputType: Enum.UserInputType)
UserInputService.WindowFocused: RBXScriptSignal
UserInputService.WindowFocusReleased: RBXScriptSignal

-- Methods
UserInputService:IsKeyDown(keyCode: Enum.KeyCode): boolean
UserInputService:IsMouseButtonPressed(mouseButton: Enum.UserInputType): boolean
UserInputService:IsGamepadButtonDown(gamepadNum: Enum.UserInputType, button: Enum.KeyCode): boolean
UserInputService:GetNavigationGamepads(): {Enum.UserInputType}
UserInputService:SetNavigationGamepad(gamepadNum: Enum.UserInputType, enabled: boolean)
UserInputService:OverrideMouseIconBehavior(behavior: Enum.OverrideMouseIconBehavior)
UserInputService:GetStringForKeyCode(keyCode: Enum.KeyCode): string
UserInputService:GetImageForKeyCode(keyCode: Enum.KeyCode): string
```

### ContextActionService
```lua
local ContextActionService = game:GetService("ContextActionService")

-- Binding Actions
ContextActionService:BindAction(
    actionName: string,
    callback: (actionName: string, inputState: Enum.UserInputState, inputObject: InputObject) -> Enum.ContextActionResult,
    createTouchButton: boolean,
    ... -- keyCodes/UserInputTypes
)

ContextActionService:BindActionAtPriority(
    actionName: string,
    callback: function,
    createTouchButton: boolean,
    priorityLevel: number,
    ...
)

ContextActionService:UnbindAction(actionName: string)
ContextActionService:GetAllBoundActionInfo(): {{Name: string, ...}}

-- Touch Buttons
ContextActionService:GetButton(actionName: string): ImageButton?
ContextActionService:IsBoundAction(actionName: string): boolean

-- Events
ContextActionService.LocalToolEquipped: RBXScriptSignal
ContextActionService.LocalToolUnequipped: RBXScriptSignal
```

### TweenService
```lua
local TweenService = game:GetService("TweenService")

-- Create Tween
TweenService:Create(
    instance: Instance,
    tweenInfo: TweenInfo,
    propertyTable: {[string]: any}
): Tween

-- TweenInfo
TweenInfo.new(
    time: number,
    easingStyle: Enum.EasingStyle,
    easingDirection: Enum.EasingDirection,
    repeatCount: number,
    reverses: boolean,
    delayTime: number
)

-- Tween
tween:Play()
tween:Pause()
tween:Cancel()
tween.Completed: RBXScriptSignal(playbackState: Enum.PlaybackState)
tween.PlaybackState: Enum.PlaybackState
tween.TweenInfo: TweenInfo
```

### Debris
```lua
local Debris = game:GetService("Debris")

Debris:AddItem(instance: Instance, lifetime: number)
```

### CollectionService
```lua
local CollectionService = game:GetService("CollectionService")

CollectionService:AddTag(instance: Instance, tag: string)
CollectionService:RemoveTag(instance: Instance, tag: string)
CollectionService:HasTag(instance: Instance, tag: string): boolean
CollectionService:GetTags(instance: Instance): {string}
CollectionService:GetTagged(tag: string): {Instance}
CollectionService:GetInstanceAddedSignal(tag: string): RBXScriptSignal
CollectionService:GetInstanceRemovedSignal(tag: string): RBXScriptSignal
```

## Data & Persistence

### DataStoreService
```lua
local DataStoreService = game:GetService("DataStoreService")

DataStoreService:GetDataStore(name: string, scope?: string): GlobalDataStore
DataStoreService:GetOrderedDataStore(name: string, scope?: string): OrderedDataStore
DataStoreService:ListDataStoresAsync(prefix?: string, pageSize?: number): DataStorePages
```

### HttpService
```lua
local HttpService = game:GetService("HttpService")

HttpService:GetAsync(url: string, nocache?: boolean, headers?: {[string]: string}): string
HttpService:PostAsync(url: string, data: string, contentType?: Enum.HttpContentType, headers?: {[string]: string}): string
HttpService:RequestAsync(request: HttpRequest): HttpResponse
HttpService:JSONEncode(data: any): string
HttpService:JSONDecode(json: string): any
HttpService:UrlEncode(str: string): string
HttpService:GenerateGUID(wrapInBrackets?: boolean): string

-- HttpRequest
{
    Url = "https://api.example.com",
    Method = "GET" | "POST" | "PUT" | "PATCH" | "DELETE",
    Headers = {["Content-Type"] = "application/json"},
    Body = "{\"key\": \"value\"}"
}
```

### MessagingService
```lua
local MessagingService = game:GetService("MessagingService")

MessagingService:PublishAsync(topic: string, message: any)
MessagingService:SubscribeAsync(topic: string, callback: (message: MessagingServiceMessage) -> ()): RBXScriptConnection

-- MessagingServiceMessage
{
    Data = any,
    Sent = number, -- Unix timestamp
    Topic = string
}
```

## Physics & Simulation

### PhysicsService
```lua
local PhysicsService = game:GetService("PhysicsService")

PhysicsService:CreateCollisionGroup(name: string)
PhysicsService:RemoveCollisionGroup(name: string)
PhysicsService:RenameCollisionGroup(oldName: string, newName: string)
PhysicsService:CollisionGroupSetCollidable(group1: string, group2: string, collidable: boolean)
PhysicsService:CollisionGroupGetCollidable(group1: string, group2: string): boolean
PhysicsService:GetCollisionGroups(): {string}
PhysicsService:GetCollisionGroupId(name: string): number
PhysicsService:GetCollisionGroupName(id: number): string
PhysicsService:RegisterCollisionGroup(name: string): number
PhysicsService:UnregisterCollisionGroup(name: string)
```

### PathfindingService
```lua
local PathfindingService = game:GetService("PathfindingService")

PathfindingService:CreatePath(params?: PathfindingParameters): Path
PathfindingService:FindPathAsync(start: Vector3, finish: Vector3, params?: PathfindingParameters): Path

-- Path
path.Status: Enum.PathStatus
path:GetWaypoints(): {PathWaypoint}
path:Run(agent: Instance)
path:Stop()
path.Blocked: RBXScriptSignal(waypointIndex: number)
path.Unblocked: RBXScriptSignal(waypointIndex: number)

-- PathWaypoint
{
    Position = Vector3,
    Action = Enum.PathWaypointAction
}
```

## UI & Input

### GuiService
```lua
local GuiService = game:GetService("GuiService")

GuiService:GetGuiInset(): (Vector2, Vector2) -- (topLeft, bottomRight)
GuiService:GetErrorMessage(): string
GuiService:SetErrorMessage(message: string)
GuiService:ClearError()
GuiService:Select(instance: Instance)
GuiService.SelectedObject: Instance?
GuiService.SelectedCoreObject: Instance?
GuiService.GuiNavigationEnabled: boolean
GuiService.AutoSelectGuiEnabled: boolean
GuiService.TouchControlsEnabled: boolean
GuiService.MenuIsOpen: boolean
GuiService:OpenBrowserWindow(url: string)
GuiService:OpenNativeOverlay(overlay: Enum.NativeOverlay)
GuiService.CloseNativeOverlay: RBXScriptSignal
GuiService.BrowserWindowClosed: RBXScriptSignal
```

### StarterGui
```lua
local StarterGui = game:GetService("StarterGui")

StarterGui:SetCore(name: string, value: any)
StarterGui:GetCore(name: string): any
StarterGui:RegisterSetCore(name: string, callback: function)
StarterGui:SetCoreGuiEnabled(enum: Enum.CoreGuiType, enabled: boolean)
StarterGui:GetCoreGuiEnabled(enum: Enum.CoreGuiType): boolean

-- CoreGui Types
Enum.CoreGuiType:
- PlayerList
- Health
- Backpack
- Chat
- EmotesMenu
- All
```

### TextService
```lua
local TextService = game:GetService("TextService")

TextService:GetTextSize(text: string, fontSize: number, font: Enum.Font, frameSize: Vector2): Vector2
TextService:GetTextBoundsAsync(params: GetTextBoundsParams): Vector2
TextService:FilterStringAsync(text: string, fromUserId: number, toUserId?: number): string
TextService:FilterStringForBroadcastAsync(text: string, fromUserId: number): string
TextService:GetGamepadTextInputLimit(): number
```

## Social & Multiplayer

### Players
```lua
local Players = game:GetService("Players")

Players:GetPlayers(): {Player}
Players:GetPlayerByUserId(userId: number): Player?
Players:GetPlayerFromCharacter(character: Model): Player?
Players:CreateHumanoidModelFromDescription(description: HumanoidDescription, rigType: Enum.HumanoidRigType): Model
Players:Respawn(player: Player)
Players.LocalPlayer: Player (client only)
Players.MaxPlayers: number
Players.PreferredPlayers: number
Players.RespawnTime: number
Players.CharacterAutoLoads: boolean

Players.PlayerAdded: RBXScriptSignal(player: Player)
Players.PlayerRemoving: RBXScriptSignal(player: Player)
Players.PlayerConnecting: RBXScriptSignal(player: Player)
Players.UserSubscriptionStatusChanged: RBXScriptSignal(player: Player, status: Enum.SubscriptionStatus)
```

### Teams
```lua
local Teams = game:GetService("Teams")

Teams:GetTeams(): {Team}
Teams:CreateTeam(name: string): Team
Teams:FindTeam(name: string): Team?

-- Team
team.Name: string
team.TeamColor: BrickColor
team.AutoAssignable: boolean
team.AutoColorCharacters: boolean
team.GetPlayers(): {Player}
team.TeamColor: BrickColor
team.AddPlayer(player: Player)
team.RemovePlayer(player: Player)
team.PlayerAdded: RBXScriptSignal(player: Player)
team.PlayerRemoved: RBXScriptSignal(player: Player)
```

### Chat
```lua
local Chat = game:GetService("Chat")

Chat:Chat(partOrCharacter: Instance, message: string, color?: Enum.ChatColor)
Chat:FilterStringAsync(text: string, fromSpeaker: string, toSpeaker?: string): string
Chat:FilterStringForBroadcastAsync(text: string, fromSpeaker: string): string
Chat:GetChannelList(): {string}
Chat:GetChannel(channelName: string): Channel
Chat:RegisterChatCallback(chatCallbackType: Enum.ChatCallbackType, callback: function)
Chat.Chatted: RBXScriptSignal(message: string, speaker: string, channel: string)
```

### VoiceChatService
```lua
local VoiceChatService = game:GetService("VoiceChatService")

VoiceChatService:IsVoiceEnabledForUserIdAsync(userId: number): boolean
VoiceChatService:GetVoiceSessionId(): string
VoiceChatService:JoinChannel(channelName: string)
VoiceChatService:LeaveChannel(channelName: string)
VoiceChatService:SetMicMuted(muted: boolean)
VoiceChatService:GetMicMuted(): boolean
```

## Game Systems

### Lighting
```lua
local Lighting = game:GetService("Lighting")

-- See Lighting properties in roblox_instances.md
Lighting:GetMinutesAfterMidnight(): number
Lighting:SetMinutesAfterMidnight(minutes: number)
Lighting:GetSunDirection(): Vector3
Lighting.TimeOfDay: string
Lighting.ClockTime: number
Lighting.GeographicLatitude: number
```

### SoundService
```lua
local SoundService = game:GetService("SoundService")

SoundService.Volume: number
SoundService.RespectFilteringEnabled: boolean
SoundService.DistanceFactor: number
SoundService.DopplerScale: number
SoundService.RolloffScale: number
SoundService.AmbientReverb: Enum.ReverbType
SoundService:SetListener(listener: Enum.ListenerType, instance?: Instance)
SoundService:GetListener(): (Enum.ListenerType, Instance?)
```

### LocalizationService
```lua
local LocalizationService = game:GetService("LocalizationService")

LocalizationService:GetTranslatorForLocaleAsync(locale: string): Translator
LocalizationService:GetTranslatorForPlayerAsync(player: Player): Translator
LocalizationService.RobloxLocaleId: string
LocalizationService.SystemLocaleId: string

-- Translator
translator:FormatByKey(key: string, params?: {[string]: any}): string
translator:Translate(text: string): string
```

### MarketplaceService
```lua
local MarketplaceService = game:GetService("MarketplaceService")

MarketplaceService:GetProductInfo(assetId: number, infoType?: Enum.InfoType): Dictionary
MarketplaceService:PlayerOwnsAsset(player: Player, assetId: number): boolean
MarketplaceService:PlayerOwnsAssetAsync(player: Player, assetId: number): boolean
MarketplaceService:UserOwnsGamePassAsync(userId: number, gamePassId: number): boolean
MarketplaceService:PromptPurchase(player: Player, assetId: number, equipIfPurchased?: boolean)
MarketplaceService:PromptGamePassPurchase(player: Player, gamePassId: number)
MarketplaceService:PromptProductPurchase(player: Player, productId: number, equipIfPurchased?: boolean)
MarketplaceService:PromptSubscriptionPurchase(player: Player, subscriptionId: number)
MarketplaceService:PerformPurchase(player: Player, productId: number, expectedPrice: number, currencyType: Enum.CurrencyType): boolean
MarketplaceService.PromptPurchaseFinished: RBXScriptSignal(player: Player, assetId: number, isPurchased: boolean)
MarketplaceService.PromptGamePassPurchaseFinished: RBXScriptSignal(player: Player, gamePassId: number, wasPurchased: boolean)
MarketplaceService.PromptProductPurchaseFinished: RBXScriptSignal(player: Player, productId: number, isPurchased: boolean)
```

### BadgeService
```lua
local BadgeService = game:GetService("BadgeService")

BadgeService:AwardBadge(userId: number, badgeId: number)
BadgeService:UserHasBadgeAsync(userId: number, badgeId: number): boolean
BadgeService:GetBadgeInfoAsync(badgeId: number): Dictionary
```

## Analytics & Telemetry

### AnalyticsService
```lua
local AnalyticsService = game:GetService("AnalyticsService")

AnalyticsService:ReportCounter(name: string, value: number, dimensions?: {[string]: string})
AnalyticsService:ReportCounterIncrement(name: string, dimensions?: {[string]: string})
AnalyticsService:ReportStats(name: string, stats: {[string]: number}, dimensions?: {[string]: string})
AnalyticsService:SetRBXEventStream(enabled: boolean)
AnalyticsService:FireEvent(eventName: string, parameters?: {[string]: any})
```

### GameAnalyticsService
```lua
local GameAnalyticsService = game:GetService("GameAnalyticsService")

-- Custom events for game analytics
GameAnalyticsService:LogEvent(eventName: string, parameters?: {[string]: any})
```

## Developer Tools

### ScriptDebugger
```lua
local ScriptDebugger = game:GetService("ScriptDebugger")

ScriptDebugger:SetBreakpoint(script: Instance, line: number, condition?: string)
ScriptDebugger:RemoveBreakpoint(script: Instance, line: number)
ScriptDebugger:GetBreakpoints(): {Breakpoint}
ScriptDebugger:IsPaused(): boolean
ScriptDebugger:Pause()
ScriptDebugger:Resume()
ScriptDebugger:StepInto()
ScriptDebugger:StepOver()
ScriptDebugger:StepOut()
ScriptDebugger:AddWatch(expression: string)
ScriptDebugger:RemoveWatch(expression: string)
ScriptDebugger:GetWatches(): {Watch}
```

### TestService
```lua
local TestService = game:GetService("TestService")

TestService:Run()
TestService:Stop()
TestService:GetRunState(): Enum.TestServiceRunState
TestService:HasErrors(): boolean
TestService:GetErrors(): {string}
TestService:GetWarnings(): {string}
TestService:Screenshot(filename: string)
TestService:GetScreenshot(): string
```

### Plugin
```lua
local Plugin = game:GetService("Plugin")

Plugin:CreateToolbar(name: string): PluginToolbar
Plugin:CreatePluginMenu(id: string, name: string): PluginMenu
Plugin:CreatePluginAction(id: string, name: string, description: string, icon: string): PluginAction
Plugin:GetMouse(): PluginMouse
Plugin:GetPluginMouse(): PluginMouse
Plugin:Activate(activate: boolean)
Plugin:Deactivate()
Plugin:SaveSelectedInstances(): string
Plugin:LoadSelectedInstances(data: string)
Plugin:GetSetting(key: string): any
Plugin:SetSetting(key: string, value: any)
Plugin:GetSettings(): {[string]: any}
```

## Utility Services

### InsertService
```lua
local InsertService = game:GetService("InsertService")

InsertService:LoadAsset(assetId: number): Instance
InsertService:LoadAssetVersion(assetId: number, versionId: number): Instance
InsertService:GetLatestAssetVersionAsync(assetId: number): number
InsertService:GetAssetVersionCountAsync(assetId: number): number
InsertService:CreateAssetAsync(assetType: Enum.AssetType, name: string, description: string): number
InsertService:SaveInstance(instance: Instance, assetType: Enum.AssetType, name: string, description: string): number
```

### AssetService
```lua
local AssetService = game:GetService("AssetService")

AssetService:GetAssetIdsForPackageAsync(packageId: number): {number}
AssetService:GetAssetVersionCountAsync(assetId: number): number
AssetService:GetLatestAssetVersionAsync(assetId: number): number
```

### ContentProvider
```lua
local ContentProvider = game:GetService("ContentProvider")

ContentProvider:PreloadAsync(assets: {Instance}, callback?: (assetId: string, status: Enum.AssetFetchStatus) -> ())
ContentProvider:GetAssetFetchStatus(assetId: string): Enum.AssetFetchStatus
ContentProvider.RequestQueueSize: number
ContentProvider.BaseUrl: string
```

### TeleportService
```lua
local TeleportService = game:GetService("TeleportService")

TeleportService:Teleport(placeId: number, player: Player, teleportData?: any, loadingGui?: Instance)
TeleportService:TeleportAsync(placeId: number, players: {Player}, teleportData?: any, loadingGui?: Instance)
TeleportService:TeleportToPrivateServer(placeId: number, reservedServerAccessCode: string, players: {Player}, teleportData?: any, loadingGui?: Instance)
TeleportService:TeleportToSpawnByName(placeId: number, spawnName: string, player: Player, teleportData?: any, loadingGui?: Instance)
TeleportService:ReserveServer(placeId: number): string
TeleportService:GetLocalPlayerTeleportData(): any
TeleportService:GetArrivingTeleportGui(): Instance
TeleportService.TeleportInitFailed: RBXScriptSignal(player: Player, result: Enum.TeleportResult, errorMessage: string)
TeleportService.TeleportFailed: RBXScriptSignal(player: Player, result: Enum.TeleportResult, errorMessage: string)
```

### LocalizationService
```lua
local LocalizationService = game:GetService("LocalizationService")

LocalizationService:GetTranslatorForLocaleAsync(locale: string): Translator
LocalizationService:GetTranslatorForPlayerAsync(player: Player): Translator
LocalizationService.RobloxLocaleId: string
LocalizationService.SystemLocaleId: string
```

### TextChatService
```lua
local TextChatService = game:GetService("TextChatService")

TextChatService:Chat(message: string, textSource: TextSource?, textChannel?: TextChannel?)
TextChatService:AddTagToMessage(messageId: string, tag: string)
TextChatService:RemoveTagFromMessage(messageId: string, tag: string)
TextChatService:GetTextChannel(channelName: string): TextChannel?
TextChatService:GetTextChannels(): {TextChannel}
TextChatService.TextChannels: Folder
TextChatService.OnIncomingMessage = function(message: TextChatMessage): TextChatMessageProperties?
```

## Services for Security/Exploit Detection (Client-Side Access)

### CoreGui
```lua
-- Not a service, but accessible
local CoreGui = game:GetService("CoreGui")
-- Protected, limited access from LocalScripts
```

### Stats
```lua
local Stats = game:GetService("Stats")

Stats:GetTotalMemoryUsageMb(): number
Stats:GetMemoryUsageMbForTag(tag: string): number
Stats:FindFirstChild(name: string): Instance?
-- Stats.ContactPoints, Stats.FrameTime, Stats.FPS, Stats.HeartbeatTime, etc.
```

### LogService
```lua
local LogService = game:GetService("LogService")

LogService:GetLogHistory(): {{message: string, messageType: Enum.MessageType, timestamp: number}}
LogService:ClearOutput()
LogService.MessageOut: RBXScriptSignal(message: string, messageType: Enum.MessageType)
```

### DebugSettings
```lua
local DebugSettings = game:GetService("DebugSettings")

DebugSettings:IsStudio(): boolean
DebugSettings:SetScriptProfilingEnabled(enabled: boolean)
DebugSettings:GetScriptProfilingEnabled(): boolean
```

## Service Access Patterns

### Safe Service Access
```lua
-- Always use GetService for services
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

-- Avoid: game.Players (may not exist if renamed)
-- Avoid: game:GetService("players") (case sensitive)
```

### Client vs Server Services
```lua
-- Client-only (LocalScript)
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local StarterGui = game:GetService("StarterGui")

-- Server-only (Script)
local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")

-- Both
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local PhysicsService = game:GetService("PhysicsService")
local PathfindingService = game:GetService("PathfindingService")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MessagingService = game:GetService("MessagingService")
local MarketplaceService = game:GetService("MarketplaceService")
local BadgeService = game:GetService("BadgeService")
local TeleportService = game:GetService("TeleportService")
local Chat = game:GetService("Chat")
local TextChatService = game:GetService("TextChatService")
local Teams = game:GetService("Teams")
local InsertService = game:GetService("InsertService")
local AssetService = game:GetService("AssetService")
local ContentProvider = game:GetService("ContentProvider")
local LocalizationService = game:GetService("LocalizationService")
```