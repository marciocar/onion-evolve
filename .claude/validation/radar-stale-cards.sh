#!/usr/bin/env bash
# ===========================================================================
# radar-stale-cards.sh — o eixo VENCIDO do radar de mundo vira CARD pronto na batida da batuta (KG-280, 2026-12-21).
#
# Por que existe: em 21/12, 5 dos 7 eixos do /meta:radar tinham passado dos 45 dias. A REGRA 65 (Radar de mundo com
# baseline DATADA por eixo) só avisava no lint, e aviso de lint não vira trabalho. Decisão do maestro (21/12), verbatim:
# «pode seguir com o eixo vencido como trabalho pronto na batida se for o melhor para realmente entregar valor e
# facilitar o fluxo». A batida já despacha card `[core]` pronto quando há vaga; por isso o eixo vencido vira CARD, sem
# caminho novo de despacho. A MOAT W7 continua: o radar NUNCA roda por cron. Este script só abre e fecha cards; quem
# roda o /meta:radar é a sessão, quando pega o card.
#
# O que faz, por eixo de docs/onion/radar-baselines.yaml (a mesma régua da REGRA 65, do radar-age.sh):
#   vencido (idade > limiar) ou nunca rodado, sem card aberto → cria «[core] Radar: rodar o eixo <id> vencido (<N>d)»
#     pelo `tm.sh item.create --origin achado --priority 2`, com --related (cards fechados do mesmo eixo) ou --no-match;
#   vencido com card aberto → nada (idempotente: a chave é o título «Radar: rodar o eixo <id> vencido», achada pelo
#     `tm.sh search.query`; o corpo leva também o marcador `radar-stale-axis: <id>`);
#   em dia com card aberto → comenta e fecha (`status.transition <id> Done`).
#
# Uso:  bash .claude/validation/radar-stale-cards.sh [--check|--apply] [--baselines <arquivo>]
#       --check (padrão) é dry-run: lê o task manager e diz o que faria, sem escrever.
# Env:  ONION_RADAR_BASELINES (o mesmo da REGRA 65) · RADAR_STALE_DAYS (o limiar, via radar-age.sh)
#       RADAR_STALE_TM=<tm.sh> (bancada: o task manager falso) · RADAR_STALE_DONE_STATE (padrão Done)
# Exit: 0 = medido e feito (inclusive «nada a fazer») · 2 = NÃO MEDIU (yaml ausente ou ilegível, data ilegível,
#       ambiente sem conversão de data, tm.sh ou python3 que falhou). Falha nunca vira «zero vencidos».
# Limite declarado: card que caiu no armazém kg local pela cota do Linear não aparece no search.query do Linear.
# Determinístico, sem LLM. Exercitado por lint-selftest.sh (run_radar_stale_cards_selftests).
# ===========================================================================
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${HERE}/../.." && pwd)"
MODE="check"; BL="${ONION_RADAR_BASELINES:-${ROOT}/docs/onion/radar-baselines.yaml}"
while [ $# -gt 0 ]; do
  case "$1" in
    --check) MODE="check" ;;
    --apply) MODE="apply" ;;
    --baselines) [ -n "${2:-}" ] || { echo "radar-stale-cards: --baselines exige um arquivo" >&2; exit 2; }; shift; BL="$1" ;;
    *) echo "radar-stale-cards: opção desconhecida: $1" >&2; exit 2 ;;
  esac
  shift
done
TM="${RADAR_STALE_TM:-${ROOT}/.claude/utils/task-manager/tm.sh}"
DONE_STATE="${RADAR_STALE_DONE_STATE:-Done}"

nm() { echo "radar-stale-cards: NÃO MEDIDO — $*" >&2; exit 2; }
. "${HERE}/radar-age.sh" 2>/dev/null || nm "a régua (radar-age.sh) não carregou"
command -v python3 >/dev/null 2>&1 || nm "python3 ausente (lê o JSON do tm.sh)"
[ -f "${BL}" ] && [ -r "${BL}" ] || nm "baselines ausente ou ilegível: ${BL}"

# ── 1. medir os eixos (o mesmo corte de linha da REGRA 65: comentário fora, `- id:`, `last_run:`, `never_run:`) ──
STALE_DAYS="$(radar_stale_days)"
case "${STALE_DAYS}" in ''|*[!0-9]*) nm "limiar ilegível (${STALE_DAYS})" ;; esac
NOW="$(date +%s)"
AX=(); ST=(); AG=()
axis=""; lr=""; has_nr=0
_flush() {
  [ -n "${axis}" ] || return 0
  if [ -n "${lr}" ]; then
    grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' <<< "${lr}" || nm "eixo '${axis}' com last_run ilegível ('${lr}')"
    local e; e="$(radar_date_epoch "${lr}")"
    [ "${e}" -gt 0 ] 2>/dev/null || nm "o ambiente não converte a data do eixo '${axis}' (${lr})"
    local age=$(( (NOW - e) / 86400 ))
    AX+=("${axis}"); AG+=("${age}")
    if [ "${age}" -gt "${STALE_DAYS}" ]; then ST+=("stale"); else ST+=("ok"); fi
  elif [ "${has_nr}" -eq 1 ]; then
    AX+=("${axis}"); AG+=("nunca"); ST+=("stale")
  else
    nm "eixo '${axis}' sem last_run e sem never_run declarado"
  fi
  return 0
}
while IFS= read -r line || [ -n "${line}" ]; do
  _t="${line#"${line%%[![:space:]]*}"}"
  [ "${_t#\#}" = "${_t}" ] || continue
  case "${line}" in
    *"- id: "*) _flush; axis="${line#*- id: }"; axis="${axis%%[[:space:]#]*}"; lr=""; has_nr=0 ;;
    *"never_run:"*) has_nr=1 ;;
    *"last_run: "*) lr="${line#*last_run: }"; lr="${lr%%[[:space:]#]*}" ;;
  esac
done < "${BL}"
_flush
[ "${#AX[@]}" -gt 0 ] || nm "nenhum eixo legível em ${BL}"

# ── 2. por eixo: achar o card (aberto e fechados) e agir ────────────────────────────────────────────
TMPD="$(mktemp -d)"; trap 'rm -rf "${TMPD}"' EXIT
n_stale=0; n_create=0; n_close=0; n_keep=0
verb_create="cria"; verb_close="fecha"; [ "${MODE}" = check ] && { verb_create="CRIARIA"; verb_close="FECHARIA"; }
for i in "${!AX[@]}"; do
  a="${AX[$i]}"; s="${ST[$i]}"; age="${AG[$i]}"
  key="Radar: rodar o eixo ${a} vencido"
  bash "${TM}" search.query "${key}" > "${TMPD}/q.json" 2> "${TMPD}/q.err" \
    || nm "tm.sh search.query falhou para o eixo ${a}: $(tail -1 "${TMPD}/q.err")"
  # open<TAB>ID,ID / closed<TAB>ID,ID — só título que traz a chave; JSON ilegível é rc 2 (nunca «sem card»)
  found="$(python3 -I - "${TMPD}/q.json" "${key}" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
    issues = d["issues"]
except Exception as e:
    print(f"json: {e}", file=sys.stderr); sys.exit(3)
key = sys.argv[2]
op, cl = [], []
for it in issues:
    t = it.get("title") or ""
    if key + " (" not in t and not t.rstrip().endswith(key):
        continue
    typ = ((it.get("state") or {}).get("type") or "").lower()
    (cl if typ in ("completed", "canceled") else op).append(it.get("identifier") or it.get("id"))
print("open\t" + ",".join(op)); print("closed\t" + ",".join(cl))
PY
)" || nm "resposta ilegível do search.query para o eixo ${a}"
  open_ids="$(sed -n 's/^open\t//p' <<< "${found}")"; closed_ids="$(sed -n 's/^closed\t//p' <<< "${found}")"
  label="${age}d"; [ "${age}" = nunca ] && label="nunca rodou"
  if [ "${s}" = stale ]; then
    n_stale=$((n_stale+1))
    if [ -n "${open_ids}" ]; then
      n_keep=$((n_keep+1)); echo "eixo ${a} vencido (${label}): card aberto ${open_ids}, nada a criar"; continue
    fi
    n_create=$((n_create+1))
    title="[core] ${key} (${label})"
    if [ "${MODE}" = check ]; then echo "eixo ${a} vencido (${label}): ${verb_create} «${title}»"; continue; fi
    body="O eixo ${a} do radar de mundo está vencido (${label}; limiar ${STALE_DAYS} dias, régua da REGRA 65 (Radar de mundo com baseline DATADA por eixo)).

Rode \`/meta:radar ${a}\` com o juiz, pelo comando da casa e com a carga controlada. O card fecha sozinho na batida em que o eixo voltar a ficar em dia.

Aberto pela batida da batuta (radar-stale-cards.sh, KG-280); o radar nunca roda por cron (MOAT W7).

radar-stale-axis: ${a}"
    rel=(--no-match "radar eixo ${a} vencido"); [ -n "${closed_ids}" ] && rel=(--related "${closed_ids}")
    bash "${TM}" item.create --title "${title}" --origin achado --priority 2 --description "${body}" "${rel[@]}" \
      > "${TMPD}/c.json" 2> "${TMPD}/c.err" || nm "tm.sh item.create falhou para o eixo ${a}: $(tail -1 "${TMPD}/c.err")"
    cid="$(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("identifier") or d.get("id") or "")' "${TMPD}/c.json" 2>/dev/null)"
    [ -n "${cid}" ] || nm "item.create do eixo ${a} não devolveu id"
    echo "eixo ${a} vencido (${label}): ${verb_create} ${cid} «${title}»"
  elif [ -n "${open_ids}" ]; then
    for cid in ${open_ids//,/ }; do
      n_close=$((n_close+1))
      if [ "${MODE}" = check ]; then echo "eixo ${a} em dia (${label}): ${verb_close} ${cid}"; continue; fi
      bash "${TM}" comment.add "${cid}" "O eixo ${a} voltou a ficar em dia (${label}; limiar ${STALE_DAYS} dias). Fechado pela batida (radar-stale-cards.sh, KG-280)." \
        > /dev/null 2> "${TMPD}/m.err" || nm "tm.sh comment.add falhou em ${cid}: $(tail -1 "${TMPD}/m.err")"
      bash "${TM}" status.transition "${cid}" "${DONE_STATE}" > /dev/null 2> "${TMPD}/t.err" \
        || nm "tm.sh status.transition falhou em ${cid}: $(tail -1 "${TMPD}/t.err")"
      echo "eixo ${a} em dia (${label}): ${verb_close} ${cid}"
    done
  fi
done
if [ $((n_create + n_close)) -eq 0 ]; then
  echo "radar-stale-cards (${MODE}): ${#AX[@]} eixos, ${n_stale} vencido(s), ${n_keep} já com card; nada a fazer"
else
  echo "radar-stale-cards (${MODE}): ${#AX[@]} eixos, ${n_stale} vencido(s) · ${verb_create}: ${n_create} · ${verb_close}: ${n_close} · já com card: ${n_keep}"
fi
exit 0
