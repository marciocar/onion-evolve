"""Acordar a Mestra (RFC-0006 D14, F10.3): quando uma sessão para esperando o maestro, a Mestra olha primeiro.

O servidor chama `observe` a cada volta do laço com os cartões. Sessão que ENTRA na espera vai para a
caixa de entrada; `due` diz quando entregar: com a Mestra aberta, não pausada, parada no prompt, sem o
maestro falando com ela no último minuto, e com o aviso mais antigo esperando há BATCH_S (junta várias
sessões num aviso só). A entrega é um texto curto digitado na sessão dela.

`active` responde à página se a Mestra está de fato cuidando (D14): fechada, pausada, ou com aviso
parado há STUCK_S sem ela pegar → não está, e os avisos voltam direto ao maestro.
"""
from __future__ import annotations

WAITING = ("waiting_reply", "waiting_permission", "waiting_question")
BATCH_S = 20
QUIET_AFTER_MAESTRO_S = 60
STUCK_S = 5 * 60
WORKING_TOO_LONG_S = 15 * 60


def waits_maestro(c: dict) -> bool:
    """Parou esperando o maestro (a mesma regra do grupo "Esperando você" da página)."""
    if (c.get("slot") or "").startswith("mestra") or c.get("parked") or c.get("state") not in WAITING:
        return False
    return not (c.get("state") == "waiting_reply" and c.get("background"))


def kind_of(c: dict) -> str:
    st = c.get("state")
    if st == "waiting_permission":
        return "permissão"
    if st == "waiting_question":
        return "pergunta"
    return ((c.get("wait_kind") or {}).get("label") or "resposta").lower()


class Waker:
    def __init__(self):
        self.prev: set[str] = set()
        self.inbox: dict[str, float] = {}
        self.delivered_at: float | None = None
        self.primed = False
        self.notes: list[str] = []  # recados do Pódio à Mestra (ex.: ajudante terminou), entregues quando ela está livre

    def note(self, text: str) -> None:
        self.notes.append(text)

    def observe(self, cards: dict[str, dict], now: float, skip: set | None = None) -> None:
        """`skip`: sessões com uma ajudante cuidando (pedido do cartão): a Mestra principal não é acordada por elas."""
        waiting = {sid for sid, c in cards.items() if waits_maestro(c) and sid not in (skip or set())}
        if self.primed:  # na primeira volta (servidor subindo), o que já esperava não vira aviso novo
            for sid in waiting - self.prev:
                self.inbox.setdefault(sid, now)
        for sid in list(self.inbox):
            if sid not in waiting:
                del self.inbox[sid]  # o maestro (ou ela) já resolveu antes da entrega
        self.prev, self.primed = waiting, True

    @staticmethod
    def mestra_card(cards: dict[str, dict]) -> dict | None:
        live = [c for c in cards.values() if c.get("slot") == "mestra" and c.get("state") != "ended"]
        return max(live, key=lambda c: c.get("state_since") or 0) if live else None

    def due(self, cards: dict[str, dict], paused: bool, maestro_touched: float | None, now: float) -> list[str] | None:
        m = self.mestra_card(cards)
        if not (self.inbox or self.notes) or not m or paused:
            return None
        if m.get("state") != "waiting_reply" or m.get("pending_reply_ts"):
            return None
        if maestro_touched and now - maestro_touched < QUIET_AFTER_MAESTRO_S:
            return None
        if self.inbox and now - min(self.inbox.values()) < BATCH_S and not self.notes:
            return None
        return sorted(self.inbox, key=self.inbox.get)

    def message(self, sids: list[str], cards: dict[str, dict]) -> str:
        parts = [f"{cards[s].get('slot') or s[:8]} ({kind_of(cards[s])})" for s in sids if s in cards]
        out = []
        if self.notes:  # recado que já começa com "[Pódio]" não ganha o prefixo de novo
            out.append(" ".join(n if n.startswith("[Pódio]") else "[Pódio] " + n for n in self.notes))
        if parts:
            out.append(f"[Pódio] {'Parou' if len(parts) == 1 else 'Pararam'} esperando o maestro: {', '.join(parts)}.")
        out.append("Rode o status, resolva a rotina, escale o resto e termine com o seu resumo.")
        return " ".join(out)

    def delivered(self, now: float) -> None:
        self.inbox.clear()
        self.notes.clear()
        self.delivered_at = now

    def active(self, cards: dict[str, dict], paused: bool, now: float) -> bool:
        """A Mestra está cuidando? Se não, a página avisa o maestro como antes (D14)."""
        m = self.mestra_card(cards)
        if not m or paused:
            return False
        if self.inbox and now - min(self.inbox.values()) > STUCK_S:
            return False  # aviso parado sem ela pegar
        if m.get("state") == "working" and now - (m.get("state_since") or now) > WORKING_TOO_LONG_S:
            return False  # presa num turno longo
        return True
