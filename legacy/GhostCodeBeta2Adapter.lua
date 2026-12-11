local SYNC_URL = "" -- URL do servidor compartilhado (ghost_server.py). Vazio = desligado
local SYNC_TOKEN = "" -- mesmo valor de GHOST_TOKEN no servidor (opcional)

-- LuauNet: rede neural treinada online (tokens -> ids -> embeddings -> camada oculta -> softmax)
local Ai = (function()
local Ai = {}
local C = {
	D = 20, H = 48, N = 5, MaxVocab = 4000, MaxRecs = 1500, MaxLen = 40,
	LR = 0.1, MaxEpochs = 150, TargetLoss = 0.1, Replay = 2,
	KeepStatement = 0.6, KeepPair = 0.9,
	MinTokenProb = 0.30, MinCoverage = 0.5,
	AnswerConf = 0.45, HedgeConf = 0.25,
	AutoLearn = true, FreeGuess = true, Seed = 1337,
	Beam = 4, TopK = 8, Temperature = 0.6, RecentPenalty = 2.0, UserPenalty = 2.0, MaxCopy = 6,
	AvoidVerbatim = true, WikiEpochs = 20, MinGeo = 0.2, ConsolidateRecs = 3,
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
local Known, Recent, SeenMsgs = {}, {}, {}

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
		local from = END
		if C.FreeGuess and #out == 0 then from = END + 1 end
		for v = from, V.n do
			if p[v] > bp then best, bp = v, p[v] end
		end
		if not C.FreeGuess and bp < C.MinTokenProb then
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

local function recKey(rec)
	return table.concat(rec.tok, ",") .. "|" .. table.concat(rec.topic, ",")
end

local function isKnown(rec)
	return Known[recKey(rec)] == true
end

local function register(rec)
	for _, id in ipairs(rec.tok) do
		if id > END then V.cnt[id] += 1 end
	end
	for _, id in ipairs(rec.topic) do
		if id > END then V.cnt[id] += 1 end
	end
	Recs[#Recs + 1] = rec
	Known[recKey(rec)] = true
	if #Recs > C.MaxRecs then table.remove(Recs, 1) end
end

local function bigramKeys(ids)
	local set, prev = {}, PAD
	for _, id in ipairs(ids) do
		set[prev * 10007 + id] = true
		prev = id
	end
	return set
end

local function remember(ids)
	Recent[#Recent + 1] = bigramKeys(ids)
	if #Recent > 6 then table.remove(Recent, 1) end
end

local function recentSet()
	local u = {}
	for _, set in ipairs(Recent) do
		for k in pairs(set) do u[k] = true end
	end
	return u
end

local function copyList(t)
	local c = {}
	for i = 1, #t do c[i] = t[i] end
	return c
end

local function gumbel()
	local u = math.min(math.max(rand(), 1e-12), 1 - 1e-12)
	return -math.log(-math.log(u))
end

local function decode(topic, o)
	local B, K = o.beam or C.Beam, C.TopK
	local maxLen, minLen = o.maxLen or C.MaxLen, o.minLen or 3
	local pool, temp, rp = o.pool, o.temp or C.Temperature, o.rp or 1
	local start = {}
	for i = 1, C.N do start[i] = PAD end
	local hyps = { { ctx = start, out = {}, probs = {}, seen = {}, prev = PAD, logp = 0, score = 0, alive = {}, run = 0 } }
	local done = {}
	for _ = 1, maxLen do
		local cands = {}
		for _, h in ipairs(hyps) do
			local p = forward(h.ctx, topic)
			local top = {}
			local allowEnd = #h.out >= minLen
			for v = END, V.n do
				if (v ~= END or allowEnd) and (not pool or pool[v]) then
					local isP = PUNCT[V.i2w[v]]
					if not (isP and (#h.out == 0 or PUNCT[V.i2w[h.prev]])) then
						local pv = p[v]
						local n = #top
						if n < K or pv > top[n].p then
							local i = n < K and n + 1 or n
							top[i] = { v = v, p = pv }
							while i > 1 and top[i].p > top[i - 1].p do
								top[i], top[i - 1] = top[i - 1], top[i]
								i -= 1
							end
						end
					end
				end
			end
			for _, c in ipairs(top) do
				local v = c.v
				local key = h.prev * 10007 + v
				if not h.seen[key] then
					local lp = math.log(math.max(c.p, 1e-9))
					local score = h.score + lp
					if temp > 0 then score += temp * gumbel() end
					if o.recent and o.recent[key] then score -= C.RecentPenalty * rp end
					if o.user and o.user[key] then score -= C.UserPenalty end
					local alive, run = {}, 0
					if C.AvoidVerbatim then
						if h.run > 0 then
							for _, rec in ipairs(h.alive) do
								if rec.bi[key] then alive[#alive + 1] = rec end
							end
							if #alive > 0 then run = h.run + 1 end
						end
						if run == 0 then
							for _, rec in ipairs(Recs) do
								if rec.bi[key] then alive[#alive + 1] = rec end
							end
							if #alive > 0 then run = 1 end
						end
						if run > C.MaxCopy then score -= 1.5 * (run - C.MaxCopy) end
					end
					if v == END then
						done[#done + 1] = { out = h.out, logp = h.logp + lp, n = #h.out + 1, score = score, ended = true }
					else
						local out, probs, seen, ctx = copyList(h.out), copyList(h.probs), {}, {}
						out[#out + 1] = v
						probs[#probs + 1] = c.p
						for k in pairs(h.seen) do seen[k] = true end
						seen[key] = true
						for i = 1, C.N - 1 do ctx[i] = h.ctx[i + 1] end
						ctx[C.N] = v
						cands[#cands + 1] = {
							ctx = ctx, out = out, probs = probs, seen = seen, prev = v,
							logp = h.logp + lp, score = score, alive = alive, run = run,
						}
					end
				end
			end
		end
		table.sort(cands, function(a, b) return a.score > b.score end)
		hyps = {}
		for i = 1, math.min(B, #cands) do hyps[i] = cands[i] end
		if #hyps == 0 or #done >= B * 2 then break end
	end
	for _, h in ipairs(hyps) do
		done[#done + 1] = { out = h.out, logp = h.logp, n = math.max(1, #h.out), score = h.score, ended = false }
	end
	local best, bestRank
	for _, d in ipairs(done) do
		if #d.out > 0 then
			local rank = (d.score - (d.ended and 0 or 2)) / ((#d.out) ^ 0.6)
			if not bestRank or rank > bestRank then best, bestRank = d, rank end
		end
	end
	if not best then return nil end
	return { out = best.out, tokenProb = math.exp(best.logp / best.n), ended = best.ended }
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
	register(rec)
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
		local n, total, fresh = 0, 0, 0
		for _, s in ipairs(sentences(toks)) do
			local words = plain(s)
			if #words >= 2 then
				local topicWords = content(s)
				if #topicWords == 0 then topicWords = words end
				local rec = recFromWords(s, topicWords, C.KeepStatement)
				if not isKnown(rec) then
					total += fit(rec)
					fresh += 1
				end
				n += 1
			end
		end
		if n == 0 then return mk("ignored", "Escreva uma frase completa para eu aprender, ou faça uma pergunta.", 0) end
		if fresh > 0 then probe(math.min(6, #Recs)) end
		local surprise = total / n
		return mk("learned", learnMsg(n, surprise), reliability(), { surprise = surprise, fresh = fresh })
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
		if #Recs == 0 or (#cw == 0 and not C.FreeGuess) then return abstain(0) end
		local topic, unknown = {}, {}
		for _, w in ipairs(cw) do
			local id = V.w2i[w]
			if id and V.cnt[id] > 0 then
				topic[#topic + 1] = id
			else
				unknown[#unknown + 1] = w
			end
		end
		local coverage = #cw > 0 and #topic / #cw or 1
		if not C.FreeGuess and (#topic == 0 or coverage < C.MinCoverage) then return abstain(0, unknown) end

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
		if C.FreeGuess then
			return mk("answer", answer, conf, extra)
		end
		if conf >= C.AnswerConf then
			return mk("answer", truncated and answer .. " (resposta parcial)" or answer, conf, extra)
		elseif conf >= C.HedgeConf then
			return mk("uncertain", string.format("Acho que (confiança %d%%): %s", pct(conf), answer), conf, extra)
		end
		return abstain(conf, unknown, answer)
	end)
end

function Ai.IsQuestion(text)
	local toks = tokenize(text)
	local q = text:match("%?%s*$") or QW[toks[1] or ""] or (toks[1] == "o" and toks[2] == "que")
	return q and true or false
end

function Ai.Remember(ids) remember(ids) end

function Ai.Reply(text)
	return exclusive(function()
		local toks = tokenize(text)
		local cw = content(toks)
		local norm = table.concat(toks, " ")
		local repeated = (SeenMsgs[norm] or 0) > 0
		SeenMsgs[norm] = (SeenMsgs[norm] or 0) + 1
		if #Recs == 0 then return mk("noknow", "", 0, { ok = false }) end
		local topic, userIds = {}, {}
		for _, w in ipairs(cw) do
			local id = V.w2i[w]
			if id and V.cnt[id] > 0 then topic[#topic + 1] = id end
		end
		for _, w in ipairs(toks) do
			local id = V.w2i[w]
			if id then userIds[#userIds + 1] = id end
		end
		local coverage = #cw > 0 and #topic / #cw or 0
		local need = math.max(0.35, math.min(0.85, 0.85 - 0.5 * reliability()))
		local d = decode(topic, {
			recent = recentSet(), user = bigramKeys(userIds),
			rp = repeated and 2 or 1, temp = repeated and C.Temperature + 0.3 or C.Temperature,
		})
		if not d or #d.out == 0 then return mk("noknow", "", 0, { ok = false, coverage = coverage }) end
		local ok = coverage >= need and #d.out >= 3 and d.tokenProb >= C.MinGeo
		if ok then remember(d.out) end
		return mk(ok and "reply" or "guess", detok(d.out), d.tokenProb, { ok = ok, coverage = coverage, ids = d.out })
	end)
end

function Ai.Compose(question, sents)
	return exclusive(function()
		local recs, fresh, pool = {}, {}, {}
		for _, text in ipairs(sents) do
			local toks = tokenize(text)
			if #toks > 0 and not TERM[toks[#toks]] then toks[#toks + 1] = "." end
			for _, sent in ipairs(sentences(toks)) do
				if #plain(sent) >= 2 then
					local tw = content(sent)
					if #tw == 0 then tw = plain(sent) end
					local rec = recFromWords(sent, tw, C.KeepStatement)
					recs[#recs + 1] = rec
					if not isKnown(rec) then fresh[#fresh + 1] = rec end
				end
			end
		end
		if #recs == 0 then return mk("noknow", "", 0, { ok = false }) end
		for e = 1, C.WikiEpochs do
			if #fresh == 0 then break end
			for _, rec in ipairs(fresh) do trainRec(rec, C.LR) end
			if e % 5 == 0 and #Recs > 0 then trainRec(Recs[math.floor(rand() * #Recs) + 1], C.LR) end
		end
		for _, rec in ipairs(recs) do
			for _, id in ipairs(rec.tok) do pool[id] = true end
		end
		for _, rec in ipairs(fresh) do register(rec) end
		for w, id in pairs(V.w2i) do
			if STOP[w] and id > END and V.cnt[id] > 0 then pool[id] = true end
		end
		if #fresh > 0 then probe(2) end

		local qtoks = tokenize(question)
		local topic, userIds = {}, {}
		for _, w in ipairs(content(qtoks)) do
			local id = V.w2i[w]
			if id and V.cnt[id] > 0 then topic[#topic + 1] = id end
		end
		for _, w in ipairs(qtoks) do
			local id = V.w2i[w]
			if id then userIds[#userIds + 1] = id end
		end
		local d = decode(topic, { pool = pool, recent = recentSet(), user = bigramKeys(userIds), minLen = 6, maxLen = 30 })
		if not d or #d.out < 4 then return mk("noknow", "", 0, { ok = false }) end
		remember(d.out)
		return mk("compose", detok(d.out), d.tokenProb, { ok = true, ids = d.out })
	end)
end

function Ai.Consolidate()
	return exclusive(function()
		if #Recs == 0 then return reliability() end
		for _ = 1, C.ConsolidateRecs do
			trainRec(Recs[math.floor(rand() * #Recs) + 1], C.LR * 0.5)
		end
		probe(2)
		return reliability()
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
	Recs, Known = {}, {}
	for i, r in ipairs(d.recs) do
		Recs[i] = makeRec(r.tok, r.topic, r.keep)
		Known[recKey(Recs[i])] = true
	end
	Probe = d.probe or {}
end

function Ai.Save(path)
	if not writefile then return false, "writefile indisponível neste ambiente" end
	local ok, js = pcall(function() return game:GetService("HttpService"):JSONEncode(Ai.Export()) end)
	if not ok then return false, tostring(js) end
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

Ai.Content = function(text) return content(tokenize(text)) end

pcall(function() shared.LuauNet = Ai end)

return Ai
end)()

local SAVE_FILE = "GhostCode_brain.json"
pcall(Ai.Load, SAVE_FILE)

local HS = game:GetService("HttpService")
local Wiki = { Enabled = true, Lang = "pt", Learn = true, Limit = 3, lastError = nil }

local AC = {
	["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["ä"] = "a", ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e",
	["í"] = "i", ["ì"] = "i", ["î"] = "i", ["ï"] = "i", ["ó"] = "o", ["ò"] = "o", ["ô"] = "o", ["õ"] = "o", ["ö"] = "o",
	["ú"] = "u", ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["ç"] = "c", ["ñ"] = "n",
	["Á"] = "a", ["À"] = "a", ["Â"] = "a", ["Ã"] = "a", ["Ä"] = "a", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Ë"] = "e",
	["Í"] = "i", ["Ì"] = "i", ["Î"] = "i", ["Ï"] = "i", ["Ó"] = "o", ["Ò"] = "o", ["Ô"] = "o", ["Õ"] = "o", ["Ö"] = "o",
	["Ú"] = "u", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u", ["Ç"] = "c", ["Ñ"] = "n",
}

local function plainText(s)
	for k, v in pairs(AC) do s = s:gsub(k, v) end
	return s:lower()
end

local SYNW = {}
for canon, list in pairs({
	criar = "criou criado criada criador criadora criacao inventou inventado fundou fundado fundada fundador desenvolveu desenvolvido lancou lancado lancada",
	descobrir = "descobriu descoberto descoberta",
	nascer = "nasceu nascido nascida nascimento",
	morrer = "morreu morte falecimento falecido",
	significar = "significa significado",
}) do
	for w in list:gmatch("%S+") do SYNW[w] = canon end
end

local function key(w)
	w = SYNW[w] or w
	if #w > 4 and w:sub(-1) == "s" then w = w:sub(1, -2) end
	return SYNW[w] or w
end

local function tokenKeys(text)
	local out = {}
	for w in plainText(text):gmatch("%w+") do out[#out + 1] = key(w) end
	return out
end

local function same(a, b)
	return a == b or (#a >= 5 and #b >= 5 and a:sub(1, 5) == b:sub(1, 5))
end

local function hasKey(list, k)
	for _, x in ipairs(list) do
		if same(x, k) then return true end
	end
	return false
end

local function sentencesOf(text)
	local out = {}
	for line in text:gmatch("[^\n]+") do
		local pos = 1
		while true do
			local a, b = line:find("[%.!%?]%s+[%u\195]", pos)
			if not a then
				out[#out + 1] = line:sub(pos)
				break
			end
			out[#out + 1] = line:sub(pos, a)
			pos = b
		end
	end
	local clean = {}
	for _, s in ipairs(out) do
		s = s:match("^%s*(.-)%s*$")
		if #s >= 15 then clean[#clean + 1] = s end
	end
	return clean
end

local function searchQueries(cw)
	local list, seen = {}, {}
	local function add(words)
		local q = table.concat(words, " ")
		if q ~= "" and not seen[q] then
			seen[q] = true
			list[#list + 1] = q
		end
	end
	add(cw)
	local byLen = {}
	for i, w in ipairs(cw) do byLen[i] = { w = w, i = i } end
	table.sort(byLen, function(a, b)
		if #a.w ~= #b.w then return #a.w > #b.w end
		return a.i < b.i
	end)
	if #cw > 2 then
		local pick = { byLen[1], byLen[2] }
		table.sort(pick, function(a, b) return a.i < b.i end)
		add({ pick[1].w, pick[2].w })
	end
	add({ byLen[1].w })
	return list
end

local function httpCall(method, url, headers, body)
	local req = (syn and syn.request) or (http and http.request) or http_request or request
	headers = headers or {}
	headers["User-Agent"] = "GhostCodeNet/1.0 (hobby Roblox project)"
	if req then
		local ok, res = pcall(req, { Url = url, Method = method, Headers = headers, Body = body })
		if not ok then return nil, tostring(res) end
		if type(res) == "table" and res.Body and (res.StatusCode == nil or (res.StatusCode >= 200 and res.StatusCode < 300)) then
			return res.Body
		end
		return nil, "HTTP " .. tostring(type(res) == "table" and res.StatusCode or "?")
	end
	local ok, res = pcall(function()
		if method == "POST" then
			return HS:PostAsync(url, body or "", Enum.HttpContentType.ApplicationJson)
		end
		return HS:GetAsync(url)
	end)
	if ok then return res end
	return nil, tostring(res)
end

local function httpGet(url)
	return httpCall("GET", url)
end

local function wikiSearch(query)
	local url = string.format(
		"https://%s.wikipedia.org/w/api.php?action=query&format=json&formatversion=2&generator=search&gsrnamespace=0&gsrlimit=%d&prop=extracts&exintro=1&explaintext=1&exlimit=%d&gsrsearch=%s",
		Wiki.Lang, Wiki.Limit, Wiki.Limit, HS:UrlEncode(query)
	)
	local body, err = httpGet(url)
	if not body then
		Wiki.lastError = err
		return nil
	end
	local ok, data = pcall(function() return HS:JSONDecode(body) end)
	if not ok or type(data) ~= "table" then
		Wiki.lastError = "resposta inválida da Wikipédia"
		return nil
	end
	local pages = data.query and data.query.pages
	if type(pages) ~= "table" then return {} end
	table.sort(pages, function(a, b) return (a.index or 99) < (b.index or 99) end)
	return pages
end

local function wikiLookup(q)
	Wiki.lastError = nil
	local cw = Ai.Content(q)
	if #cw == 0 then return nil end
	local qkeys = {}
	for _, w in ipairs(cw) do
		for _, k in ipairs(tokenKeys(w)) do qkeys[#qkeys + 1] = k end
	end
	if #qkeys == 0 then return nil end

	local pages
	for _, query in ipairs(searchQueries(cw)) do
		pages = wikiSearch(query)
		if Wiki.lastError then return nil end
		if pages and #pages > 0 then break end
	end
	if not pages or #pages == 0 then return nil end

	local best
	for rank, p in ipairs(pages) do
		if type(p.extract) == "string" and p.extract ~= "" then
			local titleKeys = tokenKeys(p.title or "")
			local sents = sentencesOf(p.extract:sub(1, 2500))
			for i, s in ipairs(sents) do
				local sk = tokenKeys(s)
				local found = 0
				for _, k in ipairs(qkeys) do
					if hasKey(titleKeys, k) or hasKey(sk, k) then found += 1 end
				end
				local conf = found / #qkeys * 0.9 * (rank == 1 and 1 or 0.9)
				if not best or conf > best.conf then
					best = { conf = conf, title = p.title or "?", sents = sents, i = i }
				end
			end
		end
	end
	if not best or best.conf < 0.45 then return nil end
	return best
end

local function extractive(best)
	local text = best.sents[best.i]
	local full = best.conf >= 0.8
	if not full and best.sents[best.i + 1] then text = text .. " " .. best.sents[best.i + 1] end
	local n = utf8.len(text)
	if n and n > 400 then text = text:sub(1, utf8.offset(text, 401) - 1) .. "…" end
	local head = full and "" or ("Não achei a resposta exata, mas na Wikipédia (" .. best.title .. ") encontrei: ")
	return {
		kind = full and "wiki" or "wiki_partial",
		answer = head .. text .. "\n(Fonte: Wikipédia — " .. best.title .. ")",
		confidence = best.conf,
		sentence = text,
		source = "https://" .. Wiki.Lang .. ".wikipedia.org/wiki/" .. best.title:gsub(" ", "_"),
	}
end

local function composeWiki(q)
	local ok, best = pcall(wikiLookup, q)
	if not ok then
		Wiki.lastError = tostring(best)
		return nil
	end
	if not best then return nil end
	local list, used, total = {}, {}, 0
	local function add(i)
		local sent = best.sents[i]
		if not sent or used[i] then return end
		local w = select(2, sent:gsub("%S+", ""))
		if #list > 0 and total + w > 70 then return end
		used[i] = true
		total += w
		list[#list + 1] = sent
	end
	add(1)
	add(best.i)
	add(best.i + 1)
	add(best.i + 2)
	local okc, r = pcall(Ai.Compose, q, list)
	if okc and r and r.ok then
		return {
			kind = "compose",
			answer = r.answer .. "\n(Fonte: Wikipédia — " .. best.title .. ")",
			confidence = r.confidence,
		}
	end
	return extractive(best)
end

local Sync = {
	Url = SYNC_URL, Token = SYNC_TOKEN, Interval = 30, MinReliability = 0.6,
	ShareStatements = true, queue = {}, sent = {}, cursor = 0, lastError = nil,
}
Sync.id = HS:GenerateGUID(false)

local function normKey(text)
	return (plainText(text):gsub("%s+", " "))
end

local function syncBase()
	return (Sync.Url:gsub("/+$", ""))
end

local function syncHeaders()
	local h = { ["Content-Type"] = "application/json" }
	if Sync.Token ~= "" then h["X-Ghost-Token"] = Sync.Token end
	return h
end

local function enqueueShare(text)
	if Sync.Url == "" or not Sync.ShareStatements then return end
	local k = normKey(text)
	if Sync.sent[k] then return end
	Sync.sent[k] = true
	Sync.queue[#Sync.queue + 1] = text
	if #Sync.queue > 200 then table.remove(Sync.queue, 1) end
end

local function syncStep()
	if Sync.Url == "" then return end
	Sync.lastError = nil
	if Ai.Stats().reliability >= Sync.MinReliability then
		while #Sync.queue > 0 do
			local body, err = httpCall("POST", syncBase() .. "/push", syncHeaders(), HS:JSONEncode({ client = Sync.id, text = Sync.queue[1] }))
			if not body then
				Sync.lastError = err
				break
			end
			table.remove(Sync.queue, 1)
		end
	end
	local body, err = httpCall("GET", syncBase() .. "/pull?since=" .. Sync.cursor, syncHeaders())
	if not body then
		Sync.lastError = err
		return
	end
	local ok, data = pcall(function() return HS:JSONDecode(body) end)
	if not ok or type(data) ~= "table" or type(data.items) ~= "table" then return end
	local learned = false
	for _, it in ipairs(data.items) do
		if type(it.text) == "string" then
			local k = normKey(it.text)
			if not Sync.sent[k] then
				Sync.sent[k] = true
				local okL, r = pcall(Ai.Learn, it.text)
				if okL and r and r.fresh and r.fresh > 0 then learned = true end
			end
		end
	end
	if type(data.cursor) == "number" then Sync.cursor = data.cursor end
	if learned then pcall(Ai.Save, SAVE_FILE) end
end

local function askBrain(q)
	if q:find("=>", 1, true) then return Ai.Chat(q) end
	local isQ = Ai.IsQuestion(q)
	local r = Ai.Reply(q)
	local result = r
	if not r.ok and Wiki.Enabled then
		local w = composeWiki(q)
		if w then
			result = w
		elseif Wiki.lastError then
			r.answer = (r.answer ~= "" and r.answer or "Ainda não sei o suficiente sobre isso.") .. "\n[Wikipédia indisponível: " .. Wiki.lastError .. "]"
		end
	end
	if result.answer == nil or result.answer == "" then
		result = { kind = "noknow", answer = "Ainda não sei o suficiente sobre isso. Me conte mais ou tente de novo.", confidence = 0 }
	end
	if not isQ and Ai.Config.AutoLearn then
		task.spawn(function()
			local ok, lr = pcall(Ai.Learn, q)
			if ok and lr and lr.fresh and lr.fresh > 0 then
				pcall(Ai.Save, SAVE_FILE)
				enqueueShare(q)
			end
		end)
	end
	return result
end

pcall(function() shared.GhostSync = Sync end)
pcall(function() shared.GhostWiki = Wiki end)

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local MarketplaceService = game:GetService("MarketplaceService")
local ContentProvider = game:GetService("ContentProvider")

local IMAGE_ID = 134236809965647
local imageAsset = "rbxassetid://" .. IMAGE_ID

local BLACK = Color3.fromRGB(0, 0, 0)
local WHITE = Color3.fromRGB(255, 255, 255)
local GRAY = Color3.fromRGB(70, 70, 70)
local SOFT = Color3.fromRGB(120, 120, 120)
local HOVER = Color3.fromRGB(35, 35, 35)

local FONT = Enum.Font.BuilderSans
local FONT_BOLD = Enum.Font.BuilderSansBold
local FONT_PIXEL = Enum.Font.Arcade

local BASE = {
	W = 330, H = 430,
	HEADER = 44, LOGO = 30, TITLE = 18,
	TEXT = 14, SMALL = 10, AVATAR = 30, GAP = 10, PAD = 14,
	PILL = 44, DOCK = 76, WLOGO = 64,
}
local MIN_W, MIN_H = 240, 260

local cam = workspace.CurrentCamera
local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
local MAX_W, MAX_H = vp.X - 20, vp.Y - 20

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	if parent then
		o.Parent = parent
	end
	return o
end

local function round(p, r)
	return new("UICorner", { CornerRadius = r }, p)
end

local function stroke(p, color)
	return new("UIStroke", { Color = color, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, p)
end

local function isPress(i)
	return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end

local curScale = 1
local binders = {}

local function bind(obj, fn)
	table.insert(binders, { obj = obj, fn = fn })
	fn(curScale)
end

local function applyScale()
	for i = #binders, 1, -1 do
		local b = binders[i]
		if b.obj.Parent then
			b.fn(curScale)
		else
			table.remove(binders, i)
		end
	end
end

local function textSize(label, base)
	bind(label, function(s)
		label.TextSize = base * s
	end)
end

local function padS(parent, t, b, l, r)
	local u = new("UIPadding", {}, parent)
	bind(u, function(s)
		u.PaddingTop = UDim.new(0, t * s)
		u.PaddingBottom = UDim.new(0, b * s)
		u.PaddingLeft = UDim.new(0, l * s)
		u.PaddingRight = UDim.new(0, r * s)
	end)
	return u
end

local logos = {}
local function makeImage(props, parent)
	props.BackgroundTransparency = 1
	props.BorderSizePixel = 0
	props.Image = imageAsset
	props.ScaleType = Enum.ScaleType.Fit
	local img = new("ImageLabel", props, parent)
	table.insert(logos, img)
	return img
end

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local gui = new("ScreenGui", {
	Name = "GhostCode", ResetOnSpawn = false, DisplayOrder = 50,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

local win = new("Frame", {
	Size = UDim2.fromOffset(BASE.W, BASE.H),
	Position = UDim2.new(0.5, -BASE.W / 2, 0.5, -BASE.H / 2),
	BackgroundColor3 = BLACK, BackgroundTransparency = 0, BorderSizePixel = 0, ClipsDescendants = true,
}, gui)
round(win, UDim.new(0, 14))

local header = new("Frame", { BackgroundTransparency = 1 }, win)
bind(header, function(s)
	header.Size = UDim2.new(1, 0, 0, BASE.HEADER * s)
end)

local logo = makeImage({ Name = "Logo" }, header)
bind(logo, function(s)
	logo.Size = UDim2.fromOffset(BASE.LOGO * s, BASE.LOGO * s)
	logo.Position = UDim2.fromOffset(12 * s, (BASE.HEADER - BASE.LOGO) / 2 * s)
end)

local title = new("TextLabel", {
	BackgroundTransparency = 1, Font = FONT_PIXEL, Text = "GhostCode", TextColor3 = WHITE,
	TextXAlignment = Enum.TextXAlignment.Left,
}, header)
bind(title, function(s)
	local x = (12 + BASE.LOGO + 10) * s
	title.Position = UDim2.fromOffset(x, 0)
	title.Size = UDim2.new(1, -(x + 70 * s), 1, 0)
	title.TextSize = BASE.TITLE * s
end)

local function headerBtn(text, idx)
	local b = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = HOVER, BackgroundTransparency = 1,
		BorderSizePixel = 0, Font = FONT_BOLD, Text = text, TextColor3 = WHITE, AutoButtonColor = false,
	}, header)
	round(b, UDim.new(0, 8))
	bind(b, function(s)
		b.Size = UDim2.fromOffset(26 * s, 26 * s)
		b.Position = UDim2.new(1, -(8 + (idx - 1) * 30) * s, 0.5, 0)
		b.TextSize = 18 * s
	end)
	b.MouseEnter:Connect(function()
		b.BackgroundTransparency = 0
	end)
	b.MouseLeave:Connect(function()
		b.BackgroundTransparency = 1
	end)
	return b
end
local btnClose = headerBtn("×", 1)
local btnMin = headerBtn("–", 2)

local body = new("Frame", { BackgroundTransparency = 1 }, win)
bind(body, function(s)
	body.Position = UDim2.fromOffset(0, BASE.HEADER * s)
	body.Size = UDim2.new(1, 0, 1, -BASE.HEADER * s)
end)

local log = new("ScrollingFrame", {
	BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 2, ScrollBarImageColor3 = SOFT,
	CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
}, body)
local logList = new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, log)
bind(log, function(s)
	log.Size = UDim2.new(1, 0, 1, -BASE.DOCK * s)
	logList.Padding = UDim.new(0, 14 * s)
end)
padS(log, 6, 8, BASE.PAD, BASE.PAD)

local welcome = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), BackgroundTransparency = 1 }, body)
bind(welcome, function(s)
	welcome.Position = UDim2.new(0, BASE.PAD * s, 0.5, -BASE.DOCK * s / 2)
	welcome.Size = UDim2.new(1, -2 * BASE.PAD * s, 0, (BASE.WLOGO + 8) * s)
end)
local wList = new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder,
	VerticalAlignment = Enum.VerticalAlignment.Center,
}, welcome)
bind(wList, function(s)
	wList.Padding = UDim.new(0, BASE.GAP * s)
end)

local wlogo = makeImage({ LayoutOrder = 1 }, welcome)
bind(wlogo, function(s)
	wlogo.Size = UDim2.fromOffset(BASE.WLOGO * s, BASE.WLOGO * s)
end)

local hello = new("TextLabel", {
	LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = BLACK, BorderSizePixel = 0,
	Font = FONT_PIXEL, Text = "hello i am ghostcode", TextColor3 = WHITE,
	TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
}, welcome)
round(hello, UDim.new(0, 14))
stroke(hello, GRAY)
padS(hello, 9, 9, 13, 13)
textSize(hello, BASE.TEXT)
bind(hello, function(s)
	hello.Size = UDim2.new(1, -(BASE.WLOGO + BASE.GAP) * s - 2, 0, 0)
end)

local dock = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), BackgroundTransparency = 1 }, body)
bind(dock, function(s)
	dock.Size = UDim2.new(1, 0, 0, BASE.DOCK * s)
end)

local pill = new("Frame", {
	AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = BLACK, BorderSizePixel = 0,
}, dock)
round(pill, UDim.new(1, 0))
stroke(pill, GRAY)
bind(pill, function(s)
	pill.Position = UDim2.new(0.5, 0, 0, 8 * s)
	pill.Size = UDim2.new(1, -2 * BASE.PAD * s, 0, BASE.PILL * s)
end)

local caixa = new("TextBox", {
	BackgroundTransparency = 1, ClearTextOnFocus = false, Font = FONT, Text = "",
	PlaceholderText = "Escreva uma mensagem...", PlaceholderColor3 = SOFT,
	TextColor3 = WHITE, TextXAlignment = Enum.TextXAlignment.Left,
}, pill)
bind(caixa, function(s)
	caixa.Position = UDim2.fromOffset(18 * s, 0)
	caixa.Size = UDim2.new(1, -36 * s, 1, 0)
	caixa.TextSize = BASE.TEXT * s
end)

local footer = new("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1, Font = FONT,
	Text = "GhostCode pode cometer erros.", TextColor3 = SOFT,
}, dock)
bind(footer, function(s)
	footer.Position = UDim2.new(0.5, 0, 0, (8 + BASE.PILL + 5) * s)
	footer.Size = UDim2.new(1, 0, 0, 14 * s)
	footer.TextSize = BASE.SMALL * s
end)

local resizing = false
local rdx, rdy = 0, 0
local startMouse = Vector2.new(0, 0)
local startSize = Vector2.new(0, 0)

local function makeGrip(props, dx, dy)
	props.BackgroundTransparency = 1
	props.Text = ""
	props.AutoButtonColor = false
	props.BorderSizePixel = 0
	props.ZIndex = 10
	local g = new("TextButton", props, win)
	g.InputBegan:Connect(function(i)
		if isPress(i) then
			resizing = true
			rdx, rdy = dx, dy
			startMouse = Vector2.new(i.Position.X, i.Position.Y)
			startSize = Vector2.new(win.AbsoluteSize.X, win.AbsoluteSize.Y)
		end
	end)
	return g
end

local gripRight = makeGrip({}, 1, 0)
bind(gripRight, function(s)
	gripRight.Position = UDim2.new(1, -6, 0, BASE.HEADER * s)
	gripRight.Size = UDim2.new(0, 6, 1, -BASE.HEADER * s - 20)
end)
local gripBottom = makeGrip({ Position = UDim2.new(0, 10, 1, -6), Size = UDim2.new(1, -30, 0, 6) }, 0, 1)
local gripCorner = makeGrip({ Position = UDim2.new(1, -18, 1, -18), Size = UDim2.fromOffset(18, 18) }, 1, 1)

local function tick(x, y, w)
	new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, 1),
		BackgroundColor3 = SOFT, BorderSizePixel = 0, Rotation = -45,
	}, gripCorner)
end
tick(11, 11, 10)
tick(13.5, 13.5, 5)

local dragging = false
local dragStart = Vector2.new(0, 0)
local posStart = win.Position

header.InputBegan:Connect(function(i)
	if isPress(i) then
		dragging = true
		dragStart = Vector2.new(i.Position.X, i.Position.Y)
		posStart = win.Position
	end
end)

UIS.InputChanged:Connect(function(i)
	if i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch then
		return
	end
	local m = Vector2.new(i.Position.X, i.Position.Y)
	if dragging then
		local d = m - dragStart
		win.Position = UDim2.new(
			posStart.X.Scale, posStart.X.Offset + d.X,
			posStart.Y.Scale, posStart.Y.Offset + d.Y
		)
	elseif resizing then
		local d = m - startMouse
		local w = win.AbsoluteSize.X
		local h = win.AbsoluteSize.Y
		if rdx ~= 0 then
			w = math.clamp(startSize.X + d.X, MIN_W, MAX_W)
		end
		if rdy ~= 0 then
			h = math.clamp(startSize.Y + d.Y, MIN_H, MAX_H)
		end
		win.Size = UDim2.fromOffset(w, h)
	end
end)

UIS.InputEnded:Connect(function(i)
	if isPress(i) then
		dragging = false
		resizing = false
	end
end)

local minimized = false
local function recompute()
	if minimized then
		return
	end
	local w, h = win.AbsoluteSize.X, win.AbsoluteSize.Y
	if w <= 0 or h <= 0 then
		return
	end
	curScale = math.clamp(math.sqrt((w * h) / (BASE.W * BASE.H)), 0.8, 2.2)
	applyScale()
end
win:GetPropertyChangedSignal("AbsoluteSize"):Connect(recompute)

local order = 0
local function nextOrder()
	order += 1
	return order
end

local function toBottom()
	task.delay(0.05, function()
		log.CanvasPosition = Vector2.new(0, 1e6)
	end)
end

local function addUser(text)
	local row = new("Frame", {
		LayoutOrder = nextOrder(), Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
	}, log)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right,
	}, row)
	local b = new("TextLabel", {
		Size = UDim2.new(0, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.XY, BackgroundColor3 = BLACK,
		BorderSizePixel = 0, Font = FONT, Text = text, TextColor3 = WHITE,
		TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
	}, row)
	round(b, UDim.new(0, 16))
	stroke(b, GRAY)
	padS(b, 8, 8, 13, 13)
	textSize(b, BASE.TEXT)
	local limit = new("UISizeConstraint", {}, b)
	bind(limit, function(s)
		limit.MaxSize = Vector2.new(math.max(win.AbsoluteSize.X * 0.78, 120), math.huge)
	end)
	toBottom()
end

local function addBot()
	local row = new("Frame", {
		LayoutOrder = nextOrder(), Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
	}, log)
	local rl = new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder,
	}, row)
	bind(rl, function(s)
		rl.Padding = UDim.new(0, BASE.GAP * s)
	end)

	local av = makeImage({ LayoutOrder = 1 }, row)
	bind(av, function(s)
		av.Size = UDim2.fromOffset(BASE.AVATAR * s, BASE.AVATAR * s)
	end)

	local l = new("TextLabel", {
		LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		Font = FONT, Text = "", TextColor3 = WHITE, TextWrapped = true, LineHeight = 1.25,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
	}, row)
	padS(l, 5, 0, 0, 0)
	textSize(l, BASE.TEXT)
	bind(l, function(s)
		l.Size = UDim2.new(1, -(BASE.AVATAR + BASE.GAP) * s - 2, 0, 0)
	end)
	toBottom()
	return l
end

local busy = false

local function setFooter(r)
	local c = math.floor((r.confidence or 0) * 100 + 0.5)
	local mem = math.floor(Ai.Stats().reliability * 100 + 0.5)
	local src = (r.kind == "compose" or r.kind == "wiki" or r.kind == "wiki_partial") and "Wikipédia · " or ""
	if r.kind == "noknow" or r.kind == "error" or r.kind == "invalid" or r.kind == "ignored" then
		footer.Text = "GhostCode pode cometer erros."
	elseif r.kind == "learned" then
		footer.Text = string.format("Memória confiável %d%%", mem)
	else
		footer.Text = string.format("%sConfiança %d%% · Memória %d%%", src, c, mem)
	end
end

local function respond(q)
	busy = true
	welcome.Visible = false
	addUser(q)

	local bot = addBot()
	local result
	task.spawn(function()
		local ok, r = pcall(askBrain, q)
		result = ok and r or { kind = "error", answer = "Erro interno: " .. tostring(r), confidence = 0 }
	end)

	local t0 = os.clock()
	local n = 0
	while result == nil or os.clock() - t0 < 0.4 do
		n += 1
		bot.Text = "Pensando" .. string.rep(".", n % 4)
		bot.TextTransparency = 0.5 + 0.4 * math.sin((os.clock() - t0) * 7)
		task.wait(0.08)
	end

	local full = result.answer
	setFooter(result)
	if result.kind == "learned" then
		task.spawn(function()
			pcall(Ai.Save, SAVE_FILE)
		end)
	end
	bot.TextTransparency = 0
	bot.Text = full
	bot.MaxVisibleGraphemes = 0
	for i = 1, utf8.len(full) or #full do
		bot.MaxVisibleGraphemes = i
		task.wait(0.012)
	end
	bot.MaxVisibleGraphemes = -1
	toBottom()
	busy = false
end

local function submit(q)
	q = string.match(q or "", "^%s*(.-)%s*$") or ""
	if q == "" or busy then
		return
	end
	caixa.Text = ""
	task.spawn(respond, q)
end

caixa.FocusLost:Connect(function(enter)
	if enter then
		submit(caixa.Text)
		caixa:CaptureFocus()
	end
end)

local lastH = BASE.H
btnMin.MouseButton1Click:Connect(function()
	if not minimized then
		lastH = win.AbsoluteSize.Y
		minimized = true
		win.Size = UDim2.fromOffset(win.AbsoluteSize.X, BASE.HEADER * curScale)
	else
		minimized = false
		win.Size = UDim2.fromOffset(win.AbsoluteSize.X, lastH)
	end
	body.Visible = not minimized
	gripRight.Visible = not minimized
	gripBottom.Visible = not minimized
	gripCorner.Visible = not minimized
end)

btnClose.MouseButton1Click:Connect(function()
	gui:Destroy()
end)

task.defer(recompute)

local function setImages(id)
	imageAsset = "rbxassetid://" .. id
	for _, l in logos do
		l.Image = imageAsset
	end
end

task.spawn(function()
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfo(IMAGE_ID, Enum.InfoType.Asset)
	end)
	if not ok then
		warn("[GhostCode] Não consegui ler o asset " .. IMAGE_ID .. ": " .. tostring(info))
	elseif info.AssetTypeId == Enum.AssetType.Decal.Value then
		warn("[GhostCode] " .. IMAGE_ID .. " é um Decal. Procurando a Image correspondente...")
		for i = 1, 30 do
			local okI, other = pcall(function()
				return MarketplaceService:GetProductInfo(IMAGE_ID - i, Enum.InfoType.Asset)
			end)
			if okI and other and other.AssetTypeId == Enum.AssetType.Image.Value
				and other.Name == info.Name and other.Creator.CreatorTargetId == info.Creator.CreatorTargetId then
				print("[GhostCode] Image encontrada: " .. (IMAGE_ID - i) .. " (use este ID no script)")
				setImages(IMAGE_ID - i)
				break
			end
			task.wait(0.1)
		end
	elseif info.AssetTypeId == Enum.AssetType.Image.Value then
		print("[GhostCode] " .. IMAGE_ID .. " é uma Image.")
	else
		warn("[GhostCode] Tipo de asset inesperado: " .. tostring(info.AssetTypeId))
	end
	ContentProvider:PreloadAsync({ logo }, function(id, status)
		print("[GhostCode] carregamento da imagem:", status.Name)
	end)
end)

task.spawn(function()
	while gui.Parent do
		task.wait(Sync.Interval)
		if Sync.Url ~= "" then pcall(syncStep) end
	end
end)

task.spawn(function()
	local rounds = 0
	while gui.Parent do
		task.wait(4)
		local st = Ai.Stats()
		if not busy and st.memories > 0 and st.reliability < 0.98 then
			pcall(Ai.Consolidate)
			rounds += 1
			if rounds % 15 == 0 then pcall(Ai.Save, SAVE_FILE) end
		end
	end
end)
