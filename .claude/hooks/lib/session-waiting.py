"""session-waiting.py: o registro «esta sessão espera uma pessoa» (KG-vps-543). Chamado por ../session-waiting.sh.

Lê o payload do hook no stdin e grava ${ONION_SESSION_WAIT_DIR:-$XDG_STATE_HOME/onion/session-waiting}/<session_id>.json:
  {"v": 1, "session_id": "...", "waiting": true, "reason": "permission", "since": "...Z", "written_at": "...Z",
   "waits": {"main": {"reason": "permission", "since": "...Z"}}}
`reason` é uma lista fechada: permission, question, idle_input. Do payload só saem o id da sessão, o nome do evento, o
nome da ferramenta (comparado, nunca gravado), o tipo do aviso e o agent_id (gravado como hash).

`waits` separa a conversa principal de cada subagente: o lote de ferramentas de um subagente termina enquanto a sessão
ainda espera a resposta da pergunta, e não pode apagar essa espera.

Não há evento para «a pessoa aprovou»: a espera de permissão só some quando o lote de ferramentas termina. Quem lê
confere com o `claude agents --json`. O registro de uma sessão que caiu fica no disco, e quem lê só olha sessão viva. A
cada gravação saem os registros sem escrita há mais de 7 dias, só os desta pasta com nome <uuid>.json. A sessão viva que
não muda de estado por 7 dias perde o dela: volta no próximo evento, e até lá só falta o desde quando.
"""
import datetime
import fcntl
import hashlib
import json
import os
import re
import stat
import sys
import time

SID_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9-]{0,63}")
NOTICES = {"permission_prompt": "permission", "idle_prompt": "idle_input",
           "elicitation_dialog": "question", "elicitation_url_dialog": "question"}
CLEARS = ("PostToolBatch", "UserPromptSubmit", "Stop", "StopFailure", "Interrupt", "SubagentStop")
LOCK_WAIT_S = 1.5
RECORD_RE = re.compile(r"[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}\.json")
KEEP_S = 7 * 86400


def state_dir():
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.environ.get("ONION_SESSION_WAIT_DIR") or os.path.join(base, "onion", "session-waiting")


def next_waits(waits, event, now):
    """As esperas depois do evento."""
    name, scope = event.get("hook_event_name"), "main"
    if event.get("agent_id"):
        scope = "agent-" + hashlib.sha256(str(event["agent_id"]).encode("utf-8")).hexdigest()[:12]
    reason = None
    if name == "SessionStart":
        return waits if event.get("source") == "compact" else {}
    if name in CLEARS:
        return {k: v for k, v in waits.items() if k != scope}
    if name in ("PreToolUse", "PermissionRequest"):
        if event.get("tool_name") == "AskUserQuestion":
            reason = "question"
        elif name == "PermissionRequest":
            reason = "permission"
    elif name == "Notification":
        reason = NOTICES.get(event.get("notification_type"))
        # o aviso chega segundos depois do pedido e pode vir sem agent_id: a espera já registrada vale mais
        if any(w["reason"] != "idle_input" for w in waits.values()):
            reason = None
    if reason is None or (waits.get(scope) or {}).get("reason") == reason:
        return waits
    return {**waits, scope: {"reason": reason, "since": now}}


def prune(folder, keep):
    """Apaga os registros velhos. Só arquivo comum: atalho e pasta com nome de registro ficam."""
    for name in os.listdir(folder):
        path = os.path.join(folder, name)
        if name == keep or not RECORD_RE.fullmatch(name):
            continue
        try:
            st = os.lstat(path)
            if stat.S_ISREG(st.st_mode) and time.time() - st.st_mtime > KEEP_S:
                os.unlink(path)
        except OSError:
            continue


def main():
    event = json.load(sys.stdin)
    sid = event.get("session_id")
    if not isinstance(sid, str) or not SID_RE.fullmatch(sid):
        return
    folder = state_dir()
    os.makedirs(folder, mode=0o700, exist_ok=True)
    path, tmp = os.path.join(folder, sid + ".json"), os.path.join(folder, "." + sid + ".tmp")
    os.umask(0o077)
    with open(os.path.join(folder, ".lock"), "a") as lock:
        deadline = time.monotonic() + LOCK_WAIT_S
        while True:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except OSError:
                if time.monotonic() > deadline:
                    return
                time.sleep(0.02)
        if event.get("hook_event_name") == "SessionEnd":
            for p in (path, tmp):
                if os.path.exists(p):
                    os.unlink(p)
            return
        try:
            with open(path, encoding="utf-8") as fh:
                waits = json.load(fh)["waits"]
            known = all(w["reason"] and w["since"] for w in waits.values())
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            waits, known = {}, False   # ausente ou torto: recomeça e regrava
        now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        after = next_waits(waits if known else {}, event, now)
        if known and after == waits:
            return
        # permissão e pergunta antes da ociosidade; entre iguais, a mais antiga
        top = min(after.values(), key=lambda w: (w["reason"] == "idle_input", w["since"]), default=None)
        record = {"v": 1, "session_id": sid, "waiting": top is not None, "reason": top and top["reason"],
                  "since": top and top["since"], "written_at": now, "waits": after}
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump(record, fh)
        os.replace(tmp, path)
        prune(folder, sid + ".json")


if __name__ == "__main__":
    main()
