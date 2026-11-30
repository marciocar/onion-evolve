"""Ajudantes da Mestra (pedido do maestro, 2026-11-28): cada pedido do cartão roda isolado e em paralelo.

A Mestra é uma conversa só: cinco pedidos seguidos entravam na fila dela e podiam ser juntados num turno, e
as análises enchiam o contexto do dia. Agora cada pedido do botão "Mestra ▾" vira uma AJUDANTE: um Claude Code
sem terminal (`claude -p`), com o papel da Mestra e um adendo que a prende àquela sessão, com a mesma chave e as
mesmas regras no servidor (o hook veta o que contornaria as regras em toda sessão cujo PODIUM_SLOT começa com
"mestra"). Ela entrega no cartão e termina. No máximo MAX_PARALLEL ao mesmo tempo, 1 com a máquina apertada; o
resto espera na fila ("na fila da Mestra, 2º").
"""
from __future__ import annotations

import os
import signal
import subprocess
import threading
import time
from pathlib import Path

MAX_PARALLEL = 3
HELPER_TIMEOUT_S = 30 * 60
SLOT_PREFIX = "mestra-aj-"
# Mesma lista da Mestra: as ajudantes falam com as sessões só pelo mestra-ctl.
DENIED = "SendMessage,Edit,Write,NotebookEdit,Agent,Task,Workflow"
ALLOWED = "Bash(.claude/podium/mestra-ctl *),Bash(.claude/podium/mestra-ctl:*),Read,Grep,Glob"
# Modo "auto" (o mesmo da Mestra): com "dontAsk", tudo fora da lista era negado. Medido em 2026-11-29: uma ajudante
# não conseguiu ler `git log`/`gh pr view` nem entregar no cartão (o comando veio com outra forma) e terminou pedindo
# ao maestro para "liberar o mestra-ctl". As travas seguem as mesmas: ferramentas tiradas e o veto do hook.
PERMISSION_MODE = "auto"
ADDENDUM = """

## Você é uma ajudante da Mestra

Você foi aberta para UM pedido do maestro, sobre UMA sessão: `{slot}`. Não aja em nenhuma outra sessão e
**nunca proponha lote na esteira**: a ordem dos merges é combinada entre o maestro e a Mestra principal, que
você não conhece. Quando o PR estiver pronto, diga isso no cartão ("pronto para a esteira: #N"); a Mestra
principal recebe um recado quando você termina.

Para entregar, chame o `.claude/podium/mestra-ctl` direto, como primeira palavra do comando, com o texto em
`--text "…"` (sem `cd` antes, sem pipe, sem heredoc). Para conferir, leia à vontade: `git log`, `git show`,
`gh pr view`, `gh pr checks`, o `tm.sh item.read` e os arquivos. Se uma ação for recusada, entregue no cartão o
que você já sabe e diga o que faltou: não termine sem entregar. Siga o roteiro do pedido, entregue no
cartão de `{slot}` (`escalate` quando houver decisão, `report` quando não houver) e termine. Ninguém vai ler a sua
resposta final além do registro: o que importa é o que você entregar no cartão.
"""


class Helpers:
    def __init__(self, repo: Path, state_dir: Path, role_path, on_done=None, popen=None, claude_bin: str | None = None):
        self.repo, self.state_dir = Path(repo), Path(state_dir)
        self.role_path = role_path  # callable → Path do papel da Mestra (gerado pelo servidor)
        self.on_done = on_done or (lambda job, rc, tail: None)
        self.popen = popen or subprocess.Popen
        self.claude_bin = claude_bin
        self.queue: list[dict] = []
        self.running: dict[str, dict] = {}
        self.lock = threading.Lock()
        self.seq = 0

    # --- fila -----------------------------------------------------------------------------------
    def enqueue(self, sid: str, slot: str, mode: str, prompt: str, now: float | None = None) -> dict:
        with self.lock:
            self.queue = [j for j in self.queue if j["sid"] != sid]  # novo pedido na mesma sessão substitui o antigo
            self.seq += 1
            job = {"id": f"{self.seq}", "sid": sid, "slot": slot, "mode": mode, "prompt": prompt, "queued_at": now or time.time()}
            self.queue.append(job)
            return job

    def position(self, sid: str) -> int | None:
        with self.lock:
            for i, j in enumerate(self.queue):
                if j["sid"] == sid:
                    return i + 1
        return None

    def view(self) -> dict:
        with self.lock:
            return {"running": [{"sid": j["sid"], "slot": j["slot"], "mode": j["mode"], "since": j["started"]}
                                for j in self.running.values()],
                    "queued": [{"sid": j["sid"], "slot": j["slot"], "mode": j["mode"], "pos": i + 1}
                               for i, j in enumerate(self.queue)]}

    def limit(self, health_level: int) -> int:
        return 1 if health_level >= 1 else MAX_PARALLEL

    def tick(self, health_level: int = 0) -> list[dict]:
        """Inicia quantas couberem. Devolve as iniciadas (para o registro)."""
        started = []
        with self.lock:
            while self.queue and len(self.running) < self.limit(health_level):
                job = self.queue.pop(0)
                if any(r["sid"] == job["sid"] for r in self.running.values()):
                    self.queue.append(job)  # já há uma ajudante nesta sessão: espera ela terminar
                    break
                self._start(job)
                started.append(job)
        return started

    # --- uma ajudante ---------------------------------------------------------------------------------
    def argv(self, job: dict, role_file: Path) -> list[str]:
        extra = ["-p", job["prompt"], "--append-system-prompt-file", str(role_file),
                 "--disallowedTools", DENIED, "--allowedTools", ALLOWED, "--permission-mode", PERMISSION_MODE]
        if self.claude_bin:
            return [self.claude_bin, *extra]
        return ["bash", "-lic", 'claude "$@"', "claude", *extra]  # o claude() do .bashrc: cgroup e nvm

    def _start(self, job: dict) -> None:
        d = self.state_dir / "ajudantes"
        d.mkdir(mode=0o700, exist_ok=True)
        role = d / f"papel-{job['id']}.md"
        role.write_text(Path(self.role_path()).read_text() + ADDENDUM.format(slot=job["slot"]))
        os.chmod(role, 0o600)
        log = d / f"ajudante-{job['id']}.log"
        env = dict(os.environ, PODIUM_SLOT=SLOT_PREFIX + job["id"], PODIUM_REPO=str(self.repo))
        fd = os.open(log, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as out:
            proc = self.popen(self.argv(job, role), cwd=str(self.repo), env=env, stdout=out, stderr=subprocess.STDOUT,
                              stdin=subprocess.DEVNULL, start_new_session=True)
        job.update(started=time.time(), proc=proc, log=str(log), role=str(role))
        self.running[job["id"]] = job
        threading.Thread(target=self._wait, args=(job,), daemon=True).start()

    def _wait(self, job: dict) -> None:
        proc = job["proc"]
        try:
            rc = proc.wait(timeout=HELPER_TIMEOUT_S)
        except subprocess.TimeoutExpired:
            try:  # o grupo inteiro (start_new_session): matar só o bash deixava o claude filho órfão
                os.killpg(proc.pid, signal.SIGKILL)
            except (AttributeError, OSError, TypeError):
                proc.kill()
            rc = "timeout"
        try:
            tail = Path(job["log"]).read_text(errors="replace")[-1500:]
        except OSError:
            tail = ""
        with self.lock:
            self.running.pop(job["id"], None)
        try:
            Path(job["role"]).unlink()
        except OSError:
            pass
        self.on_done(job, rc, tail)
