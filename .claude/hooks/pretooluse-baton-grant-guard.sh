#!/usr/bin/env bash
# PreToolUse(Write|Edit|MultiEdit|NotebookEdit) — a sessão não escreve no ESTADO DA BATUTA (SAC-671, 2026-12-02).
#
# ── POR QUÊ ───────────────────────────────────────────────────────────────────────────────────────────────────
# A concessão de batuta (${XDG_STATE_HOME:-~/.local/state}/onion/baton/grant) libera o --maestro do merge verificado
# pela sessão, no prazo e no escopo que o maestro DIGITOU. Quem a escreve é só o hook UserPromptSubmit
# (.claude/utils/approval/baton_grant.py). Escrita da sessão nesse diretório é se autoconceder, ou apagar o diário de
# atos que o maestro lê. Pelo Bash quem veta é o MOAT (a linha `deploy path` do ops/moat-targets.tsv) (core-only); este
# hook cobre as ferramentas de arquivo, que não passam pelo Bash.
#
# ── O QUE VETA ────────────────────────────────────────────────────────────────────────────────────────────────
# Write/Edit/MultiEdit/NotebookEdit cujo caminho, resolvido (realpath, segue symlink, `..` normalizado), cai dentro do
# diretório da batuta. Ler passa (Read não é registrado aqui).
#
# ── TETO (honestidade) ────────────────────────────────────────────────────────────────────────────────────────
# Camada de CONFORMIDADE, não fronteira de segurança: no mesmo usuário Unix, um python ou um script em arquivo escreve o
# que quiser. A fronteira é a F0 da cadeia de delegação (D_DELEGATION_CHAIN_AUTONOMY_1202: a sessão noutra conta).
# Escape: nenhum por desenho; o maestro concede pela frase e revoga com «solta a batuta».
input=$(cat)
base="${XDG_STATE_HOME:-${HOME:-/nonexistent}/.local/state}/onion/baton"
if ! command -v python3 >/dev/null 2>&1; then
  # sem python não se lê o caminho com certeza: fecha só se o payload cita o diretório
  grep -qF 'onion/baton' <<< "$input" && { echo "GUARDA-PRETOOLUSE (batuta): escrita que cita o estado da batuta e não pude analisar (python3 ausente). Negado." >&2; exit 2; }
  exit 0
fi
BASE="$base" python3 -I -c '
import json, os, sys
try:
    d = json.loads(sys.stdin.read() or "{}")
except ValueError:
    sys.exit(0)
ti = d.get("tool_input") if isinstance(d, dict) else None
if not isinstance(ti, dict):
    sys.exit(0)
base = os.path.realpath(os.environ["BASE"])
for k in ("file_path", "notebook_path", "path"):
    p = ti.get(k)
    if not isinstance(p, str) or not p:
        continue
    p = os.path.expanduser(p)
    if not os.path.isabs(p):
        p = os.path.join(str(d.get("cwd") or os.getcwd()), p)
    r = os.path.realpath(p)
    if r == base or r.startswith(base + os.sep):
        sys.exit(3)
sys.exit(0)
' <<< "$input"
rc=$?
if [ "$rc" = 3 ] || { [ "$rc" != 0 ] && grep -qF 'onion/baton' <<< "$input"; }; then
  echo "GUARDA-PRETOOLUSE (batuta): ${base} é o estado da batuta (a concessão do maestro e o diário de atos, SAC-671). A sessão não cria, edita nem apaga: a concessão nasce só da frase que o maestro DIGITA («batuta dourada até 18h») e cai com «solta a batuta» ou com o prazo. Negado." >&2
  exit 2
fi
exit 0
