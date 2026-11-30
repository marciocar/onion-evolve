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
import mestra as mestramod
import ledger as ledgermod
import state as st
from runner import RunnerError

_busy: set[str] = set()
_busy_lock = threading.Lock()


class _OnePerSession:
    """Um reabrir/trazer por vez por sessão: medido, dois cliques quase juntos abriram duas cópias."""
    def __init__(self, sid):
        self.sid = sid

    def __enter__(self):
        with _busy_lock:
            if self.sid in _busy:
                raise RunnerError("Esta sessão já está sendo aberta no Pódio; aguarde.")
            _busy.add(self.sid)

    def __exit__(self, *exc):
        with _busy_lock:
            _busy.discard(self.sid)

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
    text = str(body.get("text") or "")
    # Pergunta aberta (AskUserQuestion): o texto digitado vira a "Outra resposta" (o maestro digitou e deu
    # Enter, e a caixa recusava; medido em 2026-11-27). Pergunta com várias partes segue pelo terminal.
    if s["state"] == st.WAITING_QUESTION and text.strip():
        return answer(app, sid, {"option": "other", "text": text})
    if s["state"] == st.WAITING_PERMISSION:
        raise RunnerError("Ela está pedindo permissão. Para mandar esse texto, use Negar e instruir; ou Aprovar/Negar.")
    if s["state"] in MENU_STATES:
        raise RunnerError("A sessão está com um menu aberto. Responda o menu ou use Interromper.")
    app.runner.type_text(slot, text)
    first = text.strip().split()[0] if text.strip() else ""
    builtin = next((b for b in cmdmod.BUILTINS if first == "/" + b[0]), None)
    bash_mode = text.lstrip().startswith("!")  # roda no shell: o UserPromptSubmit não dispara, não há o que confirmar
    if builtin is None and not bash_mode:
        # Confirmação de entrega: o UserPromptSubmit da sessão limpa a marca (state.apply).
        app.update_session(sid, lambda x: x.update(pending_reply_ts=time.time()))
    return HTTPStatus.ACCEPTED, {"ok": True, "queued": s["state"] in (st.WORKING, st.STARTING),
                                 "local": builtin is not None or bash_mode, "menu": bool(builtin and builtin[2])}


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


INSTRUCT_DELAYS = (1.0, 1.5)  # antes do Esc e antes de digitar (o teste usa valores curtos)


def _instruct_after_deny(app, slot: str, text: str) -> None:
    """Medido no spike: depois de um deny com motivo, o modelo repetiu o comando. Então: Esc, e a
    instrução entra como pedido do maestro."""
    try:
        time.sleep(INSTRUCT_DELAYS[0])
        app.runner.interrupt(slot)
        time.sleep(INSTRUCT_DELAYS[1])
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


KEY_PAUSE_S = 0.4


def _answer_multi(app, slot: str, qs: list, answers) -> None:
    """Pergunta com várias partes ou múltipla escolha (medido no laboratório em 2026-11-28, CLI 2.1.332): o menu
    tem uma aba por pergunta e uma aba "Submit" no fim.
    - escolha única: o número da opção escolhe e passa para a próxima aba; texto livre = número de "Type
      something", o texto e Enter (também passa);
    - múltipla escolha: cada número marca/desmarca; a seta → passa. Texto livre ali NÃO funciona por tecla (o
      texto se perde e o Enter marca outra opção), então não é aceito;
    - na aba "Submit", "1" envia ("Submit answers")."""
    if not isinstance(answers, list) or len(answers) != len(qs):
        raise RunnerError(f"Responda as {len(qs)} partes da pergunta.")
    plan = []
    for q, a in zip(qs, answers):
        opts = q.get("options") or []
        if not isinstance(a, dict):
            raise RunnerError("Resposta inválida.")
        if q.get("multiSelect"):
            picks = a.get("options")
            if not isinstance(picks, list) or not picks or not all(isinstance(i, int) and 0 <= i < min(len(opts), 8) for i in picks):
                raise RunnerError(f"Marque ao menos uma opção em \"{q.get('header') or q.get('question')}\".")
            plan.append(("multi", sorted(set(picks))))
        elif str(a.get("text") or "").strip():
            plan.append(("text", (len(opts), str(a["text"]).strip())))
        else:
            i = a.get("option")
            if not isinstance(i, int) or not 0 <= i < min(len(opts), 8):
                raise RunnerError(f"Escolha uma opção em \"{q.get('header') or q.get('question')}\".")
            plan.append(("one", i))
    for kind, val in plan:
        if kind == "one":
            app.runner.press(slot, str(val + 1))
        elif kind == "text":
            app.runner.press(slot, str(val[0] + 1))
            time.sleep(KEY_PAUSE_S)
            app.runner.type_text(slot, val[1])
        else:
            for i in val:
                app.runner.press(slot, str(i + 1))
                time.sleep(KEY_PAUSE_S)
            app.runner.press(slot, "Right")
        time.sleep(KEY_PAUSE_S)
    app.runner.press(slot, "1")  # aba "Submit": "Submit answers"


def answer(app, sid: str, body: dict):
    s = _session(app, sid)
    slot = _writable(s)
    p = s.get("pending") or {}
    if s["state"] != st.WAITING_QUESTION or p.get("kind") != "question":
        raise RunnerError("Não há pergunta pendente nesta sessão.")
    if p.get("answered"):
        raise RunnerError("Essa pergunta já foi respondida; aguarde a sessão.")
    qs = ((p.get("tool_input") or {}).get("questions")) or []
    if body.get("answers") is not None or len(qs) != 1 or qs[0].get("multiSelect"):
        _answer_multi(app, slot, qs, body.get("answers"))
        _mark_answered(app, sid)
        return HTTPStatus.ACCEPTED, {"ok": True}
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


def _slot_for(app, s: dict, wanted: str | None) -> str:
    """Nome para o tmux de uma sessão que veio do terminal: o pedido, ou o título em kebab-case."""
    import unicodedata
    base = wanted or s.get("title") or ""
    if not base:
        card = app.get_card(s["session_id"]) if hasattr(app, "get_card") else None
        base = (card or {}).get("title") or "sessao"
    base = unicodedata.normalize("NFKD", base).encode("ascii", "ignore").decode().lower()
    base = re.sub(r"[^a-z0-9]+", "-", base).strip("-")[:30].strip("-") or "sessao"
    live = app.runner.live_slots() or set()
    taken = live | {x.get("slot") for x in app.store.list_sessions() if x.get("slot") and x["state"] != st.ENDED}
    slot, n = base if len(base) >= 2 else "sessao", 2
    while slot in taken:
        slot, n = f"{base[:27]}-{n}", n + 1
    return slot


def takeover(app, sid: str, body: dict):
    """Traz para o Pódio uma sessão aberta no terminal: encerra o processo (SIGTERM, como um /exit) e a
    reabre num tmux do Pódio com --resume. Só com a sessão parada esperando o maestro."""
    import os
    import signal
    import discovery
    s = _session(app, sid)
    if s.get("slot") and not s.get("readonly"):
        raise RunnerError("Esta sessão já está no Pódio.")
    if s["state"] == st.ENDED:
        return reopen(app, sid, body)
    if s["state"] != st.WAITING_REPLY:
        raise RunnerError("Ela está trabalhando ou com um menu aberto. Espere ela terminar o turno para trazer.")
    card = app.get_card(sid) if hasattr(app, "get_card") else None
    bg = (card or {}).get("background") or []
    if bg:
        # Medido em 2026-11-28: trazer encerrou o acompanhamento de uma pipeline que rodava em segundo plano.
        raise RunnerError(f"Ela tem {len(bg)} tarefa(s) em segundo plano ({bg[0].get('summary') or bg[0].get('name')}). "
                          "Trazer agora encerraria isso. Espere terminar.")
    found = {f["session_id"]: f for f in discovery.scan(app.repo)}
    pid = (found.get(sid) or {}).get("pid")
    if not pid:
        raise RunnerError("Não achei o processo dela. Digite /exit no terminal e clique em Reabrir no Pódio.")
    if not discovery.is_claude_of(pid, app.repo):
        raise RunnerError("O processo registrado não é um claude deste repositório; nada foi encerrado.")
    os.kill(pid, signal.SIGTERM)
    for _ in range(100):
        if not discovery.pid_alive(pid):
            break
        time.sleep(0.1)
    else:
        raise RunnerError("A sessão não encerrou em 10 s; nada foi reaberto. Feche-a no terminal (/exit).")
    time.sleep(0.5)  # deixa o transcript ser fechado antes do --resume
    app.update_session(sid, lambda x: x.update(state=st.ENDED, ended_reason="trazida para o Pódio"))
    return reopen(app, sid, body)


def _locked(fn, app, sid, body):
    with _OnePerSession(sid):
        return fn(app, sid, body)


def reopen(app, sid: str, body: dict):
    s = _session(app, sid)
    if s["state"] != st.ENDED:
        if s.get("discovered"):
            raise RunnerError("Ela ainda está aberta no terminal. Digite /exit lá e depois clique em Reabrir aqui.")
        raise RunnerError("A sessão ainda está aberta.")
    slot = s.get("slot") or _slot_for(app, s, body.get("name"))
    if app.runner.exists(slot) if hasattr(app.runner, "exists") else False:
        raise RunnerError(f"Já existe um tmux {slot} aberto para ela.")
    return HTTPStatus.ACCEPTED, app.runner.reopen(slot, sid)


RESTART_WAIT_S = 30


def restart(app, sid: str, body: dict):
    """Fecha a sessão (/exit) e a reabre na mesma conversa (--resume), para ela carregar hooks e settings novos.
    Só com a sessão parada esperando o maestro e sem tarefa em segundo plano: o /exit encerraria o trabalho."""
    s = _session(app, sid)
    if s.get("readonly") or not s.get("slot"):
        return takeover(app, sid, body)  # do terminal: trazer já é fechar e reabrir
    slot = _writable(s)
    if s["state"] != st.WAITING_REPLY or s.get("pending"):
        raise RunnerError("Ela está trabalhando ou com um menu aberto. Reinicie quando ela terminar o turno.")
    card = app.get_card(sid) if hasattr(app, "get_card") else None
    bg = (card or {}).get("background") or []
    if bg:
        raise RunnerError(f"Ela tem {len(bg)} tarefa(s) em segundo plano ({bg[0].get('summary') or bg[0].get('name')}). "
                          "Reiniciar agora encerraria isso. Espere terminar.")
    app.runner.end(slot)
    for _ in range(int(RESTART_WAIT_S * 10)):
        if not app.runner.exists(slot):
            break
        time.sleep(0.1)
    else:
        raise RunnerError(f"Ela não fechou em {RESTART_WAIT_S} s depois do /exit; nada foi reaberto. Veja o terminal.")
    time.sleep(0.5)  # deixa o transcript ser fechado antes do --resume
    app.update_session(sid, lambda x: x.update(state=st.ENDED, ended_reason="reiniciada pelo Pódio"))
    return HTTPStatus.ACCEPTED, app.runner.reopen(slot, sid)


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
    (re.compile(rf"^/api/sessions/{SID_RE}/reopen$"), lambda app, sid, body: _locked(reopen, app, sid, body)),
    (re.compile(rf"^/api/sessions/{SID_RE}/permission$"), permission),
    (re.compile(rf"^/api/sessions/{SID_RE}/answer$"), answer),
    (re.compile(rf"^/api/sessions/{SID_RE}/park$"), park),
    (re.compile(rf"^/api/sessions/{SID_RE}/restart$"), lambda app, sid, body: _locked(restart, app, sid, body)),
    (re.compile(rf"^/api/sessions/{SID_RE}/takeover$"), lambda app, sid, body: _locked(takeover, app, sid, body)),
    (re.compile(rf"^/api/sessions/{SID_RE}/escalate$"), lambda app, sid, body: escalate(app, sid, body)),
    (re.compile(rf"^/api/sessions/{SID_RE}/touch$"), lambda app, sid, body: touch(app, sid, body)),
    (re.compile(rf"^/api/sessions/{SID_RE}/askmestra$"), lambda app, sid, body: ask_mestra(app, sid, body)),
    (re.compile(rf"^/api/sessions/{SID_RE}/report$"), lambda app, sid, body: report(app, sid, body)),
]


MESTRA_FIRST = ("[Pódio] Você acaba de começar. Rode o status, olhe as sessões que esperam o maestro e "
                "termine com o seu resumo para ele (Resolvi / Para você / De olho).")


def mestra_start(app):
    """Abre a sessão da Mestra (slot reservado, papel no prompt de sistema) e dá a ela o primeiro aviso."""
    if app.runner is None:
        raise RunnerError("tmux indisponível neste servidor")
    live = [s for s in app.store.list_sessions() if s.get("slot") == "mestra" and s["state"] != st.ENDED]
    if live or app.runner.exists("mestra"):
        raise RunnerError("A Mestra já está aberta.")
    info = app.runner.create_mestra()
    dia = getattr(app, "dia", None)
    first = MESTRA_FIRST
    if dia is not None:
        dia.mestra_started()
        if dia.last_passagem():
            first = dia.morning_prompt()  # a Mestra nova começa pela nota de passagem e dá o bom dia
    threading.Thread(target=_deliver_initial, args=(app, "mestra", first), daemon=True).start()
    app.mestra.log("maestro", "mestra_start", None, ok=True)
    return HTTPStatus.CREATED, info


def open_task_session(app, prop: dict) -> dict:
    """Abre a sessão de uma task proposta pela Mestra e aprovada pelo maestro, já com o /engineer:start."""
    import unicodedata
    base = unicodedata.normalize("NFKD", prop["title"]).encode("ascii", "ignore").decode().lower()
    base = re.sub(r"[^a-z0-9]+", "-", base).strip("-")[:30].strip("-") or "task"
    live = app.runner.live_slots() or set()
    slot, n = base, 2
    while slot in live or slot.startswith("mestra"):
        slot, n = f"{base[:27]}-{n}", n + 1
    info = app.runner.create(slot)
    threading.Thread(target=_deliver_initial, args=(app, slot, f"/engineer:start {prop['task_id']}"), daemon=True).start()
    return info


def escalate(app, sid: str, body: dict):
    """A Mestra leva uma pendência ao maestro: resumo, opções da sessão, a recomendação dela e o porquê."""
    _session(app, sid)
    opts = body.get("options") or []
    if not isinstance(opts, list) or not all(isinstance(o, str) for o in opts):
        raise RunnerError("options precisa ser uma lista de textos.")
    rec = body.get("recommend")
    esc = app.mestra.escalate(sid, str(body.get("summary") or ""), opts,
                              int(rec) if isinstance(rec, (int, str)) and str(rec).isdigit() else None,
                              str(body.get("why") or ""))
    return HTTPStatus.CREATED, esc


CHECKLIST = ("Confira: onde a sessão está e o que falta; se a task termina neste PR ou tem fase seguinte; achados "
             "colaterais sem card no ClickUp; pendências (doc, aviso a alguém, limpeza); se o PR está pronto para a "
             "esteira; riscos.")
ASK_MODES = {
    "analyze": ("Analise a sessão {slot} ({title}). " + CHECKLIST + " Não aja nela. Entregue no cartão dela: se houver "
                "decisão, `escalate` com o diagnóstico em poucas linhas, os próximos passos como opções e a sua "
                "recomendação; se não houver, `report {slot} --mode analise`."),
    "resolve": ("Resolva a sessão {slot} ({title}) dentro das suas regras. " + CHECKLIST + " Faça o que for rotina; o "
                "que não for, `escalate` com a recomendação. No fim, `report {slot} --mode feito` com o que você fez."),
    "finalize": ("Deixe a sessão {slot} ({title}) pronta para produção. " + CHECKLIST + " Se a task tiver fase "
                 "seguinte ou pendência, resolva ou escale antes. Depois mande abrir o PR (se faltar) e confira o "
                 "pre-pr. NÃO proponha o lote: termine com `report {slot} --mode feito` dizendo \"pronto para a "
                 "esteira: #N\". Quem propõe é a Mestra principal, na ordem da fila que o maestro combinou com ela."),
    "unblock": ("A sessão {slot} ({title}) parece travada. Leia o card, o histórico e o terminal (`pane {slot}`): "
                "descubra por que parou (menu aberto, erro, espera de algo, laço). Se o caminho for rotina, destrave; "
                "se não, `escalate` com a causa e as opções. Registre no cartão com `report {slot} --mode feito`."),
    "summarize": ("Resuma a sessão {slot} ({title}) para o maestro retomar: objetivo, o que foi feito, decisões "
                  "tomadas, o que falta e o próximo passo. Leia o card e o `history`. Não aja nela. Entregue com "
                  "`report {slot} --mode resumo` (curto, em tópicos)."),
}
ASK_LABEL = {"analyze": "analisar", "resolve": "resolver", "finalize": "finalizar", "unblock": "destravar",
             "summarize": "resumir"}


def report(app, sid: str, body: dict):
    """A Mestra deixa uma nota no cartão da sessão (análise sem decisão, resumo, o que fez)."""
    _session(app, sid)
    mode = str(body.get("mode") or "nota")[:20]
    text = str(body.get("text") or "").strip()
    if not text:
        raise RunnerError("A nota está vazia.")
    return HTTPStatus.CREATED, app.mestra.report(sid, mode, text)


def ask_mestra(app, sid: str, body: dict):
    """Botão do cartão (pedido do maestro, 2026-11-28): "pedir para a Mestra analisar/resolver" esta sessão."""
    mode = str(body.get("mode") or "")
    if mode not in ASK_MODES:
        raise RunnerError("Pedido inválido: analisar, resolver, finalizar, destravar ou resumir.")
    s = _session(app, sid)
    if s.get("slot") == "mestra":
        raise RunnerError("Esta já é a Mestra.")
    if app.mestra.paused:
        raise RunnerError("A Mestra está pausada.")
    helpers = getattr(app, "helpers", None)
    m = next((x for x in app.store.list_sessions() if x.get("slot") == "mestra" and x["state"] != st.ENDED), None)
    if not helpers and not m:
        raise RunnerError("A Mestra não está aberta. Inicie a Mestra na tela inicial.")
    title = ((app.get_card(sid) if hasattr(app, "get_card") else None) or {}).get("title") or s.get("slot") or sid[:8]
    msg = f"[Maestro, pelo cartão] " + ASK_MODES[mode].format(slot=s.get("slot") or sid[:8], title=title)
    note = str(body.get("note") or "").strip()
    if note:
        msg += f" Observação do maestro: {note}"
    app.mestra.hand_over(sid, mode, note)
    if helpers:  # uma ajudante isolada por pedido, em paralelo (pedido do maestro, 2026-11-28)
        helpers.enqueue(sid, s.get("slot") or sid[:8], mode, msg.replace("[Maestro, pelo cartão] ", ""))
        return HTTPStatus.ACCEPTED, {"ok": True, "queued": helpers.position(sid)}
    app.runner.type_text("mestra", msg)
    return HTTPStatus.ACCEPTED, {"ok": True}


def touch(app, sid: str, body: dict):
    """A página avisa que o maestro está digitando nesta sessão: começa a janela "sua vez"."""
    _session(app, sid)
    return HTTPStatus.OK, {"ok": True}


def _ask_of(app, sid: str | None) -> str:
    """O pedido atual da sessão (pergunta aberta ou a última resposta): a régua de progresso da insistência."""
    if not sid:
        return ""
    c = (app.get_card(sid) if hasattr(app, "get_card") else None) or {}
    p = c.get("pending") or {}
    qs = ((p.get("tool_input") or {}).get("questions")) or []
    if qs:
        return " ".join(str(q.get("question") or "") for q in qs)
    return str(((c.get("last_answer") or {}).get("text")) or "")


def _chosen_text(card: dict, body: dict) -> str:
    """O que o maestro escolheu, em texto: o texto enviado, ou o rótulo da opção da pergunta aberta."""
    if body.get("text"):
        return str(body["text"])
    qs = (((card.get("pending") or {}).get("tool_input") or {}).get("questions")) or []
    opt = body.get("option")
    if qs and isinstance(opt, int):
        opts = qs[0].get("options") or []
        return str((opts[opt] if 0 <= opt < len(opts) else {}).get("label") or "")
    return ""


def _title_of(app, sid: str | None) -> str:
    c = (app.get_card(sid) if sid and hasattr(app, "get_card") else None) or {}
    return str(c.get("title") or "")


ACTION_OF = {"reply": "reply", "interrupt": "interrupt", "end": "end", "reopen": "reopen", "permission": "permission",
             "answer": "answer", "park": "park", "restart": "restart", "takeover": "takeover", "escalate": "escalate",
             "touch": "touch", "askmestra": "ask_mestra", "report": "report"}


def dispatch(app, path: str, body: dict, actor: str = "maestro"):
    if path == "/api/sessions":
        action, sid, fn = "create", None, lambda a, _sid, b: create(a, b)
    else:
        m = re.fullmatch(rf"/api/sessions/{SID_RE}/([a-z]+)", path)
        route = next(((rx, f) for rx, f in ROUTES if rx.fullmatch(path)), None)
        if not m or not route:
            return HTTPStatus.NOT_FOUND, {"error": "rota não encontrada"}
        action, sid, fn = ACTION_OF.get(m.group(2), m.group(2)), m.group(1), route[1]
    if app.runner is None and action not in ("permission", "park", "escalate", "touch"):
        return HTTPStatus.SERVICE_UNAVAILABLE, {"error": "tmux indisponível neste servidor"}
    mestra = getattr(app, "mestra", None)
    if mestra is None:  # testes antigos sem a Mestra: só o caminho do maestro
        if action in ("escalate", "touch"):
            return HTTPStatus.NOT_FOUND, {"error": "rota não encontrada"}
        return fn(app, sid, body)
    if actor == "mestra":
        if action == "touch":
            raise RunnerError("'touch' é da página do maestro.")
        ledger = getattr(app, "ledger", None)
        try:
            body = mestra.check(action, sid, body, _ask_of(app, sid))
            if action == "restart":
                s = _session(app, sid)
                if s.get("readonly") or not s.get("slot"):
                    # trazer do terminal encerra o claude aberto no terminal do maestro (SIGTERM): é dele
                    raise mestramod.Refused("Esta sessão está aberta no terminal do maestro; trazer para o Pódio é dele.")
        except mestramod.Refused as e:
            mestra.log("mestra", action, sid, ok=False, detail=str(e), title=_title_of(app, sid))
            if ledger:
                ledger.add("refused", sid=sid, title=_title_of(app, sid), action=action, reason=str(e))
            raise RunnerError(str(e)) from None
        card = (app.get_card(sid) if sid and hasattr(app, "get_card") else None) or {}
        status, out = fn(app, sid, body)
        if ledger and action in ("reply", "answer"):
            ledger.add("routine", sid=sid, title=card.get("title"), wait_kind=(card.get("wait_kind") or {}).get("label"),
                       text=str(body.get("text") or body.get("option") or body.get("answers") or "")[:300],
                       waited_s=round(time.time() - (card.get("state_since") or time.time())))
        if ledger and action == "escalate":
            ledger.add("escalation", sid=sid, title=card.get("title"), wait_kind=(card.get("wait_kind") or {}).get("label"),
                       summary=str(body.get("summary") or "")[:600], options=body.get("options") or [],
                       recommend=out.get("recommend") if isinstance(out, dict) else None, why=str(body.get("why") or "")[:400])
        detail = str(body.get("text") or body.get("summary") or body.get("option") or body.get("name") or "")
        if action in ("reply", "answer"):
            mestra.sent(sid, detail)
        mestra.log("mestra", action, sid, ok=True, detail=detail, title=_title_of(app, sid))
        if hasattr(app, "publish_mestra"):
            app.publish_mestra()
        return status, out
    if action in ("escalate", "report"):
        raise RunnerError("Escalar e deixar nota no cartão são da Mestra.")
    esc = next((e for e in mestra.escalations() if e["sid"] == sid), None) if sid else None
    card = (app.get_card(sid) if sid and hasattr(app, "get_card") else None) or {}
    status, out = fn(app, sid, body)
    ledger = getattr(app, "ledger", None)
    if ledger and sid and card.get("slot") == "mestra" and action == "reply":
        ledger.add("correction", text=str(body.get("text") or "")[:1500])  # o maestro falou direto com a Mestra
    if ledger and esc and action in ("reply", "answer"):
        chosen = _chosen_text(card, body)
        idx = ledgermod.match_option(esc.get("options") or [], chosen)
        ledger.add("decision", sid=sid, title=card.get("title"), wait_kind=(card.get("wait_kind") or {}).get("label"),
                   recommend=esc.get("recommend"), chosen=idx, chosen_text=chosen[:300],
                   agreed=(idx == esc.get("recommend")) if idx is not None and esc.get("recommend") is not None else None,
                   response_s=round(time.time() - esc["ts"]))
    if action == "ask_mestra":  # o maestro passou a sessão à Mestra: sem janela "sua vez", escalada segue aberta
        mestra.log(actor, "ask_mestra", sid, ok=True, detail=str(body.get("mode")), title=_title_of(app, sid))
        if hasattr(app, "publish_mestra"):
            app.publish_mestra()
        return status, out
    if sid:  # o maestro mexeu: janela "sua vez", e a sessão volta à Mestra se estava fora; a escalada se resolve
        mestra.touch(sid)
        if action != "touch":
            mestra.resolve(sid)
            mestra.log(actor, action, sid, ok=True, title=_title_of(app, sid))
            if hasattr(app, "publish_mestra"):
                app.publish_mestra()
    return status, out
