#!/usr/bin/env bash
# PreToolUse(Write|Edit|MultiEdit|NotebookEdit) — a sessão não escreve nos RECIBOS DO CICLO (SAC-708, 2026-12-02).
#
# ── POR QUÊ ───────────────────────────────────────────────────────────────────────────────────────────────────
# O recibo (${XDG_STATE_HOME:-~/.local/state}/onion/cycle/receipts) é a prova de que o comando da casa rodou, e quem o
# escreve é só o hook posttooluse-cycle-receipt.sh. Escrita da sessão ali é forjar o recibo de um comando que não
# rodou, ou apagar o de um que rodou. Pelo Bash, no core, quem veta é o MOAT
# (a linha `deploy path` do ops/moat-targets.tsv) (core-only); este hook cobre as ferramentas de arquivo, que não passam
# pelo Bash. Molde: pretooluse-baton-grant-guard.sh.
#
# ── O QUE VETA ────────────────────────────────────────────────────────────────────────────────────────────────
# Write/Edit/MultiEdit/NotebookEdit cujo caminho, resolvido (realpath, segue symlink, `..` normalizado), cai dentro do
# diretório dos recibos. Ler passa (Read não é registrado aqui).
#
# ── TETO (honestidade) ────────────────────────────────────────────────────────────────────────────────────────
# Camada de CONFORMIDADE, não fronteira de segurança: no mesmo usuário Unix, um python ou um script em arquivo escreve o
# que quiser, e o $HOME indireto do SAC-690 fura o MOAT. Escape: nenhum por desenho (o recibo nasce só do hook).
input=$(cat)
base="${XDG_STATE_HOME:-${HOME:-/nonexistent}/.local/state}/onion/cycle/receipts"
if ! command -v python3 >/dev/null 2>&1; then
  # sem python não se lê o caminho com certeza: fecha só se o payload cita o diretório
  grep -qF 'onion/cycle/receipts' <<< "$input" && { echo "GUARDA-PRETOOLUSE (recibo do ciclo): escrita que cita os recibos e não pude analisar (python3 ausente). Negado." >&2; exit 2; }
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
if [ "$rc" = 3 ] || { [ "$rc" != 0 ] && grep -qF 'onion/cycle/receipts' <<< "$input"; }; then
  echo "GUARDA-PRETOOLUSE (recibo do ciclo): ${base} guarda os recibos dos comandos da casa (SAC-708). Só o hook posttooluse-cycle-receipt.sh os escreve; a sessão não cria, edita nem apaga. Para ter o recibo, rode o comando da casa pela ferramenta Skill. Negado." >&2
  exit 2
fi
exit 0
