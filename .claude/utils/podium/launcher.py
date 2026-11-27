"""Atalho do Windows (RFC-0006, D10): gera o podium.ps1 do repo e o atalho na Área de Trabalho."""
from __future__ import annotations

import os
import re
import subprocess
from pathlib import Path

import paths

TEMPLATE = paths.CODE_DIR / "launcher" / "podium.ps1.tmpl"
POWERSHELL = "/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe"
SAFE = re.compile(r"^[A-Za-z0-9_./ -]+$")


class LauncherError(Exception):
    pass


def _ps(command: str, timeout: int = 30) -> str:
    try:
        # O console do Windows responde em cp850 por padrão: o "ó" de "Pódio" quebrava a leitura (medido).
        r = subprocess.run([POWERSHELL, "-NoProfile", "-NonInteractive", "-Command",
                            "[Console]::OutputEncoding=[Text.Encoding]::UTF8; " + command],
                           capture_output=True, timeout=timeout)
        r = subprocess.CompletedProcess(r.args, r.returncode, r.stdout.decode("utf-8", "replace"),
                                        r.stderr.decode("utf-8", "replace"))
    except (OSError, subprocess.TimeoutExpired) as e:
        raise LauncherError(f"não consegui chamar o PowerShell do Windows ({e.__class__.__name__})") from e
    if r.returncode != 0:
        raise LauncherError((r.stderr or r.stdout).strip()[:300] or "PowerShell falhou")
    return r.stdout.replace("\r", "").strip()


def render(repo: Path, port: int, distro: str) -> str:
    """O .ps1 com os valores do repo. Caminhos e distro passam por allowlist: entram em texto PowerShell."""
    for label, v in (("repo", str(repo)), ("código", str(paths.CODE_DIR)), ("distro", distro)):
        if not SAFE.fullmatch(v):
            raise LauncherError(f"{label} com caracteres não suportados no atalho: {v!r}")
    text = TEMPLATE.read_text(encoding="utf-8")
    for k, v in {"__REPO_NAME__": repo.name, "__DISTRO__": distro, "__REPO__": str(repo),
                 "__CODE__": str(paths.CODE_DIR), "__PORT__": str(int(port))}.items():
        text = text.replace(k, v)
    return text


def install(repo: Path, port: int, distro: str | None = None, shortcut: bool = True) -> list[str]:
    repo = Path(repo).resolve()
    distro = distro or os.environ.get("WSL_DISTRO_NAME") or ""
    if not distro:
        raise LauncherError("não sei a distro do WSL ($WSL_DISTRO_NAME vazio); passe --distro")
    if not Path(POWERSHELL).exists():
        raise LauncherError("PowerShell do Windows não encontrado (isto só funciona no WSL)")
    win_dir = _ps("[Environment]::GetFolderPath('LocalApplicationData')") + "\\Podium"
    lin_dir = Path(_wsl_path(win_dir))
    lin_dir.mkdir(parents=True, exist_ok=True)
    name = f"podium-{repo.name}.ps1"
    (lin_dir / name).write_text(render(repo, port, distro), encoding="utf-8-sig")  # BOM: o PowerShell 5 lê UTF-8 certo
    ps1 = f"{win_dir}\\{name}"
    msgs = [f"script gravado: {ps1}"]
    if shortcut:
        title = f"Pódio {repo.name}"
        lnk = _ps(
            "$d=[Environment]::GetFolderPath('Desktop'); $p=Join-Path $d '" + title + ".lnk'; "
            "$s=(New-Object -ComObject WScript.Shell).CreateShortcut($p); "
            "$s.TargetPath='powershell.exe'; "
            "$s.Arguments='-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + ps1 + "\"'; "
            "$s.WindowStyle=7; $s.Description='Central das sessões do Claude Code (" + repo.name + ")'; "
            "$s.Save(); $p")
        msgs.append(f"atalho criado: {lnk}")
    return msgs


def _wsl_path(win: str) -> str:
    r = subprocess.run(["wslpath", "-u", win], capture_output=True, text=True, timeout=10)
    if r.returncode != 0:
        raise LauncherError(f"wslpath falhou para {win}")
    return r.stdout.strip()
