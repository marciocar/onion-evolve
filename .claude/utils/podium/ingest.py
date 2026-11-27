"""Ingestor: lê o spool a partir do offset salvo, aplica a máquina de estados e persiste.

Uma rodada (`run_once`) é idempotente: sessões, eventos e o novo offset são gravados na mesma
transação. Dentro de uma leitura, os registros são ordenados por `ts` (hooks paralelos podem
gravar fora de ordem por alguns milissegundos).
"""
from __future__ import annotations

import time
from pathlib import Path

import spool
import state
from store import Store

SPOOL_OFFSET = "spool"
REPLACED = "replaced"


class Ingestor:
    def __init__(self, store: Store, state_dir: Path):
        self.store = store
        self.state_dir = Path(state_dir)
        self.bad_lines = 0

    def run_once(self, now: float | None = None) -> tuple[set[str], list]:
        now = time.time() if now is None else now
        offset = self.store.get_offset(SPOOL_OFFSET)
        records, new_offset, bad = spool.read_from(self.state_dir, offset)
        self.bad_lines += bad
        records.sort(key=lambda r: float(r.get("ts") or 0))

        cache: dict[str, dict] = {}
        changed: set[str] = set()
        effects: list = []
        events: list[dict] = []

        def load(sid):
            if sid not in cache:
                cache[sid] = self.store.get_session(sid)
            return cache[sid]

        for rec in records:
            data = rec.get("data") or {}
            sid = data.get("session_id")
            if not sid:
                continue
            before = load(sid)
            if rec.get("event") == "SessionStart" and rec.get("slot"):
                self._release_slot(rec["slot"], sid, float(rec.get("ts") or now), cache, changed)
            after, eff = state.apply(before, rec)
            cache[sid] = after
            changed.add(sid)
            effects.extend(e for e in eff if e[0] != "changed")
            events.append({"session_id": sid, "event": rec.get("event"), "ts": float(rec.get("ts") or 0), "data": data})

        # Debounce do fim de turno: vale para todas as sessões com candidato, lidas ou não agora.
        for s in self._sessions_with_candidate(cache):
            after, eff = state.tick(s, now)
            if after is not s:
                cache[after["session_id"]] = after
                changed.add(after["session_id"])
                effects.extend(e for e in eff if e[0] != "changed")

        to_write = [cache[sid] for sid in changed if cache.get(sid)]
        if to_write or new_offset != offset or events:
            self.store.commit_batch(to_write, events, {SPOOL_OFFSET: new_offset})
        return changed, effects

    def _release_slot(self, slot: str, new_sid: str, ts: float, cache: dict, changed: set) -> None:
        """Um slot é um tmux: a sessão antiga que o ocupava deixa de valer (reabrir, por exemplo)."""
        for old in self.store.sessions_with_slot(slot):
            sid = old["session_id"]
            if sid == new_sid:
                continue
            cur = cache.get(sid) or old
            if cur["state"] == state.ENDED and cur.get("slot") is None:
                continue
            cur = dict(cur)
            cur["slot"] = None
            cur["readonly"] = True
            if cur["state"] != state.ENDED:
                cur["state"] = state.ENDED
                cur["state_since"] = ts
                cur["ended_reason"] = REPLACED
            cache[sid] = cur
            changed.add(sid)

    def _sessions_with_candidate(self, cache: dict) -> list[dict]:
        seen = {sid: s for sid, s in cache.items() if s}
        for s in self.store.list_sessions():
            seen.setdefault(s["session_id"], s)
        return [s for s in seen.values() if s.get("stop_candidate_ts") is not None]
