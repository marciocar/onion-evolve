"""Máquina de estados de uma sessão (pura: não faz I/O, não executa efeitos).

`apply(session, record)` aplica um registro do spool; `tick(session, now)` promove o fim de turno
depois do debounce. Ambas devolvem (sessão, efeitos). Tabela em architecture.md §4.

Estados: starting, working, waiting_reply, waiting_permission, waiting_question, ended.
"""
from __future__ import annotations

import copy
import hashlib
import json

STARTING = "starting"
WORKING = "working"
WAITING_REPLY = "waiting_reply"
WAITING_PERMISSION = "waiting_permission"
WAITING_QUESTION = "waiting_question"
ENDED = "ended"

WAITING_STATES = (WAITING_REPLY, WAITING_PERMISSION, WAITING_QUESTION)
STOP_DEBOUNCE_S = 3.0
QUESTION_TOOL = "AskUserQuestion"
# Avisos do Claude Code chegam atrasados (permissão ~9 s, ociosidade ~27 s). Medido em 2026-11-27:
# um aviso de permissão chegou DEPOIS de a pergunta já ter sido respondida.
LATE_PERMISSION_NOTICE_S = 30.0
LATE_IDLE_NOTICE_S = 20.0
RECENT_TOOLS_MAX = 20
STALE_S = 600  # sem evento há 10 min trabalhando: a página pergunta "pode estar parada?"


def new_session(session_id: str) -> dict:
    return {
        "session_id": session_id,
        "slot": None,
        "readonly": True,
        "state": STARTING,
        "state_since": None,
        "last_event_ts": None,
        "transcript_path": None,
        "cwd": None,
        "permission_mode": None,
        "source": None,
        "ended_reason": None,
        "stop_candidate_ts": None,
        "last_activity_ts": None,  # UserPromptSubmit, PreToolUse, PostToolUse
        "last_resolved_ts": None,  # quando a última pendência (permissão/pergunta) foi resolvida
        "last_assistant_message": None,
        "background_tasks": [],
        "pending": None,          # {kind, tool_use_id, tool_name, tool_input, since}
        "pending_reply_ts": None,  # preenchido pelo servidor quando a página envia (fase 6)
        "recent_tools": [],       # [[tool_use_id, tool_name, input_hash]] dos PreToolUse recentes
        "current_tool": None,     # {name, summary, since}: o que a sessão está fazendo agora
        "parked": False,          # estacionada pelo maestro: fora da fila até ele interagir
        "parked_at": None,
    }


def _input_hash(tool_input) -> str:
    try:
        blob = json.dumps(tool_input, sort_keys=True, ensure_ascii=False)
    except (TypeError, ValueError):
        blob = str(tool_input)
    return hashlib.sha1(blob.encode("utf-8")).hexdigest()[:16]


def tool_summary(name, tool_input) -> str:
    """Uma linha legível do que a ferramenta recebeu (comando, arquivo, padrão)."""
    inp = tool_input if isinstance(tool_input, dict) else {}
    if inp.get("_truncated"):
        return ""
    for key in ("command", "file_path", "notebook_path", "pattern", "url", "description", "prompt", "query"):
        v = inp.get(key)
        if isinstance(v, str) and v.strip():
            line = v.strip().splitlines()[0]
            if key in ("file_path", "notebook_path"):
                line = "/".join(line.split("/")[-2:])
            return line[:80]
    return ""


def _set_state(s: dict, state: str, ts: float) -> None:
    if s["state"] != state:
        s["state"] = state
        s["state_since"] = ts


def _clear_pending(s: dict, ts: float | None = None) -> None:
    if s["pending"] is not None and ts is not None:
        s["last_resolved_ts"] = ts
    s["pending"] = None


def _find_tool_use_id(s: dict, tool_name, tool_input):
    h = _input_hash(tool_input)
    for tid, name, ih in reversed(s["recent_tools"]):
        if name == tool_name and ih == h:
            return tid
    return None


def apply(session: dict | None, record: dict) -> tuple[dict, list]:
    data = record.get("data") or {}
    sid = data.get("session_id") or (session or {}).get("session_id")
    s = copy.deepcopy(session) if session else new_session(sid)
    event = record.get("event")
    # Duas cópias da mesma conversa (medido: um "Trazer para o Pódio" duplicado abriu dois tmux com o
    # mesmo --resume): o fim de uma cópia que não é a atual não encerra a sessão.
    if (event == "SessionEnd" and record.get("slot") and s.get("slot")
            and record["slot"] != s["slot"] and s.get("state") != ENDED):
        return s, []
    ts = float(record.get("ts") or 0)
    effects: list = []

    s["last_event_ts"] = max(ts, s["last_event_ts"] or 0)
    s["hooked"] = True          # chegou evento de hook: a máquina de estados manda, não a descoberta
    s["discovered"] = False
    if record.get("slot"):
        s["slot"] = record["slot"]
        s["readonly"] = False
    for key in ("transcript_path", "cwd", "permission_mode"):
        if data.get(key):
            s[key] = data[key]
    if s["state_since"] is None:
        s["state_since"] = ts
    if event in ("UserPromptSubmit", "PreToolUse", "PostToolUse", "PostToolUseFailure"):
        s["last_activity_ts"] = ts
    s.setdefault("current_tool", None)
    s.setdefault("parked", False)
    s.setdefault("parked_at", None)
    if event == "PreToolUse":
        s["current_tool"] = {"name": data.get("tool_name"), "since": ts,
                             "summary": tool_summary(data.get("tool_name"), data.get("tool_input"))}
    elif event in ("PostToolUse", "PostToolUseFailure", "Stop", "UserPromptSubmit", "SessionEnd", "SessionStart"):
        s["current_tool"] = None
    if event == "UserPromptSubmit":
        s["parked"], s["parked_at"] = False, None  # o maestro interagiu: volta para a fila

    if event == "SessionStart":
        s["source"] = data.get("source")
        s["ended_reason"] = None
        _clear_pending(s)
        _set_state(s, STARTING, ts)
        # Aberta ou reaberta e parada: está esperando o maestro. O debounce decide (medido: reaberta
        # pelo --resume ficava "iniciando" para sempre, na coluna de quem trabalha).
        s["stop_candidate_ts"] = ts

    elif event == "UserPromptSubmit":
        s["stop_candidate_ts"] = None
        s["pending_reply_ts"] = None
        _clear_pending(s, ts)
        _set_state(s, WORKING, ts)

    elif event == "PreToolUse":
        tid = data.get("tool_use_id")
        name = data.get("tool_name")
        s["stop_candidate_ts"] = None
        if tid:
            s["recent_tools"].append([tid, name, _input_hash(data.get("tool_input"))])
            s["recent_tools"] = s["recent_tools"][-RECENT_TOOLS_MAX:]
        if name == QUESTION_TOOL:
            s["pending"] = {"kind": "question", "tool_use_id": tid, "tool_name": name,
                            "tool_input": data.get("tool_input"), "since": ts}
            _set_state(s, WAITING_QUESTION, ts)
        elif s["pending"] and s["state"] in (WAITING_PERMISSION, WAITING_QUESTION):
            # Chamada paralela de outra ferramenta: a espera continua até a pendente resolver.
            pass
        else:
            _set_state(s, WORKING, ts)

    elif event == "PermissionRequest":
        name = data.get("tool_name")
        tinput = data.get("tool_input")
        tid = data.get("tool_use_id") or _find_tool_use_id(s, name, tinput)
        kind = "question" if name == QUESTION_TOOL else "permission"
        s["stop_candidate_ts"] = None
        prev = s["pending"] or {}
        # O AskUserQuestion chega primeiro pelo PreToolUse: a espera começa lá, não aqui.
        since = prev.get("since") if tid and prev.get("tool_use_id") == tid else ts
        s["pending"] = {"kind": kind, "tool_use_id": tid, "tool_name": name, "tool_input": tinput, "since": since,
                        "request_id": record.get("request_id"), "answered": False}
        _set_state(s, WAITING_QUESTION if kind == "question" else WAITING_PERMISSION, ts)

    elif event in ("PostToolUse", "PostToolUseFailure"):
        tid = data.get("tool_use_id")
        s["stop_candidate_ts"] = None
        if s["pending"] and (s["pending"].get("tool_use_id") in (None, tid)):
            _clear_pending(s, ts)
        if not s["pending"]:
            _set_state(s, WORKING, ts)

    elif event == "Notification":
        ntype = data.get("notification_type")
        recently_resolved = s["last_resolved_ts"] is not None and ts - s["last_resolved_ts"] < LATE_PERMISSION_NOTICE_S
        recently_active = s["last_activity_ts"] is not None and ts - s["last_activity_ts"] < LATE_IDLE_NOTICE_S
        if (ntype == "permission_prompt" and not s["pending"] and s["state"] != ENDED
                and not recently_resolved):
            s["pending"] = {"kind": "permission", "tool_use_id": None, "tool_name": None,
                            "tool_input": None, "since": ts, "message": data.get("message")}
            _set_state(s, WAITING_PERMISSION, ts)
        elif ntype == "idle_prompt" and s["state"] in (STARTING, WORKING) and not recently_active:
            # Reforço: a sessão está ociosa esperando o maestro.
            s["stop_candidate_ts"] = None
            _set_state(s, WAITING_REPLY, ts)
            if s["slot"]:
                effects.append(("focus_out", s["slot"]))

    elif event == "Stop":
        # Cada Stop renova o candidato; o debounce (tick) decide. stop_hook_active não é ignorado:
        # o Stop final de um re-turno forçado por hook também chega com ele verdadeiro.
        _clear_pending(s, ts)
        if s["state"] in (WAITING_PERMISSION, WAITING_QUESTION):
            _set_state(s, WORKING, ts)
        s["stop_candidate_ts"] = ts
        if "last_assistant_message" in data:
            s["last_assistant_message"] = data.get("last_assistant_message")
        if isinstance(data.get("background_tasks"), list):
            s["background_tasks"] = data["background_tasks"]

    elif event == "SessionEnd":
        s["ended_reason"] = data.get("reason") or "unknown"
        s["stop_candidate_ts"] = None
        _clear_pending(s, ts)
        _set_state(s, ENDED, ts)

    # Estacionar esconde só o "esperando sua resposta". Permissão ou pergunta nova exigem o maestro:
    # a sessão sai do estacionamento (achado da revisão do maestro, 2026-11-27).
    if s["state"] in (WAITING_PERMISSION, WAITING_QUESTION) and s.get("parked"):
        s["parked"], s["parked_at"] = False, None

    effects.append(("changed", s["session_id"]))
    return s, effects


def interrupted(session: dict, now: float) -> dict:
    """O maestro mandou Esc pela página. Medido em 2026-11-27: um Bash interrompido não dispara
    PostToolUse nem Stop, e a sessão ficava "trabalhando" até o próximo evento. O Esc vira candidato
    a fim de turno (o debounce decide); um evento que chegue depois a devolve para trabalhando."""
    if session["state"] == ENDED:
        return session
    s = copy.deepcopy(session)
    _clear_pending(s, now)  # Esc num menu de permissão ou pergunta também o fecha
    if s["state"] in (WAITING_PERMISSION, WAITING_QUESTION):
        _set_state(s, WORKING, now)
    if s["state"] in (STARTING, WORKING):
        s["stop_candidate_ts"] = now
    return s


def tick(session: dict, now: float) -> tuple[dict, list]:
    """Promove o candidato a fim de turno depois de STOP_DEBOUNCE_S sem outro evento."""
    cand = session.get("stop_candidate_ts")
    if cand is None or session["state"] not in (STARTING, WORKING):
        return session, []
    if now - cand < STOP_DEBOUNCE_S or (session["last_event_ts"] or 0) > cand:
        return session, []
    s = copy.deepcopy(session)
    s["stop_candidate_ts"] = None
    _set_state(s, WAITING_REPLY, cand)
    effects = [("changed", s["session_id"])]
    if s["slot"]:
        effects.append(("focus_out", s["slot"]))
    return s, effects


def queue_key(session: dict):
    """Ordem da fila: quem espera há mais tempo primeiro."""
    return (session["state_since"] or 0, session["session_id"])
