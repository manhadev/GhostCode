# GhostCode Local AI (Python)

Brain local para o GhostCode: geração com **Ollama**, roteamento por intenção e
recuperação de contexto (RAG) sobre a pasta `skills/` — tudo na sua máquina, sem
chamada de nuvem e sem dependências para instalar (apenas a biblioteca padrão do
Python 3.10+).

```
user message -> intent router (MLP local, se os pesos forem usaveis; senao, keywords)
              -> BM25 sobre skills/*.md + README.md
              -> Ollama (/api/chat) -> reply
```

O servidor HTTP opcional expõe os mesmos passos como OpenAI-compatible, para o
Luau (Roblox ou Lune) chamar de outro lugar.

---

## Requisitos

- Python 3.10+ (testado em 3.14). Não precisa `pip install`.
- [Ollama](https://ollama.com/download) com um modelo instalado, por exemplo:

```bash
ollama pull llama3.2:1b
# ou, orientado a codigo:
ollama pull qwen2.5-coder:1.5b
```

O Ollama precisa estar rodando (`ollama serve`; o instalador costuma iniciar
sozinho). A primeira requisição pode demorar alguns segundos enquanto o modelo
carrega na memoria.

---

## Rapido

Da raiz do repositorio:

```bash
# lista os modelos disponivos no Ollama
python python/run_ai.py --models

# uma resposta unica (imprime so a reply)
python python/run_ai.py "faz um script que cria um sign com o texto Hello"

# chat interativo (/exit, /reset, /models, /help)
python python/run_ai.py --chat
```

Da pasta `python/` (o `run_ai.py` adiciona a pasta do pacote ao `sys.path`):

```bash
cd python
python run_ai.py "faz um script que cria um sign"
python run_ai.py --serve --port 8765
python -m ghostcode_ai --models
```

Sair de um `--serve` com `Ctrl+C`.

Exemplo com resposta em JSON (util para integracao):

```bash
python python/run_ai.py --json "o que e um RemoteEvent?"
```

---

## Usando do Python

O pacote fica em `python/ghostcode_ai`. Se voce estiver na raiz do repositorio,
adicione `python` ao `sys.path`; se estiver dentro de `python/`, o import funciona
direto.

```python
import sys
sys.path.insert(0, "python")  # remova se estiver executando de dentro de python/

from ghostcode_ai import LocalAssistant

assistant = LocalAssistant(model="llama3.2:1b")
reply = assistant.ask("faz um script que cria um sign")
print(reply)
```

`ask()` devolve texto puro. Para saber a intencao e as fontes usadas, use
`ask_ex()`:

```python
answer = assistant.ask_ex("me da um exemplo de UIGridLayout")
print(answer.reply)
print(answer.intent, answer.intent_confidence, answer.intent_source)
print(answer.rag_used, answer.sources)
```

Com historico de conversa (o assistente mantem apenas os ultimos N mensagens):

```python
history = []
first = assistant.ask_ex("faz um sign", history)
history.append({"role": "user", "content": "faz um sign"})
history.append({"role": "assistant", "content": first.reply})

second = assistant.ask_ex("agora faz com texto outra cor", history)
print(second.reply)
```

Opcoes interessantes:

```python
LocalAssistant(
    model="qwen2.5-coder:1.5b",
    ollama_url="http://127.0.0.1:11434",
    k=4,                # chunks de RAG por consulta
    use_rag=False,      # desliga as notas do projeto
    use_intent=False,   # desliga o roteamento (vira conversa direta)
    history_limit=20,
    temperature=0.3,
    max_tokens=512,
    timeout=180,
)
```

Se o Ollama nao estiver acessivel, `ask()` levanta `OllamaError` com a causa
(`ghostcode_ai.OllamaError`). Nao ha resposta inventada.

### RAG e o indice

O index BM25 e construito a partir de `skills/*.md` e do `README.md` na raiz. A
primeira consulta (ou `--rag`) cria `python/rag/index/index.json`; depois ele e
reutilizado. Se voce editar as skills, rode:

```bash
python python/run_ai.py --build-index
```

O index guarda a assinatura (tamanho/mtime) dos fontes e reconstruye sozinho
quando algo muda. Para inspecionar sem chamar o Ollama:

```bash
python python/run_ai.py --rag "UIGridLayout cell spacing" --k 3
python python/run_ai.py --rag "DataStore" --json
```

Hoje o corpus tem ~540 KB e ~670 chunks em ~33 fontes; a construcao leva
menos de um segundo e a busca e instantanea.

### Classificador de intencoes (MLP local)

Existe um MLP pequeno em `parameter/` (331 mil ou ~2,9 milhoes de parametros, dependendo
da geracao). O carregador e **estrito**: ele le o `metadata.json`, confere cada
tensor em float32 little-endian contra as shapes declaradas e so roda se tudo
bater. Se nao bater, ele fica `Ready = false`, lista os problemas e o assistente
usa um roteador de keywords (as 8 classes: `gerar_codigo`,
`explicar_codigo`, `corrigir_erro`, `otimizar`, `conceitos`, `exemplo`,
`conversa`, `ensinar`).

O snapshot atual da pasta `parameter/` esta misturado (metadata diz
512->1024->2048->128, mas os bins de peso/bias nao batem nas shapes e o input
do metadata e 512 enquanto o extrator produz 256). Por isso hoje o helper
reporta `source=fallback`. Isso e proposital: prefiro nao carregar pesos
incompativeis e devolver lixo. Consulte com:

```bash
python python/run_ai.py --intent "faz um script"
python python/run_ai.py --intent "deu erro de nil index"
```

A saida mostra `source=model` quando o MLP realmente roda. Para usar o MLP, exporte
os pesos do checkpoint original no formato do `parameter/README.md`
(float32 LE, row-major `[out][in]`, biases como JSON ou float32) e garanta que a
primeira camada aceite as 256 features do extrator. O detalhe do snapshot esta em
`parameter/README.md`.

---

## Usando com Luau

O Luau nao executa Python. A ponte e HTTP: o servidor Python roda na maquina e o
Luau chama a API compativel com OpenAI usando o cliente ja existente em
`luau/src/gateway_client.lua`.

### 1. Subir o servidor

Da raiz do repositorio:

```bash
python python/run_ai.py --serve --host 127.0.0.1 --port 8765
```

Com token (recomendado se for por LAN):

```bash
python python/run_ai.py --serve --port 8765 --token MEU_TOKEN
```

A porta padrao do servidor e 8765. A raiz (`/`) mostra uma pagina de status; os
endpoints estao na secao API abaixo.

### 2. Lune / Termux

Exemplo pronto: `luau/examples/python_ai_chat.luau`.

```lua
--!nocheck
-- Start the Python server first:
--   python python/run_ai.py --serve --port 8765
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

local reply, chatError = Gateway.generate("Escreva uma funcao Luau que cria um sign.")
if reply then
    print("GhostCode: " .. reply)
else
    warn("chat failed: " .. tostring(chatError))
end
```

Rode da raiz do repositorio:

```bash
lune run luau/examples/python_ai_chat.luau
```

O cliente usa `/api/health`, `/api/models` e `/v1/chat/completions`; o servidor
implementa os tres. Com `--token`, envie `Authorization: Bearer SEU_TOKEN` (o
cliente aceita `token = "..."` em `configure`).

### 3. Roblox / executor

O mesmo cliente funciona dentro de um executor com `HttpService` (ou o global
`request`/`http_request`):

```lua
local Gateway = require(path.to.gateway_client)

Gateway.configure({
    baseUrl = "http://127.0.0.1:8765",
    model = "llama3.2:1b",
    -- token = "MEU_TOKEN", -- so se o servidor foi iniciado com --token
})

local reply, err = Gateway.generate("make the sky purple and create a sign")
print(reply or err)
```

Para chat com historico:

```lua
local reply, err = Gateway.chat({
    { role = "system", content = "Voce e o GhostCode." },
    { role = "user", content = "faz um sign" },
}, { model = "llama3.2:1b" })
```

Limite importante: o `HttpService` do Roblox so libera `http://` para
localhost/`127.0.0.1`/`::1`. Mantenha o servidor na maquina do cliente, ou use um
reverse proxy HTTPS para acesso na LAN (e um token). O cliente tambem rejeita
`http://` nao-local por design.

---

## API do servidor

Padrao: `http://127.0.0.1:8765`. Com `--token`, todas as rotas exigem
`Authorization: Bearer TOKEN` ou `X-GhostCode-Token: TOKEN`.

| Metodo / rota | Uso |
|---|---|
| `GET /api/health` | Status: modelo, Ollama, intencao, chunks de RAG |
| `GET /api/models`, `GET /v1/models` | Lista de modelos (formato nativo e OpenAI) |
| `POST /api/chat` | `{"message": "..."}` ou `{"messages": [...]}` -> `{"reply": ...}` |
| `POST /v1/chat/completions` | OpenAI-compatible, streaming nao suportado (resposta unica) |
| `POST /api/intent` | `{"text": "..."}` -> intencao, confianca e fonte |
| `GET /api/rag?q=...&k=3` | Recupera chunks sem chamar o modelo |
| `GET /` | Pagina de status |

Exemplo OpenAI-compatible:

```bash
curl http://127.0.0.1:8765/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "llama3.2:1b",
    "messages": [{"role": "user", "content": "faz um script que cria um sign"}]
  }'
```

Resposta (resumida):

```json
{
  "choices": [{
    "message": {"role": "assistant", "content": "..."},
    "finish_reason": "stop"
  }]
}
```

Exemplo nativo:

```bash
curl -X POST http://127.0.0.1:8765/api/chat \
  -H "Content-Type: application/json" \
  -d '{"messages": [{"role": "user", "content": "faz um sign"}]}'
```

O endpoint `/v1/chat/completions` aceita `temperature` e `max_tokens`; nao faz
streaming (o cliente Luau usado aqui tambem pede `stream: false`).

---

## Testes

Do interior de `python/`:

```bash
python -m unittest discover -v
```

Os testes usam um Ollama falso em thread local, nao precisam de Ollama, modelo ou
internet. Cobrem cliente HTTP, contrato de features, carregamento estrito do MLP,
fallback, RAG (incluindo reconstrucao do indice), assistente, endpoints HTTP e CLI.

---

## Estrutura

```
python/
  run_ai.py                     launcher (raiz -> pacote)
  ghostcode_ai/
    __init__.py
    client.py                   OllamaClient (urllib)
    intent.py                   features, loader estrito do MLP, fallback por keywords
    rag.py                      chunks Markdown, BM25, indice JSON
    assistant.py                orquestracao + prompt com contexto
    server.py                   HTTP para Luau (stdlib http.server)
    cli.py                      linha de comando
    paths.py                    caminhos padrao
  tests/                        testes stdlib (unittest)
  rag/index/index.json          indice gerado (regeneravel)
```

O corpus vive em `skills/` (raiz) e o MLP em `parameter/` (raiz), como ja existia
no repositorio.

---

## Troubleshooting

**`Cannot reach Ollama` / `Ollama unreachable`**
Confirme `ollama serve` e a URL (`--ollama-url`). Teste com
`python python/run_ai.py --models`.

**Model not found**
`ollama pull llama3.2:1b` (ou o modelo que passou em `--model`).

**Port in use**
`--port 8766` (servidor) ou `--port 8001` (se voce tambem usou o gateway antigo).

**Indice antigo**
Rode `python python/run_ai.py --build-index` apos editar `skills/` ou o `README.md`.

**`source=fallback` no `--intent`**
Esperado com o snapshot atual de `parameter/` (shapes inconsistentes). Veja a secao
"Classificador de intencoes"; o roteamento por keywords continua funcionando.

**Windows**
Se `python` nao existir, use `py -3`. O script escreve UTF-8; consoles muito antigos
podem precisar `chcp 65001`. Nada precisa ser instalado via pip.

**Firewall / LAN**
O padrao e `127.0.0.1`. Para `--host 0.0.0.0`, defina `--token`, libere a porta
apenas na rede confiavel e nao exponha na internet. O Roblox so permite HTTP local
sem reverse proxy HTTPS.

---

## Relacao com o gateway antigo

`ghostcode_local.py` continua presente: ele tem a pagina web, config e proxy
`Ollama` (e o provedor `ollama_local` usados pelo GhostCode). O `python/` e a
"brain" local — geracao, intencao e RAG — e expoe um endpoint
OpenAI-compatible para o Luau. Os dois podem apontar para o mesmo Ollama; escolha
um ou use o gateway antigo quando quiser a interface web.

Seguranca: o servidor nao envia prompt para nuvem; ele fala com Ollama em
`127.0.0.1`. O conteudo recuperado de `skills/` entra no prompt como nota de
projeto. Nao cole segredos no texto que voce manda ao agente.

## Licenca

MIT, igual ao repositorio. Veja `../LICENSE`.