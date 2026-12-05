# AIBrain Skill Reference

## Overview
The AIBrain skill is the core decision-making engine that makes GhostCode autonomous. It implements a lightweight neural network-inspired decision loop that selects skills, plans actions, and adapts based on environment state.

## Architecture

```lua
local AIBrain = {}
AIBrain.__index = AIBrain

function AIBrain.new(config: AIBrainConfig?)
    local self = setmetatable({}, AIBrain)
    self.config = config or {}
    self.skills = {}
    self.state = {}
    self.memory = {}
    self.decisionHistory = {}
    self.running = false
    self.logger = Logger.new("AIBrain")
    
    -- Neural network weights (simplified)
    self.weights = {
        skillSelection = {},
        actionPriorities = {},
        contextImportance = {}
    }
    
    -- Learning parameters
    self.learningRate = self.config.learningRate or 0.01
    self.explorationRate = self.config.explorationRate or 0.1
    self.discountFactor = self.config.discountFactor or 0.95
    
    return self
end

function AIBrain:registerSkill(name: string, skill: Skill, priority: number?)
    self.skills[name] = {
        instance = skill,
        priority = priority or 1,
        usageCount = 0,
        successRate = 1.0,
        lastUsed = 0
    }
    self.logger:info("Registered skill: " .. name)
end

function AIBrain:unregisterSkill(name: string)
    self.skills[name] = nil
end
```

## State Representation

```lua
function AIBrain:getStateVector(): {number}
    local state = {}
    
    -- Environment features
    state.playerCount = #game:GetService("Players"):GetPlayers()
    state.localPlayerHealth = self:getLocalPlayerHealth()
    state.localPlayerPosition = self:getLocalPlayerPosition()
    state.timeOfDay = game:GetService("Lighting").ClockTime
    state.serverTime = tick()
    
    -- Skill availability
    for name, skillData in pairs(self.skills) do
        state["skill_" .. name .. "_available"] = skillData.instance.enabled and 1 or 0
        state["skill_" .. name .. "_priority"] = skillData.priority
        state["skill_" .. name .. "_successRate"] = skillData.successRate
    end
    
    -- Memory features
    state.recentRewards = self:getRecentRewards()
    state.goalProgress = self:getGoalProgress()
    
    -- Threat detection
    state.nearbyPlayers = self:countNearbyPlayers(50)
    state.recentDamage = self:getRecentDamage()
    
    return state
end

function AIBrain:getLocalPlayerHealth(): number
    local player = game:GetService("Players").LocalPlayer
    local char = player and player.Character
    local humanoid = char and char:FindFirstChild("Humanoid")
    return humanoid and humanoid.Health / humanoid.MaxHealth or 1
end

function AIBrain:getLocalPlayerPosition(): Vector3?
    local player = game:GetService("Players").LocalPlayer
    local char = player and player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    return hrp and hrp.Position
end

function AIBrain:countNearbyPlayers(radius: number): number
    local pos = self:getLocalPlayerPosition()
    if not pos then return 0 end
    
    local count = 0
    for _, player in ipairs(game:GetService("Players"):GetPlayers()) do
        if player ~= game:GetService("Players").LocalPlayer then
            local char = player.Character
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if hrp and (hrp.Position - pos).Magnitude <= radius then
                count += 1
            end
        end
    end
    return count
end

function AIBrain:getRecentDamage(): number
    -- Track recent damage taken
    return self.state.recentDamage or 0
end

function AIBrain:getRecentRewards(): number
    local sum = 0
    for i = math.max(1, #self.decisionHistory - 10), #self.decisionHistory do
        sum += self.decisionHistory[i].reward or 0
    end
    return sum
end

function AIBrain:getGoalProgress(): number
    -- Custom goal progress (0-1)
    return self.state.goalProgress or 0
end
```

## Decision Making

```lua
function AIBrain:decide(): Decision
    local stateVector = self:getStateVector()
    
    -- Score each skill
    local scores = {}
    for name, skillData in pairs(self.skills) do
        if skillData.instance.enabled then
            scores[name] = self:scoreSkill(name, stateVector, skillData)
        else
            scores[name] = -math.huge
        end
    end
    
    -- Select skill (softmax with exploration)
    local selectedSkill = self:selectAction(scores)
    
    -- Determine action parameters
    local actionParams = self:generateActionParams(selectedSkill, stateVector)
    
    local decision = {
        skill = selectedSkill,
        params = actionParams,
        stateVector = stateVector,
        scores = scores,
        timestamp = tick()
    }
    
    table.insert(self.decisionHistory, decision)
    
    -- Limit history
    if #self.decisionHistory > 1000 then
        table.remove(self.decisionHistory, 1)
    end
    
    return decision
end

function AIBrain:scoreSkill(name: string, stateVector: {number}, skillData: SkillData): number
    local score = skillData.priority * skillData.successRate
    
    -- Context bonuses
    if name == "VulnScanner" then
        score += stateVector.nearbyPlayers * 0.1 -- More players = more targets
    elseif name == "ScriptWriter" then
        score += stateVector.goalProgress * 0.5 -- Progress towards goal
    elseif name == "RemoteSpy" then
        score += stateVector.serverTime % 60 < 10 and 0.3 or 0 -- Periodic scanning
    elseif name == "UIBuilder" then
        score += stateVector.localPlayerHealth < 0.5 and 0.2 or 0 -- Low health = need UI
    end
    
    -- Recency penalty (avoid spamming same skill)
    local timeSinceUse = tick() - skillData.lastUsed
    if timeSinceUse < 5 then
        score *= 0.5
    end
    
    -- Exploration bonus
    if math.random() < self.explorationRate then
        score += math.random() * 0.5
    end
    
    return score
end

function AIBrain:selectAction(scores: {[string]: number}): string
    -- Softmax selection
    local maxScore = -math.huge
    for _, score in pairs(scores) do
        if score > maxScore then maxScore = score end
    end
    
    local expSum = 0
    local probs = {}
    for name, score in pairs(scores) do
        local exp = math.exp((score - maxScore) * 10) -- Temperature = 0.1
        probs[name] = exp
        expSum += exp
    end
    
    for name, prob in pairs(probs) do
        probs[name] = prob / expSum
    end
    
    -- Sample from distribution
    local rand = math.random()
    local cumulative = 0
    for name, prob in pairs(probs) do
        cumulative += prob
        if rand <= cumulative then
            return name
        end
    end
    
    -- Fallback
    local bestName, bestScore = nil, -math.huge
    for name, score in pairs(scores) do
        if score > bestScore then
            bestScore = score
            bestName = name
        end
    end
    return bestName or next(scores)
end

function AIBrain:generateActionParams(skillName: string, stateVector: {number}): {[string]: any}
    local params = {}
    
    if skillName == "VulnScanner" then
        params.fullScan = stateVector.serverTime % 300 < 10 -- Full scan every 5 min
        params.targetRemotes = stateVector.nearbyPlayers > 5
    elseif skillName == "ScriptWriter" then
        params.template = stateVector.goalProgress > 0.5 and "advanced" or "basic"
    elseif skillName == "RemoteSpy" then
        params.duration = 30
        params.filter = "suspicious"
    elseif skillName == "UIBuilder" then
        params.type = stateVector.localPlayerHealth < 0.3 and "emergency" or "status"
    end
    
    return params
end
```

## Execution Loop

```lua
function AIBrain:executeDecision(decision: Decision): ExecutionResult
    local skillData = self.skills[decision.skill]
    if not skillData then
        return {success = false, error = "Skill not found"}
    end
    
    skillData.lastUsed = tick()
    skillData.usageCount += 1
    
    local startTime = tick()
    local result = skillData.instance:execute(decision.params)
    local duration = tick() - startTime
    
    -- Calculate reward
    local reward = self:calculateReward(decision, result, duration)
    
    -- Update skill success rate
    skillData.successRate = skillData.successRate * 0.9 + (result.success and 1 or 0) * 0.1
    
    -- Store decision with reward
    decision.result = result
    decision.reward = reward
    decision.duration = duration
    
    -- Learn from outcome
    self:learn(decision)
    
    return result
end

function AIBrain:calculateReward(decision: Decision, result: ExecutionResult, duration: number): number
    local reward = 0
    
    if result.success then
        reward += 1
    else
        reward -= 1
    end
    
    -- Time penalty
    reward -= duration * 0.1
    
    -- Skill-specific rewards
    if decision.skill == "VulnScanner" and result.findings then
        reward += #result.findings * 0.1
    elseif decision.skill == "ScriptWriter" and result.script then
        reward += 0.5
    elseif decision.skill == "RemoteSpy" and result.logs then
        reward += math.min(#result.logs * 0.01, 1)
    end
    
    return reward
end

function AIBrain:learn(decision: Decision)
    -- Simple weight update (reinforcement learning)
    local stateVector = decision.stateVector
    local reward = decision.reward
    
    -- Update skill selection weights
    for name, skillData in pairs(self.skills) do
        local featureKey = "skill_" .. name
        if self.weights.skillSelection[featureKey] then
            self.weights.skillSelection[featureKey] += self.learningRate * reward * (decision.scores[name] or 0)
        end
    end
    
    -- Decay exploration rate over time
    self.explorationRate = math.max(0.01, self.explorationRate * 0.999)
end
```

## Autonomous Operation

```lua
function AIBrain:start(interval: number?)
    self.running = true
    interval = interval or self.config.interval or 1
    
    self.logger:info("AIBrain started with interval " .. interval .. "s")
    
    task.spawn(function()
        while self.running do
            local decision = self:decide()
            self.logger:debug("Decision: " .. decision.skill .. " (scores: " .. self:formatScores(decision.scores) .. ")")
            
            local result = self:executeDecision(decision)
            
            if not result.success then
                self.logger:warn("Skill failed: " .. decision.skill .. " - " .. (result.error or "unknown"))
            end
            
            task.wait(interval)
        end
    end)
end

function AIBrain:stop()
    self.running = false
    self.logger:info("AIBrain stopped")
end

function AIBrain:formatScores(scores: {[string]: number}): string
    local parts = {}
    for name, score in pairs(scores) do
        table.insert(parts, name .. "=" .. string.format("%.2f", score))
    end
    return table.concat(parts, ", ")
end
```

## Goal System

```lua
function AIBrain:setGoal(goal: Goal)
    self.state.currentGoal = goal
    self.state.goalProgress = 0
    self.logger:info("New goal: " .. goal.name)
end

function AIBrain:updateGoalProgress(progress: number)
    self.state.goalProgress = math.clamp(progress, 0, 1)
end

function AIBrain:completeGoal()
    if self.state.currentGoal then
        self.logger:info("Goal completed: " .. self.state.currentGoal.name)
        self:giveReward(10) -- Big reward for goal completion
        self.state.currentGoal = nil
        self.state.goalProgress = 0
    end
end

function AIBrain:giveReward(amount: number)
    -- Add to recent rewards for learning
    if #self.decisionHistory > 0 then
        self.decisionHistory[#self.decisionHistory].reward = (self.decisionHistory[#self.decisionHistory].reward or 0) + amount
    end
end
```

## Memory & Persistence

```lua
function AIBrain:saveState(): BrainState
    return {
        weights = self.weights,
        learningRate = self.learningRate,
        explorationRate = self.explorationRate,
        skillStats = {},
        decisionHistory = self.decisionHistory
    }
end

function AIBrain:loadState(state: BrainState)
    self.weights = state.weights or self.weights
    self.learningRate = state.learningRate or self.learningRate
    self.explorationRate = state.explorationRate or self.explorationRate
    
    if state.skillStats then
        for name, stats in pairs(state.skillStats) do
            if self.skills[name] then
                self.skills[name].usageCount = stats.usageCount or 0
                self.skills[name].successRate = stats.successRate or 1.0
            end
        end
    end
    
    if state.decisionHistory then
        self.decisionHistory = state.decisionHistory
    end
end

function AIBrain:exportBrain(): string
    return JSON.encode(self:saveState())
end

function AIBrain:importBrain(json: string): boolean
    local success, state = pcall(JSON.decode, json)
    if success then
        self:loadState(state)
        return true
    end
    return false
end
```

## Configuration

```lua
type AIBrainConfig = {
    interval: number?,              -- Decision loop interval (seconds)
    learningRate: number?,          -- Learning rate for weight updates
    explorationRate: number?,       -- Exploration vs exploitation
    discountFactor: number?,        -- Future reward discount
    maxHistory: number?,            -- Decision history size
    autoSave: boolean?,             -- Auto-save brain state
    saveInterval: number?           -- Save interval (seconds)
}

type SkillData = {
    instance: Skill,
    priority: number,
    usageCount: number,
    successRate: number,
    lastUsed: number
}

type Decision = {
    skill: string,
    params: {[string]: any},
    stateVector: {number},
    scores: {[string]: number},
    timestamp: number,
    result: ExecutionResult?,
    reward: number?,
    duration: number?
}

type Goal = {
    name: string,
    description: string,
    successCondition: (state: {number}) -> boolean,
    reward: number?
}

type BrainState = {
    weights: {[string]: {[string]: number}},
    learningRate: number,
    explorationRate: number,
    skillStats: {[string]: {usageCount: number, successRate: number}},
    decisionHistory: {Decision}
}

type ExecutionResult = {
    success: boolean,
    error: string?,
    findings: {any}?,      -- For VulnScanner
    script: Instance?,     -- For ScriptWriter
    logs: {any}?,          -- For RemoteSpy
    [string]: any
}
```

## Usage Example

```lua
local AIBrain = require(path.to.AIBrain)
local VulnScanner = require(path.to.VulnScanner)
local ScriptWriter = require(path.to.ScriptWriter)
local RemoteSpy = require(path.to.RemoteSpy)
local UIBuilder = require(path.to.UIBuilder)

local brain = AIBrain.new({
    interval = 2,
    learningRate = 0.05,
    explorationRate = 0.15,
    autoSave = true,
    saveInterval = 300
})

-- Register skills
brain:registerSkill("VulnScanner", VulnScanner.new(), 1.5)
brain:registerSkill("ScriptWriter", ScriptWriter.new(), 1.0)
brain:registerSkill("RemoteSpy", RemoteSpy.new(), 1.2)
brain:registerSkill("UIBuilder", UIBuilder.new(), 0.8)

-- Set a goal
brain:setGoal({
    name = "Audit Game Security",
    description = "Find and report vulnerabilities",
    successCondition = function(state)
        return state.recentRewards > 5
    end,
    reward = 100
})

-- Start autonomous operation
brain:start(2)

-- Manual decision
local decision = brain:decide()
print("AI chose:", decision.skill)
print("Params:", decision.params)

-- Execute manually
local result = brain:executeDecision(decision)

-- Save/load brain
writefile("brain_state.json", brain:exportBrain())
-- Later:
brain:importBrain(readfile("brain_state.json"))

-- Monitor
task.spawn(function()
    while true do
        task.wait(10)
        print("Exploration rate:", brain.explorationRate)
        for name, skill in pairs(brain.skills) do
            print(name, "usage:", skill.usageCount, "success:", string.format("%.2f", skill.successRate))
        end
    end
end)
```