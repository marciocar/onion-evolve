#!/usr/bin/env python3
"""Pódio — central local das sessões do Claude Code (RFC-0006).

Uso:
  podium.py [--repo <caminho>] install     instala os hooks no settings.local.json do repo
  podium.py [--repo <caminho>] uninstall   remove só o que é do Pódio
  podium.py [--repo <caminho>] doctor      confere o ambiente
  podium.py [--repo <caminho>] serve       sobe o servidor (fase 4)
"""
from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import installer  # noqa: E402
import paths  # noqa: E402

MEASURED_CLAUDE_VERSION = "2.1.332"


def _resolve_repo(arg: str | None) -> Path:
    root = paths.repo_root(Path(arg) if arg else None)
    if root is None:
        raise SystemExit(f"podium: não achei um repositório git em {arg or Path.cwd()}")
    return root


def cmd_install(repo: Path) -> int:
    try:
        for m in installer.install(repo):
            print(m)
    except installer.InstallError as e:
        print(f"podium: {e}", file=sys.stderr)
        return 1
    return 0


def cmd_uninstall(repo: Path) -> int:
    try:
        for m in installer.uninstall(repo):
            print(m)
    except installer.InstallError as e:
        print(f"podium: {e}", file=sys.stderr)
        return 1
    return 0


def _claude_version() -> str | None:
    exe = shutil.which("claude")
    if not exe:
        return None
    try:
        out = subprocess.run([exe, "--version"], capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return out.stdout.split()[0] if out.stdout.strip() else None


def cmd_doctor(repo: Path) -> int:
    problems = 0

    def line(ok: bool, msg: str) -> None:
        nonlocal problems
        problems += 0 if ok else 1
        print(f"{'✅' if ok else '❌'} {msg}")

    line(sys.version_info >= (3, 10), f"Python {sys.version.split()[0]}")
    line(shutil.which("tmux") is not None, "tmux no PATH")
    ver = _claude_version()
    if ver is None:
        line(False, "claude no PATH")
    elif ver != MEASURED_CLAUDE_VERSION:
        print(f"⚠️  Claude Code {ver}: o Pódio foi medido na {MEASURED_CLAUDE_VERSION}; refaça o spike se algo falhar")
    else:
        line(True, f"Claude Code {ver}")
    line(installer.installed(repo), f"hooks do Pódio em {repo}/.claude/settings.local.json")
    link = repo / paths.LINK_SUBDIR
    line(link.exists() and link.resolve() == paths.CODE_DIR, f"código exposto em {link}")
    err = paths.state_dir(repo, create=False) / "hook-errors.log"
    if err.exists() and err.stat().st_size:
        print(f"⚠️  há erros de hook registrados em {err}")
    return 1 if problems else 0


def cmd_serve(repo: Path) -> int:
    print("podium: o servidor chega na fase 4 do plano", file=sys.stderr)
    return 2


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(prog="podium", description="Central local das sessões do Claude Code")
    p.add_argument("--repo", help="repositório atendido (padrão: o do diretório atual)")
    sub = p.add_subparsers(dest="cmd", required=True)
    for name in ("install", "uninstall", "doctor", "serve"):
        sub.add_parser(name)
    args = p.parse_args(argv)
    repo = _resolve_repo(args.repo)
    return {
        "install": cmd_install,
        "uninstall": cmd_uninstall,
        "doctor": cmd_doctor,
        "serve": cmd_serve,
    }[args.cmd](repo)


if __name__ == "__main__":
    sys.exit(main())
