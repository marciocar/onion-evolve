#!/usr/bin/env bash
# =============================================================================
# postmerge-writer.sh — o ESCRITOR PÓS-MERGE das projeções geradas (core-only)
#
# POR QUE EXISTE (SAC-626, D_POSTMERGE_WRITER_LIGADO_2026_11, liberado pelo maestro em 2026-11-30):
# cada PR regenerava e commitava as projeções (inventory, graph, backlog, kg-read-index…), e todo merge deixava
# os outros PRs com a mesma linha em disputa. Medido em 2026-11-30: 41% dos commits da main eram «docs: projeções
# geradas regeneradas», e 6 de 18 esperas de CI depois de rebase vinham de projeção regenerada diferente. No regime
# postmerge (onion_projection_mode) o PR não carrega projeção: este script a escreve UMA vez, na main.
#
# O DESENHO é a variante medida no dogfood do B1 (postmerge-projection-writer-2026-10, SYNTHESIS §5):
#   1. busca a ponta da main e regenera TODA projeção (a tabela abaixo; `--covered` a lista);
#   2. `git status --porcelain`: nada mudou ⇒ em dia (rc 0, sem commit). Mudou arquivo FORA das projeções ⇒
#      FALHA: o gerador escreveu fonte (classe `gerador`), e nada é empurrado;
#   3. commita as projeções e roda, NA ÁRVORE CANDIDATA, o lint no regime estrito (ONION_PROJECTION_MODE=inpr:
#      defasagem é HARD) e a seleção da bancada para o range ponta..candidato;
#   4. SÓ DEPOIS de lint e bancada verdes publica os check-runs exigidos pelo ruleset (lint-onion-artifacts e
#      selftest-gate) no sha candidato, pela API de check-runs com o GITHUB_TOKEN — a app 15368 que o ruleset
#      exige. O check de workflow_dispatch NÃO satisfaz o ruleset (T2, refutado); o publicado pelo job, sim (T2, T6);
#   5. `git push <sha>:main` SEM --force. A main andou (non-fast-forward) ⇒ recomeça do passo 1, com TETO
#      (T5: converge com 2 intrusos em 3 ciclos; com teto, para). Esgotou ⇒ `corrida`, comenta e o próximo push
#      à main tenta de novo.
# SEM BYPASS: o push passa pelo ruleset como qualquer sha com os checks. Uma recusa do ruleset (GH013) é FALHA,
# nunca motivo para tentar outro caminho.
#
# ⚠️ O CUSTO DECLARADO (selo do maestro, 2026-11-30): o check-run do escritor diz «um job do Actions rodou o
# lint e a bancada selecionada nesta árvore e publicou sucesso com esse nome» — garantia mais fraca que a do
# workflow de PR. E a main fica com projeção defasada na janela entre o merge e o escritor (medida no dogfood).
#
# ENTREGA POR PR (SAC-1533, 2026-12-21, opção (a) do maestro): com o Actions travado pela cobrança, o escritor roda
#   no notebook, disparado pelo core a cada merge (evento, nunca timer). `--deliver pr` troca o passo 5: em vez do
#   push na main, empurra o candidato para a branch chore/postmerge-<ponta12> e abre (ou reaproveita) o PR dela
#   contra a main. O merge segue humano. O commit sai com a identidade do git LOCAL (quem empurra é a conta do
#   maestro, não o bot do Actions); o trailer segue marcando o escritor. Re-rodar sobre a mesma ponta é idempotente:
#   a branch que já existe com a MESMA árvore é reaproveitada; com árvore diferente, é `recusa` (nada é forçado).
#   O PR REAPROVEITADO é só o do próprio repo, contra a mesma base e com a cabeça igual ao commit da branch: o de fork
#   com o mesmo nome de branch não conta. PR FECHADO sem merge na mesma ponta ⇒ `recusa` (rc 7), com a URL dele: quem
#   fechou decidiu, e re-rodar não desfaz a decisão. Para entregar, reabra-o; a próxima ponta da main tem branch nova.
#   A MAIN ANDOU antes de o PR abrir ⇒ recomeça da ponta nova, com o teto do --max-tries. Os PRs velhos do escritor
#   ainda abertos saem em `antigos=`, só na entrega (`em-dia` e a falha não leem a lista) (URLs separadas por espaço; `nao-lidos` se a lista falhou): ninguém os fecha sozinho.
#   O GATILHO (KG-4): o core avisa «merge <sha>» à sessão do notebook; ela roda `ops/sync-main-worktree.sh` e, num
#   passo destacado (setsid + log em ~/.local/state/onion/work/onion-evolve/, SAC-1540: o lint estrito do repo
#   real passa de 10 min), `bash ops/postmerge-writer.sh run --deliver pr --repo marciocar/onion-evolve` numa
#   worktree PRÓPRIA do escritor (o motor faz checkout destacado: nunca no checkout principal nem em worktree de trabalho). Devolve ao core `outcome=` e `pr=`. Evento, nunca timer (MOAT). `em-dia` não abre nada.
#
# Uso  : bash ops/postmerge-writer.sh run      [--remote R] [--branch B] [--max-tries N] [--publish-checks]
#                                                [--no-bench] [--repo dono/nome] [--deliver push|pr]
#        bash ops/postmerge-writer.sh sentinel [--max-age-min M] [--remote R] [--branch B]
#        bash ops/postmerge-writer.sh alarm    --class <gerador|lint|bancada|corrida|sentinela|recusa|erro> --sha <sha>
#                                                [--before <sha>] [--run-url URL] [--repo dono/nome]
#        bash ops/postmerge-writer.sh green    --sha <sha> [--repo dono/nome]
#        bash ops/postmerge-writer.sh --covered
# Saída: `run` imprime `outcome=<em-dia|escrito|pr-aberto|gerador|lint|bancada|corrida|recusa|erro>` e `sha=<sha>`
#        no stdout (prontos para o GITHUB_OUTPUT); com --deliver pr, também `branch=` e `pr=<url>`, e `antigos=` só quando entregou e há velhos (ou `nao-lidos`). O raciocínio no stderr.
# Exit : run → 0 em-dia/escrito/pr-aberto · 3 gerador · 4 lint · 5 bancada · 6 corrida · 7 recusa (push recusado sem ser
#        non-FF, branch alheia, PR da ponta já fechado) · 9 erro (encanamento: fetch, checkout, add, commit, PRs ilegíveis, PR que não abriu) · 2 uso. sentinel → 0 em dia (ou defasada dentro do prazo) · 8 defasada além do prazo.
#        alarm/green → 0 entregue · 1 forge ilegível · 2 uso.
# =============================================================================
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="${HERE}/../.claude/validation/onion-regen-lib.sh"
[ -r "${LIB}" ] || { echo "postmerge-writer: lib ausente (${LIB})" >&2; exit 2; }
# shellcheck source=/dev/null
. "${LIB}"

TITLE="🧅 escritor pós-merge: a main está com projeção defasada"
BOT_NAME="github-actions[bot]"
BOT_EMAIL="41898282+github-actions[bot]@users.noreply.github.com"
# A identidade do bot vai pelo AMBIENTE, não por `-c user.*`: GIT_AUTHOR_*/GIT_COMMITTER_* herdados (um hook, um job
# que os exporta) vencem o `-c`, e o commit sairia com o autor errado. Medido: dentro do pre-commit a bancada viu
# o commit do escritor assinado pelo humano (casos d2 e d6), 2026-12-01.
_bot_git() { GIT_AUTHOR_NAME="${BOT_NAME}" GIT_AUTHOR_EMAIL="${BOT_EMAIL}" GIT_COMMITTER_NAME="${BOT_NAME}" GIT_COMMITTER_EMAIL="${BOT_EMAIL}" git "$@"; }
SUBJ="docs: projeções geradas regeneradas (escritor pós-merge)"
TRAILER="Onion-Postmerge-Writer"

say() { echo "postmerge-writer: $*" >&2; }

# ── A TABELA DE REGENERAÇÃO — o que o escritor fecha ───────────────────────────────────────────────
# Uma linha por gerador. A bancada (família postmerge_writer) cobra que TODO caminho do ONION_GENERATED, do
# ONION_GENERATED_PARTIAL e toda lente da REGRA 31 apareça em `--covered`: projeção nova que entra na lista e não
# entra aqui ficaria defasada para sempre na main, calada (o PR não a regenera mais).
_COVERED="docs/onion/inventory.md docs/onion/graph.md docs/onion/testing-state.md docs/onion/testing-inventory.md
docs/onion/kg-read-index.tsv docs/onion/federation-console.html docs/backlog.md .claude/validation/lint-rules.md
docs/onion/federation-map.md .claude-plugin/marketplace.json docs/onion/agent-card.json .claude/validation/house-codes.tsv
docs/knowledge-base/index.md docs/onion/cycle-map.html"
regen_all() {  # na árvore corrente (a raiz do repo); rc≠0 se algum gerador falhou (a projeção boa fica intacta: cada um troca por temp)
  # os geradores DA ÁRVORE que vai ser escrita (caminho relativo), nunca os do checkout que disparou o job: a main
  # que andou pode ter trazido gerador novo, e regenerar com o velho escreveria projeção que o lint dela reprova
  local rc=0 v=.claude/validation
  bash .claude/utils/adopt/regen-ssot-projections.sh "${PWD}" >/dev/null 2>&1 || { say "regen-ssot-projections.sh falhou"; rc=1; }
  bash "${v}/regen-core-projections.sh" "${PWD}" >/dev/null 2>&1 || { say "regen-core-projections.sh falhou"; rc=1; }
  if [ -f "${v}/kg-backlog-project.sh" ]; then
    bash "${v}/kg-backlog-project.sh" --write >/dev/null 2>&1 || { say "kg-backlog-project.sh --write falhou"; rc=1; }
  fi
  if [ -f "${v}/kg-trace.sh" ]; then
    bash "${v}/kg-trace.sh" . --emit-index --out docs/onion/kg-read-index.tsv >/dev/null 2>&1 || { say "kg-trace.sh --emit-index falhou"; rc=1; }
  fi
  if [ -f "${v}/marketplace-root-check.sh" ] && [ -f .claude-plugin/marketplace.json ]; then
    bash "${v}/marketplace-root-check.sh" "${PWD}" --write >/dev/null 2>&1 || { say "marketplace-root-check.sh --write falhou"; rc=1; }
  fi
  # as CONTAGENS do índice da KB (projeção PARCIAL: as entradas são da mão); dois merges que somam uma KB cada
  # deixam o mesmo número velho, e quem o fecha na main é o escritor
  if [ -f "${v}/kb-index-check.sh" ] && [ -f docs/knowledge-base/index.md ]; then
    bash "${v}/kb-index-check.sh" . --write-counts >/dev/null 2>&1 || { say "kb-index-check.sh --write-counts falhou"; rc=1; }
  fi
  # as lentes da REGRA 31 (Lente do grafo: DERIVADA e em paridade com o motor): uma por grafo que a tem
  local lens kg tmp
  while IFS= read -r lens; do
    [ -n "${lens}" ] || continue
    kg="${lens%-radar.md}.kg.yaml"; [ -f "${kg}" ] || continue
    tmp="$(mktemp "$(dirname -- "${lens}")/.lens.XXXXXX")" || { rc=1; continue; }
    if bash "${v}/kg-view.sh" "${kg}" --markdown > "${tmp}" 2>/dev/null && [ -s "${tmp}" ]; then
      chmod --reference="${lens}" "${tmp}" 2>/dev/null || chmod 644 "${tmp}"; mv -f "${tmp}" "${lens}"
    else rm -f "${tmp}"; say "kg-view.sh falhou para ${kg}"; rc=1; fi
  done < <(git ls-files -- '*-radar.md' 2>/dev/null)
  return "${rc}"
}

_is_projection() {
  onion_is_generated "$1" && return 0
  onion_is_lens "$1" && return 0
  case " ${ONION_GENERATED_PARTIAL:-} " in *" $1 "*) return 0 ;; esac
  return 1
}

# ── a API de check-runs (o forge; o `gh` pode ser trocado pela bancada por PATH) ─────────────────────
_check_run() {  # <repo> <sha> <name> <conclusion> <summary>
  gh api -X POST "repos/$1/check-runs" -f name="$3" -f head_sha="$2" -f status=completed \
    -f conclusion="$4" -f "output[title]=$3 (escritor pós-merge)" -f "output[summary]=$5" >/dev/null 2>&1
}

_erro() { say "$1"; echo "outcome=erro"; echo "sha=${tip:-}"; exit 9; }

# _own_prs <base> [<prefixo de branch>] — lê o JSON do `gh pr list` no stdin e imprime `estado url cabeça branch`, um por
# linha, só dos PRs do PRÓPRIO repo contra <base>. rc≠0 se o JSON não se lê ou falta campo: resposta vazia não é «sem PR».
_own_prs() {
  python3 -I -c '
import json, sys
base, prefix = sys.argv[1], sys.argv[2]
prs = json.load(sys.stdin)
if not isinstance(prs, list): sys.exit("a lista de PRs não é uma lista")
for p in prs:
    row = (p["state"], p["url"], p["headRefOid"], p["headRefName"])
    if p["isCrossRepository"] is False and p["baseRefName"] == base and p["headRefName"].startswith(prefix):
        print(*row)
' "$1" "${2:-}"
}
_PR_FIELDS=state,url,headRefOid,headRefName,isCrossRepository,baseRefName

# _tip_moved <remote> <base> <ponta> → rc 0 = a base andou desde a ponta; ls-remote ilegível é erro, nunca «parada»
_tip_moved() {
  local now; now="$(git ls-remote --heads "$1" "refs/heads/$2" | cut -f1)" && [ -n "${now}" ] || _erro "não li a ponta de $1/$2"
  [ "${now}" != "$3" ] || return 1
  say "a $2 andou (${3:0:12} → ${now:0:12}) antes de o PR abrir — recomeço da ponta nova"
}

# _deliver_pr <remote> <base> <repo> <ponta> <candidato> <bancada 0|1> — a entrega por PR (SAC-1533): a branch é do candidato
# sobre ESSA ponta, nunca a main; a branch que já existe com a mesma árvore é reaproveitada (re-rodar é idempotente),
# com árvore diferente é recusa; e o PR aberto da branch é reaproveitado, nunca duplicado. Sem --force em nada.
# rc 10 = a main andou e o chamador recomeça. A leitura dos PRs vem ANTES do push: ilegível, nada sobe.
_deliver_pr() {
  local remote="$1" base="$2" repo="$3" tip="$4" cand="$5" ran_bench="$6" b out have prs url oid files checked old
  # o corpo diz só o que rodou: com --no-bench a bancada NÃO rodou, e o PR não pode afirmar que ela passou
  if [ "${ran_bench}" = 1 ]; then checked="Lint estrito e bancada selecionada verdes"; else checked="Lint estrito verde (bancada NÃO rodou: --no-bench)"; fi
  b="chore/postmerge-${tip:0:12}"
  prs="$(gh pr list --repo "${repo}" --head "${b}" --state all --limit 100 --json "${_PR_FIELDS}" | _own_prs "${base}")" \
    || _erro "não deu para ler os PRs da branch ${b} — não empurro nem abro sem saber"
  url="$(awk '$1=="OPEN"{print $2; exit}' <<< "${prs}")"; oid="$(awk '$1=="OPEN"{print $3; exit}' <<< "${prs}")"
  if [ -z "${url}" ] && [ -n "${prs}" ]; then
    url="$(awk 'NR==1{print $2}' <<< "${prs}")"
    say "o PR desta ponta já foi encerrado ($(awk 'NR==1{print $1}' <<< "${prs}")): ${url} — não abro outro; reabra-o, ou espere a próxima ponta"
    echo "outcome=recusa"; echo "sha=${tip}"; echo "branch=${b}"; echo "pr=${url}"; return 7
  fi
  if _tip_moved "${remote}" "${base}" "${tip}"; then return 10; fi
  have="$(git ls-remote --heads "${remote}" "refs/heads/${b}" | cut -f1)" || _erro "ls-remote de ${remote} falhou"
  if [ -n "${have}" ]; then
    git fetch -q "${remote}" "refs/heads/${b}" || _erro "fetch da branch ${b} falhou"
    if [ "$(git rev-parse "FETCH_HEAD^{tree}")" = "$(git rev-parse "${cand}^{tree}")" ] \
       && [ "$(git rev-parse "FETCH_HEAD^")" = "${tip}" ]; then
      say "a branch ${b} já existe com a mesma árvore sobre ${tip:0:12} — reaproveito (${have:0:12})"; cand="${have}"
    else
      say "a branch ${b} já existe com OUTRO conteúdo — não sobrescrevo (nada é forçado)"
      echo "outcome=recusa"; echo "sha=${tip}"; echo "branch=${b}"; return 7
    fi
  elif ! out="$(git push "${remote}" "${cand}:refs/heads/${b}" 2>&1)"; then
    say "o push da branch ${b} foi recusado: $(head -3 <<< "${out}" | tr '\n' ' ')"
    echo "outcome=recusa"; echo "sha=${tip}"; echo "branch=${b}"; return 7
  fi
  if [ -n "${url}" ]; then
    [ "${oid}" = "${cand}" ] || _erro "o PR ${url} está em ${oid:0:12} e a branch ${b} em ${cand:0:12} — não o anuncio como a entrega"
    say "o PR da branch ${b} já está aberto — reaproveito"
  else
    # de novo, porque o push (e o hook dele) leva tempo: a branch que subiu fica, sem PR, e o recomeço usa outra
    if _tip_moved "${remote}" "${base}" "${tip}"; then say "a branch ${b} ficou no remoto sem PR"; return 10; fi
    files="$(git diff --name-only "${tip}" "${cand}" | sed 's/^/- `/; s/$/`/')"
    out="$(gh pr create --repo "${repo}" --head "${b}" --base "${base}" --title "${SUBJ}" --body "$(printf '%s\n' \
      "Projeções regeneradas pelo escritor pós-merge sobre a ponta \`${tip:0:12}\` da ${base} (entrega por PR, SAC-1533)." "" \
      "${files}" "" "${checked} nesta árvore antes do push. O merge é humano." "" \
      "Orquestrado com 🧅 Onion Evolve")" 2>&1)" \
      || { echo "branch=${b}"; _erro "a branch ${b} subiu, mas o PR não abriu: $(tail -1 <<< "${out}")"; }
    url="$(awk '/^https:\/\/[^ ]+\/pull\/[0-9]+$/{u=$0} END{print u}' <<< "${out}")"
    [ -n "${url}" ] || { echo "branch=${b}"; _erro "o gh saiu 0 sem devolver a URL do PR da branch ${b} — confira no host antes de re-rodar"; }
  fi
  say "entregue por PR: ${b} (${cand:0:12}) → ${url}"
  # os PRs velhos do escritor, de pontas que a main já passou: só a lista, quem fecha é gente
  if old="$(gh pr list --repo "${repo}" --state open --limit 1000 --json "${_PR_FIELDS}" | _own_prs "${base}" chore/postmerge-)"; then
    old="$(awk -v b="${b}" '$4!=b{print $2}' <<< "${old}" | paste -sd' ' -)"
    [ -z "${old}" ] || say "PR(s) velho(s) do escritor ainda aberto(s), a fechar por quem decide: ${old}"
  else old="nao-lidos"; say "⚠️  não li os PRs abertos: não sei se há velhos do escritor (a entrega vale)"; fi
  echo "outcome=pr-aberto"; echo "sha=${cand}"; echo "branch=${b}"; echo "pr=${url}"; [ -z "${old}" ] || echo "antigos=${old}"
  return 0
}

cmd_run() {
  local remote=origin branch=main max=3 publish=0 bench=1 repo="${GITHUB_REPOSITORY:-}" deliver=push
  while [ $# -gt 0 ]; do
    case "$1" in
      --remote) shift; remote="${1:-}" ;; --branch) shift; branch="${1:-}" ;;
      --max-tries) shift; max="${1:-}" ;; --publish-checks) publish=1 ;; --no-bench) bench=0 ;;
      --repo) shift; repo="${1:-}" ;; --deliver) shift; deliver="${1:-}" ;;
      *) say "argumento desconhecido '$1'"; exit 2 ;;
    esac; shift
  done
  case "${max}" in ''|*[!0-9]*|0) say "--max-tries precisa ser inteiro ≥ 1"; exit 2 ;; esac
  case "${deliver}" in push|pr) : ;; *) say "--deliver precisa ser push ou pr (veio '${deliver}')"; exit 2 ;; esac
  [ "${deliver}" = push ] || [ -n "${repo}" ] || { say "--deliver pr exige --repo (ou GITHUB_REPOSITORY): é onde o PR abre"; exit 2; }
  [ "${publish}" -eq 0 ] || [ -n "${repo}" ] || { say "--publish-checks exige --repo (ou GITHUB_REPOSITORY)"; exit 2; }
  # publicar selftest-gate sem ter rodado a bancada seria o check dizendo o que ninguém mediu
  [ "${publish}" -eq 0 ] || [ "${bench}" -eq 1 ] || { say "--publish-checks com --no-bench recusado: o selftest-gate sairia sem bancada"; exit 2; }
  git diff --quiet && git diff --cached --quiet || { say "árvore suja antes de começar — recuso (eu commitaria o que não gerei)"; exit 2; }

  local try=0 cand ch other lint_rc out sel fams; tip=""
  # falha de encanamento (fetch, checkout, add, commit) também DIZ o desfecho: sem `outcome`, o alarme não abria
  while [ "${try}" -lt "${max}" ]; do
    try=$((try + 1))
    git fetch -q "${remote}" "${branch}" || _erro "fetch de ${remote}/${branch} falhou"
    tip="$(git rev-parse FETCH_HEAD)"
    git checkout -q --detach "${tip}" || _erro "checkout de ${tip:0:12} falhou"
    say "tentativa ${try}/${max} sobre ${remote}/${branch} @ ${tip:0:12}"

    if ! regen_all; then echo "outcome=gerador"; echo "sha=${tip}"; git checkout -q -- . 2>/dev/null; exit 3; fi
    ch="$(git -c core.quotepath=off status --porcelain --untracked-files=all)"
    if [ -z "${ch}" ]; then
      say "em dia: a regeneração não mudou nada"
      [ "${publish}" -eq 0 ] || _check_run "${repo}" "${tip}" "postmerge-writer" success "Projeções em dia na ${branch}: a regeneração não mudou nada." \
        || say "⚠️  não publiquei o check postmerge-writer em ${tip:0:12} (o resultado vale; só o rastro faltou)"
      echo "outcome=em-dia"; echo "sha=${tip}"; exit 0
    fi
    other="$(while IFS= read -r l; do f="${l:3}"; f="${f#\"}"; f="${f%\"}"; _is_projection "${f}" || printf '%s\n' "${f}"; done <<< "${ch}")"
    if [ -n "${other}" ]; then
      say "a regeneração mudou arquivo FORA das projeções — o gerador escreveu fonte; nada é empurrado: $(printf '%s ' ${other})"
      git checkout -q -- . 2>/dev/null; git clean -qfd 2>/dev/null
      echo "outcome=gerador"; echo "sha=${tip}"; exit 3
    fi
    # stageia SÓ o que é projeção (a lista acima já provou que é tudo)
    while IFS= read -r l; do f="${l:3}"; f="${f#\"}"; f="${f%\"}"; git add -- "${f}" || _erro "git add ${f} falhou"; done <<< "${ch}"
    # na entrega por PR quem empurra é a conta local: o commit leva a identidade dela, não a do bot do Actions
    if [ "${deliver}" = pr ]; then git commit -q --no-verify -m "${SUBJ}" -m "${TRAILER}: ${tip}" || _erro "commit falhou"
    else _bot_git commit -q --no-verify -m "${SUBJ}" -m "${TRAILER}: ${tip}" || _erro "commit falhou"; fi
    cand="$(git rev-parse HEAD)"
    say "candidato ${cand:0:12}: $(git diff --name-only "${tip}" "${cand}" | paste -sd' ' -)"

    # o lint ESTRITO na árvore candidata: defasagem é HARD aqui (o ambiente só aperta)
    lint_rc=0; out="$(ONION_PROJECTION_MODE=inpr bash .claude/validation/lint-artifacts.sh 2>&1)" || lint_rc=$?
    if [ "${lint_rc}" -ne 0 ]; then
      say "o lint estrito reprovou o candidato (rc ${lint_rc}):"; grep -m5 '^VIOLATION' <<< "${out}" >&2 || true
      echo "outcome=lint"; echo "sha=${tip}"; exit 4
    fi
    if [ "${bench}" -eq 1 ]; then
      sel="$(bash ops/testing/selftest-pr-selection.sh --range "${tip}...${cand}" 2>/dev/null)" || sel=""
      fams="$(sed -n 's/^familias=//p' <<< "${sel}")"
      [ -n "${fams}" ] || { say "a seleção da bancada não respondeu — recuso publicar selftest-gate"; echo "outcome=bancada"; echo "sha=${tip}"; exit 5; }
      say "bancada: $(sed -n 's/^nivel=//p' <<< "${sel}") (${fams})"
      if [ "${fams}" = ALL ]; then out="$(bash .claude/validation/lint-selftest.sh --jobs auto 2>&1)"
      else out="$(ONION_SELFTEST_FAMILIES="${fams}" bash .claude/validation/lint-selftest.sh --jobs auto 2>&1)"; fi \
        || { say "a bancada reprovou o candidato:"; grep -m5 '✗' <<< "${out}" >&2 || true; echo "outcome=bancada"; echo "sha=${tip}"; exit 5; }
    fi
    # SÓ AGORA os checks: publicar antes de provar seria o check dizendo o que ninguém mediu
    if [ "${publish}" -eq 1 ]; then
      _check_run "${repo}" "${cand}" lint-onion-artifacts success "Lint estrito (defasagem HARD) verde na árvore do escritor pós-merge sobre ${tip:0:12}." \
        && _check_run "${repo}" "${cand}" selftest-gate success "Bancada selecionada (${fams:-pulada}) verde na árvore do escritor pós-merge." \
        || { say "não consegui publicar os checks exigidos — sem eles o ruleset recusa; não empurro"; echo "outcome=recusa"; echo "sha=${tip}"; exit 7; }
    fi
    if [ "${deliver}" = pr ]; then
      ch=0; _deliver_pr "${remote}" "${branch}" "${repo}" "${tip}" "${cand}" "${bench}" || ch=$?
      [ "${ch}" -eq 10 ] || exit "${ch}"
      continue
    fi
    # fast-forward, NUNCA --force: a main que andou recusa o push, e isso é a corrida, não um erro
    if out="$(git push "${remote}" "${cand}:refs/heads/${branch}" 2>&1)"; then
      say "empurrado: ${branch} ${tip:0:12} → ${cand:0:12}"
      [ "${publish}" -eq 0 ] || _check_run "${repo}" "${tip}" "postmerge-writer" success "Projeções escritas na ${branch} em ${cand:0:12}." || true
      echo "outcome=escrito"; echo "sha=${cand}"; exit 0
    fi
    if grep -qiE 'non-fast-forward|fetch first|rejected.*\(fetch first\)|stale info|cannot lock ref' <<< "${out}"; then
      say "a ${branch} andou durante a tentativa ${try} (non-fast-forward) — recomeço da ponta nova"
      continue
    fi
    say "o push foi RECUSADO e não é corrida (ruleset? GH013?) — não há outro caminho: $(head -3 <<< "${out}" | tr '\n' ' ')"
    echo "outcome=recusa"; echo "sha=${tip}"; exit 7
  done
  say "a corrida não convergiu em ${max} tentativa(s) — o próximo push à ${branch} tenta de novo"
  echo "outcome=corrida"; echo "sha=${tip:-}"; exit 6
}

# sentinel: a ponta da main está em dia? defasada além do prazo ⇒ rc 8 (o workflow abre o alarme)
cmd_sentinel() {
  local remote=origin branch=main maxage=30
  while [ $# -gt 0 ]; do
    case "$1" in
      --max-age-min) shift; maxage="${1:-}" ;; --remote) shift; remote="${1:-}" ;; --branch) shift; branch="${1:-}" ;;
      *) say "argumento desconhecido '$1'"; exit 2 ;;
    esac; shift
  done
  case "${maxage}" in ''|*[!0-9]*) say "--max-age-min precisa ser inteiro"; exit 2 ;; esac
  git diff --quiet && git diff --cached --quiet || { say "árvore suja — recuso"; exit 2; }
  git fetch -q "${remote}" "${branch}" || { say "fetch falhou"; exit 2; }
  local tip age ch; tip="$(git rev-parse FETCH_HEAD)"; git checkout -q --detach "${tip}" || exit 2
  regen_all || say "⚠️  algum gerador falhou na sentinela (a defasagem abaixo pode ser parcial)"
  ch="$(git -c core.quotepath=off status --porcelain --untracked-files=all)"
  git checkout -q -- . 2>/dev/null; git clean -qfd 2>/dev/null
  if [ -z "${ch}" ]; then say "em dia @ ${tip:0:12}"; echo "stale=0"; exit 0; fi
  age=$(( ( $(date +%s) - $(git log -1 --format=%ct "${tip}") ) / 60 ))
  say "defasada @ ${tip:0:12} há ${age} min (prazo ${maxage}): $(printf '%s\n' "${ch}" | cut -c4- | paste -sd' ' -)"
  echo "stale=1"; echo "age_min=${age}"
  [ "${age}" -le "${maxage}" ] && exit 0
  exit 8
}

# _clean_at <sha> <gerador|lint> → rc 0 se, naquele sha, a regeneração não escreve fonte (e, para `lint`, o lint
# estrito passa na árvore regenerada). Numa worktree descartável: a árvore do job não é tocada.
_clean_at() {
  local w rc=0; w="$(mktemp -d)" || return 2
  git worktree add -q --detach "${w}/t" "$1" >/dev/null 2>&1 || { rm -rf "${w}"; return 2; }
  (
    cd "${w}/t" || exit 2
    regen_all || exit 1
    while IFS= read -r l; do f="${l:3}"; f="${f#\"}"; f="${f%\"}"; _is_projection "${f}" || exit 1; done \
      < <(git -c core.quotepath=off status --porcelain --untracked-files=all)
    [ "$2" = lint ] || exit 0
    ONION_PROJECTION_MODE=inpr bash .claude/validation/lint-artifacts.sh >/dev/null 2>&1
  ) || rc=$?
  git worktree remove --force "${w}/t" >/dev/null 2>&1; rm -rf "${w}"
  return "${rc}"
}

# alarm: issue de título fixo (abre ou comenta) e, SÓ para gerador e lint, o revert do push culpado — sem merge
cmd_alarm() {
  local cls="" sha="" before="" url="" repo="${GITHUB_REPOSITORY:-}"
  while [ $# -gt 0 ]; do
    case "$1" in
      --class) shift; cls="${1:-}" ;; --sha) shift; sha="${1:-}" ;; --before) shift; before="${1:-}" ;;
      --run-url) shift; url="${1:-}" ;; --repo) shift; repo="${1:-}" ;;
      *) say "argumento desconhecido '$1'"; exit 2 ;;
    esac; shift
  done
  case "${cls}" in gerador|lint|bancada|corrida|sentinela|recusa|erro) : ;; *) say "--class inválida '${cls}'"; exit 2 ;; esac
  case "${sha}" in *[!0-9a-f]*|"") say "--sha precisa ser hexadecimal"; exit 2 ;; esac
  [ -n "${repo}" ] || { say "--repo (ou GITHUB_REPOSITORY) obrigatório"; exit 2; }
  local sha12="${sha:0:12}" revert="-" body n raw
  # revert SÓ quando o culpado está provado: gerador quebrado ou lint estrito reprovado pela fonte que o push
  # trouxe. Corrida, recusa, bancada e sentinela só avisam (o culpado não está provado, ou não é um commit).
  # E O CULPADO TEM DE ESTAR PROVADO (passada isolada de 2026-12-01): HARD que já existia antes do push, ou gerador
  # que já falhava, não é do push. Por isso o estado de ANTES (`--before`) é regenerado e julgado igual; só se ele
  # passa e o de agora reprova o revert sai. Sem `--before` (o workflow só o passa quando a ponta é a do próprio push,
  # sem coalescência), não há range isolado e o alarme só avisa.
  local proven=0 why="sem --before: o push culpado não está isolado (runs coalescidos)"
  if { [ "${cls}" = gerador ] || [ "${cls}" = lint ]; } && [ -n "${before}" ] \
     && [ "${before}" != 0000000000000000000000000000000000000000 ] && git cat-file -e "${before}^{commit}" 2>/dev/null; then
    if _clean_at "${before}" "${cls}"; then proven=1; why="o estado de antes (${before:0:12}) passa na mesma prova"
    else why="o estado de antes (${before:0:12}) também falha: a quebra não é deste push"; fi
  fi
  say "culpado: ${why}"
  if [ "${proven}" -eq 1 ]; then
    local rb="revert/${sha12}"
    if git checkout -q -B "${rb}" "${sha}" 2>/dev/null \
       && _bot_git revert --no-edit "${before}..${sha}" >/dev/null 2>&1 \
       && git push -q origin "${rb}" 2>/dev/null; then
      revert="${sha12}"
      gh pr create --repo "${repo}" --head "${rb}" --base main \
        --title "revert: ${sha12} — o escritor pós-merge não regenera (${cls})" \
        --body "O escritor pós-merge falhou na classe \`${cls}\` sobre \`${sha12}\` (${url:-sem run}). Este PR reverte o push ${before:0:12}..${sha12}. **Nunca é mergeado sozinho**: o merge é pelo caminho verificado (ops/pr-merge-verified.sh)." >/dev/null 2>&1 \
        || say "⚠️  não abri o PR do revert; a branch ${rb} está empurrada"
      gh workflow run onion-validate.yml --repo "${repo}" --ref "${rb}" >/dev/null 2>&1 || true
      gh workflow run onion-selftest.yml --repo "${repo}" --ref "${rb}" >/dev/null 2>&1 || true
    else
      say "⚠️  não preparei o revert de ${before:0:12}..${sha12} (conflito ou push recusado) — o alarme segue sem ele"
      git revert --abort >/dev/null 2>&1 || true
    fi
  fi
  body="Classe: \`${cls}\` · sha: \`${sha12}\` · run: ${url:-—} · revert: \`${revert}\` · culpado: ${why}
<!-- onion-postmerge-alarm v1 class=${cls} sha=${sha12} revert=${revert} -->"
  raw="$(gh issue list --repo "${repo}" --state open --limit 100 --json number,title 2>/dev/null)" || { say "não li as issues"; exit 1; }
  n="$(TITLE="${TITLE}" python3 -I -c 'import json,os,sys
t=os.environ["TITLE"]; ns=sorted(i["number"] for i in json.load(sys.stdin) if i.get("title")==t); print(ns[0] if ns else "")' <<< "${raw}")" \
    || { say "não li as issues"; exit 1; }
  if [ -n "${n}" ]; then gh issue comment "${n}" --repo "${repo}" --body "${body}" >/dev/null 2>&1 || { say "não comentei #${n}"; exit 1; }
  else gh issue create --repo "${repo}" --title "${TITLE}" --body "${body}" >/dev/null 2>&1 || { say "não abri a issue"; exit 1; }; fi
  say "alarme entregue (classe ${cls}, revert ${revert})"; exit 0
}

# green: a main voltou a ficar em dia ⇒ comenta e fecha a issue do alarme (se houver)
cmd_green() {
  local sha="" repo="${GITHUB_REPOSITORY:-}" raw n
  while [ $# -gt 0 ]; do
    case "$1" in --sha) shift; sha="${1:-}" ;; --repo) shift; repo="${1:-}" ;; *) say "argumento desconhecido '$1'"; exit 2 ;; esac; shift
  done
  [ -n "${repo}" ] && [ -n "${sha}" ] || { say "--sha e --repo obrigatórios"; exit 2; }
  raw="$(gh issue list --repo "${repo}" --state open --limit 100 --json number,title 2>/dev/null)" || { say "não li as issues"; exit 1; }
  n="$(TITLE="${TITLE}" python3 -I -c 'import json,os,sys
t=os.environ["TITLE"]; ns=sorted(i["number"] for i in json.load(sys.stdin) if i.get("title")==t); print(ns[0] if ns else "")' <<< "${raw}")" || exit 1
  [ -n "${n}" ] || exit 0
  gh issue close "${n}" --repo "${repo}" --comment "Em dia de novo em \`${sha:0:12}\`. <!-- onion-postmerge-alarm v1 green sha=${sha:0:12} -->" >/dev/null 2>&1 \
    || { say "não fechei #${n}"; exit 1; }
  exit 0
}

# opera no REPO CORRENTE (a raiz do git onde foi chamado), não onde o script mora: no CI são o mesmo lugar, e a
# bancada roda o motor real (e os mutantes dele) contra um repo descartável com remoto bare.
_top() { git rev-parse --show-toplevel 2>/dev/null || { say "fora de um repositório git"; exit 2; }; }
case "${1:-}" in
  run) shift; cd "$(_top)" && cmd_run "$@" ;;
  sentinel) shift; cd "$(_top)" && cmd_sentinel "$@" ;;
  alarm) shift; cd "$(_top)" && cmd_alarm "$@" ;;
  green) shift; cmd_green "$@" ;;
  --covered) tr ' ' '\n' <<< "${_COVERED}" | sed '/^$/d'; echo "*-radar.md (lentes da REGRA 31, por grafo)" ;;
  -h|--help) sed -n '/^# Uso  :/,/^# Exit :/p' "${BASH_SOURCE[0]}" ;;
  *) echo "Uso: bash ops/postmerge-writer.sh run|sentinel|alarm|green|--covered (veja --help)" >&2; exit 2 ;;
esac
