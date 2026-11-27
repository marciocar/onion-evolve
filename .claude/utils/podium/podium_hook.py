"""Hook único do Pódio: `python3 -I podium_hook.py --state-dir <dir> <Evento>`.

Lê o JSON que o Claude Code manda no stdin e grava um registro no spool. Regras:
- fail-open: qualquer erro vai para hook-errors.log e o processo sai 0, sem travar a sessão;
- nunca escreve no stdout (no UserPromptSubmit, a saída entraria no contexto da sessão).
  A exceção futura é o PermissionRequest (fase 7), que devolve a decisão por stdout.
"""
from __future__ import annotations

import json
import os
import sys
import time
import traceback
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import spool  # noqa: E402

MAX_FIELD_BYTES = 8 * 1024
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


def main(argv: list[str]) -> int:
    state_dir = None
    try:
        state_dir, event = _parse_args(argv)
        raw = sys.stdin.read()
        if not state_dir.is_dir():
            state_dir.mkdir(parents=True, exist_ok=True)
            os.chmod(state_dir, 0o700)
        spool.append(state_dir, build_record(event, raw, dict(os.environ)))
    except Exception:  # fail-open: a sessão nunca paga por um erro do Pódio
        _log_error(state_dir, traceback.format_exc().replace("\n", " | "))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
