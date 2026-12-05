# ChatSystem Skill Reference

## Overview
The ChatSystem skill manages chat functionality including message processing, commands, filtering, channels, and UI integration for both legacy Chat and new TextChatService.

## Architecture

```lua
local ChatSystem = {}
ChatSystem.__index = ChatSystem

function ChatSystem.new(config: ChatSystemConfig?)
    local self = setmetatable({}, ChatSystem)
    self.config = config or {}
    self.commands = {}
    self.channels = {}
    self.filters = {}
    self.logger = Logger.new("ChatSystem")
    return self
end
```

## Message Processing

```lua
function ChatSystem:registerCommand(name: string, callback: CommandCallback, params: CommandParams?)
    self.commands[name:lower()] = {
        callback = callback,
        params = params or {},
        description = params and params.description or "",
        permission = params and params.permission or "all",
        aliases = params and params.aliases or {}
    }
    
    -- Register aliases
    for _, alias in ipairs(params and params.aliases or {}) do
        self.commands[alias:lower()] = self.commands[name:lower()]
    end
end

function ChatSystem:processMessage(player: Player, message: string): ProcessResult
    -- Check for command
    if message:sub(1, 1) == (self.config.prefix or "!") then
        return self:handleCommand(player, message)
    end
    
    -- Apply filters
    for _, filter in ipairs(self.filters) do
        local filtered = filter(message, player)
        if filtered ~= message then
            message = filtered
        end
    end
    
    -- Send to channels
    self:broadcastToChannel("Global", player, message)
    
    return {success = true, message = message}
end

function ChatSystem:handleCommand(player: Player, message: string): ProcessResult
    local args = message:sub(2):split(" ")
    local cmdName = args[1]:lower()
    table.remove(args, 1)
    
    local command = self.commands[cmdName]
    if not command then
        return {success = false, error = "Unknown command: " .. cmdName}
    end
    
    -- Check permission
    if not self:checkPermission(player, command.permission) then
        return {success = false, error = "Insufficient permission"}
    end
    
    -- Parse arguments
    local parsedArgs = self:parseArgs(args, command.params)
    
    -- Execute
    local success, result = pcall(command.callback, player, parsedArgs)
    
    if success then
        return {success = true, result = result}
    else
        self.logger:error("Command error: " .. result)
        return {success = false, error = "Command execution failed"}
    end
end

function ChatSystem:checkPermission(player: Player, permission: string): boolean
    if permission == "all" then return true end
    if permission == "admin" then
        return player:GetRankInGroup(self.config.adminGroup or 0) >= 100
    end
    if permission == "mod" then
        return player:GetRankInGroup(self.config.modGroup or 0) >= 50
    end
    return false
end

function ChatSystem:parseArgs(args: {string}, params: {[string]: CommandParam}): {string: any}
    local result = {}
    local paramIndex = 1
    
    for name, param in pairs(params) do
        if paramIndex <= #args then
            local value = args[paramIndex]
            
            if param.type == "number" then
                result[name] = tonumber(value)
            elseif param.type == "player" then
                result[name] = self:findPlayer(value)
            elseif param.type == "string" then
                result[name] = value
            elseif param.type == "boolean" then
                result[name] = value == "true" or value == "yes" or value == "1"
            else
                result[name] = value
            end
            
            paramIndex += 1
        elseif param.required then
            error("Missing required argument: " .. name)
        else
            result[name] = param.default
        end
    end
    
    return result
end

function ChatSystem:findPlayer(name: string): Player?
    name = name:lower()
    for _, player in ipairs(game:GetService("Players"):GetPlayers()) do
        if player.Name:lower():sub(1, #name) == name or player.DisplayName:lower():sub(1, #name) == name then
            return player
        end
    end
    return nil
end
```

## Channel Management

```lua
function ChatSystem:createChannel(name: string, config: ChannelConfig?): ChatChannel
    local channel = {
        name = name,
        members = {},
        history = {},
        maxHistory = config and config.maxHistory or 100,
        muted = {},
        config = config or {}
    }
    
    self.channels[name] = channel
    return channel
end

function ChatSystem:joinChannel(player: Player, channelName: string): boolean
    local channel = self.channels[channelName]
    if not channel then return false end
    
    if channel.config.private and not channel.members[player] then
        return false -- Invite only
    end
    
    channel.members[player] = true
    return true
end

function ChatSystem:leaveChannel(player: Player, channelName: string)
    local channel = self.channels[channelName]
    if channel then
        channel.members[player] = nil
    end
end

function ChatSystem:broadcastToChannel(channelName: string, sender: Player, message: string, metadata: {[string]: any}?)
    local channel = self.channels[channelName]
    if not channel then return end
    
    local chatMessage = {
        sender = sender,
        message = message,
        timestamp = tick(),
        metadata = metadata or {}
    }
    
    table.insert(channel.history, chatMessage)
    if #channel.history > channel.maxHistory then
        table.remove(channel.history, 1)
    end
    
    for player in pairs(channel.members) do
        self:sendToPlayer(player, chatMessage)
    end
end

function ChatSystem:sendToPlayer(player: Player, chatMessage: ChatMessage)
    -- Use TextChatService or legacy Chat
    if game:GetService("TextChatService").ChatVersion == Enum.ChatVersion.TextChatService then
        self:sendTextChatService(player, chatMessage)
    else
        self:sendLegacyChat(player, chatMessage)
    end
end

function ChatSystem:sendTextChatService(player: Player, chatMessage: ChatMessage)
    local textChatService = game:GetService("TextChatService")
    local channel = textChatService:FindFirstChild("TextChannels"):FindFirstChild("RBXGeneral")
    if channel then
        channel:SendAsync(chatMessage.message, chatMessage.sender)
    end
end

function ChatSystem:sendLegacyChat(player: Player, chatMessage: ChatMessage)
    game:GetService("Chat"):Chat(chatMessage.sender.Character or chatMessage.sender, chatMessage.message)
end
```

## Filters & Moderation

```lua
function ChatSystem:addFilter(filter: ChatFilter)
    table.insert(self.filters, filter)
end

function ChatSystem:removeFilter(filter: ChatFilter)
    for i, f in ipairs(self.filters) do
        if f == filter then
            table.remove(self.filters, i)
            break
        end
    end
end

ChatSystem.Filters = {}

ChatSystem.Filters.profanity = function(message: string, player: Player): string
    local badWords = {"badword1", "badword2"} -- Add your list
    local filtered = message
    for _, word in ipairs(badWords) do
        filtered = filtered:gsub(word, string.rep("*", #word))
    end
    return filtered
end

ChatSystem.Filters.spam = function(message: string, player: Player): string
    -- Track message frequency per player
    -- Return modified message or flag
    return message
end

ChatSystem.Filters.length = function(message: string, player: Player): string
    local maxLen = 200
    if #message > maxLen then
        return message:sub(1, maxLen) .. "..."
    end
    return message
end

ChatSystem.Filters.caps = function(message: string, player: Player): string
    local capsRatio = 0
    for c in message:gmatch("%u") do capsRatio += 1 end
    if capsRatio / #message > 0.7 and #message > 10 then
        return message:lower()
    end
    return message
end
```

## Rich Text & Formatting

```lua
function ChatSystem:formatMessage(chatMessage: ChatMessage): string
    local sender = chatMessage.sender
    local message = chatMessage.message
    
    -- Name with rank color
    local rankColor = self:getRankColor(sender)
    local formattedName = string.format('<font color="rgb(%d,%d,%d)">%s</font>', rankColor.R*255, rankColor.G*255, rankColor.B*255, sender.DisplayName)
    
    -- Timestamp
    local time = os.date("%H:%M", chatMessage.timestamp)
    
    return string.format('[%s] %s: %s', time, formattedName, message)
end

function ChatSystem:getRankColor(player: Player): Color3
    local rank = player:GetRankInGroup(self.config.adminGroup or 0)
    if rank >= 255 then return Color3.fromRGB(255, 0, 0) end
    if rank >= 100 then return Color3.fromRGB(255, 100, 100) end
    if rank >= 50 then return Color3.fromRGB(255, 200, 0) end
    return Color3.fromRGB(200, 200, 200)
end

function ChatSystem:createSystemMessage(message: string, color: Color3?): ChatMessage
    return {
        sender = {Name = "System", DisplayName = "System"},
        message = string.format('<font color="rgb(%d,%d,%d)">%s</font>', (color or Color3.fromRGB(0, 200, 255)).R*255, (color or Color3.fromRGB(0, 200, 255)).G*255, (color or Color3.fromRGB(0, 200, 255)).B*255, message),
        timestamp = tick(),
        system = true
    }
end
```

## Chat UI

```lua
function ChatSystem:createChatUI(): {ScreenGui, ChatUI}
    local UIBuilder = require(script.Parent.ui_builder)
    local builder = UIBuilder.new()
    
    local screenGui = builder:createComponent("ScreenGui", {
        Name = "ChatUI",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 50
    })
    
    local frame = builder:card({
        size = UDim2.new(0, 400, 0, 300),
        padding = 0
    }, {screenGui})
    
    frame.Position = UDim2.new(0, 10, 1, -310)
    
    -- Message list
    local listFrame = InstanceUtils.create("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, -80),
        BackgroundTransparency = 1,
        ScrollBarThickness = 6,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticCanvasSize.Y
    }, {frame})
    
    local listLayout = InstanceUtils.create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 4)
    }, {listFrame})
    
    -- Input
    local inputFrame = InstanceUtils.create("Frame", {
        Size = UDim2.new(1, 0, 0, 40),
        Position = UDim2.new(0, 0, 1, -40),
        BackgroundColor3 = builder.theme.colors.surface,
        BorderSizePixel = 0
    }, {frame})
    
    local input = builder:input({
        placeholder = "Type a message...",
        size = UDim2.new(1, -20, 1, -10),
        onChange = function(text, enterPressed)
            if enterPressed and text ~= "" then
                self:processMessage(game:GetService("Players").LocalPlayer, text)
                input.Text = ""
            end
        end
    }, {inputFrame})
    
    input.Position = UDim2.new(0, 10, 0, 5)
    
    local chatUI = {
        frame = frame,
        listFrame = listFrame,
        addMessage = function(chatMessage: ChatMessage)
            local formatted = self:formatMessage(chatMessage)
            local label = InstanceUtils.create("TextLabel", {
                Size = UDim2.new(1, -10, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                Text = formatted,
                TextSize = 14,
                TextColor3 = builder.theme.colors.text,
                Font = builder.theme.fonts.body,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextWrapped = true,
                RichText = true,
                BackgroundTransparency = 1,
                LayoutOrder = #listFrame:GetChildren()
            }, {listFrame})
            
            -- Auto-scroll
            listFrame.CanvasPosition = Vector2.new(0, listFrame.AbsoluteCanvasSize.Y)
        end
    }
    
    return screenGui, chatUI
end
```

## Configuration

```lua
type ChatSystemConfig = {
    prefix: string?,
    adminGroup: number?,
    modGroup: number?,
    maxMessageLength: number?
}

type CommandCallback = (player: Player, args: {[string]: any}) -> (boolean, any?)

type CommandParams = {
    description: string?,
    permission: "all" | "admin" | "mod" | "vip"?,
    aliases: {string}?
}

type CommandParam = {
    type: "string" | "number" | "player" | "boolean",
    required: boolean?,
    default: any?
}

type ProcessResult = {
    success: boolean,
    message: string?,
    result: any?,
    error: string?
}

type ChannelConfig = {
    private: boolean?,
    maxHistory: number?
}

type ChatChannel = {
    name: string,
    members: {[Player]: boolean},
    history: {ChatMessage},
    maxHistory: number,
    muted: {[Player]: boolean},
    config: ChannelConfig
}

type ChatMessage = {
    sender: Player,
    message: string,
    timestamp: number,
    metadata: {[string]: any}?,
    system: boolean?
}

type ChatFilter = (message: string, player: Player) -> string

type ChatUI = {
    frame: Frame,
    listFrame: ScrollingFrame,
    addMessage: (chatMessage: ChatMessage) -> ()
}
```

## Usage Example

```lua
local ChatSystem = require(path.to.ChatSystem)

local chat = ChatSystem.new({
    prefix = "!",
    adminGroup = 1234567,
    modGroup = 1234568
})

-- Add filters
chat:addFilter(ChatSystem.Filters.profanity)
chat:addFilter(ChatSystem.Filters.length)
chat:addFilter(ChatSystem.Filters.caps)

-- Register commands
chat:registerCommand("heal", function(player, args)
    local target = args.target or player
    local character = target.Character
    local humanoid = character and character:FindFirstChild("Humanoid")
    if humanoid then
        humanoid.Health = humanoid.MaxHealth
        return true, "Healed " .. target.DisplayName
    end
    return false, "Target not found"
end, {
    description = "Heal a player",
    permission = "admin",
    aliases = {"h"},
    params = {
        target = {type = "player", required = false}
    }
})

chat:registerCommand("tp", function(player, args)
    local target = args.target
    if target and target.Character and target.Character:FindFirstChild("HumanoidRootPart") then
        player.Character:MoveTo(target.Character.HumanoidRootPart.Position + Vector3.new(0, 5, 0))
        return true, "Teleported to " .. target.DisplayName
    end
    return false, "Target not found"
end, {
    description = "Teleport to player",
    permission = "mod",
    aliases = {"teleport"},
    params = {
        target = {type = "player", required = true}
    }
})

chat:registerCommand("give", function(player, args)
    player.leaderstats.Money.Value += args.amount
    return true, "Gave " .. args.amount .. " money"
end, {
    description = "Give money",
    permission = "admin",
    params = {
        amount = {type = "number", required = true}
    }
})

chat:registerCommand("time", function(player, args)
    game:GetService("Lighting").ClockTime = args.hour
    return true, "Set time to " .. args.hour
end, {
    description = "Set time of day",
    permission = "admin",
    params = {
        hour = {type = "number", required = true}
    }
})

-- Create channels
chat:createChannel("Global")
chat:createChannel("Team", {private = true})
chat:createChannel("Staff", {private = true, maxHistory = 50})

-- Process messages (hook into chat)
game:GetService("TextChatService").OnIncomingMessage = function(message: TextChatMessage)
    if message.TextSource then
        local player = game:GetService("Players"):GetPlayerByUserId(message.TextSource.UserId)
        if player then
            return chat:processMessage(player, message.Text)
        end
    end
    return nil
end

-- UI
local screenGui, chatUI = chat:createChatUI()
screenGui.Parent = game:GetService("CoreGui")
```