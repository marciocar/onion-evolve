"""Spool: o canal dos hooks para o servidor, um registro JSON por linha.

Escrita com flock + O_APPEND (vários hooks podem escrever ao mesmo tempo, e uma linha pode passar
de PIPE_BUF). Leitura a partir de um offset, devolvendo só linhas completas: uma linha parcial no
fim fica para a próxima leitura.
"""
from __future__ import annotations

import fcntl
import json
import os
from pathlib import Path

SPOOL_NAME = "spool.jsonl"


def spool_path(state_dir: Path) -> Path:
    return Path(state_dir) / SPOOL_NAME


def append(state_dir: Path, record: dict) -> None:
    line = (json.dumps(record, ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8")
    fd = os.open(spool_path(state_dir), os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        try:
            view = memoryview(line)
            while view:
                n = os.write(fd, view)
                view = view[n:]
        finally:
            fcntl.flock(fd, fcntl.LOCK_UN)
    finally:
        os.close(fd)


def read_from(state_dir: Path, offset: int) -> tuple[list[dict], int, int]:
    """Lê registros a partir de `offset`.

    Devolve (registros, novo_offset, linhas_invalidas). Se o arquivo encolheu (rotação ou
    truncamento), recomeça do zero.
    """
    path = spool_path(state_dir)
    try:
        size = path.stat().st_size
    except FileNotFoundError:
        return [], 0, 0
    if offset > size:
        offset = 0
    with open(path, "rb") as f:
        f.seek(offset)
        data = f.read()
    end = data.rfind(b"\n")
    if end < 0:
        return [], offset, 0
    complete = data[: end + 1]
    records: list[dict] = []
    bad = 0
    for raw in complete.split(b"\n"):
        if not raw.strip():
            continue
        try:
            obj = json.loads(raw)
        except ValueError:
            bad += 1
            continue
        if isinstance(obj, dict):
            records.append(obj)
        else:
            bad += 1
    return records, offset + len(complete), bad
