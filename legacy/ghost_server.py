import json
import os
import time
from collections import defaultdict, deque

from aiohttp import web

DATA_FILE = os.environ.get("GHOST_DATA", "ghost_shared.json")
TOKEN = os.environ.get("GHOST_TOKEN", "GhostCodeTokenx")
MIN_VOTES = int(os.environ.get("GHOST_MIN_VOTES", "1"))
PORT = int(os.environ.get("PORT", "8080"))
MIN_LEN, MAX_LEN = 8, 240
MAX_PER_MIN = 30
PULL_LIMIT = 20

state = {"items": {}, "seq": 0}
hits = defaultdict(deque)


def load():
    global state
    if os.path.exists(DATA_FILE):
        with open(DATA_FILE, "r", encoding="utf-8") as f:
            state = json.load(f)


def save():
    tmp = DATA_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(state, f, ensure_ascii=False)
    os.replace(tmp, DATA_FILE)


def norm(text):
    return " ".join(text.lower().split())


def authorized(request):
    return not TOKEN or request.headers.get("X-Ghost-Token") == TOKEN


def limited(key):
    now = time.time()
    q = hits[key]
    while q and now - q[0] > 60:
        q.popleft()
    if len(q) >= MAX_PER_MIN:
        return True
    q.append(now)
    return False


async def health(request):
    visible = sum(1 for v in state["items"].values() if v["seq"] is not None)
    return web.json_response({"ok": True, "items": len(state["items"]), "visible": visible})


async def push(request):
    if not authorized(request):
        return web.json_response({"error": "unauthorized"}, status=401)
    try:
        data = await request.json()
    except Exception:
        return web.json_response({"error": "json inválido"}, status=400)
    text = str(data.get("text", "")).strip()
    client = str(data.get("client", ""))[:64] or "anon"
    if limited((request.remote or "?") + client):
        return web.json_response({"error": "muitas requisições"}, status=429)
    if not (MIN_LEN <= len(text) <= MAX_LEN):
        return web.json_response({"error": "tamanho inválido"}, status=400)
    key = norm(text)
    item = state["items"].setdefault(key, {"text": text, "votes": [], "seq": None})
    if client not in item["votes"]:
        item["votes"].append(client)
    if item["seq"] is None and len(item["votes"]) >= MIN_VOTES:
        state["seq"] += 1
        item["seq"] = state["seq"]
    save()
    return web.json_response({"ok": True, "votes": len(item["votes"]), "visible": item["seq"] is not None})


async def pull(request):
    if not authorized(request):
        return web.json_response({"error": "unauthorized"}, status=401)
    try:
        since = int(request.query.get("since", "0"))
    except ValueError:
        since = 0
    if since > state["seq"]:
        since = 0
    items = sorted(
        (v for v in state["items"].values() if v["seq"] is not None and v["seq"] > since),
        key=lambda v: v["seq"],
    )[:PULL_LIMIT]
    cursor = items[-1]["seq"] if items else since
    return web.json_response({"items": [{"text": v["text"]} for v in items], "cursor": cursor})


def main():
    load()
    app = web.Application()
    app.add_routes([web.get("/", health), web.post("/push", push), web.get("/pull", pull)])
    web.run_app(app, host="0.0.0.0", port=PORT)


if __name__ == "__main__":
    main()
