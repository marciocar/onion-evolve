#!/usr/bin/env bash
# ===========================================================================
# session-transcript.sh — acha a CONVERSA de uma sessão do Claude Code pelo id ou pelo título, e a PASTA onde ela
# se retoma (core-only; lido pelo ops/session-open.sh e pelo ops/onion-attach.sh).
#
# Por que existe (2026-11-25): o session-open.sh tirava a pasta do registro de posse, e o registro é AMBÍGUO para a
# sessão dona de várias peças (a sessão de serviços casa 6 membros): o abridor recusava mesmo com --resume <id>. A pasta
# certa de uma retomada não é a do registro, é a do TRANSCRIPT: a conversa mora em
# ~/.claude/projects/<pasta codificada>/<id>.jsonl, e essa pasta é a de ONDE a sessão foi lançada. O `claude --resume <id>`
# a acha de qualquer pasta (projeto atual e worktrees dele, depois os outros projetos, se só UM tiver o id: https://code.claude.com/docs/en/sessions,
# lida em 2026-12-26), mas a doc não diz em que pasta a retomada por id roda: abrir na de nascimento evita a dúvida.
#
# Como se acha a pasta: a codificação do harness troca todo caractere fora de [A-Za-z0-9-] por «-» e por isso não se
# desfaz (/a/b.c e /a/b-c dão o mesmo nome). Então a pasta é o primeiro `cwd` gravado no transcript cuja codificação
# é IGUAL ao nome da pasta do transcript. O `cwd` mais recente (a worktree em que a sessão entrou depois) é só dito,
# em LAST_CWD: retomar de lá abriria o tmux noutro checkout.
#
# Uso:
#   session-transcript.sh by-id <id>          → TSV: mtime id pasta caminho último-cwd título (rc 1 nenhum · 5 mais de um)
#   session-transcript.sh by-title <nome>     → o mesmo TSV, uma linha por conversa cujo ÚLTIMO título é <nome>, da mais
#                                               recente para a mais antiga (rc 1 nenhuma)
#   session-transcript.sh unread <pasta>      → quantas conversas nascidas naquela pasta não se leem (a própria pasta de
#                                               conversas dela, ilegível, conta 1; ausente, 0)
# Opção: --projects <dir> (padrão ${SESSION_TRANSCRIPT_PROJECTS:-~/.claude/projects}). Teto da busca por título:
# SESSION_TRANSCRIPT_TIMEOUT segundos (padrão 60); estouro sai com rc 2, nunca «nenhuma».
# Campo que não se mede vira «-» (ex.: pasta sem cwd compatível). Só lê: do transcript lê o título e os `cwd`, nunca a
# conversa. Saída: 0 achou · 1 nenhum · 2 uso ou leitura que falhou · 5 ambíguo (by-id com o mesmo id em duas pastas) ·
# 6 by-title sem achado e com conversa que não se leu (KG-6, 2026-12-16: não é «nenhuma»; com achado, abre e avisa).
# Bancada: run_onion_attach_selftests e run_session_open_selftests (lint-selftest.sh).
# ===========================================================================
set -uo pipefail

PROJECTS="${SESSION_TRANSCRIPT_PROJECTS:-${HOME}/.claude/projects}"
_usage() { printf 'uso: session-transcript.sh by-id <id> | by-title <nome> | unread <pasta> [--projects <dir>]\n' >&2; exit 2; }
[ $# -ge 2 ] || _usage
MODE="$1" KEY="$2"; shift 2
while [ $# -gt 0 ]; do
  case "$1" in
    --projects) shift; PROJECTS="${1:-}"; [ -n "${PROJECTS}" ] || _usage ;;
    *) _usage ;;
  esac
  shift
done
command -v python3 >/dev/null 2>&1 || { echo "session-transcript: python3 ausente" >&2; exit 2; }
# pasta de projetos ausente ou ilegível NÃO é «nenhuma conversa» (quem chama sugeriria abrir uma nova): rc 2
[ -d "${PROJECTS}" ] && [ -r "${PROJECTS}" ] && [ -x "${PROJECTS}" ] || { echo "session-transcript: não li a pasta de projetos ${PROJECTS}" >&2; exit 2; }

# as pastas de conversa que não se leem e, nas que se leem, os transcritos sem permissão. Só o nível da conversa: o
# transcrito de subagente, mais fundo, não é conversa que se retome. $@ = as pastas
_unread_dirs() { local d n=0; for d in "$@"; do [ -d "${d}" ] || continue; { [ -r "${d}" ] && [ -x "${d}" ]; } || n=$((n + 1)); done; printf '%s' "${n}"; }
_unread_files() { local d f n=0; for d in "$@"; do for f in "${d%/}"/*.jsonl; do [ -f "${f}" ] && [ ! -r "${f}" ] && n=$((n + 1)); done; done; printf '%s' "${n}"; }

UNREAD=0 grc=0
case "${MODE}" in
  unread)
    e="${PROJECTS}/$(sed 's#[^A-Za-z0-9-]#-#g' <<< "${KEY}")"
    printf '%s\n' "$(( $(_unread_dirs "${e}") + $(_unread_files "${e}") ))"; exit 0 ;;
  by-id)
    [[ "${KEY}" =~ ^[A-Za-z0-9][A-Za-z0-9-]{7,63}$ ]] || { echo "session-transcript: id inválido: «${KEY}»" >&2; exit 2; }
    # o id é o nome do arquivo: nenhuma varredura de conteúdo
    files="$(find "${PROJECTS}" -mindepth 2 -maxdepth 2 -type f -name "${KEY}.jsonl" 2>/dev/null)"
    # pasta que não se lê pode guardar o id: sem achado, não é «nenhum»
    if [ -z "${files}" ] && [ "$(_unread_dirs "${PROJECTS}"/*/)" -gt 0 ]; then
      echo "session-transcript: há pasta de conversas que não se lê em ${PROJECTS}: não sei se o id ${KEY} está nela" >&2; exit 2
    fi ;;
  by-title)
    [[ "${KEY}" =~ ^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$ ]] || { echo "session-transcript: nome inválido: «${KEY}»" >&2; exit 2; }
    # pré-filtro em C (o título aparece em algum ponto do arquivo); o ÚLTIMO título é conferido no python
    # TETO (SAC-1246, 2026-12-14): esta é a única busca de CONTEÚDO da casa sobre todos os transcritos, e um ugrep sem
    # teto na mesma pasta levou a carga da VPS a 36. `timeout -k` sinaliza o PRÓPRIO grupo de processos no estouro, e
    # por isso mata o grep e qualquer neto. Medido em 14/12: com `setsid` DENTRO do timeout, o neto escapa do grupo e
    # sobrevive (1 de 2); por isso não há setsid aqui. rc 124/137 = estourou: não é «nenhuma» (rc 2).
    files="$(timeout -k 5 "${SESSION_TRANSCRIPT_TIMEOUT:-60}" nice -n 19 \
      grep -rlF --include='*.jsonl' -- "\"customTitle\":\"${KEY}\"" "${PROJECTS}" 2>/dev/null)"; grc=$?
    if [ "${grc}" -eq 124 ] || [ "${grc}" -eq 137 ]; then
      echo "session-transcript: a busca por «${KEY}» em ${PROJECTS} estourou o teto de ${SESSION_TRANSCRIPT_TIMEOUT:-60}s (SESSION_TRANSCRIPT_TIMEOUT): não sei se há conversa" >&2
      exit 2
    fi
    UNREAD=$(( $(_unread_dirs "${PROJECTS}"/*/) + $(_unread_files "${PROJECTS}"/*/) )) ;;
  *) _usage ;;
esac
# sem achado: conversa que não se leu (rc 6) e erro de leitura do grep (rc 2) não são «nenhuma» (rc 1)
_none() {
  [ "${UNREAD}" -eq 0 ] || { echo "session-transcript: não consegui ler ${UNREAD} conversa(s) em ${PROJECTS}: não sei se há conversa «${KEY}»" >&2; exit 6; }
  [ "${grc}" -ne 2 ] || { echo "session-transcript: erro de leitura em ${PROJECTS}: não sei se há conversa «${KEY}»" >&2; exit 2; }
  exit 1
}
[ -n "${files}" ] || _none

out="$(python3 -I -c '
import json, os, re, sys
mode, key = sys.argv[1], sys.argv[2]
enc = lambda p: re.sub(r"[^A-Za-z0-9-]", "-", p)
rows = []
for path in sys.stdin.read().splitlines():
    if not path: continue
    folder = os.path.basename(os.path.dirname(path))
    title, launch, last = None, None, None
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                if "\"customTitle\"" in line or "\"cwd\"" in line:
                    try: d = json.loads(line)
                    except ValueError: continue
                    if not isinstance(d, dict): continue
                    t = d.get("customTitle")
                    if isinstance(t, str): title = t
                    c = d.get("cwd")
                    if isinstance(c, str) and c:
                        last = c
                        if launch is None and enc(c) == folder: launch = c
        m = int(os.stat(path).st_mtime)
    except OSError:
        continue
    if mode == "by-title" and title != key: continue
    sid = os.path.basename(path)[:-len(".jsonl")]
    clean = lambda v: (v or "-").replace("\t", " ").replace("\n", " ")
    rows.append((m, sid, clean(launch), path, clean(last), clean(title)))
rows.sort(key=lambda r: -r[0])
for r in rows: print("\t".join(str(v) for v in r))
' "${MODE}" "${KEY}" <<< "${files}")" || exit 2
if [ -z "${out}" ]; then
  # by-id: o arquivo existe (o find o achou) e não deu linha, então não se leu
  [ "${MODE}" != by-id ] || { echo "session-transcript: não consegui ler a conversa ${KEY} em ${PROJECTS}" >&2; exit 2; }
  _none
fi
if [ "${UNREAD}" -gt 0 ] || [ "${grc}" -eq 2 ]; then
  echo "session-transcript: ⚠️ parte de ${PROJECTS} não se leu (${UNREAD} conversa(s)): pode haver conversa «${KEY}» mais recente fora da lista" >&2
fi
printf '%s\n' "${out}"
if [ "${MODE}" = by-id ] && [ "$(wc -l <<< "${out}")" -gt 1 ]; then
  echo "session-transcript: o id ${KEY} tem transcript em mais de uma pasta: ambíguo" >&2; exit 5
fi
exit 0
