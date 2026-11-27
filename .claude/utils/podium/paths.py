"""Resolução de caminhos do Pódio: raiz do repo, diretório de estado e código."""
from __future__ import annotations

import os
import subprocess
from pathlib import Path

# Onde o estado de execução vive dentro do repo atendido (nunca versionado).
STATE_SUBDIR = Path(".claude") / "podium"
# Onde o código do Pódio é exposto dentro do repo atendido (link simbólico para este diretório).
LINK_SUBDIR = Path(".claude") / "utils" / "podium"

CODE_DIR = Path(__file__).resolve().parent


def repo_root(start: Path | None = None) -> Path | None:
    """Raiz git a partir de `start` (padrão: cwd). Devolve None fora de um repo."""
    start = Path(start or Path.cwd()).resolve()
    try:
        out = subprocess.run(
            ["git", "-C", str(start), "rev-parse", "--show-toplevel"],
            capture_output=True, text=True, timeout=5, check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        out = None
    if out is not None and out.returncode == 0 and out.stdout.strip():
        return Path(out.stdout.strip())
    # Fallback sem git: sobe até achar um .git.
    for p in (start, *start.parents):
        if (p / ".git").exists():
            return p
    return None


def state_dir(repo: Path, create: bool = True) -> Path:
    """Diretório de estado do repo (`<repo>/.claude/podium`), criado com permissão 0700."""
    d = Path(repo) / STATE_SUBDIR
    if create:
        d.mkdir(parents=True, exist_ok=True)
        os.chmod(d, 0o700)
    return d
