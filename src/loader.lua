local M = {}

local BASE_RAW = "https://raw.githubusercontent.com/manhadev/GhostCode/main/"
local CACHE = {}

local function resolveModuleScript(path)
	if not script or not script.Parent then
		return nil
	end
	local cur = script.Parent
	for part in string.gmatch(path, "[^/]+") do
		local name = string.gsub(part, "%.lua$", "")
		if name ~= "src" then
			cur = cur and cur:FindFirstChild(name)
		end
	end
	if cur and cur:IsA("ModuleScript") then
		return cur
	end
	return nil
end

local function compileSource(src, chunkName)
	local loader = loadstring
	if type(loader) ~= "function" and type(getgenv) == "function" then
		local okG, g = pcall(getgenv)
		if okG and type(g) == "table" then
			loader = g.loadstring
		end
	end
	if type(loader) ~= "function" then
		error("Cannot load module " .. chunkName .. ": loadstring unavailable", 0)
	end
	local fn, err = loader(src, "=" .. chunkName)
	if not fn then
		error("Syntax error in " .. chunkName .. ": " .. tostring(err), 0)
	end
	return fn()
end

function M.load(path, inlineRegistry)
	if CACHE[path] ~= nil then
		return CACHE[path]
	end
	if inlineRegistry and type(inlineRegistry[path]) == "function" then
		CACHE[path] = inlineRegistry[path]()
		return CACHE[path]
	end
	local ms = resolveModuleScript(path)
	if ms then
		CACHE[path] = require(ms)
		return CACHE[path]
	end
	if type(isfile) == "function" and type(readfile) == "function" and isfile(path) then
		local ok, src = pcall(readfile, path)
		if ok and type(src) == "string" then
			CACHE[path] = compileSource(src, path)
			return CACHE[path]
		end
	end
	local okHttp, src = pcall(function()
		return game:HttpGet(BASE_RAW .. path)
	end)
	if okHttp and type(src) == "string" and src ~= "" then
		CACHE[path] = compileSource(src, path)
		return CACHE[path]
	end
	error("Unable to load GhostCode module: " .. tostring(path), 0)
end

return M
