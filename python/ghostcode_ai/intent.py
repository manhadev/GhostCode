#!/usr/bin/env python3
"""Small local AI helper for GhostCode.

Runs an Ollama model locally, routes the request with a tiny intent classifier
and retrieves project notes from ``skills/`` before answering.

The package is standard-library only (Python 3.10+). There is nothing to pip
install and nothing leaves the machine.
"""

from __future__ import annotations

import json
import math
import re
import sys
from array import array
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Iterable, Sequence

INTENTS: tuple[str, ...] = (
    "gerar_codigo",
    "explicar_codigo",
    "corrigir_erro",
    "otimizar",
    "conceitos",
    "exemplo",
    "conversa",
    "ensinar",
)

_ACCENTS = str.maketrans(
    "áàâãäéèêëíìîïóòôõöúùûüçñ",
    "aaaaaeeeeiiiiooooouuuucn",
)

FEATURE_DIM = 256
BOW_SIZE = 180
_MODULUS = 2147483647


def normalize(text: str) -> str:
    """Lowercase and strip accents, matching the model's preprocessing."""
    return text.lower().translate(_ACCENTS)


def tokenize(text: str) -> list[str]:
    return re.findall(r"\w+", normalize(text))


def extract_features(
    text: str,
    vocabulary: Sequence[str],
    dim: int = FEATURE_DIM,
    bow: int = BOW_SIZE,
) -> list[float]:
    """Bag-of-words prefix + residual hashing, L2-normalized.

    This is the feature contract used by the bundled MLP. The first ``bow``
    vocabulary entries are a bag-of-words; everything else is hashed into the
    remaining dimensions. Keep this in sync with the Lua loader.
    """
    features = [0.0] * dim
    table = {word: index + 1 for index, word in enumerate(vocabulary[:bow])}

    for token in tokenize(text):
        index = table.get(token)
        if index is not None and index <= bow:
            features[index - 1] += 1.0

        hash_value = 0
        for byte in token.encode("utf-8"):
            hash_value = (hash_value * 31 + byte) % _MODULUS
        features[bow + hash_value % (dim - bow)] += 1.0

        hash_value = (hash_value * 1664525 + 1013904223) % _MODULUS
        features[bow + hash_value % (dim - bow)] += 0.5

    length = math.sqrt(sum(value * value for value in features)) + 1e-8
    return [value / length for value in features]


_FALLBACK_RULES: tuple[tuple[str, tuple[str, ...]], ...] = (
    (
        "corrigir_erro",
        (
            "erro",
            "bug",
            "deu erro",
            "nao funciona",
            "nil index",
            "is not a",
            "exception",
            "stack trace",
            "crash",
            "quebrou",
            "nada acontece",
        ),
    ),
    (
        "otimizar",
        (
            "otimiza",
            "otimizar",
            "otimizacao",
            "mais rapido",
            "lag",
            "performance",
            "melhora",
            "melhore",
            "lighter",
            "optimize",
            "optimization",
            "eficiencia",
        ),
    ),
    (
        "exemplo",
        (
            "exemplo",
            "me da",
            "show me",
            "for example",
            "por exemplo",
            "me fala um exemplo",
        ),
    ),
    (
        "ensinar",
        (
            "lembra",
            "aprende",
            "memorize",
            "memorise",
            "pode saber que",
            "esse jogo",
            "naquele jogo",
            "anota pra mim",
        ),
    ),
    (
        "conversa",
        (
            "oi",
            "ola",
            "e ai",
            "bom dia",
            "boa tarde",
            "boa noite",
            "obrigado",
            "obrigada",
            "valeu",
            "tchau",
            "como vai",
            "beleza",
            "como estas",
        ),
    ),
    (
        "explicar_codigo",
        (
            "o que",
            "explica",
            "explicar",
            "explico",
            "what does",
            "what is",
            "meaning",
            "como funciona",
            "para que serve",
        ),
    ),
    (
        "gerar_codigo",
        (
            "faz",
            "cria",
            "gera",
            "gerar",
            "codigo",
            "script",
            "function",
            "implemente",
            "implementar",
            "make a",
            "create a",
            "write a",
            "build a",
            "programa",
            "sistema",
            "menu",
            "inventario",
            "combate",
            "quest",
            "interface",
            "painel",
        ),
    ),
    (
        "conceitos",
        (
            "conceito",
            "luau",
            "roblox",
            "remoteevent",
            "remotefunction",
            "module script",
            "class",
            "tutorial",
            "aprender",
            "o que e um",
        ),
    ),
)

_TECHNICAL_TERMS = (
    "remoteevent",
    "remotefunction",
    "module script",
    "luau",
    "roblox",
    "uigridlayout",
    "uservice",
    "raycast",
    "task.spawn",
    "pcall",
)


def fallback_predict(text: str) -> tuple[str, float, str]:
    """Keyword router used when the MLP is unavailable or unsure."""
    normalized = normalize(text)
    scores = {intent: 0 for intent in INTENTS}

    for intent, keywords in _FALLBACK_RULES:
        for keyword in keywords:
            if keyword in normalized:
                # Phrases are more specific than single words.
                scores[intent] += 2 if " " in keyword else 1

    if any(term in normalized for term in _TECHNICAL_TERMS):
        scores["conceitos"] += 2

    best = max(INTENTS, key=lambda name: (scores[name], -INTENTS.index(name)))
    if scores[best] == 0:
        return "conversa", 0.0, "fallback"
    return best, 0.0, "fallback"


@dataclass
class Layer:
    name: str
    in_features: int
    out_features: int
    # Flat, row-major, PyTorch Linear layout: weights[out * in + in].
    weights: array
    bias: array


@dataclass
class ModelStatus:
    ready: bool
    problems: list[str] = field(default_factory=list)
    layers: int = 0
    parameters: int = 0
    input_dim: int | None = None
    output_dim: int | None = None
    source: str = "unavailable"

    def as_dict(self) -> dict[str, Any]:
        return {
            "ready": self.ready,
            "source": self.source,
            "layers": self.layers,
            "parameters": self.parameters,
            "input_dim": self.input_dim,
            "output_dim": self.output_dim,
            "problems": self.problems,
        }


def _read_float32(path: Path, expected: int) -> array | None:
    try:
        raw = path.read_bytes()
    except OSError:
        return None
    if len(raw) != expected * 4:
        return None
    values = array("f")
    values.frombytes(raw)
    if values.itemsize != 4:
        return None
    if sys.byteorder != "little":
        values.byteswap()
    return values


def _read_biases(
    bin_path: Path,
    json_path: Path,
    out_features: int,
) -> tuple[array | None, str | None]:
    values = _read_float32(bin_path, out_features)
    if values is not None:
        return values, bin_path.name

    if json_path.exists():
        try:
            data = json.loads(json_path.read_text(encoding="utf-8"))
        except Exception:
            data = None
        if (
            isinstance(data, list)
            and len(data) == out_features
            and all(isinstance(value, (int, float)) and not isinstance(value, bool) for value in data)
        ):
            return array("f", (float(value) for value in data)), json_path.name

    return None, None


def _default_spec() -> list[dict[str, Any]]:
    """The layout documented in parameter/README.md, for folders without metadata."""
    def layer(name: str, in_features: int, out_features: int, index: int) -> dict[str, Any]:
        return {
            "name": name,
            "in_features": in_features,
            "out_features": out_features,
            "weight_shape": [out_features, in_features],
            "bias_shape": [out_features],
            "files": {
                "weights_bin": f"layer_{index}_weightsHERE.bin",
                "biases_bin": f"layer_{index}_biases.bin",
                "biases_json": f"layer_{index}_biases.json",
            },
        }

    return [
        layer("layer_1", 256, 512, 1),
        layer("layer_2", 512, 384, 2),
        layer("layer_3", 384, 8, 3),
    ]


class IntentModel:
    """Strict loader and forward pass for the bundled intent MLP."""

    def __init__(
        self,
        layers: list[Layer],
        vocabulary: list[str],
        input_dim: int = FEATURE_DIM,
        bow: int = BOW_SIZE,
    ) -> None:
        self.layers = layers
        self.vocabulary = vocabulary
        self.input_dim = input_dim
        self.bow = bow
        self.output_dim = layers[-1].out_features

    @classmethod
    def load(cls, parameter_dir: Path) -> tuple["IntentModel | None", ModelStatus]:
        parameter_dir = Path(parameter_dir)
        problems: list[str] = []
        spec: list[dict[str, Any]] | None = None
        source = "documented 256-512-384-8 layout"

        metadata_path = parameter_dir / "metadata.json"
        if metadata_path.exists():
            try:
                metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
                candidate = metadata.get("layers")
                if isinstance(candidate, list) and candidate:
                    spec = candidate
                    source = "metadata.json"
                else:
                    problems.append("metadata.json does not contain a non-empty layers list")
            except Exception as exc:
                problems.append(f"metadata.json could not be read: {exc}")

        if spec is None:
            spec = _default_spec()
            problems.append("using the documented 256-512-384-8 layout instead")

        if not spec:
            return None, ModelStatus(False, problems, source=source)

        try:
            first_layer = spec[0]
            raw_input_dim = first_layer.get("in_features")
            if raw_input_dim is None:
                return None, ModelStatus(
                    False,
                    problems + ["layer_1 in_features is missing"],
                    source=source,
                )
            input_dim = int(raw_input_dim)
        except (AttributeError, TypeError, ValueError):
            return None, ModelStatus(
                False,
                problems + ["layer_1 in_features is missing or invalid"],
                source=source,
            )

        if input_dim != FEATURE_DIM:
            problems.append(
                f"model input is {input_dim} but the feature extractor produces {FEATURE_DIM}"
            )

        layers: list[Layer] = []
        parameters = 0

        for index, layer_spec in enumerate(spec, start=1):
            name = str(layer_spec.get("name") or f"layer_{index}")
            try:
                in_features = int(layer_spec["in_features"])
                out_features = int(layer_spec["out_features"])
            except (KeyError, TypeError, ValueError):
                problems.append(f"{name}: in_features/out_features missing or invalid")
                continue

            files = layer_spec.get("files") or {}
            weight_candidates = [
                item for item in (
                    files.get("weights_bin"),
                    f"layer_{index}_weights.bin",
                    f"layer_{index}_weightsHERE.bin",
                )
                if item
            ]
            bias_bin = files.get("biases_bin") or f"layer_{index}_biases.bin"
            bias_json = files.get("biases_json") or f"layer_{index}_biases.json"

            weight_values: array | None = None
            weight_path: Path | None = None
            found_weights: list[str] = []
            for candidate in dict.fromkeys(weight_candidates):
                path = parameter_dir / candidate
                if not path.is_file():
                    continue
                found_weights.append(f"{candidate}={path.stat().st_size}B")
                weight_values = _read_float32(path, in_features * out_features)
                if weight_values is not None:
                    weight_path = path
                    break

            if weight_values is None:
                problems.append(
                    f"{name} weights: expected {in_features * out_features} float32 "
                    f"({in_features * out_features * 4} bytes); found "
                    + (", ".join(found_weights) if found_weights else "no file")
                )
                continue

            bias_values, bias_source = _read_biases(
                parameter_dir / bias_bin,
                parameter_dir / bias_json,
                out_features,
            )
            if bias_values is None:
                problems.append(
                    f"{name} biases: expected {out_features} values in "
                    f"{Path(bias_bin).name} or {Path(bias_json).name}"
                )
                continue

            layers.append(
                Layer(
                    name=name,
                    in_features=in_features,
                    out_features=out_features,
                    weights=weight_values,
                    bias=bias_values,
                )
            )
            parameters += in_features * out_features + out_features

        complete = len(layers) == len(spec)
        output_dim = layers[-1].out_features if complete else None
        if complete and output_dim != 8:
            problems.append(f"expected 8 intent classes, found {output_dim}")

        if problems:
            return None, ModelStatus(
                False,
                problems,
                layers=len(layers),
                parameters=parameters,
                input_dim=input_dim,
                output_dim=output_dim,
                source=source,
            )

        vocab_candidates = [parameter_dir / "vocab (1).json", parameter_dir / "vocab.json"]
        vocabulary: list[str] = []
        vocab_source = "none"
        for candidate in vocab_candidates:
            if not candidate.exists():
                continue
            vocabulary = _load_vocab_prefix(candidate, BOW_SIZE)
            vocab_source = candidate.name
            if vocabulary:
                break

        if not vocabulary:
            problems.append("vocabulary not found or empty (expected vocab (1).json or vocab.json)")
            return None, ModelStatus(
                False,
                problems,
                layers=len(layers),
                parameters=parameters,
                input_dim=input_dim,
                output_dim=output_dim,
                source=source,
            )

        return (
            cls(layers, vocabulary, input_dim, BOW_SIZE),
            ModelStatus(
                True,
                [],
                layers=len(layers),
                parameters=parameters,
                input_dim=input_dim,
                output_dim=output_dim,
                source=f"{source} ({vocab_source})",
            ),
        )

    def forward(self, text: str) -> list[float]:
        """Return the 8 raw logits for ``text``."""
        features = extract_features(text, self.vocabulary, self.input_dim, self.bow)
        activations = features
        for index, layer in enumerate(self.layers):
            activations = _matvec(layer, activations)
            if index < len(self.layers) - 1:
                activations = _relu(activations)
        return activations

    def predict(self, text: str) -> tuple[str | None, float, str]:
        if not self.layers or self.output_dim != 8:
            return None, 0.0, "unavailable"
        logits = self.forward(text)
        best = max(range(len(logits)), key=logits.__getitem__)
        return INTENTS[best], _softmax(logits)[best], "model"


def _matvec(layer: Layer, vector: Sequence[float]) -> list[float]:
    weights = layer.weights
    output: list[float] = []
    for out_index in range(layer.out_features):
        base = out_index * layer.in_features
        total = layer.bias[out_index]
        for in_index in range(layer.in_features):
            total += weights[base + in_index] * vector[in_index]
        output.append(total)
    return output


def _relu(values: Sequence[float]) -> list[float]:
    return [value if value > 0.0 else 0.0 for value in values]


def _softmax(logits: Sequence[float]) -> list[float]:
    maximum = max(logits)
    weights = [math.exp(value - maximum) for value in logits]
    total = sum(weights)
    return [value / total for value in weights]


def _load_vocab_prefix(path: Path, limit: int = BOW_SIZE) -> list[str]:
    """Read only the first N vocabulary entries (the file is 23 MB)."""
    try:
        with path.open("r", encoding="utf-8", errors="replace") as handle:
            text = handle.read(65536)
    except OSError:
        return []

    start = text.find("[")
    if start < 0:
        return []

    decoder = json.JSONDecoder()
    vocabulary: list[str] = []
    position = start + 1
    while len(vocabulary) < limit:
        while position < len(text) and text[position] in " \t\r\n,":
            position += 1
        if position >= len(text) or text[position] == "]":
            break
        try:
            value, end = decoder.raw_decode(text, position)
        except json.JSONDecodeError:
            break
        if isinstance(value, str):
            vocabulary.append(value)
        position = end
    return vocabulary


class IntentRouter:
    """MLP when usable, keyword rules otherwise."""

    def __init__(self, model: IntentModel | None = None, status: ModelStatus | None = None) -> None:
        self.model = model
        self.status_value = status or ModelStatus(
            ready=model is not None,
            source="model" if model is not None else "unavailable",
            layers=len(model.layers) if model is not None else 0,
            parameters=sum(
                layer.in_features * layer.out_features + layer.out_features
                for layer in model.layers
            ) if model is not None else 0,
            input_dim=model.input_dim if model is not None else None,
            output_dim=model.output_dim if model is not None else None,
        )

    @classmethod
    def load(cls, parameter_dir: Path) -> "IntentRouter":
        model, status = IntentModel.load(parameter_dir)
        return cls(model, status)

    def predict(self, text: str) -> tuple[str, float, str]:
        if self.model is not None:
            name, confidence, source = self.model.predict(text)
            if name and confidence >= 0.5:
                return name, confidence, source
        name, confidence, source = fallback_predict(text)
        return name, confidence, source

    def status(self) -> dict[str, Any]:
        if self.model is None:
            return {
                "ready": False,
                "source": "fallback",
                "layers": 0,
                "parameters": 0,
                "input_dim": None,
                "output_dim": None,
                "problems": self.status_value.problems,
            }
        return self.status_value.as_dict()