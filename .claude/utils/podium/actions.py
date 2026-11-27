"""Ações de escrita da página: cada POST vira uma chamada ao runner, depois de conferir a sessão.

`dispatch(app, path, body)` devolve (status HTTP, corpo). Erros do runner sobem como RunnerError
(o servidor responde 409 com a mensagem, já em pt-BR).
"""
from __future__ import annotations

import json
import os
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


def _mark_answered(app, sid: str) -> None:
    def fn(x):
        if x.get("pending"):
            x["pending"]["answered"] = True
    app.update_session(sid, fn)


def _write_response(app, rid: str, obj: dict) -> None:
    if not re.fullmatch(r"[0-9a-f]{32}", rid or ""):
        raise RunnerError("Pedido de permissão sem identificador válido.")
    d = app.state_dir / "responses"
    d.mkdir(mode=0o700, exist_ok=True)
    tmp = d / f".{rid}.tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(obj, f)
    os.replace(tmp, d / f"{rid}.json")  # o hook só vê o arquivo completo


def _instruct_after_deny(app, slot: str, text: str) -> None:
    """Medido no spike: depois de um deny com motivo, o modelo repetiu o comando. Então: Esc, e a
    instrução entra como pedido do maestro."""
    try:
        time.sleep(1.0)
        app.runner.interrupt(slot)
        time.sleep(1.5)
        app.runner.type_text(slot, text)
    except RunnerError:
        pass


def permission(app, sid: str, body: dict):
    s = _session(app, sid)
    p = s.get("pending") or {}
    if s["state"] != st.WAITING_PERMISSION or p.get("kind") != "permission":
        raise RunnerError("Não há pedido de permissão pendente nesta sessão.")
    if p.get("answered"):
        raise RunnerError("Esse pedido já foi respondido; aguarde a sessão.")
    decision = body.get("decision")
    if decision not in ("allow", "deny"):
        raise RunnerError("Decisão inválida.")
    message = str(body.get("message") or "").strip()
    slot = s.get("slot") if not s.get("readonly") else None
    if p.get("request_id"):
        # Caminho do hook: vale até para sessão aberta fora do Pódio (basta ter os hooks).
        _write_response(app, p["request_id"], {"behavior": decision, **({"message": message} if message else {})})
    elif slot:
        # Só o aviso chegou (sem o hook esperando): responde o menu por tecla.
        app.runner.press(slot, "1" if decision == "allow" else "Escape")
    else:
        raise RunnerError("Este pedido só pode ser respondido no terminal da sessão.")
    _mark_answered(app, sid)
    instructed = bool(decision == "deny" and message and slot)
    if instructed:
        threading.Thread(target=_instruct_after_deny, args=(app, slot, message), daemon=True).start()
    return HTTPStatus.ACCEPTED, {"ok": True, "instructed": instructed}


def answer(app, sid: str, body: dict):
    s = _session(app, sid)
    slot = _writable(s)
    p = s.get("pending") or {}
    if s["state"] != st.WAITING_QUESTION or p.get("kind") != "question":
        raise RunnerError("Não há pergunta pendente nesta sessão.")
    if p.get("answered"):
        raise RunnerError("Essa pergunta já foi respondida; aguarde a sessão.")
    qs = ((p.get("tool_input") or {}).get("questions")) or []
    if len(qs) != 1 or qs[0].get("multiSelect"):
        raise RunnerError("Pergunta com várias partes ou múltipla escolha: responda pelo terminal (Ver terminal).")
    options = qs[0].get("options") or []
    if body.get("option") == "other" or body.get("text"):
        text = str(body.get("text") or "").strip()
        if not text:
            raise RunnerError("Escreva a resposta na caixa e envie de novo.")
        app.runner.press(slot, str(len(options) + 1))  # a opção "Type something" do Claude Code
        time.sleep(0.4)
        app.runner.type_text(slot, text)
    else:
        try:
            i = int(body.get("option"))
        except (TypeError, ValueError):
            raise RunnerError("Opção inválida.")
        if not 0 <= i < min(len(options), 8):
            raise RunnerError("Opção inválida.")
        app.runner.press(slot, str(i + 1))
    _mark_answered(app, sid)
    return HTTPStatus.ACCEPTED, {"ok": True}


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


def park(app, sid: str, body: dict):
    s = _session(app, sid)
    if s["state"] == st.ENDED:
        raise RunnerError("A sessão está encerrada.")
    on = body.get("parked", True) is not False
    now = time.time()
    app.update_session(sid, lambda x: x.update(parked=on, parked_at=now if on else None))
    return HTTPStatus.ACCEPTED, {"ok": True, "parked": on}


ROUTES = [
    (re.compile(rf"^/api/sessions/{SID_RE}/reply$"), reply),
    (re.compile(rf"^/api/sessions/{SID_RE}/interrupt$"), interrupt),
    (re.compile(rf"^/api/sessions/{SID_RE}/end$"), end),
    (re.compile(rf"^/api/sessions/{SID_RE}/reopen$"), reopen),
    (re.compile(rf"^/api/sessions/{SID_RE}/permission$"), permission),
    (re.compile(rf"^/api/sessions/{SID_RE}/answer$"), answer),
    (re.compile(rf"^/api/sessions/{SID_RE}/park$"), park),
]


def dispatch(app, path: str, body: dict):
    if app.runner is None and not path.endswith(("/permission", "/park")):
        return HTTPStatus.SERVICE_UNAVAILABLE, {"error": "tmux indisponível neste servidor"}
    if path == "/api/sessions":
        return create(app, body)
    for rx, fn in ROUTES:
        m = rx.fullmatch(path)
        if m:
            return fn(app, m.group(1), body)
    return HTTPStatus.NOT_FOUND, {"error": "rota não encontrada"}
