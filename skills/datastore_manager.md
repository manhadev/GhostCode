# DataStoreManager Skill Reference

## Overview
The DataStoreManager skill provides a robust wrapper around Roblox's DataStoreService with caching, validation, migration, and backup capabilities.

## Architecture

```lua
local DataStoreManager = {}
DataStoreManager.__index = DataStoreManager

function DataStoreManager.new(config: DataStoreManagerConfig?)
    local self = setmetatable({}, DataStoreManager)
    self.config = config or {}
    self.dataStores = {}
    self.cache = {}
    self.pendingWrites = {}
    self.logger = Logger.new("DataStoreManager")
    return self
end

function DataStoreManager:getDataStore(name: string, scope: string?): DataStoreWrapper
    local key = name .. ":" .. (scope or "global")
    if not self.dataStores[key] then
        self.dataStores[key] = DataStoreWrapper.new(name, scope, self.config)
    end
    return self.dataStores[key]
end
```

## DataStore Wrapper

```lua
local DataStoreWrapper = {}
DataStoreWrapper.__index = DataStoreWrapper

function DataStoreWrapper.new(name: string, scope: string?, config: DataStoreManagerConfig?)
    local self = setmetatable({}, DataStoreWrapper)
    self.name = name
    self.scope = scope or "global"
    self.config = config or {}
    self.dataStore = game:GetService("DataStoreService"):GetDataStore(name, scope)
    self.cache = {}
    self.cacheTTL = config.cacheTTL or 60
    self.validator = config.validator
    self.migrator = config.migrator
    self.logger = Logger.new("DataStore:" .. name)
    return self
end

function DataStoreWrapper:get(key: string, useCache: boolean?): DataStoreResult
    useCache = useCache ~= false
    local cacheKey = self:getCacheKey(key)
    
    -- Check cache
    if useCache and self.cache[cacheKey] and tick() - self.cache[cacheKey].timestamp < self.cacheTTL then
        return {success = true, value = self.cache[cacheKey].value, cached = true}
    end
    
    -- Fetch from DataStore
    local success, value = pcall(function()
        return self.dataStore:GetAsync(key)
    end)
    
    if not success then
        self.logger:error("GetAsync failed for %s: %s", key, value)
        return {success = false, error = value}
    end
    
    -- Validate
    if self.validator and not self.validator(value) then
        self.logger:warn("Validation failed for %s, using default", key)
        value = self:getDefaultValue(key)
    end
    
    -- Migrate if needed
    if self.migrator then
        value = self.migrator(value, key)
    end
    
    -- Cache
    self.cache[cacheKey] = {value = value, timestamp = tick()}
    
    return {success = true, value = value, cached = false}
end

function DataStoreWrapper:set(key: string, value: any, options: DataStoreSetOptions?): DataStoreResult
    -- Validate before write
    if self.validator and not self.validator(value) then
        return {success = false, error = "Validation failed"}
    end
    
    local success, err = pcall(function()
        self.dataStore:SetAsync(key, value, options)
    end)
    
    if not success then
        self.logger:error("SetAsync failed for %s: %s", key, err)
        return {success = false, error = err}
    end
    
    -- Update cache
    self.cache[self:getCacheKey(key)] = {value = value, timestamp = tick()}
    
    return {success = true}
end

function DataStoreWrapper:update(key: string, transform: (oldValue: any) -> any, options: DataStoreUpdateOptions?): DataStoreResult
    local success, value = pcall(function()
        return self.dataStore:UpdateAsync(key, transform, options)
    end)
    
    if not success then
        self.logger:error("UpdateAsync failed for %s: %s", key, value)
        return {success = false, error = value}
    end
    
    -- Update cache
    self.cache[self:getCacheKey(key)] = {value = value, timestamp = tick()}
    
    return {success = true, value = value}
end

function DataStoreWrapper:increment(key: string, delta: number, options: DataStoreIncrementOptions?): DataStoreResult
    local success, value = pcall(function()
        return self.dataStore:IncrementAsync(key, delta, options)
    end)
    
    if not success then
        self.logger:error("IncrementAsync failed for %s: %s", key, value)
        return {success = false, error = value}
    end
    
    self.cache[self:getCacheKey(key)] = {value = value, timestamp = tick()}
    
    return {success = true, value = value}
end

function DataStoreWrapper:remove(key: string, options: DataStoreRemoveOptions?): DataStoreResult
    local success, err = pcall(function()
        self.dataStore:RemoveAsync(key, options)
    end)
    
    if not success then
        self.logger:error("RemoveAsync failed for %s: %s", key, err)
        return {success = false, error = err}
    end
    
    self.cache[self:getCacheKey(key)] = nil
    
    return {success = true}
end

function DataStoreWrapper:getVersionHistory(key: string, pageSize: number?): DataStoreVersionPages
    return self.dataStore:GetVersionAsync(key, pageSize or 10)
end

function DataStoreWrapper:restoreVersion(key: string, versionId: string): DataStoreResult
    local success, value = pcall(function()
        return self.dataStore:RestoreAsync(key, versionId)
    end)
    
    if not success then
        return {success = false, error = value}
    end
    
    self.cache[self:getCacheKey(key)] = {value = value, timestamp = tick()}
    return {success = true, value = value}
end

function DataStoreWrapper:getCacheKey(key: string): string
    return self.name .. ":" .. self.scope .. ":" .. key
end

function DataStoreWrapper:getDefaultValue(key: string): any
    return self.config.defaultValues and self.config.defaultValues[key]
end

function DataStoreWrapper:clearCache(key: string?)
    if key then
        self.cache[self:getCacheKey(key)] = nil
    else
        self.cache = {}
    end
end
```

## Player Data Management

```lua
function DataStoreManager:createPlayerStore(player: Player, profileTemplate: PlayerProfile): PlayerDataStore
    local wrapper = self:getDataStore("PlayerData", "v1")
    
    return PlayerDataStore.new(wrapper, player, profileTemplate)
end

local PlayerDataStore = {}
PlayerDataStore.__index = PlayerDataStore

function PlayerDataStore.new(wrapper: DataStoreWrapper, player: Player, template: PlayerProfile)
    local self = setmetatable({}, PlayerDataStore)
    self.wrapper = wrapper
    self.player = player
    self.key = "player_" .. player.UserId
    self.template = template
    self.profile = nil
    self.dirty = false
    self.autoSaveInterval = 30
    return self
end

function PlayerDataStore:load(): PlayerProfile
    local result = self.wrapper:get(self.key)
    
    if result.success and result.value then
        self.profile = self:mergeWithTemplate(result.value)
    else
        self.profile = self:getDefaultProfile()
        self:save() -- Create initial
    end
    
    -- Start auto-save
    self:startAutoSave()
    
    return self.profile
end

function PlayerDataStore:getDefaultProfile(): PlayerProfile
    local profile = {}
    for k, v in pairs(self.template) do
        profile[k] = type(v) == "table" and TableUtils.deepCopy(v) or v
    end
    profile._meta = {
        created = tick(),
        lastSave = tick(),
        version = 1
    }
    return profile
end

function PlayerDataStore:mergeWithTemplate(data: any): PlayerProfile
    local profile = self:getDefaultProfile()
    if type(data) == "table" then
        for k, v in pairs(data) do
            if k ~= "_meta" then
                profile[k] = v
            end
        end
        -- Preserve meta
        if data._meta then
            profile._meta = data._meta
        end
    end
    return profile
end

function PlayerDataStore:get(path: string): any
    if not self.profile then return nil end
    return TableUtils.getByPath(self.profile, path)
end

function PlayerDataStore:set(path: string, value: any)
    if not self.profile then return end
    TableUtils.setByPath(self.profile, path, value)
    self.dirty = true
end

function PlayerDataStore:increment(path: string, delta: number): number
    local current = self:get(path) or 0
    local new = current + delta
    self:set(path, new)
    return new
end

function PlayerDataStore:save(): boolean
    if not self.profile or not self.dirty then return true end
    
    self.profile._meta.lastSave = tick()
    self.profile._meta.version = (self.profile._meta.version or 0) + 1
    
    local result = self.wrapper:set(self.key, self.profile)
    
    if result.success then
        self.dirty = false
        return true
    end
    return false
end

function PlayerDataStore:startAutoSave()
    task.spawn(function()
        while self.player and self.player.Parent do
            task.wait(self.autoSaveInterval)
            if self.dirty then
                self:save()
            end
        end
    end)
end

function PlayerDataStore:onPlayerRemoving()
    self:save()
end
```

## Ordered DataStore (Leaderboards)

```lua
function DataStoreManager:getOrderedDataStore(name: string, scope: string?): OrderedDataStoreWrapper
    local key = name .. ":" .. (scope or "global")
    if not self.dataStores[key] then
        self.dataStores[key] = OrderedDataStoreWrapper.new(name, scope, self.config)
    end
    return self.dataStores[key]
end

local OrderedDataStoreWrapper = {}
OrderedDataStoreWrapper.__index = OrderedDataStoreWrapper

function OrderedDataStoreWrapper.new(name: string, scope: string?, config: DataStoreManagerConfig?)
    local self = setmetatable({}, OrderedDataStoreWrapper)
    self.name = name
    self.scope = scope or "global"
    self.dataStore = game:GetService("DataStoreService"):GetOrderedDataStore(name, scope)
    self.logger = Logger.new("OrderedDataStore:" .. name)
    return self
end

function OrderedDataStoreWrapper:set(key: string, score: number): DataStoreResult
    local success, err = pcall(function()
        self.dataStore:SetAsync(key, score)
    end)
    
    if not success then
        self.logger:error("SetAsync failed: %s", err)
        return {success = false, error = err}
    end
    return {success = true}
end

function OrderedDataStoreWrapper:increment(key: string, delta: number): DataStoreResult
    local success, value = pcall(function()
        return self.dataStore:IncrementAsync(key, delta)
    end)
    
    if not success then
        return {success = false, error = value}
    end
    return {success = true, value = value}
end

function OrderedDataStoreWrapper:getTop(pageSize: number?, minValue: number?, maxValue: number?): {{key: string, value: number}}
    local pages = self.dataStore:GetSortedAsync(false, pageSize or 10, minValue, maxValue)
    local data = pages:GetCurrentPage()
    local results = {}
    for _, entry in ipairs(data) do
        table.insert(results, {key = entry.key, value = entry.value})
    end
    return results
end

function OrderedDataStoreWrapper:getBottom(pageSize: number?, minValue: number?, maxValue: number?): {{key: string, value: number}}
    local pages = self.dataStore:GetSortedAsync(true, pageSize or 10, minValue, maxValue)
    local data = pages:GetCurrentPage()
    local results = {}
    for _, entry in ipairs(data) do
        table.insert(results, {key = entry.key, value = entry.value})
    end
    return results
end
```

## Backup & Migration

```lua
function DataStoreManager:backupDataStore(name: string, scope: string?, backupName: string?): BackupResult
    local source = game:GetService("DataStoreService"):GetDataStore(name, scope)
    local backup = game:GetService("DataStoreService"):GetDataStore(backupName or (name .. "_backup"), scope)
    
    local pages = source:ListDataStoresAsync()
    local backedUp = 0
    local failed = 0
    
    while true do
        local items = pages:GetCurrentPage()
        for _, item in ipairs(items) do
            local success, value = pcall(function()
                return source:GetAsync(item.Key)
            end)
            if success then
                local setSuccess = pcall(function()
                    backup:SetAsync(item.Key, value)
                end)
                if setSuccess then
                    backedUp += 1
                else
                    failed += 1
                end
            else
                failed += 1
            end
        end
        
        if pages.IsFinished then break end
        pages:AdvanceToNextPageAsync()
    end
    
    return {backedUp = backedUp, failed = failed}
end

function DataStoreManager:migrateDataStore(fromName: string, toName: string, scope: string?, transform: (key: string, value: any) -> any?): MigrationResult
    local source = game:GetService("DataStoreService"):GetDataStore(fromName, scope)
    local target = game:GetService("DataStoreService"):GetDataStore(toName, scope)
    
    local pages = source:ListDataStoresAsync()
    local migrated = 0
    local failed = 0
    local transformed = 0
    
    while true do
        local items = pages:GetCurrentPage()
        for _, item in ipairs(items) do
            local success, value = pcall(function()
                return source:GetAsync(item.Key)
            end)
            
            if success then
                local newValue = value
                if transform then
                    local transformSuccess, result = pcall(transform, item.Key, value)
                    if transformSuccess then
                        newValue = result
                        transformed += 1
                    end
                end
                
                local setSuccess = pcall(function()
                    target:SetAsync(item.Key, newValue)
                end)
                
                if setSuccess then
                    migrated += 1
                else
                    failed += 1
                end
            else
                failed += 1
            end
        end
        
        if pages.IsFinished then break end
        pages:AdvanceToNextPageAsync()
    end
    
    return {migrated = migrated, failed = failed, transformed = transformed}
end
```

## Table Utilities

```lua
local TableUtils = {}

function TableUtils.deepCopy(tbl: {[string]: any}): {[string]: any}
    local copy = {}
    for k, v in pairs(tbl) do
        if type(v) == "table" then
            copy[k] = TableUtils.deepCopy(v)
        else
            copy[k] = v
        end
    end
    return copy
end

function TableUtils.getByPath(tbl: {[string]: any}, path: string): any
    local current = tbl
    for part in path:gmatch("[^%.]+") do
        if type(current) == "table" then
            current = current[part]
        else
            return nil
        end
    end
    return current
end

function TableUtils.setByPath(tbl: {[string]: any}, path: string, value: any)
    local parts = {}
    for part in path:gmatch("[^%.]+") do
        table.insert(parts, part)
    end
    
    local current = tbl
    for i = 1, #parts - 1 do
        local part = parts[i]
        if type(current[part]) ~= "table" then
            current[part] = {}
        end
        current = current[part]
    end
    current[parts[#parts]] = value
end
```

## Configuration

```lua
type DataStoreManagerConfig = {
    cacheTTL: number?,
    validator: (value: any) -> boolean?,
    migrator: (value: any, key: string) -> any?,
    defaultValues: {[string]: any}?
}

type DataStoreWrapper = {
    get: (key: string, useCache: boolean?) -> DataStoreResult,
    set: (key: string, value: any, options: DataStoreSetOptions?) -> DataStoreResult,
    update: (key: string, transform: (oldValue: any) -> any, options: DataStoreUpdateOptions?) -> DataStoreResult,
    increment: (key: string, delta: number, options: DataStoreIncrementOptions?) -> DataStoreResult,
    remove: (key: string, options: DataStoreRemoveOptions?) -> DataStoreResult,
    getVersionHistory: (key: string, pageSize: number?) -> DataStoreVersionPages,
    restoreVersion: (key: string, versionId: string) -> DataStoreResult,
    clearCache: (key: string?) -> ()
}

type OrderedDataStoreWrapper = {
    set: (key: string, score: number) -> DataStoreResult,
    increment: (key: string, delta: number) -> DataStoreResult,
    getTop: (pageSize: number?, minValue: number?, maxValue: number?) -> {{key: string, value: number}},
    getBottom: (pageSize: number?, minValue: number?, maxValue: number?) -> {{key: string, value: number}}
}

type PlayerDataStore = {
    load: () -> PlayerProfile,
    get: (path: string) -> any,
    set: (path: string, value: any) -> (),
    increment: (path: string, delta: number) -> number,
    save: () -> boolean,
    onPlayerRemoving: () -> ()
}

type PlayerProfile = {
    [string]: any,
    _meta: {created: number, lastSave: number, version: number}
}

type DataStoreResult = {
    success: boolean,
    value: any?,
    error: string?,
    cached: boolean?
}

type DataStoreSetOptions = {
    metadata: {[string]: any}?
}

type DataStoreUpdateOptions = {
    metadata: {[string]: any}?
}

type DataStoreIncrementOptions = {
    metadata: {[string]: any}?
}

type DataStoreRemoveOptions = {
    metadata: {[string]: any}?
}

type BackupResult = {
    backedUp: number,
    failed: number
}

type MigrationResult = {
    migrated: number,
    failed: number,
    transformed: number
}
```

## Usage Example

```lua
local DataStoreManager = require(path.to.DataStoreManager)

local manager = DataStoreManager.new({
    cacheTTL = 60,
    validator = function(value)
        return type(value) == "table"
    end,
    migrator = function(value, key)
        -- Add version field if missing
        if type(value) == "table" and not value._version then
            value._version = 1
        end
        return value
    end
})

-- Player data
local Players = game:GetService("Players")
Players.PlayerAdded:Connect(function(player)
    local profile = manager:createPlayerStore(player, {
        money = 0,
        level = 1,
        inventory = {},
        stats = {wins = 0, losses = 0},
        settings = {music = true, sfx = true}
    }):load()
    
    -- Use profile
    print("Loaded profile for", player.Name, profile.money)
    
    -- Modify
    profile:set("money", 100)
    profile:increment("stats.wins", 1)
    
    player.Destroying:Connect(function()
        profile:onPlayerRemoving()
    end)
end)

-- Leaderboard
local leaderboard = manager:getOrderedDataStore("Leaderboard")
leaderboard:set("player_12345", 1500)

local top10 = leaderboard:getTop(10)
for i, entry in ipairs(top10) do
    print(i, entry.key, entry.value)
end

-- Backup
local backup = manager:backupDataStore("PlayerData", "v1", "PlayerData_backup")
print("Backed up:", backup.backedUp, "Failed:", backup.failed)

-- Migration
local migration = manager:migrateDataStore("PlayerData", "PlayerData_v2", "v1", function(key, value)
    if type(value) == "table" then
        value._version = 2
        value.migratedAt = tick()
    end
    return value
end)
print("Migrated:", migration.migrated)
```