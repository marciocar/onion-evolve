"""Catálogo de comandos para o autocomplete ao digitar `/` na página.

Fontes, na ordem em que aparecem empatadas: comandos e skills do repo, do usuário (~/.claude) e os
nativos do Claude Code. O nome de um comando vem do caminho (`engineer/work.md` → `engineer:work`),
não do `name:` do frontmatter, porque é assim que o Claude Code o invoca.
"""
from __future__ import annotations

import os
import re
import time
from pathlib import Path

MAX_DESC = 160
CACHE_TTL_S = 30

# Nativos do Claude Code. `menu=True`: abre um menu no terminal, que a página não desenha.
BUILTINS = [
    ("clear", "Limpa a conversa e começa do zero", False),
    ("compact", "Resume a conversa para liberar contexto", False),
    ("context", "Mostra o uso de contexto", False),
    ("cost", "Mostra o custo e o uso da sessão", False),
    ("effort", "Ajusta o esforço de raciocínio", True),
    ("model", "Troca o modelo", True),
    ("exit", "Encerra a sessão", False),
    ("help", "Ajuda do Claude Code", False),
    ("memory", "Edita a memória (CLAUDE.md)", True),
    ("mcp", "Gerencia servidores MCP", True),
    ("agents", "Gerencia agentes", True),
    ("hooks", "Mostra os hooks configurados", True),
    ("permissions", "Gerencia permissões", True),
    ("config", "Abre as configurações", True),
    ("status", "Mostra o estado da sessão", True),
    ("resume", "Retoma outra conversa", True),
    ("init", "Gera um CLAUDE.md para o projeto", False),
    ("review", "Revisa um pull request", False),
]

FRONT_RE = re.compile(r"\A---\s*\n(.*?)\n---\s*(?:\n|\Z)", re.S)


def parse_frontmatter(text: str) -> dict:
    """YAML mínimo: chaves de 1º nível, valores simples ou blocos `|`/`>`. Basta para o catálogo."""
    m = FRONT_RE.match(text)
    if not m:
        return {}
    out: dict[str, str] = {}
    lines = m.group(1).splitlines()
    i = 0
    while i < len(lines):
        km = re.match(r"^([A-Za-z_][\w-]*)\s*:\s*(.*)$", lines[i])
        i += 1
        if not km:
            continue
        key, val = km.group(1), km.group(2).strip()
        if val in ("|", ">", "|-", ">-", "|+", ">+"):
            block = []
            while i < len(lines) and (lines[i].startswith((" ", "\t")) or not lines[i].strip()):
                block.append(lines[i].strip())
                i += 1
            val = " ".join(b for b in block if b)
        elif len(val) >= 2 and val[0] == val[-1] and val[0] in "\"'":
            val = val[1:-1]
        out[key] = val
    return out


def _clip(text: str | None) -> str:
    text = " ".join((text or "").split())
    return text if len(text) <= MAX_DESC else text[: MAX_DESC - 1] + "…"


def _read_head(path: Path) -> str:
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            return f.read(16 * 1024)
    except OSError:
        return ""


def scan_commands(root: Path, source: str) -> list[dict]:
    base = Path(root) / "commands"
    out = []
    if not base.is_dir():
        return out
    for path in sorted(base.rglob("*.md")):
        rel = path.relative_to(base).with_suffix("")
        name = ":".join(rel.parts)
        if rel.name.upper() == "README" or rel.parts[0] == "common":
            continue
        fm = parse_frontmatter(_read_head(path))
        out.append({"name": name, "description": _clip(fm.get("description")),
                    "hint": fm.get("argument-hint") or "", "source": source, "menu": False})
    return out


def scan_skills(root: Path, source: str) -> list[dict]:
    base = Path(root) / "skills"
    out = []
    if not base.is_dir():
        return out
    for path in sorted(base.glob("*/SKILL.md")):
        fm = parse_frontmatter(_read_head(path))
        if str(fm.get("user-invocable", "true")).lower() == "false":
            continue
        out.append({"name": fm.get("name") or path.parent.name, "description": _clip(fm.get("description")),
                    "hint": fm.get("argument-hint") or "", "source": source, "menu": False})
    return out


def discover(repo: Path, home: Path | None = None) -> list[dict]:
    home = Path(home or os.path.expanduser("~")) / ".claude"
    seen: set[str] = set()
    result = []
    groups = [scan_commands(Path(repo) / ".claude", "projeto"), scan_skills(Path(repo) / ".claude", "projeto"),
              scan_commands(home, "usuário"), scan_skills(home, "usuário"),
              [{"name": n, "description": d, "hint": "", "source": "nativo", "menu": m} for n, d, m in BUILTINS]]
    for group in groups:
        for c in group:
            if c["name"] not in seen:  # o do projeto vence o do usuário, que vence o nativo (como no Claude Code)
                seen.add(c["name"])
                result.append(c)
    return result


class Catalog:
    def __init__(self, repo: Path, home: Path | None = None):
        self.repo = Path(repo)
        self.home = home
        self._at = 0.0
        self._items: list[dict] = []

    def get(self, now: float | None = None) -> list[dict]:
        now = time.time() if now is None else now
        if now - self._at > CACHE_TTL_S or not self._items:
            self._items = discover(self.repo, self.home)
            self._at = now
        return self._items
