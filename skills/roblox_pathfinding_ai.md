# Roblox Pathfinding AI Skill

## Overview
This skill covers PathfindingService and simple NPC AI patterns including path computation, blocked path recovery, patrol/chase behavior, and performance optimization.

## Core Pathfinding

```lua
local PathfindingService = game:GetService("PathfindingService")

function createPath(params: PathParams?): Path
    local pathParams = {
        AgentRadius = params and params.agentRadius or 3,
        AgentHeight = params and params.agentHeight or 6,
        AgentCanJump = params and params.agentCanJump ~= false,
        AgentCanClimb = params and params.agentCanClimb ~= false,
        WaypointSpacing = params and params.waypointSpacing or 4,
        Costs = params and params.costs or {}
    }
    
    return PathfindingService:CreatePath(pathParams)
end

function computePath(path: Path, start: Vector3, goal: Vector3): PathResult
    local success, errorMsg = pcall(function()
        path:ComputeAsync(start, goal)
    end)
    
    if not success then
        return {success = false, error = errorMsg}
    end
    
    if path.Status == Enum.PathStatus.NoPath then
        return {success = false, error = "No path found", status = path.Status}
    end
    
    return {
        success = true,
        waypoints = path:GetWaypoints(),
        status = path.Status
    }
end
```

## Blocked Path Recovery

```lua
function followPath(humanoid: Humanoid, waypoints: {PathWaypoint}, onBlocked: (waypointIndex: number) -> ())
    local currentWaypoint = 1
    
    local function moveToNext()
        if currentWaypoint > #waypoints then return end
        
        local waypoint = waypoints[currentWaypoint]
        humanoid:MoveTo(waypoint.Position)
        
        if waypoint.Action == Enum.PathWaypointAction.Jump then
            humanoid.Jump = true
        end
    end
    
    -- Handle blocked paths
    local blockedConn
    blockedConn = humanoid.MoveToFinished:Connect(function(reached)
        if not reached then
            -- Path blocked
            onBlocked(currentWaypoint)
            return
        end
        
        currentWaypoint += 1
        moveToNext()
    end)
    
    moveToNext()
    
    return function()
        blockedConn:Disconnect()
    end
end

-- Usage with recovery
local function navigateTo(npc: Model, goal: Vector3)
    local humanoid = npc:FindFirstChild("Humanoid")
    local hrp = npc:FindFirstChild("HumanoidRootPart")
    if not humanoid or not hrp then return end
    
    local path = createPath({agentRadius = 3, agentHeight = 6})
    local result = computePath(path, hrp.Position, goal)
    
    if not result.success then
        warn("Path failed:", result.error)
        return
    end
    
    local cleanup = followPath(humanoid, result.waypoints, function(blockedIndex)
        -- Recompute from current position
        task.wait(0.5)
        local newResult = computePath(path, hrp.Position, goal)
        if newResult.success then
            cleanup()
            navigateTo(npc, goal)
        end
    end)
end
```

## AI Patterns

### Patrol Loop
```lua
function startPatrol(npc: Model, waypoints: {Vector3}, healthCheck: (() -> boolean)?)
    local humanoid = npc:FindFirstChild("Humanoid")
    local hrp = npc:FindFirstChild("HumanoidRootPart")
    if not humanoid or not hrp then return end
    
    local currentIndex = 1
    local direction = 1
    local running = true
    
    task.spawn(function()
        while running and (not healthCheck or healthCheck()) do
            local target = waypoints[currentIndex]
            
            local path = createPath()
            local result = computePath(path, hrp.Position, target)
            
            if result.success then
                local cleanup = followPath(humanoid, result.waypoints, function()
                    -- Retry on block
                    task.wait(1)
                    cleanup()
                end)
                
                -- Wait for completion
                while currentIndex == currentIndex and running do
                    task.wait(0.5)
                end
                
                cleanup()
            else
                task.wait(2)
            end
            
            -- Next waypoint
            currentIndex = currentIndex + direction
            if currentIndex > #waypoints then
                currentIndex = #waypoints - 1
                direction = -1
            elseif currentIndex < 1 then
                currentIndex = 2
                direction = 1
            end
        end
    end)
    
    return function()
        running = false
    end
end
```

### Chase Player
```lua
function startChase(npc: Model, detectionRadius: number, attackRange: number)
    local humanoid = npc:FindFirstChild("Humanoid")
    local hrp = npc:FindFirstChild("HumanoidRootPart")
    if not humanoid or not hrp then return end
    
    local running = true
    local currentPath = nil
    local currentCleanup = nil
    
    task.spawn(function()
        while running and humanoid.Health > 0 do
            -- Find nearest player
            local nearestPlayer, nearestDist = nil, math.huge
            
            for _, player in ipairs(game:GetService("Players"):GetPlayers()) do
                local char = player.Character
                local playerHrp = char and char:FindFirstChild("HumanoidRootPart")
                if playerHrp then
                    local dist = (hrp.Position - playerHrp.Position).Magnitude
                    if dist < nearestDist then
                        nearestDist = dist
                        nearestPlayer = player
                    end
                end
            end
            
            if nearestPlayer and nearestDist <= detectionRadius then
                local targetHrp = nearestPlayer.Character.HumanoidRootPart
                
                -- Recompute path periodically (0.5-1s, not every frame)
                if not currentPath or tick() - (currentPath.lastCompute or 0) > 0.5 then
                    if currentCleanup then currentCleanup() end
                    
                    local path = createPath()
                    local result = computePath(path, hrp.Position, targetHrp.Position)
                    
                    if result.success then
                        currentPath = {lastCompute = tick()}
                        currentCleanup = followPath(humanoid, result.waypoints, function()
                            currentCleanup = nil
                        end)
                    end
                end
                
                -- Attack at close range
                if nearestDist <= attackRange then
                    humanoid:MoveTo(hrp.Position) -- Stop moving
                    -- Trigger attack
                    triggerAttack(npc, nearestPlayer)
                end
            else
                -- No target - idle or patrol
                if currentCleanup then
                    currentCleanup()
                    currentCleanup = nil
                end
            end
            
            task.wait(0.5)
        end
    end)
    
    return function()
        running = false
        if currentCleanup then currentCleanup() end
    end
end
```

## Performance Tips

1. **Queue simultaneous path computes** - don't call ComputeAsync for many NPCs at once
2. **Disable for distant NPCs** - only pathfind when players are nearby
3. **Use simple magnitude chase** when very close (< 10 studs)
4. **Cache paths** for static environments
5. **Limit waypoint density** - use larger WaypointSpacing

```lua
-- Performance: batch path requests
local pathQueue = {}
local processing = false

function queuePathRequest(npc: Model, goal: Vector3, callback: (PathResult) -> ())
    table.insert(pathQueue, {npc = npc, goal = goal, callback = callback})
    processQueue()
end

function processQueue()
    if processing or #pathQueue == 0 then return end
    processing = true
    
    while #pathQueue > 0 do
        local request = table.remove(pathQueue, 1)
        local humanoid = request.npc:FindFirstChild("Humanoid")
        local hrp = request.npc:FindFirstChild("HumanoidRootPart")
        
        if humanoid and hrp then
            local path = createPath()
            local result = computePath(path, hrp.Position, request.goal)
            request.callback(result)
        end
        
        task.wait() -- Yield to prevent lag
    end
    
    processing = false
end
```

## Architecture

- **Server-only** NPC logic
- Clients only see replicated Humanoid movement
- Path computation on server
- Validation and combat on server

## References

- Client-server boundaries → `roblox_client_server`
- Combat integration → `roblox_combat_systems`
- Module architecture → `roblox_modules_architecture`