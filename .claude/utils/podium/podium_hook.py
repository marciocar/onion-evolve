"""Hook único do Pódio: `python3 -I podium_hook.py --state-dir <dir> <Evento>`.

Lê o JSON que o Claude Code manda no stdin e grava um registro no spool. Regras:
- fail-open: qualquer erro vai para hook-errors.log e o processo sai 0, sem travar a sessão;
- nunca escreve no stdout (no UserPromptSubmit, a saída entraria no contexto da sessão).
  A exceção é o PermissionRequest: espera a decisão da página e a devolve por stdout.

PermissionRequest (medido no spike, RFC-0006 §10.1): o menu do terminal aparece EM PARALELO e vale
quem responder primeiro. O hook espera `responses/<request_id>.json` e sai sem decidir se o teto
vencer, se a sessão andar (o maestro respondeu no tmux) ou se a sessão acabar. O AskUserQuestion
também passa por aqui, mas a página o responde por tecla: o hook só registra e sai.
"""
from __future__ import annotations

import json
import os
import sys
sys.dont_write_bytecode = True  # rodar o Pódio não suja a árvore do repositório com __pycache__
import time
import traceback
import uuid
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import spool  # noqa: E402

MAX_FIELD_BYTES = 8 * 1024
PERMISSION_WAIT_S = 600
POLL_S = 0.5
RESPONSES_DIR = "responses"
QUESTION_TOOL = "AskUserQuestion"
# Provam que o pedido já foi resolvido por outro caminho (o tmux, por exemplo). Outro PermissionRequest
# ou o PostToolUse de OUTRA ferramenta não provam nada (ferramentas em paralelo).
TURN_MOVED_ON = ("Stop", "SessionEnd", "UserPromptSubmit")
TOOL_DONE = ("PostToolUse", "PostToolUseFailure")
HEAD_CHARS = 2000
TRIM_FIELDS = ("tool_input", "tool_response")
RECORD_VERSION = 1


def _trim(value):
    """Corta campos grandes: o cartão lê o transcript para o conteúdo completo."""
    try:
        blob = json.dumps(value, ensure_ascii=False)
    except (TypeError, ValueError):
        blob = str(value)
    size = len(blob.encode("utf-8"))
    if size <= MAX_FIELD_BYTES:
        return value
    return {"_truncated": True, "_bytes": size, "_head": blob[:HEAD_CHARS]}


def build_record(event: str, raw: str, env: dict) -> dict:
    try:
        data = json.loads(raw) if raw.strip() else {}
    except ValueError:
        data = {"_unparsed": raw[:HEAD_CHARS]}
    if not isinstance(data, dict):
        data = {"_unparsed": str(data)[:HEAD_CHARS]}
    for key in TRIM_FIELDS:
        if key in data:
            data[key] = _trim(data[key])
    return {
        "v": RECORD_VERSION,
        "event": event,
        "ts": time.time(),
        "slot": env.get("PODIUM_SLOT") or None,
        "ppid": os.getppid(),
        "data": data,
    }


def _parse_args(argv: list[str]) -> tuple[Path, str]:
    state = None
    rest = []
    it = iter(argv)
    for a in it:
        if a == "--state-dir":
            state = next(it, None)
        else:
            rest.append(a)
    if not state or len(rest) != 1:
        raise ValueError(f"usage: podium_hook.py --state-dir <dir> <Event> (got {argv!r})")
    return Path(state), rest[0]


def _log_error(state_dir: Path | None, msg: str) -> None:
    target = (state_dir / "hook-errors.log") if state_dir else Path.home() / ".podium-hook-errors.log"
    try:
        with open(target, "a", encoding="utf-8") as f:
            f.write(f"{time.strftime('%Y-%m-%dT%H:%M:%S')} {msg}\n")
    except OSError:
        pass


SERVER_CHECK_S = 10


def server_alive(state_dir: Path) -> bool:
    """Sem servidor do Pódio no ar, ninguém responde pela página: não vale esperar."""
    try:
        pid = int(json.loads((state_dir / "server.json").read_text())["pid"])
        os.kill(pid, 0)
    except PermissionError:
        return True
    except (OSError, ValueError, KeyError, TypeError):
        return False
    return True


def decision_output(resp: dict) -> str | None:
    behavior = resp.get("behavior")
    if behavior not in ("allow", "deny"):
        return None
    dec = {"behavior": behavior}
    if behavior == "deny" and isinstance(resp.get("message"), str) and resp["message"].strip():
        dec["message"] = resp["message"].strip()[:4000]
    return json.dumps({"hookSpecificOutput": {"hookEventName": "PermissionRequest", "decision": dec}})


def wait_decision(state_dir: Path, record: dict, wait_s: float = PERMISSION_WAIT_S, poll_s: float = POLL_S) -> str | None:
    """Espera a resposta da página. Devolve o JSON de decisão, ou None (o menu do terminal resolve)."""
    rid = record["request_id"]
    mine = record.get("data") or {}
    sid = mine.get("session_id")
    resp_path = state_dir / RESPONSES_DIR / f"{rid}.json"
    offset = spool.spool_path(state_dir).stat().st_size  # só o que vier DEPOIS do pedido
    end = time.time() + wait_s
    next_check = time.time() + SERVER_CHECK_S
    while time.time() < end:
        if time.time() >= next_check:
            if not server_alive(state_dir):
                return None
            next_check = time.time() + SERVER_CHECK_S
        if resp_path.exists():
            try:
                resp = json.loads(resp_path.read_text())
            except ValueError:
                resp = {}
            try:
                resp_path.unlink()
            except OSError:
                pass
            return decision_output(resp)
        records, offset, _ = spool.read_from(state_dir, offset)
        for r in records:
            d = r.get("data") or {}
            if d.get("session_id") != sid:
                continue
            if r.get("event") in TURN_MOVED_ON:
                return None
            if (r.get("event") in TOOL_DONE and d.get("tool_name") == mine.get("tool_name")
                    and d.get("tool_input") == mine.get("tool_input")):
                return None
        time.sleep(poll_s)
    return None


def _mestra_veto(data: dict, raw: str) -> None:
    """Na sessão da Mestra, o veto do que contornaria o servidor (mestra_guard). Aqui falha FECHADO: um
    erro ao julgar vira "deny", porque a regra existe justamente para o caso que ninguém previu."""
    try:
        import mestra_guard
        full = json.loads(raw) if raw.strip() else {}
        reason = mestra_guard.judge(str(full.get("tool_name") or ""), full.get("tool_input") or {})
    except Exception as e:  # noqa: BLE001
        reason = f"o veto da Mestra não conseguiu julgar ({e.__class__.__name__}); fechado por segurança"
    if reason:
        sys.stdout.write(json.dumps({"hookSpecificOutput": {
            "hookEventName": "PreToolUse", "permissionDecision": "deny",
            "permissionDecisionReason": "Pódio: " + reason}}, ensure_ascii=False))
        sys.stdout.flush()


def _code_veto(raw: str, state_dir: Path) -> None:
    """Em toda sessão atendida: o código e o estado do Pódio não se gravam de dentro dela (code_guard).
    Falha ABERTA, como o resto do hook: um erro ao julgar não pode travar o trabalho da sessão."""
    try:
        import code_guard
        full = json.loads(raw) if raw.strip() else {}
        reason = code_guard.judge(str(full.get("tool_name") or ""), full.get("tool_input") or {},
                                  full.get("cwd"), state_dir)
    except Exception:  # noqa: BLE001
        _log_error(state_dir, "code_guard: " + traceback.format_exc().replace("\n", " | "))
        return
    if reason:
        sys.stdout.write(json.dumps({"hookSpecificOutput": {
            "hookEventName": "PreToolUse", "permissionDecision": "deny",
            "permissionDecisionReason": "Pódio: " + reason}}, ensure_ascii=False))
        sys.stdout.flush()


def main(argv: list[str]) -> int:
    state_dir = None
    try:
        state_dir, event = _parse_args(argv)
        raw = sys.stdin.read()
        if not state_dir.is_dir():
            state_dir.mkdir(parents=True, exist_ok=True)
            os.chmod(state_dir, 0o700)
        record = build_record(event, raw, dict(os.environ))
        waits = (event == "PermissionRequest" and record["data"].get("tool_name") != QUESTION_TOOL
                 and server_alive(state_dir))
        if event == "PermissionRequest":
            record["request_id"] = uuid.uuid4().hex
        spool.append(state_dir, record)
        if event == "PreToolUse" and os.environ.get("PODIUM_SLOT", "").startswith("mestra"):  # e as ajudantes
            _mestra_veto(record["data"], raw)
        elif event == "PreToolUse":
            _code_veto(raw, state_dir)
        if waits:
            out = wait_decision(state_dir, record)
            if out:
                sys.stdout.write(out)
                sys.stdout.flush()
    except Exception:  # fail-open: a sessão nunca paga por um erro do Pódio
        _log_error(state_dir, traceback.format_exc().replace("\n", " | "))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
