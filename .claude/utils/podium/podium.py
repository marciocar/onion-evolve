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


def cmd_install(repo: Path, dry_run: bool = False) -> int:
    if dry_run:
        try:
            print(installer.preview(repo), end="")
        except installer.InstallError as e:
            print(f"podium: {e}", file=sys.stderr)
            return 1
        return 0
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
    scripts = installer.hook_scripts(repo)
    for s in scripts:
        line(Path(s).is_file(), f"script dos hooks existe: {s}")
    link = repo / paths.LINK_SUBDIR
    if link.is_symlink() and not link.exists():
        print(f"⚠️  link quebrado {link} (de uma instalação antiga; pode apagar)")
    tracked = installer.state_tracked(repo)
    line(not tracked, "estado do Pódio fora do git" if not tracked else
         f"{len(tracked)} arquivo(s) do estado do Pódio estão no git (token e prompts!): git rm -r --cached .claude/podium")
    line(installer.state_ignored(repo), "estado do Pódio ignorado pelo git (.gitignore ou .git/info/exclude)")
    info_path = paths.state_dir(repo, create=False) / "server.json"
    if info_path.exists():
        import json
        import os
        try:
            info = json.loads(info_path.read_text())
            os.kill(int(info["pid"]), 0)
            print(f"✅ servidor no ar: porta {info['port']}, pid {info['pid']} (pare com: kill {info['pid']})")
        except ProcessLookupError:
            print(f"⚠️  {info_path} ficou de um servidor que já morreu; pode apagar")
        except (ValueError, KeyError, OSError):
            print(f"⚠️  {info_path} ilegível")
    else:
        print("ℹ️  servidor parado")
    err = paths.state_dir(repo, create=False) / "hook-errors.log"
    if err.exists() and err.stat().st_size:
        print(f"⚠️  há erros de hook registrados em {err}")
    return 1 if problems else 0


def cmd_serve(repo: Path, port: int, new_token: bool) -> int:
    import signal
    import threading

    import server

    sdir = paths.state_dir(repo)
    try:
        app, httpd, url = server.start(sdir, repo, port, rotate_token=new_token)
    except OSError as e:
        print(f"podium: não consegui abrir a porta {port} ({e}); outro Pódio já está rodando? "
              f"Veja {sdir / server.SERVER_INFO_NAME}", file=sys.stderr)
        return 1
    print(f"Pódio de {repo.name} no ar. Abra: {url}", flush=True)
    done = threading.Event()
    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, lambda *_: done.set())
    done.wait()
    server.shutdown(app, httpd)
    print("Pódio encerrado.", flush=True)
    return 0


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(prog="podium", description="Central local das sessões do Claude Code")
    p.add_argument("--repo", help="repositório atendido (padrão: o do diretório atual)")
    sub = p.add_subparsers(dest="cmd", required=True)
    ip = sub.add_parser("install")
    ip.add_argument("--dry-run", action="store_true", help="mostra o diff do settings.local.json sem gravar")
    for name in ("uninstall", "doctor"):
        sub.add_parser(name)
    sp = sub.add_parser("serve")
    sp.add_argument("--port", type=int, default=7801)
    sp.add_argument("--new-token", action="store_true", help="gera um token novo (invalida links antigos)")
    args = p.parse_args(argv)
    repo = _resolve_repo(args.repo)
    if args.cmd == "serve":
        return cmd_serve(repo, args.port, args.new_token)
    if args.cmd == "install":
        return cmd_install(repo, args.dry_run)
    return {"install": cmd_install, "uninstall": cmd_uninstall, "doctor": cmd_doctor}[args.cmd](repo)


if __name__ == "__main__":
    sys.exit(main())
