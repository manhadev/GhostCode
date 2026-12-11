#!/usr/bin/env python3
"""Model tiers, cheap-model routing, prompt compression and cost estimates."""

from __future__ import annotations

import json
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Iterable, Sequence

from .paths import REPO_ROOT


@dataclass(frozen=True)
class ModelSpec:
    id: str
    provider: str
    local: bool = False
    context_tokens: int = 8192
    cost_in_per_1k: float = 0.0
    cost_out_per_1k: float = 0.0
    speed: str = "medium"
    quality: str = "medium"

    def to_dict(self) -> dict[str, Any]:
        return {
            "id": self.id,
            "provider": self.provider,
            "local": self.local,
            "context_tokens": self.context_tokens,
            "cost_in_per_1k": self.cost_in_per_1k,
            "cost_out_per_1k": self.cost_out_per_1k,
            "speed": self.speed,
            "quality": self.quality,
        }


@dataclass
class ModelCatalog:
    tiers: dict[str, list[ModelSpec]]
    compression: dict[str, Any]
    routing: dict[str, Any]
    default_tier: str = "balanced"

    def all_models(self) -> list[ModelSpec]:
        return [model for models in self.tiers.values() for model in models]

    def get(self, model_id: str) -> ModelSpec | None:
        for models in self.tiers.values():
            for model in models:
                if model.id == model_id:
                    return model
        return None

    def tier_models(self, tier: str) -> list[ModelSpec]:
        return list(self.tiers.get(tier, []))

    def to_dict(self) -> dict[str, Any]:
        return {
            "default_tier": self.default_tier,
            "tiers": {
                tier: [model.to_dict() for model in models]
                for tier, models in self.tiers.items()
            },
            "compression": self.compression,
            "routing": self.routing,
        }


def _load_json(path: Path) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    return data if isinstance(data, dict) else {}


def load_catalog(path: str | Path | None = None) -> ModelCatalog:
    catalog_path = Path(path).resolve() if path else REPO_ROOT / "config" / "models.json"
    raw = _load_json(catalog_path)
    tiers: dict[str, list[ModelSpec]] = {}
    for tier, spec in raw.get("tiers", {}).items():
        if not isinstance(spec, dict):
            continue
        models: list[ModelSpec] = []
        for item in spec.get("models", []):
            if not isinstance(item, dict):
                continue
            models.append(
                ModelSpec(
                    id=str(item.get("id") or ""),
                    provider=str(item.get("provider") or "openai"),
                    local=bool(item.get("local", False)),
                    context_tokens=int(item.get("context_tokens") or 8192),
                    cost_in_per_1k=float(item.get("cost_in_per_1k") or 0),
                    cost_out_per_1k=float(item.get("cost_out_per_1k") or 0),
                    speed=str(item.get("speed") or "medium"),
                    quality=str(item.get("quality") or "medium"),
                )
            )
        if models:
            tiers[str(tier)] = models
    return ModelCatalog(
        tiers=tiers,
        compression=raw.get("compression") if isinstance(raw.get("compression"), dict) else {},
        routing=raw.get("routing") if isinstance(raw.get("routing"), dict) else {},
        default_tier=str(raw.get("default_tier") or "balanced"),
    )


def estimate_tokens(text: str) -> int:
    """Cheap token estimate: characters/4 plus one token per newline."""
    if not text:
        return 0
    return max(1, len(text) // 4 + text.count("\n"))


def compress_prompt(
    text: str,
    max_chars: int = 12000,
    head_chars: int = 2500,
    tail_chars: int = 2500,
    marker: str = "... [middle trimmed to fit the model budget] ...",
) -> str:
    if len(text) <= max_chars:
        return text
    head = text[:max(0, head_chars)]
    tail = text[-max(0, tail_chars) :] if tail_chars else ""
    budget = max_chars - len(marker) - (len(tail) if tail else 0)
    if budget <= 0:
        return text[:max_chars]
    if len(head) > budget:
        head = head[:budget]
    return head + marker + tail


def cost_for(model: ModelSpec, input_tokens: int, output_tokens: int) -> float:
    return (input_tokens / 1000.0) * model.cost_in_per_1k + (output_tokens / 1000.0) * model.cost_out_per_1k


def fallback_chain(preferred: str | None, catalog: ModelCatalog, limit: int = 3) -> list[str]:
    if not preferred:
        return []
    chain = [preferred]
    for tier in ("balanced", "cheap", "power"):
        for model in catalog.tier_models(tier):
            if model.id not in chain:
                chain.append(model.id)
            if len(chain) >= limit:
                return chain
    return chain[:limit]


def choose_model(
    goal: str,
    preferred: str | None = None,
    tier: str | None = None,
    catalog: ModelCatalog | None = None,
) -> str:
    catalog = catalog or load_catalog()
    if preferred:
        return preferred
    if tier:
        models = catalog.tier_models(tier)
        if models:
            return models[0].id
    text = goal or ""
    cheap_max = int(catalog.routing.get("cheap_max_chars", 1200))
    power_min = int(catalog.routing.get("power_min_chars", 6000))
    prefer_local = bool(catalog.routing.get("prefer_local_first", True))

    if len(text) >= power_min:
        candidates = catalog.tier_models("power") or catalog.all_models()
    elif len(text) <= cheap_max:
        candidates = catalog.tier_models("cheap") or catalog.all_models()
    else:
        candidates = catalog.tier_models("balanced") or catalog.all_models()

    if not candidates:
        return preferred or "llama3.2:1b"

    def score(model: ModelSpec) -> tuple[float, float, float, float]:
        local_bonus = 1.0 if model.local and prefer_local else 0.0
        quality_bonus = {"low": 0.0, "medium": 1.0, "high": 2.0, "very-high": 3.0}.get(model.quality, 1.0)
        cost_bonus = -min(model.cost_in_per_1k + model.cost_out_per_1k, 1.0)
        speed_bonus = {"fast": 1.0, "medium": 0.5, "slow": 0.0}.get(model.speed, 0.5)
        return (local_bonus + quality_bonus + speed_bonus, cost_bonus, model.context_tokens, -model.context_tokens)

    return max(candidates, key=score).id


def budget_report(
    model: ModelSpec,
    input_tokens: int,
    output_tokens: int,
) -> dict[str, Any]:
    return {
        "model": model.id,
        "input_tokens": input_tokens,
        "output_tokens": output_tokens,
        "estimated_cost_usd": round(cost_for(model, input_tokens, output_tokens), 8),
        "context_tokens": model.context_tokens,
        "fits_context": input_tokens + output_tokens <= model.context_tokens,
    }