"""Ações de escrita da página: cada POST vira uma chamada ao runner, depois de conferir a sessão.

`dispatch(app, path, body)` devolve (status HTTP, corpo). Erros do runner sobem como RunnerError
(o servidor responde 409 com a mensagem, já em pt-BR).
"""
from __future__ import annotations

import re
import threading
import time
from http import HTTPStatus

import commands as cmdmod
import state as st
from runner import RunnerError

SID_RE = r"([A-Za-z0-9-]{8,64})"
MENU_STATES = (st.WAITING_PERMISSION, st.WAITING_QUESTION)


def _session(app, sid: str) -> dict:
    s = app.store.get_session(sid)
    if not s:
        raise RunnerError("Sessão não encontrada.")
    return s


def _writable(s: dict) -> str:
    if s.get("readonly") or not s.get("slot"):
        raise RunnerError("Esta sessão foi aberta fora do Pódio: responda pelo terminal dela.")
    if s["state"] == st.ENDED:
        raise RunnerError("A sessão está encerrada. Use Reabrir.")
    return s["slot"]


def _deliver_initial(app, slot: str, prompt: str) -> None:
    try:
        if app.runner.wait_ready(slot):
            app.runner.type_text(slot, prompt)
    except RunnerError:
        pass


def create(app, body: dict):
    name = str(body.get("name") or "")
    prompt = str(body.get("prompt") or "").strip()
    info = app.runner.create(name, worktree=bool(body.get("worktree")))
    if info.get("worktree"):
        lead = (f"Trabalhe na worktree {info['worktree']} (branch {info['branch']}). "
                f"O Onion e as sessões ficam em {app.repo}; edite o código só na worktree.")
        prompt = lead + ("\n\n" + prompt if prompt else "")
    if prompt:
        threading.Thread(target=_deliver_initial, args=(app, info["slot"], prompt), daemon=True).start()
    return HTTPStatus.CREATED, info


def reply(app, sid: str, body: dict):
    s = _session(app, sid)
    slot = _writable(s)
    if s["state"] in MENU_STATES:
        raise RunnerError("A sessão está com um menu aberto (permissão ou pergunta). Responda o menu ou use Interromper.")
    text = str(body.get("text") or "")
    app.runner.type_text(slot, text)
    first = text.strip().split()[0] if text.strip() else ""
    builtin = next((b for b in cmdmod.BUILTINS if first == "/" + b[0]), None)
    if builtin is None:
        # Confirmação de entrega: o UserPromptSubmit da sessão limpa a marca (state.apply).
        app.update_session(sid, lambda x: x.update(pending_reply_ts=time.time()))
    return HTTPStatus.ACCEPTED, {"ok": True, "queued": s["state"] in (st.WORKING, st.STARTING),
                                 "local": builtin is not None, "menu": bool(builtin and builtin[2])}


def interrupt(app, sid: str, body: dict):
    app.runner.interrupt(_writable(_session(app, sid)))
    now = time.time()
    app.update_session(sid, lambda x: x.update(st.interrupted(x, now)))
    return HTTPStatus.ACCEPTED, {"ok": True}


def end(app, sid: str, body: dict):
    slot = _writable(_session(app, sid))
    if body.get("kill"):
        app.runner.kill(slot)
    else:
        app.runner.end(slot)
    return HTTPStatus.ACCEPTED, {"ok": True}


def reopen(app, sid: str, body: dict):
    s = _session(app, sid)
    if s["state"] != st.ENDED:
        raise RunnerError("A sessão ainda está aberta.")
    if s.get("readonly") or not s.get("slot"):
        raise RunnerError("Esta sessão não tem nome do Pódio. Reabra pelo terminal com: claude --resume " + sid)
    return HTTPStatus.ACCEPTED, app.runner.reopen(s["slot"], sid)


ROUTES = [
    (re.compile(rf"^/api/sessions/{SID_RE}/reply$"), reply),
    (re.compile(rf"^/api/sessions/{SID_RE}/interrupt$"), interrupt),
    (re.compile(rf"^/api/sessions/{SID_RE}/end$"), end),
    (re.compile(rf"^/api/sessions/{SID_RE}/reopen$"), reopen),
]
LATER = re.compile(rf"^/api/sessions/{SID_RE}/(permission|answer)$")


def dispatch(app, path: str, body: dict):
    if app.runner is None:
        return HTTPStatus.SERVICE_UNAVAILABLE, {"error": "tmux indisponível neste servidor"}
    if path == "/api/sessions":
        return create(app, body)
    for rx, fn in ROUTES:
        m = rx.fullmatch(path)
        if m:
            return fn(app, m.group(1), body)
    if LATER.fullmatch(path):
        return HTTPStatus.NOT_IMPLEMENTED, {"error": "permissão e pergunta pela página chegam na fase 7"}
    return HTTPStatus.NOT_FOUND, {"error": "rota não encontrada"}
