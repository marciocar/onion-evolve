"""Guarda do código do Pódio nas sessões que ele atende (RFC-0006 §16, em aberto até 2026-11-30).

Uma sessão do repositório atendido editou o código do Pódio para resolver o próprio problema
(2026-11-29). O Pódio é mantido no repositório dele (o repositório de onde ele foi instalado), com testes e
commit; mudança feita de dentro de uma sessão atendida não passa por nada disso e some na próxima
atualização. O hook do Pódio chama `judge` no PreToolUse de toda sessão e devolve "deny" com o motivo:
a sessão pode LER o código (para entender o Pódio), mas não gravar nele, nem no estado dele
(`.claude/podium/`: token, banco, respostas de permissão).

Não vale quando a sessão trabalha no próprio repositório do Pódio (cwd dentro dele).

LIMITE declarado: no Bash é guarda por texto, como o veto da Mestra. Um script que grava por um caminho
montado em variável passa. Ela existe para que o caminho errado nunca seja o fácil.
"""
from __future__ import annotations

import os
import re
from pathlib import Path

CODE_DIR = Path(__file__).resolve().parent
WRITE_TOOLS = ("Edit", "Write", "MultiEdit", "NotebookEdit")
REASON = ("o código do Pódio é mantido no repositório dele (o repositório de onde ele foi instalado), com testes e commit; uma sessão "
          "atendida não grava nele nem no estado dele (.claude/podium/). Descreva ao maestro o que precisa mudar "
          "no Pódio, e ele leva à sessão que cuida do Pódio")

BASH_WRITE = re.compile(
    r"(^|[\s;&|(`])(rm|mv|cp|tee|dd|truncate|chmod|chown|ln|install|touch|unlink|patch)\s"
    r"|\b(sed|perl)\b[^|;&]*\s(-[a-zA-Z]*i[a-zA-Z]*\b|--in-place)"
    r"|(?<![<>&0-9])>{1,2}(?!&)(?!\s*/dev/null)\s*[^\s&|;]"
    r"|\bgit\b.*\b(commit|checkout|restore|reset|stash|apply|am|merge|rebase|cherry-pick|revert|clean|rm|mv|push)\b"
)


def _inside(path: Path, root: Path) -> bool:
    try:
        path.relative_to(root)
        return True
    except ValueError:
        return False


def _code_repo(code_dir: Path) -> Path:
    for p in (code_dir, *code_dir.parents):
        if (p / ".git").exists():
            return p
    return code_dir


def _path_forms(path: Path) -> list[str]:
    """Um caminho como aparece num comando: absoluto, com ~ ou com $HOME. Termina em / ou no fim do argumento
    (nunca em \\b: "/x/repo-feat" não é "/x/repo")."""
    end = r"(?=/|$|[\s'\";&|)])"
    forms = [re.escape(str(path)) + end]
    try:
        rel = path.relative_to(Path.home())
        forms += [r"~/" + re.escape(str(rel)) + end, r"\$\{?HOME\}?/" + re.escape(str(rel)) + end]
    except ValueError:
        pass
    return forms


def _bash_target(code_dir: Path, served: Path | None) -> re.Pattern:
    """O que no comando aponta o código ou o estado do Pódio. Sempre: o diretório do código e os caminhos
    relativos da instalação. Quando o Pódio vem de OUTRO repositório (instalado a partir dele), também esse
    repositório inteiro (um `git -C <ele> commit` grava no Pódio). Quando o Pódio está vendorizado no próprio
    repositório atendido, o repositório é o projeto: só o diretório do código conta."""
    forms = _path_forms(code_dir) + [r"\.claude/utils/podium(/|\b)", r"\.claude/podium(/|\b)"]
    repo = _code_repo(code_dir)
    if served is None or not _inside(served, repo):
        forms += _path_forms(repo) + [r"(?<![\w.-])" + re.escape(repo.name) + "/"]
    return re.compile("|".join(forms))


def judge(tool_name: str, tool_input: dict, cwd: str | None, state_dir: Path | None = None,
          code_dir: Path = CODE_DIR) -> str | None:
    """None = passa; texto = o motivo do veto."""
    here = Path(cwd or os.getcwd()).expanduser()
    # Sem isenção por cwd nem por repositório: no layout vendorizado o código mora DENTRO do repositório atendido,
    # e isentar o repositório desligava a guarda justamente ali (medido pela passada adversarial). Quem mexe no
    # Pódio é uma sessão fora dele (sem os hooks do Pódio), ou o /meta:adopt --update, que não grava por estas
    # ferramentas apontando o código.
    served = Path(state_dir).resolve().parent.parent if state_dir else None
    ti = tool_input if isinstance(tool_input, dict) else {}
    if tool_name in WRITE_TOOLS:
        raw = str(ti.get("file_path") or ti.get("notebook_path") or "")
        if not raw:
            return None
        target = Path(raw).expanduser()
        target = (target if target.is_absolute() else here / target).resolve()
        guarded = [code_dir] + ([Path(state_dir).resolve()] if state_dir else [])
        return REASON if any(_inside(target, g) for g in guarded) else None
    if tool_name == "Bash":
        cmd = str(ti.get("command") or "")
        if _bash_target(code_dir, served).search(cmd) and BASH_WRITE.search(cmd):
            return REASON
    return None
