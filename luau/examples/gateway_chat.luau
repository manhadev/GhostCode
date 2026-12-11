--!nocheck
--[[
    GhostCode gateway smoke test for Lune (Termux/Android).

    From the repo root:
        lune run luau/examples/gateway_chat.luau

    Make sure the Python gateway is running first:
        python python/run_ai.py --gateway --termux --port 8000
]]

local Gateway = require("../src/gateway_client")
local luneBackend = require("../src/hosts/lune/gateway_http")

Gateway.setHttpBackend(luneBackend)
Gateway.configure({
	baseUrl = "http://127.0.0.1:8000",
	model = "llama3.2:1b",
	temperature = 0.3,
	maxTokens = 512,
})

local health, healthError = Gateway.health()
if not health then
	warn("Gateway health check failed: " .. tostring(healthError))
	return
end
print(("Ollama: %s | models: %s"):format(
	tostring(health.ollama and health.ollama.running),
	tostring(health.ollama and health.ollama.models)
))

local models, modelsError = Gateway.listModels()
if not models then
	warn("Model list failed: " .. tostring(modelsError))
	return
end
print("Models: " .. table.concat(models, ", "))

local reply, chatError = Gateway.generate("Say hello in five words or fewer.")
if reply then
	print("GhostCode: " .. reply)
else
	warn("Chat failed: " .. tostring(chatError))
end