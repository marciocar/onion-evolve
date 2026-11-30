"""Runner: cria e conduz as sessões do Claude Code em tmux sem janela.

Sempre por lista de argumentos e com teto de tempo: o texto do maestro vai para o prompt do Claude,
nunca para um shell. Medido no spike (RFC-0006 §10.1):
- a resposta vai DIGITADA (`send-keys -l` por linha, `M-Enter` entre linhas, `Enter` no fim); a
  colagem chega embrulhada em <pasted_content> e a sessão a trata como material de terceiros;
- o foco perdido (`ESC [ O`) faz o Claude Code gerar o recap nativo em ~3 min.
"""
from __future__ import annotations

import os
import re
import shutil
import subprocess
import time
from pathlib import Path

SLOT_RE = re.compile(r"^[a-z0-9][a-z0-9-]{1,39}$")
TMUX_TIMEOUT_S = 5
READY_WAIT_S = 30
PANE_LINES = 200
CONTROL_CHARS = re.compile(r"[\x00-\x08\x0b-\x1f\x7f-\x9f]")
MAX_TEXT = 32 * 1024


SUBMIT_CHECK_S = 1.0
SUBMIT_RETRIES = 2
MESTRA_SLOT = "mestra"
# Ferramentas que a Mestra não tem: falar com as sessões por fora do Pódio (SendMessage), mexer em arquivo,
# e subagentes (que teriam as ferramentas que ela não tem). Medido: a CLI 2.1.332 aceita --disallowedTools.
MESTRA_DENIED_TOOLS = "SendMessage,Edit,Write,NotebookEdit,Agent,Task,Workflow"

class RunnerError(Exception):
    """Erro com mensagem pronta para o maestro (pt-BR)."""


def _default_exec(argv: list[str], timeout: float = TMUX_TIMEOUT_S) -> subprocess.CompletedProcess:
    return subprocess.run(argv, capture_output=True, text=True, timeout=timeout, check=False)


class Runner:
    def __init__(self, repo: Path, exec_fn=None, claude_bin: str | None = None, socket: str | None = None):
        self.repo = Path(repo).resolve()
        # socket próprio (tmux -L) só nos testes: nunca encostar no tmux do maestro.
        self.tmux_base = ["tmux", "-L", socket] if socket else ["tmux"]
        self.exec = exec_fn or _default_exec
        # Sem claude_bin, a sessão sobe pela função/alias `claude` do shell do maestro (bash -lic):
        # medido em 2026-11-28, o .bashrc dele põe cada sessão num cgroup com teto de memória
        # (claude.slice) e o nvm só existe no shell interativo. Chamar o binário direto furava os dois.
        self.claude_bin = claude_bin
        self.prefix = "podium-" + re.sub(r"[^A-Za-z0-9-]", "-", self.repo.name).lower() + "-"

    # --- nomes ---------------------------------------------------------------------------------
    def tmux_name(self, slot: str) -> str:
        return self.prefix + slot

    def claude_argv(self, extra: list[str]) -> list[str]:
        """Argumentos vão como parâmetros posicionais do bash ("$@"), nunca interpolados no texto."""
        if self.claude_bin:
            return [self.claude_bin, *extra]
        return ["bash", "-lic", 'claude "$@"', "claude", *extra]

    @staticmethod
    def check_slot(slot: str) -> str:
        slot = (slot or "").strip().lower()
        if not SLOT_RE.fullmatch(slot):
            raise RunnerError("Nome inválido: use de 2 a 40 letras minúsculas, números e hífen (ex.: dashboard-tenants).")
        return slot

    def _tmux(self, *args: str, check: bool = True) -> subprocess.CompletedProcess:
        try:
            r = self.exec([*self.tmux_base, *args])
        except (OSError, subprocess.TimeoutExpired) as e:
            raise RunnerError(f"tmux não respondeu ({e.__class__.__name__}).") from e
        if check and r.returncode != 0:
            raise RunnerError(f"tmux falhou: {(r.stderr or r.stdout or '').strip()[:200]}")
        return r

    def exists(self, slot: str) -> bool:
        return self._tmux("has-session", "-t", "=" + self.tmux_name(slot), check=False).returncode == 0

    def live_slots(self) -> set[str] | None:
        """Slots com tmux vivo; None se o tmux não pôde ser consultado (não é "nenhum")."""
        try:
            r = self.exec([*self.tmux_base, "list-sessions", "-F", "#{session_name}"])
        except (OSError, subprocess.TimeoutExpired):
            return None
        if r.returncode != 0:
            # Sem servidor tmux rodando = nenhuma sessão; outro erro = não medido.
            err = (r.stderr or "").lower()
            return set() if ("no server" in err or "no sessions" in err or "error connecting" in err) else None
        return {ln[len(self.prefix):] for ln in r.stdout.split() if ln.startswith(self.prefix)}

    def _require(self, slot: str) -> str:
        """Alvo de PAINEL (`=nome:`): `=nome` sozinho é lido como painel e não é achado (medido)."""
        if not slot:
            raise RunnerError("Esta sessão não foi aberta pelo Pódio: responda pelo terminal dela.")
        if not self.exists(slot):
            raise RunnerError(f"O tmux da sessão ({self.tmux_name(slot)}) não existe mais. Reabra a sessão.")
        return "=" + self.tmux_name(slot) + ":"

    # --- criar e reabrir -----------------------------------------------------------------------
    def _new(self, slot: str, extra: list[str]) -> None:
        if slot == MESTRA_SLOT:
            # A Mestra (RFC-0006 D11/D15): o papel entra no prompt de sistema (sobrevive à compactação e é
            # repassado a cada reabertura) e o harness tira dela as ferramentas que contornariam o servidor.
            role = getattr(self, "mestra_role", None)
            if not role or not Path(role).is_file():
                raise RunnerError("O papel da Mestra não foi preparado pelo servidor.")
            # --system-prompt-snapshot off: com o padrão (on), o Claude Code grava o prompt de sistema uma vez por
            # conversa e o reusa no --resume, e o papel novo não entrava ao reiniciar (medido em 2026-11-27: a
            # Mestra reiniciada disse que o papel dela não tinha a seção de delegação).
            extra = ["--append-system-prompt-file", str(role), "--system-prompt-snapshot", "off",
                     "--disallowedTools", MESTRA_DENIED_TOOLS, *extra]
        if self.exists(slot):
            raise RunnerError(f"Já existe uma sessão com o nome {slot}.")
        self._tmux("new-session", "-d", "-s", self.tmux_name(slot), "-x", "200", "-y", "50",
                   "-c", str(self.repo), "-e", f"PODIUM_SLOT={slot}", "-e", f"PODIUM_REPO={self.repo}", *self.claude_argv(extra))

    def create_mestra(self) -> dict:
        self._new(MESTRA_SLOT, [])
        return {"slot": MESTRA_SLOT, "tmux": self.tmux_name(MESTRA_SLOT), "worktree": None, "branch": None}

    def create(self, slot: str, worktree: bool = False) -> dict:
        slot = self.check_slot(slot)
        if slot == MESTRA_SLOT:
            raise RunnerError("'mestra' é o nome reservado da Mestra; use Iniciar a Mestra.")
        extra: list[str] = []
        info = {"slot": slot, "tmux": self.tmux_name(slot), "worktree": None, "branch": None}
        if worktree:
            wt = self.repo.parent / f"{self.repo.name}-{slot}"
            branch = f"feature/{slot}"
            if wt.exists():
                raise RunnerError(f"A pasta {wt} já existe; escolha outro nome.")
            try:
                r = self.exec(["git", "-C", str(self.repo), "worktree", "add", "-b", branch, str(wt)], timeout=60)
            except (OSError, subprocess.TimeoutExpired) as e:
                raise RunnerError(f"git worktree add não respondeu ({e.__class__.__name__}).") from e
            if r.returncode != 0:
                raise RunnerError(f"Não consegui criar a worktree: {(r.stderr or '').strip()[:200]}")
            extra = ["--add-dir", str(wt)]
            info.update(worktree=str(wt), branch=branch)
        self._new(slot, extra)
        return info

    def reopen(self, slot: str, session_id: str) -> dict:
        slot = self.check_slot(slot)
        if not re.fullmatch(r"[A-Za-z0-9-]{8,64}", session_id or ""):
            raise RunnerError("Id de sessão inválido.")
        self._new(slot, ["--resume", session_id])
        return {"slot": slot, "tmux": self.tmux_name(slot)}

    def wait_ready(self, slot: str, timeout: float = READY_WAIT_S) -> bool:
        """Espera a caixa de entrada do Claude Code aparecer no painel (o caractere ❯)."""
        end = time.time() + timeout
        while time.time() < end:
            if not self.exists(slot):
                return False
            text = self.pane(slot, lines=60)
            if "❯" in text and "trust this folder" not in text:
                return True
            time.sleep(0.5)
        return False

    # --- conduzir ------------------------------------------------------------------------------
    def type_text(self, slot: str, text: str) -> None:
        target = self._require(slot)
        text = (text or "").replace("\r\n", "\n").replace("\r", "\n")
        # Caractere de controle vira tecla no TUI (Ctrl-U apaga a linha, ESC interrompe, Ctrl-C...): o send-keys -l
        # repassa os bytes (medido num tmux isolado). Texto é texto: tira C0/C1 e DEL, menos a quebra de linha e o tab.
        text = CONTROL_CHARS.sub("", text)
        if not text.strip():
            raise RunnerError("Mensagem vazia.")
        if len(text.encode("utf-8")) > MAX_TEXT:
            raise RunnerError("Mensagem grande demais (máx. 32 KB). Salve num arquivo e peça para a sessão lê-lo.")
        lines = text.split("\n")
        for i, line in enumerate(lines):
            if line:
                self._tmux("send-keys", "-t", target, "-l", "--", line)
            if i < len(lines) - 1:
                self._tmux("send-keys", "-t", target, "M-Enter")
        time.sleep(0.3)  # o Claude Code processa a digitação antes do Enter (medido no spike)
        self._tmux("send-keys", "-t", target, "Enter")
        # Confirma o envio. Medido em 2026-11-28: com uma linha longa (o caminho do texto colado), o Claude Code tratou
        # a digitação como colagem e o Enter virou quebra de linha; duas mensagens do maestro ficaram paradas na caixa,
        # uma embaixo da outra. Se a caixa ainda tem texto, aperta Enter de novo (até duas vezes).
        for _ in range(SUBMIT_RETRIES):
            time.sleep(SUBMIT_CHECK_S)
            if not self.input_has_text(slot):
                break
            self._tmux("send-keys", "-t", target, "Enter")

    def input_has_text(self, slot: str) -> bool:
        """A caixa de entrada do Claude Code (entre as duas últimas linhas de ─) ainda tem texto digitado?"""
        lines = self.pane(slot, 60).splitlines()
        rules = [i for i, ln in enumerate(lines) if ln.strip().startswith("──") and set(ln.strip()) <= {"─"}]
        if len(rules) < 2:
            return False
        box = [ln.strip() for ln in lines[rules[-2] + 1:rules[-1]]]
        text = " ".join(x for x in box if x).lstrip("❯").strip()
        return bool(text)

    def interrupt(self, slot: str) -> None:
        self._tmux("send-keys", "-t", self._require(slot), "Escape")

    def focus_out(self, slot: str) -> None:
        self._tmux("send-keys", "-t", self._require(slot), "-H", "1b", "5b", "4f")

    def press(self, slot: str, key: str) -> None:
        if not re.fullmatch(r"[1-9]|Enter|Escape|Up|Down|Tab|Right", key):
            raise RunnerError("Tecla não permitida.")
        self._tmux("send-keys", "-t", self._require(slot), key)

    def end(self, slot: str) -> None:
        self.type_text(slot, "/exit")

    def kill(self, slot: str) -> None:
        self._require(slot)
        self._tmux("kill-session", "-t", "=" + self.tmux_name(slot))

    def pane(self, slot: str, lines: int = PANE_LINES) -> str:
        r = self._tmux("capture-pane", "-p", "-J", "-S", f"-{int(lines)}", "-t", "=" + self.tmux_name(slot) + ":",
                       check=False)
        return r.stdout if r.returncode == 0 else ""

    def attach_hint(self, slot: str) -> str:
        return " ".join([*self.tmux_base, "attach", "-t", self.tmux_name(slot)])

    def attach_hint_windows(self, slot: str, env: dict | None = None) -> str | None:
        """Forma para o PowerShell (a página costuma ser aberta no Windows); só com a distro conhecida."""
        distro = (env if env is not None else os.environ).get("WSL_DISTRO_NAME")
        if not distro or not re.fullmatch(r"[\w.-]+", distro):
            return None
        return f"wsl -d {distro} {self.attach_hint(slot)}"


def available() -> bool:
    return shutil.which("tmux") is not None and os.environ.get("PODIUM_NO_TMUX") != "1"
