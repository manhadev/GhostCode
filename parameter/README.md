<div align="center">

<img src="../assets/gifs/ghost_ideas_slow.gif" width="120" alt="GhostCode thinking" />

<h1>GhostCode Intent Classifier</h1>

**A 331,656-parameter MLP that reads a player's message and guesses what they want next.**

From *"faz um script que abre uma porta"* to `gerar_codigo` — before the language model ever sees the prompt.

<p>
  <img alt="parameters" src="https://img.shields.io/badge/parameters-331,656-111111?style=for-the-badge" />
  <img alt="input" src="https://img.shields.io/badge/input-256_dims-00A2FF?style=for-the-badge" />
  <img alt="classes" src="https://img.shields.io/badge/classes-8-f5a623?style=for-the-badge" />
  <img alt="format" src="https://img.shields.io/badge/format-float32_LE-555555?style=for-the-badge" />
  <img alt="status" src="https://img.shields.io/badge/status-research_snapshot-c0392b?style=for-the-badge" />
</p>

[English](#overview) · [Português](#pt-br) · [Files](#files) · [Feature extraction](#feature-extraction) · [Known issues](#known-issues) · [Fixing the snapshot](#fixing-the-snapshot)

</div>

---

<a id="pt-br"></a>

## Português

> 🇧🇷 Resumo em português. O documento completo está em inglês.

Esta pasta guarda os pesos de um **classificador de intenção** — uma MLP pequena que recebe a mensagem do jogador e devolve uma de 8 classes (`gerar_codigo`, `explicar_codigo`, `corrigir_erro`, `otimizar`, `conceitos`, `exemplo`, `conversa`, `ensinar`). O `src/loadstring/GhostCode_Integration.lua.txt` carrega esses arquivos via raw do GitHub e usa o resultado para dar um "empurrão" na rede principal do GhostCode.

**Arquitetura:** `256 → Dense(512)+ReLU → Dense(384)+ReLU → Dense(8)` → 331.656 parâmetros.

**Estado atual: snapshot de pesquisa, não um modelo pronto para produção.** Os pesos das camadas 1 e 2 estão íntegros (nos arquivos com `HERE` no nome), os `.bin` de bias estão **corrompidos** (foram salvos como texto UTF-8 em vez de float32) e o `layer_3_weights.bin` foi **removido** do repositório por estar corrompido e não ter fonte de recuperação. O `metadata.json` descreve uma **outra geração** do modelo (512→1024→2048→128, 2,9 mi de parâmetros, inicialização em zeros) que não é a que o código carrega.

**O que funciona:** os biases corretos estão em `layer_*_biases.json`; os pesos de L1 e L2 estão em `layer_1_weightsHERE.bin` (512×256) e `layer_2_weightsHERE.bin` (384×512); o vocabulário está em `vocab (1).json`.

**O que falta para rodar de ponta a ponta:** regravar os biases em float32 a partir dos JSON, renomear os arquivos `HERE` e reexportar o `layer_3_weights.bin` (8×384) do checkpoint original. O passo a passo está em [Fixing the snapshot](#fixing-the-snapshot).

---

## Status

> ⚠️ **This folder is a research snapshot, not a runnable model.** Weights from two different generations of the network are mixed together, and binary files were saved through a lossy text encoding, which replaces most bytes with `U+FFFD`. The layer-3 weights were beyond repair and have been removed.

| | Today |
|---|---|
| **Intact** | `layer_1_weightsHERE.bin` (512×256), `layer_2_weightsHERE.bin` (384×512), the three `*_biases.json`, `vocab (1).json` |
| **Corrupted** | `layer_1_biases.bin` (53% of bytes are `U+FFFD`), `layer_2_biases.bin` (56%), `layer_3_biases.bin` (70%) |
| **Removed** | `layer_3_weights.bin` — 68% corrupted and the wrong size (22,231 B for a 12,288 B tensor). Deleted from the repo: nothing here can rebuild it, and shipping it only guaranteed garbage logits |
| **Missing** | `layer_1_weights.bin` — the 512×256 weights exist only under the placeholder name `layer_1_weightsHERE.bin` |
| **Contradictory** | `metadata.json` describes a 2,886,784-parameter network (512→1024→2048→128, zero-initialised) — a different generation from the 331,656-parameter network that the README and the loader describe |
| **Result** | The loader now fails closed: with no layer-3 weights it sets `Intent.Ready = false` and the classifier stays off instead of returning confident noise |

## Overview

The classifier is a tiny **intent router**. It sits in front of the language model and answers one question cheaply: *what kind of request is this?*

That answer is used to steer behaviour before any API call is made — teaching the agent a fact, retrieving a memory, falling back to small talk, or handing the prompt to the coding loop. Running a 331k-parameter MLP is free next to a round trip to a provider, and it works offline.

It is not a replacement for the model in `src/loadstring/GhostCodeAI.luau`. It is the doorman.

## Classes

| ID | Class | Meaning | Typical trigger |
|---|---|---|---|
| 0 | `gerar_codigo` | wants code written | *"faz um script que teleporta o player"* |
| 1 | `explicar_codigo` | wants existing code explained | *"o que esse loop faz?"* |
| 2 | `corrigir_erro` | reporting a bug, wants a fix | *"deu erro de nil index aqui"* |
| 3 | `otimizar` | wants it faster / lighter | *"isso tá lagando, melhora"* |
| 4 | `conceitos` | asking about a Roblox/Luau concept | *"o que é um RemoteEvent?"* |
| 5 | `exemplo` | wants a practical example | *"me dá um exemplo de UIGridLayout"* |
| 6 | `conversa` | small talk, greetings | *"e aí, beleza?"* |
| 7 | `ensinar` | teaching the agent something new | *"lembra que nesse jogo moeda é 'gems'"* |

Labels are in Portuguese because the classifier was trained on Portuguese player messages; the tokenizer strips accents, so `céu` and `ceu` hash to the same features.

## Architecture

```text
input 256  →  Dense(512) + ReLU  →  Dense(384) + ReLU  →  Dense(8)  →  argmax
```

| Layer | Weight shape | Weights | Biases | Total |
|---|---|---|---|---|
| `layer_1` | 512 × 256 | 131,072 | 512 | 131,584 |
| `layer_2` | 384 × 512 | 196,608 | 384 | 196,992 |
| `layer_3` | 8 × 384 | 3,072 | 8 | 3,080 |
| **Total** | | **330,752** | **904** | **331,656** |

Weights are stored **row-major, `[out][in]`** — the `PyTorch` `Linear` convention, so `W[o][i]` is flat index `(o-1)*in + i`. Biases are one vector per layer. Everything is little-endian `float32` with no header, no magic bytes, no versioning.

## Files

| File | Shape | Size | Status |
|---|---|---|---|
| `vocab (1).json` | 710,164 strings | 23.3 MB | ✅ valid — but see the note below |
| `layer_1_weightsHERE.bin` | 512 × 256 | 524,288 B | ✅ valid weights, ⚠️ placeholder name |
| `layer_2_weightsHERE.bin` | 384 × 512 | 786,432 B | ✅ valid weights, ⚠️ placeholder name |
| `layer_1_biases.json` | 512 floats | 10.8 KB | ✅ valid — source of truth |
| `layer_2_biases.json` | 384 floats | 8.2 KB | ✅ valid — source of truth |
| `layer_3_biases.json` | 8 floats | 178 B | ✅ valid — source of truth |
| `metadata.json` | — | 1.6 KB | ⚠️ describes the other generation |
| `layer_2_weights.bin` | 2,048 × 1,024 | 8.0 MB | ⚠️ every value is `0.0` (zero-initialised, untrained) |
| `layer_1_biases.bin` | expected 2,048 B | 3,172 B | ❌ corrupted (`U+FFFD` text) |
| `layer_2_biases.bin` | expected 1,536 B | 2,435 B | ❌ corrupted |
| `layer_3_biases.bin` | expected 32 B | 60 B | ❌ corrupted |
| `layer_3_weights.bin` | expected 12,288 B | — | ❌ removed — was 22,231 B, 68% corrupted |
| `layer_1_weights.bin` | 1,024 × 512 | — | ❌ missing (that shape belongs to the other generation) |

> **The vocabulary is 710,164 entries, but the extractor only looks at the first 180 — and 179 of those are `_G`-prefixed API names containing a space** (`_G AbsolutePosition`, `_G InputBegan`…). The tokenizer splits on `%w+`, so a multi-word entry can never match a token: the only vocabulary word a player can actually hit is the literal `_G` at index 1. In practice, every feature comes from the residual hash. Fixing or replacing this list is the highest-leverage change in the folder — see [Known issues](#known-issues).

## Feature extraction

The vector must be built exactly this way, or the weights mean nothing. This is the contract implemented by [`src/loadstring/GhostCode_Integration.lua.txt`](../src/loadstring/GhostCode_Integration.lua.txt):

1. **Normalise** — lowercase, then strip accents character by character (`á→a`, `ç→c`, `ñ→n`, 18 pairs in total).
2. **Tokenise** — `%w+`, i.e. letters and digits, everything else is a separator.
3. **Bag of words** — `feats` starts as 256 zeros. With `bowSize = min(180, 256-16) = 180`, a token whose 1-based index in the vocabulary is `≤ 180` adds `1.0` to `feats[idx]`. In the shipped vocabulary this branch is dead: 179 of the first 180 entries contain a space and can never be produced by the `%w+` tokenizer, leaving only the literal `_G`.
4. **Residual hashing** — the remaining 76 dimensions. For each token, `h = (h*31 + byte) mod 2³¹-1`, then `feats[181 + h mod 76] += 1.0`; rehash with `h = (h*1664525 + 1013904223) mod 2³¹-1` and add `0.5` to `feats[181 + h mod 76]`.
5. **L2 normalise** — divide by `sqrt(Σx²) + 1e-8`.

```python
import re

ACCENTS = str.maketrans("áàâãäéèêëíìîïóòôõöúùûüçñ", "aaaaaeeeeiiiiooooouuuucn")

def feats(text, vocab, dim=256, bow=180):
    x = [0.0] * dim
    table = {w: i + 1 for i, w in enumerate(vocab)}
    for tok in re.findall(r"\w+", text.lower().translate(ACCENTS)):
        idx = table.get(tok)
        if idx and idx <= bow:
            x[idx - 1] += 1.0
        h = 0
        for ch in tok.encode():
            h = (h * 31 + ch) % 2147483647
        x[bow + h % (dim - bow)] += 1.0
        h = (h * 1664525 + 1013904223) % 2147483647
        x[bow + h % (dim - bow)] += 0.5
    n = sum(v * v for v in x) ** 0.5 + 1e-8
    return [v / n for v in x]
```

## Forward pass

```text
h1 = relu(W1 · x  + b1)     # 512
h2 = relu(W2 · h1 + b2)     # 384
z  = W3 · h2 + b3           # 8 logits
```

The class is the `argmax` of the logits; the reported confidence is `softmax(z)[argmax]`. A reference implementation, using only the files that are currently intact:

```python
import json, pathlib, numpy as np

P = pathlib.Path("parameter")
W1 = np.fromfile(P / "layer_1_weightsHERE.bin", "<f4").reshape(512, 256)
b1 = np.array(json.loads((P / "layer_1_biases.json").read_text()), dtype="<f4")
W2 = np.fromfile(P / "layer_2_weightsHERE.bin", "<f4").reshape(384, 512)
b2 = np.array(json.loads((P / "layer_2_biases.json").read_text()), dtype="<f4")
b3 = np.array(json.loads((P / "layer_3_biases.json").read_text()), dtype="<f4")
# W3 = np.fromfile(P / "layer_3_weights.bin", "<f4").reshape(8, 384)  # removed — re-export it

x  = np.array(feats(text, json.loads((P / "vocab (1).json").read_text())))
h1 = np.maximum(W1 @ x  + b1, 0)
h2 = np.maximum(W2 @ h1 + b2, 0)
# logits = W3 @ h2 + b3
```

## How GhostCode loads it

[`GhostCode_Integration.lua.txt`](../src/loadstring/GhostCode_Integration.lua.txt) fetches everything from `raw.githubusercontent.com/.../main/parameter/` on startup and exposes `shared.GhostIntent`:

- **Vocabulary** — tries `vocab%20(1).json` first, then `vocab.json`. Accepts a plain array, `{list = ...}` or `{index = ...}`.
- **Weights** — tries `layer_X_weights.bin`, then `layer_X_weightsHERE.bin`.
- **Biases** — tries the `.bin` first, and falls back to `layer_X_biases.json` **only if the HTTP request fails**. A corrupted-but-downloadable `.bin` is treated as valid data, which is exactly what happens today.
- **Forward pass** — pure Luau: `bytesToFloat32` decodes IEEE-754 by hand, `matvec` does the multiply-accumulate, `relu` clamps, the class is the argmax of the 8 logits.
- **Usage** — `Intent.predict(text)` returns `(class_name, confidence, class_id)`, and `Intent.nudge(Ai, text, name, conf)` pushes the result into the main brain when confidence is `≥ 0.55`.

It degrades quietly: with `Intent.Ready == false`, `predict` returns `nil, 0` and nothing downstream changes.

## Known issues

<details>
<summary><b>1. Four binaries were saved as text</b></summary>

The three bias files — and the layer-3 weights before they were removed — were saved through a text-mode round trip: 53–70% of their bytes are UTF-8 replacement characters (`EF BF BD`). Probably a copy/paste or an editor that re-encoded them. The original values survive in the `*_biases.json` files, and for the layer-3 weights they do not survive at all.
</details>

<details>
<summary><b>2. <code>layer_3_weights.bin</code> was removed — it cannot be rebuilt here</b></summary>

It was 22,231 bytes where 8×384×4 = 12,288 were expected, with 68% of its bytes replaced by `U+FFFD`. No source in this repository can reconstruct those 3,072 floats, so the file was deleted rather than kept as a trap that loads "successfully" and returns garbage. The cost is transparent: `Intent.load()` now returns `false`, `Intent.Ready` stays `false`, and `predict` returns `nil, 0` until the weights are re-exported from the training checkpoint. Everything upstream of that layer is intact and tested.
</details>

<details>
<summary><b>3. Two generations are mixed in one folder</b></summary>

`metadata.json` describes 512→1024→2048→128 (2,886,784 parameters, zero-initialised "deterministic, no random"), which matches `layer_2_weights.bin` (2,048×1,024, all zeros) and nothing else. The 256→512→384→8 network of the README matches the `HERE` files and the JSON biases. With every weight at zero, that layer contributes nothing but its bias — it is an untrained placeholder, not a backup of the working copy.
</details>

<details>
<summary><b>4. The bag-of-words branch can only ever fire on the token <code>_G</code></b></summary>

The first 180 vocabulary entries are an alphabetical `_G` API dump — `_G AbsolutePosition`, `_G inicialização`, `_G InputBegan`. A `%w+` tokenizer emits single words, so 179 of those 180 entries are unreachable, and the only matchable one is `_G` itself. Common words like `script`, `que` and `erro` do exist in the list, but at indices 221,073 / 199,408 / 89,145 — far past the 180-entry cutoff, so they only reach the model through the hash. The classifier is therefore running on hashed character features alone, which explains why it distinguishes *some* intents and collapses on others.
</details>

<details>
<summary><b>5. 100% training accuracy means very little here</b></summary>

The dataset was synthetic Portuguese examples generated for this task. A perfect score on the training set of a synthetic corpus measures how separable the templates were, not how the model behaves on real players.
</details>

## Fixing the snapshot

Everything below is reversible and needs no retraining, except step 3.

**1 · Re-encode the biases as raw float32**

```python
import json, pathlib, numpy as np

P = pathlib.Path("parameter")
for name, n in (("layer_1", 512), ("layer_2", 384), ("layer_3", 8)):
    b = np.array(json.loads((P / f"{name}_biases.json").read_text()), dtype="<f4")
    assert b.shape == (n,), (name, b.shape)
    b.tofile(P / f"{name}_biases.bin")
```

**2 · Give the weights their real names** — archive the zero-filled file first, or the rename collides with it:

```powershell
New-Item -ItemType Directory -Force parameter\_archive | Out-Null
git mv parameter/layer_2_weights.bin parameter/_archive/layer_2_weights_2048x1024_zeros.bin
git mv parameter/layer_1_weightsHERE.bin parameter/layer_1_weights.bin
git mv parameter/layer_2_weightsHERE.bin parameter/layer_2_weights.bin
```

**3 · Re-export `layer_3_weights.bin`** — 8×384 float32, row-major, from the training checkpoint, and commit it back. Nothing in this repository can regenerate it; the corrupted copy was removed for that reason.

**4 · Make `metadata.json` describe the generation you keep** — same shapes, same `total_parameters`, and drop the zero-initialisation note for a trained model.

**5 · Verify the folder before committing**

```python
import pathlib

expected = {
    "layer_1_weights.bin": (512, 256),   # after steps 1-3
    "layer_2_weights.bin": (384, 512),
    "layer_3_weights.bin": (8, 384),
}
for name, (o, i) in expected.items():
    size = pathlib.Path("parameter", name).stat().st_size
    assert size == o * i * 4, f"{name}: {size} != {o*i*4}"
    print(f"ok  {name:22} {o}x{i}  {size} B")
```

**6 · Optional, but worth it** — trim `vocab (1).json` to the words that actually matter (or raise `bowSize` and hash the full list through `Intent.wordToIdx`), then retrain on messages collected in-game instead of templates.

## Training notes

| | |
|---|---|
| **Initialisation** | Xavier/Glorot |
| **Optimiser** | Adam |
| **Data** | synthetic Portuguese messages, grouped by the 8 intent classes |
| **Reported accuracy** | 100% on the synthetic training set |
| **Input features** | bag-of-words prefix + residual hashing (see above) |

A 331k-parameter model is small enough to run inside an executor without hurting the frame budget. If you extend it, keep the input contract fixed — the Luau loader decodes the same 256 floats it always has, and a silent mismatch produces confident nonsense rather than an error.

## Related

- [GhostCode](../README.md) — the agent this classifier serves
- [GhostCode_Integration.lua.txt](../src/loadstring/GhostCode_Integration.lua.txt) — the loader and feature extractor
- [LuauNet.lua](../src/neural/LuauNet.lua) — the separate, self-training language model experiment

## License

MIT — same as the parent repository. See [`../LICENSE`](../LICENSE).

---

<div align="center">
  <sub>Small model, honest README. <a href="https://github.com/manhadev/GhostCode">GhostCode</a></sub>
</div>
