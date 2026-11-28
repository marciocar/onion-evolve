"""Cartão de retomada: junta estado, transcript, worklog e git num JSON estável (contrato da API).

Uso manual (só leitura): python3 -I card.py <transcript.jsonl> [--repo <repo>]
"""
from __future__ import annotations

import json
import sys
import re
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import gitinfo  # noqa: E402
import waitkind  # noqa: E402
import worklog  # noqa: E402
from transcript import Digest, TranscriptReader  # noqa: E402

CARD_VERSION = 1


def build(session: dict, digest: Digest | None, repo: Path | None, now: float | None = None) -> dict:
    now = time.time() if now is None else now
    d = digest or Digest()
    wl = worklog.read(repo, d.latest_worklog()) if repo and d.latest_worklog() else None
    slot_wt = None
    if repo and session.get("slot"):
        slot_wt = str(Path(repo).parent / f"{Path(repo).name}-{session['slot']}")  # convenção do runner.create
    worktree = gitinfo.pick_worktree((wl or {}).get("worktree"), d.turn_files, session.get("cwd"), slot_wt)
    fresh = d.recap_is_fresh()
    where = None
    if fresh:
        where = {"source": "recap", "text": d.recap["text"]}
    elif d.last_answer:
        where = {"source": "last_answer", "text": d.last_answer["text"]}
    elif session.get("last_assistant_message") and d.last_prompt is None:
        # Só sem transcript: com um pedido novo em andamento, a mensagem do Stop é do turno ANTERIOR.
        where = {"source": "stop_hook", "text": session["last_assistant_message"]}
    since = session.get("state_since")
    # Entrega confirmada também pelo transcript: um pedido gravado depois do envio (a linha com "!" não
    # dispara UserPromptSubmit; medido em 2026-11-27). Folga de 5 s para relógios e gravação.
    pending_ts = session.get("pending_reply_ts")
    if pending_ts and d.last_prompt and (d.last_prompt.get("ts") or 0) >= pending_ts - 5:
        pending_ts = None
    return {
        "v": CARD_VERSION,
        "session_id": session.get("session_id"),
        "slot": session.get("slot"),
        "readonly": bool(session.get("readonly")),
        "state": session.get("state"),
        "state_since": since,
        "waiting_s": round(now - since) if since else None,
        "pending": session.get("pending"),
        "ended_reason": session.get("ended_reason"),
        "pending_reply_ts": pending_ts,
        "current_tool": session.get("current_tool"),
        "last_event_ts": session.get("last_event_ts"),
        "parked": bool(session.get("parked")),
        "parked_at": session.get("parked_at"),
        "title": d.title or (wl or {}).get("title") or _clip((_prompt(d.first_prompt) or {}).get("text"), 80),
        "where": where,
        "recap": {"text": d.recap["text"], "ts": d.recap["ts"], "fresh": fresh} if d.recap else None,
        "first_prompt": _prompt(d.first_prompt),
        "last_prompt": _prompt(d.last_prompt),
        "last_answer": d.last_answer,
        "turn_texts": d.turn_texts,
        "prev_turn": {"prompt": _prompt(d.prev_prompt), "answer": d.prev_answer} if d.prev_prompt else None,
        "turn": {"tools": d.turn_tools, "files": d.turn_files, "commands": d.turn_commands},
        "todos": d.todos,
        "worklog": wl,
        "git": gitinfo.info(worktree, now),
        "recent_prs": d.prs,
        "permission_mode": d.permission_mode or session.get("permission_mode"),
        "background_tasks": session.get("background_tasks") or [],
        "compactions": d.compactions,
        "background": live_background(d, now),
        "wait_kind": _wait_kind(session, where, d, live_background(d, now)),
    }


BG_MAX_AGE_S = 6 * 3600
_TIMEOUT_RE = re.compile(r"\btimeout\s+(?:-\S+\s+)*(\d+)(s|m|h)?\b")


def live_background(d, now: float) -> list[dict]:
    """Tarefas em segundo plano que ainda podem estar vivas. O fim delas vem pelo <task-notification> do
    transcript, e às vezes não vem: medido em 2026-11-28, duas tarefas com `timeout 2400` e `timeout 1500`
    seguiam "rodando" 10 horas depois e escondiam a sessão da Mestra (ficou em "Acompanhando"). Regras:
    com `timeout N` no comando, acaba em N + 2 min; nenhuma passa de 6 horas."""
    out = []
    for b in d.background.values():
        since = b["since"] if isinstance(b.get("since"), (int, float)) else now
        limit = BG_MAX_AGE_S
        m = _TIMEOUT_RE.search(str(b.get("summary") or ""))
        if m:
            n = int(m.group(1)) * {"m": 60, "h": 3600}.get(m.group(2) or "", 1)
            limit = min(limit, n + 120)
        if now - since <= limit:
            out.append(b)
    return sorted(out, key=lambda b: b.get("since") or 0)


def _wait_kind(session: dict, where, d, bg: list | None = None) -> dict | None:
    if session.get("state") != "waiting_reply":
        return None
    kind = waitkind.classify((where or {}).get("text"))
    # Parada, mas com tarefa em segundo plano: está acompanhando algo (pipeline, deploy, build), a não
    # ser que o pedido ao maestro seja explícito.
    if (d.background if bg is None else bg) and kind["key"] in ("reply", "merge", "deploy", "none"):
        return {"key": "deploy", "label": "Acompanhando"}
    return kind


def summary(card: dict) -> dict:
    """Versão curta para a lista da fila."""
    where = (card.get("where") or {}).get("text")
    return {k: card.get(k) for k in ("session_id", "slot", "readonly", "state", "state_since", "waiting_s",
                                      "title", "ended_reason", "pending_reply_ts", "current_tool",
                                      "last_event_ts", "parked")} | {
        "pending_kind": (card.get("pending") or {}).get("kind"),
        "wait_kind": card.get("wait_kind"),
        "clickup": ((card.get("worklog") or {}).get("clickup") or {}).get("id"),
        "background": card.get("background") or [],
        "where": _clip(where, 240),
        "branch": (card.get("git") or {}).get("branch"),
    }


PASTED_TAG_RE = __import__("re").compile(r"</?pasted_content(?:\s+id=\"[^\"]*\")?>")


def _prompt(item):
    """Tira a etiqueta de colagem do texto do maestro (o conteúdo é dele; a etiqueta só polui)."""
    if not item:
        return item
    return {**item, "text": PASTED_TAG_RE.sub("", item.get("text") or "").strip()}


def _clip(text, n):
    if not text:
        return text
    text = " ".join(text.split())
    return text if len(text) <= n else text[: n - 1] + "…"


def main(argv: list[str]) -> int:
    if not argv:
        print(__doc__, file=sys.stderr)
        return 2
    repo = Path(argv[argv.index("--repo") + 1]) if "--repo" in argv else None
    t0 = time.perf_counter()
    r = TranscriptReader(argv[0])
    r.refresh()
    t1 = time.perf_counter()
    card = build({"session_id": Path(argv[0]).stem, "state": "?"}, r.digest, repo)
    t2 = time.perf_counter()
    card["_timing_ms"] = {"transcript": round((t1 - t0) * 1000), "card": round((t2 - t1) * 1000)}
    print(json.dumps(card, ensure_ascii=False, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
