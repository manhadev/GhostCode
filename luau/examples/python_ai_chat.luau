--!nocheck
--[[
    GhostCode local Python assistant smoke test for Lune (Termux/Android).

    Start the Python server first (from the repo root):
        python python/run_ai.py --serve --port 8765

    Then, from the repo root:
        lune run luau/examples/python_ai_chat.luau
]]

local Gateway = require("../src/gateway_client")
local luneBackend = require("../src/hosts/lune/gateway_http")

Gateway.setHttpBackend(luneBackend)
Gateway.configure({
    baseUrl = "http://127.0.0.1:8765",
    model = "llama3.2:1b",
    temperature = 0.3,
    maxTokens = 512,
})

local health, healthError = Gateway.health()
if not health then
    warn("health failed: " .. tostring(healthError))
    return
end

print("models: " .. table.concat(health.ollama.models, ", "))

local reply, chatError = Gateway.generate("Escreva uma funcao Luau que cria um sign com o texto Hello.")
if reply then
    print("GhostCode: " .. reply)
else
    warn("chat failed: " .. tostring(chatError))
end