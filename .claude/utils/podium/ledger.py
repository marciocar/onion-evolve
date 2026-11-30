"""Livro de decisões (RFC-0006 D20, F12.1): o que o dia ensina à Mestra, gravado pelo Pódio, não pela memória dela.

Eventos (um por linha em ledger.jsonl):
- escalation: ela levou uma decisão ao maestro (opções, a recomendação dela, o porquê, o tipo de espera);
- decision: o maestro decidiu uma escalada (o que escolheu, se bateu com a recomendação, quanto tempo levou);
- correction: o maestro falou direto com a Mestra (ordem, correção, regra nova): a fonte principal de lições;
- routine: ela resolveu sozinha (o que mandou, quanto tempo a sessão esperava);
- refused: o servidor recusou algo dela (regra, insistência, pausa);
- esteira: lote proposto, mergeado, parado, concluído.
`summary` resume um dia para o fechamento e para o painel "como ela vem indo" (F12.5).
"""
from __future__ import annotations

import json
import os
import re
import time
from pathlib import Path

NAME = "ledger.jsonl"
PLAIN_GO = re.compile(r"^\s*(\[mestra\]\s*)?(pode seguir|sim|ok|segue|pode|manda ver|vai)\b[\s.!]*$", re.I)


def day_bounds(day: str | None = None) -> tuple[float, float]:
    lt = time.localtime() if not day else time.strptime(day, "%Y-%m-%d")
    start = time.mktime((lt.tm_year, lt.tm_mon, lt.tm_mday, 0, 0, 0, 0, 0, -1))
    return start, start + 86400


def match_option(options: list[str], text: str) -> int | None:
    """Qual opção da escalada o texto escolhido corresponde (igual ou começando por ela)."""
    t = (text or "").strip().lower()
    if not t:
        return None
    for i, o in enumerate(options or []):
        o = o.strip().lower()
        if t == o or t.startswith(o) or o.startswith(t):
            return i
    return None


class Ledger:
    def __init__(self, state_dir: Path):
        self.path = Path(state_dir) / NAME

    def add(self, kind: str, now: float | None = None, **data) -> dict:
        row = {"ts": now or time.time(), "kind": kind, **data}
        fd = os.open(self.path, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
        with os.fdopen(fd, "a") as f:
            f.write(json.dumps(row, ensure_ascii=False) + "\n")
        return row

    def read(self, start: float = 0, end: float = float("inf")) -> list[dict]:
        try:
            lines = self.path.read_text().splitlines()
        except OSError:
            return []
        out = []
        for ln in lines:
            try:
                r = json.loads(ln)
            except ValueError:
                continue
            if start <= r.get("ts", 0) < end:
                out.append(r)
        return out

    def summary(self, day: str | None = None, days: int = 1) -> dict:
        """Resumo de um dia (padrão hoje) ou dos últimos `days` dias até ele, inclusive."""
        start, end = day_bounds(day)
        start -= (max(days, 1) - 1) * 86400
        rows = self.read(start, end)
        dec = [r for r in rows if r["kind"] == "decision"]
        judged = [r for r in dec if r.get("agreed") is not None]
        agreed = [r for r in judged if r["agreed"]]
        by_kind: dict[str, list[int]] = {}
        for r in judged:
            k = r.get("wait_kind") or "outro"
            by_kind.setdefault(k, [0, 0])
            by_kind[k][1] += 1
            by_kind[k][0] += 1 if r["agreed"] else 0
        missed = [r for r in dec if PLAIN_GO.match(r.get("chosen_text") or "")]
        routine = [r for r in rows if r["kind"] == "routine"]
        resp = sorted(r["response_s"] for r in dec if isinstance(r.get("response_s"), (int, float)))
        median_resp = resp[len(resp) // 2] if resp else None
        est_saved = (median_resp or 0) * len(routine)
        return {
            "day": time.strftime("%Y-%m-%d", time.localtime(end - 1)), "days": max(days, 1),
            "escalations": sum(1 for r in rows if r["kind"] == "escalation"),
            "decisions": len(dec),
            "agreement": {"agreed": len(agreed), "judged": len(judged),
                          "by_kind": {k: {"agreed": a, "judged": n} for k, (a, n) in by_kind.items()}},
            "missed_routine": [{"sid": r.get("sid"), "title": r.get("title"), "chosen": r.get("chosen_text")} for r in missed],
            "routine": len(routine),
            "median_response_s": median_resp,
            "saved_estimate_s": est_saved if median_resp else None,
            "saved_basis": (f"{len(routine)} destravadas sozinha × {round(median_resp / 60, 1)} min (sua mediana de resposta "
                            f"às escaladas no dia)") if median_resp else "sem escaladas decididas no dia para medir",
            "corrections": [{"ts": r["ts"], "text": r.get("text")} for r in rows if r["kind"] == "correction"],
            "refused": sum(1 for r in rows if r["kind"] == "refused"),
            "blocked": sum(1 for r in rows if r["kind"] == "refused" and "Parei de falar" in (r.get("reason") or "")),
            "esteira": {"merged": sum(1 for r in rows if r["kind"] == "esteira" and "mergeado" in (r.get("event") or "")),
                        "halted": sum(1 for r in rows if r["kind"] == "esteira" and "parou" in (r.get("event") or ""))},
        }
