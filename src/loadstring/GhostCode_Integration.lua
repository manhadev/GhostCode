--[[
	GhostCode – Integração do Intent Classifier (sub-repo parameter)
	Carrega via raw do GitHub:
	  https://raw.githubusercontent.com/manhadev/GhostCode/main/parameter/
	Usa o vocabulário para feature extraction e classifica a intenção do usuário.
	Dá um pequeno empurrão na rede neural (Ai) quando a intenção for relevante.
]]

local Intent = {}
Intent.Enabled = true
Intent.BaseUrl = "https://raw.githubusercontent.com/manhadev/GhostCode/main/parameter/"
Intent.Ready = false
Intent.LastError = nil

-- Classes (README do sub-repo)
Intent.Classes = {
	[0] = "gerar_codigo",
	[1] = "explicar_codigo",
	[2] = "corrigir_erro",
	[3] = "otimizar",
	[4] = "conceitos",
	[5] = "exemplo",
	[6] = "conversa",
	[7] = "ensinar",
}

-- Dimensões do README (MLP original de intenção)
Intent.InputDim  = 256
Intent.Hidden1   = 512
Intent.Hidden2   = 384
Intent.OutputDim = 8
Intent.VocabSize = 180   -- primeiras dimensões do bag-of-words

-----------------------------------------------------------------
-- HTTP helpers
-----------------------------------------------------------------
local function httpGetRaw(url)
	local req = (syn and syn.request) or (http and http.request) or http_request or request
	if req then
		local ok, res = pcall(req, {
			Url = url,
			Method = "GET",
			Headers = { ["User-Agent"] = "GhostCodeNet/1.0" },
		})
		if ok and type(res) == "table" and res.Body
			and (res.StatusCode == nil or (res.StatusCode >= 200 and res.StatusCode < 300)) then
			return res.Body
		end
		return nil, "HTTP fail"
	end
	local HS = game:GetService("HttpService")
	local ok, body = pcall(function() return HS:GetAsync(url) end)
	if ok then return body end
	return nil, tostring(body)
end

local function loadJson(name)
	local body, err = httpGetRaw(Intent.BaseUrl .. name)
	if not body then return nil, err end
	local ok, data = pcall(function()
		return game:GetService("HttpService"):JSONDecode(body)
	end)
	if ok then return data end
	return nil, "JSON inválido"
end

-- bytes little-endian float32 → tabela de números
local function bytesToFloat32(str)
	local n = math.floor(#str / 4)
	local t = table.create(n)
	for i = 0, n - 1 do
		local b1, b2, b3, b4 = string.byte(str, i * 4 + 1, i * 4 + 4)
		local bits = b1 + b2 * 256 + b3 * 65536 + b4 * 16777216
		local sign = (bits >= 0x80000000) and -1 or 1
		local exp  = bit32.rshift(bits, 23) % 256
		local mant = bits % 0x800000
		local val
		if exp == 0 then
			val = (mant / 0x800000) * 2 ^ -126
		elseif exp == 255 then
			val = (mant == 0) and (sign * math.huge) or (0 / 0)
		else
			val = (1 + mant / 0x800000) * 2 ^ (exp - 127)
		end
		t[i + 1] = sign * val
	end
	return t
end

local function loadBin(name)
	local body, err = httpGetRaw(Intent.BaseUrl .. name)
	if not body then return nil, err end
	return bytesToFloat32(body)
end

-----------------------------------------------------------------
-- Normalização e feature extraction (usa o vocabulário)
-----------------------------------------------------------------
local AC = {
	["á"]="a",["à"]="a",["â"]="a",["ã"]="a",["ä"]="a",
	["é"]="e",["è"]="e",["ê"]="e",["ë"]="e",
	["í"]="i",["ì"]="i",["î"]="i",["ï"]="i",
	["ó"]="o",["ò"]="o",["ô"]="o",["õ"]="o",["ö"]="o",
	["ú"]="u",["ù"]="u",["û"]="u",["ü"]="u",
	["ç"]="c",["ñ"]="n",
}

local function normalizeText(s)
	s = s:lower()
	for k, v in pairs(AC) do s = s:gsub(k, v) end
	return s
end

local function extractFeatures(text)
	local feats = table.create(Intent.InputDim, 0)
	local tokens = {}
	for w in normalizeText(text):gmatch("%w+") do
		tokens[#tokens + 1] = w
	end

	local wordToIdx = Intent.wordToIdx or {}
	local bowSize = math.min(Intent.VocabSize, Intent.InputDim - 16)

	for _, tok in ipairs(tokens) do
		local idx = wordToIdx[tok]
		if idx and idx <= bowSize then
			feats[idx] = feats[idx] + 1
		end
	end

	-- residual hash nas dimensões restantes
	local residualStart = bowSize + 1
	local residualDims  = Intent.InputDim - bowSize
	for _, tok in ipairs(tokens) do
		local h = 0
		for j = 1, #tok do
			h = (h * 31 + tok:byte(j)) % 2147483647
		end
		local dim = residualStart + (h % residualDims)
		feats[dim] = feats[dim] + 1
		h = (h * 1664525 + 1013904223) % 2147483647
		dim = residualStart + (h % residualDims)
		feats[dim] = feats[dim] + 0.5
	end

	-- L2 normalize
	local norm = 0
	for i = 1, Intent.InputDim do
		norm = norm + feats[i] * feats[i]
	end
	norm = math.sqrt(norm) + 1e-8
	for i = 1, Intent.InputDim do
		feats[i] = feats[i] / norm
	end
	return feats
end

-----------------------------------------------------------------
-- Forward do MLP
-----------------------------------------------------------------
local function relu(x) return x > 0 and x or 0 end

local function matvec(W, b, x, outSize, inSize)
	local out = table.create(outSize, 0)
	for o = 1, outSize do
		local s = (b and b[o]) or 0
		local base = (o - 1) * inSize
		for i = 1, inSize do
			s = s + (W[base + i] or 0) * x[i]
		end
		out[o] = s
	end
	return out
end

function Intent.predict(text)
	if not Intent.Ready then
		return nil, 0
	end
	local feats = extractFeatures(text)
	local h1 = matvec(Intent.w1, Intent.b1, feats, Intent.Hidden1, Intent.InputDim)
	for i = 1, #h1 do h1[i] = relu(h1[i]) end
	local h2 = matvec(Intent.w2, Intent.b2, h1, Intent.Hidden2, Intent.Hidden1)
	for i = 1, #h2 do h2[i] = relu(h2[i]) end
	local logits = matvec(Intent.w3, Intent.b3, h2, Intent.OutputDim, Intent.Hidden2)

	local best, bestI = -math.huge, 0
	for i = 1, Intent.OutputDim do
		if logits[i] > best then
			best, bestI = logits[i], i - 1
		end
	end

	local maxL = best
	local sum = 0
	for i = 1, Intent.OutputDim do
		sum = sum + math.exp(logits[i] - maxL)
	end
	local conf = math.exp(best - maxL) / sum
	return Intent.Classes[bestI], conf, bestI
end

-----------------------------------------------------------------
-- Empurrão na rede neural principal (Ai)
-----------------------------------------------------------------
function Intent.nudge(AiModule, text, intentName, conf)
	if not AiModule or not conf or conf < 0.55 then return end

	if intentName == "ensinar" then
		local n = AiModule.AddDoc(text, "user")
		if n and n > 0 then
			-- mini-treino para encaixar o que acabou de aprender
			pcall(function() AiModule.TrainBatch(2) end)
		end
	elseif intentName == "conceitos" or intentName == "explicar_codigo" then
		pcall(function()
			local hits = AiModule.Retrieve(text, 1, 0.4)
			if #hits > 0 then
				AiModule.MarkUsed({ hits[1].doc })
			end
		end)
	end
end

-----------------------------------------------------------------
-- Carregamento via raw
-----------------------------------------------------------------
function Intent.load()
	Intent.LastError = nil
	Intent.Ready = false

	-- Vocabulário (nome real no repo)
	local vocab = loadJson("vocab%20(1).json") or loadJson("vocab.json")
	if not vocab then
		Intent.LastError = "não foi possível carregar o vocabulário"
		return false
	end

	-- Monta índice palavra → posição
	local wordToIdx = {}
	if type(vocab) == "table" then
		if vocab.list then
			for i, w in ipairs(vocab.list) do wordToIdx[w] = i end
		elseif vocab.index then
			wordToIdx = vocab.index
		else
			-- array simples de strings
			for i, w in ipairs(vocab) do
				if type(w) == "string" then wordToIdx[w] = i end
			end
		end
	end
	Intent.vocab = vocab
	Intent.wordToIdx = wordToIdx

	-- Pesos e biases (tenta nomes do README e os nomes reais do repo)
	local function tryWeights(base)
		local w = loadBin(base .. "_weights.bin") or loadBin(base .. "_weightsHERE.bin")
		local b = loadBin(base .. "_biases.bin")
		if not b then
			local bj = loadJson(base .. "_biases.json")
			if type(bj) == "table" then b = bj end
		end
		return w, b
	end

	local w1, b1 = tryWeights("layer_1")
	local w2, b2 = tryWeights("layer_2")
	local w3, b3 = tryWeights("layer_3")

	if not (w1 and b1 and w2 and b2 and w3 and b3) then
		Intent.LastError = "falha ao carregar pesos/bias (arquivos inconsistentes no repo)"
		return false
	end

	Intent.w1, Intent.b1 = w1, b1
	Intent.w2, Intent.b2 = w2, b2
	Intent.w3, Intent.b3 = w3, b3
	Intent.Ready = true
	return true
end

-----------------------------------------------------------------
-- Hook pronto para usar dentro de askBrain / respond
-----------------------------------------------------------------
--[[
	Exemplo de uso (cole dentro de askBrain, no início):

	local intentName, intentConf = "conversa", 0
	if Intent.Enabled and Intent.Ready then
		local name, conf = Intent.predict(q)
		if name then
			intentName, intentConf = name, conf or 0
		end
	end

	if intentName == "ensinar" and intentConf > 0.6 then
		local n = Ai.AddDoc(q, "user")
		if n and n > 0 then
			pcall(saveBrain)
			Intent.nudge(Ai, q, intentName, intentConf)
			return ack("Aprendi isso!", "fato", q)
		end
	end

	if intentName == "conversa" and intentConf > 0.5 then
		local chat = isChat(q)
		if chat and Voice and Voice.lm then
			local v = Voice.say("papo", q, chat)
			if v then
				return { kind = "voice", answer = v, confidence = intentConf, src = "Voz" }
			end
		end
	end

	-- ... resto do askBrain ...

	-- no final, antes do return:
	Intent.nudge(Ai, q, intentName, intentConf)
]]

-- Carrega em background
task.spawn(function()
	task.wait(1.2)
	if Intent.Enabled then
		local ok, err = pcall(Intent.load)
		if ok and Intent.Ready then
			print("[GhostCode Intent] Classificador + vocabulário carregados via raw")
		else
			warn("[GhostCode Intent] Falha:", Intent.LastError or err)
		end
	end
end)

-- Expõe globalmente (igual aos outros módulos do GhostCode)
pcall(function() shared.GhostIntent = Intent end)

return Intent
