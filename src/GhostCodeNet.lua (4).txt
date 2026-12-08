local SYNC_URL = "http://0.0.0.0:8080"
local SYNC_TOKEN = "GhostCodeTokenx"
local BACKGROUND_TRAINING = true
local USE_VOICE = true --  ATENÇÃO VOCÊ PRECISA COLOCAR O GhostCode_voice.json NO SEU WORKSPACE DO NAVEGADOR 

-- RoLLM (MIT) Copyright (c) 2024-2026 rustyspotted: GPT, tokenizador BPE, AdamW e amostragem (convertido e embutido)
local RoLLM = (function()
if not table.create then
table.create = function(n, v)
local t = {}
if v ~= nil then
if math.type and math.type(v) == "integer" then v = v + 0.0 end
for i = 1, n do t[i] = v end
end
return t
end
end
if not table.clear then
table.clear = function(t) for k in pairs(t) do t[k] = nil end end
end
if not table.clone then
table.clone = function(t)
local c = {}
for k, v in pairs(t) do c[k] = v end
return setmetatable(c, getmetatable(t))
end
end
if not table.freeze then table.freeze = function(t) return t end end
if not table.isfrozen then table.isfrozen = function() return false end end
if not table.find then
table.find = function(t, v, init)
for i = init or 1, #t do if t[i] == v then return i end end
return nil
end
end
if not math.clamp then math.clamp = function(x, lo, hi) if x < lo then return lo elseif x > hi then return hi end return x end end
if not math.sign then math.sign = function(x) if x > 0 then return 1 elseif x < 0 then return -1 end return 0 end end
if not math.round then math.round = function(x) if x >= 0 then return math.floor(x + 0.5) end return -math.floor(-x + 0.5) end end
local __iter = function(a, b, c)
if type(a) == "table" and b == nil and c == nil then
return next, a, nil
end
return a, b, c
end
local __mods, __cache = {}, {}
local function __resolve(dir, p)
if p:sub(1, 6) == "@self/" then p = "./" .. p:sub(7) end
local parts = {}
for seg in (dir .. "/" .. p):gmatch("[^/]+") do
if seg == ".." then parts[#parts] = nil
elseif seg ~= "." and seg ~= "" then parts[#parts + 1] = seg end
end
local path = table.concat(parts, "/")
if __mods[path] then return path end
if __mods[path .. "/init"] then return path .. "/init" end
error("modulo nao encontrado: " .. path .. " (de " .. dir .. ")", 2)
end
local function __load(path)
local c = __cache[path]
if c ~= nil then return c[1] end
local fn = __mods[path]
local dir = path:match("^(.*)/[^/]*$") or ""
if path:match("/init$") or path == "init" then dir = path:gsub("/?init$", "") end
local value = fn(function(p) return __load(__resolve(dir, p)) end)
__cache[path] = { value }
return value
end
__mods['Config/ModelConfig'] = function(require)
--!strict
local Validate = require("../Util/Validate")
local ModelConfig = {}
ModelConfig.schema = {
vocabSize = { type = "integer", min = 2 },
blockSize = { type = "integer", min = 1, max = 4096, default = 64 },
dModel = { type = "integer", min = 1, default = 64 },
numHeads = { type = "integer", min = 1, default = 4 },
numLayers = { type = "integer", min = 1, max = 64, default = 2 },
dFF = { type = "integer", min = 1, optional = true },
dropout = { type = "number", min = 0, max = 0.95, default = 0 },
activation = { type = "string", oneOf = { "gelu", "relu" }, default = "gelu" },
norm = { type = "string", oneOf = { "layernorm", "rmsnorm" }, default = "layernorm" },
positional = { type = "string", oneOf = { "learned", "sinusoidal" }, default = "learned" },
tieWeights = { type = "boolean", default = true },
bias = { type = "boolean", default = true },
initStd = { type = "number", min = 0, default = 0.02 },
seed = { type = "integer", min = 0, default = 1337 },
}
local rules = {
function(c)
if c.dModel % c.numHeads ~= 0 then
return string.format("numHeads: must divide dModel (%d %% %d ~= 0)", c.dModel, c.numHeads)
end
return nil
end,
}
function ModelConfig.resolve(partial)
local config = Validate.check("ModelConfig", partial, ModelConfig.schema, rules)
if config.dFF == nil then
config.dFF = 4 * config.dModel
end
return config
end
ModelConfig.presets = {
-- 42,880 parameters: unit tests, smoke runs.
nano = { dModel = 32, numHeads = 2, numLayers = 2, blockSize = 32 },
-- 136,960 parameters: NPC dialogue; trains in minutes on a laptop.
micro = { dModel = 64, numHeads = 4, numLayers = 2, blockSize = 64 },
-- 508,992 parameters: larger corpora; train offline or in Studio.
small = { dModel = 96, numHeads = 4, numLayers = 4, blockSize = 128 },
-- 1,958,400 parameters: offline training under Lune.
base = { dModel = 160, numHeads = 8, numLayers = 6, blockSize = 128 },
}
function ModelConfig.preset(name, overrides)
local base = ModelConfig.presets[name]
if not base then
local names = {}
for k in __iter(ModelConfig.presets) do
table.insert(names, k)
end
table.sort(names)
error(string.format("Unknown preset '%s' (available: %s)", name, table.concat(names, ", ")), 2)
end
local merged = table.clone(base)
for k, v in __iter((overrides or {})) do
merged[k] = v
end
return ModelConfig.resolve(merged)
end
return ModelConfig
end
__mods['Core/Ops'] = function(require)
--!strict
--!native
--!optimize 2
local Tensor = require("./Tensor")
local Random = require("./Random")
local Ops = {}
-- Matrix-multiply kernels (all accumulate into `out`) ------------------------
-- out[m x n] += A[m x k] * B[k x n]
local function kernelAB(A, B, m, k, n, out)
for i = 0, m - 1 do
local aBase = i * k
local oBase = i * n
for p = 1, k do
local av = A[aBase + p]
if av ~= 0 then
local bBase = (p - 1) * n
for j = 1, n do
out[oBase + j] = out[oBase + j] + (av * B[bBase + j])
end
end
end
end
end
-- out[m x n] += A[m x k] * B[n x k]^T
local function kernelABt(A, B, m, k, n, out)
for i = 0, m - 1 do
local aBase = i * k
local oBase = i * n
for j = 0, n - 1 do
local bBase = j * k
local sum = 0
for p = 1, k do
sum = sum + (A[aBase + p] * B[bBase + p])
end
out[oBase + j + 1] = out[oBase + j + 1] + (sum)
end
end
end
-- out[k x n] += A[m x k]^T * B[m x n]
local function kernelAtB(A, B, m, k, n, out)
for i = 0, m - 1 do
local aBase = i * k
local bBase = i * n
for p = 0, k - 1 do
local av = A[aBase + p + 1]
if av ~= 0 then
local oBase = p * n
for j = 1, n do
out[oBase + j] = out[oBase + j] + (av * B[bBase + j])
end
end
end
end
end
Ops.kernels = { AB = kernelAB, ABt = kernelABt, AtB = kernelAtB }
local function shapeError(op, a, b)
error(string.format("Ops.%s: incompatible shapes %dx%d and %dx%d", op, a.rows, a.cols, b.rows, b.cols), 3)
end
-- Linear algebra -------------------------------------------------------------
-- a[m x k] @ b[k x n]
function Ops.matmul(a, b)
if a.cols ~= b.rows then
shapeError("matmul", a, b)
end
local m, k, n = a.rows, a.cols, b.cols
local out = table.create(m * n, 0)
kernelAB(a.data, b.data, m, k, n, out)
return Tensor.fromOp(out, m, n, { a, b }, function(o)
local go = o.grad
if a.requiresGrad then
kernelABt(go, b.data, m, n, k, Tensor.ensureGrad(a))
end
if b.requiresGrad then
kernelAtB(a.data, go, m, k, n, Tensor.ensureGrad(b))
end
end, "matmul")
end
-- a[m x k] @ b[n x k]^T  (attention scores, tied output projection)
function Ops.matmulT(a, b)
if a.cols ~= b.cols then
shapeError("matmulT", a, b)
end
local m, k, n = a.rows, a.cols, b.rows
local out = table.create(m * n, 0)
kernelABt(a.data, b.data, m, k, n, out)
return Tensor.fromOp(out, m, n, { a, b }, function(o)
local go = o.grad
if a.requiresGrad then
kernelAB(go, b.data, m, n, k, Tensor.ensureGrad(a))
end
if b.requiresGrad then
kernelAtB(go, a.data, m, n, k, Tensor.ensureGrad(b))
end
end, "matmulT")
end
function Ops.transpose(a)
local m, n = a.rows, a.cols
local src = a.data
local out = table.create(m * n, 0)
for i = 0, m - 1 do
for j = 0, n - 1 do
out[j * m + i + 1] = src[i * n + j + 1]
end
end
return Tensor.fromOp(out, n, m, { a }, function(o)
local go = o.grad
local ga = Tensor.ensureGrad(a)
for i = 0, m - 1 do
for j = 0, n - 1 do
ga[i * n + j + 1] = ga[i * n + j + 1] + (go[j * m + i + 1])
end
end
end, "transpose")
end
-- Elementwise ----------------------------------------------------------------
function Ops.add(a, b)
if a.rows ~= b.rows or a.cols ~= b.cols then
shapeError("add", a, b)
end
local n = a.rows * a.cols
local ad, bd = a.data, b.data
local out = table.create(n, 0)
for i = 1, n do
out[i] = ad[i] + bd[i]
end
return Tensor.fromOp(out, a.rows, a.cols, { a, b }, function(o)
local go = o.grad
if a.requiresGrad then
local ga = Tensor.ensureGrad(a)
for i = 1, n do
ga[i] = ga[i] + (go[i])
end
end
if b.requiresGrad then
local gb = Tensor.ensureGrad(b)
for i = 1, n do
gb[i] = gb[i] + (go[i])
end
end
end, "add")
end
-- a[m x n] + row[1 x n], broadcast over rows (bias add)
function Ops.addRow(a, row)
if row.rows ~= 1 or row.cols ~= a.cols then
shapeError("addRow", a, row)
end
local m, n = a.rows, a.cols
local ad, rd = a.data, row.data
local out = table.create(m * n, 0)
for i = 0, m - 1 do
local base = i * n
for j = 1, n do
out[base + j] = ad[base + j] + rd[j]
end
end
return Tensor.fromOp(out, m, n, { a, row }, function(o)
local go = o.grad
if a.requiresGrad then
local ga = Tensor.ensureGrad(a)
for i = 1, m * n do
ga[i] = ga[i] + (go[i])
end
end
if row.requiresGrad then
local gr = Tensor.ensureGrad(row)
for i = 0, m - 1 do
local base = i * n
for j = 1, n do
gr[j] = gr[j] + (go[base + j])
end
end
end
end, "addRow")
end
function Ops.mul(a, b)
if a.rows ~= b.rows or a.cols ~= b.cols then
shapeError("mul", a, b)
end
local n = a.rows * a.cols
local ad, bd = a.data, b.data
local out = table.create(n, 0)
for i = 1, n do
out[i] = ad[i] * bd[i]
end
return Tensor.fromOp(out, a.rows, a.cols, { a, b }, function(o)
local go = o.grad
if a.requiresGrad then
local ga = Tensor.ensureGrad(a)
for i = 1, n do
ga[i] = ga[i] + (go[i] * bd[i])
end
end
if b.requiresGrad then
local gb = Tensor.ensureGrad(b)
for i = 1, n do
gb[i] = gb[i] + (go[i] * ad[i])
end
end
end, "mul")
end
function Ops.scale(a, s)
local n = a.rows * a.cols
local ad = a.data
local out = table.create(n, 0)
for i = 1, n do
out[i] = ad[i] * s
end
return Tensor.fromOp(out, a.rows, a.cols, { a }, function(o)
local go = o.grad
local ga = Tensor.ensureGrad(a)
for i = 1, n do
ga[i] = ga[i] + (go[i] * s)
end
end, "scale")
end
function Ops.sum(a)
local n = a.rows * a.cols
local ad = a.data
local total = 0
for i = 1, n do
total = total + (ad[i])
end
return Tensor.fromOp({ total }, 1, 1, { a }, function(o)
local g = (o.grad)[1]
local ga = Tensor.ensureGrad(a)
for i = 1, n do
ga[i] = ga[i] + (g)
end
end, "sum")
end
function Ops.mean(a)
return Ops.scale(Ops.sum(a), 1 / (a.rows * a.cols))
end
-- Activations ----------------------------------------------------------------
function Ops.relu(a)
local n = a.rows * a.cols
local ad = a.data
local out = table.create(n, 0)
for i = 1, n do
local v = ad[i]
out[i] = (function() if v > 0 then return v else return 0 end end)()
end
return Tensor.fromOp(out, a.rows, a.cols, { a }, function(o)
local go = o.grad
local ga = Tensor.ensureGrad(a)
for i = 1, n do
if ad[i] > 0 then
ga[i] = ga[i] + (go[i])
end
end
end, "relu")
end
local GELU_C = math.sqrt(2 / math.pi)
local GELU_K = 0.044715
-- GELU, tanh approximation (as used by GPT-2).
function Ops.gelu(a)
local n = a.rows * a.cols
local ad = a.data
local out = table.create(n, 0)
local th = table.create(n, 0)
for i = 1, n do
local x = ad[i]
local t = math.tanh(GELU_C * (x + GELU_K * x * x * x))
th[i] = t
out[i] = 0.5 * x * (1 + t)
end
return Tensor.fromOp(out, a.rows, a.cols, { a }, function(o)
local go = o.grad
local ga = Tensor.ensureGrad(a)
for i = 1, n do
local x = ad[i]
local t = th[i]
local du = GELU_C * (1 + 3 * GELU_K * x * x)
ga[i] = ga[i] + (go[i] * (0.5 * (1 + t) + 0.5 * x * (1 - t * t) * du))
end
end, "gelu")
end
function Ops.tanh(a)
local n = a.rows * a.cols
local ad = a.data
local out = table.create(n, 0)
for i = 1, n do
out[i] = math.tanh(ad[i])
end
return Tensor.fromOp(out, a.rows, a.cols, { a }, function(o)
local go = o.grad
local ga = Tensor.ensureGrad(a)
for i = 1, n do
local t = out[i]
ga[i] = ga[i] + (go[i] * (1 - t * t))
end
end, "tanh")
end
-- Attention ------------------------------------------------------------------
function Ops.causalSoftmax(scores, scale, offset)
local m, n = scores.rows, scores.cols
local sd = scores.data
local out = table.create(m * n, 0)
for r = 1, m do
local base = (r - 1) * n
local limit = math.min(n, offset + r)
local maxv = -math.huge
for c = 1, limit do
local v = sd[base + c] * scale
if v > maxv then
maxv = v
end
end
local total = 0
for c = 1, limit do
local e = math.exp(sd[base + c] * scale - maxv)
out[base + c] = e
total = total + (e)
end
local inv = 1 / total
for c = 1, limit do
out[base + c] = out[base + c] * (inv)
end
end
return Tensor.fromOp(out, m, n, { scores }, function(o)
local go = o.grad
local gs = Tensor.ensureGrad(scores)
for r = 1, m do
local base = (r - 1) * n
local limit = math.min(n, offset + r)
local dot = 0
for c = 1, limit do
dot = dot + (out[base + c] * go[base + c])
end
for c = 1, limit do
gs[base + c] = gs[base + c] + (scale * out[base + c] * (go[base + c] - dot))
end
end
end, "causalSoftmax")
end
function Ops.softmax(scores, scale)
return Ops.causalSoftmax(scores, scale or 1, math.huge)
end
-- Normalization --------------------------------------------------------------
function Ops.layerNorm(x, gamma, beta, eps)
local m, n = x.rows, x.cols
assert(gamma.rows == 1 and gamma.cols == n, "Ops.layerNorm: gamma must be 1 x cols")
local e = eps or 1e-5
local xd, gd = x.data, gamma.data
local bd = (function() if beta then return beta.data else return nil end end)()
local out = table.create(m * n, 0)
local xhat = table.create(m * n, 0)
local rstd = table.create(m, 0)
for r = 0, m - 1 do
local base = r * n
local mean = 0
for c = 1, n do
mean = mean + (xd[base + c])
end
mean = mean / (n)
local var = 0
for c = 1, n do
local d = xd[base + c] - mean
var = var + (d * d)
end
var = var / (n)
local rs = 1 / math.sqrt(var + e)
rstd[r + 1] = rs
for c = 1, n do
local h = (xd[base + c] - mean) * rs
xhat[base + c] = h
out[base + c] = h * gd[c] + ((function() if bd then return bd[c] else return 0 end end)())
end
end
local parents = (function() if beta then return { x, gamma, beta } else return { x, gamma } end end)()
return Tensor.fromOp(out, m, n, parents, function(o)
local go = o.grad
if gamma.requiresGrad then
local gg = Tensor.ensureGrad(gamma)
for i = 0, m - 1 do
local base = i * n
for c = 1, n do
gg[c] = gg[c] + (go[base + c] * xhat[base + c])
end
end
end
if beta and beta.requiresGrad then
local gb = Tensor.ensureGrad(beta)
for i = 0, m - 1 do
local base = i * n
for c = 1, n do
gb[c] = gb[c] + (go[base + c])
end
end
end
if x.requiresGrad then
local gx = Tensor.ensureGrad(x)
for i = 0, m - 1 do
local base = i * n
local meanD, meanDH = 0, 0
for c = 1, n do
local d = go[base + c] * gd[c]
meanD = meanD + (d)
meanDH = meanDH + (d * xhat[base + c])
end
meanD = meanD / (n)
meanDH = meanDH / (n)
local rs = rstd[i + 1]
for c = 1, n do
local d = go[base + c] * gd[c]
gx[base + c] = gx[base + c] + (rs * (d - meanD - xhat[base + c] * meanDH))
end
end
end
end, "layerNorm")
end
-- RMSNorm (Zhang & Sennrich, 2019): no mean-centering and no bias.
function Ops.rmsNorm(x, gamma, eps)
local m, n = x.rows, x.cols
assert(gamma.rows == 1 and gamma.cols == n, "Ops.rmsNorm: gamma must be 1 x cols")
local e = eps or 1e-6
local xd, gd = x.data, gamma.data
local out = table.create(m * n, 0)
local inv = table.create(m, 0)
for r = 0, m - 1 do
local base = r * n
local ms = 0
for c = 1, n do
local v = xd[base + c]
ms = ms + (v * v)
end
local rs = 1 / math.sqrt(ms / n + e)
inv[r + 1] = rs
for c = 1, n do
out[base + c] = xd[base + c] * rs * gd[c]
end
end
return Tensor.fromOp(out, m, n, { x, gamma }, function(o)
local go = o.grad
if gamma.requiresGrad then
local gg = Tensor.ensureGrad(gamma)
for r = 0, m - 1 do
local base = r * n
local rs = inv[r + 1]
for c = 1, n do
gg[c] = gg[c] + (go[base + c] * xd[base + c] * rs)
end
end
end
if x.requiresGrad then
local gx = Tensor.ensureGrad(x)
for r = 0, m - 1 do
local base = r * n
local rs = inv[r + 1]
local dot = 0
for c = 1, n do
dot = dot + (go[base + c] * gd[c] * xd[base + c] * rs)
end
dot = dot / (n)
for c = 1, n do
local h = xd[base + c] * rs
gx[base + c] = gx[base + c] + (rs * (go[base + c] * gd[c] - h * dot))
end
end
end
end, "rmsNorm")
end
-- Indexing -------------------------------------------------------------------
-- Gathers rows of `weight` (V x D) for each id; backward scatter-adds.
function Ops.embedding(weight, ids)
local t = #ids
local d = weight.cols
local wd = weight.data
local out = table.create(t * d, 0)
for i = 1, t do
local id = ids[i]
if id < 1 or id > weight.rows or id % 1 ~= 0 then
error(string.format("Ops.embedding: id %s out of range 1..%d", tostring(id), weight.rows), 2)
end
table.move(wd, (id - 1) * d + 1, id * d, (i - 1) * d + 1, out)
end
local saved = table.clone(ids)
return Tensor.fromOp(out, t, d, { weight }, function(o)
local go = o.grad
local gw = Tensor.ensureGrad(weight)
for i = 1, t do
local wBase = (saved[i] - 1) * d
local oBase = (i - 1) * d
for c = 1, d do
gw[wBase + c] = gw[wBase + c] + (go[oBase + c])
end
end
end, "embedding")
end
-- Rows [start, start + count) of `a`.
function Ops.sliceRows(a, start, count)
assert(start >= 1 and start + count - 1 <= a.rows, "Ops.sliceRows: out of range")
local n = a.cols
local out = table.create(count * n, 0)
table.move(a.data, (start - 1) * n + 1, (start + count - 1) * n, 1, out)
return Tensor.fromOp(out, count, n, { a }, function(o)
local go = o.grad
local ga = Tensor.ensureGrad(a)
local offset = (start - 1) * n
for i = 1, count * n do
ga[offset + i] = ga[offset + i] + (go[i])
end
end, "sliceRows")
end
-- Columns [start, start + count) of `a`.
function Ops.sliceCols(a, start, count)
assert(start >= 1 and start + count - 1 <= a.cols, "Ops.sliceCols: out of range")
local m, n = a.rows, a.cols
local ad = a.data
local out = table.create(m * count, 0)
for r = 0, m - 1 do
table.move(ad, r * n + start, r * n + start + count - 1, r * count + 1, out)
end
return Tensor.fromOp(out, m, count, { a }, function(o)
local go = o.grad
local ga = Tensor.ensureGrad(a)
for r = 0, m - 1 do
local src = r * count
local dst = r * n + start - 1
for c = 1, count do
ga[dst + c] = ga[dst + c] + (go[src + c])
end
end
end, "sliceCols")
end
function Ops.concatCols(parts)
local m = parts[1].rows
local total = 0
for _, p in __iter(parts) do
assert(p.rows == m, "Ops.concatCols: row counts differ")
total = total + (p.cols)
end
local out = table.create(m * total, 0)
local colOffset = 0
for _, p in __iter(parts) do
local pc = p.cols
for r = 0, m - 1 do
table.move(p.data, r * pc + 1, (r + 1) * pc, r * total + colOffset + 1, out)
end
colOffset = colOffset + (pc)
end
return Tensor.fromOp(out, m, total, parts, function(o)
local go = o.grad
local offset = 0
for _, p in __iter(parts) do
local pc = p.cols
if p.requiresGrad then
local gp = Tensor.ensureGrad(p)
for r = 0, m - 1 do
local src = r * total + offset
local dst = r * pc
for c = 1, pc do
gp[dst + c] = gp[dst + c] + (go[src + c])
end
end
end
offset = offset + (pc)
end
end, "concatCols")
end
function Ops.concatRows(parts)
local n = parts[1].cols
local total = 0
for _, p in __iter(parts) do
assert(p.cols == n, "Ops.concatRows: column counts differ")
total = total + (p.rows)
end
local out = table.create(total * n, 0)
local offset = 0
for _, p in __iter(parts) do
table.move(p.data, 1, p.rows * n, offset + 1, out)
offset = offset + (p.rows * n)
end
return Tensor.fromOp(out, total, n, parts, function(o)
local go = o.grad
local start = 0
for _, p in __iter(parts) do
local count = p.rows * n
if p.requiresGrad then
local gp = Tensor.ensureGrad(p)
for i = 1, count do
gp[i] = gp[i] + (go[start + i])
end
end
start = start + (count)
end
end, "concatRows")
end
-- Regularization -------------------------------------------------------------
-- Inverted dropout: kept units are scaled by 1/(1-p) so eval needs no rescale.
function Ops.dropout(a, p, rng)
if p <= 0 then
return a
end
assert(p < 1, "Ops.dropout: p must be < 1")
local n = a.rows * a.cols
local ad = a.data
local keep = 1 / (1 - p)
local mask = table.create(n, 0)
local out = table.create(n, 0)
for i = 1, n do
if rng:float() >= p then
mask[i] = keep
out[i] = ad[i] * keep
end
end
return Tensor.fromOp(out, a.rows, a.cols, { a }, function(o)
local go = o.grad
local ga = Tensor.ensureGrad(a)
for i = 1, n do
ga[i] = ga[i] + (go[i] * mask[i])
end
end, "dropout")
end
-- Loss -----------------------------------------------------------------------
function Ops.crossEntropy(logits, targets, ignoreIndex)
local m, v = logits.rows, logits.cols
assert(#targets == m, "Ops.crossEntropy: need one target per row")
local ignore = ignoreIndex or 0
local ld = logits.data
local probs = table.create(m * v, 0)
local loss = 0
local count = 0
for r = 0, m - 1 do
local target = targets[r + 1]
if target ~= ignore then
if target < 1 or target > v then
error(string.format("Ops.crossEntropy: target %s out of range 1..%d", tostring(target), v), 2)
end
local base = r * v
local maxv = -math.huge
for c = 1, v do
local x = ld[base + c]
if x > maxv then
maxv = x
end
end
local total = 0
for c = 1, v do
local e = math.exp(ld[base + c] - maxv)
probs[base + c] = e
total = total + (e)
end
for c = 1, v do
probs[base + c] = probs[base + c] / (total)
end
loss = loss + (-(ld[base + target] - maxv - math.log(total)))
count = count + (1)
end
end
local denom = math.max(count, 1)
local saved = table.clone(targets)
return Tensor.fromOp({ loss / denom }, 1, 1, { logits }, function(o)
local g = (o.grad)[1] / denom
local gl = Tensor.ensureGrad(logits)
for r = 0, m - 1 do
local target = saved[r + 1]
if target ~= ignore then
local base = r * v
for c = 1, v do
gl[base + c] = gl[base + c] + (g * probs[base + c])
end
gl[base + target] = gl[base + target] - (g)
end
end
end, "crossEntropy")
end
return Ops
end
__mods['Core/Random'] = function(require)
--!strict
--!native
local Bits = require("../Util/Bits")
local TWO_32 = 4294967296
local Random = {}
Random.__index = Random
local function splitmix32(x)
x = (x + 0x9E3779B9) % TWO_32
local z = x
z = Bits.imul(bit32.bxor(z, bit32.rshift(z, 16)), 0x85EBCA6B)
z = Bits.imul(bit32.bxor(z, bit32.rshift(z, 13)), 0xC2B2AE35)
z = bit32.bxor(z, bit32.rshift(z, 16))
return x, z
end
function Random.new(seed)
local s = (math.floor(seed or 0x5EED) % TWO_32)
local self = setmetatable({}, Random)
s, self.s0 = splitmix32(s)
s, self.s1 = splitmix32(s)
s, self.s2 = splitmix32(s)
s, self.s3 = splitmix32(s)
if self.s0 == 0 and self.s1 == 0 and self.s2 == 0 and self.s3 == 0 then
self.s0 = 1
end
self._spare = nil
return self
end
function Random.nextU32(self)
local s0, s1, s2, s3 = self.s0, self.s1, self.s2, self.s3
local result = (bit32.lrotate(s1 * 5 % TWO_32, 7) * 9) % TWO_32
local t = bit32.lshift(s1, 9)
s2 = bit32.bxor(s2, s0)
s3 = bit32.bxor(s3, s1)
s1 = bit32.bxor(s1, s2)
s0 = bit32.bxor(s0, s3)
s2 = bit32.bxor(s2, t)
s3 = bit32.lrotate(s3, 11)
self.s0, self.s1, self.s2, self.s3 = s0, s1, s2, s3
return result
end
-- Uniform in [0, 1).
function Random.float(self)
return self:nextU32() / TWO_32
end
-- Uniform integer in [lo, hi].
function Random.int(self, lo, hi)
assert(hi >= lo, "Random.int: empty range")
return lo + math.floor(self:float() * (hi - lo + 1))
end
-- Gaussian sample via Box-Muller (caches the second value).
function Random.normal(self, mean, std)
local z
if self._spare then
z = self._spare
self._spare = nil
else
local u1 = self:float()
while u1 <= 1e-300 do
u1 = self:float()
end
local u2 = self:float()
local r = math.sqrt(-2 * math.log(u1))
local theta = 2 * math.pi * u2
z = r * math.cos(theta)
self._spare = r * math.sin(theta)
end
return (mean or 0) + (std or 1) * z
end
-- Fisher-Yates in place; returns the list for chaining.
function Random.shuffle(self, list)
for i = #list, 2, -1 do
local j = self:int(1, i)
list[i], list[j] = list[j], list[i]
end
return list
end
-- Independent stream derived from this one (e.g. one per dropout layer).
function Random.fork(self)
return Random.new(self:nextU32())
end
function Random.getState(self)
return { self.s0, self.s1, self.s2, self.s3 }
end
function Random.setState(self, state)
self.s0, self.s1, self.s2, self.s3 = state[1], state[2], state[3], state[4]
self._spare = nil
end
return Random
end
__mods['Core/Tensor'] = function(require)
--!strict
--!native
--!optimize 2
local Random = require("./Random")
local Tensor = {}
local gradEnabled = true
-- Constructors ---------------------------------------------------------------
function Tensor.new(data, rows, cols, requiresGrad)
assert(rows >= 1 and cols >= 1, "Tensor.new: shape must be at least 1x1")
assert(#data == rows * cols, "Tensor.new: data length does not match shape")
return {
data = data,
rows = rows,
cols = cols,
grad = nil,
requiresGrad = requiresGrad == true,
name = nil,
parents = nil,
backwardFn = nil,
op = nil,
}
end
function Tensor.zeros(rows, cols, requiresGrad)
return Tensor.new(table.create(rows * cols, 0), rows, cols, requiresGrad)
end
function Tensor.full(rows, cols, value, requiresGrad)
return Tensor.new(table.create(rows * cols, value), rows, cols, requiresGrad)
end
function Tensor.fromRows(rowsData, requiresGrad)
local rows = #rowsData
local cols = #rowsData[1]
local data = table.create(rows * cols, 0)
for r = 1, rows do
local row = rowsData[r]
assert(#row == cols, "Tensor.fromRows: ragged rows")
local base = (r - 1) * cols
for c = 1, cols do
data[base + c] = row[c]
end
end
return Tensor.new(data, rows, cols, requiresGrad)
end
function Tensor.randn(rows, cols, rng, std, requiresGrad)
local n = rows * cols
local data = table.create(n, 0)
local s = std or 1
for i = 1, n do
data[i] = rng:normal(0, s)
end
return Tensor.new(data, rows, cols, requiresGrad)
end
function Tensor.uniform(rows, cols, rng, bound, requiresGrad)
local n = rows * cols
local data = table.create(n, 0)
for i = 1, n do
data[i] = (rng:float() * 2 - 1) * bound
end
return Tensor.new(data, rows, cols, requiresGrad)
end
-- Accessors ------------------------------------------------------------------
function Tensor.get(t, r, c)
return t.data[(r - 1) * t.cols + c]
end
function Tensor.set(t, r, c, v)
t.data[(r - 1) * t.cols + c] = v
end
function Tensor.row(t, r)
local out = table.create(t.cols, 0)
table.move(t.data, (r - 1) * t.cols + 1, r * t.cols, 1, out)
return out
end
function Tensor.toRows(t)
local out = table.create(t.rows)
for r = 1, t.rows do
out[r] = Tensor.row(t, r)
end
return out
end
function Tensor.numel(t)
return t.rows * t.cols
end
function Tensor.shape(t)
return string.format("%dx%d", t.rows, t.cols)
end
function Tensor.item(t)
assert(t.rows == 1 and t.cols == 1, "Tensor.item: tensor is not 1x1")
return t.data[1]
end
-- Copy without graph history.
function Tensor.detach(t)
return Tensor.new(table.clone(t.data), t.rows, t.cols, false)
end
function Tensor.copyFrom(dst, src)
assert(dst.rows == src.rows and dst.cols == src.cols, "Tensor.copyFrom: shape mismatch")
table.move(src.data, 1, #src.data, 1, dst.data)
end
-- Gradient mode --------------------------------------------------------------
function Tensor.isGradEnabled()
return gradEnabled
end
function Tensor.noGrad(fn)
local previous = gradEnabled
gradEnabled = false
local result = table.pack(pcall(fn))
gradEnabled = previous
if not result[1] then
error(result[2], 0)
end
return table.unpack(result, 2, result.n)
end
-- Graph construction (used by Ops) ------------------------------------------
function Tensor.ensureGrad(t)
local g = t.grad
if g == nil then
local fresh = table.create(t.rows * t.cols, 0)
t.grad = fresh
return fresh
end
return g
end
function Tensor.fromOp(
data,
rows,
cols,
parents,
backwardFn,
op
)
local out = Tensor.new(data, rows, cols, false)
if gradEnabled then
for _, p in __iter(parents) do
if p.requiresGrad then
out.requiresGrad = true
out.parents = parents
out.backwardFn = backwardFn
out.op = op
break
end
end
end
return out
end
-- Backpropagation ------------------------------------------------------------
local function topoSort(root)
local order = {}
local visited = {}
-- Iterative DFS: deep models would overflow the C stack with recursion.
local stack = { root }
local expanded = {}
while #stack > 0 do
local node = stack[#stack]
if visited[node] then
stack[#stack] = nil
elseif expanded[node] then
stack[#stack] = nil
visited[node] = true
table.insert(order, node)
else
expanded[node] = true
local parents = node.parents
if parents then
for _, p in __iter(parents) do
if p.requiresGrad and not visited[p] then
table.insert(stack, p)
end
end
end
end
end
return order
end
function Tensor.backward(root, seed, retainGraph)
assert(root.requiresGrad, "Tensor.backward: root does not require grad")
if seed then
assert(#seed == root.rows * root.cols, "Tensor.backward: seed shape mismatch")
else
assert(root.rows * root.cols == 1, "Tensor.backward: non-scalar root needs an explicit seed")
end
local rootGrad = Tensor.ensureGrad(root)
if seed then
for i, v in __iter(seed) do
rootGrad[i] = rootGrad[i] + (v)
end
else
rootGrad[1] = rootGrad[1] + (1)
end
local order = topoSort(root)
for i = #order, 1, -1 do
local node = order[i]
local fn = node.backwardFn
if fn and node.grad then
fn(node)
end
end
if not retainGraph then
for _, node in __iter(order) do
if node.backwardFn then
node.parents = nil
node.backwardFn = nil
node.grad = nil
end
end
end
end
function Tensor.zeroGrad(t)
local g = t.grad
if g then
table.clear(g)
for i = 1, t.rows * t.cols do
g[i] = 0
end
end
end
-- Debug ----------------------------------------------------------------------
function Tensor.format(t, precision)
local fmt = "%." .. tostring(precision or 4) .. "f"
local lines = table.create(t.rows)
for r = 1, t.rows do
local cells = table.create(t.cols)
for c = 1, t.cols do
cells[c] = string.format(fmt, t.data[(r - 1) * t.cols + c])
end
lines[r] = "[" .. table.concat(cells, ", ") .. "]"
end
return string.format("Tensor(%dx%d)\n%s", t.rows, t.cols, table.concat(lines, "\n"))
end
return Tensor
end
__mods['Inference/ChatSession'] = function(require)
--!strict
local Signal = require("../Util/Signal")
local Generator = require("./Generator")
local ChatSession = {}
ChatSession.__index = ChatSession
local function clean(text)
local single = string.gsub(text, "[\r\n]+", " ")
local trimmed = string.match(single, "^%s*(.-)%s*$")
return trimmed or ""
end
function ChatSession.new(generator, options)
local self = setmetatable({}, ChatSession)
self.generator = generator
self.turns = {}
self.options = options or {}
self.replied = Signal.new()
return self
end
local function render(self, turns, pendingBotTurn)
local o = self.options
local user = o.userName or "User"
local bot = o.botName or "Bot"
local lines = {}
if o.system and #o.system > 0 then
table.insert(lines, o.system)
end
for _, turn in __iter(turns) do
table.insert(lines, string.format("%s: %s", (function() if turn.role == "user" then return user else return bot end end)(), turn.text))
end
if pendingBotTurn then
table.insert(lines, bot .. ":")
end
return table.concat(lines, "\n")
end
function ChatSession.transcript(self, pendingBotTurn)
return render(self, self.turns, pendingBotTurn == true)
end
function ChatSession.send(self, message)
table.insert(self.turns, { role = "user", text = clean(message) })
local tokenizer = self.generator.tokenizer
local blockSize = self.generator.model.config.blockSize
local maxNew = self.options.maxNewTokens or 48
local budget = math.max(1, blockSize - maxNew)
-- Drop oldest turns until the prompt fits in the context window.
local first = 1
local prompt = render(self, self.turns, true)
while #tokenizer:encode(prompt) > budget and first < #self.turns do
first = first + (1)
prompt = render(self, table.move(self.turns, first, #self.turns, 1, {}), true)
end
local sampling = table.clone(self.options.sampling or {})
sampling.maxNewTokens = maxNew
sampling.stop = sampling.stop or { "\n" }
local result = self.generator:generate(prompt, sampling)
local reply = clean(result.text)
local filter = self.options.filter
if filter then
reply = filter(reply)
end
table.insert(self.turns, { role = "bot", text = reply })
self.replied:fire(reply)
return reply
end
function ChatSession.reset(self)
table.clear(self.turns)
end
return ChatSession
end
__mods['Inference/Generator'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local Random = require("../Core/Random")
local Platform = require("../Platform")
local Signal = require("../Util/Signal")
local Module = require("../NN/Module")
local GPT = require("../NN/GPT")
local Tokenizer = require("../Tokenizers/Tokenizer")
local Sampler = require("./Sampler")
local Generator = {}
Generator.__index = Generator
function Generator.new(model, tokenizer, seed)
local self = setmetatable({}, Generator)
self.model = model
self.tokenizer = tokenizer
self.rng = Random.new(seed or 42)
self.tokenGenerated = Signal.new()
self._cancelled = false
return self
end
function Generator.cancel(self)
(self)._cancelled = true
end
local function lastRow(logits)
return Tensor.row(logits, logits.rows)
end
local function tail(ids, count)
local n = #ids
if n <= count then
return table.clone(ids)
end
return table.move(ids, n - count + 1, n, 1, {})
end
function Generator.generateIds(self, promptIds, options)
local opts = options or {}
local model = self.model
local tokenizer = self.tokenizer
local blockSize = model.config.blockSize
local maxNew = opts.maxNewTokens or 64
local useCache = opts.useCache ~= false
local stopAtEos = opts.stopAtEos ~= false
local shift = math.clamp(opts.contextShift or 0.5, 0.05, 0.95)
local rng = (function() if opts.seed then return Random.new(opts.seed) else return self.rng end end)()
local eos = tokenizer.specials.eos
local samplingOpts = table.clone(opts)
samplingOpts.banned = samplingOpts.banned or { tokenizer.specials.pad, tokenizer.specials.bos }
local state = self
state._cancelled = false
-- Each forward pass runs with gradients off and the model in eval mode, and
-- restores both before returning. Nothing inside a forward pass yields, so
-- another script training on the same Luau VM never sees a stale mode
-- while this generator waits on the task scheduler.
local function forward(ids, options)
local wasTraining = model.training
if wasTraining then
Module.setTraining(model, false)
end
local ok, result = pcall(Tensor.noGrad, function()
return model:forward(ids, options)
end)
if wasTraining then
Module.setTraining(model, true)
end
if not ok then
error(result, 0)
end
return result
end
local history = table.clone(promptIds)
if #history == 0 then
history = { tokenizer.specials.bos }
end
local generated = {}
local emittedText = ""
local stopReason = "length"
local started = Platform.clock()
local budget = Platform.budget(10)
local cache = (function() if useCache then return model:newCache() else return nil end end)()
local logits = forward(tail(history, blockSize), { cache = cache })
for step = 1, maxNew do
local id = Sampler.sample(lastRow(logits), samplingOpts, rng, history)
table.insert(history, id)
if stopAtEos and id == eos then
stopReason = "eos"
break
end
table.insert(generated, id)
local text = tokenizer:decode(generated)
local piece = string.sub(text, #emittedText + 1)
local stops = opts.stop
if stops then
for _, s in __iter(stops) do
local at = string.find(text, s, 1, true)
if at then
text = string.sub(text, 1, at - 1)
piece = string.sub(text, #emittedText + 1)
stopReason = "stop"
break
end
end
end
if #piece > 0 then
emittedText = emittedText .. (piece)
if opts.onToken then
opts.onToken(piece, id)
end
self.tokenGenerated:fire(piece, id)
end
if stopReason == "stop" then
break
end
if state._cancelled then
stopReason = "cancelled"
break
end
if step == maxNew then
break
end
if cache then
if cache.length >= blockSize then
cache:reset()
local keep = math.max(1, math.floor(blockSize * (1 - shift)))
logits = forward(tail(history, keep), { cache = cache })
else
logits = forward({ id }, { cache = cache })
end
else
logits = forward(tail(history, blockSize))
end
budget:tick()
end
local elapsed = Platform.clock() - started
local promptText = tokenizer:decode(promptIds)
return {
text = emittedText,
fullText = promptText .. emittedText,
promptIds = promptIds,
ids = generated,
stopReason = stopReason,
elapsed = elapsed,
tokensPerSecond = (function() if elapsed > 0 then return #generated / elapsed else return 0 end end)(),
}
end
function Generator.generate(self, prompt, options)
local opts = options or {}
local ids = self.tokenizer:encode(prompt, { addBos = opts.addBos })
return self:generateIds(ids, opts)
end
return Generator
end
__mods['Inference/Sampler'] = function(require)
--!strict
--!native
local Random = require("../Core/Random")
local Sampler = {}
function Sampler.argmax(logits)
local best, bestIndex = -math.huge, 1
for i = 1, #logits do
if logits[i] > best then
best, bestIndex = logits[i], i
end
end
return bestIndex
end
function Sampler.applyRepetitionPenalty(logits, history, penalty, window)
if penalty == 1 then
return
end
local seen = {}
for i = math.max(1, #history - window + 1), #history do
local id = history[i]
if not seen[id] and logits[id] then
seen[id] = true
local x = logits[id]
logits[id] = (function() if x > 0 then return x / penalty else return x * penalty end end)()
end
end
end
function Sampler.distribution(logits, options)
local temperature = options.temperature or 1
local n = #logits
local ids = table.create(n, 0)
local count = 0
for i = 1, n do
if logits[i] > -math.huge then
count = count + (1)
ids[count] = i
end
end
for i = count + 1, n do
ids[i] = nil
end
table.sort(ids, function(a, b)
if logits[a] ~= logits[b] then
return logits[a] > logits[b]
end
return a < b
end)
local k = options.topK
if k and k > 0 and k < #ids then
for i = #ids, k + 1, -1 do
ids[i] = nil
end
end
local maxLogit = logits[ids[1]]
local probs = table.create(#ids, 0)
local total = 0
for i, id in __iter(ids) do
local e = math.exp((logits[id] - maxLogit) / temperature)
probs[i] = e
total = total + (e)
end
for i = 1, #probs do
probs[i] = probs[i] / (total)
end
local p = options.topP
if p and p < 1 then
local cumulative = 0
local cut = #ids
for i = 1, #ids do
cumulative = cumulative + (probs[i])
if cumulative >= p then
cut = i
break
end
end
for i = #ids, cut + 1, -1 do
ids[i] = nil
probs[i] = nil
end
end
local minP = options.minP
if minP and minP > 0 then
local threshold = probs[1] * minP
for i = #ids, 2, -1 do
if probs[i] < threshold then
ids[i] = nil
probs[i] = nil
end
end
end
local renorm = 0
for i = 1, #probs do
renorm = renorm + (probs[i])
end
for i = 1, #probs do
probs[i] = probs[i] / (renorm)
end
return ids, probs
end
function Sampler.sample(
logitsIn,
options,
rng,
history
)
local opts = options or {}
local logits = table.clone(logitsIn)
if opts.banned then
for _, id in __iter(opts.banned) do
logits[id] = -math.huge
end
end
if history and opts.repetitionPenalty then
Sampler.applyRepetitionPenalty(logits, history, opts.repetitionPenalty, opts.repetitionWindow or 64)
end
if (opts.temperature or 1) <= 0 then
return Sampler.argmax(logits)
end
local ids, probs = Sampler.distribution(logits, opts)
local r = rng:float()
local cumulative = 0
for i = 1, #ids do
cumulative = cumulative + (probs[i])
if r < cumulative then
return ids[i]
end
end
return ids[#ids]
end
return Sampler
end
__mods['LanguageModel'] = function(require)
--!strict
local Logger = require("./Util/Logger")
local Validate = require("./Util/Validate")
local Module = require("./NN/Module")
local GPT = require("./NN/GPT")
local ModelConfig = require("./Config/ModelConfig")
local Tokenizers = require("./Tokenizers")
local Dataset = require("./Training/Dataset")
local Trainer = require("./Training/Trainer")
local Evaluate = require("./Training/Evaluate")
local Generator = require("./Inference/Generator")
local Checkpoint = require("./Serialization/Checkpoint")
local Codec = require("./Serialization/Codec")
local createSchema = {
corpus = { type = "table", optional = true },
tokenizer = { type = "table", optional = true },
vocabSize = { type = "integer", min = 8, optional = true },
preset = { type = "string", default = "micro" },
model = { type = "table", optional = true },
valFraction = { type = "number", min = 0, max = 0.9, default = 0.1 },
seed = { type = "integer", min = 0, default = 1337 },
logger = { type = "table", optional = true },
}
local LanguageModel = {}
LanguageModel.__index = LanguageModel
local function wrap(
model,
tokenizer,
dataset,
logger,
seed
)
local self = setmetatable({}, LanguageModel)
self.model = model
self.tokenizer = tokenizer
self.dataset = dataset
self.logger = logger
self.generator = Generator.new(model, tokenizer, seed)
self.lastTrainer = nil
return self
end
function LanguageModel.create(options)
-- strings and tokenizer objects are validated separately from the schema
local raw = table.clone(options)
local corpus = raw.corpus
local tokenizerChoice = raw.tokenizer
raw.corpus = nil
if type(tokenizerChoice) == "string" then
raw.tokenizer = nil
end
local o = Validate.check("LanguageModel options", raw, createSchema)
assert(
type(corpus) == "string" or type(corpus) == "table",
"LanguageModel.create: corpus must be a string or a list of strings"
)
local logger = (o.logger or Logger.new())
local tokenizer
if type(tokenizerChoice) == "table" then
tokenizer = tokenizerChoice
else
local kind = tokenizerChoice or "char"
tokenizer = Tokenizers.train(kind, corpus, { vocabSize = o.vocabSize })
logger:info("trained %s tokenizer, vocab %d", kind, tokenizer:vocabSize())
end
local dataset = Dataset.fromText(tokenizer, corpus, { valFraction = o.valFraction })
local overrides = table.clone(o.model or {})
overrides.vocabSize = tokenizer:vocabSize()
overrides.seed = overrides.seed or o.seed
local config = ModelConfig.preset(o.preset, overrides)
local model = GPT.new(config)
logger:info(
"built GPT (%s): %d params, %d layers, d=%d, context %d",
o.preset,
Module.numParameters(model),
config.numLayers,
config.dModel,
config.blockSize
)
return wrap(model, tokenizer, dataset, logger, o.seed)
end
function LanguageModel.fromParts(model, tokenizer, logger)
assert(
model.config.vocabSize == tokenizer:vocabSize(),
"LanguageModel.fromParts: model vocab does not match tokenizer"
)
return wrap(model, tokenizer, nil, logger or Logger.new(), nil)
end
function LanguageModel.load(source, logger)
local loaded = Checkpoint.load(source)
return wrap(loaded.model, loaded.tokenizer, nil, logger or Logger.new(), nil)
end
function LanguageModel.trainer(self, options)
local opts = table.clone(options or {})
opts.logger = opts.logger or self.logger:child("Trainer")
local trainer = Trainer.new(self.model, opts)
self.lastTrainer = trainer
return trainer
end
function LanguageModel.train(self, options)
local dataset = self.dataset
assert(dataset, "LanguageModel.train: no dataset (model was loaded from a checkpoint)")
return self:trainer(options):fit(dataset)
end
function LanguageModel.complete(
self,
prompt,
options
)
return self.generator:generate(prompt, options)
end
function LanguageModel.generate(self, prompt, options)
return self:complete(prompt, options).text
end
function LanguageModel.stream(
self,
prompt,
onToken,
options
)
local opts = table.clone(options or {})
opts.onToken = onToken
return self.generator:generate(prompt, opts)
end
function LanguageModel.perplexity(self, text)
return Evaluate.perplexity(self.model, self.tokenizer, text).perplexity
end
function LanguageModel.evaluate(self)
local dataset = self.dataset
if not dataset or dataset:size("val") < 2 then
return nil
end
return Evaluate.split(self.model, dataset, "val")
end
function LanguageModel.save(
self,
options
)
return Checkpoint.save(self.model, self.tokenizer, options)
end
function LanguageModel.numParameters(self)
return Module.numParameters(self.model)
end
function LanguageModel.summary(self)
return Module.summary(self.model)
end
return LanguageModel
end
__mods['NN/CausalSelfAttention'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local Ops = require("../Core/Ops")
local Random = require("../Core/Random")
local Module = require("./Module")
local Linear = require("./Linear")
local KVCache = require("./KVCache")
local CausalSelfAttention = {}
CausalSelfAttention.__index = CausalSelfAttention
function CausalSelfAttention.new(o)
assert(o.dModel % o.numHeads == 0, "CausalSelfAttention: dModel must be divisible by numHeads")
local self = setmetatable(Module.init({}, "CausalSelfAttention"), CausalSelfAttention)
self.dModel = o.dModel
self.numHeads = o.numHeads
self.headDim = o.dModel // o.numHeads
self.dropout = o.dropout
self.qkv = Module.child(self, "qkv", Linear.new(o.dModel, 3 * o.dModel, { bias = o.bias, rng = o.rng }))
self.proj =
Module.child(self, "proj", Linear.new(o.dModel, o.dModel, { bias = o.bias, rng = o.rng, std = o.residualStd }))
self.rng = o.rng:fork()
return self
end
function CausalSelfAttention.forward(
self,
x,
cache,
offset,
capture
)
local d = self.dModel
local dh = self.headDim
local past = offset or 0
local qkv = self.qkv:forward(x)
local q = Ops.sliceCols(qkv, 1, d)
local k = Ops.sliceCols(qkv, d + 1, d)
local v = Ops.sliceCols(qkv, 2 * d + 1, d)
if cache then
local oldK, oldV = cache.keys, cache.values
if oldK and oldV then
k = Ops.concatRows({ oldK, k })
v = Ops.concatRows({ oldV, v })
end
cache.keys = (function() if k.requiresGrad then return Tensor.detach(k) else return k end end)()
cache.values = (function() if v.requiresGrad then return Tensor.detach(v) else return v end end)()
end
local scale = 1 / math.sqrt(dh)
local heads = table.create(self.numHeads)
for h = 1, self.numHeads do
local start = (h - 1) * dh + 1
local qh = (function() if self.numHeads == 1 then return q else return Ops.sliceCols(q, start, dh) end end)()
local kh = (function() if self.numHeads == 1 then return k else return Ops.sliceCols(k, start, dh) end end)()
local vh = (function() if self.numHeads == 1 then return v else return Ops.sliceCols(v, start, dh) end end)()
local probs = Ops.causalSoftmax(Ops.matmulT(qh, kh), scale, past)
if capture then
capture[h] = Tensor.detach(probs)
end
if self.training and self.dropout > 0 then
probs = Ops.dropout(probs, self.dropout, self.rng)
end
heads[h] = Ops.matmul(probs, vh)
end
local merged = (function() if self.numHeads == 1 then return heads[1] else return Ops.concatCols(heads) end end)()
local out = self.proj:forward(merged)
if self.training and self.dropout > 0 then
out = Ops.dropout(out, self.dropout, self.rng)
end
return out
end
return CausalSelfAttention
end
__mods['NN/Embedding'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local Ops = require("../Core/Ops")
local Random = require("../Core/Random")
local Module = require("./Module")
local Embedding = {}
Embedding.__index = Embedding
function Embedding.new(numEmbeddings, dim, rng, std)
local self = setmetatable(Module.init({}, "Embedding"), Embedding)
self.numEmbeddings = numEmbeddings
self.dim = dim
self.weight = Module.param(self, "weight", Tensor.randn(numEmbeddings, dim, rng, std or 0.02))
return self
end
function Embedding.forward(self, ids)
return Ops.embedding(self.weight, ids)
end
function Embedding.sinusoidal(maxLen, dim)
local data = table.create(maxLen * dim, 0)
for pos = 0, maxLen - 1 do
for i = 0, dim - 1 do
local pair = i // 2
local angle = pos / (10000 ^ (2 * pair / dim))
data[pos * dim + i + 1] = (function() if i % 2 == 0 then return math.sin(angle) else return math.cos(angle) end end)()
end
end
return Tensor.new(data, maxLen, dim, false)
end
return Embedding
end
__mods['NN/FeedForward'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local Ops = require("../Core/Ops")
local Random = require("../Core/Random")
local Module = require("./Module")
local Linear = require("./Linear")
local FeedForward = {}
FeedForward.__index = FeedForward
function FeedForward.new(o)
local self = setmetatable(Module.init({}, "FeedForward"), FeedForward)
self.fc = Module.child(self, "fc", Linear.new(o.dModel, o.dFF, { bias = o.bias, rng = o.rng }))
self.proj =
Module.child(self, "proj", Linear.new(o.dFF, o.dModel, { bias = o.bias, rng = o.rng, std = o.residualStd }))
self.activation = o.activation
self.dropout = o.dropout
self.rng = o.rng:fork()
return self
end
function FeedForward.forward(self, x)
local h = self.fc:forward(x)
h = (function() if self.activation == "relu" then return Ops.relu(h) else return Ops.gelu(h) end end)()
local out = self.proj:forward(h)
if self.training and self.dropout > 0 then
out = Ops.dropout(out, self.dropout, self.rng)
end
return out
end
return FeedForward
end
__mods['NN/GPT'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local Ops = require("../Core/Ops")
local Random = require("../Core/Random")
local ModelConfig = require("../Config/ModelConfig")
local Module = require("./Module")
local Embedding = require("./Embedding")
local Linear = require("./Linear")
local Norm = require("./Norm")
local TransformerBlock = require("./TransformerBlock")
local KVCache = require("./KVCache")
local GPT = {}
GPT.__index = GPT
function GPT.new(partialConfig)
local config = ModelConfig.resolve(partialConfig)
local self = setmetatable(Module.init({}, "GPT"), GPT)
self.config = config
self.rng = Random.new(config.seed)
local rng = self.rng
local std = config.initStd
local residualStd = std / math.sqrt(2 * config.numLayers)
self.tokenEmbedding = Module.child(self, "wte", Embedding.new(config.vocabSize, config.dModel, rng, std))
if config.positional == "learned" then
self.positionEmbedding = Module.child(self, "wpe", Embedding.new(config.blockSize, config.dModel, rng, std))
else
self.positionTable = Embedding.sinusoidal(config.blockSize, config.dModel)
end
self.blocks = {}
for i = 1, config.numLayers do
self.blocks[i] = Module.child(
self,
"blocks." .. i,
TransformerBlock.new({
dModel = config.dModel,
numHeads = config.numHeads,
dFF = config.dFF,
dropout = config.dropout,
activation = config.activation,
norm = config.norm,
bias = config.bias,
residualStd = residualStd,
rng = rng,
})
)
end
self.finalNorm = Module.child(self, "ln_f", Norm.new(config.norm, config.dModel))
if not config.tieWeights then
self.head = Module.child(
self,
"head",
Linear.new(config.dModel, config.vocabSize, { bias = false, rng = rng, std = std })
)
end
self.dropoutRng = rng:fork()
return self
end
local function positionRows(self, start, count)
local wpe = self.positionEmbedding
if wpe then
local ids = table.create(count, 0)
for i = 1, count do
ids[i] = start + i
end
return wpe:forward(ids)
end
return Ops.sliceRows(self.positionTable, start + 1, count)
end
function GPT.forward(self, ids, options)
local opts = options or {}
local cache = opts.cache
local t = #ids
assert(t >= 1, "GPT.forward: empty input")
local start = (function() if cache then return cache.length else return 0 end end)()
if start + t > self.config.blockSize then
error(
string.format(
"GPT.forward: sequence of %d tokens (+%d cached) exceeds blockSize %d",
t,
start,
self.config.blockSize
),
2
)
end
local x = Ops.add(self.tokenEmbedding:forward(ids), positionRows(self, start, t))
if self.training and self.config.dropout > 0 then
x = Ops.dropout(x, self.config.dropout, (self).dropoutRng)
end
local captured = (function() if opts.captureAttention then return {} else return nil end end)()
for i, block in __iter(self.blocks) do
local layerCapture = nil
if captured then
layerCapture = {}
captured[i] = layerCapture
end
x = block:forward(x, (function() if cache then return cache.layers[i] else return nil end end)(), start, layerCapture)
end
if captured then
self.lastAttention = captured
end
if cache then
cache.length = start + t
end
x = self.finalNorm:forward(x)
local head = self.head
if head then
return head:forward(x)
end
return Ops.matmulT(x, self.tokenEmbedding.weight)
end
function GPT.loss(self, ids, targets)
return Ops.crossEntropy(self:forward(ids), targets)
end
function GPT.newCache(self)
return KVCache.new(self.config.numLayers, self.config.blockSize)
end
function GPT.train(self)
Module.setTraining(self, true)
end
function GPT.eval(self)
Module.setTraining(self, false)
end
return GPT
end
__mods['NN/KVCache'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local KVCache = {}
function KVCache.new(numLayers, capacity)
local self = {
layers = table.create(numLayers),
length = 0,
capacity = capacity,
}
for i = 1, numLayers do
self.layers[i] = { keys = nil, values = nil }
end
function self:reset()
for _, layer in __iter(self.layers) do
layer.keys = nil
layer.values = nil
end
self.length = 0
end
function self:remaining()
return self.capacity - self.length
end
return self
end
return KVCache
end
__mods['NN/Linear'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local Ops = require("../Core/Ops")
local Random = require("../Core/Random")
local Module = require("./Module")
local Linear = {}
Linear.__index = Linear
function Linear.new(inFeatures, outFeatures, options)
local self = setmetatable(Module.init({}, "Linear"), Linear)
self.inFeatures = inFeatures
self.outFeatures = outFeatures
self.weight = Module.param(self, "weight", Tensor.randn(inFeatures, outFeatures, options.rng, options.std or 0.02))
if options.bias ~= false then
self.bias = Module.param(self, "bias", Tensor.zeros(1, outFeatures))
end
return self
end
function Linear.forward(self, x)
local y = Ops.matmul(x, self.weight)
local b = self.bias
if b then
y = Ops.addRow(y, b)
end
return y
end
return Linear
end
__mods['NN/Module'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local Module = {}
function Module.init(self, kind)
self.kind = kind
self.training = true
self._params = {}
self._paramOrder = {}
self._children = {}
self._childOrder = {}
return self
end
function Module.param(self, name, tensor)
assert(self._params[name] == nil, "Module.param: duplicate parameter " .. name)
tensor.requiresGrad = true
tensor.name = tensor.name or name
self._params[name] = tensor
table.insert(self._paramOrder, name)
return tensor
end
function Module.child(self, name, child)
assert(self._children[name] == nil, "Module.child: duplicate child " .. name)
self._children[name] = child
table.insert(self._childOrder, name)
return child
end
local function walk(self, prefix, out, seen)
for _, name in __iter(self._paramOrder) do
local t = self._params[name]
if not seen[t] then
seen[t] = true
table.insert(out, { name = prefix .. name, tensor = t })
end
end
for _, name in __iter(self._childOrder) do
walk(self._children[name], prefix .. name .. ".", out, seen)
end
end
function Module.namedParameters(self)
local out = {}
walk(self, "", out, {})
return out
end
function Module.parameters(self)
local out = {}
for _, entry in __iter(Module.namedParameters(self)) do
table.insert(out, entry.tensor)
end
return out
end
function Module.numParameters(self)
local total = 0
for _, t in __iter(Module.parameters(self)) do
total = total + (t.rows * t.cols)
end
return total
end
function Module.setTraining(self, training)
self.training = training
for _, name in __iter(self._childOrder) do
Module.setTraining(self._children[name], training)
end
end
function Module.zeroGrad(self)
for _, t in __iter(Module.parameters(self)) do
t.grad = nil
end
end
function Module.stateDict(self)
local dict = {}
for _, entry in __iter(Module.namedParameters(self)) do
dict[entry.name] = entry.tensor
end
return dict
end
function Module.loadStateDict(self, dict, strict)
local isStrict = strict ~= false
local problems = {}
local expected = {}
for _, entry in __iter(Module.namedParameters(self)) do
expected[entry.name] = true
local src = dict[entry.name]
if src == nil then
if isStrict then
table.insert(problems, "missing " .. entry.name)
end
elseif src.rows ~= entry.tensor.rows or src.cols ~= entry.tensor.cols then
table.insert(
problems,
string.format(
"shape mismatch for %s: expected %s, got %s",
entry.name,
Tensor.shape(entry.tensor),
Tensor.shape(src)
)
)
else
Tensor.copyFrom(entry.tensor, src)
end
end
if isStrict then
for name in __iter(dict) do
if not expected[name] then
table.insert(problems, "unexpected " .. name)
end
end
end
if #problems > 0 then
table.sort(problems)
error("loadStateDict failed:\n  - " .. table.concat(problems, "\n  - "), 2)
end
end
-- Deep copy of all weights (used for "restore best checkpoint").
function Module.snapshot(self)
local dict = {}
for _, entry in __iter(Module.namedParameters(self)) do
dict[entry.name] = Tensor.detach(entry.tensor)
end
return dict
end
function Module.summary(self)
local lines = { string.format("%-44s %10s %10s", "parameter", "shape", "count") }
local total = 0
for _, entry in __iter(Module.namedParameters(self)) do
local t = entry.tensor
local n = t.rows * t.cols
total = total + (n)
table.insert(lines, string.format("%-44s %10s %10d", entry.name, Tensor.shape(t), n))
end
table.insert(lines, string.format("%-44s %10s %10d", "total", "", total))
return table.concat(lines, "\n")
end
return Module
end
__mods['NN/Norm'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local Ops = require("../Core/Ops")
local Module = require("./Module")
local Norm = {}
Norm.__index = Norm
function Norm.new(kind, dim, eps)
local self = setmetatable(Module.init({}, (function() if kind == "rmsnorm" then return "RMSNorm" else return "LayerNorm" end end)()), Norm)
self.normKind = kind
self.dim = dim
self.eps = eps or ((function() if kind == "rmsnorm" then return 1e-6 else return 1e-5 end end)())
self.gamma = Module.param(self, "gamma", Tensor.full(1, dim, 1))
if kind == "layernorm" then
self.beta = Module.param(self, "beta", Tensor.zeros(1, dim))
end
return self
end
function Norm.forward(self, x)
if self.normKind == "rmsnorm" then
return Ops.rmsNorm(x, self.gamma, self.eps)
end
return Ops.layerNorm(x, self.gamma, self.beta, self.eps)
end
return Norm
end
__mods['NN/TransformerBlock'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local Ops = require("../Core/Ops")
local Random = require("../Core/Random")
local Module = require("./Module")
local Norm = require("./Norm")
local CausalSelfAttention = require("./CausalSelfAttention")
local FeedForward = require("./FeedForward")
local KVCache = require("./KVCache")
local TransformerBlock = {}
TransformerBlock.__index = TransformerBlock
function TransformerBlock.new(o)
local self = setmetatable(Module.init({}, "TransformerBlock"), TransformerBlock)
self.norm1 = Module.child(self, "norm1", Norm.new(o.norm, o.dModel))
self.attn = Module.child(
self,
"attn",
CausalSelfAttention.new({
dModel = o.dModel,
numHeads = o.numHeads,
dropout = o.dropout,
bias = o.bias,
residualStd = o.residualStd,
rng = o.rng,
})
)
self.norm2 = Module.child(self, "norm2", Norm.new(o.norm, o.dModel))
self.mlp = Module.child(
self,
"mlp",
FeedForward.new({
dModel = o.dModel,
dFF = o.dFF,
activation = o.activation,
dropout = o.dropout,
bias = o.bias,
residualStd = o.residualStd,
rng = o.rng,
})
)
return self
end
function TransformerBlock.forward(
self,
x,
cache,
offset,
capture
)
x = Ops.add(x, self.attn:forward(self.norm1:forward(x), cache, offset, capture))
x = Ops.add(x, self.mlp:forward(self.norm2:forward(x)))
return x
end
return TransformerBlock
end
__mods['Optim/Optimizer'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local Optim = {}
local function defaultDecayFilter(t)
return t.rows > 1 and t.cols > 1
end
local function zeroGrads(params)
for _, p in __iter(params) do
p.grad = nil
end
end
local function dedupe(params)
local seen = {}
local out = {}
for _, p in __iter(params) do
if not seen[p] then
seen[p] = true
table.insert(out, p)
end
end
return out
end
function Optim.AdamW(params, options)
local o = options or {}
local beta1 = o.beta1 or 0.9
local beta2 = o.beta2 or 0.999
local eps = o.eps or 1e-8
local weightDecay = o.weightDecay or 0
local decayFilter = o.decayFilter or defaultDecayFilter
local self = {
kind = (function() if weightDecay > 0 then return "adamw" else return "adam" end end)(),
params = dedupe(params),
lr = o.lr or 1e-3,
stepCount = 0,
}
local m = {}
local v = {}
local decays = {}
for _, p in __iter(self.params) do
local n = p.rows * p.cols
m[p] = table.create(n, 0)
v[p] = table.create(n, 0)
decays[p] = weightDecay > 0 and decayFilter(p)
end
function self:step()
self.stepCount = self.stepCount + (1)
local t = self.stepCount
local lr = self.lr
local bc1 = 1 - beta1 ^ t
local bc2 = 1 - beta2 ^ t
local stepSize = lr / bc1
local sqrtBc2 = math.sqrt(bc2)
for _, p in __iter(self.params) do
local g = p.grad
if g then
local w = p.data
local mp, vp = m[p], v[p]
if decays[p] then
local factor = 1 - lr * weightDecay
for i = 1, #w do
w[i] = w[i] * (factor)
end
end
for i = 1, #w do
local gi = g[i]
local mi = beta1 * mp[i] + (1 - beta1) * gi
local vi = beta2 * vp[i] + (1 - beta2) * gi * gi
mp[i] = mi
vp[i] = vi
w[i] = w[i] - (stepSize * mi / (math.sqrt(vi) / sqrtBc2 + eps))
end
end
end
end
function self:zeroGrad()
zeroGrads(self.params)
end
function self:setLearningRate(lr)
self.lr = lr
end
function self:state()
local moments = {}
for i, p in __iter(self.params) do
moments[i] = { m = table.clone(m[p]), v = table.clone(v[p]) }
end
return { kind = self.kind, step = self.stepCount, lr = self.lr, moments = moments }
end
function self:loadState(state)
assert(#state.moments == #self.params, "AdamW.loadState: parameter count mismatch")
self.stepCount = state.step
self.lr = state.lr
for i, p in __iter(self.params) do
local saved = state.moments[i]
assert(#saved.m == p.rows * p.cols, "AdamW.loadState: shape mismatch")
m[p] = table.clone(saved.m)
v[p] = table.clone(saved.v)
end
end
return self
end
function Optim.Adam(params, options)
local o = table.clone(options or {})
o.weightDecay = 0
return Optim.AdamW(params, o)
end
function Optim.SGD(params, options)
local o = options or {}
local momentum = o.momentum or 0
local nesterov = o.nesterov == true
local weightDecay = o.weightDecay or 0
local self = {
kind = "sgd",
params = dedupe(params),
lr = o.lr or 1e-2,
stepCount = 0,
}
local velocity = {}
function self:step()
self.stepCount = self.stepCount + (1)
local lr = self.lr
for _, p in __iter(self.params) do
local g = p.grad
if g then
local w = p.data
local buf = velocity[p]
if momentum > 0 and buf == nil then
buf = table.create(#w, 0)
velocity[p] = buf
end
for i = 1, #w do
local gi = g[i] + weightDecay * w[i]
if buf then
local b = momentum * buf[i] + gi
buf[i] = b
gi = (function() if nesterov then return gi + momentum * b else return b end end)()
end
w[i] = w[i] - (lr * gi)
end
end
end
end
function self:zeroGrad()
zeroGrads(self.params)
end
function self:setLearningRate(lr)
self.lr = lr
end
function self:state()
local buffers = {}
for i, p in __iter(self.params) do
local b = velocity[p]
buffers[i] = (function() if b then return table.clone(b) else return false end end)()
end
return { kind = "sgd", step = self.stepCount, lr = self.lr, velocity = buffers }
end
function self:loadState(state)
self.stepCount = state.step
self.lr = state.lr
for i, p in __iter(self.params) do
local b = state.velocity[i]
if b then
velocity[p] = table.clone(b)
end
end
end
return self
end
function Optim.clipGradNorm(params, maxNorm)
local total = 0
for _, p in __iter(params) do
local g = p.grad
if g then
for i = 1, #g do
total = total + (g[i] * g[i])
end
end
end
local norm = math.sqrt(total)
if norm > maxNorm and norm > 0 then
local factor = maxNorm / (norm + 1e-6)
for _, p in __iter(params) do
local g = p.grad
if g then
for i = 1, #g do
g[i] = g[i] * (factor)
end
end
end
end
return norm
end
return Optim
end
__mods['Optim/Schedule'] = function(require)
--!strict
local Schedule = {}
function Schedule.constant(lr)
return function(_step)
return lr
end
end
function Schedule.warmupCosine(options)
local peak = options.peak
local warmup = math.max(0, options.warmup)
local total = math.max(options.total, warmup + 1)
local floor = options.floor or peak * 0.1
return function(step)
if step <= warmup then
return peak * step / math.max(1, warmup)
end
if step >= total then
return floor
end
local progress = (step - warmup) / (total - warmup)
return floor + 0.5 * (peak - floor) * (1 + math.cos(math.pi * progress))
end
end
function Schedule.linear(options)
return function(step)
local t = math.clamp((step - 1) / math.max(1, options.total - 1), 0, 1)
return options.start + (options.finish - options.start) * t
end
end
function Schedule.step(options)
return function(step)
return options.initial * options.gamma ^ ((step - 1) // options.every)
end
end
return Schedule
end
__mods['Platform/init'] = function(require)
--!strict
local Platform = {}
-- This module's environment. On Roblox it holds the engine globals (game,
-- task, script, Instance); on Lune none of them exist.
local hostEnv = getfenv and getfenv(1) or {}
function Platform.global(name)
return hostEnv[name]
end
local function detect()
local game = hostEnv.game
local task = hostEnv.task
if typeof(game) == "Instance" and type(task) == "table" then
local http = game:GetService("HttpService")
return {
runtime = "roblox",
clock = os.clock,
yield = function()
task.wait()
end,
httpGet = function(url)
return http:GetAsync(url)
end,
}
end
local isLune = type(_VERSION) == "string" and string.find(_VERSION, "Lune", 1, true) ~= nil
return {
runtime = (function() if isLune then return "lune" else return "luau" end end)(),
clock = os.clock,
yield = function() end,
httpGet = nil,
}
end
local current = detect()
function Platform.get()
return current
end
function Platform.runtime()
return current.runtime
end
function Platform.clock()
return current.clock()
end
function Platform.yield()
current.yield()
end
function Platform.httpGet(url)
local get = current.httpGet
if not get then
error("Platform.httpGet: no HTTP adapter on runtime '" .. current.runtime .. "'", 2)
end
return get(url)
end
function Platform.configure(overrides)
local previous = current
local nextAdapter = table.clone(current)
for k, v in __iter(overrides) do
nextAdapter[k] = v
end
current = nextAdapter
return function()
current = previous
end
end
function Platform.budget(budgetMs)
local self = {
budgetSeconds = (budgetMs or 15) / 1000,
started = Platform.clock(),
yields = 0,
}
function self:tick()
if Platform.clock() - self.started >= self.budgetSeconds then
Platform.yield()
self.yields = self.yields + (1)
self.started = Platform.clock()
return true
end
return false
end
function self:reset()
self.started = Platform.clock()
end
return self
end
return Platform
end
__mods['Serialization/Checkpoint'] = function(require)
--!strict
local Json = require("../Util/Json")
local Bits = require("../Util/Bits")
local Module = require("../NN/Module")
local GPT = require("../NN/GPT")
local Tokenizers = require("../Tokenizers")
local Codec = require("./Codec")
local Version = require("../Version")
local FORMAT = "rollm.checkpoint"
local FORMAT_VERSION = 1
local Checkpoint = {}
Checkpoint.FORMAT = FORMAT
Checkpoint.FORMAT_VERSION = FORMAT_VERSION
local function payloadOf(doc)
local copy = table.clone(doc)
copy.checksum = nil
return copy
end
function Checkpoint.encode(model, tokenizer, options)
local opts = options or {}
local dtype = opts.dtype or "f32"
local tensors = Json.object()
for _, entry in __iter(Module.namedParameters(model)) do
tensors[entry.name] = Codec.encode(entry.tensor, dtype)
end
local doc = {
format = FORMAT,
formatVersion = FORMAT_VERSION,
library = Version.string,
config = table.clone(model.config),
tokenizer = tokenizer:serialize(),
metadata = Json.object(table.clone(opts.metadata or {})),
tensors = tensors,
}
doc.checksum = Bits.fnv1a(Json.encode(doc, true))
return doc
end
function Checkpoint.verify(doc)
if type(doc) ~= "table" or doc.format ~= FORMAT then
return false, "not a RoLLM checkpoint"
end
if type(doc.formatVersion) ~= "number" or doc.formatVersion > FORMAT_VERSION then
return false, string.format("unsupported checkpoint version %s", tostring(doc.formatVersion))
end
local expected = Bits.fnv1a(Json.encode(payloadOf(doc), true))
if doc.checksum ~= expected then
return false, string.format("checksum mismatch (stored %s, computed %s)", tostring(doc.checksum), expected)
end
return true, nil
end
function Checkpoint.decode(doc)
local ok, problem = Checkpoint.verify(doc)
if not ok then
error("Checkpoint.decode: " .. tostring(problem), 2)
end
local model = GPT.new(doc.config)
local dict = {}
for name, record in __iter(doc.tensors) do
dict[name] = Codec.decode(record)
end
Module.loadStateDict(model, dict)
model:eval()
return {
model = model,
tokenizer = Tokenizers.deserialize(doc.tokenizer),
metadata = doc.metadata or {},
document = doc,
}
end
function Checkpoint.save(model, tokenizer, options)
return Json.encode(Checkpoint.encode(model, tokenizer, options))
end
function Checkpoint.load(source)
if type(source) == "table" then
return Checkpoint.decode(source)
end
return Checkpoint.decode(Json.decode(source))
end
function Checkpoint.estimateBytes(model, dtype)
local perWeight = Codec.BYTES_PER_WEIGHT[dtype or "f32"]
return math.ceil(Module.numParameters(model) * perWeight * 4 / 3)
end
return Checkpoint
end
__mods['Serialization/Codec'] = function(require)
--!strict
--!native
local Tensor = require("../Core/Tensor")
local Base64 = require("../Util/Base64")
local Codec = {}
Codec.BYTES_PER_WEIGHT = { f64 = 8, f32 = 4, q8 = 1 }
function Codec.encode(t, dtype)
local kind = dtype or "f32"
local n = t.rows * t.cols
local data = t.data
if kind == "f64" then
local buf = buffer.create(n * 8)
for i = 1, n do
buffer.writef64(buf, (i - 1) * 8, data[i])
end
return { shape = { t.rows, t.cols }, dtype = "f64", data = Base64.encode(buf) }
elseif kind == "f32" then
local buf = buffer.create(n * 4)
for i = 1, n do
buffer.writef32(buf, (i - 1) * 4, data[i])
end
return { shape = { t.rows, t.cols }, dtype = "f32", data = Base64.encode(buf) }
elseif kind == "q8" then
local buf = buffer.create(n)
local scales = buffer.create(t.rows * 4)
for r = 0, t.rows - 1 do
local base = r * t.cols
local maxAbs = 0
for c = 1, t.cols do
local a = math.abs(data[base + c])
if a > maxAbs then
maxAbs = a
end
end
local scale = (function() if maxAbs > 0 then return maxAbs / 127 else return 1 end end)()
-- store the scale at f32 precision and quantize against that exact value
buffer.writef32(scales, r * 4, scale)
scale = buffer.readf32(scales, r * 4)
for c = 1, t.cols do
local q = math.clamp(math.round(data[base + c] / scale), -127, 127)
buffer.writei8(buf, base + c - 1, q)
end
end
return {
shape = { t.rows, t.cols },
dtype = "q8",
data = Base64.encode(buf),
scales = Base64.encode(scales),
}
end
error("Codec.encode: unknown dtype " .. tostring(kind), 2)
end
function Codec.decode(record)
local rows, cols = record.shape[1], record.shape[2]
local n = rows * cols
local buf = Base64.decode(record.data)
local out = table.create(n, 0)
if record.dtype == "f64" then
assert(buffer.len(buf) == n * 8, "Codec.decode: f64 payload has wrong length")
for i = 1, n do
out[i] = buffer.readf64(buf, (i - 1) * 8)
end
elseif record.dtype == "f32" then
assert(buffer.len(buf) == n * 4, "Codec.decode: f32 payload has wrong length")
for i = 1, n do
out[i] = buffer.readf32(buf, (i - 1) * 4)
end
elseif record.dtype == "q8" then
assert(buffer.len(buf) == n, "Codec.decode: q8 payload has wrong length")
local scales = Base64.decode(record.scales)
assert(buffer.len(scales) == rows * 4, "Codec.decode: q8 scales have wrong length")
for r = 0, rows - 1 do
local scale = buffer.readf32(scales, r * 4)
local base = r * cols
for c = 1, cols do
out[base + c] = buffer.readi8(buf, base + c - 1) * scale
end
end
else
error("Codec.decode: unknown dtype " .. tostring(record.dtype), 2)
end
return Tensor.new(out, rows, cols, false)
end
return Codec
end
__mods['Tokenizers/BPETokenizer'] = function(require)
--!strict
--!native
local Tokenizer = require("./Tokenizer")
local Platform = require("../Platform")
local BYTE_OFFSET = Tokenizer.NUM_SPECIAL -- byte b has id BYTE_OFFSET + b + 1
local FIRST_MERGE_ID = BYTE_OFFSET + 257
local PAIR_BASE = 65536
local CACHE_LIMIT = 20000
local BPETokenizer = {}
BPETokenizer.__index = BPETokenizer
-- Pre-tokenization -------------------------------------------------------------
local SPACE, LETTER, DIGIT, OTHER = 0, 1, 2, 3
local function classOf(b)
if b == 32 or b == 9 or b == 10 or b == 13 then
return SPACE
elseif (b >= 65 and b <= 90) or (b >= 97 and b <= 122) or b >= 128 or b == 39 then
return LETTER
elseif b >= 48 and b <= 57 then
return DIGIT
end
return OTHER
end
function BPETokenizer.pretokenize(text)
local chunks = {}
local n = #text
local i = 1
while i <= n do
local b = string.byte(text, i)
local cls = classOf(b)
local start = i
if cls == SPACE then
local nextByte = (function() if i < n then return string.byte(text, i + 1) else return nil end end)()
if b == 32 and nextByte and classOf(nextByte) ~= SPACE then
local wordClass = classOf(nextByte)
i = i + (2)
while i <= n and classOf(string.byte(text, i)) == wordClass do
i = i + (1)
end
else
i = i + (1)
while i <= n do
local c = string.byte(text, i)
if classOf(c) ~= SPACE or c == 10 or b == 10 then
break
end
-- leave a trailing single space to prefix the next word
if c == 32 and i < n and classOf(string.byte(text, i + 1)) ~= SPACE then
break
end
i = i + (1)
end
end
else
i = i + (1)
while i <= n and classOf(string.byte(text, i)) == cls do
i = i + (1)
end
end
table.insert(chunks, string.sub(text, start, i - 1))
end
return chunks
end
-- Construction -----------------------------------------------------------------
local function build(merges)
local self = setmetatable({}, BPETokenizer)
self.kind = "bpe"
self.specials = Tokenizer.SPECIAL_IDS
self.merges = merges
self.ranks = {}
self.pieces = table.clone(Tokenizer.SPECIAL_TOKENS)
for b = 0, 255 do
self.pieces[BYTE_OFFSET + b + 1] = string.char(b)
end
for rank, pair in __iter(merges) do
local a, b = pair[1], pair[2]
self.ranks[a * PAIR_BASE + b] = rank
self.pieces[FIRST_MERGE_ID + rank - 1] = self.pieces[a] .. self.pieces[b]
end
self.cache = {}
self.cacheSize = 0
return self
end
local function bytesToIds(chunk)
local ids = table.create(#chunk, 0)
for i = 1, #chunk do
ids[i] = BYTE_OFFSET + string.byte(chunk, i) + 1
end
return ids
end
-- Replace every non-overlapping (a, b) in `ids` with `newId`, left to right.
local function mergePair(ids, a, b, newId)
local out = table.create(#ids, 0)
local n = #ids
local i = 1
local o = 0
while i <= n do
o = o + (1)
if i < n and ids[i] == a and ids[i + 1] == b then
out[o] = newId
i = i + (2)
else
out[o] = ids[i]
i = i + (1)
end
end
for j = o + 1, n do
out[j] = nil
end
return out
end
function BPETokenizer.train(corpus, options)
local target = options.vocabSize
assert(target > FIRST_MERGE_ID - 1, "BPETokenizer.train: vocabSize must exceed 260 (specials + bytes)")
assert(target < PAIR_BASE, "BPETokenizer.train: vocabSize must be < 65536")
local minFrequency = options.minFrequency or 2
local budget = Platform.budget(20)
local freq = {}
for _, doc in __iter(Tokenizer.documents(corpus)) do
for _, chunk in __iter(BPETokenizer.pretokenize(doc)) do
freq[chunk] = (freq[chunk] or 0) + 1
end
end
local words = {}
local counts = {}
local keys = {}
for chunk in __iter(freq) do
table.insert(keys, chunk)
end
table.sort(keys) -- deterministic iteration order
for _, chunk in __iter(keys) do
if #chunk > 1 then
table.insert(words, bytesToIds(chunk))
table.insert(counts, freq[chunk])
end
end
local merges = {}
local wanted = target - (FIRST_MERGE_ID - 1)
while #merges < wanted do
local pairCounts = {}
for w, ids in __iter(words) do
local c = counts[w]
for i = 1, #ids - 1 do
local key = ids[i] * PAIR_BASE + ids[i + 1]
pairCounts[key] = (pairCounts[key] or 0) + c
end
end
local bestKey, bestCount = -1, 0
for key, c in __iter(pairCounts) do
if c > bestCount or (c == bestCount and key < bestKey) then
bestKey, bestCount = key, c
end
end
if bestKey < 0 or bestCount < minFrequency then
break
end
local a = bestKey // PAIR_BASE
local b = bestKey % PAIR_BASE
local newId = FIRST_MERGE_ID + #merges
table.insert(merges, { a, b })
for w, ids in __iter(words) do
for i = 1, #ids - 1 do
if ids[i] == a and ids[i + 1] == b then
words[w] = mergePair(ids, a, b, newId)
break
end
end
end
if options.onProgress then
options.onProgress(#merges, wanted)
end
budget:tick()
end
return build(merges)
end
-- Inference --------------------------------------------------------------------
function BPETokenizer.vocabSize(self)
return FIRST_MERGE_ID - 1 + #self.merges
end
function BPETokenizer.encodeChunk(self, chunk)
local cached = self.cache[chunk]
if cached then
return cached
end
local ids = bytesToIds(chunk)
local ranks = self.ranks
while #ids > 1 do
local bestRank = math.huge
local bestA, bestB = 0, 0
for i = 1, #ids - 1 do
local r = ranks[ids[i] * PAIR_BASE + ids[i + 1]]
if r and r < bestRank then
bestRank, bestA, bestB = r, ids[i], ids[i + 1]
end
end
if bestRank == math.huge then
break
end
ids = mergePair(ids, bestA, bestB, FIRST_MERGE_ID + bestRank - 1)
end
if self.cacheSize < CACHE_LIMIT then
self.cache[chunk] = ids
self.cacheSize = self.cacheSize + (1)
end
return ids
end
function BPETokenizer.encode(self, text, options)
local out = {}
for _, chunk in __iter(BPETokenizer.pretokenize(text)) do
local ids = self:encodeChunk(chunk)
table.move(ids, 1, #ids, #out + 1, out)
end
return Tokenizer.wrap(out, options)
end
function BPETokenizer.decode(self, ids, options)
local skip = not options or options.skipSpecial ~= false
local parts = table.create(#ids)
for _, id in __iter(ids) do
if not (skip and Tokenizer.isSpecial(id)) then
table.insert(parts, self.pieces[id] or "")
end
end
return table.concat(parts)
end
function BPETokenizer.tokenText(self, id)
return self.pieces[id]
end
function BPETokenizer.serialize(self)
local flat = table.create(#self.merges * 2, 0)
for i, pair in __iter(self.merges) do
flat[2 * i - 1] = pair[1]
flat[2 * i] = pair[2]
end
return { kind = "bpe", version = 1, merges = flat }
end
function BPETokenizer.deserialize(data)
assert(data.kind == "bpe", "BPETokenizer.deserialize: not a BPE tokenizer")
local flat = data.merges
assert(#flat % 2 == 0, "BPETokenizer.deserialize: corrupt merge table")
local merges = table.create(#flat // 2)
for i = 1, #flat, 2 do
local a, b = flat[i], flat[i + 1]
local nextId = FIRST_MERGE_ID + #merges
assert(a < nextId and b < nextId, "BPETokenizer.deserialize: merge refers to a later token")
table.insert(merges, { a, b })
end
return build(merges)
end
-- Untrained tokenizer: pure byte-level, vocab 260.
function BPETokenizer.bytes()
return build({})
end
return BPETokenizer
end
__mods['Tokenizers/CharTokenizer'] = function(require)
--!strict
local Tokenizer = require("./Tokenizer")
local CharTokenizer = {}
CharTokenizer.__index = CharTokenizer
local function fromTokens(tokens)
local self = setmetatable({}, CharTokenizer)
self.kind = "char"
self.specials = Tokenizer.SPECIAL_IDS
self.tokens = table.clone(Tokenizer.SPECIAL_TOKENS)
self.lookup = {}
for _, tok in __iter(tokens) do
table.insert(self.tokens, tok)
end
for id, tok in __iter(self.tokens) do
self.lookup[tok] = id
end
return self
end
function CharTokenizer.train(corpus, options)
local opts = options or {}
local minFrequency = opts.minFrequency or 1
local counts = {}
for _, doc in __iter(Tokenizer.documents(corpus)) do
for ch in __iter(string.gmatch(doc, utf8.charpattern)) do
counts[ch] = (counts[ch] or 0) + 1
end
end
local chars = {}
for ch, n in __iter(counts) do
if n >= minFrequency then
table.insert(chars, ch)
end
end
table.sort(chars, function(a, b)
if counts[a] ~= counts[b] then
return counts[a] > counts[b]
end
return (utf8.codepoint(a)) < (utf8.codepoint(b))
end)
if opts.maxVocab then
local keep = opts.maxVocab - Tokenizer.NUM_SPECIAL
for i = #chars, keep + 1, -1 do
chars[i] = nil
end
end
return fromTokens(chars)
end
function CharTokenizer.vocabSize(self)
return #self.tokens
end
function CharTokenizer.encode(self, text, options)
local ids = {}
local unk = self.specials.unk
for ch in __iter(string.gmatch(text, utf8.charpattern)) do
table.insert(ids, self.lookup[ch] or unk)
end
return Tokenizer.wrap(ids, options)
end
function CharTokenizer.decode(self, ids, options)
local skip = not options or options.skipSpecial ~= false
local out = table.create(#ids)
for _, id in __iter(ids) do
if not (skip and Tokenizer.isSpecial(id)) then
table.insert(out, self.tokens[id] or "")
end
end
return table.concat(out)
end
function CharTokenizer.tokenText(self, id)
return self.tokens[id]
end
function CharTokenizer.serialize(self)
local tokens = table.move(self.tokens, Tokenizer.NUM_SPECIAL + 1, #self.tokens, 1, {})
return { kind = "char", version = 1, tokens = tokens }
end
function CharTokenizer.deserialize(data)
assert(data.kind == "char", "CharTokenizer.deserialize: not a char tokenizer")
return fromTokens(data.tokens)
end
return CharTokenizer
end
__mods['Tokenizers/Tokenizer'] = function(require)
--!strict
local Tokenizer = {}
Tokenizer.SPECIAL_TOKENS = { "<|pad|>", "<|bos|>", "<|eos|>", "<|unk|>" }
Tokenizer.SPECIAL_IDS = table.freeze({ pad = 1, bos = 2, eos = 3, unk = 4 })
Tokenizer.NUM_SPECIAL = #Tokenizer.SPECIAL_TOKENS
function Tokenizer.wrap(ids, options)
if not options then
return ids
end
if options.addBos then
table.insert(ids, 1, Tokenizer.SPECIAL_IDS.bos)
end
if options.addEos then
table.insert(ids, Tokenizer.SPECIAL_IDS.eos)
end
return ids
end
function Tokenizer.isSpecial(id)
return id >= 1 and id <= Tokenizer.NUM_SPECIAL
end
function Tokenizer.documents(corpus)
if type(corpus) == "string" then
return { corpus }
end
return corpus
end
return Tokenizer
end
__mods['Tokenizers/init'] = function(require)
--!strict
local Tokenizer = require("@self/Tokenizer")
local CharTokenizer = require("@self/CharTokenizer")
local BPETokenizer = require("@self/BPETokenizer")
local Tokenizers = {
Tokenizer = Tokenizer,
Char = CharTokenizer,
BPE = BPETokenizer,
SPECIAL_IDS = Tokenizer.SPECIAL_IDS,
SPECIAL_TOKENS = Tokenizer.SPECIAL_TOKENS,
}
function Tokenizers.deserialize(data)
if data.kind == "char" then
return CharTokenizer.deserialize(data)
elseif data.kind == "bpe" then
return BPETokenizer.deserialize(data)
end
error("Tokenizers.deserialize: unknown tokenizer kind " .. tostring(data.kind), 2)
end
function Tokenizers.train(kind, corpus, options)
local opts = options or {}
if kind == "char" then
return CharTokenizer.train(corpus, { maxVocab = opts.vocabSize, minFrequency = opts.minFrequency })
elseif kind == "bpe" then
return BPETokenizer.train(corpus, {
vocabSize = opts.vocabSize or 512,
minFrequency = opts.minFrequency,
onProgress = opts.onProgress,
})
end
error("Tokenizers.train: unknown tokenizer kind " .. tostring(kind), 2)
end
return Tokenizers
end
__mods['Training/Dataset'] = function(require)
--!strict
local Random = require("../Core/Random")
local Tokenizer = require("../Tokenizers/Tokenizer")
local Dataset = {}
Dataset.__index = Dataset
local function window(tokens, start, length)
local x = table.move(tokens, start, start + length - 1, 1, table.create(length, 0))
local y = table.move(tokens, start + 1, start + length, 1, table.create(length, 0))
return { x = x, y = y }
end
function Dataset.fromIds(train, val)
assert(#train >= 2, "Dataset: need at least 2 training tokens")
local self = setmetatable({}, Dataset)
self.train = train
self.val = val or {}
return self
end
function Dataset.fromText(
tokenizer,
corpus,
options
)
local opts = options or {}
local valFraction = opts.valFraction or 0.1
assert(valFraction >= 0 and valFraction < 1, "Dataset: valFraction must be in [0, 1)")
local eos = tokenizer.specials.eos
local stream = {}
for i, doc in __iter(Tokenizer.documents(corpus)) do
local ids = tokenizer:encode(doc)
table.move(ids, 1, #ids, #stream + 1, stream)
if opts.separateDocuments ~= false and type(corpus) == "table" and i < #corpus then
table.insert(stream, eos)
end
end
local valCount = math.floor(#stream * valFraction)
if valCount > 0 and valCount < 3 then
valCount = 0 -- too small to be meaningful
end
local trainCount = #stream - valCount
local train = table.move(stream, 1, trainCount, 1, {})
local val = table.move(stream, trainCount + 1, #stream, 1, {})
return Dataset.fromIds(train, val)
end
function Dataset.size(self, split)
return #((function() if split == "train" then return self.train else return self.val end end)())
end
function Dataset.batch(
self,
split,
batchSize,
blockSize,
rng
)
local tokens = (function() if split == "train" then return self.train else return self.val end end)()
local length = math.min(blockSize, #tokens - 1)
assert(length >= 1, "Dataset.batch: split '" .. split .. "' is too small")
local out = table.create(batchSize)
for i = 1, batchSize do
local start = rng:int(1, #tokens - length)
out[i] = window(tokens, start, length)
end
return out
end
function Dataset.windows(self, split, blockSize, maxWindows)
local tokens = (function() if split == "train" then return self.train else return self.val end end)()
local length = math.min(blockSize, #tokens - 1)
if length < 1 then
return {}
end
local available = (#tokens - 1) // length
local count = math.min(available, maxWindows or available)
local out = table.create(count)
local stride = (function() if count > 0 then return (#tokens - 1 - length) / math.max(1, count - 1) else return 0 end end)()
for i = 1, count do
local start = 1 + math.floor((i - 1) * stride)
out[i] = window(tokens, start, length)
end
return out
end
return Dataset
end
__mods['Training/Evaluate'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local Platform = require("../Platform")
local Module = require("../NN/Module")
local GPT = require("../NN/GPT")
local Dataset = require("./Dataset")
local Tokenizer = require("../Tokenizers/Tokenizer")
local Evaluate = {}
function Evaluate.examples(model, examples)
if #examples == 0 then
return { loss = math.huge, perplexity = math.huge, tokens = 0 }
end
-- Eval mode and no-grad are scoped to each (non-yielding) forward pass, and
-- the budget yields between windows, so long evaluations stay under
-- Roblox's script timeout without leaking modes to concurrent scripts.
local budget = Platform.budget(15)
local totalLoss, totalTokens = 0, 0
for _, ex in __iter(examples) do
local wasTraining = model.training
if wasTraining then
Module.setTraining(model, false)
end
local ok, result = pcall(Tensor.noGrad, function()
return Tensor.item(model:loss(ex.x, ex.y))
end)
if wasTraining then
Module.setTraining(model, true)
end
if not ok then
error(result, 0)
end
totalLoss = totalLoss + (result * #ex.y)
totalTokens = totalTokens + (#ex.y)
budget:tick()
end
local mean = totalLoss / totalTokens
return { loss = mean, perplexity = math.exp(mean), tokens = totalTokens }
end
function Evaluate.split(model, dataset, split, maxWindows)
return Evaluate.examples(model, dataset:windows(split, model.config.blockSize, maxWindows))
end
-- Perplexity of the model on arbitrary text.
function Evaluate.perplexity(model, tokenizer, text)
local ds = Dataset.fromIds(tokenizer:encode(text), {})
return Evaluate.examples(model, ds:windows("train", model.config.blockSize))
end
return Evaluate
end
__mods['Training/Parallel'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local Ops = require("../Core/Ops")
local Module = require("../NN/Module")
local GPT = require("../NN/GPT")
local ModelConfig = require("../Config/ModelConfig")
local Platform = require("../Platform")
local Dataset = require("./Dataset")
local Parallel = {}
function Parallel.snapshot(model)
local weights = {}
for _, entry in __iter(Module.namedParameters(model)) do
weights[entry.name] = entry.tensor.data
end
return weights
end
function Parallel.computeShard(model, weights, shard, scale)
local params = Module.namedParameters(model)
for _, entry in __iter(params) do
local src = weights[entry.name]
assert(src and #src == #entry.tensor.data, "Parallel.computeShard: weights do not match the model")
table.move(src, 1, #src, 1, entry.tensor.data)
end
Module.zeroGrad(model)
Module.setTraining(model, true)
local loss, tokens = 0, 0
for _, ex in __iter(shard) do
local l = model:loss(ex.x, ex.y)
loss = loss + (Tensor.item(l))
tokens = tokens + (#ex.y)
Tensor.backward(Ops.scale(l, scale))
end
local grads = {}
for _, entry in __iter(params) do
grads[entry.name] = entry.tensor.grad or table.create(#entry.tensor.data, 0)
end
return { grads = grads, loss = loss, tokens = tokens, count = #shard }
end
-- Splits a batch round-robin into `n` shards (some may be empty).
function Parallel.shard(batch, n)
local shards = table.create(n)
for i = 1, n do
shards[i] = {}
end
for i, ex in __iter(batch) do
table.insert(shards[(i - 1) % n + 1], ex)
end
return shards
end
-- In-process pool ----------------------------------------------------------------
function Parallel.InProcessPool(config, size)
local replicas = table.create(size)
for i = 1, size do
replicas[i] = GPT.new(config)
end
local pool = { kind = "in-process", size = size }
function pool:compute(weights, shards, scale)
local results = {}
for i, shard in __iter(shards) do
if #shard > 0 then
table.insert(results, Parallel.computeShard(replicas[i], weights, shard, scale))
Platform.yield()
end
end
return results
end
function pool:destroy()
table.clear(replicas)
end
return pool
end
-- Roblox Actor pool ----------------------------------------------------------------
function Parallel.ActorPool(config, size, timeoutSeconds)
assert(Platform.runtime() == "roblox", "Parallel.ActorPool: Actors only exist on Roblox")
local game, task, Instance = Platform.global("game"), Platform.global("task"), Platform.global("Instance")
-- Platform's ModuleScript sits directly under the package root
local rootModule = Platform.global("script").Parent
local training = rootModule:FindFirstChild("Training")
local workerTemplate = training and training:FindFirstChild("ActorWorker")
assert(workerTemplate, "Parallel.ActorPool: Training/ActorWorker script is missing from the package")
local timeout = timeoutSeconds or 30
local results = Instance.new("BindableEvent")
local ready = 0
local inbox = {}
local connection = results.Event:Connect(function(kind, jobId, payload)
if kind == "ready" then
ready = ready + (1)
elseif kind == "result" then
inbox[jobId] = inbox[jobId] or {}
table.insert(inbox[jobId], payload)
elseif kind == "error" then
inbox[jobId] = inbox[jobId] or {}
table.insert(inbox[jobId], { error = payload })
end
end)
local actors = table.create(size)
for i = 1, size do
local actor = Instance.new("Actor")
actor.Name = "RoLLMWorker" .. i
local worker = workerTemplate:Clone()
local moduleRef = Instance.new("ObjectValue")
moduleRef.Name = "RoLLM"
moduleRef.Value = rootModule
moduleRef.Parent = worker
local resultsRef = Instance.new("ObjectValue")
resultsRef.Name = "Results"
resultsRef.Value = results
resultsRef.Parent = worker
worker.Parent = actor
actor.Parent = game:GetService("ServerScriptService")
actors[i] = actor
end
local function waitFor(predicate, what)
local deadline = os.clock() + timeout
while not predicate() do
if os.clock() > deadline then
error("Parallel.ActorPool: timed out waiting for " .. what, 3)
end
task.wait()
end
end
waitFor(function()
return ready >= size
end, "workers to start")
local pool = { kind = "actors", size = size }
local nextJob = 0
function pool:compute(weights, shards, scale)
nextJob = nextJob + (1)
local jobId = nextJob
local expected = 0
for i, shard in __iter(shards) do
if #shard > 0 then
expected = expected + (1)
actors[i]:SendMessage("Work", jobId, config, weights, shard, scale)
end
end
waitFor(function()
local box = inbox[jobId]
return box ~= nil and #box >= expected
end, "gradients")
local box = inbox[jobId]
inbox[jobId] = nil
for _, r in __iter(box) do
local failure = (r).error
if failure then
error("Parallel.ActorPool: worker failed: " .. tostring(failure), 2)
end
end
return box
end
function pool:destroy()
connection:Disconnect()
for _, actor in __iter(actors) do
actor:Destroy()
end
results:Destroy()
end
return pool
end
function Parallel.actorsAvailable()
return Platform.runtime() == "roblox" and Platform.global("Instance") ~= nil
end
function Parallel.createPool(config, size)
if Parallel.actorsAvailable() then
return Parallel.ActorPool(config, size)
end
return Parallel.InProcessPool(config, size)
end
return Parallel
end
__mods['Training/Trainer'] = function(require)
--!strict
local Tensor = require("../Core/Tensor")
local Ops = require("../Core/Ops")
local Random = require("../Core/Random")
local Platform = require("../Platform")
local Signal = require("../Util/Signal")
local Logger = require("../Util/Logger")
local Validate = require("../Util/Validate")
local Module = require("../NN/Module")
local GPT = require("../NN/GPT")
local Optim = require("../Optim/Optimizer")
local Schedule = require("../Optim/Schedule")
local Dataset = require("./Dataset")
local Evaluate = require("./Evaluate")
local Parallel = require("./Parallel")
local schema = {
maxSteps = { type = "integer", min = 1, default = 500 },
batchSize = { type = "integer", min = 1, default = 8 },
learningRate = { type = "number", min = 0, default = 3e-3 },
minLearningRate = { type = "number", min = 0, optional = true },
warmupSteps = { type = "integer", min = 0, optional = true },
schedule = { type = "function", optional = true },
optimizer = { type = "string", oneOf = { "adamw", "adam", "sgd" }, default = "adamw" },
weightDecay = { type = "number", min = 0, default = 0.01 },
momentum = { type = "number", min = 0, max = 1, default = 0.9 },
gradClip = { type = "number", min = 0, default = 1.0 },
evalEvery = { type = "integer", min = 0, default = 50 },
evalWindows = { type = "integer", min = 1, default = 16 },
patience = { type = "integer", min = 1, optional = true },
restoreBest = { type = "boolean", default = true },
logEvery = { type = "integer", min = 0, default = 25 },
seed = { type = "integer", min = 0, default = 7 },
timeBudgetMs = { type = "number", min = 1, default = 15 },
-- >1 splits each batch across workers (Roblox Actors in game, in-process elsewhere)
workers = { type = "integer", min = 1, max = 64, default = 1 },
workerPool = { type = "table", optional = true },
logger = { type = "table", optional = true },
}
local Trainer = {}
Trainer.__index = Trainer
function Trainer.new(model, options)
local o = Validate.check("TrainerOptions", options, schema)
local self = setmetatable({}, Trainer)
self.model = model
self.options = o
self.rng = Random.new(o.seed)
self.logger = (o.logger or Logger.new({ scope = "RoLLM/Trainer" }))
self.step = 0
self._stopRequested = false
local params = Module.parameters(model)
if o.optimizer == "sgd" then
self.optimizer = Optim.SGD(params, { lr = o.learningRate, momentum = o.momentum, weightDecay = o.weightDecay })
elseif o.optimizer == "adam" then
self.optimizer = Optim.Adam(params, { lr = o.learningRate })
else
self.optimizer = Optim.AdamW(params, { lr = o.learningRate, weightDecay = o.weightDecay })
end
self.schedule = o.schedule
or Schedule.warmupCosine({
peak = o.learningRate,
warmup = o.warmupSteps or math.min(100, o.maxSteps // 10),
total = o.maxSteps,
floor = o.minLearningRate or o.learningRate * 0.1,
})
self.stepCompleted = Signal.new()
self.evaluated = Signal.new()
self.finished = Signal.new()
return self
end
function Trainer.stop(self)
(self)._stopRequested = true
end
local function poolFor(self)
local state = self
if state._pool == nil then
if self.options.workerPool then
state._pool = self.options.workerPool
elseif self.options.workers > 1 then
state._pool = Parallel.createPool(self.model.config, self.options.workers)
end
end
return state._pool
end
-- Releases worker Actors, if any. Safe to call more than once.
function Trainer.destroy(self)
local state = self
if state._pool and not self.options.workerPool then
state._pool:destroy()
end
state._pool = nil
end
function Trainer.trainStep(self, batch)
local model = self.model
local optimizer = self.optimizer
local started = Platform.clock()
local budget = Platform.budget(self.options.timeBudgetMs)
self.step = self.step + (1)
optimizer:zeroGrad()
local scale = 1 / #batch
local total, tokens = 0, 0
local pool = poolFor(self)
if pool then
-- Each worker returns gradients of scale * loss summed over its shard,
-- so adding them up reproduces the single-process gradient exactly.
local results = pool:compute(Parallel.snapshot(model), Parallel.shard(batch, pool.size), scale)
for _, entry in __iter(Module.namedParameters(model)) do
local grad = Tensor.ensureGrad(entry.tensor)
for _, r in __iter(results) do
local g = r.grads[entry.name]
for i = 1, #grad do
grad[i] = grad[i] + (g[i])
end
end
end
for _, r in __iter(results) do
total = total + (r.loss)
tokens = tokens + (r.tokens)
end
else
for _, ex in __iter(batch) do
local loss = model:loss(ex.x, ex.y)
total = total + (Tensor.item(loss))
tokens = tokens + (#ex.y)
Tensor.backward(Ops.scale(loss, scale))
budget:tick()
end
end
local gradNorm = (function() if self.options.gradClip > 0 then return Optim.clipGradNorm(optimizer.params, self.options.gradClip) else return Optim.clipGradNorm(optimizer.params, math.huge) end end)()
local lr = self.schedule(self.step)
optimizer:setLearningRate(lr)
optimizer:step()
local elapsed = Platform.clock() - started
local info = {
step = self.step,
loss = total * scale,
lr = lr,
gradNorm = gradNorm,
tokens = tokens,
tokensPerSecond = (function() if elapsed > 0 then return tokens / elapsed else return 0 end end)(),
elapsed = elapsed,
}
self.stepCompleted:fire(info)
return info
end
function Trainer.fit(self, dataset)
local o = self.options
local model = self.model
local logger = self.logger
local blockSize = model.config.blockSize
local hasVal = dataset:size("val") > 1
local started = Platform.clock();
(self)._stopRequested = false
logger:info(
"training %d params for %d steps (batch %d x %d tokens, %s, lr %.2g)",
Module.numParameters(model),
o.maxSteps,
o.batchSize,
blockSize,
self.optimizer.kind,
o.learningRate
)
local history = { steps = {}, loss = {}, evalSteps = {}, valLoss = {} }
local bestVal, bestStep = math.huge, 0
local bestWeights = nil
local evalsWithoutImprovement = 0
local stopReason = "completed"
local tokensSeen = 0
local lastLoss = math.huge
local recent = 0
local recentCount = 0
Module.setTraining(model, true)
local firstStep = self.step + 1
local lastStep = o.maxSteps
for _ = firstStep, lastStep do
local info = self:trainStep(dataset:batch("train", o.batchSize, blockSize, self.rng))
tokensSeen = tokensSeen + (info.tokens)
lastLoss = info.loss
recent = recent + (info.loss)
recentCount = recentCount + (1)
table.insert(history.steps, info.step)
table.insert(history.loss, info.loss)
if o.logEvery > 0 and (info.step % o.logEvery == 0 or info.step == lastStep) then
logger:info(
"step %4d/%d  loss %.4f  lr %.2e  |g| %.3f  %.0f tok/s",
info.step,
lastStep,
recent / recentCount,
info.lr,
info.gradNorm,
info.tokensPerSecond
)
recent, recentCount = 0, 0
end
local shouldEval = hasVal and o.evalEvery > 0 and (info.step % o.evalEvery == 0 or info.step == lastStep)
if shouldEval then
local result = Evaluate.split(model, dataset, "val", o.evalWindows)
local improved = result.loss < bestVal - 1e-6
if improved then
bestVal, bestStep = result.loss, info.step
evalsWithoutImprovement = 0
if o.restoreBest then
bestWeights = Module.snapshot(model)
end
else
evalsWithoutImprovement = evalsWithoutImprovement + (1)
end
table.insert(history.evalSteps, info.step)
table.insert(history.valLoss, result.loss)
logger:info(
"eval %4d  val loss %.4f  ppl %.2f%s",
info.step,
result.loss,
result.perplexity,
(function() if improved then return "  (best)" else return "" end end)()
)
self.evaluated:fire({
step = info.step,
trainLoss = info.loss,
valLoss = result.loss,
perplexity = result.perplexity,
bestValLoss = bestVal,
improved = improved,
})
if o.patience and evalsWithoutImprovement >= o.patience then
stopReason = "early-stopping"
logger:info("early stopping: no improvement in %d evaluations", o.patience)
break
end
end
if (self)._stopRequested then
stopReason = "stopped"
break
end
end
if bestWeights and bestStep ~= self.step then
Module.loadStateDict(model, bestWeights)
logger:info("restored weights from step %d (val loss %.4f)", bestStep, bestVal)
end
Module.setTraining(model, false)
self:destroy()
local result = {
steps = self.step,
finalLoss = lastLoss,
bestValLoss = bestVal,
bestStep = bestStep,
stopReason = stopReason,
elapsed = Platform.clock() - started,
tokensSeen = tokensSeen,
history = history,
}
self.finished:fire(result)
return result
end
function Trainer.state(self)
return { step = self.step, optimizer = self.optimizer:state(), rng = self.rng:getState() }
end
function Trainer.loadState(self, state)
self.step = state.step
self.optimizer:loadState(state.optimizer)
self.rng:setState(state.rng)
end
return Trainer
end
__mods['Util/Base64'] = function(require)
--!strict
--!native
local Base64 = {}
local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local PAD = string.byte("=")
local encodeTable = buffer.create(64)
local decodeTable = table.create(256, -1)
for i = 1, 64 do
local byte = string.byte(ALPHABET, i)
buffer.writeu8(encodeTable, i - 1, byte)
decodeTable[byte + 1] = i - 1
end
function Base64.encode(input)
local len = buffer.len(input)
local outLen = math.ceil(len / 3) * 4
local out = buffer.create(outLen)
local o = 0
local i = 0
while i + 2 < len do
local n = bit32.bor(
bit32.lshift(buffer.readu8(input, i), 16),
bit32.lshift(buffer.readu8(input, i + 1), 8),
buffer.readu8(input, i + 2)
)
buffer.writeu8(out, o, buffer.readu8(encodeTable, bit32.extract(n, 18, 6)))
buffer.writeu8(out, o + 1, buffer.readu8(encodeTable, bit32.extract(n, 12, 6)))
buffer.writeu8(out, o + 2, buffer.readu8(encodeTable, bit32.extract(n, 6, 6)))
buffer.writeu8(out, o + 3, buffer.readu8(encodeTable, bit32.extract(n, 0, 6)))
i = i + (3)
o = o + (4)
end
local rest = len - i
if rest == 1 then
local n = bit32.lshift(buffer.readu8(input, i), 16)
buffer.writeu8(out, o, buffer.readu8(encodeTable, bit32.extract(n, 18, 6)))
buffer.writeu8(out, o + 1, buffer.readu8(encodeTable, bit32.extract(n, 12, 6)))
buffer.writeu8(out, o + 2, PAD)
buffer.writeu8(out, o + 3, PAD)
elseif rest == 2 then
local n = bit32.bor(bit32.lshift(buffer.readu8(input, i), 16), bit32.lshift(buffer.readu8(input, i + 1), 8))
buffer.writeu8(out, o, buffer.readu8(encodeTable, bit32.extract(n, 18, 6)))
buffer.writeu8(out, o + 1, buffer.readu8(encodeTable, bit32.extract(n, 12, 6)))
buffer.writeu8(out, o + 2, buffer.readu8(encodeTable, bit32.extract(n, 6, 6)))
buffer.writeu8(out, o + 3, PAD)
end
return buffer.tostring(out)
end
function Base64.decode(input)
local len = #input
if len % 4 ~= 0 then
error("Base64.decode: input length must be a multiple of 4", 2)
end
local padding = 0
if len > 0 and string.byte(input, len) == PAD then
padding = padding + (1)
if string.byte(input, len - 1) == PAD then
padding = padding + (1)
end
end
local outLen = len // 4 * 3 - padding
local out = buffer.create(outLen)
local src = buffer.fromstring(input)
local o = 0
for i = 0, len - 1, 4 do
local n = 0
for j = 0, 3 do
local byte = buffer.readu8(src, i + j)
local v = (function() if byte == PAD then return 0 else return decodeTable[byte + 1] end end)()
if v < 0 then
error(string.format("Base64.decode: invalid character at %d", i + j + 1), 2)
end
n = bit32.bor(bit32.lshift(n, 6), v)
end
if o < outLen then
buffer.writeu8(out, o, bit32.extract(n, 16, 8))
end
if o + 1 < outLen then
buffer.writeu8(out, o + 1, bit32.extract(n, 8, 8))
end
if o + 2 < outLen then
buffer.writeu8(out, o + 2, bit32.extract(n, 0, 8))
end
o = o + (3)
end
return out
end
return Base64
end
__mods['Util/Bits'] = function(require)
--!strict
local Bits = {}
local TWO_32 = 4294967296
function Bits.imul(a, b)
local ah = bit32.rshift(a, 16)
local al = bit32.band(a, 0xFFFF)
local bh = bit32.rshift(b, 16)
local bl = bit32.band(b, 0xFFFF)
local high = bit32.lshift(ah * bl + al * bh, 16)
return (high + al * bl) % TWO_32
end
function Bits.u32(x)
return x % TWO_32
end
function Bits.fnv1a(s)
local hash = 2166136261
for i = 1, #s do
hash = bit32.bxor(hash, string.byte(s, i))
hash = Bits.imul(hash, 16777619)
end
return string.format("%08x", hash)
end
return Bits
end
__mods['Util/Json'] = function(require)
--!strict
local Json = {}
local OBJECT_MARKER = newproxy(false)
local objectTags = setmetatable({}, { __mode = "k" })
function Json.object(t)
local obj = t or {}
objectTags[obj] = true
return obj
end
Json.null = OBJECT_MARKER
local ESCAPES = {
['"'] = '\\"',
["\\"] = "\\\\",
["\b"] = "\\b",
["\f"] = "\\f",
["\n"] = "\\n",
["\r"] = "\\r",
["\t"] = "\\t",
}
local function escapeString(s)
return '"'
.. string.gsub(s, '[%c"\\]', function(c)
return ESCAPES[c] or string.format("\\u%04x", string.byte(c))
end)
.. '"'
end
local function encodeNumber(n)
if n ~= n or n == math.huge or n == -math.huge then
error("Json.encode: cannot encode NaN or infinity", 0)
end
if n == math.floor(n) and math.abs(n) < 2 ^ 53 then
return string.format("%d", n)
end
local short = string.format("%.14g", n)
if tonumber(short) == n then
return short
end
return string.format("%.17g", n)
end
local function isArray(t, canonical)
if objectTags[t] and not (canonical and next(t) == nil) then
return false, 0
end
local count = 0
for k in __iter(t) do
if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then
return false, 0
end
count = count + (1)
end
return count == #t, count
end
local function encodeValue(value, out, depth, canonical)
if depth > 200 then
error("Json.encode: nesting too deep (cycle?)", 0)
end
local kind = type(value)
if value == nil or value == OBJECT_MARKER then
table.insert(out, "null")
elseif kind == "boolean" then
table.insert(out, (function() if value then return "true" else return "false" end end)())
elseif kind == "number" then
table.insert(out, encodeNumber(value))
elseif kind == "string" then
table.insert(out, escapeString(value))
elseif kind == "table" then
local array, count = isArray(value, canonical)
if array then
table.insert(out, "[")
for i = 1, count do
if i > 1 then
table.insert(out, ",")
end
encodeValue(value[i], out, depth + 1, canonical)
end
table.insert(out, "]")
else
local keys = {}
for k in __iter(value) do
if type(k) ~= "string" then
error("Json.encode: object keys must be strings, got " .. type(k), 0)
end
table.insert(keys, k)
end
table.sort(keys)
table.insert(out, "{")
for i, k in __iter(keys) do
if i > 1 then
table.insert(out, ",")
end
table.insert(out, escapeString(k))
table.insert(out, ":")
encodeValue(value[k], out, depth + 1, canonical)
end
table.insert(out, "}")
end
else
error("Json.encode: unsupported type " .. kind, 0)
end
end
function Json.encode(value, canonical)
local out = {}
encodeValue(value, out, 0, canonical == true)
return table.concat(out)
end
-- Decoder -------------------------------------------------------------------
local function fail(c, msg)
error(string.format("Json.decode: %s at position %d", msg, c.i), 0)
end
local function skipWhitespace(c)
local _, finish = string.find(c.s, "^[ \t\r\n]*", c.i)
c.i = (finish) + 1
end
local decodeValue
local function codepointToUtf8(cp)
return utf8.char(cp)
end
local function decodeString(c)
c.i = c.i + (1) -- opening quote
local parts = {}
local s = c.s
while true do
local start = c.i
local stop = string.find(s, '["\\]', start)
if not stop then
fail(c, "unterminated string")
end
local stopAt = stop
if stopAt > start then
table.insert(parts, string.sub(s, start, stopAt - 1))
end
local ch = string.sub(s, stopAt, stopAt)
if ch == '"' then
c.i = stopAt + 1
break
end
local esc = string.sub(s, stopAt + 1, stopAt + 1)
if esc == "u" then
local hex = string.sub(s, stopAt + 2, stopAt + 5)
local cp = tonumber(hex, 16)
if not cp or #hex ~= 4 then
c.i = stopAt
fail(c, "invalid unicode escape")
end
local code = cp
local consumed = 6
if code >= 0xD800 and code <= 0xDBFF and string.sub(s, stopAt + 6, stopAt + 7) == "\\u" then
local low = tonumber(string.sub(s, stopAt + 8, stopAt + 11), 16)
if low and low >= 0xDC00 and low <= 0xDFFF then
code = 0x10000 + (code - 0xD800) * 0x400 + (low - 0xDC00)
consumed = 12
end
end
table.insert(parts, codepointToUtf8(code))
c.i = stopAt + consumed
else
local map = {
['"'] = '"',
["\\"] = "\\",
["/"] = "/",
b = "\b",
f = "\f",
n = "\n",
r = "\r",
t = "\t",
}
local decoded = map[esc]
if not decoded then
c.i = stopAt
fail(c, "invalid escape '\\" .. esc .. "'")
end
table.insert(parts, decoded)
c.i = stopAt + 2
end
end
return table.concat(parts)
end
local function decodeNumber(c)
local start, finish = string.find(c.s, "^-?%d+%.?%d*[eE]?[-+]?%d*", c.i)
if not start then
fail(c, "invalid number")
end
local text = string.sub(c.s, start, finish)
local n = tonumber(text)
if n == nil then
fail(c, "invalid number '" .. text .. "'")
end
c.i = (finish) + 1
return n
end
local function expectLiteral(c, literal, value)
if string.sub(c.s, c.i, c.i + #literal - 1) ~= literal then
fail(c, "unexpected token")
end
c.i = c.i + (#literal)
return value
end
decodeValue = function(c)
skipWhitespace(c)
local ch = string.sub(c.s, c.i, c.i)
if ch == "{" then
c.i = c.i + (1)
local obj = Json.object()
skipWhitespace(c)
if string.sub(c.s, c.i, c.i) == "}" then
c.i = c.i + (1)
return obj
end
while true do
skipWhitespace(c)
if string.sub(c.s, c.i, c.i) ~= '"' then
fail(c, "expected string key")
end
local key = decodeString(c)
skipWhitespace(c)
if string.sub(c.s, c.i, c.i) ~= ":" then
fail(c, "expected ':'")
end
c.i = c.i + (1)
obj[key] = decodeValue(c)
skipWhitespace(c)
local sep = string.sub(c.s, c.i, c.i)
c.i = c.i + (1)
if sep == "}" then
return obj
elseif sep ~= "," then
c.i = c.i - (1)
fail(c, "expected ',' or '}'")
end
end
elseif ch == "[" then
c.i = c.i + (1)
local arr = {}
skipWhitespace(c)
if string.sub(c.s, c.i, c.i) == "]" then
c.i = c.i + (1)
return arr
end
local n = 0
while true do
n = n + (1)
arr[n] = decodeValue(c)
skipWhitespace(c)
local sep = string.sub(c.s, c.i, c.i)
c.i = c.i + (1)
if sep == "]" then
return arr
elseif sep ~= "," then
c.i = c.i - (1)
fail(c, "expected ',' or ']'")
end
end
elseif ch == '"' then
return decodeString(c)
elseif ch == "t" then
return expectLiteral(c, "true", true)
elseif ch == "f" then
return expectLiteral(c, "false", false)
elseif ch == "n" then
return expectLiteral(c, "null", nil)
elseif ch == "" then
fail(c, "unexpected end of input")
end
return decodeNumber(c)
end
function Json.decode(text)
local c = { s = text, i = 1 }
local value = decodeValue(c)
skipWhitespace(c)
if c.i <= #text then
fail(c, "trailing characters")
end
return value
end
return Json
end
__mods['Util/Logger'] = function(require)
--!strict
local RANK = { debug = 1, info = 2, warn = 3, error = 4, silent = 5 }
local Logger = {}
local function defaultSink(level, message)
if level == "warn" or level == "error" then
warn(message)
else
print(message)
end
end
function Logger.new(options)
local opts = options or {}
local self = {
level = opts.level or "info",
scope = opts.scope or "RoLLM",
sink = opts.sink or defaultSink,
}
local function emit(logger, level, fmt, ...)
if RANK[level] < RANK[logger.level] then
return
end
local message = (function(...) if select("#", ...) > 0 then return string.format(fmt, ...) else return fmt end end)(...)
logger.sink(level, string.format("[%s] %s", logger.scope, message))
end
function self:enabled(level)
return RANK[level] >= RANK[self.level]
end
function self:debug(fmt, ...)
emit(self, "debug", fmt, ...)
end
function self:info(fmt, ...)
emit(self, "info", fmt, ...)
end
function self:warn(fmt, ...)
emit(self, "warn", fmt, ...)
end
function self:error(fmt, ...)
emit(self, "error", fmt, ...)
end
function self:child(scope)
return Logger.new({ level = self.level, scope = self.scope .. "/" .. scope, sink = self.sink })
end
return self
end
function Logger.capture(level)
local records = {}
local logger = Logger.new({
level = level or "debug",
sink = function(lvl, message)
table.insert(records, { level = lvl, message = message })
end,
})
return logger, records
end
return Logger
end
__mods['Util/Signal'] = function(require)
--!strict
local Signal = {}
function Signal.new()
local handlers = {}
local self = {}
local function remove(conn)
for i, entry in __iter(handlers) do
if entry.conn == conn then
table.remove(handlers, i)
return
end
end
end
function self:connect(handler)
local conn = { connected = true }
function conn:disconnect()
if self.connected then
self.connected = false
remove(self)
end
end
table.insert(handlers, { fn = handler, conn = conn })
return conn
end
function self:once(handler)
local conn
conn = self:connect(function(...)
conn:disconnect()
handler(...)
end)
return conn
end
function self:fire(...)
local snapshot = table.clone(handlers)
for _, entry in __iter(snapshot) do
if entry.conn.connected then
entry.fn(...)
end
end
end
function self:disconnectAll()
for _, entry in __iter(handlers) do
entry.conn.connected = false
end
table.clear(handlers)
end
function self:handlerCount()
return #handlers
end
return self
end
return Signal
end
__mods['Util/Validate'] = function(require)
--!strict
local Validate = {}
local function describe(spec)
local parts = { spec.type }
if spec.min and spec.max then
table.insert(parts, string.format("in [%s, %s]", tostring(spec.min), tostring(spec.max)))
elseif spec.min then
table.insert(parts, ">= " .. tostring(spec.min))
elseif spec.max then
table.insert(parts, "<= " .. tostring(spec.max))
end
if spec.oneOf then
table.insert(parts, "one of {" .. table.concat(spec.oneOf, ", ") .. "}")
end
return table.concat(parts, " ")
end
local function checkField(name, value, spec)
if value == nil then
if spec.optional or spec.default ~= nil then
return nil
end
return string.format("%s: required %s is missing", name, describe(spec))
end
local ok
if spec.type == "integer" then
ok = type(value) == "number" and value % 1 == 0
else
ok = type(value) == spec.type
end
if ok and type(value) == "number" then
local outOfRange = (spec.min ~= nil and value < spec.min) or (spec.max ~= nil and value > spec.max)
ok = value == value and not outOfRange
end
if ok and spec.oneOf then
ok = table.find(spec.oneOf, value) ~= nil
end
if not ok then
return string.format("%s: expected %s, got %s", name, describe(spec), tostring(value))
end
return nil
end
function Validate.check(label, config, schema, rules)
if config ~= nil and type(config) ~= "table" then
error(string.format("%s must be a table, got %s", label, type(config)), 3)
end
local input = config or {}
local problems = {}
for key in __iter(input) do
if type(key) ~= "string" or schema[key] == nil then
table.insert(problems, string.format("%s: unknown option", tostring(key)))
end
end
local result = {}
local names = {}
for name in __iter(schema) do
table.insert(names, name)
end
table.sort(names)
for _, name in __iter(names) do
local spec = schema[name]
local value = input[name]
local problem = checkField(name, value, spec)
if problem then
table.insert(problems, problem)
end
if value == nil then
value = spec.default
end
result[name] = value
end
if #problems == 0 and rules then
for _, rule in __iter(rules) do
local problem = rule(result)
if problem then
table.insert(problems, problem)
end
end
end
if #problems > 0 then
table.sort(problems)
error(string.format("%s is invalid:\n  - %s", label, table.concat(problems, "\n  - ")), 3)
end
return result
end
return Validate
end
__mods['Version'] = function(require)
--!strict
-- Library version. Keep it in sync with wally.toml.
local Version = {
major = 0,
minor = 3,
patch = 0,
prerelease = nil,
}
Version.string = string.format("%d.%d.%d", Version.major, Version.minor, Version.patch)
.. ((function() if Version.prerelease then return "-" .. Version.prerelease else return "" end end)())
return table.freeze(Version)
end
local RoLLM = {
Tensor = __load("Core/Tensor"), Ops = __load("Core/Ops"), Random = __load("Core/Random"),
Module = __load("NN/Module"), GPT = __load("NN/GPT"), ModelConfig = __load("Config/ModelConfig"),
Tokenizers = __load("Tokenizers/init"), Optimizer = __load("Optim/Optimizer"), Schedule = __load("Optim/Schedule"),
Dataset = __load("Training/Dataset"), Trainer = __load("Training/Trainer"), Evaluate = __load("Training/Evaluate"),
Sampler = __load("Inference/Sampler"), Generator = __load("Inference/Generator"), ChatSession = __load("Inference/ChatSession"),
Checkpoint = __load("Serialization/Checkpoint"), Codec = __load("Serialization/Codec"),
LanguageModel = __load("LanguageModel"), Platform = __load("Platform/init"), Json = __load("Util/Json"),
}
return RoLLM
end)()

local Ai = (function()
local Ai = {}
local C = {
	D = 32, H = 2, FF = 64, L = 2, NF = 6, MaxCtx = 90, MaxQ = 14, MaxOut = 60, Rmax = 10, MaxSent = 24,
	LR = 0.004, Clip = 1.0, Batch = 4, ReadySteps = 600, MaxSteps = 4000,
	TopP = 0.9, Temperature = 0.3, StopAtSentence = true, SingleSentence = true, Contiguous = true, MinReaderConf = 0.35,
	Seed = 1337, WeightDecay = 0.01, Slice = 0.002, Pause = 0.02, AutoLearn = true,
}
Ai.Config = C

local rand
do
	local r = Random and Random.new(C.Seed)
	if r then
		rand = function() return r:NextNumber() end
	else
		math.randomseed(C.Seed)
		rand = math.random
	end
end

local lastYield = os.clock()
local fastMode = false
local function yield()
	if fastMode then return end
	if os.clock() - lastYield > C.Slice then
		if task and task.wait then task.wait(C.Pause) end
		lastYield = os.clock()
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

----------------------------------------------------------------- texto
local function set(list)
	local s = {}
	for w in list:gmatch("%S+") do s[w] = true end
	return s
end

local STOP = set([[a o as os um uma uns umas de do da dos das em no na nos nas por para com sem e é ou que qual quais
quem quando onde como quanto quantos quantas porque se ao aos ser são foi era tem ter está esse essa isso isto eu você
me te seu sua meu minha serve servem mais muito sobre ele ela eles elas já também até the is are was of to in on and what who how
when where why which an it this that for with by as be does do]])
local TERM = { ["."] = true, ["!"] = true, ["?"] = true }
local PUNCT = { ["."] = true, ["!"] = true, ["?"] = true, [","] = true, [";"] = true, [":"] = true }
local QW = set("qual quais quem quando onde quanto quantos quantas como what who when where how why")

local UP = {
	["Á"] = "á", ["À"] = "à", ["Â"] = "â", ["Ã"] = "ã", ["É"] = "é", ["Ê"] = "ê", ["Í"] = "í",
	["Ó"] = "ó", ["Ô"] = "ô", ["Õ"] = "õ", ["Ú"] = "ú", ["Ü"] = "ü", ["Ç"] = "ç",
}
local AC = {
	["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["ä"] = "a", ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e",
	["í"] = "i", ["ì"] = "i", ["î"] = "i", ["ï"] = "i", ["ó"] = "o", ["ò"] = "o", ["ô"] = "o", ["õ"] = "o", ["ö"] = "o",
	["ú"] = "u", ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["ç"] = "c", ["ñ"] = "n",
	["Á"] = "a", ["À"] = "a", ["Â"] = "a", ["Ã"] = "a", ["Ä"] = "a", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Ë"] = "e",
	["Í"] = "i", ["Ì"] = "i", ["Î"] = "i", ["Ï"] = "i", ["Ó"] = "o", ["Ò"] = "o", ["Ô"] = "o", ["Õ"] = "o", ["Ö"] = "o",
	["Ú"] = "u", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u", ["Ç"] = "c", ["Ñ"] = "n",
}

local function lowerWord(w)
	w = w:lower()
	for k, v in pairs(UP) do w = w:gsub(k, v) end
	return w
end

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

local KeyCache = {}
local function keyOf(w)
	local k = KeyCache[w]
	if k then return k end
	local p = plainText(w)
	p = SYNW[p] or p
	if #p > 4 and p:sub(-1) == "s" then p = p:sub(1, -2) end
	p = SYNW[p] or p
	KeyCache[w] = p
	return p
end

local function tokenizeBoth(text)
	local s = text
	s = s:gsub("(%d)%.(%d)", "%1\2%2")
	s = s:gsub("(%d),(%d)", "%1\3%2")
	s = s:gsub("([%.,!%?;:])", " %1 ")
	s = s:gsub("[\"%(%)%[%]{}]", " ")
	local low, surf = {}, {}
	for w in s:gmatch("%S+") do
		w = w:gsub("\2", "."):gsub("\3", ",")
		if not w:match("^<.+>$") then
			surf[#surf + 1] = w
			low[#low + 1] = lowerWord(w)
		end
	end
	return low, surf
end

local function tokenize(text)
	local low = tokenizeBoth(text)
	return low
end

local function isContent(w)
	return not STOP[w] and not PUNCT[w]
end

local function content(list)
	local out = {}
	for _, w in ipairs(list) do
		if isContent(w) then out[#out + 1] = w end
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

local function detok(words)
	local s = table.concat(words, " ")
	s = s:gsub(" ([%.,!%?;:])", "%1")
	return (s:gsub("^%l", string.upper))
end

local function splitSentences(low, surf)
	local out, a = {}, 1
	for i = 1, #low do
		if TERM[low[i]] or i == #low then
			local w, s = {}, {}
			for j = a, i do
				w[#w + 1] = low[j]
				s[#s + 1] = surf[j]
			end
			out[#out + 1] = { words = w, surf = s }
			a = i + 1
		end
	end
	return out
end

----------------------------------------------------------------- tokens -> numeros
local V = { w2i = {}, i2w = {}, n = 0 }
local Emb = {}

local function hashVec(w)
	local h = 7
	for i = 1, #w do h = (h * 31 + w:byte(i)) % 4294967296 end
	local x = h
	for _ = 1, 3 do x = (x * 1664525 + 1013904223) % 4294967296 end
	local v = {}
	for d = 1, C.D do
		x = (x * 1664525 + 1013904223) % 4294967296
		v[d] = (x / 4294967296 * 2 - 1) * 0.8
	end
	return v
end

local function tokId(w)
	local id = V.w2i[w]
	if id then return id end
	V.n = V.n + 1
	id = V.n
	V.w2i[w], V.i2w[id] = id, w
	Emb[id] = hashVec(w)
	return id
end

local PEv, SV = {}, {}
do
	local maxT = C.MaxCtx + C.MaxQ + 3
	for j = 1, maxT do
		local row = {}
		for d = 1, C.D do
			local i = math.floor((d - 1) / 2)
			local ang = j / (10000 ^ (2 * i / C.D))
			row[d] = ((d % 2 == 1) and math.sin(ang) or math.cos(ang)) * 0.5
		end
		PEv[j] = row
	end
	for s = 0, C.MaxSent do
		local v = hashVec("<sent" .. s .. ">")
		for d = 1, C.D do v[d] = v[d] * 0.9 end
		SV[s] = v
	end
end

----------------------------------------------------------------- parametros
local P = {}
local function mat(name, r, c, scale, init)
	local p = { name = name, r = r, c = c, w = {}, g = {}, m = {}, v = {} }
	for i = 1, r do
		local wr, gr, mr, vr = {}, {}, {}, {}
		for j = 1, c do
			if init then wr[j] = init(i, j) else wr[j] = (rand() * 2 - 1) * scale end
			gr[j], mr[j], vr[j] = 0, 0, 0
		end
		p.w[i], p.g[i], p.m[i], p.v[i] = wr, gr, mr, vr
	end
	P[#P + 1] = p
	return p
end

local D, FF, NF = C.D, C.FF, C.NF
local Wf = mat("Wf", D, NF, 0.5)
local LP = {}
for l = 1, C.L do
	local a = math.sqrt(3 / D)
	LP[l] = {
		Wq = mat("Wq" .. l, D, D, a), Wk = mat("Wk" .. l, D, D, a),
		Wv = mat("Wv" .. l, D, D, a), Wo = mat("Wo" .. l, D, D, a * 0.5),
		W1 = mat("W1" .. l, FF, D, math.sqrt(6 / D)), b1 = mat("b1" .. l, 1, FF, 0, function() return 0 end),
		W2 = mat("W2" .. l, D, FF, math.sqrt(3 / FF) * 0.5), b2 = mat("b2" .. l, 1, D, 0, function() return 0 end),
	}
end
local Wqp = mat("Wqp", D, D, math.sqrt(3 / D))
local Wgp = mat("Wgp", D, D, math.sqrt(3 / D))
local S0 = mat("S0", 1, D, 0.3)
local kE = mat("kE", 1, D, 0.3)
local bE = mat("bE", 1, 1, 0, function() return -1 end)
local Rb = mat("Rb", 1, C.Rmax + 1, 0, function(_, j) return 1.5 - 0.4 * (j - 1) end)

local Steps, AdamT = 0, 0

local function zeroGrad()
	for _, p in ipairs(P) do
		for i = 1, p.r do
			local gr = p.g[i]
			for j = 1, p.c do gr[j] = 0 end
		end
	end
end

local function adamStep(scale)
	local n2 = 0
	for _, p in ipairs(P) do
		for i = 1, p.r do
			local gr = p.g[i]
			for j = 1, p.c do
				local g = gr[j] * scale
				n2 = n2 + g * g
			end
		end
	end
	local norm = math.sqrt(n2)
	local clip = norm > C.Clip and C.Clip / norm or 1
	AdamT = AdamT + 1
	local b1, b2 = 0.9, 0.999
	local c1, c2 = 1 - b1 ^ AdamT, 1 - b2 ^ AdamT
	local prog = math.min(1, Steps / C.MaxSteps)
	local lr = (C.LR * 0.2 + 0.5 * (C.LR * 0.8) * (1 + math.cos(math.pi * prog))) * math.min(1, 0.1 + 0.9 * AdamT / 30)
	local decay = 1 - lr * C.WeightDecay
	for _, p in ipairs(P) do
		for i = 1, p.r do
			local gr, wr, mr, vr = p.g[i], p.w[i], p.m[i], p.v[i]
			local dk = (p.r > 1) and decay or 1
			for j = 1, p.c do
				local g = gr[j] * scale * clip
				local m = b1 * mr[j] + (1 - b1) * g
				local v = b2 * vr[j] + (1 - b2) * g * g
				mr[j], vr[j] = m, v
				wr[j] = wr[j] * dk - lr * (m / c1) / (math.sqrt(v / c2) + 1e-8)
				gr[j] = 0
			end
		end
	end
end

----------------------------------------------------------------- amostra
local function buildSample(entries, qwords, skip)
	local words, surf, sid, start = {}, {}, {}, {}
	for s, e in ipairs(entries) do
		for i = 1, #e.words do
			if #words < C.MaxCtx then
				words[#words + 1] = e.words[i]
				surf[#surf + 1] = e.surf[i]
				sid[#sid + 1] = math.min(s, C.MaxSent)
				start[#start + 1] = (i == 1)
			end
		end
	end
	local Tc = #words
	local qset, qpre, rest = {}, {}, 0
	local sset, spre = {}, {}
	if skip then
		for _, w in ipairs(skip) do
			if isContent(w) then
				local k = keyOf(w)
				sset[k] = true
				if #k >= 5 then spre[k:sub(1, 5)] = true end
			end
		end
	end
	for _, w in ipairs(qwords) do
		if isContent(w) then
			local k = keyOf(w)
			if not (sset[k] or (#k >= 5 and spre[k:sub(1, 5)])) then rest = rest + 1 end
		end
	end
	local useSkip = rest > 0
	for _, w in ipairs(qwords) do
		if isContent(w) then
			local k = keyOf(w)
			if not (useSkip and (sset[k] or (#k >= 5 and spre[k:sub(1, 5)]))) then
				qset[k] = true
				if #k >= 5 then qpre[k:sub(1, 5)] = true end
			end
		end
	end
	local nqk = 0
	for _ in pairs(qset) do nqk = nqk + 1 end
	local ids, feats, sids, hit, sentSet, sentCnt = {}, {}, {}, {}, {}, {}
	for j = 1, Tc do
		local w = words[j]
		local k = keyOf(w)
		local m = 0
		if isContent(w) and (qset[k] or (#k >= 5 and qpre[k:sub(1, 5)])) then m = 1 end
		hit[j] = m
		if m == 1 then
			local s = sid[j]
			sentSet[s] = sentSet[s] or {}
			if not sentSet[s][k] then
				sentSet[s][k] = true
				sentCnt[s] = (sentCnt[s] or 0) + 1
			end
		end
	end
	for j = 1, Tc do
		local w = words[j]
		local cov = 0
		if nqk > 0 then cov = math.min(1, (sentCnt[sid[j]] or 0) / nqk) end
		ids[j] = tokId(w)
		sids[j] = sid[j]
		feats[j] = { hit[j], STOP[w] and 1 or 0, PUNCT[w] and 1 or 0, TERM[w] and 1 or 0, start[j] and 1 or 0, cov }
	end
	local T = Tc + 1
	ids[T], sids[T], feats[T] = tokId("<sep>"), 0, { 0, 0, 0, 0, 0, 0 }
	for i = 1, math.min(#qwords, C.MaxQ) do
		local w = qwords[i]
		T = T + 1
		ids[T], sids[T] = tokId(w), 0
		feats[T] = { 0, STOP[w] and 1 or 0, PUNCT[w] and 1 or 0, TERM[w] and 1 or 0, 0, 0 }
	end
	return { ids = ids, sid = sids, feats = feats, T = T, Tc = Tc, words = words, surf = surf }
end

----------------------------------------------------------------- encoder (self-attention)
local function encode(smp)
	local T, H = smp.T, C.H
	local dh = D / H
	local scale = 1 / math.sqrt(dh)
	local X = {}
	for j = 1, T do
		local e, f, sv, pe = Emb[smp.ids[j]], smp.feats[j], SV[smp.sid[j]], PEv[j]
		local row = {}
		for d = 1, D do
			local s = e[d] + pe[d] + sv[d]
			local wf = Wf.w[d]
			for k = 1, NF do s = s + wf[k] * f[k] end
			row[d] = s
		end
		X[j] = row
	end
	local layers = {}
	for l = 1, C.L do
		local Lp = LP[l]
		local c = { X = X }
		local Q, K, Vv = {}, {}, {}
		for j = 1, T do
			local x = X[j]
			local q, k, v = {}, {}, {}
			for i = 1, D do
				local wq, wk, wv = Lp.Wq.w[i], Lp.Wk.w[i], Lp.Wv.w[i]
				local sq, sk, sv = 0, 0, 0
				for t = 1, D do
					local xt = x[t]
					sq = sq + wq[t] * xt
					sk = sk + wk[t] * xt
					sv = sv + wv[t] * xt
				end
				q[i], k[i], v[i] = sq, sk, sv
			end
			Q[j], K[j], Vv[j] = q, k, v
			yield()
		end
		local A = {}
		for h = 1, H do
			local off = (h - 1) * dh
			local Ah = {}
			for i = 1, T do
				local qi = Q[i]
				local row, mx = {}, -1e30
				for j = 1, T do
					local kj = K[j]
					local s = 0
					for d = 1, dh do s = s + qi[off + d] * kj[off + d] end
					s = s * scale
					row[j] = s
					if s > mx then mx = s end
				end
				local sum = 0
				for j = 1, T do
					local e = math.exp(row[j] - mx)
					row[j] = e
					sum = sum + e
				end
				for j = 1, T do row[j] = row[j] / sum end
				Ah[i] = row
				yield()
			end
			A[h] = Ah
		end
		local Cc = {}
		for i = 1, T do
			local cv = {}
			for d = 1, D do cv[d] = 0 end
			for h = 1, H do
				local off, row = (h - 1) * dh, A[h][i]
				for j = 1, T do
					local a, vj = row[j], Vv[j]
					for d = 1, dh do cv[off + d] = cv[off + d] + a * vj[off + d] end
				end
			end
			Cc[i] = cv
			yield()
		end
		local X1, pre, Hf, X2 = {}, {}, {}, {}
		for j = 1, T do
			local cj, x = Cc[j], X[j]
			local x1 = {}
			for i = 1, D do
				local wo, s = Lp.Wo.w[i], 0
				for t = 1, D do s = s + wo[t] * cj[t] end
				x1[i] = x[i] + s
			end
			X1[j] = x1
			local pr, hf = {}, {}
			for i = 1, FF do
				local w1, s = Lp.W1.w[i], Lp.b1.w[1][i]
				for t = 1, D do s = s + w1[t] * x1[t] end
				pr[i] = s
				hf[i] = s > 0 and s or 0
			end
			pre[j], Hf[j] = pr, hf
			local x2 = {}
			for i = 1, D do
				local w2, s = Lp.W2.w[i], Lp.b2.w[1][i]
				for t = 1, FF do s = s + w2[t] * hf[t] end
				x2[i] = x1[i] + s
			end
			X2[j] = x2
			yield()
		end
		c.Q, c.K, c.V, c.A, c.C, c.X1, c.pre, c.Hf = Q, K, Vv, A, Cc, X1, pre, Hf
		layers[l] = c
		X = X2
	end
	return { X = X, layers = layers }
end

local function encBackward(smp, enc, dX)
	local T, H = smp.T, C.H
	local dh = D / H
	local scale = 1 / math.sqrt(dh)
	for l = C.L, 1, -1 do
		local Lp, c = LP[l], enc.layers[l]
		local dX1 = {}
		for j = 1, T do
			local dy = dX[j]
			local x1, hf, pr = c.X1[j], c.Hf[j], c.pre[j]
			local dhf = {}
			for t = 1, FF do dhf[t] = 0 end
			local b2g = Lp.b2.g[1]
			for i = 1, D do
				local g, w2, gw2 = dy[i], Lp.W2.w[i], Lp.W2.g[i]
				b2g[i] = b2g[i] + g
				for t = 1, FF do
					dhf[t] = dhf[t] + w2[t] * g
					gw2[t] = gw2[t] + g * hf[t]
				end
			end
			local dx1 = {}
			for i = 1, D do dx1[i] = dy[i] end
			local b1g = Lp.b1.g[1]
			for i = 1, FF do
				if pr[i] > 0 then
					local g, w1, gw1 = dhf[i], Lp.W1.w[i], Lp.W1.g[i]
					b1g[i] = b1g[i] + g
					for t = 1, D do
						dx1[t] = dx1[t] + w1[t] * g
						gw1[t] = gw1[t] + g * x1[t]
					end
				end
			end
			dX1[j] = dx1
			yield()
		end
		local dC = {}
		for j = 1, T do
			local dO, cj = dX1[j], c.C[j]
			local d = {}
			for t = 1, D do d[t] = 0 end
			for i = 1, D do
				local g, wo, gwo = dO[i], Lp.Wo.w[i], Lp.Wo.g[i]
				for t = 1, D do
					d[t] = d[t] + wo[t] * g
					gwo[t] = gwo[t] + g * cj[t]
				end
			end
			dC[j] = d
			yield()
		end
		local dQ, dK, dV = {}, {}, {}
		for j = 1, T do
			local a, b, e = {}, {}, {}
			for t = 1, D do a[t], b[t], e[t] = 0, 0, 0 end
			dQ[j], dK[j], dV[j] = a, b, e
		end
		for h = 1, H do
			local off = (h - 1) * dh
			for i = 1, T do
				local Ar = c.A[h][i]
				local dci = dC[i]
				local dA, dot = {}, 0
				for j = 1, T do
					local vj, s = c.V[j], 0
					for d = 1, dh do s = s + dci[off + d] * vj[off + d] end
					dA[j] = s
					dot = dot + Ar[j] * s
					local a, dvj = Ar[j], dV[j]
					for d = 1, dh do dvj[off + d] = dvj[off + d] + a * dci[off + d] end
				end
				local qi, dqi = c.Q[i], dQ[i]
				yield()
				for j = 1, T do
					local ds = Ar[j] * (dA[j] - dot) * scale
					local kj, dkj = c.K[j], dK[j]
					for d = 1, dh do
						dqi[off + d] = dqi[off + d] + ds * kj[off + d]
						dkj[off + d] = dkj[off + d] + ds * qi[off + d]
					end
				end
			end
		end
		local dXin = {}
		for j = 1, T do
			local x = c.X[j]
			local acc = {}
			for t = 1, D do acc[t] = dX1[j][t] end
			local dq, dk, dv = dQ[j], dK[j], dV[j]
			for i = 1, D do
				local gq, gk, gv = dq[i], dk[i], dv[i]
				local wq, wk, wv = Lp.Wq.w[i], Lp.Wk.w[i], Lp.Wv.w[i]
				local gwq, gwk, gwv = Lp.Wq.g[i], Lp.Wk.g[i], Lp.Wv.g[i]
				for t = 1, D do
					local xt = x[t]
					acc[t] = acc[t] + wq[t] * gq + wk[t] * gk + wv[t] * gv
					gwq[t] = gwq[t] + gq * xt
					gwk[t] = gwk[t] + gk * xt
					gwv[t] = gwv[t] + gv * xt
				end
			end
			dXin[j] = acc
			yield()
		end
		dX = dXin
	end
	for j = 1, T do
		local f, dx = smp.feats[j], dX[j]
		for d = 1, D do
			local gw, g = Wf.g[d], dx[d]
			for k = 1, NF do gw[k] = gw[k] + g * f[k] end
		end
	end
end

----------------------------------------------------------------- ponteiro (decodificador)
local function questionVec(smp, Hh)
	local g = {}
	for d = 1, D do g[d] = 0 end
	local nq = smp.T - smp.Tc
	for j = smp.Tc + 1, smp.T do
		local h = Hh[j]
		for d = 1, D do g[d] = g[d] + h[d] end
	end
	for d = 1, D do g[d] = g[d] / nq end
	return g, nq
end

local function pointerQuery(u, g)
	local q = {}
	for i = 1, D do
		local wa, wb, s = Wqp.w[i], Wgp.w[i], 0
		for k = 1, D do s = s + wa[k] * u[k] + wb[k] * g[k] end
		q[i] = s
	end
	return q
end

local function pointerScores(Hh, Tc, prev, q)
	local isd = 1 / math.sqrt(D)
	local sc = {}
	for j = prev + 1, Tc do
		local h, s = Hh[j], 0
		for d = 1, D do s = s + q[d] * h[d] end
		local dl = j - prev - 1
		if dl > C.Rmax then dl = C.Rmax end
		sc[j] = s * isd + Rb.w[1][dl + 1]
	end
	local ke, se = kE.w[1], 0
	for d = 1, D do se = se + q[d] * ke[d] end
	return sc, se * isd + bE.w[1][1]
end

local function pointerTrain(smp, enc, steps)
	local Hh, T, Tc = enc.X, smp.T, smp.Tc
	local isd = 1 / math.sqrt(D)
	local g, nq = questionVec(smp, Hh)
	local dH, dg = {}, {}
	for j = 1, T do
		local r = {}
		for d = 1, D do r[d] = 0 end
		dH[j] = r
	end
	for d = 1, D do dg[d] = 0 end
	local invN = 1 / #steps
	local prev, total = 0, 0
	for _, target in ipairs(steps) do
		local u = (prev == 0) and S0.w[1] or Hh[prev]
		local q = pointerQuery(u, g)
		yield()
		local sc, se = pointerScores(Hh, Tc, prev, q)
		local mx = se
		for j = prev + 1, Tc do
			if sc[j] > mx then mx = sc[j] end
		end
		local sum = 0
		for j = prev + 1, Tc do
			sc[j] = math.exp(sc[j] - mx)
			sum = sum + sc[j]
		end
		local pe = math.exp(se - mx)
		sum = sum + pe
		local tp = (target == 0) and (pe / sum) or (sc[target] / sum)
		total = total - math.log(math.max(tp, 1e-9))
		local dq = {}
		for d = 1, D do dq[d] = 0 end
		local rg = Rb.g[1]
		for j = prev + 1, Tc do
			local ds = (sc[j] / sum - ((j == target) and 1 or 0)) * invN
			local h, dhj = Hh[j], dH[j]
			local f = ds * isd
			for d = 1, D do
				dq[d] = dq[d] + f * h[d]
				dhj[d] = dhj[d] + f * q[d]
			end
			local dl = j - prev - 1
			if dl > C.Rmax then dl = C.Rmax end
			rg[dl + 1] = rg[dl + 1] + ds
		end
		do
			local ds = (pe / sum - ((target == 0) and 1 or 0)) * invN
			local f = ds * isd
			local ke, kg = kE.w[1], kE.g[1]
			for d = 1, D do
				dq[d] = dq[d] + f * ke[d]
				kg[d] = kg[d] + f * q[d]
			end
			bE.g[1][1] = bE.g[1][1] + ds
		end
		local du = {}
		for d = 1, D do du[d] = 0 end
		for i = 1, D do
			local gi = dq[i]
			local wa, wb, ga, gb = Wqp.w[i], Wgp.w[i], Wqp.g[i], Wgp.g[i]
			for k = 1, D do
				du[k] = du[k] + wa[k] * gi
				dg[k] = dg[k] + wb[k] * gi
				ga[k] = ga[k] + gi * u[k]
				gb[k] = gb[k] + gi * g[k]
			end
		end
		if prev == 0 then
			local s0g = S0.g[1]
			for d = 1, D do s0g[d] = s0g[d] + du[d] end
		else
			local dp = dH[prev]
			for d = 1, D do dp[d] = dp[d] + du[d] end
		end
		if target == 0 then break end
		prev = target
	end
	for j = smp.Tc + 1, T do
		local dj = dH[j]
		for d = 1, D do dj[d] = dj[d] + dg[d] / nq end
	end
	return total / #steps, dH
end

local function readDecode(smp, enc, opt)
	opt = opt or {}
	local Hh, Tc = enc.X, smp.Tc
	local g = questionVec(smp, Hh)
	local temp = opt.greedy and 0 or (opt.temp or C.Temperature)
	local topp = opt.topp or C.TopP
	local pos, logp, n = {}, 0, 0
	local prev, ended = 0, false
	for _ = 1, C.MaxOut do
		local u = (prev == 0) and S0.w[1] or Hh[prev]
		local q = pointerQuery(u, g)
		yield()
		local sc, se = pointerScores(Hh, Tc, prev, q)
		local cand = {}
		for j = prev + 1, Tc do
			if not (C.SingleSentence and prev > 0 and smp.sid[j] ~= smp.sid[pos[1]]) and not (C.Contiguous and prev > 0 and j ~= prev + 1) then
				cand[#cand + 1] = { pos = j, s = sc[j] }
			end
		end
		cand[#cand + 1] = { pos = 0, s = se }
		local mx = -1e30
		for _, c in ipairs(cand) do
			if c.s > mx then mx = c.s end
		end
		local sum1 = 0
		for _, c in ipairs(cand) do
			c.p1 = math.exp(c.s - mx)
			sum1 = sum1 + c.p1
		end
		for _, c in ipairs(cand) do c.p1 = c.p1 / sum1 end
		local pick
		if temp <= 0 then
			pick = cand[1]
			for _, c in ipairs(cand) do
				if c.s > pick.s then pick = c end
			end
		else
			local sum = 0
			for _, c in ipairs(cand) do
				c.pt = math.exp((c.s - mx) / temp)
				sum = sum + c.pt
			end
			for _, c in ipairs(cand) do c.pt = c.pt / sum end
			table.sort(cand, function(a, b) return a.pt > b.pt end)
			local cum, keep = 0, {}
			for _, c in ipairs(cand) do
				keep[#keep + 1] = c
				cum = cum + c.pt
				if cum >= topp then break end
			end
			local tot = 0
			for _, c in ipairs(keep) do tot = tot + c.pt end
			local r, acc = rand() * tot, 0
			pick = keep[#keep]
			for _, c in ipairs(keep) do
				acc = acc + c.pt
				if r <= acc then
					pick = c
					break
				end
			end
		end
		logp = logp + math.log(math.max(pick.p1, 1e-9))
		n = n + 1
		if pick.pos == 0 then
			ended = true
			break
		end
		pos[#pos + 1] = pick.pos
		prev = pick.pos
		if C.StopAtSentence and TERM[smp.words[pick.pos]] then
			ended = true
			break
		end
		if prev >= Tc then
			ended = true
			break
		end
	end
	return { pos = pos, prob = math.exp(logp / math.max(n, 1)), ended = ended }
end

----------------------------------------------------------------- documentos + recuperacao
local Docs, DocSeen, Recent = {}, {}, {}

local function docMatch(d, k)
	return d.keys[k] or (#k >= 5 and d.pre[k:sub(1, 5)]) or false
end

local function addKeys(d, words)
	for _, w in ipairs(words) do
		if isContent(w) then
			local k = keyOf(w)
			d.keys[k] = true
			if #k >= 5 then d.pre[k:sub(1, 5)] = true end
		end
	end
end

function Ai.AddDoc(text, source, hint)
	local low, surf = tokenizeBoth(text)
	if #low > 0 and not TERM[low[#low]] then
		low[#low + 1] = "."
		surf[#surf + 1] = "."
	end
	local added = 0
	for _, e in ipairs(splitSentences(low, surf)) do
		if #plain(e.words) >= 3 then
			local norm = table.concat(e.words, " ")
			if not DocSeen[norm] then
				DocSeen[norm] = true
				local d = { words = e.words, surf = e.surf, keys = {}, pre = {}, source = source or "user", hint = hint }
				for _, w in ipairs(e.words) do
					if isContent(w) then
						d.first = keyOf(w)
						break
					end
				end
				if isContent(e.words[1]) then d.lead = keyOf(e.words[1]) end
				for i, w in ipairs(e.words) do
					if isContent(w) and e.words[i + 1] == "é" then
						d.isdef = d.isdef or {}
						d.isdef[keyOf(w)] = true
					end
				end
				addKeys(d, e.words)
				if hint then addKeys(d, tokenize(hint)) end
				Docs[#Docs + 1] = d
				added = added + 1
			end
		end
	end
	return added
end

function Ai.Retrieve(question, k, minCov, excludeText)
	local qkeys, seen = {}, {}
	for _, w in ipairs(tokenize(question)) do
		if isContent(w) then
			local kk = keyOf(w)
			if not seen[kk] then
				seen[kk] = true
				qkeys[#qkeys + 1] = kk
			end
		end
	end
	if #qkeys == 0 or #Docs == 0 then return {} end
	local N = #Docs
	local idf, tot = {}, 0
	for _, q in ipairs(qkeys) do
		local df = 0
		for _, d in ipairs(Docs) do
			if docMatch(d, q) then df = df + 1 end
		end
		idf[q] = math.log(1 + (N + 0.5) / (df + 0.5))
		tot = tot + idf[q]
	end
	local used = {}
	for _, list in ipairs(Recent) do
		for _, d in ipairs(list) do used[d] = (used[d] or 0) + 1 end
	end
	local res = {}
	local exNorm = excludeText and table.concat(plain(tokenize(excludeText)), " ") or nil
	for _, d in ipairs(Docs) do
		local m = 0
		if not (exNorm and table.concat(plain(d.words), " ") == exNorm) then
			for _, q in ipairs(qkeys) do
				if docMatch(d, q) then m = m + idf[q] end
			end
		end
		if m > 0 then
			local cov = m / tot
			if cov >= (minCov or 0) then
				local bonus = 1
				for _, q in ipairs(qkeys) do
					if d.lead == q then
						bonus = 1.25
					elseif d.isdef and d.isdef[q] and bonus < 1.15 then
						bonus = 1.15
					elseif d.first == q and bonus < 1.1 then
						bonus = 1.1
					end
				end
				res[#res + 1] = { doc = d, cov = cov, score = cov * bonus * (0.85 ^ (used[d] or 0)) * (1 - math.min(0.3, #d.words * 0.002)) }
			end
		end
	end
	table.sort(res, function(a, b) return a.score > b.score end)
	local out = {}
	for i = 1, math.min(k or 3, #res) do out[i] = res[i] end
	return out
end

function Ai.MarkUsed(docs)
	local list = {}
	for _, d in ipairs(docs) do
		if d.words then list[#list + 1] = d end
	end
	Recent[#Recent + 1] = list
	if #Recent > 6 then table.remove(Recent, 1) end
end

local function entriesFrom(passages)
	local entries = {}
	for _, p in ipairs(passages) do
		if type(p) == "string" then
			local low, surf = tokenizeBoth(p)
			if #low > 0 and not TERM[low[#low]] then
				low[#low + 1] = "."
				surf[#surf + 1] = "."
			end
			for _, e in ipairs(splitSentences(low, surf)) do
				if #plain(e.words) >= 2 then entries[#entries + 1] = e end
			end
		else
			entries[#entries + 1] = p
		end
	end
	return entries
end

----------------------------------------------------------------- treino sintetico
local QPREF = { "o", "que", "é", "qual", "quem", "como", "quando", "onde", "a", "de", "do", "da" }

local function distinctive(words, others, wantAbsent)
	local c = {}
	for _, w in ipairs(words) do
		if isContent(w) then
			local k, hit = keyOf(w), false
			for _, d in ipairs(others) do
				if docMatch(d, k) then
					hit = true
					break
				end
			end
			if hit == (not wantAbsent) then c[#c + 1] = w end
		end
	end
	return c
end

local function makeTask()
	local nd = #Docs
	if nd < 6 then return nil end
	for _ = 1, 30 do
		local tgt = Docs[1 + math.floor(rand() * nd)]
		if #tgt.words <= 40 then
			local k = 2 + math.floor(rand() * 4)
			local others, usedD, tries, total = {}, { [tgt] = true }, 0, #tgt.words
			if rand() < 0.6 then
				for _ = 1, 25 do
					local d = Docs[1 + math.floor(rand() * nd)]
					if not usedD[d] and total + #d.words <= C.MaxCtx then
						local shared = false
						for _, w in ipairs(tgt.words) do
							if isContent(w) and docMatch(d, keyOf(w)) then
								shared = true
								break
							end
						end
						if shared then
							usedD[d] = true
							others[#others + 1] = d
							total = total + #d.words
							break
						end
					end
				end
			end
			while #others < k and tries < 40 do
				tries = tries + 1
				local d = Docs[1 + math.floor(rand() * nd)]
				if not usedD[d] and total + #d.words <= C.MaxCtx then
					usedD[d] = true
					others[#others + 1] = d
					total = total + #d.words
				end
			end
			local neg = rand() < 0.15
			local src = tgt
			if neg then
				src = Docs[1 + math.floor(rand() * nd)]
				if usedD[src] then src = nil end
			end
			if src and #others >= 1 then
				local cand
				if neg then cand = distinctive(src.words, (function()
					local all = { tgt }
					for _, d in ipairs(others) do all[#all + 1] = d end
					return all
				end)(), true)
				else cand = distinctive(tgt.words, others, true) end
				if #cand >= 1 then
					local nq = math.min(#cand, 1 + math.floor(rand() * 2))
					local qw = {}
					for _ = 1, math.floor(rand() * 3) do qw[#qw + 1] = QPREF[1 + math.floor(rand() * #QPREF)] end
					for _ = 1, nq do qw[#qw + 1] = cand[1 + math.floor(rand() * #cand)] end
					if not neg and rand() < 0.5 then
						local common = {}
						for _, w in ipairs(tgt.words) do
							if isContent(w) then common[#common + 1] = w end
						end
						if #common > 0 then qw[#qw + 1] = common[1 + math.floor(rand() * #common)] end
					end
					qw[#qw + 1] = "?"
					local order = {}
					for _, d in ipairs(others) do order[#order + 1] = d end
					local at = 1 + math.floor(rand() * (#order + 1))
					table.insert(order, at, tgt)
					local off, steps = 0, {}
					for _, d in ipairs(order) do
						if d == tgt and not neg then
							for i = 1, #d.words do steps[#steps + 1] = off + i end
						end
						if d == tgt then break end
						off = off + #d.words
					end
					steps[#steps + 1] = 0
					return order, qw, steps
				end
			end
		end
	end
	return nil
end

local function trainBatch(n)
	local total, cnt = 0, 0
	for _ = 1, n or C.Batch do
		local entries, qw, steps = makeTask()
		if entries then
			local smp = buildSample(entries, qw)
			local enc = encode(smp)
			local loss, dH = pointerTrain(smp, enc, steps)
			encBackward(smp, enc, dH)
			total = total + loss
			cnt = cnt + 1
			yield()
		end
	end
	if cnt == 0 then
		zeroGrad()
		return nil
	end
	adamStep(1 / cnt)
	Steps = Steps + 1
	return total / cnt
end

local Probe = {}
local function reliability()
	local s = 0
	for _, v in ipairs(Probe) do s = s + v end
	return (s + 1) / (#Probe + 2)
end

local function probe(k)
	for _ = 1, k do
		local entries, qw, steps = makeTask()
		if entries then
			local smp = buildSample(entries, qw)
			local r = readDecode(smp, encode(smp), { greedy = true })
			local ok = r.ended and #r.pos == #steps - 1
			if ok then
				for i = 1, #r.pos do
					if r.pos[i] ~= steps[i] then
						ok = false
						break
					end
				end
			end
			Probe[#Probe + 1] = ok and 1 or 0
			if #Probe > 40 then table.remove(Probe, 1) end
			yield()
		end
	end
end

----------------------------------------------------------------- API
function Ai.Tokenize(text) return tokenize(text) end
function Ai.Content(text) return content(tokenize(text)) end
function Ai.DocText(d) return detok(d.surf) end

function Ai.IsQuestion(text)
	local toks = tokenize(text)
	local q = text:match("%?%s*$") or QW[toks[1] or ""] or (toks[1] == "o" and toks[2] == "que")
	return q and true or false
end

function Ai.Ready() return Steps >= C.ReadySteps end

function Ai.Stats()
	return { steps = Steps, reliability = reliability(), probes = #Probe, docs = #Docs, ready = Steps >= C.ReadySteps }
end

function Ai.TrainBatch(n)
	return exclusive(trainBatch, n)
end

function Ai.Consolidate()
	return exclusive(function()
		if Steps >= C.MaxSteps then
			probe(1)
			return reliability()
		end
		trainBatch(C.Batch)
		probe(2)
		return reliability()
	end)
end

function Ai.Read(question, passages, opt)
	return exclusive(function()
		fastMode = true
		local okR, resR = pcall(function()
		local entries = entriesFrom(passages)
		if #entries == 0 then return { answer = "", confidence = 0, empty = true } end
		local smp = buildSample(entries, tokenize(question), opt and opt.topic and tokenize(opt.topic) or nil)
		local r = readDecode(smp, encode(smp), opt)
		local words = {}
		for i, p in ipairs(r.pos) do words[i] = smp.surf[p] end
		local text = #words > 0 and detok(words) or ""
		return { answer = text, confidence = r.prob, empty = #words == 0, ended = r.ended, positions = r.pos }
		end)
		fastMode = false
		if not okR then error(resR, 0) end
		return resR
	end)
end

function Ai.Export()
	local params, docs = {}, {}
	for _, p in ipairs(P) do params[#params + 1] = { name = p.name, r = p.r, c = p.c, w = p.w } end
	for _, d in ipairs(Docs) do
		if d.source ~= "base" then
			docs[#docs + 1] = { text = detok(d.surf), source = d.source, hint = d.hint }
		end
	end
	return { params = params, steps = Steps, probe = Probe, docs = docs, D = C.D, H = C.H, FF = C.FF, L = C.L, NF = C.NF }
end

function Ai.Import(d)
	if d.D ~= C.D or d.H ~= C.H or d.FF ~= C.FF or d.L ~= C.L or d.NF ~= C.NF then error("dimensões incompatíveis", 0) end
	local byName = {}
	for _, sp in ipairs(d.params or {}) do byName[sp.name] = sp end
	for _, p in ipairs(P) do
		local sp = byName[p.name]
		if sp and sp.r == p.r and sp.c == p.c then
			for i = 1, p.r do
				for j = 1, p.c do p.w[i][j] = sp.w[i][j] end
			end
		end
	end
	Steps = d.steps or 0
	Probe = d.probe or {}
	for _, x in ipairs(d.docs or {}) do Ai.AddDoc(x.text, x.source, x.hint) end
end

----------------------------------------------------------------- base inicial
local SEED = {
	"Eu sou o GhostCode, um assistente que busca textos na base local e na Wikipédia e resume a resposta com uma rede Transformer escrita em Luau.",
	"O Roblox é uma plataforma de jogos e criação online fundada em 2004 por David Baszucki e Erik Cassel e lançada em 2006.",
	"O Roblox Studio é o editor oficial usado para criar experiências e jogos no Roblox.",
	"Luau é a linguagem de programação do Roblox, derivada do Lua 5.1, com tipagem gradual, melhor desempenho e código aberto.",
	"Um LocalScript executa no cliente, ou seja, no dispositivo do jogador, e é usado para interface, entrada do usuário e câmera.",
	"Um Script comum executa no servidor e controla a lógica confiável do jogo.",
	"Um ModuleScript guarda código reutilizável e devolve um valor que é obtido com a função require.",
	"RemoteEvent e RemoteFunction permitem comunicação entre cliente e servidor, e o servidor nunca deve confiar cegamente nos dados do cliente.",
	"DataStoreService permite salvar dados persistentes dos jogadores entre sessões e as chamadas devem ser protegidas com pcall.",
	"TweenService cria animações suaves de propriedades como posição, tamanho, transparência e cor usando TweenInfo.",
	"UDim2.new recebe quatro valores: escala X, deslocamento X em pixels, escala Y e deslocamento Y em pixels.",
	"As funções task.wait, task.spawn e task.delay são as recomendadas no lugar de wait, spawn e delay, que são antigas.",
	"Players.LocalPlayer só existe em LocalScripts, porque representa o jogador do cliente local.",
	"ReplicatedStorage é replicado para servidor e clientes, enquanto ServerStorage e ServerScriptService existem somente no servidor.",
	"StarterGui guarda as interfaces que são copiadas para o PlayerGui de cada jogador quando ele entra.",
	"Workspace contém os objetos 3D do mundo do jogo, como Parts e Models.",
	"Robux é a moeda virtual do Roblox.",
	"HttpService permite fazer requisições HTTP a partir do servidor e precisa estar habilitado nas configurações do jogo.",
	"Em Luau as tabelas são a única estrutura de dados composta e arrays começam no índice 1.",
	"A função pcall executa outra função em modo protegido e devolve se houve sucesso, evitando que um erro pare o script.",
	"Metatables com __index permitem herança e comportamento personalizado em tabelas.",
	"Em Luau nil e false são falsos e todos os outros valores, incluindo 0 e string vazia, são verdadeiros.",
	"A linguagem Lua foi criada em 1993 na PUC-Rio, no Brasil, por Roberto Ierusalimschy, Waldemar Celes e Luiz Henrique de Figueiredo.",
	"Python foi criado por Guido van Rossum e lançado pela primeira vez em 1991.",
	"discord.py é uma biblioteca Python para criar bots do Discord usando async e await.",
	"JavaScript foi criado por Brendan Eich em 1995.",
	"Git é um sistema de controle de versão criado por Linus Torvalds em 2005.",
	"O Linux foi criado por Linus Torvalds e anunciado em 1991.",
	"HTTP significa HyperText Transfer Protocol.",
	"Um byte tem 8 bits.",
	"A capital do Brasil é Brasília, inaugurada em 1960.",
	"A capital da França é Paris.",
	"A capital do Japão é Tóquio.",
	"A capital de Portugal é Lisboa.",
	"A capital da Argentina é Buenos Aires.",
	"A capital dos Estados Unidos é Washington.",
	"A independência do Brasil foi proclamada em 7 de setembro de 1822 por Dom Pedro I.",
	"O Brasil foi alcançado pelos portugueses em 1500, sob o comando de Pedro Álvares Cabral.",
	"A Segunda Guerra Mundial ocorreu entre 1939 e 1945.",
	"Alberto Santos-Dumont fez em 1906, em Paris, o voo do 14-Bis, reconhecido no Brasil como o primeiro voo de avião.",
	"A velocidade da luz no vácuo é de cerca de 300 mil quilômetros por segundo.",
	"A água ferve a 100 graus Celsius ao nível do mar e congela a 0 grau Celsius.",
	"A Terra leva cerca de 365 dias para dar uma volta completa ao redor do Sol.",
	"O maior planeta do Sistema Solar é Júpiter.",
	"O planeta mais próximo do Sol é Mercúrio.",
	"O maior oceano do mundo é o Oceano Pacífico.",
	"O maior país do mundo em área é a Rússia.",
	"A fórmula química da água é H2O.",
	"A fotossíntese é o processo pelo qual plantas usam luz solar, água e gás carbônico para produzir açúcar e oxigênio.",
	"O DNA guarda a informação genética dos seres vivos.",
	"Albert Einstein formulou a teoria da relatividade.",
	"O Sol é a estrela no centro do Sistema Solar e fornece luz e calor para a Terra.",
	"A Lua é o único satélite natural da Terra e leva cerca de 27 dias para orbitá-la.",
	"O Amazonas é o maior rio do mundo em volume de água e atravessa o Brasil, o Peru e a Colômbia.",
	"O português é a língua oficial do Brasil e de Portugal.",
	"A internet é uma rede mundial de computadores conectados que trocam informações.",
	"Um algoritmo é uma sequência finita de passos para resolver um problema.",
	"A memória RAM guarda temporariamente os dados dos programas que estão em execução.",
	"Um processador executa as instruções dos programas e faz os cálculos do computador.",
}
for _, fact in ipairs(SEED) do Ai.AddDoc(fact, "base") end

pcall(function() shared.LuauNet = Ai end)

return Ai
end)()

local SAVE_FILE = "GhostCode_brain.json"

local function saveBrain()
	if not writefile then return false end
	local ok, js = pcall(function() return game:GetService("HttpService"):JSONEncode(Ai.Export()) end)
	if not ok then return false end
	writefile(SAVE_FILE, js)
	return true
end

local function loadBrain()
	if not (isfile and readfile and isfile(SAVE_FILE)) then return false end
	local ok = pcall(function() Ai.Import(game:GetService("HttpService"):JSONDecode(readfile(SAVE_FILE))) end)
	return ok
end

loadBrain()

do
	local RunService = game:GetService("RunService")
	local ema = 60
	RunService.Heartbeat:Connect(function(dt)
		ema = ema * 0.9 + (1 / math.max(dt, 1 / 240)) * 0.1
		if ema < 40 then
			Ai.Config.Pause = 0.25
		elseif ema < 52 then
			Ai.Config.Pause = 0.08
		else
			Ai.Config.Pause = 0.02
		end
	end)
end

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
				local okL, n = pcall(Ai.AddDoc, it.text, "shared")
				if okL and n and n > 0 then learned = true end
			end
		end
	end
	if type(data.cursor) == "number" then Sync.cursor = data.cursor end
	if learned then pcall(saveBrain) end
end

local VOICE_FILE = "GhostCode_voice.json"
local Voice = { Enabled = USE_VOICE, Temperature = 0.2, TopP = 0.9, lm = nil, lastError = nil, recent = {} }

local function loadVoice()
	if Voice.lm then return true end
	if not (isfile and readfile and isfile(VOICE_FILE)) then
		Voice.lastError = "GhostCode_voice.json não encontrado"
		return false
	end
	local ok, res = pcall(function() return RoLLM.LanguageModel.load(readfile(VOICE_FILE)) end)
	if ok then
		Voice.lm = res
		Voice.lastError = nil
		return true
	end
	Voice.lastError = tostring(res)
	return false
end

local function validReply(s)
	if #s < 3 or #s > 160 then return false end
	if not s:find("[%.!%?]$") then return false end
	if s:find("%c") then return false end
	for w in s:gmatch("%S+") do
		if #w > 16 then return false end
	end
	return true
end

local PAPO = {
	["oi"] = { "Oi! Pode perguntar ou me ensinar algo.", "Olá! Em que posso ajudar?", "Oi, tudo bem? Me pergunte qualquer coisa." },
	["ola"] = { "Olá! Como posso ajudar hoje?", "Oi! Estou pronto para responder ou aprender algo novo." },
	["opa"] = { "Opa! Pode mandar sua pergunta.", "Fala! Em que posso ajudar?" },
	["e ai"] = { "E aí! O que você quer saber?", "Fala! Pode mandar sua pergunta." },
	["bom dia"] = { "Bom dia! Em que posso ajudar?", "Bom dia! Pode perguntar." },
	["boa tarde"] = { "Boa tarde! O que vamos ver hoje?", "Boa tarde! Pode mandar sua dúvida." },
	["boa noite"] = { "Boa noite! Posso ajudar com algo?", "Boa noite! Me conte o que você precisa." },
	["tudo bem"] = { "Tudo bem por aqui! E com você?", "Tudo certo! Em que posso ajudar?" },
	["como voce esta"] = { "Estou bem, obrigado por perguntar! E você?", "Funcionando bem! Como posso ajudar?" },
	["como vai"] = { "Vou bem, obrigado! E você?", "Tudo certo por aqui! Como posso ajudar?" },
	["obrigado"] = { "De nada!", "Por nada! Qualquer coisa é só chamar.", "Disponha!" },
	["obrigada"] = { "De nada!", "Por nada! Qualquer coisa é só chamar.", "Disponha!" },
	["valeu"] = { "Tamo junto!", "De nada! Precisando, é só falar." },
	["tchau"] = { "Até mais!", "Tchau! Volte quando quiser.", "Até logo!" },
	["ate mais"] = { "Até mais!", "Até logo! Volte quando quiser." },
	["ok"] = { "Certo!", "Beleza.", "Tudo bem." },
	["legal"] = { "Que bom que gostou!", "Fico feliz em ajudar." },
	["kkk"] = { "Haha! Pode continuar.", "Rindo por aqui também!" },
	["kkkk"] = { "Haha! Pode continuar.", "Rindo por aqui também!" },
	["nao entendi"] = { "Pode reformular a pergunta? Vou tentar de novo.", "Tudo bem, me explique de outro jeito." },
	["me ajuda"] = { "Claro! Me diga o que você precisa.", "Com certeza! Qual é a dúvida?" },
	["voce erra"] = { "Posso errar sim, sou pequeno. Por isso mostro a confiança de cada resposta.", "Às vezes erro. Confira a confiança que aparece embaixo." },
	["voce e uma ia"] = { "Sim, sou uma rede neural pequena escrita em Luau.", "Sou uma IA bem pequena, feita em Luau para rodar no Roblox." },
	["como voce aprende"] = { "Quando você me conta algo, eu guardo na memória e treino minha rede em segundo plano.", "Eu guardo o que você diz e uso depois para responder." },
	["o que voce faz"] = { "Eu busco informações na minha memória e na Wikipédia e respondo com base no que encontro.", "Respondo perguntas lendo textos e aprendo o que você me ensina." },
	["quem e voce"] = { "Eu sou o GhostCode, um assistente que busca respostas na memória e na Wikipédia.", "Sou o GhostCode, uma rede neural em Luau que lê textos e responde." },
	["voce e inteligente"] = { "Sou pequeno, mas aprendo com o que você ensina.", "Tento ser útil dentro dos meus limites." },
}
local VOICE_POOL = {
	fato = { "Anotado!", "Entendi, guardei isso.", "Boa, vou lembrar disso.", "Registrado na minha memória.", "Certo! Já aprendi essa.", "Beleza, salvei essa informação.", "Ok, isso agora faz parte do que sei.", "Guardei! Pode perguntar depois." },
	["sem resposta"] = { "Não achei isso na minha memória nem na Wikipédia.", "Ainda não sei responder isso. Pode me ensinar?", "Não encontrei nada sobre isso. Se você me contar, eu aprendo.", "Não sei sobre isso ainda, e prefiro não chutar.", "Não achei uma fonte para isso, então não vou inventar." },
}

local function simNorm(s)
	s = plainText(s):gsub("[^%w%s]", "")
	s = s:gsub("%s+", " ")
	return (s:match("^%s*(.-)%s*$"))
end

local function simRatio(a, b)
	local la, lb = #a, #b
	if la == 0 or lb == 0 then return 0 end
	local prev, cur = {}, {}
	for j = 0, lb do prev[j] = j end
	for i = 1, la do
		cur[0] = i
		local ai = a:byte(i)
		for j = 1, lb do
			local cost = (ai == b:byte(j)) and 0 or 1
			cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
		end
		prev, cur = cur, prev
	end
	return 1 - prev[lb] / math.max(la, lb)
end

function Voice.say(tag, text, phrase)
	if not Voice.Enabled or not Voice.lm then return nil end
	local pool = (tag == "papo" and PAPO[phrase]) or VOICE_POOL[tag]
	if not pool or #pool == 0 then return nil end
	local t = (text:gsub("%s+", " "))
	local n = utf8.len(t)
	if n and n > 40 then t = t:sub(1, utf8.offset(t, 41) - 1) end
	local prompt = "Usuário: [" .. tag .. "] " .. t .. "\nGhost:"
	local outs = {}
	for _, temp in ipairs({ Voice.Temperature, Voice.Temperature + 0.2 }) do
		local ok, out = pcall(function()
			return Voice.lm:generate(prompt, {
				temperature = temp, topP = Voice.TopP, repetitionPenalty = 1.05,
				maxNewTokens = 44, stop = { "\n" },
			})
		end)
		if ok and type(out) == "string" then outs[#outs + 1] = simNorm(out) end
	end
	local ranked = {}
	for _, c in ipairs(pool) do
		local cn, best = simNorm(c), 0
		for _, o in ipairs(outs) do
			local s = simRatio(o, cn)
			if s > best then best = s end
		end
		ranked[#ranked + 1] = { text = c, score = best + math.random() * 0.01 }
	end
	table.sort(ranked, function(x, y) return x.score > y.score end)
	local chosen
	for _, r in ipairs(ranked) do
		local seen = false
		for _, old in ipairs(Voice.recent) do
			if old == r.text then seen = true end
		end
		if not seen and (r.score >= 0.55 or not chosen) then
			chosen = r.text
			if r.score >= 0.55 then break end
		end
	end
	chosen = chosen or ranked[1].text
	Voice.recent[#Voice.recent + 1] = chosen
	if #Voice.recent > 4 then table.remove(Voice.recent, 1) end
	return chosen
end

local function isChat(q)
	local s = simNorm(q)
	if PAPO[s] then return s end
	return nil
end

pcall(function() shared.GhostVoice = Voice end)

local ACKS = {
	"Anotado.", "Entendi, vou lembrar disso.", "Certo, guardei essa informação.",
	"Ok, aprendi isso.", "Beleza, registrei.",
}
local lastAck = 0

local function ack(text, tag, q)
	if not text and tag and q then
		local v = Voice.say(tag, q)
		if v then return { kind = "voice", answer = v, confidence = 0, src = "Voz" } end
	end
	local i = lastAck
	while #ACKS > 1 and i == lastAck do i = math.random(1, #ACKS) end
	lastAck = i
	return { kind = "ack", answer = text or ACKS[i], confidence = 0 }
end

local LOCAL_MIN = 0.6

local function wikiPassages(q)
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
	return list, best
end

local function gather(q, exclude, allowWiki)
	local hits = Ai.Retrieve(q, 3, 0.34, exclude)
	if #hits > 0 and hits[1].cov >= LOCAL_MIN then return "local", hits end
	if allowWiki and Wiki.Enabled then
		local list, best = wikiPassages(q)
		if list then return "wiki", list, best end
	end
	if #hits > 0 and allowWiki then return "local", hits end
	return nil
end

local function answerFrom(q, kind, a, b)
	local minConf = Ai.Config.MinReaderConf
	if kind == "local" then
		local top = a[1]
		local docs = {}
		for _, h in ipairs(a) do
			if #docs == 0 or h.cov >= math.max(0.5, top.cov - 0.25) then docs[#docs + 1] = h.doc end
		end
		Ai.MarkUsed(docs)
		local r = Ai.Read(q, docs)
		if Ai.Ready() and not r.empty and r.confidence >= minConf then
			return { kind = "read", answer = r.answer, confidence = r.confidence * top.cov, src = "Memória" }
		end
		return { kind = "extract", answer = Ai.DocText(top.doc), confidence = top.cov * 0.8, src = "Memória" }
	end
	local r = Ai.Read(q, a, { topic = b.title })
	if Ai.Ready() and not r.empty and r.confidence >= minConf then
		return {
			kind = "read",
			answer = r.answer .. "\n(Fonte: Wikipédia — " .. b.title .. ")",
			confidence = r.confidence * b.conf,
			src = "Wikipédia",
		}
	end
	return extractive(b)
end

local function askBrain(q)
	local a, b = q:find("=>", 1, true)
	if a then
		local n = Ai.AddDoc(q:sub(b + 1), "user", q:sub(1, a - 1))
		if n > 0 then pcall(saveBrain) end
		return ack(n > 0 and "Aprendi a resposta para essa pergunta." or "Isso eu já sabia.")
	end
	local chat = isChat(q)
	if chat and Voice.lm then
		local v = Voice.say("papo", q, chat)
		if v then return { kind = "voice", answer = v, confidence = 0, src = "Voz" } end
	end
	local isQ = Ai.IsQuestion(q)
	Wiki.lastError = nil
	local result
	local ok, kind, x, y = pcall(gather, q, (not isQ) and q or nil, isQ)
	if ok and kind then
		local okA, res = pcall(answerFrom, q, kind, x, y)
		if okA then result = res end
	end
	if not result then
		if isQ then
			local msg = Voice.say("sem resposta", q) or "Não encontrei isso na minha memória nem na Wikipédia."
			if Wiki.lastError then msg = msg .. "\n[Wikipédia indisponível: " .. Wiki.lastError .. "]" end
			result = { kind = "noknow", answer = msg, confidence = 0 }
		else
			result = ack(nil, "fato", q)
		end
	end
	if not isQ and Ai.Config.AutoLearn then
		local n = Ai.AddDoc(q, "user")
		if n > 0 then
			pcall(saveBrain)
			enqueueShare(q)
		end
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
	local src = r.src or ((r.kind == "wiki" or r.kind == "wiki_partial") and "Wikipédia" or nil)
	if r.kind == "voice" then
		footer.Text = "Voz · GPT do RoLLM · pode errar"
	elseif r.kind == "noknow" or r.kind == "error" or r.kind == "invalid" or r.kind == "ack" or r.kind == "ignored" then
		footer.Text = "GhostCode pode cometer erros."
	else
		footer.Text = string.format("%sConfiança %d%% · Leitor %d%%", src and (src .. " · ") or "", c, mem)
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
		local st = Ai.Stats()
		if not BACKGROUND_TRAINING then
			task.wait(5)
		elseif st.steps < Ai.Config.ReadySteps then
			pcall(Ai.Consolidate)
			task.wait()
		else
			task.wait(15)
			if not busy and st.steps < Ai.Config.MaxSteps then pcall(Ai.Consolidate) end
		end
		rounds += 1
		if rounds % 40 == 0 then pcall(saveBrain) end
	end
end)

task.spawn(function()
	task.wait(2)
	if USE_VOICE then pcall(loadVoice) end
end)
