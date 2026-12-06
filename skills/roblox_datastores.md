# Roblox DataStores Skill

## Overview
This skill covers production Roblox DataStore patterns for server-side persistence including session locking, atomic updates, retry logic, and ordered leaderboards.

## Core API

### Basic Operations with Error Handling
```lua
local DataStoreService = game:GetService("DataStoreService")

local function safeGetAsync(dataStore: DataStore, key: string)
    local success, result = pcall(function()
        return dataStore:GetAsync(key)
    end)
    if not success then
        warn("GetAsync failed for " .. key .. ": " .. result)
        return nil
    end
    return result
end

local function safeSetAsync(dataStore: DataStore, key: string, value: any)
    local success, result = pcall(function()
        dataStore:SetAsync(key, value)
    end)
    if not success then
        warn("SetAsync failed for " .. key .. ": " .. result)
        return false
    end
    return true
end
```

### Atomic Read-Modify-Write with UpdateAsync
```lua
-- PREFER UpdateAsync when you need atomic read-modify-write
local function atomicIncrement(dataStore: DataStore, key: string, delta: number)
    local success, result = pcall(function()
        return dataStore:UpdateAsync(key, function(oldValue)
            oldValue = oldValue or 0
            return oldValue + delta
        end)
    end)
    return success and result or nil
end

-- Complex atomic update
local function updatePlayerData(dataStore: DataStore, player: Player, updater: (data: {[string]: any}) -> {[string]: any})
    local key = "player_" .. player.UserId
    
    local success, result = pcall(function()
        return dataStore:UpdateAsync(key, function(oldData)
            oldData = oldData or getDefaultData()
            return updater(oldData)
        end)
    end)
    
    if not success then
        warn("UpdateAsync failed for " .. key .. ": " .. result)
        return false
    end
    
    return true
end
```

## Session Locking

### Preventing Multi-Server Overwrites
```lua
local HttpService = game:GetService("HttpService")

local function acquireLock(dataStore: DataStore, key: string, lockId: string): boolean
    local lockKey = key .. "_lock"
    local maxAge = 30 * 60 -- 30 minutes
    
    local success, currentLock = pcall(function()
        return dataStore:GetAsync(lockKey)
    end)
    
    if not success then return false end
    
    -- No lock or expired lock (stale server crashed)
    if not currentLock or (tick() - currentLock.timestamp) > maxAge then
        local newLock = {
            id = lockId,
            timestamp = tick()
        }
        
        local setSuccess = pcall(function()
            dataStore:UpdateAsync(lockKey, function(old)
                if not old or (tick() - old.timestamp) > maxAge then
                    return newLock
                end
                return old
            end)
        end)
        
        return setSuccess
    end
    
    return false
end

local function releaseLock(dataStore: DataStore, key: string, lockId: string)
    local lockKey = key .. "_lock"
    
    pcall(function()
        dataStore:UpdateAsync(lockKey, function(old)
            if old and old.id == lockId then
                return nil
            end
            return old
        end)
    end)
end

-- Usage in PlayerDataService
local PlayerDataService = {}

function PlayerDataService.Load(player: Player)
    local lockId = HttpService:GenerateGUID(false)
    local key = "player_" .. player.UserId
    local dataStore = DataStoreService:GetDataStore("PlayerData")
    
    -- Try to acquire lock with retries
    local acquired = false
    for i = 1, 5 do
        if acquireLock(dataStore, key, lockId) then
            acquired = true
            break
        end
        task.wait(1)
    end
    
    if not acquired then
        warn("Could not acquire lock for " .. key)
        return nil
    end
    
    -- Load data
    local data = safeGetAsync(dataStore, key) or getDefaultData()
    data._lockId = lockId
    return data
end

function PlayerDataService.Save(player: Player, data: {[string]: any})
    local key = "player_" .. player.UserId
    local dataStore = DataStoreService:GetDataStore("PlayerData")
    local lockId = data._lockId
    
    if not lockId then return false end
    
    local success = safeSetAsync(dataStore, key, data)
    
    if success then
        releaseLock(dataStore, key, lockId)
    end
    
    return success
end
```

## Retry Helper with Exponential Backoff

```lua
local function retryAsync(operation: () -> (boolean, any), maxRetries: number?, baseDelay: number?): (boolean, any)
    maxRetries = maxRetries or 3
    baseDelay = baseDelay or 1
    
    for attempt = 1, maxRetries do
        local success, result = pcall(operation)
        
        if success and result ~= nil then
            return true, result
        end
        
        if attempt < maxRetries then
            local delay = baseDelay * (2 ^ (attempt - 1)) + math.random() * 0.5
            task.wait(delay)
        end
    end
    
    return false, nil
end

-- Usage
local success, data = retryAsync(function()
    return pcall(function()
        return dataStore:GetAsync(key)
    end)
end, 3, 1)
```

## Player Lifecycle

```lua
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local playerData = {}

function PlayerDataService.Start()
    Players.PlayerAdded:Connect(function(player)
        task.spawn(function()
            local data = PlayerDataService.Load(player)
            if data then
                playerData[player] = data
                -- Initialize player with data
                initializePlayer(player, data)
            end
        end)
    end)
    
    Players.PlayerRemoving:Connect(function(player)
        local data = playerData[player]
        if data then
            -- Retry save on removal
            retryAsync(function()
                return PlayerDataService.Save(player, data)
            end, 5, 2)
            playerData[player] = nil
        end
    end)
    
    -- BindToClose for server shutdown
    game:BindToClose(function()
        if RunService:IsStudio() then return end
        
        local saveThreads = {}
        for player, data in pairs(playerData) do
            table.insert(saveThreads, task.spawn(function()
                retryAsync(function()
                    return PlayerDataService.Save(player, data)
                end, 5, 2)
            end))
        end
        
        -- Wait for all saves
        for _, thread in ipairs(saveThreads) do
            task.spawn(function()
                while coroutine.status(thread) ~= "dead" do
                    task.wait()
                end
            end)
        end
    end)
end

function PlayerDataService.AutoSave(interval: number)
    interval = interval or 60
    task.spawn(function()
        while true do
            task.wait(interval)
            for player, data in pairs(playerData) do
                PlayerDataService.Save(player, data)
            end
        end
    end)
end
```

## OrderedDataStore (Leaderboards)

```lua
local function updateLeaderboard(player: Player, score: number)
    local orderedStore = DataStoreService:GetOrderedDataStore("Leaderboard")
    
    local success = pcall(function()
        orderedStore:SetAsync("player_" .. player.UserId, score)
    end)
    
    return success
end

local function getTopPlayers(pageSize: number?): {{key: string, value: number}}
    pageSize = pageSize or 10
    local orderedStore = DataStoreService:GetOrderedDataStore("Leaderboard")
    
    local success, pages = pcall(function()
        return orderedStore:GetSortedAsync(false, pageSize)
    end)
    
    if not success then return {} end
    
    local data = pages:GetCurrentPage()
    local results = {}
    for _, entry in ipairs(data) do
        table.insert(results, {key = entry.key, value = entry.value})
    end
    return results
end

local function getPlayerRank(player: Player): number
    local orderedStore = DataStoreService:GetOrderedDataStore("Leaderboard")
    
    local success, pages = pcall(function()
        return orderedStore:GetSortedAsync(false, 1000)
    end)
    
    if not success then return 0 end
    
    local targetKey = "player_" .. player.UserId
    local rank = 0
    
    while true do
        local data = pages:GetCurrentPage()
        for i, entry in ipairs(data) do
            rank += 1
            if entry.key == targetKey then
                return rank
            end
        end
        
        if pages.IsFinished then break end
        pages:AdvanceToNextPageAsync()
    end
    
    return 0
end
```

## Data Versioning

```lua
local DATA_VERSION = 2

local function migrateData(oldData: {[string]: any}, fromVersion: number): {[string]: any}
    local data = TableUtils.deepCopy(oldData)
    data._version = DATA_VERSION
    
    if fromVersion < 2 then
        -- Migration from v1 to v2
        data.stats = data.stats or {}
        data.stats.playtime = data.stats.playtime or 0
        data.inventory = data.inventory or {}
    end
    
    return data
end

function PlayerDataService.Load(player: Player)
    -- ... acquire lock ...
    
    local data = safeGetAsync(dataStore, key)
    if data then
        if not data._version or data._version < DATA_VERSION then
            data = migrateData(data, data._version or 1)
        end
    else
        data = getDefaultData()
    end
    
    return data
end
```

## Rules of Thumb

1. **Prefer `UpdateAsync`** for atomic read-modify-write operations
2. **Version your store names** (e.g., "PlayerData_v2")
3. **Store only primitives and tables** (no Instances, functions, userdata)
4. **Autosave every 60-120 seconds** + on PlayerRemoving
5. **Use `BindToClose`** for server shutdown saves
6. **Consider ProfileService** for serious games (handles locking, retries, migrations)
7. **Session lock with GUID** + 30-minute stale timeout
8. **Exponential backoff** for retries

## References
- Client-server validation → `roblox_client_server`
- Secure networking → `roblox_networking`