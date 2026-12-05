# VulnScanner Skill Reference

## Overview
The VulnScanner skill audits Roblox games for security vulnerabilities by analyzing RemoteEvents, DataStores, client-side authority, and instance configurations.

## Architecture

```lua
local VulnScanner = {}
VulnScanner.__index = VulnScanner

function VulnScanner.new(config: VulnScannerConfig?)
    local self = setmetatable({}, VulnScanner)
    self.config = config or {}
    self.findings = {}
    self.scanners = {}
    self.logger = Logger.new("VulnScanner")
    self:registerDefaultScanners()
    return self
end

function VulnScanner:registerDefaultScanners()
    self:registerScanner("remote_events", self.scanRemoteEvents)
    self:registerScanner("remote_functions", self.scanRemoteFunctions)
    self:registerScanner("datastores", self.scanDataStores)
    self:registerScanner("client_authority", self.scanClientAuthority)
    self:registerScanner("unprotected_uis", self.scanUnprotectedUIs)
    self:registerScanner("script_exposure", self.scanScriptExposure)
    self:registerScanner("permission_bypass", self.scanPermissionBypass)
end

function VulnScanner:registerScanner(name: string, fn: (self: VulnScanner) -> {Finding})
    self.scanners[name] = fn
end

function VulnScanner:scanAll(): {Finding}
    self.findings = {}
    self.logger:info("Starting full vulnerability scan...")
    
    for name, scanner in pairs(self.scanners) do
        self.logger:debug("Running scanner: " .. name)
        local success, results = pcall(scanner, self)
        if success then
            for _, finding in ipairs(results or {}) do
                table.insert(self.findings, finding)
            end
        else
            self.logger:error("Scanner " .. name .. " failed: " .. tostring(results))
        end
    end
    
    self.logger:info("Scan complete. Found " .. #self.findings .. " issues.")
    return self.findings
end

function VulnScanner:scanSingle(name: string): {Finding}
    local scanner = self.scanners[name]
    if not scanner then
        self.logger:warn("Unknown scanner: " .. name)
        return {}
    end
    
    local success, results = pcall(scanner, self)
    return success and results or {}
end
```

## Scanner Implementations

### 1. RemoteEvent Scanner

```lua
function VulnScanner:scanRemoteEvents(): {Finding}
    local findings = {}
    local remotes = InstanceSearch.findByClass(game, "RemoteEvent")
    
    for _, remote in ipairs(remotes) do
        local path = InstanceSearch.getPath(remote)
        
        -- Check for dangerous names
        local dangerousPatterns = {
            {"admin", "Admin command exposure"},
            {"give", "Item/currency giving"},
            {"set", "Property setting"},
            {"delete", "Deletion capability"},
            {"remove", "Removal capability"},
            {"ban", "Ban/kick capability"},
            {"kick", "Kick capability"},
            {"money", "Currency manipulation"},
            {"cash", "Currency manipulation"},
            {"gold", "Currency manipulation"},
            {"gem", "Currency manipulation"},
            {"coin", "Currency manipulation"},
            {"level", "Level manipulation"},
            {"xp", "XP manipulation"},
            {"exp", "XP manipulation"},
            {"stat", "Stat manipulation"},
            {"data", "Data manipulation"},
            {"save", "Save manipulation"},
            {"load", "Load manipulation"},
            {"trade", "Trade manipulation"},
            {"drop", "Item dropping"},
            {"pickup", "Item pickup"},
            {"craft", "Crafting manipulation"},
            {"upgrade", "Upgrade manipulation"},
            {"buy", "Purchase bypass"},
            {"purchase", "Purchase bypass"},
            {"unlock", "Unlock bypass"},
        }
        
        for _, pattern in ipairs(dangerousPatterns) do
            if path:lower():find(pattern[1]) then
                table.insert(findings, {
                    type = "DANGEROUS_REMOTE_NAME",
                    severity = "HIGH",
                    remote = path,
                    pattern = pattern[1],
                    description = pattern[2] .. " - Remote name suggests sensitive functionality",
                    recommendation = "Ensure server-side validation, rate limiting, and authorization checks"
                })
            end
        end
        
        -- Check for missing server-side connections
        local hasServerHandler = false
        -- Note: Can't directly check connections from client in all cases
        -- This is a heuristic based on naming and location
        
        if remote.Parent and remote.Parent.Name == "ReplicatedStorage" then
            -- Remotes in ReplicatedStorage are client-accessible by default
            table.insert(findings, {
                type = "REMOTE_IN_REPLICATED_STORAGE",
                severity = "MEDIUM",
                remote = path,
                description = "RemoteEvent in ReplicatedStorage - accessible to all clients",
                recommendation = "Verify server-side validation exists for all client-called remotes"
            })
        end
        
        -- Check for remotes in Workspace (unusual)
        if remote:IsDescendantOf(workspace) then
            table.insert(findings, {
                type = "REMOTE_IN_WORKSPACE",
                severity = "HIGH",
                remote = path,
                description = "RemoteEvent found in Workspace - unusual location",
                recommendation = "Move to ReplicatedStorage or ServerStorage; verify legitimacy"
            })
        end
    end
    
    return findings
end
```

### 2. RemoteFunction Scanner

```lua
function VulnScanner:scanRemoteFunctions(): {Finding}
    local findings = {}
    local remotes = InstanceSearch.findByClass(game, "RemoteFunction")
    
    for _, remote in ipairs(remotes) do
        local path = InstanceSearch.getPath(remote)
        
        -- RemoteFunctions are more dangerous (return values)
        table.insert(findings, {
            type = "REMOTE_FUNCTION_EXPOSED",
            severity = "HIGH",
            remote = path,
            description = "RemoteFunction accessible to clients - can return sensitive data",
            recommendation = "Implement strict server-side validation; consider if RemoteEvent suffices"
        })
        
        -- Check for data-returning patterns
        local dataPatterns = {"get", "fetch", "load", "retrieve", "read", "list", "find", "search"}
        for _, pattern in ipairs(dataPatterns) do
            if path:lower():find(pattern) then
                table.insert(findings, {
                    type = "DATA_RETURNING_REMOTE_FUNCTION",
                    severity = "CRITICAL",
                    remote = path,
                    pattern = pattern,
                    description = "RemoteFunction with data-returning name - potential info leak",
                    recommendation = "Add authorization checks; validate caller permissions; limit returned data"
                })
            end
        end
    end
    
    return findings
end
```

### 3. DataStore Scanner

```lua
function VulnScanner:scanDataStores(): {Finding}
    local findings = {}
    
    -- Scan for DataStore usage in scripts
    local scripts = InstanceSearch.findByClass(game, "Script")
    local localScripts = InstanceSearch.findByClass(game, "LocalScript")
    local moduleScripts = InstanceSearch.findByClass(game, "ModuleScript")
    local allScripts = {}
    for _, s in ipairs(scripts) do table.insert(allScripts, s) end
    for _, s in ipairs(localScripts) do table.insert(allScripts, s) end
    for _, s in ipairs(moduleScripts) do table.insert(allScripts, s) end
    
    for _, script in ipairs(allScripts) do
        if script.Source and script.Source ~= "" then
            local source = script.Source
            local path = InstanceSearch.getPath(script)
            
            -- Check for GetDataStore without scope
            if source:match("GetDataStore%s*%(%s*[\"'][^\"']+[\"']%s*%)") 
               and not source:match("GetDataStore%s*%(%s*[\"'][^\"']+[\"']%s*,%s*[\"']") then
                table.insert(findings, {
                    type = "DATASTORE_NO_SCOPE",
                    severity = "MEDIUM",
                    script = path,
                    description = "DataStore.GetDataStore called without scope parameter",
                    recommendation = "Use scoped DataStores: GetDataStore(name, scope) to isolate data"
                })
            end
            
            -- Check for client-controlled keys
            if source:match("GetAsync%s*%(%s*[^%)]*[\"']%s*%.%.%s*") 
               or source:match("SetAsync%s*%(%s*[^%)]*[\"']%s*%.%.%s*") then
                table.insert(findings, {
                    type = "DATASTORE_CLIENT_KEY",
                    severity = "HIGH",
                    script = path,
                    description = "DataStore key appears to use string concatenation - potential client control",
                    recommendation = "Use fixed server-side keys: 'prefix_' .. player.UserId"
                })
            end
            
            -- Check for missing validation on load
            if source:match("GetAsync") and not source:match("validate") 
               and not source:match("check") and not source:match("verify") then
                table.insert(findings, {
                    type = "DATASTORE_NO_VALIDATION",
                    severity = "MEDIUM",
                    script = path,
                    description = "DataStore.GetAsync used without apparent validation",
                    recommendation = "Validate all loaded data: type checks, range checks, structure validation"
                })
            end
            
            -- Check for UpdateAsync without proper conflict handling
            if source:match("UpdateAsync") and not source:match("return%s+old") then
                table.insert(findings, {
                    type = "DATASTORE_UPDATE_NO_CONFLICT",
                    severity = "LOW",
                    script = path,
                    description = "UpdateAsync may not handle conflicts properly",
                    recommendation = "Ensure transform function returns old value on conflict/invalid data"
                })
            end
        end
    end
    
    return findings
end
```

### 4. Client Authority Scanner

```lua
function VulnScanner:scanClientAuthority(): {Finding}
    local findings = {}
    
    -- Check for client-side physics control
    local scripts = InstanceSearch.findByClass(game, "LocalScript")
    for _, script in ipairs(scripts) do
        if script.Source then
            local source = script.Source
            local path = InstanceSearch.getPath(script)
            
            -- WalkSpeed/JumpPower modification
            if source:match("WalkSpeed%s*=") or source:match("JumpPower%s*=") or source:match("JumpHeight%s*=") then
                table.insert(findings, {
                    type = "CLIENT_PHYSICS_MODIFICATION",
                    severity = "HIGH",
                    script = path,
                    description = "LocalScript modifies Humanoid physics properties",
                    recommendation = "Physics should be server-authoritative; validate on server"
                })
            end
            
            -- Gravity modification
            if source:match("workspace%.Gravity%s*=") or source:match("Gravity%s*=") then
                table.insert(findings, {
                    type = "CLIENT_GRAVITY_MODIFICATION",
                    severity = "HIGH",
                    script = path,
                    description = "LocalScript modifies workspace.Gravity",
                    recommendation = "Gravity should only be changed server-side"
                })
            end
            
            -- CanCollide manipulation
            if source:match("CanCollide%s*=%s*false") then
                table.insert(findings, {
                    type = "CLIENT_NOCLIP",
                    severity = "HIGH",
                    script = path,
                    description = "LocalScript disables CanCollide - potential noclip",
                    recommendation = "Collision should be server-authoritative"
                })
            end
            
            -- Anchored manipulation
            if source:match("Anchored%s*=%s*true") or source:match("Anchored%s*=%s*false") then
                table.insert(findings, {
                    type = "CLIENT_ANCHORED_MODIFICATION",
                    severity = "MEDIUM",
                    script = path,
                    description = "LocalScript modifies Anchored property",
                    recommendation = "Verify this is intentional (e.g., local visual effects only)"
                })
            end
            
            -- Currency/Inventory direct manipulation
            if source:match("leaderstats") and (source:match("%.Value%s*=") or source:match("%.Value%s*%+=")) then
                table.insert(findings, {
                    type = "CLIENT_CURRENCY_MODIFICATION",
                    severity = "CRITICAL",
                    script = path,
                    description = "LocalScript directly modifies leaderstats values",
                    recommendation = "Currency must be server-authoritative; use RemoteEvents for requests"
                })
            end
        end
    end
    
    -- Check for client-side tools with server effects
    local tools = InstanceSearch.findByClass(game, "Tool")
    for _, tool in ipairs(tools) do
        local scripts = tool:GetDescendants()
        for _, script in ipairs(scripts) do
            if script:IsA("LocalScript") and script.Source then
                if script.Source:match("FireServer") or script.Source:match("InvokeServer") then
                    local path = InstanceSearch.getPath(script)
                    table.insert(findings, {
                        type = "TOOL_CLIENT_TO_SERVER",
                        severity = "MEDIUM",
                        script = path,
                        tool = tool.Name,
                        description = "Tool LocalScript fires server remotes - verify validation",
                        recommendation = "Ensure server validates tool ownership, cooldowns, and effects"
                    })
                end
            end
        end
    end
    
    return findings
end
```

### 5. Unprotected UI Scanner

```lua
function VulnScanner:scanUnprotectedUIs(): {Finding}
    local findings = {}
    
    -- Find admin/debug UIs
    local guis = InstanceSearch.findByClass(game, "ScreenGui")
    for _, gui in ipairs(guis) do
        local name = gui.Name:lower()
        local path = InstanceSearch.getPath(gui)
        
        local suspiciousNames = {"admin", "debug", "dev", "console", "command", "exploit", "hack", "mod", "owner", "god", "test"}
        for _, sus in ipairs(suspiciousNames) do
            if name:find(sus) then
                table.insert(findings, {
                    type = "SUSPICIOUS_UI_NAME",
                    severity = "MEDIUM",
                    gui = path,
                    name = gui.Name,
                    pattern = sus,
                    description = "ScreenGui with suspicious name: " .. gui.Name,
                    recommendation = "Verify this UI is properly protected (player checks, rank checks)"
                })
            end
        end
        
        -- Check for TextBoxes that execute code
        local textBoxes = InstanceSearch.findByClass(gui, "TextBox")
        for _, tb in ipairs(textBoxes) do
            if tb.ClearTextOnFocus == false or tb.MultiLine then
                table.insert(findings, {
                    type = "POTENTIAL_COMMAND_INPUT",
                    severity = "LOW",
                    gui = path,
                    textbox = tb.Name,
                    description = "TextBox with ClearTextOnFocus=false or MultiLine - potential command input",
                    recommendation = "Ensure any command execution has proper authorization"
                })
            end
        end
    end
    
    return findings
end
```

### 6. Script Exposure Scanner

```lua
function VulnScanner:scanScriptExposure(): {Finding}
    local findings = {}
    
    -- LocalScripts in ReplicatedStorage (visible to clients)
    local replicatedStorage = game:GetService("ReplicatedStorage")
    local localScripts = InstanceSearch.findByClass(replicatedStorage, "LocalScript")
    
    for _, script in ipairs(localScripts) do
        local path = InstanceSearch.getPath(script)
        table.insert(findings, {
            type = "LOCALSCRIPT_IN_REPLICATED_STORAGE",
            severity = "LOW",
            script = path,
            description = "LocalScript in ReplicatedStorage - source visible to exploiters",
            recommendation = "Move sensitive logic to ServerScriptService; keep only UI/client logic here"
        })
    end
    
    -- ModuleScripts with sensitive data
    local moduleScripts = InstanceSearch.findByClass(game, "ModuleScript")
    for _, script in ipairs(moduleScripts) do
        if script.Source then
            local source = script.Source
            local path = InstanceSearch.getPath(script)
            
            -- Check for hardcoded secrets
            local secretPatterns = {
                {"api[_-]?key", "API key"},
                {"secret", "Secret"},
                {"token", "Token"},
                {"password", "Password"},
                {"webhook", "Webhook URL"},
                {"discord", "Discord webhook"},
            }
            
            for _, pattern in ipairs(secretPatterns) do
                if source:lower():find(pattern[1]) then
                    table.insert(findings, {
                        type = "HARDCODED_SECRET",
                        severity = "CRITICAL",
                        script = path,
                        pattern = pattern[1],
                        description = "Possible hardcoded " .. pattern[2] .. " in ModuleScript",
                        recommendation = "Never hardcode secrets; use environment variables or secure storage"
                    })
                end
            end
        end
    end
    
    return findings
end
```

### 7. Permission Bypass Scanner

```lua
function VulnScanner:scanPermissionBypass(): {Finding}
    local findings = {}
    
    local scripts = InstanceSearch.findByClass(game, "Script")
    local localScripts = InstanceSearch.findByClass(game, "LocalScript")
    local allScripts = {}
    for _, s in ipairs(scripts) do table.insert(allScripts, s) end
    for _, s in ipairs(localScripts) do table.insert(allScripts, s) end
    
    for _, script in ipairs(allScripts) do
        if script.Source then
            local source = script.Source
            local path = InstanceSearch.getPath(script)
            
            -- Check for GetRankInGroup only on client
            if script:IsA("LocalScript") and source:match("GetRankInGroup") then
                table.insert(findings, {
                    type = "CLIENT_SIDE_RANK_CHECK",
                    severity = "HIGH",
                    script = path,
                    description = "LocalScript uses GetRankInGroup for permissions",
                    recommendation = "Rank checks must be done server-side; client can spoof"
                })
            end
            
            -- Check for TeamColor/Team checks only on client
            if script:IsA("LocalScript") and (source:match("TeamColor") or source:match("%.Team%s*==")) then
                table.insert(findings, {
                    type = "CLIENT_SIDE_TEAM_CHECK",
                    severity = "MEDIUM",
                    script = path,
                    description = "LocalScript uses Team/TeamColor for permissions",
                    recommendation = "Team checks should be verified server-side"
                })
            end
            
            -- Check for UserId checks only on client
            if script:IsA("LocalScript") and source:match("UserId%s*==") then
                table.insert(findings, {
                    type = "CLIENT_SIDE_USERID_CHECK",
                    severity = "MEDIUM",
                    script = path,
                    description = "LocalScript checks UserId for permissions",
                    recommendation = "UserId checks can be spoofed; verify server-side"
                })
            end
            
            -- Check for missing server validation in RemoteEvent handlers
            if script:IsA("Script") and source:match("OnServerEvent") then
                -- Look for validation patterns
                local hasValidation = source:match("if%s+") or source:match("assert") or source:match("type%s*%(") or source:match("tonumber") or source:match("math%.clamp")
                if not hasValidation then
                    table.insert(findings, {
                        type = "MISSING_REMOTE_VALIDATION",
                        severity = "HIGH",
                        script = path,
                        description = "RemoteEvent handler lacks apparent input validation",
                        recommendation = "Add type checking, range validation, and authorization checks"
                    })
                end
            end
        end
    end
    
    return findings
end
```

## Finding Management

```lua
function VulnScanner:getFindings(severity: string?): {Finding}
    if not severity then return self.findings end
    
    local filtered = {}
    for _, finding in ipairs(self.findings) do
        if finding.severity == severity then
            table.insert(filtered, finding)
        end
    end
    return filtered
end

function VulnScanner:getCriticalFindings(): {Finding}
    return self:getFindings("CRITICAL")
end

function VulnScanner:getHighFindings(): {Finding}
    return self:getFindings("HIGH")
end

function VulnScanner:exportReport(format: "json" | "lua" | "markdown" | "html"?): string
    format = format or "markdown"
    
    if format == "json" then
        return JSON.encode(self.findings)
    elseif format == "lua" then
        return "return " .. Serialize.toString(self.findings)
    elseif format == "markdown" then
        return self:generateMarkdownReport()
    elseif format == "html" then
        return self:generateHTMLReport()
    end
end

function VulnScanner:generateMarkdownReport(): string
    local lines = {
        "# Vulnerability Scan Report",
        "",
        "**Scan Time:** " .. os.date("%Y-%m-%d %H:%M:%S"),
        "**Total Findings:** " .. #self.findings,
        "**Critical:** " .. #self:getCriticalFindings(),
        "**High:** " .. #self:getHighFindings(),
        "**Medium:** " .. #self:getFindings("MEDIUM"),
        "**Low:** " .. #self:getFindings("LOW"),
        "",
        "---",
        ""
    }
    
    -- Group by severity
    local severities = {"CRITICAL", "HIGH", "MEDIUM", "LOW"}
    for _, sev in ipairs(severities) do
        local findings = self:getFindings(sev)
        if #findings > 0 then
            table.insert(lines, "## " .. sev .. " (" .. #findings .. ")")
            table.insert(lines, "")
            
            for i, finding in ipairs(findings) do
                table.insert(lines, "### " .. i .. ". " .. finding.type)
                table.insert(lines, "")
                table.insert(lines, "**Description:** " .. finding.description)
                table.insert(lines, "**Recommendation:** " .. (finding.recommendation or "N/A"))
                
                for k, v in pairs(finding) do
                    if k ~= "type" and k ~= "severity" and k ~= "description" and k ~= "recommendation" then
                        table.insert(lines, "**" .. k .. ":** " .. tostring(v))
                    end
                end
                table.insert(lines, "")
                table.insert(lines, "---")
                table.insert(lines, "")
            end
        end
    end
    
    return table.concat(lines, "\n")
end

function VulnScanner:generateHTMLReport(): string
    -- HTML report generation for UI display
    return "<html>...</html>"
end
```

## Auto-Remediation Helpers

```lua
function VulnScanner:generateFixes(): {Fix}
    local fixes = {}
    
    for _, finding in ipairs(self.findings) do
        if finding.type == "DANGEROUS_REMOTE_NAME" then
            table.insert(fixes, {
                finding = finding,
                action = "ADD_VALIDATION",
                code = [[
-- Add to RemoteEvent handler:
RemoteEvent.OnServerEvent:Connect(function(player, ...)
    -- 1. Type validation
    local args = {...}
    if not validateTypes(args, expectedSchema) then return end
    
    -- 2. Range validation
    if not validateRanges(args) then return end
    
    -- 3. Authorization
    if not playerHasPermission(player, "action_name") then return end
    
    -- 4. Rate limiting
    if not rateLimiter:check(player, "action_name") then return end
    
    -- 5. Process request
    processAction(player, args)
end)
]]
            })
        elseif finding.type == "CLIENT_CURRENCY_MODIFICATION" then
            table.insert(fixes, {
                finding = finding,
                action = "MOVE_TO_SERVER",
                code = [[
-- Server-side currency management:
local function addMoney(player, amount)
    if not validateAmount(amount) then return end
    player.leaderstats.Money.Value += amount
end

-- Client requests via RemoteEvent:
RemoteEvent.OnServerEvent:Connect(function(player, action, amount)
    if action == "addMoney" then
        addMoney(player, amount)
    end
end)
]]
            })
        end
    end
    
    return fixes
end
```

## Integration with RemoteSpy

```lua
function VulnScanner:integrateRemoteSpy(remoteSpy: RemoteSpy)
    remoteSpy:on("log", function(entry)
        self:analyzeRemoteCall(entry)
    end)
end

function VulnScanner:analyzeRemoteCall(entry: LogEntry)
    -- Real-time analysis of remote calls
    local suspicious = false
    local reasons = {}
    
    -- Check for unusual arg patterns
    for _, arg in ipairs(entry.args) do
        if type(arg) == "number" and (arg > 1000000 or arg < -1000000) then
            suspicious = true
            table.insert(reasons, "Large numeric value: " .. tostring(arg))
        end
        if type(arg) == "string" and #arg > 1000 then
            suspicious = true
            table.insert(reasons, "Large string argument (" .. #arg .. " chars)")
        end
    end
    
    -- Check for rapid fire
    -- (Would need timing analysis)
    
    if suspicious then
        table.insert(self.findings, {
            type = "SUSPICIOUS_REMOTE_CALL",
            severity = "MEDIUM",
            remote = entry.remote,
            timestamp = entry.timestamp,
            reasons = reasons,
            args = entry.args,
            description = "RemoteSpy detected suspicious call pattern",
            recommendation = "Review remote handler for validation gaps"
        })
    end
end
```

## Configuration

```lua
type VulnScannerConfig = {
    scanInterval: number?,           -- Auto-scan interval (seconds)
    autoScan: boolean?,              -- Enable automatic scanning
    severityThreshold: string?,      -- Minimum severity to report
    excludedPaths: {string}?,        -- Paths to exclude from scanning
    customScanners: {Scanner}?,      -- Additional custom scanners
    outputFormat: "json" | "lua" | "markdown" | "html"?,
    outputPath: string?              -- File path for auto-export
}

type Scanner = (self: VulnScanner) -> {Finding}

type Finding = {
    type: string,
    severity: "CRITICAL" | "HIGH" | "MEDIUM" | "LOW",
    description: string,
    recommendation: string,
    [string]: any  -- Additional context fields
}

type Fix = {
    finding: Finding,
    action: string,
    code: string
}
```

## Usage Example

```lua
local VulnScanner = require(path.to.VulnScanner)

local scanner = VulnScanner.new({
    autoScan = true,
    scanInterval = 300,  -- Every 5 minutes
    severityThreshold = "MEDIUM"
})

-- Run full scan
local findings = scanner:scanAll()

-- Get critical issues
local critical = scanner:getCriticalFindings()
for _, finding in ipairs(critical) do
    print("CRITICAL:", finding.type, "-", finding.description)
end

-- Export report
local report = scanner:exportReport("markdown")
writefile("vuln_report.md", report)

-- Get auto-fixes
local fixes = scanner:generateFixes()
for _, fix in ipairs(fixes) do
    print("Fix for", fix.finding.type, ":", fix.action)
    print(fix.code)
end

-- Integrate with RemoteSpy
local RemoteSpy = require(path.to.RemoteSpy)
local spy = RemoteSpy.new()
scanner:integrateRemoteSpy(spy)
spy:start()

-- Custom scanner
scanner:registerScanner("custom_check", function(self)
    local findings = {}
    -- Custom logic
    return findings
end)
```