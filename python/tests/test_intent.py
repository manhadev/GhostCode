#!/usr/bin/env python3
"""Tests for the intent MLP loader, the feature contract and the fallback router."""

from __future__ import annotations

import json
import math
import re
import unittest
from array import array
from pathlib import Path
from tempfile import TemporaryDirectory

from ghostcode_ai.intent import (
    BOW_SIZE,
    FEATURE_DIM,
    IntentModel,
    IntentRouter,
    extract_features,
    fallback_predict,
)
from tests.helpers import write_synthetic_parameter

ACCENTS = str.maketrans(
    "áàâãäéèêëíìîïóòôõöúùûüçñ",
    "aaaaaeeeeiiiiooooouuuucn",
)


def reference_features(text: str, vocabulary: list[str], dim: int = FEATURE_DIM, bow: int = BOW_SIZE) -> list[float]:
    features = [0.0] * dim
    table = {word: index + 1 for index, word in enumerate(vocabulary)}
    for token in re.findall(r"\w+", text.translate(ACCENTS).lower()):
        index = table.get(token)
        if index is not None and index <= bow:
            features[index - 1] += 1.0
        hash_value = 0
        for byte in token.encode("utf-8"):
            hash_value = (hash_value * 31 + byte) % 2147483647
        features[bow + hash_value % (dim - bow)] += 1.0
        hash_value = (hash_value * 1664525 + 1013904223) % 2147483647
        features[bow + hash_value % (dim - bow)] += 0.5
    norm = math.sqrt(sum(value * value for value in features)) + 1e-8
    return [value / norm for value in features]


def reference_logits(root: Path, text: str) -> list[float]:
    metadata = json.loads((root / "metadata.json").read_text(encoding="utf-8"))
    vocabulary = json.loads((root / "vocab (1).json").read_text(encoding="utf-8"))[:BOW_SIZE]
    activations = reference_features(text, vocabulary, FEATURE_DIM, BOW_SIZE)

    for position, layer in enumerate(metadata["layers"]):
        index = int(layer["name"].split("_")[1])
        weights = array("f")
        weights.frombytes((root / f"layer_{index}_weights.bin").read_bytes())
        biases = array("f", json.loads((root / f"layer_{index}_biases.json").read_text(encoding="utf-8")))

        in_features = layer["in_features"]
        out_features = layer["out_features"]
        output: list[float] = []
        for out_index in range(out_features):
            total = biases[out_index]
            base = out_index * in_features
            for in_index in range(in_features):
                total += weights[base + in_index] * activations[in_index]
            output.append(total)
        activations = output
        if position < len(metadata["layers"]) - 1:
            activations = [max(0.0, value) for value in activations]
    return activations


class FeatureTests(unittest.TestCase):
    def test_matches_documented_contract(self) -> None:
        vocabulary = [f"word{index}" for index in range(220)]
        text = "faz word5 script zzz céu"
        self.assertEqual(
            extract_features(text, vocabulary),
            reference_features(text, vocabulary),
        )

    def test_accents_and_hashing_are_stable(self) -> None:
        vocabulary = [f"word{index}" for index in range(200)]
        self.assertEqual(
            extract_features("CÉU", vocabulary),
            extract_features("ceu", vocabulary),
        )


class FallbackTests(unittest.TestCase):
    def test_intents(self) -> None:
        cases = {
            "faz um script que abre uma porta": "gerar_codigo",
            "o que esse loop faz?": "explicar_codigo",
            "deu erro de nil index aqui": "corrigir_erro",
            "isso ta lagando, melhora": "otimizar",
            "me da um exemplo de UIGridLayout": "exemplo",
            "oi, tudo bem?": "conversa",
            "o que e um RemoteEvent?": "conceitos",
            "lembra que moeda e gems": "ensinar",
        }
        for text, expected in cases.items():
            with self.subTest(text=text):
                intent, confidence, source = fallback_predict(text)
                self.assertEqual(intent, expected)
                self.assertEqual(source, "fallback")
                self.assertEqual(confidence, 0.0)

    def test_empty_falls_back_to_conversa(self) -> None:
        self.assertEqual(fallback_predict("!!! ???")[0], "conversa")


class LoaderTests(unittest.TestCase):
    def test_synthetic_model_loads_and_runs(self) -> None:
        with TemporaryDirectory() as tmp:
            root = write_synthetic_parameter(Path(tmp))
            model, status = IntentModel.load(root)
            self.assertTrue(status.ready, status.problems)
            self.assertIsNotNone(model)
            self.assertEqual(status.layers, 3)
            self.assertEqual(status.output_dim, 8)
            self.assertEqual(model.input_dim, FEATURE_DIM)

            logits = model.forward("faz um script com UIGridLayout")
            expected = reference_logits(root, "faz um script com UIGridLayout")
            self.assertEqual(len(logits), len(expected))
            for actual, wanted in zip(logits, expected):
                self.assertAlmostEqual(actual, wanted, places=5)

    def test_synthetic_model_can_be_dominant(self) -> None:
        with TemporaryDirectory() as tmp:
            root = write_synthetic_parameter(Path(tmp), class0_boost=True)
            model, status = IntentModel.load(root)
            self.assertTrue(status.ready, status.problems)
            name, confidence, source = model.predict("qualquer texto")
            self.assertEqual(name, "gerar_codigo")
            self.assertEqual(source, "model")
            self.assertGreater(confidence, 0.9)

    def test_real_parameter_snapshot_fails_closed(self) -> None:
        parameter = Path(__file__).resolve().parents[2] / "parameter"
        model, status = IntentModel.load(parameter)
        self.assertFalse(status.ready)
        self.assertIsNone(model)
        joined = " | ".join(status.problems)
        self.assertIn("512", joined)
        self.assertIn("256", joined)
        self.assertIn("layer_2", joined)
        self.assertIn("layer_3", joined)

        router = IntentRouter(model, status)
        intent, confidence, source = router.predict("faz um script")
        self.assertEqual((intent, source), ("gerar_codigo", "fallback"))
        self.assertEqual(confidence, 0.0)


if __name__ == "__main__":
    unittest.main()