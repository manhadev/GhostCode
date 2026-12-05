# Pathfinding Skill Reference

## Overview
The Pathfinding skill provides advanced navigation, path following, obstacle avoidance, and movement planning for autonomous agents.

## Architecture

```lua
local Pathfinding = {}
Pathfinding.__index = Pathfinding

function Pathfinding.new(config: PathfindingConfig?)
    local self = setmetatable({}, Pathfinding)
    self.config = config or {}
    self.agentRadius = config.agentRadius or 3
    self.agentHeight = config.agentHeight or 6
    self.agentCanJump = config.agentCanJump ~= false
    self.agentCanClimb = config.agentCanClimb ~= false
    self.waypointReachDistance = config.waypointReachDistance or 2
    self.logger = Logger.new("Pathfinding")
    return self
end
```

## Path Creation

```lua
function Pathfinding:createPath(goal: Vector3, start: Vector3?, params: PathParams?): PathResult
    start = start or self:getAgentPosition()
    if not start then
        return {success = false, error = "No agent position"}
    end
    
    local pathfindingService = game:GetService("PathfindingService")
    local pathParams = {
        AgentRadius = self.agentRadius,
        AgentHeight = self.agentHeight,
        AgentCanJump = self.agentCanJump,
        AgentCanClimb = self.agentCanClimb,
        WaypointSpacing = params and params.waypointSpacing or 4,
        Costs = params and params.costs or {}
    }
    
    local path = pathfindingService:CreatePath(pathParams)
    
    local success, errorMsg = pcall(function()
        path:ComputeAsync(start, goal)
    end)
    
    if not success then
        return {success = false, error = errorMsg}
    end
    
    if path.Status == Enum.PathStatus.NoPath then
        return {success = false, error = "No path found", status = path.Status}
    end
    
    local waypoints = path:GetWaypoints()
    
    return {
        success = true,
        path = path,
        waypoints = waypoints,
        start = start,
        goal = goal,
        length = self:calculatePathLength(waypoints),
        status = path.Status
    }
end

function Pathfinding:calculatePathLength(waypoints: {PathWaypoint}): number
    local length = 0
    for i = 2, #waypoints do
        length += (waypoints[i].Position - waypoints[i - 1].Position).Magnitude
    end
    return length
end

function Pathfinding:getAgentPosition(): Vector3?
    local character = game:GetService("Players").LocalPlayer.Character
    local hrp = character and character:FindFirstChild("HumanoidRootPart")
    return hrp and hrp.Position
end
```

## Path Following

```lua
function Pathfinding:followPath(pathResult: PathResult, params: FollowParams?): PathFollower
    if not pathResult.success then
        self.logger:error("Cannot follow invalid path")
        return nil
    end
    
    local follower = {
        pathResult = pathResult,
        currentWaypoint = 1,
        running = false,
        params = params or {},
        character = game:GetService("Players").LocalPlayer.Character,
        humanoid = game:GetService("Players").LocalPlayer.Character and game:GetService("Players").LocalPlayer.Character:FindFirstChild("Humanoid"),
        connection = nil,
        onWaypointReached = params and params.onWaypointReached,
        onPathComplete = params and params.onPathComplete,
        onPathFailed = params and params.onPathFailed
    }
    
    function follower:start()
        self.running = true
        self:moveToNextWaypoint()
        
        self.connection = game:GetService("RunService").Heartbeat:Connect(function(dt)
            if not self.running then return end
            self:update(dt)
        end)
    end
    
    function follower:stop()
        self.running = false
        if self.connection then
            self.connection:Disconnect()
        end
        if self.humanoid then
            self.humanoid:MoveTo(self.character.HumanoidRootPart.Position)
        end
    end
    
    function follower:moveToNextWaypoint()
        if not self.humanoid then return end
        
        local waypoints = self.pathResult.waypoints
        if self.currentWaypoint > #waypoints then
            self:complete()
            return
        end
        
        local waypoint = waypoints[self.currentWaypoint]
        self.humanoid:MoveTo(waypoint.Position)
        
        if waypoint.Action == Enum.PathWaypointAction.Jump then
            self.humanoid.Jump = true
        end
    end
    
    function follower:update(dt: number)
        if not self.humanoid or not self.character then
            self:stop()
            return
        end
        
        local hrp = self.character:FindFirstChild("HumanoidRootPart")
        if not hrp then return end
        
        local waypoints = self.pathResult.waypoints
        if self.currentWaypoint > #waypoints then return end
        
        local waypoint = waypoints[self.currentWaypoint]
        local distance = (hrp.Position - waypoint.Position).Magnitude
        
        if distance <= (self.params.reachDistance or 2) then
            self.currentWaypoint += 1
            if self.onWaypointReached then
                self.onWaypointReached(self.currentWaypoint - 1, waypoint)
            end
            self:moveToNextWaypoint()
        end
        
        -- Stuck detection
        if self.params.stuckTimeout then
            self.stuckTimer = (self.stuckTimer or 0) + dt
            if distance < 0.5 then
                self.stuckTimer = self.stuckTimer + dt
            else
                self.stuckTimer = 0
            end
            
            if self.stuckTimer > self.params.stuckTimeout then
                self.logger:warn("Agent stuck, recalculating...")
                self:recalculate()
            end
        end
    end
    
    function follower:recalculate()
        local newPath = Pathfinding.new(self.config):createPath(
            self.pathResult.goal,
            self.character.HumanoidRootPart.Position
        )
        
        if newPath.success then
            self.pathResult = newPath
            self.currentWaypoint = 1
            self:moveToNextWaypoint()
        else if self.onPathFailed then
            self.onPathFailed(newPath.error)
        end
        end
    end
    
    function follower:complete()
        self:stop()
        if self.onPathComplete then
            self.onPathComplete()
        end
    end
    
    return follower
end
```

## Advanced Navigation

```lua
function Pathfinding:findPathToPlayer(targetPlayer: Player, params: PathParams?): PathResult
    local character = targetPlayer.Character
    local hrp = character and character:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return {success = false, error = "Target has no HumanoidRootPart"}
    end
    
    return self:createPath(hrp.Position, nil, params)
end

function Pathfinding:findPathToInstance(target: Instance, params: PathParams?): PathResult
    local position
    if target:IsA("BasePart") then
        position = target.Position
    elseif target:IsA("Model") then
        local primary = target.PrimaryPart or target:FindFirstChildWhichIsA("BasePart")
        position = primary and primary.Position
    elseif target:IsA("Attachment") then
        position = target.WorldPosition
    end
    
    if not position then
        return {success = false, error = "Cannot get position from instance"}
    end
    
    return self:createPath(position, nil, params)
end

function Pathfinding:findSafePosition(avoidPosition: Vector3, radius: number, params: PathParams?): Vector3?
    local pathfindingService = game:GetService("PathfindingService")
    
    -- Try multiple random positions around the agent
    for i = 1, 10 do
        local angle = math.random() * math.pi * 2
        local distance = radius * (0.5 + math.random() * 0.5)
        local candidate = avoidPosition + Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance
        
        -- Check if position is walkable
        local raycastParams = RaycastParams.new()
        raycastParams.FilterType = Enum.RaycastFilterType.Exclude
        raycastParams.FilterDescendantsInstances = {game:GetService("Players").LocalPlayer.Character}
        
        local result = workspace:Raycast(candidate + Vector3.new(0, 10, 0), Vector3.new(0, -20, 0), raycastParams)
        if result then
            candidate = result.Position
            local path = pathfindingService:CreatePath({
                AgentRadius = self.agentRadius,
                AgentHeight = self.agentHeight
            })
            
            local start = self:getAgentPosition()
            if start then
                local success = pcall(function()
                    path:ComputeAsync(start, candidate)
                end)
                
                if success and path.Status == Enum.PathStatus.Success then
                    return candidate
                end
            end
        end
    end
    
    return nil
end

function Pathfinding:patrol(waypoints: {Vector3}, params: PatrolParams?): PatrolController
    params = params or {}
    local currentIndex = 1
    local direction = 1
    local running = false
    local follower = nil
    
    local controller = {
        waypoints = waypoints,
        params = params,
        currentIndex = currentIndex,
        direction = direction,
        running = running,
        follower = nil,
        onWaypointReached = params.onWaypointReached,
        onPatrolComplete = params.onPatrolComplete
    }
    
    function controller:start()
        self.running = true
        self:moveToCurrent()
    end
    
    function controller:stop()
        self.running = false
        if self.follower then
            self.follower:stop()
        end
    end
    
    function controller:moveToCurrent()
        if not self.running then return end
        
        local target = self.waypoints[self.currentIndex]
        local pathfinding = Pathfinding.new(self.params.config or {})
        local path = pathfinding:createPath(target)
        
        if path.success then
            self.follower = pathfinding:followPath(path, {
                onPathComplete = function()
                    self:advance()
                end,
                onPathFailed = function(err)
                    self.logger:warn("Patrol path failed: " .. err)
                    task.wait(2)
                    self:moveToCurrent()
                end
            })
            
            if self.follower then
                self.follower:start()
            end
        else
            task.wait(2)
            self:moveToCurrent()
        end
    end
    
    function controller:advance()
        if not self.running then return end
        
        if self.onWaypointReached then
            self.onWaypointReached(self.currentIndex, self.waypoints[self.currentIndex])
        end
        
        if self.params.loop then
            if self.direction == 1 then
                if self.currentIndex == #self.waypoints then
                    self.direction = -1
                    self.currentIndex = self.currentIndex - 1
                else
                    self.currentIndex = self.currentIndex + 1
                end
            else
                if self.currentIndex == 1 then
                    self.direction = 1
                    self.currentIndex = 2
                else
                    self.currentIndex = self.currentIndex - 1
                end
            end
        else
            self.currentIndex = self.currentIndex + 1
            if self.currentIndex > #self.waypoints then
                if self.onPatrolComplete then
                    self.onPatrolComplete()
                end
                return
            end
        end
        
        self:moveToCurrent()
    end
    
    return controller
end
```

## Navigation Mesh Utilities

```lua
function Pathfinding:visualizePath(pathResult: PathResult, color: Color3?, duration: number?): {Instance}
    if not pathResult.success then return {} end
    
    local parts = {}
    color = color or Color3.fromRGB(0, 255, 100)
    duration = duration or 5
    
    for i = 2, #pathResult.waypoints do
        local start = pathResult.waypoints[i - 1].Position
        local endPos = pathResult.waypoints[i].Position
        
        local part = Instance.new("Part")
        part.Size = Vector3.new(0.5, 0.5, (endPos - start).Magnitude)
        part.CFrame = CFrame.lookAt((start + endPos) / 2, endPos)
        part.Anchored = true
        part.CanCollide = false
        part.Material = Enum.Material.Neon
        part.Color = color
        part.Transparency = 0.3
        part.Parent = workspace
        
        table.insert(parts, part)
        
        -- Waypoint marker
        if i == #pathResult.waypoints then
            local marker = Instance.new("Part")
            marker.Shape = Enum.PartType.Ball
            marker.Size = Vector3.new(1, 1, 1)
            marker.Position = endPos
            marker.Anchored = true
            marker.CanCollide = false
            marker.Material = Enum.Material.Neon
            marker.Color = Color3.fromRGB(255, 255, 0)
            marker.Parent = workspace
            table.insert(parts, marker)
        end
    end
    
    if duration > 0 then
        task.delay(duration, function()
            for _, part in ipairs(parts) do
                part:Destroy()
            end
        end)
    end
    
    return parts
end

function Pathfinding:checkPathClearance(pathResult: PathResult, clearance: number): boolean
    if not pathResult.success then return false end
    
    local raycastParams = RaycastParams.new()
    raycastParams.FilterType = Enum.RaycastFilterType.Exclude
    raycastParams.FilterDescendantsInstances = {game:GetService("Players").LocalPlayer.Character}
    
    for i = 2, #pathResult.waypoints do
        local start = pathResult.waypoints[i - 1].Position
        local endPos = pathResult.waypoints[i].Position
        local direction = (endPos - start).Unit
        local distance = (endPos - start).Magnitude
        
        -- Check multiple rays along path
        for d = 0, distance, 2 do
            local origin = start + direction * d + Vector3.new(0, clearance / 2, 0)
            local result = workspace:Raycast(origin, Vector3.new(0, -clearance, 0), raycastParams)
            if not result then return false end -- Gap in floor
            
            -- Check sides
            local right = direction:Cross(Vector3.new(0, 1, 0))
            local sideResult = workspace:Raycast(origin, right * clearance, raycastParams)
            if sideResult and sideResult.Instance.CanCollide then return false end
            
            local leftResult = workspace:Raycast(origin, -right * clearance, raycastParams)
            if leftResult and leftResult.Instance.CanCollide then return false end
        end
    end
    
    return true
end
```

## Configuration

```lua
type PathfindingConfig = {
    agentRadius: number?,
    agentHeight: number?,
    agentCanJump: boolean?,
    agentCanClimb: boolean?,
    waypointReachDistance: number?
}

type PathParams = {
    waypointSpacing: number?,
    costs: {[string]: number}?
}

type PathResult = {
    success: boolean,
    path: Path?,
    waypoints: {PathWaypoint}?,
    start: Vector3?,
    goal: Vector3?,
    length: number?,
    status: Enum.PathStatus?,
    error: string?
}

type FollowParams = {
    reachDistance: number?,
    stuckTimeout: number?,
    onWaypointReached: (index: number, waypoint: PathWaypoint) -> ()?,
    onPathComplete: () -> ()?,
    onPathFailed: (error: string) -> ()?
}

type PathFollower = {
    start: () -> (),
    stop: () -> (),
    recalculate: () -> ()
}

type PatrolParams = {
    loop: boolean?,
    config: PathfindingConfig?,
    onWaypointReached: (index: number, waypoint: Vector3) -> ()?,
    onPatrolComplete: () -> ()?
}

type PatrolController = {
    start: () -> (),
    stop: () -> ()
}
```

## Usage Example

```lua
local Pathfinding = require(path.to.Pathfinding)

local pathfinding = Pathfinding.new({
    agentRadius = 3,
    agentHeight = 6,
    agentCanJump = true
})

-- Simple path to position
local path = pathfinding:createPath(Vector3.new(100, 5, 50))

if path.success then
    print("Path found! Length:", path.length, "Waypoints:", #path.waypoints)
    
    -- Follow path
    local follower = pathfinding:followPath(path, {
        reachDistance = 2,
        stuckTimeout = 3,
        onWaypointReached = function(index, waypoint)
            print("Reached waypoint", index, waypoint.Position)
        end,
        onPathComplete = function()
            print("Path complete!")
        end
    })
    
    follower:start()
    
    -- Visualize
    pathfinding:visualizePath(path, Color3.fromRGB(0, 255, 0), 10)
else
    print("No path:", path.error)
end

-- Patrol
local patrolPoints = {
    Vector3.new(0, 5, 0),
    Vector3.new(50, 5, 0),
    Vector3.new(50, 5, 50),
    Vector3.new(0, 5, 50)
}

local patrol = pathfinding:patrol(patrolPoints, {
    loop = true,
    onWaypointReached = function(index, pos)
        print("Patrol point", index)
    end
})

patrol:start()

-- Path to player
local targetPlayer = game:GetService("Players"):FindFirstChild("TargetPlayer")
if targetPlayer then
    local playerPath = pathfinding:findPathToPlayer(targetPlayer)
    if playerPath.success then
        local follower = pathfinding:followPath(playerPath)
        follower:start()
    end
end
```