--!nocheck
-- GhostCode Helper Center example.
-- Edit the CONFIG text, start the Python gateway, then run this script.
-- You do not need to edit the GhostCode source.

local CONFIG = {
	task = "make a sign at the spawn that says Open, with white text on a dark frame",
	baseUrl = "http://127.0.0.1:8765",
	model = "llama3.2:1b",
	token = "",
}

local SOURCE = "https://raw.githubusercontent.com/manhadev/GhostCode/main/luau/src/helper_center_client.lua"

local ok, loader = pcall(loadstring, game:HttpGet(SOURCE))
if not ok or type(loader) ~= "function" then
	warn("Could not load GhostCode Helper Center. Check loadstring/HttpService permissions.")
	return
end

local helper = loader()
local reply, err = helper:run(CONFIG)
if reply then
	print("GhostCode says: " .. reply)
else
	warn("GhostCode error: " .. tostring(err))
end