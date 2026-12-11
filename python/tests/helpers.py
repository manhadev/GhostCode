#!/usr/bin/env python3
"""Shared helpers for the test suite (stdlib only)."""

from __future__ import annotations

import json
import random
import threading
from array import array
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


class FakeOllama:
    """Tiny Ollama-shaped server for tests."""

    def __init__(self) -> None:
        self.requests: list[dict] = []
        self.reply = "Fake reply"
        self.models = ["fake:latest"]
        self.fail_status = 0
        outer = self

        class Handler(BaseHTTPRequestHandler):
            def log_message(self, *args: object) -> None:
                pass

            def _send(self, payload: dict, status: int = 200) -> None:
                body = json.dumps(payload).encode("utf-8")
                self.send_response(status)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def do_GET(self) -> None:
                if self.path == "/api/tags":
                    self._send({"models": [{"name": model} for model in outer.models]})
                else:
                    self._send({"error": "not found"}, 404)

            def do_POST(self) -> None:
                length = int(self.headers.get("Content-Length") or 0)
                payload = json.loads(self.rfile.read(length) or b"{}")
                outer.requests.append(payload)
                if outer.fail_status:
                    self._send({"error": "boom"}, outer.fail_status)
                    return
                if self.path == "/api/chat":
                    self._send({
                        "message": {"role": "assistant", "content": outer.reply},
                        "model": payload.get("model"),
                    })
                elif self.path == "/api/generate":
                    self._send({"response": outer.reply, "model": payload.get("model")})
                else:
                    self._send({"error": "not found"}, 404)

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.url = f"http://127.0.0.1:{self.server.server_address[1]}"
        self._thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self._thread.start()

    def close(self) -> None:
        self.server.shutdown()
        self.server.server_close()


def make_project(root: Path) -> Path:
    """Create a tiny project with skills/ and README.md for RAG tests."""
    root = Path(root)
    (root / "skills").mkdir(parents=True, exist_ok=True)
    (root / "skills" / "a.md").write_text(
        "# Project A\n\n"
        "## UIGridLayout\n\n"
        "Use UIGridLayout to arrange cells in a grid. Set CellSize and CellPadding to control spacing.\n\n"
        "## RemoteEvent\n\n"
        "A RemoteEvent connects client and server. Validate every argument on the server.\n",
        encoding="utf-8",
    )
    (root / "README.md").write_text(
        "# Project notes\n\n"
        "DataStore values must be scoped per player and validated before use.\n",
        encoding="utf-8",
    )
    return root


def write_synthetic_parameter(root: Path, *, class0_boost: bool = False) -> Path:
    """Write a small, valid 256-16-16-8 MLP for loader/forward tests."""
    root = Path(root)
    root.mkdir(parents=True, exist_ok=True)
    dims = [(256, 16), (16, 16), (16, 8)]
    rng = random.Random(1234)
    layers = []

    for index, (in_features, out_features) in enumerate(dims, start=1):
        weights = array("f")
        for _ in range(in_features * out_features):
            weights.append(rng.uniform(-0.5, 0.5))

        if index == 3 and class0_boost:
            # Class 0 logit = 100 * hidden[0], every other class is ~0.
            for out_index in range(out_features):
                base = out_index * in_features
                for in_index in range(in_features):
                    weights[base + in_index] = 100.0 if (out_index == 0 and in_index == 0) else 0.0

        (root / f"layer_{index}_weights.bin").write_bytes(weights.tobytes())

        if index == 2:
            biases = [1.0] + [0.01] * (out_features - 1)
        else:
            biases = [0.01 * index] * out_features
        (root / f"layer_{index}_biases.json").write_text(json.dumps(biases), encoding="utf-8")

        layers.append({
            "name": f"layer_{index}",
            "in_features": in_features,
            "out_features": out_features,
            "weight_shape": [out_features, in_features],
            "bias_shape": [out_features],
            "files": {
                "weights_bin": f"layer_{index}_weights.bin",
                "biases_bin": f"layer_{index}_biases.bin",
                "biases_json": f"layer_{index}_biases.json",
            },
        })

    (root / "metadata.json").write_text(json.dumps({"layers": layers}), encoding="utf-8")
    (root / "vocab (1).json").write_text(
        json.dumps([f"word{i}" for i in range(200)]),
        encoding="utf-8",
    )
    return root