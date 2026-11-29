"""O dia da Mestra (RFC-0006 D18/D21, F12.2 e F12.4): fechamento às 20h e uma Mestra nova de manhã.

- Fechamento: a partir de CLOSE_HOUR, uma vez por dia, o Pódio pede à Mestra (quando ela estiver livre) que leia
  o livro do dia, escreva a nota de passagem e proponha as lições. A nota fica em dia.json.
- Manhã: na primeira abertura do Pódio num dia novo, se a Mestra aberta é de um dia anterior e está livre, o Pódio
  a encerra e abre uma nova, que começa pela nota de passagem e dá o bom dia ao maestro.
"""
from __future__ import annotations

import json
import os
import time
from pathlib import Path

NAME = "dia.json"
CLOSE_HOUR = 20

CLOSING = ("[Pódio] Fechamento do dia ({hora}). 1) Rode `{ctl} livro` e `{ctl} log`. 2) Escreva a nota de passagem para "
           "a Mestra de amanhã com `{ctl} passagem -` (texto pela entrada): o que ficou pendente, com quem e por quê; o que "
           "está em voo (esteira, sessões trabalhando); decisões do dia que ela precisa saber. 3) Proponha até 5 lições com "
           "`{ctl} licao \"regra\" --evidencia \"de onde veio\"` (use --geral se valer além deste repositório). Só regras "
           "acionáveis que o livro sustenta: uma correção do maestro, uma escolha dele diferente da sua recomendação, uma "
           "rotina que você perdeu. Não repita o que já está no `{ctl} caderno`. Termine dizendo ao maestro, em poucas "
           "linhas, o que propôs.")
MORNING = ("[Pódio] Bom dia. Você é a Mestra de hoje ({hoje}). {passagem} Rode o status e dê ao maestro o bom dia: o que "
           "aconteceu desde ontem, o que está em voo e o que precisa dele hoje, em poucas linhas.")


def today(now: float | None = None) -> str:
    return time.strftime("%Y-%m-%d", time.localtime(now or time.time()))


class Dia:
    def __init__(self, state_dir: Path):
        self.path = Path(state_dir) / NAME
        try:
            d = json.loads(self.path.read_text())
            self.data = d if isinstance(d, dict) else {}
        except (OSError, ValueError):
            self.data = {}

    def _save(self) -> None:
        tmp = self.path.with_suffix(".tmp")
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as f:
            json.dump(self.data, f, ensure_ascii=False, indent=1)
        os.replace(tmp, self.path)

    # --- fechamento ---------------------------------------------------------------------------------------
    def closing_due(self, now: float | None = None) -> bool:
        lt = time.localtime(now or time.time())
        return lt.tm_hour >= CLOSE_HOUR and self.data.get("closing_asked") != today(now)

    def closing_asked(self, now: float | None = None) -> None:
        self.data["closing_asked"] = today(now)
        self._save()

    def set_passagem(self, text: str, now: float | None = None) -> dict:
        text = (text or "").strip()
        if not text:
            raise ValueError("A nota de passagem está vazia.")
        note = {"text": text[:8000], "ts": now or time.time()}
        self.data.setdefault("passagens", {})[today(now)] = note
        self._save()
        return note

    def last_passagem(self, before: str | None = None) -> tuple[str, dict] | None:
        ps = self.data.get("passagens") or {}
        days = sorted(d for d in ps if before is None or d < before)
        return (days[-1], ps[days[-1]]) if days else None

    # --- Mestra nova de manhã -------------------------------------------------------------------------------
    def mestra_started(self, now: float | None = None) -> None:
        self.data["mestra_day"] = today(now)
        self.data["mestra_ts"] = now or time.time()
        self._save()

    def wrote_since_start(self) -> bool:
        """A Mestra aberta já escreveu a nota de passagem (depois da hora em que abriu)?"""
        start = self.data.get("mestra_ts") or 0
        return any((p.get("ts") or 0) >= start for p in (self.data.get("passagens") or {}).values())

    def rotation_due(self, now: float | None = None) -> bool:
        """A Mestra aberta é de um dia anterior? (sem registro: conta como antiga)."""
        return self.data.get("mestra_day") != today(now)

    def morning_prompt(self, now: float | None = None) -> str:
        hoje = today(now)
        last = self.last_passagem(before=hoje) or self.last_passagem()
        if last:
            dia, p = last
            passagem = f"A nota de passagem da Mestra anterior ({dia}):\n\n{p['text']}\n\n"
        else:
            passagem = ("Não houve nota de passagem: leia o livro de ontem (`.claude/podium/mestra-ctl livro --dia "
                        "AAAA-MM-DD`) e o `log` antes do bom dia.")
        return MORNING.format(hoje=hoje, passagem=passagem)

    def view(self) -> dict:
        last = self.last_passagem()
        return {"passagem": {"day": last[0], **last[1]} if last else None, "closing_asked": self.data.get("closing_asked"),
                "mestra_day": self.data.get("mestra_day")}
