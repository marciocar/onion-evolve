"""Branch e mudanças da worktree em que a sessão trabalha (git por lista de argumentos, com teto)."""
from __future__ import annotations

import os
import subprocess
import time
from collections import Counter
from pathlib import Path

GIT_TIMEOUT_S = 3
CACHE_TTL_S = 15

_cache: dict[str, tuple[float, dict | None]] = {}
_toplevel_cache: dict[str, str | None] = {}


def _git(cwd: str, *args: str) -> str | None:
    try:
        out = subprocess.run(["git", "-C", cwd, *args], capture_output=True, text=True,
                             timeout=GIT_TIMEOUT_S, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return out.stdout if out.returncode == 0 else None


def toplevel(path: str) -> str | None:
    d = path if os.path.isdir(path) else os.path.dirname(path)
    while d and not os.path.isdir(d):
        d = os.path.dirname(d)
    if not d:
        return None
    if d not in _toplevel_cache:
        out = _git(d, "rev-parse", "--show-toplevel")
        _toplevel_cache[d] = out.strip() if out else None
    return _toplevel_cache[d]


def pick_worktree(worklog_worktree: str | None, edited_files: list[str], fallback: str | None,
                  slot_worktree: str | None = None) -> str | None:
    """Worktree do worklog, senão a criada pelo Pódio para o slot, senão a raiz git mais frequente
    entre os arquivos editados, senão o cwd."""
    for cand in (worklog_worktree, slot_worktree):
        if cand:
            p = os.path.expanduser(cand)
            if os.path.isdir(p):
                return p
    roots = Counter(r for r in (toplevel(f) for f in edited_files if os.path.isabs(f)) if r)
    if roots:
        return roots.most_common(1)[0][0]
    return fallback


def info(worktree: str | None, now: float | None = None) -> dict | None:
    if not worktree or not os.path.isdir(worktree):
        return None
    now = time.time() if now is None else now
    hit = _cache.get(worktree)
    if hit and now - hit[0] < CACHE_TTL_S:
        return hit[1]
    branch = _git(worktree, "branch", "--show-current")
    if branch is None:
        result = None
    else:
        status = _git(worktree, "status", "--porcelain=v1") or ""
        short = (_git(worktree, "diff", "--shortstat", "HEAD") or "").strip()
        result = {
            "worktree": worktree,
            "branch": branch.strip() or "(HEAD destacado)",
            "changed_files": sum(1 for ln in status.splitlines() if ln.strip()),
            "shortstat": short or None,
        }
    _cache[worktree] = (now, result)
    return result
