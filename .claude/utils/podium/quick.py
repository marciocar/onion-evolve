"""Respostas rápidas do maestro (botões acima da caixa), guardadas no estado do repo."""
from __future__ import annotations

import json
import os
from pathlib import Path

NAME = "quick.json"
MAX_ITEMS = 12
MAX_LEN = 200
DEFAULT = ["pode seguir", "/engineer:work", "faz o commit", "explica melhor o que você propõe"]


def load(state_dir: Path) -> list[str]:
    try:
        data = json.loads((Path(state_dir) / NAME).read_text())
        items = data.get("items") if isinstance(data, dict) else None
    except (OSError, ValueError):
        items = None
    return list(items) if isinstance(items, list) and all(isinstance(x, str) for x in items) else list(DEFAULT)


def validate(items) -> list[str]:
    if not isinstance(items, list):
        raise ValueError("a lista de respostas rápidas é inválida")
    out = []
    for x in items:
        if not isinstance(x, str):
            raise ValueError("cada resposta rápida é um texto")
        x = " ".join(x.split())
        if x and x not in out:
            out.append(x[:MAX_LEN])
    if len(out) > MAX_ITEMS:
        raise ValueError(f"no máximo {MAX_ITEMS} respostas rápidas")
    return out


def save(state_dir: Path, items) -> list[str]:
    items = validate(items)
    path = Path(state_dir) / NAME
    tmp = path.with_suffix(".tmp")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump({"items": items}, f, ensure_ascii=False)
    os.replace(tmp, path)
    return items
