"""Instala e remove os hooks do Pódio no `<repo>/.claude/settings.local.json`.

Nunca toca o `settings.json` (que vem do Onion e é atualizado por merge 3-way). As entradas do
Pódio são reconhecidas pelo caminho do comando (`/podium/podium_hook.py`), sem campo extra.
"""
from __future__ import annotations

import copy
import json
import os
import shlex
import tempfile
import time
from pathlib import Path

import paths

MARK = "/podium/podium_hook.py"
EXCLUDE_LINE = "/.claude/podium/"
SETTINGS_NAME = "settings.local.json"

# (evento, matcher, timeout em segundos). O PermissionRequest vai esperar a página na fase 7.
EVENTS = [
    ("SessionStart", None, 10),
    ("SessionEnd", None, 10),
    ("UserPromptSubmit", None, 10),
    ("Stop", None, 10),
    ("Notification", None, 10),
    ("PreToolUse", "*", 10),
    ("PostToolUse", "*", 10),
    ("PermissionRequest", "*", 660),
]


class InstallError(Exception):
    pass


HOOK_SCRIPT = paths.CODE_DIR / "podium_hook.py"


def build_command(state_dir: Path, event: str, script: Path = HOOK_SCRIPT) -> str:
    """Caminho absoluto real do script, e saída 0 SEMPRE.

    Achado na revisão do maestro (2026-11-27): com `$CLAUDE_PROJECT_DIR/.claude/utils/podium/...`, um
    script ausente (worktree nova, link apagado) faz o python3 sair com 2, e código 2 em PreToolUse ou
    UserPromptSubmit BLOQUEIA a ação no Claude Code. O `|| true` só mexe no código de saída: o stdout
    do PermissionRequest (a decisão) passa igual."""
    s = shlex.quote(str(script))
    return f"[ -f {s} ] && python3 -I {s} --state-dir {shlex.quote(str(state_dir))} {event} || true"


def _is_ours(hook: dict) -> bool:
    return isinstance(hook, dict) and MARK in str(hook.get("command", ""))


def strip(settings: dict) -> dict:
    """Remove só as entradas do Pódio; limpa grupos e eventos que ficarem vazios."""
    out = copy.deepcopy(settings)
    hooks = out.get("hooks")
    if not isinstance(hooks, dict):
        return out
    for event in list(hooks):
        groups = hooks[event]
        if not isinstance(groups, list):
            continue
        kept = []
        for group in groups:
            if not isinstance(group, dict) or not isinstance(group.get("hooks"), list):
                kept.append(group)
                continue
            inner = [h for h in group["hooks"] if not _is_ours(h)]
            if inner:
                kept.append({**group, "hooks": inner})
            elif not any(_is_ours(h) for h in group["hooks"]):
                kept.append(group)
        if kept:
            hooks[event] = kept
        else:
            del hooks[event]
    if not hooks:
        del out["hooks"]
    return out


def merge(settings: dict, state_dir: Path) -> dict:
    out = strip(settings)
    hooks = out.setdefault("hooks", {})
    for event, matcher, timeout in EVENTS:
        group: dict = {"hooks": [{"type": "command", "command": build_command(state_dir, event), "timeout": timeout}]}
        if matcher is not None:
            group = {"matcher": matcher, **group}
        hooks.setdefault(event, []).append(group)
    return out


def _load(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8") or "{}")
    except ValueError as e:
        raise InstallError(f"{path} não é JSON válido; nada foi alterado ({e})") from e
    if not isinstance(data, dict):
        raise InstallError(f"{path} não é um objeto JSON; nada foi alterado")
    return data


def _write_atomic(path: Path, data: dict) -> None:
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=".podium-", suffix=".json")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2, ensure_ascii=False)
            f.write("\n")
        os.replace(tmp, path)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


def _backup(path: Path) -> Path | None:
    if not path.exists():
        return None
    bak = path.with_name(f"{path.name}.podium-bak-{time.strftime('%Y%m%dT%H%M%S')}")
    bak.write_bytes(path.read_bytes())
    return bak


def ensure_link(repo: Path) -> str:
    """Expõe o código em `<repo>/.claude/utils/podium` (link para este diretório)."""
    link = Path(repo) / paths.LINK_SUBDIR
    target = paths.CODE_DIR
    if link.is_symlink():
        if link.resolve() == target:
            return "link já existe"
        raise InstallError(f"{link} já aponta para {os.readlink(link)}; remova antes de instalar")
    if link.exists():
        if link.resolve() == target:
            return "código já está no lugar"
        raise InstallError(f"{link} já existe e não é o Pódio; nada foi alterado")
    link.parent.mkdir(parents=True, exist_ok=True)
    link.symlink_to(target, target_is_directory=True)
    return f"link criado: {link} -> {target}"


def _git(repo: Path, *args: str) -> str | None:
    import subprocess
    try:
        r = subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return r.stdout if r.returncode == 0 else None


def state_ignored(repo: Path) -> bool:
    """O estado do Pódio (token, spool com prompts, banco, imagens) não pode entrar no git."""
    return _git(repo, "check-ignore", "-q", ".claude/podium/spool.jsonl") is not None


def state_tracked(repo: Path) -> list[str]:
    out = _git(repo, "ls-files", "--", ".claude/podium")
    return [ln for ln in (out or "").splitlines() if ln.strip()]


def ensure_excluded(repo: Path) -> str:
    """Põe o estado no `.git/info/exclude` (local; não mexe no .gitignore do repo)."""
    if state_ignored(repo):
        return "estado do Pódio já ignorado pelo git"
    rel = (_git(repo, "rev-parse", "--git-path", "info/exclude") or "").strip()
    if not rel:
        raise InstallError("não consegui achar o .git/info/exclude; nada foi alterado")
    path = Path(rel) if Path(rel).is_absolute() else Path(repo) / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    text = path.read_text() if path.exists() else ""
    if EXCLUDE_LINE not in text.splitlines():
        with open(path, "a") as f:
            f.write(("" if text.endswith("\n") or not text else "\n") + "# Pódio: estado local (token, prompts, imagens)\n" + EXCLUDE_LINE + "\n")
    return f"estado do Pódio ignorado pelo git ({path})"


def preview(repo: Path) -> str:
    """Diff do settings.local.json que o install gravaria (nada é escrito)."""
    import difflib
    repo = Path(repo).resolve()
    settings_path = repo / ".claude" / SETTINGS_NAME
    current = _load(settings_path)
    new = merge(current, repo / paths.STATE_SUBDIR)
    dump = lambda d: (json.dumps(d, indent=2, ensure_ascii=False) + "\n").splitlines(keepends=True)
    diff = "".join(difflib.unified_diff(dump(current) if settings_path.exists() else [], dump(new),
                                        fromfile=f"{settings_path} (atual)", tofile=f"{settings_path} (com o Pódio)"))
    return diff or "nenhuma mudança: os hooks já estão instalados\n"


def hook_scripts(repo: Path) -> list[str]:
    """Scripts que os hooks instalados chamam (para o doctor conferir que existem)."""
    import re as _re
    data = _load(Path(repo) / ".claude" / SETTINGS_NAME)
    out = set()
    for groups in (data.get("hooks") or {}).values():
        for g in groups if isinstance(groups, list) else []:
            for h in (g.get("hooks") or []) if isinstance(g, dict) else []:
                cmd = str((h or {}).get("command", ""))
                if MARK in cmd:
                    m = _re.search(r"python3 -I (\S+)", cmd)
                    if m:
                        out.add(shlex.split(m.group(1))[0])
    return sorted(out)


def install(repo: Path) -> list[str]:
    repo = Path(repo).resolve()
    msgs = [ensure_excluded(repo)]
    tracked = state_tracked(repo)
    if tracked:
        msgs.append(f"ATENÇÃO: {len(tracked)} arquivo(s) do estado já estão no git; rode: "
                    f"git -C {repo} rm -r --cached .claude/podium")
    sdir = paths.state_dir(repo)
    settings_path = repo / ".claude" / SETTINGS_NAME
    current = _load(settings_path)
    new = merge(current, sdir)
    if new == current:
        msgs.append("hooks já instalados; nada mudou")
        return msgs
    bak = _backup(settings_path)
    _write_atomic(settings_path, new)
    msgs.append(f"hooks instalados em {settings_path}" + (f" (backup: {bak.name})" if bak else ""))
    msgs.append(f"estado em {sdir}")
    msgs.append("sessões já abertas só passam a enviar eventos depois de reabertas")
    return msgs


def uninstall(repo: Path) -> list[str]:
    repo = Path(repo).resolve()
    msgs = []
    settings_path = repo / ".claude" / SETTINGS_NAME
    current = _load(settings_path)
    new = strip(current)
    if new != current:
        bak = _backup(settings_path)
        _write_atomic(settings_path, new)
        msgs.append(f"hooks removidos de {settings_path} (backup: {bak.name})")
    else:
        msgs.append("nenhum hook do Pódio encontrado")
    link = repo / paths.LINK_SUBDIR
    if link.is_symlink() and link.resolve() == paths.CODE_DIR:
        link.unlink()
        msgs.append(f"link removido: {link}")
    msgs.append(f"estado mantido em {repo / paths.STATE_SUBDIR} (apague à mão se quiser)")
    return msgs


def installed(repo: Path) -> bool:
    settings_path = Path(repo) / ".claude" / SETTINGS_NAME
    try:
        data = _load(settings_path)
    except InstallError:
        return False
    return strip(data) != data
