#!/usr/bin/env bash
# =============================================================================
# pr-ready.sh — o PR está PRONTO para o caminho verificado? Mede TUDO o que o ops/pr-merge-verified.sh vai
# cobrar e devolve PRONTO, ou uma linha `FALTA <o quê> — cura: <comando>` por pendência (core-only).
#
# POR QUE EXISTE (SAC-625, plano aprovado pelo maestro em 2026-11-30, «Aprovo, com 2º agente»): o merge do maestro
# era recusado por causa CONHECIDA, uma de cada vez — o #1802 sem `elenxo_isolado`, o #1795 com o selo quebrado,
# PRs atrás da main — e cada recusa gastava uma rodada dele. O verificado morre na 1ª condição que falha; este
# script pergunta todas antes, sem efeito nenhum (não rebaseia, não comenta, não mergeia).
#
# FONTE ÚNICA: as checagens de guarda, catraca, resíduo isolado e distância até a ponta são as FUNÇÕES do próprio
# verificado, extraídas do texto dele (`_guard_paths`, `_guard_hits`, `_ratchet_hits`, `_isolated_residue_ok`,
# `_behind_base`) — nunca reescritas aqui. Se o verificado mudar a regra, este script muda junto. Se alguma não
# for achada, sai 2 (não chuta).
#
# Uso : bash ops/pr-ready.sh <N> [--quiet]
# Exit: 0 PRONTO · 1 FALTA (uma linha por pendência) · 2 não consegui medir (uso, gh, função ausente)
# TETO DECLARADO: só o repo do core (o merge alheio delegado tem gates próprios); o carimbo do resíduo é conferido
# pelo hash de código na worktree da branch, quando ela existe nesta máquina.
# =============================================================================
set -uo pipefail
PR="${1:-}"; QUIET=0
[ "${2:-}" = "--quiet" ] && QUIET=1
case "${PR}" in ''|*[!0-9]*) echo "uso: bash ops/pr-ready.sh <N> [--quiet]" >&2; exit 2 ;; esac
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "${HERE}/.." && pwd)"
PMV="${ONION_PR_READY_PMV:-${HERE}/pr-merge-verified.sh}"
[ -r "${PMV}" ] || { echo "pr-ready: ${PMV} ausente — sem o verificado não sei o que ele cobra" >&2; exit 2; }

# ── as funções do verificado, extraídas pelo nome (bloco da coluna 0 até o `}` da coluna 0, ou a linha única) ──
_extract() {
  python3 -I - "${PMV}" "$@" <<'PY'
import re, sys
src = open(sys.argv[1], encoding="utf-8").read().split("\n")
for name in sys.argv[2:]:
    start = next((i for i, l in enumerate(src) if re.match(r"^%s\(\) \{" % re.escape(name), l)), None)
    if start is None:
        print("__AUSENTE__ %s" % name); continue
    if re.match(r"^%s\(\) \{.*\}\s*(#.*)?$" % re.escape(name), src[start]) and src[start].count("{") == src[start].count("}"):
        print(src[start]); continue
    end = next((j for j in range(start + 1, len(src)) if src[j] == "}"), None)
    if end is None:
        print("__AUSENTE__ %s" % name); continue
    block = src[start:end + 1]
    # um bloco que engole outra definição de topo não é a função (o `}` da coluna 0 era de um heredoc, ou a 1ª linha
    # de uma função de uma linha): recusa, nunca roda código de topo do verificado aqui dentro
    if any(re.match(r"^[A-Za-z_][A-Za-z0-9_]*\(\) \{", l) for l in block[1:]):
        print("__AUSENTE__ %s" % name); continue
    print("\n".join(block))
PY
}
_FNS="$(_extract _slug_norm _guard_paths _guard_hits _ratchet_hits _isolated_residue_ok _behind_base _r56_lib _r56_pr_files _r56_pr_code_id _r56_twin_remote)" \
  || { echo "pr-ready: não li as funções do verificado" >&2; exit 2; }
if grep -q '^__AUSENTE__ ' <<< "${_FNS}"; then
  echo "pr-ready: o verificado não tem mais $(grep '^__AUSENTE__ ' <<< "${_FNS}" | cut -d' ' -f2 | paste -sd, -) — atualize este script junto com ele" >&2
  exit 2
fi
eval "${_FNS}" || { echo "pr-ready: as funções extraídas do verificado não carregaram" >&2; exit 2; }
for _f in _slug_norm _guard_paths _guard_hits _ratchet_hits _isolated_residue_ok _behind_base _r56_lib _r56_pr_files _r56_pr_code_id _r56_twin_remote; do
  declare -F "${_f}" >/dev/null || { echo "pr-ready: ${_f} não ficou definida depois da extração" >&2; exit 2; }
done
_FB_OK_VERDICTS="$(sed -n 's/^_FB_OK_VERDICTS="\(.*\)"$/\1/p' "${PMV}" | head -1)"
_PMV_CORE_CONST="$(sed -n 's/^_PMV_CORE_CONST=//p' "${PMV}" | head -1)"
[ -n "${_FB_OK_VERDICTS}" ] && [ -n "${_PMV_CORE_CONST}" ] || { echo "pr-ready: constantes do verificado ilegíveis" >&2; exit 2; }
_PMV_CORE_SLUG="$(_slug_norm "${_PMV_CORE_CONST}")"; _PMV_DIR="${ROOT}"

# ── o PR, lido UMA vez ──
_j="$(gh pr view "${PR}" --json headRefOid,headRefName,baseRefName,isDraft,mergeable,state 2>&1)" \
  || { echo "pr-ready: gh pr view ${PR} falhou: ${_j:0:160}" >&2; exit 2; }
_get() { python3 -I -c 'import json,sys; d=json.loads(sys.argv[1]); k=sys.argv[2]
v=d.get(k)
print("\n".join(f["path"] for f in v) if k=="files" else ("" if v is None else str(v).lower() if isinstance(v,bool) else v))' "${_j}" "$1"; }
HEAD_SHA="$(_get headRefOid)"; HEAD_REF="$(_get headRefName)"; _BASE_REF="$(_get baseRefName)"
_DRAFT="$(_get isDraft)"; _MG="$(_get mergeable)"; _STATE="$(_get state)"
OWNER_REPO="${_PMV_CORE_SLUG}"; REPO_ARG=()
# os arquivos pela MESMA leitura do verificado (REST paginado, com o nome ANTIGO de cada renomeação): a lista do
# `gh pr view --json files` não traz o previous_filename, e um PR que renomeia uma guarda sairia «não toca guarda»
_PR_FILES="$(gh api "repos/${OWNER_REPO}/pulls/${PR}/files?per_page=100" --paginate --jq '.[] | .filename, (.previous_filename // empty)' 2>&1)" \
  || { echo "pr-ready: não li os arquivos do PR #${PR}: ${_PR_FILES:0:160}" >&2; exit 2; }
[ "${_STATE}" = OPEN ] || { echo "pr-ready: PR #${PR} está ${_STATE}, não OPEN" >&2; exit 2; }

MISSING=()
missing() { MISSING+=("FALTA $1 — cura: $2"); }
ok() { [ "${QUIET}" -eq 1 ] || printf '  ✓ %s\n' "$*"; }

# 1. rascunho
[ "${_DRAFT}" = true ] && missing "o PR é rascunho" "gh pr ready ${PR}" || ok "não é rascunho"
# 2. conflito e 3. distância até a ponta (strict local)
if [ "${_MG}" = CONFLICTING ]; then missing "o PR está em CONFLITO com ${_BASE_REF}" "na worktree da branch: ONION_LOAD_PRIORITY=P1 bash ops/pr-finalize.sh --rebase --push"
else ok "sem conflito (${_MG})"; fi
if _bh="$(_behind_base)"; then
  [ "${_bh}" -eq 0 ] && ok "na ponta de ${_BASE_REF} (behind_by 0)" \
    || missing "o PR está ${_bh} commit(s) atrás de ${_BASE_REF}" "na worktree da branch: ONION_LOAD_PRIORITY=P1 bash ops/pr-finalize.sh --rebase --push"
else missing "não medi a distância até a ponta (compare do forge)" "gh api repos/${OWNER_REPO}/compare/${_BASE_REF}...${HEAD_SHA}"; fi
# 4. CI do head: os checks que o ruleset exige, completos e verdes
_req="$(python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1],encoding="utf-8"))
for r in d.get("rules",[]):
    if r.get("type")=="required_status_checks":
        for c in r["parameters"]["required_status_checks"]: print(c["context"])' "${ROOT}/ops/github-ruleset-main.json" 2>/dev/null)"
[ -n "${_req}" ] || { echo "pr-ready: não li os checks exigidos de ops/github-ruleset-main.json" >&2; exit 2; }
_runs="$(gh api "repos/${OWNER_REPO}/commits/${HEAD_SHA}/check-runs?per_page=100" \
  --jq '[.check_runs[]] | group_by(.name) | map(max_by(.id)) | .[] | .name + "\t" + .status + "\t" + (.conclusion // "-")' 2>/dev/null)" \
  || { missing "não li os check-runs do head ${HEAD_SHA:0:8}" "gh pr checks ${PR}"; _runs=""; }
while IFS= read -r _c; do
  [ -n "${_c}" ] || continue
  _l="$(awk -F'\t' -v n="${_c}" '$1==n' <<< "${_runs}")"
  case "${_l}" in
    *$'\t'completed$'\t'success) ok "check exigido ${_c} verde no head ${HEAD_SHA:0:8}" ;;
    "") missing "o check exigido ${_c} não existe no head ${HEAD_SHA:0:8}" "espere o CI nascer (gh pr checks ${PR} --watch)" ;;
    *$'\t'completed$'\t'*) missing "o check exigido ${_c} está ${_l##*$'\t'} no head ${HEAD_SHA:0:8}" "gh pr checks ${PR}; cure e empurre de novo" ;;
    *) missing "o check exigido ${_c} ainda roda no head ${HEAD_SHA:0:8}" "gh pr checks ${PR} --watch" ;;
  esac
done <<< "${_req}"
# 5. guarda e catraca: quem pode mergear
_g="$(_guard_hits <<< "${_PR_FILES}" | head -5 | paste -sd' ' -)"
_cat="$(_ratchet_hits <<< "${_PR_FILES}" | head -3 | paste -sd' ' -)"
if [ -n "${_cat}" ]; then
  ok "PR de CATRACA (${_cat}): merge só pelo maestro, por «pode rodar» com o sha na tela (bash ops/pr-merge-verified.sh ${PR} --one-touch-request) ou ! --maestro"
elif [ -n "${_g}" ]; then
  ok "PR de GUARDA (${_g}): merge pelo maestro («pode rodar ${PR}» ou ! --maestro), ou pela sessão com resíduo isolado"
else ok "não toca guarda: a sessão dona pode mergear"; fi
# 6. resíduo: a regra do próprio verificado (elenxo, elenxo_isolado, verdict aceito, diff carimbado), lida no head
_rr="$( die() { printf '%s' "$*"; exit 1; }; _isolated_residue_ok "${OWNER_REPO}" "resíduo" )" \
  && ok "resíduo: elenxo e elenxo_isolado true, verdict aceito, diff carimbado" \
  || missing "${_rr#resíduo; }" "corrija o resíduo docs/evolution/review/${HEAD_REF//\//-}.md e rode ONION_LOAD_PRIORITY=P1 bash ops/pr-finalize.sh --push"
# 7. o carimbo casa com o código de agora (só com a worktree da branch nesta máquina)
_wtl="$(git -C "${ROOT}" worktree list --porcelain)"   # na variável: a lista passa do buffer do pipe (SAC-1434)
_wt="$(awk -v b="refs/heads/${HEAD_REF}" '/^worktree /{w=substr($0,10)} $0=="branch " b{print w; exit}' <<< "${_wtl}")"
if [ -n "${_wt}" ] && [ -r "${_wt}/.claude/validation/onion-regen-lib.sh" ]; then
  _rel="docs/evolution/review/${HEAD_REF//\//-}.md"
  _rc="$(sed -n 's/^reviewed_code_sha256:[[:space:]]*//p' "${_wt}/${_rel}" 2>/dev/null | head -1 | tr -d '"')"
  _now="$( cd "${_wt}" && . .claude/validation/onion-regen-lib.sh >/dev/null 2>&1 && onion_codehash "${_rel}" 2>/dev/null )"
  if [ -z "${_rc}" ]; then ok "resíduo sem reviewed_code_sha256 (o pr-finalize carimba na próxima rodada)"
  elif [ -z "${_now}" ]; then ok "hash de código da worktree não medido (a lib não carregou ali)"
  elif [ "${_rc}" = "${_now}" ]; then ok "o código da worktree é o revisado (hash ${_now:0:12})"
  else missing "o código mudou depois da revisão (${_rc:0:12} → ${_now:0:12})" "re-revise, ponha reviewed_diff_sha256: pendente com reviewed_head: <o commit que o refutador leu> e rode o pr-finalize (selo da fórmula antiga: bash ops/residue-reseal.sh antes do rebase)"; fi
  # 8. bancada ou merge vivo na MESMA worktree (uma rodada pisaria na outra)
  _busy=""
  # os ANCESTRAIS deste processo não contam (achado da passada adversarial): o verificado que chama este raio-x de
  # dentro da worktree se acusava; e só o script que o bash RODA conta (o argv[1]), não um nome citado num grep/vim
  local_anc=" $$ "; _a=$$
  while [ "${_a}" -gt 1 ] 2>/dev/null; do _a="$(awk '/^PPid:/{print $2}' "/proc/${_a}/status" 2>/dev/null)"; [ -n "${_a}" ] || break; local_anc="${local_anc}${_a} "; done
  for _p in /proc/[0-9]*; do
    [ "$(readlink "${_p}/cwd" 2>/dev/null)" = "${_wt}" ] || continue
    case "${local_anc}" in *" ${_p#/proc/} "*) continue ;; esac
    _a1="$(tr '\0' '\n' < "${_p}/cmdline" 2>/dev/null | sed -n '1{/bash$/!q};2p')"
    case "${_a1}" in */lint-selftest.sh|lint-selftest.sh|*/pr-finalize.sh|*/pr-merge-verified.sh) _busy="${_busy}${_p#/proc/} " ;; esac
  done
  [ -z "${_busy}" ] && ok "nenhuma bancada ou merge rodando na worktree ${_wt}" \
    || missing "há bancada, pr-finalize ou merge rodando na worktree ${_wt} ($(wc -w <<< "${_busy}") processo(s), pid $(cut -d' ' -f1-3 <<< "${_busy}"))" "espere terminar"
else ok "worktree da branch não está nesta máquina: carimbo e rodada viva não medidos aqui"; fi
# 9. a carga da máquina (o lease adia o pr-finalize e o merge acima do teto)
_LEASE="${ONION_PR_READY_LEASE:-${HERE}/load-lease.sh}"
_ls="$(timeout 30 bash "${_LEASE}" status 2>/dev/null)"
_ll="$(sed -n 's/.*medido agora : load1 \([0-9.]*\).*/\1/p' <<< "${_ls}" | head -1)"
_hi="$(sed -n 's/.*régua VIGENTE: HIGH \([0-9.]*\).*/\1/p' <<< "${_ls}" | head -1)"
if [ -n "${_ll}" ] && [ -n "${_hi}" ]; then
  awk -v l="${_ll}" -v h="${_hi}" 'BEGIN{exit !(l < h)}' && ok "carga ${_ll} abaixo do teto ${_hi}" \
    || missing "carga ${_ll} no teto (${_hi})" "espere (bash ops/load-lease.sh status)"
else ok "carga não medida (load-lease.sh status ilegível)"; fi

if [ "${#MISSING[@]}" -eq 0 ]; then echo "PRONTO — PR #${PR} @ ${HEAD_SHA:0:12}"; exit 0; fi
printf '%s\n' "${MISSING[@]}"
exit 1
