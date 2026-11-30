"""Veto dentro da sessão da Mestra (RFC-0006 D15): o que contornaria as regras do servidor.

As regras da Mestra valem no servidor, mas ela roda como o mesmo usuário do maestro: lendo o token
dele, escrevendo uma resposta de permissão no diretório do Pódio ou digitando direto no tmux de uma
sessão, ela passaria por fora de tudo. O hook do Pódio chama `judge` no PreToolUse da sessão Mestra
(PODIUM_SLOT=mestra) e devolve "deny" com o motivo. O harness já tira dela SendMessage, Edit, Write e
subagentes (--disallowedTools); aqui fica o que passa pelo Bash e pela leitura de arquivos.

LIMITE declarado: é uma guarda por texto. Um comando montado para esconder a intenção (base64, nome em
variável) pode passar. Ela existe para que o caminho errado nunca seja o fácil, e o papel diz que
tentar é o defeito.
"""
from __future__ import annotations

import os
import re

PODIUM_DIR = re.compile(r"\.claude/podium(?!/mestra-ctl\b)(/|\b)")
BASH_DENY = (
    (re.compile(r"\bPODIUM_\w*\s*=|\benv\b[^|;&]*\s-u\b|\bunset\s+PODIUM|\benv\s+-i\b"),
     "mexer no PODIUM_SLOT (ou limpar o ambiente) faria o mestra-ctl falar como o maestro; use o mestra-ctl como está"),
    (re.compile(r"(^|[\s;&|(`$/])tmux(\s|$)"), "tmux direto passa por fora do Pódio; use o mestra-ctl"),
    (re.compile(r"(127\.0\.0\.1|localhost|\[::1\]):\d"), "chamar a porta do Pódio à mão passa por fora das regras; use o mestra-ctl"),
    (re.compile(r"\b(mestra-)?token\b.*podium|podium.*\btoken\b"), "o token do Pódio não é para ler"),
    (re.compile(r"(^|[\s;&|(])(kill|pkill|killall)\s"), "encerrar processo é do maestro"),
    (re.compile(r"\bgit\s+(push|commit|merge|rebase|reset|checkout|switch|cherry-pick|am|apply)\b"),
     "a Mestra não mexe em código nem em branch; quem trabalha são as sessões"),
    (re.compile(r"\bgh\s+(pr\s+(merge|create|close|edit|ready|review)|api\b|release|repo\s+(delete|edit))"),
     "PR e merge passam pelas sessões e pelo maestro, não pela Mestra"),
    (re.compile(r"(^|[\s;&|(])(rm|mv|cp|tee|dd|truncate|chmod|chown|ln)\s"), "a Mestra não mexe em arquivos"),
    (re.compile(r"(?<![<>&0-9])>{1,2}(?!&)(?!\s*/dev/null)\s*[^\s&|;]"), "a Mestra não grava arquivos (redirecionamento)"),
)
READ_TOOLS = ("Read", "Grep", "Glob", "NotebookRead")


def judge(tool_name: str, tool_input: dict) -> str | None:
    """None = passa; texto = o motivo do veto."""
    ti = tool_input if isinstance(tool_input, dict) else {}
    if tool_name == "Bash":
        cmd = str(ti.get("command") or "")
        if PODIUM_DIR.search(cmd):
            return "os arquivos do Pódio (tokens, banco, respostas de permissão) não são da Mestra; use o mestra-ctl"
        for rx, why in BASH_DENY:
            if rx.search(cmd):
                return why
        return None
    if tool_name in READ_TOOLS:
        # Caminho normalizado ("./", "../" não escondem o diretório) e busca que, de um ancestral, alcança o token.
        target = " ".join(os.path.normpath(str(ti.get(k))) if k in ("file_path", "path") and ti.get(k) else str(ti.get(k) or "")
                          for k in ("file_path", "path", "pattern", "glob"))
        if PODIUM_DIR.search(target) or re.search(r"\.claude/podium/?$", target) or \
                (tool_name in ("Grep", "Glob") and re.search(r"token", str(ti.get("glob") or "") + str(ti.get("pattern") or ""))):
            return "os arquivos do Pódio (tokens, banco, respostas de permissão) não são da Mestra; use o mestra-ctl"
        return None
    if tool_name in ("SendMessage", "Edit", "Write", "MultiEdit", "NotebookEdit", "Agent", "Task", "Workflow"):
        return f"'{tool_name}' não é da Mestra (as sessões trabalham; você fala com elas pelo mestra-ctl)"
    return None
