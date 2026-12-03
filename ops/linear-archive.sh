#!/usr/bin/env bash
# =============================================================================
# linear-archive.sh — o teto de ativos do Linear vira maquinaria: acima do limiar, backup integral e arquivamento dos
# concluídos e cancelados (core-only, SAC-727; peça (1) do SAC-605).
#
# POR QUE EXISTE: o plano grátis do Linear tem teto de 250 issues ativas, e em 02/12 ele barrou criação de card duas
# vezes no mesmo dia. O arquivamento à mão (memória linear-archive-above-230) não segurou. Em 03/12 a limpeza manual
# arquivou 193 cards e, por engano, um épico com fatias abertas (SAC-707), que precisou de item.unarchive. A cura é
# a batida: o pulso da batuta chama este script, que só age acima do limiar e nunca toca card aberto.
#
# Uso:
#   bash ops/linear-archive.sh [--apply] [--threshold N] [--min-age-hours H] [--max N] [--list-limit N]
#     sem --apply (PADRÃO): DRY-RUN — mede, diz quantos ativos e quais arquivaria; não grava backup nem arquiva.
#     --apply              backup e arquivamento de verdade (a única forma de escrever no Linear).
#     A saída é UMA linha de resultado (o que o pulso imprime) + as linhas do que ficou pela regra.
#     --threshold N        limiar de ativos (padrão 230; o teto do plano é 250). Ativos ≤ N: nada a fazer.
#     --min-age-hours H    só arquiva o que fechou há pelo menos H horas (padrão 24; completedAt/canceledAt).
#     --max N              no máximo N arquivamentos por rodada (padrão 15): limita as chamadas de API e o tempo da batida.
#                          Medido em 2026-12-03 no Linear real: releitura integral 1,6–2,8 s por card, leitura curta 0,36 s;
#                          15 cards ≈ 55 s de rodada (30 passariam de 100 s). O resto fica para a batida seguinte.
#     --list-limit N       teto da leitura de ativos (padrão 2000). Leitura truncada = NÃO MEDI (nunca conta parcial).
#
# A REGRA (o que NUNCA se arquiva):
#   · card aberto: só state.type completed|canceled é candidato;
#   · ÉPICO COM FATIA ABERTA: card cujo identificador é o parent de um card aberto na lista de ativos — e, de novo, na
#     releitura integral (o backup): toda subtask recursiva tem de estar concluída ou cancelada, e a hierarquia não
#     pode vir truncada (truncada não prova nada, fica);
#   · SUBTAREFA DE CARD EM CICLO: card cujo parent está aberto (a fatia fechada fica com o épico até ele fechar);
#   · fechado há menos de --min-age-hours.
# FAIL-CLOSED: no --apply, o backup de TODOS os candidatos vem ANTES de qualquer arquivamento. O backup é o JSON
# integral do `tm.sh item.read <ID>` (descrição, comentários, atividade, hierarquia, anexos), gravado em
# ${ONION_LINEAR_BACKUP_ROOT:-~/.local/share/onion}/linear-backup-AAAA-MM-DD/<ID>.json (0600), conferido (JSON, mesmo
# identificador). UM backup falho = NENHUM arquivamento na rodada (rc 1). Leitura de ativos que falha, não é JSON ou
# vem truncada = rc 2 «NÃO MEDI», nunca «0 ativos». O arquivamento é o verbo do adapter (`item.archive`, que relê o
# archivedAt); cada resultado vai para archive-log.tsv no diretório do backup.
# Concorrência: um flock no diretório raiz do backup; outra rodada em curso = sai 0 dizendo isso.
#
# Exit: 0 = medido (nada a fazer, dry-run, ou tudo arquivado) · 1 = backup falho (nada arquivado) ou arquivamento que
#       falhou · 2 = NÃO MEDI (leitura do task manager) · 3 = uso inválido.
# Env (bancada): ONION_LINEAR_ARCHIVE_TM=<tm.sh> (um task manager falso) · ONION_LINEAR_BACKUP_ROOT=<dir> ·
#       ONION_LINEAR_ARCHIVE_NOW=<epoch> (o «agora» da idade e da data do diretório) ·
#       ONION_LINEAR_ARCHIVE_FLOCK=<binário> (o flock; um nome inexistente simula a máquina sem ele).
# ÚLTIMA MILHA: logo antes de cada item.archive, uma leitura curta (item.read --lean: estado e fatias de 1 nível); card ou
#       fatia direta reaberta depois da releitura fica. Resta a janela de UMA chamada, e a neta reaberta nesse meio
#       só a releitura integral via (minutos antes).
# LIMITES DECLARADOS: só o adapter do Linear tem item.list/item.archive (outro provider = rc 2).
#       FOME: o tudo-ou-nada do backup faz um card cuja releitura falha SEMPRE travar o arquivamento da rodada; a linha
#       de rc 1 nomeia o card, e a cura é humana (ler o erro, ou arquivá-lo à mão com backup). A releitura não vê fatia
#       já arquivada nem de equipe que a chave não enxerga (o adapter lê `children` sem arquivados). Desarquivar não é deste
#       script (o verbo item.unarchive ainda não está na main). O teto conta o workspace inteiro (todas as equipes).
# Determinístico, sem LLM. Exercitado por lint-selftest.sh (run_linear_archive_selftests).
# =============================================================================
set -uo pipefail
APPLY=0; THRESHOLD=230; MIN_AGE_H=24; MAX=15; LIST_LIMIT=2000
_num() { case "$2" in ''|*[!0-9]*) echo "linear-archive: $1 exige inteiro não negativo: '$2'" >&2; exit 3 ;; esac; }
while [ $# -gt 0 ]; do
  case "$1" in
    --apply) APPLY=1 ;;
    --threshold) shift; _num --threshold "${1:-}"; THRESHOLD="$1" ;;
    --min-age-hours) shift; _num --min-age-hours "${1:-}"; MIN_AGE_H="$1" ;;
    --max) shift; _num --max "${1:-}"; MAX="$1" ;;
    --list-limit) shift; _num --list-limit "${1:-}"; LIST_LIMIT="$1" ;;
    -h|--help) sed -n '2,/^# ====/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "linear-archive: opção desconhecida: $1" >&2; exit 3 ;;
  esac
  shift
done
[ "${LIST_LIMIT}" -ge 1 ] || { echo "linear-archive: --list-limit exige ao menos 1" >&2; exit 3; }
command -v python3 >/dev/null 2>&1 || { echo "linear-archive: python3 ausente — NÃO MEDI" >&2; exit 2; }

ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
TM="${ONION_LINEAR_ARCHIVE_TM:-${ROOT}/.claude/utils/task-manager/tm.sh}"
[ -f "${TM}" ] || { echo "linear-archive: NÃO MEDI — ${TM} ausente" >&2; exit 2; }
NOW="${ONION_LINEAR_ARCHIVE_NOW:-$(date -u +%s)}"
_num ONION_LINEAR_ARCHIVE_NOW "${NOW}"
BROOT="${ONION_LINEAR_BACKUP_ROOT:-${XDG_DATA_HOME:-${HOME}/.local/share}/onion}"
BDIR="${BROOT}/linear-backup-$(date -u -d "@${NOW}" +%Y-%m-%d)"
TMPD="$(mktemp -d)"; trap 'rm -rf "${TMPD}"' EXIT

# ── 1. ativos: UMA leitura, sem arquivados; falha, não-JSON ou truncada = NÃO MEDI ──
if ! timeout 120 bash "${TM}" item.list --limit "${LIST_LIMIT}" > "${TMPD}/list.json" 2> "${TMPD}/list.err"; then
  echo "linear-archive: NÃO MEDI os ativos — tm.sh item.list falhou: $(head -c 200 "${TMPD}/list.err" | tr '\n' ' ')" >&2; exit 2
fi

# ── 2. a seleção (Python): limiar, candidatos e o que fica, com o motivo ──
python3 -I - "${TMPD}/list.json" "${THRESHOLD}" "${MIN_AGE_H}" "${MAX}" "${NOW}" > "${TMPD}/plan.tsv" 2> "${TMPD}/plan.err" <<'PY'
import json, sys, datetime
path, threshold, min_age_h, cap, now = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5])
try:
    d = json.load(open(path, encoding="utf-8"))
except Exception as e:
    print(f"lista de ativos não é JSON: {e}", file=sys.stderr); sys.exit(2)
if not isinstance(d, dict) or not isinstance(d.get("issues"), list):
    print("lista de ativos sem «issues»", file=sys.stderr); sys.exit(2)
if d.get("truncated") is not False:
    print(f"lista de ativos TRUNCADA (ou sem a chave «truncated») em {len(d['issues'])}: a contagem seria parcial (suba --list-limit)", file=sys.stderr); sys.exit(2)
if d.get("include_archived") is not False:
    print("a lista veio com arquivados (ou sem a chave «include_archived»): não conta ativos", file=sys.stderr); sys.exit(2)
CLOSED = ("completed", "canceled")
issues = d["issues"]
def stype(i): return ((i.get("state") or {}).get("type") or "")
def pid(i): return ((i.get("parent") or {}).get("identifier") or "")
state_of = {i.get("identifier"): stype(i) for i in issues}
parent_of = {i.get("identifier"): pid(i) for i in issues}
# A regra: TODO ancestral de card aberto fica, não só a mãe direta. Sem isso, o épico fechado com filha fechada e neta
# aberta seria relido a cada batida, ocupando vaga do --max sem nunca arquivar (achado da 2ª passada isolada).
open_parents = set()
for i in issues:
    if stype(i) in CLOSED: continue
    p, seen = pid(i), set()
    while p and p not in seen:
        open_parents.add(p); seen.add(p); p = parent_of.get(p, "")
def ts(s):
    try: return int(datetime.datetime.fromisoformat(s.replace("Z", "+00:00")).timestamp())
    except Exception: return None
active = len(issues)
print(f"ACTIVE\t{active}")  # a decisão do limiar é do bash, num lugar só
picked = 0
for i in sorted(issues, key=lambda x: (x.get("completedAt") or x.get("canceledAt") or x.get("updatedAt") or "")):
    ident, st = i.get("identifier") or "", stype(i)
    if st not in CLOSED:
        continue
    closed_at = ts(i.get("completedAt") or i.get("canceledAt") or i.get("updatedAt") or "")
    if ident in open_parents:
        print(f"KEEP\t{ident}\tépico com fatia aberta"); continue
    p = pid(i)
    if p and state_of.get(p, "") not in CLOSED and p in state_of:
        print(f"KEEP\t{ident}\tsubtarefa de {p}, que segue aberto"); continue
    if closed_at is None:
        print(f"KEEP\t{ident}\tsem data de fechamento legível"); continue
    if now - closed_at < min_age_h * 3600:
        continue  # recente: não é bloqueio, só espera a idade
    if picked >= cap:
        print(f"CAPPED\t{ident}"); continue
    picked += 1
    print(f"CAND\t{ident}\t{st}")
PY
_prc=$?
if [ "${_prc}" -ne 0 ]; then echo "linear-archive: NÃO MEDI — $(head -c 300 "${TMPD}/plan.err" | tr '\n' ' ')" >&2; exit 2; fi
ACTIVE="$(awk -F'\t' '$1=="ACTIVE"{print $2}' "${TMPD}/plan.tsv")"
mapfile -t CANDS < <(awk -F'\t' '$1=="CAND"{print $2}' "${TMPD}/plan.tsv")
mapfile -t KEEPS < <(awk -F'\t' '$1=="KEEP"{print $2" ("$3")"}' "${TMPD}/plan.tsv")
NCAP="$(awk -F'\t' '$1=="CAPPED"' "${TMPD}/plan.tsv" | wc -l)"
_keep_line() { [ "${#KEEPS[@]}" -eq 0 ] || echo "- fica (regra): ${KEEPS[*]}"; }

if [ "${ACTIVE}" -le "${THRESHOLD}" ]; then
  echo "linear-archive: ${ACTIVE} ativo(s), limiar ${THRESHOLD}: nada a fazer"; exit 0
fi
MODE="dry-run"; [ "${APPLY}" = 1 ] && MODE="apply"
if [ "${#CANDS[@]}" -eq 0 ]; then
  echo "linear-archive: ${ACTIVE} ativo(s) ACIMA do limiar ${THRESHOLD} — LINEAR_OVER_THRESHOLD, e nenhum fechado elegível (idade ≥ ${MIN_AGE_H} h, fora da regra)"
  _keep_line; exit 0
fi
if [ "${APPLY}" != 1 ]; then
  echo "linear-archive: ${ACTIVE} ativo(s) ACIMA do limiar ${THRESHOLD} — dry-run: arquivaria ${#CANDS[@]}$([ "${NCAP}" -gt 0 ] && echo " (mais ${NCAP} acima do --max ${MAX})"): ${CANDS[*]}"
  _keep_line; echo "- para arquivar de verdade: bash ops/linear-archive.sh --apply"; exit 0
fi

# ── 3. --apply: lock, backup de TODOS, conferido; um falho = nada arquivado ──
umask 077
mkdir -p "${BDIR}" || { echo "linear-archive: BACKUP FALHOU — não criei ${BDIR}; nada arquivado" >&2; exit 1; }
chmod 700 "${BDIR}" 2>/dev/null
exec 9> "${BROOT}/.linear-archive.lock" || { echo "linear-archive: BACKUP FALHOU — lock em ${BROOT} inacessível; nada arquivado" >&2; exit 1; }
LOCKNOTE=""
FLOCK="${ONION_LINEAR_ARCHIVE_FLOCK:-flock}"   # bancada: um nome inexistente simula a máquina sem flock
if ! command -v "${FLOCK}" >/dev/null 2>&1; then LOCKNOTE=" · SEM LOCK (flock ausente)"
elif ! "${FLOCK}" -n 9; then echo "linear-archive: outra rodada em curso (lock); nada feito"; exit 0; fi
BFAIL=(); BOK=()
for id in "${CANDS[@]}"; do
  out="${BDIR}/${id}.json"
  if timeout 120 bash "${TM}" item.read "${id}" > "${out}.part" 2> "${TMPD}/read.err" \
     && python3 -I - "${out}.part" "${id}" 2> "${TMPD}/check.err" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
ident = sys.argv[2]
if not isinstance(d, dict) or d.get("identifier") != ident:
    print(f"backup de {ident} não traz o mesmo identificador", file=sys.stderr); sys.exit(1)
if d.get("read_mode") != "full":
    print(f"backup de {ident} não é a leitura integral (read_mode={d.get('read_mode')})", file=sys.stderr); sys.exit(1)
tr = d.get("truncated")
if not isinstance(tr, dict) or any(tr.get(k) is not False for k in ("comments", "activity", "attachments", "hierarchy")):
    print(f"backup de {ident} veio truncado ou sem o carimbo de truncagem: {tr}", file=sys.stderr); sys.exit(1)
CLOSED = ("completed", "canceled")
if ((d.get("state") or {}).get("type")) not in CLOSED:
    print(f"{ident} não está fechado na releitura (state={(d.get('state') or {}).get('type')})", file=sys.stderr); sys.exit(3)
h = d.get("hierarchy")
if not isinstance(h, dict) or h.get("truncated") is not False or not isinstance(h.get("subtasks"), list):
    print(f"hierarquia de {ident} ausente ou truncada: não prova que as fatias fecharam", file=sys.stderr); sys.exit(3)
def walk(xs):
    for x in xs:
        if ((x.get("state") or {}).get("type")) not in CLOSED: yield x.get("identifier") or "?"
        yield from walk(x.get("subtasks") or [])
open_kids = list(walk(h["subtasks"]))
if open_kids:
    print(f"{ident} é épico com fatia aberta na releitura: {', '.join(open_kids)}", file=sys.stderr); sys.exit(3)
par = h.get("parent")
if isinstance(par, dict) and ((par.get("state") or {}).get("type")) not in CLOSED:
    print(f"{ident} é subtarefa de {par.get('identifier')}, que segue aberto na releitura", file=sys.stderr); sys.exit(3)
PY
  then mv -f "${out}.part" "${out}"; BOK+=("${id}")
  else
    _crc=$?
    rm -f "${out}.part"
    if [ "${_crc}" = 3 ]; then KEEPS+=("${id} (releitura: $(head -c 200 "${TMPD}/check.err" | tr '\n' ' ' | sed 's/ *$//'))")
    else BFAIL+=("${id}: $(cat "${TMPD}/read.err" "${TMPD}/check.err" 2>/dev/null | head -c 200 | tr '\n' ' ')"); fi
  fi
  : > "${TMPD}/check.err"
done
if [ "${#BFAIL[@]}" -gt 0 ]; then
  echo "linear-archive: BACKUP FALHOU em ${#BFAIL[@]} card(s) — NADA arquivado nesta rodada (fail-closed)" >&2
  printf -- '- %s\n' "${BFAIL[@]}" >&2
  exit 1
fi

# ── 4. arquivamento, um a um, pelo verbo do adapter (que relê o archivedAt) ──
LOG="${BDIR}/archive-log.tsv"; [ -s "${LOG}" ] || printf 'hora\tid\tresultado\tdetalhe\n' > "${LOG}"
OK=(); AFAIL=()
for id in ${BOK[@]+"${BOK[@]}"}; do
  # ÚLTIMA MILHA (R1 da revisão isolada): entre a releitura e o arquivamento passam minutos; quem reabriu o card ou uma
  # fatia direta nesse meio fica. Uma leitura curta (estado + fatias de 1 nível), logo antes da mutação. Ilegível = não arquiva.
  if ! timeout 60 bash "${TM}" item.read "${id}" --lean > "${TMPD}/lean.json" 2> "${TMPD}/lean.err"; then
    AFAIL+=("${id}"); printf '%s\t%s\tFAILED\t%s\n' "$(date -u +%FT%TZ)" "${id}" "última milha ilegível: $(tr -d '\n\t' < "${TMPD}/lean.err" | head -c 200)" >> "${LOG}"; continue
  fi
  if ! _lm="$(python3 -I -c 'import json,sys
d = json.load(open(sys.argv[1])); C = ("completed", "canceled")
if d.get("identifier") != sys.argv[2]: print("leitura curta de outro card"); sys.exit(1)
if ((d.get("state") or {}).get("type")) not in C: print("reaberto depois da releitura"); sys.exit(1)
ch = d.get("children")
if not isinstance(ch, dict) or not isinstance(ch.get("nodes"), list): print("leitura curta sem as fatias: não prova que seguem fechadas"); sys.exit(1)
k = [c.get("identifier") or "?" for c in ch["nodes"] if ((c.get("state") or {}).get("type")) not in C]
if k: print("fatia reaberta depois da releitura: " + ", ".join(k)); sys.exit(1)' "${TMPD}/lean.json" "${id}" 2>&1 | tr -d '\n\t' | head -c 300)"; then
    KEEPS+=("${id} (última milha: ${_lm})"); printf '%s\t%s\tkept\t%s\n' "$(date -u +%FT%TZ)" "${id}" "${_lm}" >> "${LOG}"; continue
  fi
  if timeout 60 bash "${TM}" item.archive "${id}" > "${TMPD}/arch.json" 2> "${TMPD}/arch.err" \
     && python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d.get("archived") is True else 1)' "${TMPD}/arch.json" 2>/dev/null; then
    OK+=("${id}"); printf '%s\t%s\tarchived\t%s\n' "$(date -u +%FT%TZ)" "${id}" "$(tr -d '\n\t' < "${TMPD}/arch.json" | head -c 300)" >> "${LOG}"
  else
    AFAIL+=("${id}"); printf '%s\t%s\tFAILED\t%s\n' "$(date -u +%FT%TZ)" "${id}" "$(tr -d '\n\t' < "${TMPD}/arch.err" | head -c 300)" >> "${LOG}"
  fi
done
echo "linear-archive: ${ACTIVE} ativo(s) ACIMA do limiar ${THRESHOLD} — arquivados ${#OK[@]} (backup em ${BDIR})${LOCKNOTE}$([ "${#AFAIL[@]}" -gt 0 ] && echo "; FALHARAM ${#AFAIL[@]}: ${AFAIL[*]}")"
_keep_line
[ "${#AFAIL[@]}" -eq 0 ] || exit 1
exit 0
