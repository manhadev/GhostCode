-- LuauNet: modelo de linguagem neural treinado online (tokens -> ids -> embeddings -> camada oculta -> softmax)

local Ai = {}
local C = {
	D = 20, H = 48, N = 5, MaxVocab = 4000, MaxRecs = 1500, MaxLen = 40,
	LR = 0.1, MaxEpochs = 150, TargetLoss = 0.1, Replay = 2,
	KeepStatement = 0.6, KeepPair = 0.9,
	MinTokenProb = 0.30, MinCoverage = 0.5,
	AnswerConf = 0.45, HedgeConf = 0.25,
	AutoLearn = true, Demo = true, Seed = 1337,
}
Ai.Config = C

local rand
do
	local r = Random and Random.new(C.Seed)
	rand = r and function() return r:NextNumber() end or math.random
end

local lastYield = os.clock()
local function yield()
	if os.clock() - lastYield > 0.008 then
		lastYield = os.clock()
		if task and task.wait then task.wait() end
	end
end

local busy = false
local function exclusive(fn, ...)
	while busy and task and task.wait do task.wait() end
	busy = true
	local ok, res = pcall(fn, ...)
	busy = false
	if not ok then error(res, 0) end
	return res
end

local function set(list)
	local s = {}
	for w in list:gmatch("%S+") do s[w] = true end
	return s
end

local STOP = set([[a o as os um uma uns umas de do da dos das em no na nos nas por para com sem e é ou que qual quais
quem quando onde como quanto quantos quantas porque se ao aos ser são foi era tem ter está esse essa isso isto eu você
me te seu sua meu minha mais muito sobre ele ela eles elas já também até the is are was of to in on and what who how
when where why which an it this that for with by as be does do]])
local TERM = { ["."] = true, ["!"] = true, ["?"] = true }
local PUNCT = { ["."] = true, ["!"] = true, ["?"] = true, [","] = true, [";"] = true, [":"] = true }
local QW = set("qual quais quem quando onde quanto quantos quantas como what who when where how why")

local UP = {
	["Á"] = "á", ["À"] = "à", ["Â"] = "â", ["Ã"] = "ã", ["É"] = "é", ["Ê"] = "ê", ["Í"] = "í",
	["Ó"] = "ó", ["Ô"] = "ô", ["Õ"] = "õ", ["Ú"] = "ú", ["Ü"] = "ü", ["Ç"] = "ç",
}

local function tokenize(text)
	local s = text:lower()
	for k, v in pairs(UP) do s = s:gsub(k, v) end
	s = s:gsub("([%.,!%?;:])", " %1 ")
	s = s:gsub("[\"%(%)%[%]{}]", " ")
	local out = {}
	for w in s:gmatch("%S+") do
		if not w:match("^<.+>$") then out[#out + 1] = w end
	end
	return out
end

local function content(list)
	local out = {}
	for _, w in ipairs(list) do
		if not PUNCT[w] and not STOP[w] then out[#out + 1] = w end
	end
	return out
end

local function plain(list)
	local out = {}
	for _, w in ipairs(list) do
		if not PUNCT[w] then out[#out + 1] = w end
	end
	return out
end

local function sentences(tokens)
	local out, cur = {}, {}
	for _, w in ipairs(tokens) do
		cur[#cur + 1] = w
		if TERM[w] then
			out[#out + 1] = cur
			cur = {}
		end
	end
	if #cur > 0 then out[#out + 1] = cur end
	return out
end

local IN = (C.N + 1) * C.D
local PAD, UNK, END = 1, 2, 3
local V = { w2i = {}, i2w = {}, cnt = {}, n = 0 }
local E, W1, b1, W2, b2 = {}, {}, {}, {}, {}
local Recs, Probe = {}, {}

do
	local s = 1 / math.sqrt(IN)
	for j = 1, C.H do
		local row = {}
		for i = 1, IN do row[i] = (rand() * 2 - 1) * s end
		W1[j] = row
		b1[j] = 0
	end
end

local function tokId(w, create)
	local id = V.w2i[w]
	if id then return id end
	if not create or V.n >= C.MaxVocab then return UNK end
	V.n += 1
	id = V.n
	V.w2i[w], V.i2w[id], V.cnt[id] = id, w, 0
	local e, r = {}, {}
	for d = 1, C.D do e[d] = (rand() - 0.5) * 0.4 end
	for j = 1, C.H do r[j] = (rand() - 0.5) * 0.2 end
	E[id], W2[id], b2[id] = e, r, 0
	return id
end

tokId("<s>", true)
tokId("<unk>", true)
tokId("<e>", true)

local function forward(ctx, topic)
	local x, k = {}, 0
	for i = 1, C.N do
		local e = E[ctx[i]]
		for d = 1, C.D do
			k += 1
			x[k] = e[d]
		end
	end
	local nt = #topic
	for d = 1, C.D do
		local s = 0
		for i = 1, nt do s += E[topic[i]][d] end
		k += 1
		x[k] = nt > 0 and s / nt or 0
	end
	local h = {}
	for j = 1, C.H do
		local row, s = W1[j], b1[j]
		for i = 1, IN do s += row[i] * x[i] end
		h[j] = math.tanh(s)
	end
	local z, mx, n = {}, -math.huge, V.n
	for v = 1, n do
		local row, s = W2[v], b2[v]
		for j = 1, C.H do s += row[j] * h[j] end
		z[v] = s
		if s > mx then mx = s end
	end
	local sum = 0
	for v = 1, n do
		local e = math.exp(z[v] - mx)
		z[v] = e
		sum += e
	end
	for v = 1, n do z[v] /= sum end
	return z, h, x
end

local function step(ctx, topic, target, lr)
	local p, h, x = forward(ctx, topic)
	local loss = -math.log(math.max(p[target], 1e-9))
	local H = C.H
	local dh = {}
	for j = 1, H do dh[j] = 0 end
	for v = 1, V.n do
		local g = p[v]
		if v == target or g > 1e-6 then
			if v == target then g -= 1 end
			local row = W2[v]
			for j = 1, H do
				dh[j] += g * row[j]
				row[j] -= lr * g * h[j]
			end
			b2[v] -= lr * g
		end
	end
	local dx = {}
	for i = 1, IN do dx[i] = 0 end
	for j = 1, H do
		local da = dh[j] * (1 - h[j] * h[j])
		local row = W1[j]
		for i = 1, IN do
			dx[i] += da * row[i]
			row[i] -= lr * da * x[i]
		end
		b1[j] -= lr * da
	end
	local k = 0
	for i = 1, C.N do
		local e = E[ctx[i]]
		for d = 1, C.D do
			k += 1
			e[d] -= lr * dx[k]
		end
	end
	local nt = #topic
	if nt > 0 then
		for d = 1, C.D do
			local g = lr * dx[C.N * C.D + d] / nt
			for i = 1, nt do E[topic[i]][d] -= g end
		end
	end
	return loss
end

local function makeRec(tok, topic, keep)
	local win, ctx = {}, {}
	for i = 1, C.N do ctx[i] = PAD end
	for i = 1, #tok do
		local c = {}
		for k = 1, C.N do c[k] = ctx[k] end
		win[i] = { c, tok[i] }
		table.remove(ctx, 1)
		ctx[C.N] = tok[i]
	end
	local bi, prev = {}, PAD
	for i = 1, #tok do
		bi[prev * 10007 + tok[i]] = true
		prev = tok[i]
	end
	return { tok = tok, topic = topic, keep = keep, win = win, bi = bi }
end

local function recFromWords(words, topicWords, keep)
	local tok, topic, seen = {}, {}, {}
	for i, w in ipairs(words) do tok[i] = tokId(w, true) end
	tok[#tok + 1] = END
	for _, w in ipairs(topicWords) do
		local id = tokId(w, true)
		if id ~= UNK and not seen[id] then
			seen[id] = true
			topic[#topic + 1] = id
		end
	end
	return makeRec(tok, topic, keep)
end

local function topicSample(rec, keep)
	local t = {}
	for _, id in ipairs(rec.topic) do
		if rand() < keep then t[#t + 1] = id end
	end
	if #t == 0 and #rec.topic > 0 then
		t[1] = rec.topic[math.floor(rand() * #rec.topic) + 1]
	end
	return t
end

local function trainRec(rec, lr)
	local t, total = topicSample(rec, rec.keep), 0
	for _, w in ipairs(rec.win) do
		total += step(w[1], t, w[2], lr)
		yield()
	end
	return total / #rec.win
end

local function evalRec(rec)
	local total = 0
	for _, w in ipairs(rec.win) do
		local p = forward(w[1], rec.topic)
		total -= math.log(math.max(p[w[2]], 1e-9))
		yield()
	end
	return total / #rec.win
end

local function generate(topic, maxLen)
	local ctx = {}
	for i = 1, C.N do ctx[i] = PAD end
	local out, probs, seen = {}, {}, {}
	local truncated, prev = false, PAD
	for _ = 1, maxLen do
		local p = forward(ctx, topic)
		local best, bp = nil, -1
		for v = END, V.n do
			if p[v] > bp then best, bp = v, p[v] end
		end
		if bp < C.MinTokenProb then
			truncated = true
			break
		end
		probs[#probs + 1] = bp
		if best == END then break end
		local key = prev * 10007 + best
		if seen[key] then
			truncated = true
			probs[#probs] = nil
			break
		end
		seen[key] = true
		out[#out + 1] = best
		prev = best
		table.remove(ctx, 1)
		ctx[C.N] = best
		if #out == maxLen then truncated = true end
	end
	return out, probs, truncated
end

local function reliability()
	local s = 0
	for _, v in ipairs(Probe) do s += v end
	return (s + 1) / (#Probe + 2)
end

local function probe(k)
	for _ = 1, k do
		if #Recs == 0 then return end
		local rec = Recs[math.floor(rand() * #Recs) + 1]
		local out, _, truncated = generate(topicSample(rec, 0.75), #rec.tok + 2)
		local ok = not truncated and #out + 1 == #rec.tok
		if ok then
			for i = 1, #out do
				if out[i] ~= rec.tok[i] then
					ok = false
					break
				end
			end
		end
		Probe[#Probe + 1] = ok and 1 or 0
		if #Probe > 40 then table.remove(Probe, 1) end
	end
end

local function support(out)
	local keys, prev = {}, PAD
	for i = 1, #out do
		keys[i] = prev * 10007 + out[i]
		prev = out[i]
	end
	local best = 0
	for _, rec in ipairs(Recs) do
		local hits = 0
		for _, k in ipairs(keys) do
			if rec.bi[k] then hits += 1 end
		end
		if hits / #keys > best then best = hits / #keys end
	end
	return best
end

local function detok(ids)
	local words = {}
	for i, id in ipairs(ids) do words[i] = V.i2w[id] end
	local s = table.concat(words, " ")
	s = s:gsub(" ([%.,!%?;:])", "%1")
	return (s:gsub("^%l", string.upper))
end

local function pct(x) return math.floor(x * 100 + 0.5) end

local function mk(kind, answer, confidence, extra)
	local r = { kind = kind, answer = answer, confidence = confidence }
	if extra then
		for k, v in pairs(extra) do r[k] = v end
	end
	return r
end

local function fit(rec)
	local before = evalRec(rec)
	for e = 1, C.MaxEpochs do
		trainRec(rec, C.LR)
		for _ = 1, C.Replay do
			if #Recs > 0 then trainRec(Recs[math.floor(rand() * #Recs) + 1], C.LR) end
		end
		if e >= 10 and e % 5 == 0 and evalRec(rec) < C.TargetLoss then break end
	end
	for _, id in ipairs(rec.tok) do
		if id > END then V.cnt[id] += 1 end
	end
	for _, id in ipairs(rec.topic) do
		if id > END then V.cnt[id] += 1 end
	end
	Recs[#Recs + 1] = rec
	if #Recs > C.MaxRecs then table.remove(Recs, 1) end
	return before
end

local function learnMsg(n, surprise)
	local head = surprise < 0.7 and "Isso eu já sabia." or string.format("Aprendi %d informação(ões).", n)
	return string.format("%s Memória confiável: %d%%.", head, pct(reliability()))
end

function Ai.Learn(text)
	return exclusive(function()
		local toks = tokenize(text)
		if #toks > 0 and not TERM[toks[#toks]] then toks[#toks + 1] = "." end
		local n, total = 0, 0
		for _, s in ipairs(sentences(toks)) do
			local words = plain(s)
			if #words >= 2 then
				local topicWords = content(s)
				if #topicWords == 0 then topicWords = words end
				total += fit(recFromWords(s, topicWords, C.KeepStatement))
				n += 1
			end
		end
		if n == 0 then return mk("ignored", "Texto curto demais para aprender.", 0) end
		probe(math.min(6, #Recs))
		local surprise = total / n
		return mk("learned", learnMsg(n, surprise), reliability(), { surprise = surprise })
	end)
end

function Ai.LearnPair(question, answer)
	return exclusive(function()
		local q, a = tokenize(question), tokenize(answer)
		if #a > 0 and not TERM[a[#a]] then a[#a + 1] = "." end
		local topicWords = content(q)
		if #topicWords == 0 or #plain(a) == 0 then
			return mk("ignored", "Pergunta ou resposta vazia.", 0)
		end
		local surprise = fit(recFromWords(a, topicWords, C.KeepPair))
		probe(math.min(6, #Recs))
		return mk("learned", learnMsg(1, surprise), reliability(), { surprise = surprise })
	end)
end

local function abstain(conf, unknown, guess)
	local msg = "Não sei responder isso com segurança. Prefiro não chutar."
	if unknown and #unknown > 0 then
		msg ..= " Não conheço: " .. table.concat(unknown, ", ") .. "."
	end
	return mk("abstain", string.format("%s (confiança %d%%)", msg, pct(conf)), conf, { guess = guess })
end

function Ai.Ask(text)
	return exclusive(function()
		local cw = content(tokenize(text))
		if #cw == 0 or #Recs == 0 then return abstain(0) end
		local topic, unknown = {}, {}
		for _, w in ipairs(cw) do
			local id = V.w2i[w]
			if id and V.cnt[id] > 0 then
				topic[#topic + 1] = id
			else
				unknown[#unknown + 1] = w
			end
		end
		local coverage = #topic / #cw
		if #topic == 0 or coverage < C.MinCoverage then return abstain(0, unknown) end

		local out, probs, truncated = generate(topic, C.MaxLen)
		if #out == 0 then return abstain(0, unknown) end

		local sumLog = 0
		for _, p in ipairs(probs) do sumLog += math.log(p) end
		local geo = math.exp(sumLog / #probs)
		local sup = support(out)
		local conf = geo * sup * coverage * reliability()
		if truncated then conf *= 0.6 end
		conf = math.min(1, conf)

		local answer = detok(out)
		local extra = { tokenProb = geo, support = sup, coverage = coverage, reliability = reliability() }
		if conf >= C.AnswerConf then
			return mk("answer", truncated and answer .. " (resposta parcial)" or answer, conf, extra)
		elseif conf >= C.HedgeConf then
			return mk("uncertain", string.format("Acho que (confiança %d%%): %s", pct(conf), answer), conf, extra)
		end
		return abstain(conf, unknown, answer)
	end)
end

function Ai.Chat(text)
	if type(text) ~= "string" or not text:match("%S") then
		return mk("invalid", "Envie um texto.", 0)
	end
	local a, b = text:find("=>", 1, true)
	if a then return Ai.LearnPair(text:sub(1, a - 1), text:sub(b + 1)) end
	local toks = tokenize(text)
	local isQuestion = text:match("%?%s*$") or QW[toks[1] or ""] or (toks[1] == "o" and toks[2] == "que")
	if isQuestion then return Ai.Ask(text) end
	if C.AutoLearn then return Ai.Learn(text) end
	return mk("ignored", "Aprendizado automático desligado.", 0)
end

function Ai.Say(text) return Ai.Chat(text).answer end

function Ai.Stats()
	return { vocabulary = V.n, memories = #Recs, reliability = reliability(), probes = #Probe }
end

function Ai.Export()
	local words, cnt, recs = {}, {}, {}
	for i = 1, V.n do
		words[i] = V.i2w[i]
		cnt[i] = V.cnt[i]
	end
	for i, r in ipairs(Recs) do recs[i] = { tok = r.tok, topic = r.topic, keep = r.keep } end
	return { D = C.D, H = C.H, N = C.N, words = words, cnt = cnt, E = E, W1 = W1, b1 = b1, W2 = W2, b2 = b2, recs = recs, probe = Probe }
end

function Ai.Import(d)
	if d.D ~= C.D or d.H ~= C.H or d.N ~= C.N then error("dimensões incompatíveis", 0) end
	V.w2i, V.i2w, V.cnt, V.n = {}, {}, {}, #d.words
	for i, w in ipairs(d.words) do
		V.w2i[w], V.i2w[i], V.cnt[i] = i, w, d.cnt[i]
	end
	E, W1, b1, W2, b2 = d.E, d.W1, d.b1, d.W2, d.b2
	Recs = {}
	for i, r in ipairs(d.recs) do Recs[i] = makeRec(r.tok, r.topic, r.keep) end
	Probe = d.probe or {}
end

function Ai.Save(path)
	local ok, js = pcall(function() return game:GetService("HttpService"):JSONEncode(Ai.Export()) end)
	if not ok then return false, tostring(js) end
	if not writefile then return false, "writefile indisponível neste ambiente" end
	writefile(path or "LuauNet.json", js)
	return true
end

function Ai.Load(path)
	path = path or "LuauNet.json"
	if not (isfile and readfile and isfile(path)) then return false, "arquivo não encontrado" end
	local ok, err = pcall(function()
		Ai.Import(game:GetService("HttpService"):JSONDecode(readfile(path)))
	end)
	return ok, ok and nil or tostring(err)
end

function Ai.Demo()
	local lines = {
		"O céu é azul.",
		"O Roblox usa a linguagem Luau.",
		"A capital do Brasil é Brasília.",
		"Qual a capital da França? => A capital da França é Paris.",
		"Qual a cor do céu?",
		"Qual linguagem o Roblox usa?",
		"Qual a capital do Brasil?",
		"Qual a capital da França?",
		"Qual a capital da Mongólia?",
	}
	for _, l in ipairs(lines) do
		local r = Ai.Chat(l)
		print(string.format("> %s\n%s  [%s | %d%%]\n", l, r.answer, r.kind, pct(r.confidence)))
	end
end

pcall(function() shared.LuauNet = Ai end)

if C.Demo then
	if task and task.spawn then task.spawn(Ai.Demo) else Ai.Demo() end
end

return Ai
