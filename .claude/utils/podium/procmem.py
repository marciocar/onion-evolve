"""Memória por sessão: qual `claude` é de qual sessão e quanto ela usa, com os filhos (testes, tsc).

Pedido do maestro (2026-11-28) depois de o teto das sessões chegar a 12/12 GB: ver na fila qual sessão
pesa. Casamento: `--resume <id>` na linha de comando, `PODIUM_SLOT` no ambiente (sessão criada pelo
Pódio) ou o pid do farol (sessão do terminal). Memória: o cgroup do scope próprio da sessão (a função
`claude` do maestro abre um `run-*.scope` por sessão) ou, sem scope próprio, a soma da árvore.
"""
from __future__ import annotations

import os
import re
from pathlib import Path

RESUME_RE = re.compile(r"--resume\x00([A-Za-z0-9-]{8,64})")


def _read(p: Path, mode="r"):
    try:
        return p.read_bytes() if mode == "rb" else p.read_text()
    except OSError:
        return None


def processes(proc: Path, uid: int) -> dict[int, dict]:
    """pid → {ppid, comm, rss} dos processos do usuário."""
    out = {}
    for name in os.listdir(proc):
        if not name.isdigit():
            continue
        p = proc / name
        try:
            if os.stat(p).st_uid != uid:
                continue
        except OSError:
            continue
        stat = _read(p / "stat")
        if not stat:
            continue
        r = stat.rindex(")")
        fields = stat[r + 2:].split()
        status = _read(p / "status") or ""
        m = re.search(r"VmRSS:\s+(\d+)", status)
        out[int(name)] = {"ppid": int(fields[1]), "comm": stat[stat.index("(") + 1:r],
                          "rss": int(m.group(1)) * 1024 if m else 0}
    return out


def descendants(procs: dict, root: int) -> list[int]:
    kids: dict[int, list[int]] = {}
    for pid, info in procs.items():
        kids.setdefault(info["ppid"], []).append(pid)
    out, stack = [], [root]
    while stack:
        pid = stack.pop()
        out.append(pid)
        stack.extend(kids.get(pid, []))
    return out


def own_scope(proc: Path, pid: int, cgroup_root: Path) -> Path | None:
    """O scope da sessão (run-*.scope aberto pela função claude), se ela tiver um próprio."""
    text = _read(proc / str(pid) / "cgroup") or ""
    for line in text.splitlines():
        if line.startswith("0::"):
            path = line[3:].strip()
            if Path(path).name.startswith("run-") and path.endswith(".scope"):
                return cgroup_root / path.lstrip("/")
    return None


def sample(beacon_pids: dict[int, str], proc: Path = Path("/proc"), uid: int | None = None,
           cgroup_root: Path = Path("/sys/fs/cgroup")) -> dict[str, dict]:
    """session_id → {bytes, top: {comm, bytes} | None, pid}; também por slot: 'slot:<nome>' → mesmo."""
    uid = os.getuid() if uid is None else uid
    procs = processes(proc, uid)
    claudes = {pid for pid, i in procs.items() if i["comm"] == "claude"}

    def depth(pid: int) -> int:
        n, seen, p = 0, set(), procs[pid]["ppid"]
        while p in procs and p not in seen:
            n += p in claudes
            seen.add(p)
            p = procs[p]["ppid"]
        return n

    def keys_of(pid: int) -> list[str]:
        keys = []
        cmd = _read(proc / str(pid) / "cmdline", "rb") or b""
        m = RESUME_RE.search(cmd.decode("utf-8", "replace"))
        if m:
            keys.append(m.group(1))
        env = _read(proc / str(pid) / "environ", "rb") or b""
        for item in env.split(b"\0"):
            if item.startswith(b"PODIUM_SLOT="):
                keys.append("slot:" + item.split(b"=", 1)[1].decode("utf-8", "replace"))
        if pid in beacon_pids:
            keys.append(beacon_pids[pid])
        return keys

    # 1) Quem é sessão: ancestrais primeiro. Um claude aninhado (um `claude -p` da sessão) herda o
    #    PODIUM_SLOT e não pode sobrescrever a mãe; se tiver chave própria (outro --resume/slot), é sessão
    #    própria — o servidor tmux pode ter nascido dentro de uma sessão (medido no laboratório).
    roots: dict[int, list[str]] = {}
    taken: set[str] = set()
    for pid in sorted(claudes, key=depth):
        mine = [k for k in keys_of(pid) if k not in taken]
        if mine:
            roots[pid] = mine
            taken.update(mine)

    # 2) Memória: o scope próprio, ou a árvore sem as subárvores de OUTRAS sessões.
    kids: dict[int, list[int]] = {}
    for pid, info in procs.items():
        kids.setdefault(info["ppid"], []).append(pid)

    def tree(root: int) -> list[int]:
        out_, stack = [], [root]
        while stack:
            p = stack.pop()
            out_.append(p)
            stack.extend(c for c in kids.get(p, []) if c not in roots)
        return out_

    out: dict[str, dict] = {}
    for pid, keys in roots.items():
        members = tree(pid)
        scope = own_scope(proc, pid, cgroup_root)
        # O memory.current conta o cache de arquivos (node_modules lidos por um tsc numa worktree nova): medido
        # em 2026-11-27, 3,8 GB no selo com só 1,7 GB de processos. O cache o kernel devolve sozinho; o selo mostra
        # o que pesa de verdade (anon + shmem) e o cache vai à parte.
        stat = _read(scope / "memory.stat") if scope else None
        kv = dict((ln.split() + ["0"])[:2] for ln in (stat or "").splitlines() if ln.strip())
        cur = stat if kv.get("anon", "").isdigit() else None
        total = int(kv["anon"]) + int(kv.get("shmem", "0") or 0) if cur else sum(procs[p]["rss"] for p in members)
        cache = int(kv.get("file", "0") or 0) - int(kv.get("shmem", "0") or 0) if cur else 0
        others = [procs[p] for p in members if p != pid]
        top = max(others, key=lambda k: k["rss"], default=None)
        entry = {"bytes": total, "cache": max(cache, 0), "pid": pid, "source": "cgroup" if cur else "árvore",
                 "top": {"comm": top["comm"], "bytes": top["rss"]} if top and top["rss"] > 100 * 2**20 else None}
        for k in keys:
            out[k] = entry
    return out
