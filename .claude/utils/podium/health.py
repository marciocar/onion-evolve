"""Saúde da máquina no topo do Pódio: o aperto chegando, antes do travamento.

Medido em 2026-11-28: o WSL travou com ~10 sessões ativas. Não houve OOM no Linux; a VM congelou
(85 saltos de relógio), sinal de o Windows sem fôlego — e o WSL podia usar até 18 GB dos 32 da
máquina. No mesmo período, o limite de instâncias de inotify (128) esgotou. Tudo aqui vem de arquivos
do /proc e do cgroup (barato), lido no laço do servidor.
"""
from __future__ import annotations

import os
from pathlib import Path

INOTIFY_EVERY_S = 30


def _read(path: Path) -> str | None:
    try:
        return path.read_text()
    except OSError:
        return None


def _num(text: str | None) -> float | None:
    if text is None:
        return None
    text = text.strip()
    if text in ("", "max"):
        return None
    try:
        return float(text)
    except ValueError:
        return None


def meminfo(proc: Path) -> dict:
    out = {}
    for line in (_read(proc / "meminfo") or "").splitlines():
        k, _, v = line.partition(":")
        if k in ("MemTotal", "MemAvailable"):
            out[k] = float(v.split()[0]) * 1024
    return out


def psi_some_avg10(proc: Path) -> float | None:
    for line in (_read(proc / "pressure" / "memory") or "").splitlines():
        if line.startswith("some"):
            for part in line.split():
                if part.startswith("avg10="):
                    return float(part.split("=")[1])
    return None


def inotify_instances(proc: Path, uid: int) -> int | None:
    """Instâncias de inotify abertas pelo usuário (o limite padrão é 128)."""
    n = 0
    try:
        pids = [p for p in os.listdir(proc) if p.isdigit()]
    except OSError:
        return None
    for pid in pids:
        try:
            if os.stat(proc / pid).st_uid != uid:
                continue
            fds = os.listdir(proc / pid / "fd")
        except OSError:
            continue
        for fd in fds:
            try:
                if os.readlink(proc / pid / "fd" / fd) == "anon_inode:inotify":
                    n += 1
            except OSError:
                pass
    return n


def level(value: float | None, warn: float, crit: float) -> int:
    if value is None:
        return 0
    return 2 if value >= crit else 1 if value >= warn else 0


def sample(proc: Path = Path("/proc"), cgroup: Path | None = None, uid: int | None = None,
           inotify: int | None = None, cpus: int | None = None) -> dict:
    uid = os.getuid() if uid is None else uid
    cgroup = cgroup or Path(f"/sys/fs/cgroup/user.slice/user-{uid}.slice/user@{uid}.service/claude.slice")
    cpus = cpus or os.cpu_count() or 1
    m = meminfo(proc)
    total, avail = m.get("MemTotal"), m.get("MemAvailable")
    mem_pct = round(100 * (1 - avail / total), 1) if total and avail is not None else None
    slice_cur = _num(_read(cgroup / "memory.current"))
    slice_high = _num(_read(cgroup / "memory.high")) or _num(_read(cgroup / "memory.max"))
    slice_pct = round(100 * slice_cur / slice_high, 1) if slice_cur is not None and slice_high else None
    try:
        load1 = float((_read(proc / "loadavg") or "").split()[0])
    except (IndexError, ValueError):
        load1 = None
    psi = psi_some_avg10(proc)
    limit = _num(_read(proc / "sys" / "fs" / "inotify" / "max_user_instances"))
    ino_pct = round(100 * inotify / limit, 1) if inotify is not None and limit else None
    levels = {
        "mem": level(mem_pct, 85, 93),
        "slice": level(slice_pct, 85, 95),
        "load": level(load1 / cpus if load1 is not None else None, 1.5, 3.0),
        "psi": level(psi, 10, 30),
        "inotify": level(ino_pct, 75, 90),
    }
    return {
        "mem_used_gb": round((total - avail) / 2**30, 1) if total and avail is not None else None,
        "mem_total_gb": round(total / 2**30, 1) if total else None,
        "mem_pct": mem_pct,
        "slice_gb": round(slice_cur / 2**30, 1) if slice_cur is not None else None,
        "slice_high_gb": round(slice_high / 2**30, 1) if slice_high else None,
        "slice_pct": slice_pct,
        "load1": load1, "cpus": cpus, "psi_avg10": psi,
        "inotify": inotify, "inotify_limit": int(limit) if limit else None, "inotify_pct": ino_pct,
        "levels": levels, "level": max(levels.values()),
    }
