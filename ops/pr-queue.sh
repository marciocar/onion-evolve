#!/usr/bin/env bash
# =============================================================================
# pr-queue.sh — a fila de PRs abertos do core vira maquinaria: medida, com teto, ordem de drenagem e congelamento
# (core-only, SAC-626).
#
# POR QUE EXISTE (decisão do maestro, 2026-11-30: «seguir assim, vamos organizar a maquinaria para nos livrar deste
# problema»): o core chegou a 10 PRs abertos, 2 esquecidos pela batuta e 1 de autor externo sem triagem. Cada merge
# desatualizava os outros e forçava um CI inteiro em cada um. A cura é serial: teto de 3, PR novo congelado acima
# dele (salvo o que ataca a causa, nomeado em arquivo), e UMA ordem de drenagem.
#
# Uso:
#   bash ops/pr-queue.sh                     relatório: cada PR (ociosidade, estado, behind_by, resíduo, bandeiras) e a ordem
#   bash ops/pr-queue.sh --summary           uma linha + a ordem + as bandeiras (o que o pulso da batuta imprime)
#   bash ops/pr-queue.sh --tsv               máquina: n⇥autor⇥horas_sem_mov⇥estado⇥behind⇥resíduo⇥prioridade⇥bandeiras⇥título⇥CI⇥guarda
#   bash ops/pr-queue.sh --check-new <branch>
#       rc 0 = pode abrir PR (a branch já tem PR, a fila está no teto ou abaixo, ou a branch cita um card isento);
#       rc 1 = CONGELADO (diz a fila e a ordem); rc 2 = não medi (gh/rede) — o pr-finalize segue avisando:
#       congelar todo o trabalho porque a rede caiu seria pior que a fila; rc 3 = uso ou configuração inválidos.
# Bandeiras: PR_QUEUE_OVER_CAP (fila > teto) · PR_STALE (> 24 h sem movimento, pelo updatedAt do forge: comentário de
# bot também conta como movimento) · PR_EXTERNAL_UNTRIAGED (autor que não é o dono do repo nem bot) ·
# PR_GREEN_IDLE (CI verde, sem guarda, do dono, parado há mais de 30 min: oferta de merge IMEDIATO, porque esperar só
# faz o behind_by crescer; o «sem motivo declarado» não se mede aqui) · PR_STALE_BEHIND (behind_by acima de
# ONION_PR_QUEUE_BEHIND_MAX, padrão 20: avisa antes de o rebase virar conflito). «Verde» nunca sai sozinho: toda
# linha leva o CI E o behind_by (CLEAN do forge não quer dizer «na ponta»). Guarda: ops/review/guard-paths.sh.
# ESCOPO: só o core. Num repo com .claude/.onion-version de papel diferente de `source` (adotante, porta), a fila do
# core não trava nada e o script sai 0 dizendo isso.
# Teto: ONION_PR_QUEUE_CAP (padrão 3). Rascunho e PR de bot contam no teto: ocupam a fila igual.
# Isenções: ops/pr-queue-exempt.tsv (card⇥motivo). A branch é isenta se um assunto de commit dela
# (origin/main..branch) ou o assunto ainda por commitar (ONION_PR_QUEUE_SUBJECT, o -m do pr-finalize) cita o card.
# Ordem de drenagem (critério ÚNICO, revisto pelo core em 2026-12-01): 1º o CUSTO para entrar — verde e na ponta
# (CLEAN, behind 0), depois verde sem conflito (custa só o rebase automático), depois o resto (conflito, vermelho,
# pendente); dentro de cada degrau, a prioridade do card citado no título (Linear pelo tm.sh, 1 urgente … 4 baixa; sem
# card ou ilegível = 5) e depois o mais ocioso. mergeStateStatus UNKNOWN (o forge ainda calculando) não é conflito.
# LIMITE DECLARADO: o congelamento vale para quem abre PR pelo pr-finalize; `gh pr create` direto não passa por aqui
# (o pulso da batuta mostra a fila acima do teto do mesmo jeito).
# =============================================================================
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "${HERE}/.." && pwd)"
MODE=report; BRANCH=""
case "${1:-}" in
  "") ;;
  --summary) MODE=summary ;;
  --tsv) MODE=tsv ;;
  --check-new) MODE=check; BRANCH="${2:-}"; [ -n "${BRANCH}" ] || { echo "uso: pr-queue.sh --check-new <branch>" >&2; exit 3; } ;;
  -h|--help) sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "pr-queue: opção desconhecida: $1" >&2; exit 3 ;;
esac
CAP="${ONION_PR_QUEUE_CAP:-3}"
case "${CAP}" in ''|*[!0-9]*) echo "pr-queue: ONION_PR_QUEUE_CAP='${CAP}' não é inteiro" >&2; exit 3 ;; esac
EXEMPT_FILE="${ONION_PR_QUEUE_EXEMPT:-${HERE}/pr-queue-exempt.tsv}"
TM="${ONION_PR_QUEUE_TM:-${ROOT}/.claude/utils/task-manager/tm.sh}"
_tmp="$(mktemp -d)" || exit 2; trap 'rm -rf "${_tmp}"' EXIT
BEHIND_MAX="${ONION_PR_QUEUE_BEHIND_MAX:-20}"
case "${BEHIND_MAX}" in ''|*[!0-9]*) echo "pr-queue: ONION_PR_QUEUE_BEHIND_MAX='${BEHIND_MAX}' não é inteiro" >&2; exit 3 ;; esac
GUARD="${ONION_PR_QUEUE_GUARD:-${HERE}/review/guard-paths.sh}"

# ESCOPO: a fila é a do CORE. O papel vem do carimbo do checkout principal (sem carimbo = o core, a convenção da casa
# no baton-pulse e no dissect-census); papel diferente de `source` sai 0 sem medir nem travar.
_repo="${ONION_PR_QUEUE_REPO:-${ROOT}}"
_common="$(git -C "${_repo}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || _common=""
_ver="$([ -n "${_common}" ] && dirname "${_common}")/.claude/.onion-version"
_role="$([ -r "${_ver}" ] && sed -n "s/^role:[[:space:]]*[\"']\{0,1\}\([A-Za-z0-9_-]*\).*/\1/p" "${_ver}" | head -1 | tr 'A-Z' 'a-z')"
if [ -n "${_role}" ] && [ "${_role}" != source ]; then
  echo "pr-queue: este repo não é o core (role: ${_role}) — a fila de PRs do core não trava nem mede aqui"; exit 0
fi

# a lista: o stderr do gh fica FORA do JSON (aviso de auth/atualização com rc 0 quebrava o parse)
gh pr list --state open --limit 100 --json number,title,author,updatedAt,headRefName,mergeStateStatus,isDraft,headRefOid,statusCheckRollup \
  > "${_tmp}/list.json" 2> "${_tmp}/list.err" \
  || { echo "pr-queue: NÃO MEDI a fila (gh pr list falhou: $(head -c 160 "${_tmp}/list.err"))" >&2; exit 2; }
_count="$(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1]))))' "${_tmp}/list.json" 2>"${_tmp}/parse.err")" \
  || { echo "pr-queue: NÃO MEDI a fila (resposta do gh ilegível: $(head -c 160 "${_tmp}/parse.err"))" >&2; exit 2; }
_over=0; [ "${_count}" -gt "${CAP}" ] && _over=1
_cards=""; [ -r "${EXEMPT_FILE}" ] && _cards="$(awk -F'\t' '!/^[[:space:]]*#/ && NF {print $1}' "${EXEMPT_FILE}")"

# o --check-new decide o caso comum (a branch já tem PR, ou a fila no teto, ou o card isento) SEM a medição por PR:
# todo push pelo pr-finalize passa aqui, e 2N chamadas de API em série num push comum é custo à toa
if [ "${MODE}" = check ]; then
  if python3 -I -c 'import json,sys; sys.exit(0 if any(p.get("headRefName")==sys.argv[2] for p in json.load(open(sys.argv[1]))) else 1)' \
       "${_tmp}/list.json" "${BRANCH}"; then
    echo "pr-queue: ${BRANCH} já tem PR aberto — empurrar o que existe não é PR novo"; exit 0
  fi
  [ "${_over}" = 0 ] && { echo "pr-queue: fila ${_count}/${CAP} — PR novo permitido"; exit 0; }
  _subj="$(git -C "${_repo}" log --format=%s "origin/main..${BRANCH}" 2>/dev/null; printf '%s\n' "${ONION_PR_QUEUE_SUBJECT:-}")"
  while IFS= read -r _c; do
    [ -n "${_c}" ] || continue
    grep -qwF -- "${_c}" <<< "${_subj}" && { echo "pr-queue: fila ${_count}/${CAP} acima do teto, mas ${BRANCH} cita ${_c}, isento em $(basename "${EXEMPT_FILE}") (ataca a causa)"; exit 0; }
  done <<< "${_cards}"
fi

# por PR: behind_by (compare do forge), resíduo no PR, prioridade do card citado no título (cache por run). Uma
# chamada que estoura o prazo (ONION_PR_QUEUE_CALL_TIMEOUT, padrão 60 s) vira «?» naquele campo, nunca derruba a
# medição inteira.
_slug="$(gh repo view --json nameWithOwner --jq .nameWithOwner 2>/dev/null)" || _slug=""
_owner="${_slug%%/*}"
_rows="$(PRQ_OWNER="${_owner}" PRQ_SLUG="${_slug}" PRQ_TM="${TM}" PRQ_GUARD="${GUARD}" PRQ_BEHIND_MAX="${BEHIND_MAX}" python3 -I - "${_tmp}/list.json" <<'PY'
import json, os, re, subprocess, sys, time, datetime
prs = json.load(open(sys.argv[1]))
owner, slug, tm, guard = os.environ["PRQ_OWNER"], os.environ["PRQ_SLUG"], os.environ["PRQ_TM"], os.environ["PRQ_GUARD"]
behind_max = int(os.environ["PRQ_BEHIND_MAX"])
BOTS = {"github-actions", "github-actions[bot]", "app/github-actions", "claude", "claude[bot]", "app/claude", "dependabot[bot]", "app/dependabot"}
now = time.time(); prio_cache = {}
CALL_TIMEOUT = int(os.environ.get("ONION_PR_QUEUE_CALL_TIMEOUT") or 60)
def run(*a, inp=None):
    try:
        r = subprocess.run(list(a), capture_output=True, text=True, timeout=CALL_TIMEOUT, input=inp)
        return r.returncode, r.stdout.strip()
    except (subprocess.TimeoutExpired, OSError):
        return 124, ""
def ci_of(rollup):
    # verde = todo check concluído sem falha (neutro e pulado contam como ok); sem check nenhum = «sem CI»
    if not rollup: return "sem CI"
    st = []
    for c in rollup:
        concl = (c.get("conclusion") or c.get("state") or "").upper()
        done = (c.get("status") or "COMPLETED").upper() == "COMPLETED" and concl not in ("", "PENDING", "EXPECTED")
        if concl == "STALE": done = False   # check antigo que o GitHub marcou como velho: não vale como verde
        st.append("pendente" if not done else ("vermelho" if concl in ("FAILURE", "ERROR", "CANCELLED", "TIMED_OUT", "ACTION_REQUIRED", "STARTUP_FAILURE") else "verde"))
    return "vermelho" if "vermelho" in st else ("pendente" if "pendente" in st else "verde")
def clean(t): return re.sub(r"[\x00-\x1f\x7f]", " ", t or "")
def prio(card):
    if card in prio_cache: return prio_cache[card]
    p = 5
    if card and os.path.isfile(tm):
        rc, out = run("bash", tm, "item.read", card, "--lean")
        try: p = (int(json.loads(out).get("priority") or 5) or 5) if rc == 0 else 5
        except (ValueError, TypeError, AttributeError): p = 5
    prio_cache[card] = p; return p
for p in prs:
    n = p["number"]; head = p.get("headRefOid", ""); br = p.get("headRefName", "")
    upd = datetime.datetime.fromisoformat(p["updatedAt"].replace("Z", "+00:00")).timestamp()
    hours = int((now - upd) // 3600); mins = int((now - upd) // 60)
    behind = res = grd = "?"
    if slug and head:
        rc, out = run("gh", "api", "repos/%s/compare/main...%s" % (slug, head), "--jq", ".behind_by")
        if rc == 0 and out.isdigit(): behind = out
    if slug:
        rc, out = run("gh", "api", "repos/%s/pulls/%d/files?per_page=100" % (slug, n), "--paginate", "--jq", ".[].filename")
        if rc == 0:
            res = "sim" if ("docs/evolution/review/%s.md" % br.replace("/", "-")) in out.split("\n") else "não"
    # a guarda pela leitura do PRÓPRIO guard-paths (paginada, com o previous_filename: o rename de guarda para fora dela
    # segue tocando guarda); erro dele (rc 2) é «?», nunca «não»
    if slug and os.path.isfile(guard):
        grc, _ = run("bash", guard, "--pr", str(n), "--repo", slug)
        grd = {0: "sim", 1: "não"}.get(grc, "?")
    title = clean(p.get("title", ""))
    m = re.search(r"\b(SAC-\d+)\b", title); card = m.group(1) if m else ""
    author = clean((p.get("author") or {}).get("login", ""))
    flags = []
    if hours > 24: flags.append("PR_STALE")
    if owner and author and author != owner and author not in BOTS: flags.append("PR_EXTERNAL_UNTRIAGED")
    ci = ci_of(p.get("statusCheckRollup"))
    mss = p.get("mergeStateStatus") or "UNKNOWN"
    if behind.isdigit() and int(behind) > behind_max: flags.append("PR_STALE_BEHIND")
    # degrau de custo: 0 verde na ponta; 1 verde sem conflito (só o rebase automático); 2 o resto
    tier = 2 if (ci != "verde" or mss == "DIRTY" or p.get("isDraft")) else (0 if (mss == "CLEAN" and behind == "0") else 1)
    # oferta de merge imediato: só o que entra sem conflito (degrau 0 ou 1, mergeabilidade já calculada)
    if ci == "verde" and grd == "não" and author == owner and mins > 30 and tier <= 1 and mss != "UNKNOWN": flags.append("PR_GREEN_IDLE")
    state = ("DRAFT " if p.get("isDraft") else "") + mss
    print("\t".join([str(n), author, str(hours), state, behind, res, str(prio(card)), ",".join(flags) or "-", card, title[:90], ci, grd, str(tier)]))
PY
)" || { echo "pr-queue: NÃO MEDI a fila (leitura por PR falhou)" >&2; exit 2; }

# ordem de drenagem: degrau de custo asc, depois prioridade asc, depois o mais ocioso
_order="$(awk -F'\t' 'NF{printf "%s\t%s\t%08d\t%s\n", $13, $7, 99999999 - $3, $1}' <<< "${_rows}" \
  | LC_ALL=C sort -t$'\t' -k1,1n -k2,2n -k3,3n | cut -f4 | sed 's/^/#/' | paste -sd' ' -)"

_head() { printf 'fila de PRs do core: %s aberto(s), teto %s%s · ordem de drenagem: %s\n' "${_count}" "${CAP}" \
  "$([ "${_over}" = 1 ] && printf ' — PR_QUEUE_OVER_CAP: nenhum PR novo, drene um por vez')" "${_order:-—}"; }

case "${MODE}" in
  tsv) printf '%s\n' "${_rows}" | cut -f1-8,10-12 ;;
  summary)
    _head
    awk -F'\t' 'NF {printf "  %s #%s · CI %s · behind_by %s · guarda %s · %s h sem movimento · %s%s\n", ($8 == "-" ? "·" : "⚠"), $1, $11, $5, $12, $3, $2, ($8 == "-" ? "" : " · " $8)}' <<< "${_rows}" ;;
  report)
    _head
    awk -F'\t' 'NF {printf "  #%s · %s · %s h sem movimento · %s · CI %s · behind_by %s · guarda %s · resíduo %s · prioridade %s%s · %s\n", $1, $2, $3, $4, $11, $5, $12, $6, $7, ($8 == "-" ? "" : " · " $8), $10}' <<< "${_rows}" ;;
  check)
    echo "pr-queue: CONGELADO — a fila do core tem ${_count} PR(s) abertos, acima do teto ${CAP} (PR_QUEUE_OVER_CAP). Nenhum PR novo até drenar; isentos: $(paste -sd' ' - <<< "${_cards}")."
    echo "pr-queue: drene nesta ordem: ${_order}"
    exit 1 ;;
esac
exit 0
