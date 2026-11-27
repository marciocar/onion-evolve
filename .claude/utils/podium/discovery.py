"""Descoberta das sessões abertas FORA do Pódio (no terminal), sem depender de hook.

Pedido do maestro (2026-11-28): ao abrir o Pódio, as sessões já ativas tinham de aparecer. Elas foram
abertas antes da instalação e o Claude Code só carrega hooks no início da sessão. O Onion do repo já
mantém um farol por sessão viva (`.claude/beacons/<id>.beacon`: session_id, owner_pid); o transcript
fica em `~/.claude/projects/<cwd codificado>/<id>.jsonl`. O estado vem do fim do transcript.
"""
from __future__ import annotations

import os
import re
from pathlib import Path

BEACON_DIR = Path(".claude") / "beacons"


def parse_beacon(text: str) -> dict:
    out = {}
    for line in text.splitlines():
        if ":" in line:
            k, v = line.split(":", 1)
            out[k.strip()] = v.strip()
    return out


def pid_alive(pid) -> bool:
    """Vivo e não zumbi (um processo morto que o pai ainda não recolheu não conta)."""
    try:
        os.kill(int(pid), 0)
    except PermissionError:
        return True
    except (OSError, ValueError, TypeError):
        return False
    try:
        stat = Path(f"/proc/{int(pid)}/stat").read_text()
        return stat[stat.rindex(")") + 2] != "Z"
    except (OSError, ValueError, IndexError):
        return True


def transcript_path(cwd: Path, session_id: str, home: Path | None = None) -> Path | None:
    """Pasta do projeto: o Claude Code troca tudo o que não é letra ou número por '-' (medido)."""
    projects = Path(home or os.path.expanduser("~")) / ".claude" / "projects"
    direct = projects / re.sub(r"[^A-Za-z0-9]", "-", str(cwd)) / f"{session_id}.jsonl"
    if direct.is_file():
        return direct
    found = sorted(projects.glob(f"*/{session_id}.jsonl"))
    return found[0] if found else None


def is_claude_of(pid: int, repo: Path) -> bool:
    """O pid é mesmo um `claude` rodando neste repo (ou numa worktree irmã)? Guarda contra pid reciclado."""
    try:
        comm = Path(f"/proc/{int(pid)}/comm").read_text().strip()
        cwd = Path(os.readlink(f"/proc/{int(pid)}/cwd"))
    except (OSError, ValueError):
        return False
    repo = Path(repo).resolve()
    return comm == "claude" and (cwd == repo or cwd.name.startswith(repo.name + "-") and cwd.parent == repo.parent)


def scan(repo: Path, home: Path | None = None) -> list[dict]:
    """Sessões vivas pelo farol: [{session_id, pid, transcript_path, cwd}]."""
    out = []
    d = Path(repo) / BEACON_DIR
    if not d.is_dir():
        return out
    for f in sorted(d.glob("*.beacon")):
        try:
            b = parse_beacon(f.read_text(errors="replace"))
        except OSError:
            continue
        sid, pid = b.get("session_id"), b.get("owner_pid")
        if not sid or not re.fullmatch(r"[A-Za-z0-9-]{8,64}", sid) or not pid_alive(pid):
            continue
        cwd = Path(b.get("worktree") or repo)
        tp = transcript_path(cwd, sid, home) or transcript_path(Path(repo), sid, home)
        if tp:
            out.append({"session_id": sid, "pid": int(pid), "transcript_path": str(tp), "cwd": str(cwd)})
    return out
