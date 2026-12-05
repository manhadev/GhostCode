# QuestSystem Skill Reference

## Overview
The QuestSystem skill provides a comprehensive quest/mission framework including objectives, rewards, progress tracking, and UI integration.

## Architecture

```lua
local QuestSystem = {}
QuestSystem.__index = QuestSystem

function QuestSystem.new(config: QuestSystemConfig?)
    local self = setmetatable({}, QuestSystem)
    self.config = config or {}
    self.quests = {} -- Quest definitions
    self.playerQuests = {} -- Player quest progress
    self.logger = Logger.new("QuestSystem")
    return self
end
```

## Quest Definitions

```lua
function QuestSystem:registerQuest(questId: string, definition: QuestDefinition)
    self.quests[questId] = definition
    self.logger:info("Registered quest: " .. questId)
end

function QuestSystem:getQuest(questId: string): QuestDefinition?
    return self.quests[questId]
end

function QuestSystem:getAllQuests(): {QuestDefinition}
    local list = {}
    for _, quest in pairs(self.quests) do
        table.insert(list, quest)
    end
    return list
end
```

## Quest Progress Management

```lua
function QuestSystem:startQuest(player: Player, questId: string): QuestResult
    local quest = self.quests[questId]
    if not quest then
        return {success = false, error = "Quest not found"}
    end
    
    local playerData = self.playerQuests[player]
    if not playerData then
        playerData = {active = {}, completed = {}, progress = {}}
        self.playerQuests[player] = playerData
    end
    
    -- Check prerequisites
    if quest.prerequisites then
        for _, prereq in ipairs(quest.prerequisites) do
            if not playerData.completed[prereq] then
                return {success = false, error = "Prerequisite not met: " .. prereq}
            end
        end
    end
    
    -- Check level requirement
    if quest.minLevel and self:getPlayerLevel(player) < quest.minLevel then
        return {success = false, error = "Level requirement not met"}
    end
    
    -- Initialize progress
    local progress = {}
    for _, objective in ipairs(quest.objectives) do
        progress[objective.id] = {
            current = 0,
            target = objective.target,
            completed = false
        }
    end
    
    playerData.active[questId] = {
        questId = questId,
        startedAt = tick(),
        progress = progress
    }
    
    -- Trigger start events
    for _, objective in ipairs(quest.objectives) do
        if objective.onStart then
            objective.onStart(player)
        end
    end
    
    self:onQuestStarted(player, quest)
    return {success = true, questId = questId}
end

function QuestSystem:updateProgress(player: Player, questId: string, objectiveId: string, amount: number?): ProgressResult
    local playerData = self.playerQuests[player]
    if not playerData then return {success = false} end
    
    local questData = playerData.active[questId]
    if not questData then return {success = false, error = "Quest not active"} end
    
    local quest = self.quests[questId]
    if not quest then return {success = false} end
    
    local objProgress = questData.progress[objectiveId]
    if not objProgress then return {success = false, error = "Objective not found"} end
    if objProgress.completed then return {success = true, alreadyCompleted = true} end
    
    amount = amount or 1
    objProgress.current = math.min(objProgress.current + amount, objProgress.target)
    
    if objProgress.current >= objProgress.target then
        objProgress.completed = true
        
        -- Check if all objectives complete
        local allComplete = true
        for _, prog in pairs(questData.progress) do
            if not prog.completed then
                allComplete = false
                break
            end
        end
        
        if allComplete then
            self:completeQuest(player, questId)
        end
    end
    
    self:onProgressUpdated(player, questId, objectiveId, objProgress)
    return {success = true, progress = objProgress}
end

function QuestSystem:completeQuest(player: Player, questId: string): QuestResult
    local playerData = self.playerQuests[player]
    if not playerData then return {success = false} end
    
    local questData = playerData.active[questId]
    if not questData then return {success = false} end
    
    local quest = self.quests[questId]
    if not quest then return {success = false} end
    
    -- Move to completed
    playerData.active[questId] = nil
    playerData.completed[questId] = {
        completedAt = tick(),
        timeTaken = tick() - questData.startedAt
    }
    
    -- Grant rewards
    if quest.rewards then
        self:grantRewards(player, quest.rewards)
    end
    
    self:onQuestCompleted(player, quest)
    return {success = true, rewards = quest.rewards}
end

function QuestSystem:grantRewards(player: Player, rewards: QuestRewards)
    -- Experience
    if rewards.experience then
        self:addExperience(player, rewards.experience)
    end
    
    -- Items
    if rewards.items then
        local InventorySystem = require(script.Parent.inventory_system)
        for itemId, quantity in pairs(rewards.items) do
            InventorySystem.addItem(player.Character, itemId, quantity)
        end
    end
    
    -- Currency
    if rewards.currency then
        for currency, amount in pairs(rewards.currency) do
            player.leaderstats[currency].Value += amount
        end
    end
    
    -- Custom reward callback
    if rewards.custom then
        rewards.custom(player)
    end
end

function QuestSystem:addExperience(player: Player, amount: number)
    -- Integrate with your leveling system
    local stats = player:FindFirstChild("leaderstats")
    if stats and stats:FindFirstChild("XP") then
        stats.XP.Value += amount
    end
end

function QuestSystem:getPlayerLevel(player: Player): number
    -- Implement based on your leveling system
    return 1
end
```

## Objective Types

```lua
QuestSystem.ObjectiveTypes = {}

-- Kill objective
QuestSystem.ObjectiveTypes.kill = {
    name = "Kill",
    validate = function(objective, eventData)
        return eventData.target and eventData.target.Name == objective.target
    end
}

-- Collect objective
QuestSystem.ObjectiveTypes.collect = {
    name = "Collect",
    validate = function(objective, eventData)
        return eventData.itemId == objective.itemId
    end
}

-- Reach location
QuestSystem.ObjectiveTypes.reach = {
    name = "Reach Location",
    validate = function(objective, eventData)
        local distance = (eventData.position - objective.position).Magnitude
        return distance <= (objective.radius or 10)
    end
}

-- Talk to NPC
QuestSystem.ObjectiveTypes.talk = {
    name = "Talk to NPC",
    validate = function(objective, eventData)
        return eventData.npcId == objective.npcId
    end
}

-- Craft item
QuestSystem.ObjectiveTypes.craft = {
    name = "Craft Item",
    validate = function(objective, eventData)
        return eventData.itemId == objective.itemId
    end
}

-- Custom objective
QuestSystem.ObjectiveTypes.custom = {
    name = "Custom",
    validate = function(objective, eventData)
        return objective.customCheck and objective.customCheck(eventData)
    end
}
```

## Event Handlers

```lua
function QuestSystem:onEnemyKilled(player: Player, enemy: Instance)
    local enemyName = enemy.Name
    self:processEvent(player, "kill", {target = enemyName})
end

function QuestSystem:onItemCollected(player: Player, itemId: string, quantity: number)
    self:processEvent(player, "collect", {itemId = itemId, quantity = quantity})
end

function QuestSystem:onPlayerMoved(player: Player, position: Vector3)
    self:processEvent(player, "reach", {position = position})
end

function QuestSystem:onNPCTalked(player: Player, npcId: string)
    self:processEvent(player, "talk", {npcId = npcId})
end

function QuestSystem:onItemCrafted(player: Player, itemId: string)
    self:processEvent(player, "craft", {itemId = itemId})
end

function QuestSystem:processEvent(player: Player, eventType: string, eventData: {[string]: any})
    local playerData = self.playerQuests[player]
    if not playerData then return end
    
    for questId, questData in pairs(playerData.active) do
        local quest = self.quests[questId]
        if not quest then continue end
        
        for _, objective in ipairs(quest.objectives) do
            if objective.type == eventType then
                local objType = QuestSystem.ObjectiveTypes[eventType]
                if objType and objType.validate(objective, eventData) then
                    self:updateProgress(player, questId, objective.id, eventData.quantity or 1)
                end
            end
        end
    end
end
```

## Quest UI

```lua
function QuestSystem:createQuestUI(player: Player): {ScreenGui, QuestUI}
    local UIBuilder = require(script.Parent.ui_builder)
    local builder = UIBuilder.new()
    
    local screenGui = builder:createComponent("ScreenGui", {
        Name = "QuestUI",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    })
    
    local frame = builder:card({
        size = UDim2.new(0, 350, 0, 400),
        padding = 16
    }, {screenGui})
    
    frame.Position = UDim2.new(1, -360, 0.5, -200)
    
    -- Title
    InstanceUtils.create("TextLabel", {
        Size = UDim2.new(1, 0, 0, 30),
        Text = "Active Quests",
        TextSize = 20,
        TextColor3 = builder.theme.colors.text,
        Font = builder.theme.fonts.heading,
        BackgroundTransparency = 1,
        LayoutOrder = 1
    }, {frame})
    
    -- Quest list
    local listFrame = InstanceUtils.create("ScrollingFrame", {
        Size = UDim2.new(1, 0, 1, -40),
        BackgroundTransparency = 1,
        ScrollBarThickness = 6,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticCanvasSize.Y,
        LayoutOrder = 2
    }, {frame})
    
    local listLayout = InstanceUtils.create("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 10)
    }, {listFrame})
    
    local questUI = {
        frame = frame,
        listFrame = listFrame,
        refresh = function()
            self:refreshQuestUI(player, listFrame)
        end
    }
    
    -- Auto-refresh
    task.spawn(function()
        while screenGui.Parent do
            task.wait(1)
            questUI.refresh()
        end
    end)
    
    return screenGui, questUI
end

function QuestSystem:refreshQuestUI(player: Player, listFrame: ScrollingFrame)
    -- Clear existing
    for _, child in ipairs(listFrame:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    
    local playerData = self.playerQuests[player]
    if not playerData then return end
    
    local UIBuilder = require(script.Parent.ui_builder)
    local builder = UIBuilder.new()
    
    for questId, questData in pairs(playerData.active) do
        local quest = self.quests[questId]
        if not quest then continue end
        
        local questFrame = builder:card({
            size = UDim2.new(1, 0, 0, 0),
            padding = 12
        }, {listFrame})
        
        -- Quest name
        InstanceUtils.create("TextLabel", {
            Size = UDim2.new(1, 0, 0, 24),
            Text = quest.name,
            TextSize = 16,
            TextColor3 = builder.theme.colors.primary,
            Font = builder.theme.fonts.heading,
            TextXAlignment = Enum.TextXAlignment.Left,
            BackgroundTransparency = 1,
            LayoutOrder = 1
        }, {questFrame})
        
        -- Description
        InstanceUtils.create("TextLabel", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Text = quest.description,
            TextSize = 13,
            TextColor3 = builder.theme.colors.textMuted,
            Font = builder.theme.fonts.body,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextWrapped = true,
            BackgroundTransparency = 1,
            LayoutOrder = 2
        }, {questFrame})
        
        -- Objectives
        for _, objective in ipairs(quest.objectives) do
            local prog = questData.progress[objective.id]
            local completed = prog and prog.completed
            local current = prog and prog.current or 0
            local target = prog and prog.target or objective.target
            
            local objFrame = InstanceUtils.create("Frame", {
                Size = UDim2.new(1, 0, 0, 30),
                BackgroundTransparency = 1,
                LayoutOrder = 3
            }, {questFrame})
            
            builder:horizontalLayout()
            
            -- Checkbox
            local checkbox = InstanceUtils.create("Frame", {
                Size = UDim2.new(0, 20, 0, 20),
                BackgroundColor3 = completed and builder.theme.colors.success or builder.theme.colors.surface,
                BorderSizePixel = 1,
                BorderColor3 = builder.theme.colors.border
            }, {objFrame})
            
            InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, 4)}, {checkbox})
            
            if completed then
                InstanceUtils.create("TextLabel", {
                    Size = UDim2.new(1, 0, 1, 0),
                    Text = "✓",
                    TextSize = 14,
                    TextColor3 = builder.theme.colors.text,
                    Font = builder.theme.fonts.body,
                    BackgroundTransparency = 1
                }, {checkbox})
            end
            
            -- Objective text
            InstanceUtils.create("TextLabel", {
                Size = UDim2.new(1, -30, 1, 0),
                Position = UDim2.new(0, 25, 0, 0),
                Text = string.format("%s (%d/%d)", objective.description, current, target),
                TextSize = 13,
                TextColor3 = completed and builder.theme.colors.textMuted or builder.theme.colors.text,
                Font = builder.theme.fonts.body,
                TextXAlignment = Enum.TextXAlignment.Left,
                BackgroundTransparency = 1
            }, {objFrame})
            
            -- Progress bar
            local progressBar = InstanceUtils.create("Frame", {
                Size = UDim2.new(1, 0, 0, 6),
                Position = UDim2.new(0, 0, 1, -6),
                BackgroundColor3 = builder.theme.colors.surface,
                BorderSizePixel = 0
            }, {objFrame})
            
            InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, 3)}, {progressBar})
            
            local fill = InstanceUtils.create("Frame", {
                Size = UDim2.new(current / target, 1, 0),
                BackgroundColor3 = completed and builder.theme.colors.success or builder.theme.colors.primary,
                BorderSizePixel = 0
            }, {progressBar})
            
            InstanceUtils.create("UICorner", {CornerRadius = UDim.new(0, 3)}, {fill})
        end
    end
end
```

## Callbacks

```lua
function QuestSystem:onQuestStarted(player: Player, quest: QuestDefinition)
    self.logger:info(player.Name .. " started quest: " .. quest.name)
    -- Notify UI, play sound, etc.
end

function QuestSystem:onProgressUpdated(player: Player, questId: string, objectiveId: string, progress: ObjectiveProgress)
    -- Update UI, play progress sound
end

function QuestSystem:onQuestCompleted(player: Player, quest: QuestDefinition)
    self.logger:info(player.Name .. " completed quest: " .. quest.name)
    -- Play completion sound, show notification
    local SoundManager = require(script.Parent.sound_manager)
    SoundManager:play("rbxassetid://quest_complete", {group = "UI"})
end

function QuestSystem:onQuestFailed(player: Player, questId: string, reason: string)
    self.logger:warn(player.Name .. " failed quest: " .. questId .. " - " .. reason)
end
```

## Configuration

```lua
type QuestSystemConfig = {
    autoTrack: boolean?
}

type QuestDefinition = {
    id: string,
    name: string,
    description: string,
    minLevel: number?,
    prerequisites: {string}?,
    objectives: {QuestObjective},
    rewards: QuestRewards?,
    repeatable: boolean?,
    cooldown: number?,
    category: string?
}

type QuestObjective = {
    id: string,
    type: "kill" | "collect" | "reach" | "talk" | "craft" | "custom",
    description: string,
    target: number,
    -- Type-specific fields
    targetName: string?,        -- For kill
    itemId: string?,            -- For collect/craft
    position: Vector3?,         -- For reach
    radius: number?,            -- For reach
    npcId: string?,             -- For talk
    customCheck: (eventData: {[string]: any}) -> boolean?, -- For custom
    onStart: (player: Player) -> ()?,
    onComplete: (player: Player) -> ()?
}

type QuestRewards = {
    experience: number?,
    items: {[string]: number}?,
    currency: {[string]: number}?,
    custom: (player: Player) -> ()?
}

type QuestResult = {
    success: boolean,
    questId: string?,
    rewards: QuestRewards?,
    error: string?
}

type ProgressResult = {
    success: boolean,
    progress: ObjectiveProgress?,
    alreadyCompleted: boolean?,
    error: string?
}

type ObjectiveProgress = {
    current: number,
    target: number,
    completed: boolean
}
```

## Usage Example

```lua
local QuestSystem = require(path.to.QuestSystem)

local quests = QuestSystem.new()

-- Register quests
quests:registerQuest("tutorial_1", {
    id = "tutorial_1",
    name = "Welcome to the World",
    description = "Learn the basics of movement and combat",
    minLevel = 1,
    objectives = {
        {
            id = "move",
            type = "reach",
            description = "Move to the training ground",
            target = 1,
            position = Vector3.new(100, 5, 100),
            radius = 10
        },
        {
            id = "kill_dummy",
            type = "kill",
            description = "Defeat a training dummy",
            target = 3,
            targetName = "TrainingDummy"
        },
        {
            id = "collect_ore",
            type = "collect",
            description = "Gather iron ore",
            target = 10,
            itemId = "iron_ore"
        }
    },
    rewards = {
        experience = 100,
        items = {health_potion = 5, iron_sword = 1},
        currency = {gold = 50}
    }
})

quests:registerQuest("daily_gather", {
    id = "daily_gather",
    name = "Daily Gathering",
    description = "Gather resources for the town",
    repeatable = true,
    cooldown = 86400, -- 24 hours
    objectives = {
        {id = "wood", type = "collect", description = "Collect wood", target = 20, itemId = "wood"},
        {id = "stone", type = "collect", description = "Collect stone", target = 15, itemId = "stone"}
    },
    rewards = {
        experience = 200,
        currency = {gold = 100}
    }
})

-- Start quest for player
local player = game:GetService("Players").LocalPlayer
quests:startQuest(player, "tutorial_1")

-- Handle events
game:GetService("Players").PlayerAdded:Connect(function(player)
    -- Auto-start tutorial
    quests:startQuest(player, "tutorial_1")
end)

-- Hook into game events
local function onEnemyDied(enemy, killer)
    if killer and killer:IsA("Player") then
        quests:onEnemyKilled(killer, enemy)
    end
end

local function onItemPickup(player, itemId, quantity)
    quests:onItemCollected(player, itemId, quantity)
end

-- UI
local screenGui, questUI = quests:createQuestUI(player)
screenGui.Parent = game:GetService("CoreGui")
```