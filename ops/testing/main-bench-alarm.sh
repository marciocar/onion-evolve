#!/usr/bin/env bash
# =============================================================================
# main-bench-alarm.sh — o ALARME do nível main da bancada em dois níveis (core-only)
#
# POR QUE EXISTE (passo D de D_MERGE_PROCESS_ONION_2026_10, selado pelo maestro em 2026-10-13):
# no PR a bancada roda só as famílias que o diff toca (selftest-pr-selection.sh). O que o PR deixou de
# exercer é exercido no push ao main, pela bancada COMPLETA — e o main pode estar quebrado no intervalo.
# Essa janela é ACEITA E DECLARADA (o Elenxo da decisão: os achados de defeito sem detecção automática e
# de quebra semântica sem conflito pedem verificar no main de qualquer jeito). Este script é o que faz
# a janela ter fim: quando a bancada do main reprova, ele
#   1. abre (ou atualiza) UMA issue de título fixo, nomeando o commit culpado e o run;
#   2. prepara o revert do commit do merge numa branch `revert/<sha12>` e tenta abrir o PR;
#   3. dispara os workflows do CI na branch do revert (PR aberto por GITHUB_TOKEN não dispara CI);
# e quando a bancada do main volta a passar, comenta e fecha a issue, e fecha os PRs de revert que ela
# preparou e ninguém mergeou (ficaram superados).
#
# ⚠️ O MAIN VERMELHO NÃO TEM UM CULPADO POR COMMIT (defeito medido em 2026-10-13, e a cura é esta
# versão). A completa reprovou em ff5abe51 (merge do #1081): issue #1086 e revert #1085, correto. O
# commit seguinte, 825e93f6 (só projeções regeneradas, #1084), HERDOU o mesmo defeito, reprovou de novo
# e a versão anterior abriu um SEGUNDO revert (#1087) contra um commit inocente. A causa real era
# docs/backlog.md fora de sincronia depois da combinação dos merges (REGRA 62 (Projeção GERADA em
# sincronia com a fonte (docs/backlog.md))); o conserto para a frente foi o #1088. A REGRA DESTA VERSÃO:
#   • ASSINATURA DA QUEBRA = o conjunto de FAMÍLIAS com falha>0, somado dos relatórios TSV das faixas
#     (`--reports-dir`, os artefatos `selftest-report.tsv`). Família, não caso: o rótulo do caso carrega
#     sha e caminho que mudam de commit para commit sem a quebra mudar. Ela só é LEGÍVEL com os
#     `--expect-reports` relatórios, cada um com cabeçalho e TOTAL, e ao menos uma família reprovada.
#   • A issue guarda a assinatura num MARCADOR (`<!-- onion-alarm v1 … -->`) em cada post; as
#     famílias CONHECIDAS são a união dos marcadores das reprovações (`result=failure`) da issue.
#   • 1º vermelho (sem issue aberta) ⇒ issue + revert, como antes.
#   • vermelho com a issue JÁ ABERTA e nenhuma família fora das conhecidas ⇒ só COMENTA (commit novo,
#     resultado, famílias iguais ou subconjunto). NÃO abre revert: o commit herdou a quebra.
#   • vermelho com família NOVA (fora das conhecidas) ⇒ quebra sobre a quebra: comenta, nomeia o
#     commit como SUSPEITO NOVO e PREPARA o revert dele. Escolhido com evidência, e não "só nomear":
#     (1) preparar é reversível e nunca mergeia (a branch é só objeto; o merge é do caminho
#     verificado); (2) quando a 1ª quebra sair, a 2ª continua e o revert dela já está pronto;
#     (3) no 2026-10-13 o PR do revert abriu sozinho (#1085, author app/github-actions), então o custo
#     de preparar é zero de mão humana. Exceção: se o commit é o MERGE DE UM REVERT, só nomeia
#     (reverter o revert seria a máquina desfazendo o próprio conserto).
#   • commit MAIS VELHO que o culpado registrado (dois pushes concorrentes, a bancada do mais velho
#     terminou depois) com as mesmas famílias ⇒ a quebra é dele: é nomeado culpado e o revert dele é
#     preparado. Ordem medida por `git merge-base --is-ancestor` contra o origin/main buscado.
#   • issue ILEGÍVEL (gh falhou ao ler, nenhum marcador — aberta por versão anterior ou editada —,
#     ou o 1º alarme sem assinatura) ou ASSINATURA ATUAL ILEGÍVEL ⇒ comenta declarando o porquê e
#     NÃO abre revert às cegas.
#   • issue FECHADA À MÃO com o main ainda vermelho: a última issue fechada de título fixo sem o
#     marcador de verde vale como a issue do alarme para a comparação — a nova nasce herdando as
#     famílias dela, e o revert só sai para família nova. O verde seguinte carimba a fechada à mão
#     (um comentário, uma vez) para ela não envenenar o próximo 1º vermelho.
#   • dois 1ºs vermelhos concorrentes (o push ao main tem grupo por sha, sem cancelamento) ⇒ cada um
#     abre a sua; depois de criar, a de número maior se declara duplicata na menor e se fecha.
#   • VERDE ⇒ comenta e fecha a issue (com o marcador de verde); DEPOIS fecha, com comentário, os PRs
#     ABERTOS de revert superados: head `revert/<sha12>` (12 hex exatos), autor `app/github-actions`
#     E o sha12 citado na issue (marcador, `revert/<sha12>` ou o sha do commit culpado). Os três
#     juntos: a branch sozinha seria de qualquer um; o autor sozinho pegaria revert de outro ciclo.
#
# ⏳ RE-RUN ANTES DO REVERT (SAC-1129, 2026-12-11). Medido: o push de c405a571a reprovou na faixa 5 (run
# 48835223475, tentativa 1) por um caso intermitente, `pr-merge-verified (ot23)`; esta versão preparou o revert
# #1879 e a fila de PRs travou ~1h; o `gh run rerun --failed` (tentativa 2) passou no mesmo commit. Medido também
# pela API dos attempts: o rerun --failed re-roda SÓ a faixa reprovada, e o selftest-gate e o alarme-main rodam de
# novo como dependentes (o artefato da faixa sobe com o mesmo nome sem conflito). A REGRA DESTA VERSÃO:
#   • com `--attempt 1`, onde o alarme ia preparar o revert (first+failure · new · older), ele ADIA: posta o
#     marcador `mode=rerun` (famílias, run) na issue, sem branch e sem PR. O marcador `rerun` NÃO entra nas
#     famílias conhecidas: é suspeita, não reprovação confirmada;
#   • o workflow `onion-alarm-rerun.yml` (workflow_run da bancada concluída em failure, tentativa 1) chama
#     `--request-rerun`: só com um `mode=rerun` daquele sha (na issue aberta ou numa das 3 últimas fechadas, e não
#     superado pelo verde de um descendente) ele roda `gh run rerun <id> --failed`; o disparo que falha vira comentário com o comando manual (rc 1). O pedido não sai de dentro do
#     run: a API recusa re-run de run em andamento;
#   • tentativa ≥2 VERMELHA ⇒ o modo é recalculado sem o `rerun` e o revert sai como antes;
#   • tentativa ≥2 VERDE com `mode=rerun` daquele sha ⇒ INTERMITÊNCIA: o alarme fecha pelo caminho verde e a
#     issue de título fixo FLAKE_TITLE (fica aberta, é o registro) ganha o commit, as famílias, os casos, o run
#     reprovado e o run verde, com marcador `mode=flake` (um por sha: o verde repetido não duplica);
#   • SUPERADO: se a issue traz o `mode=rerun` deste sha E o verde (`mode=green sha=G`) de um DESCENDENTE G, a
#     bancada completa já passou num commit que contém este: nem o pedido re-roda nem a tentativa ≥2 vermelha
#     reverte (só comentam). Sem isso, o vermelho atrasado reabria o alarme com o main verde (refutador, 2ª e 3ª);
#   • sem `--attempt` (chamada antiga) não há adiamento, pedido nem intermitência. O caminho VERDE, porém, mudou
#     para todos: ele só fecha o alarme quando todo culpado e adiado é ancestral do sha verde, e a issue ilegível
#     não fecha (ilegível não prova).
#
# ⚠️ NUNCA MERGEIA. O merge do revert é pelo caminho verificado (ops/pr-merge-verified.sh, o único que o
# hook de veto exit 2 deixa mergear no main). Um alarme que mergeasse sozinho tiraria o merge do caminho
# que o hook vigia — o mesmo motivo que deixou a fila de terceiro (opção F) gated.
#
# ⚠️ LIMITE MEDIDO (2026-10-13, de manhã): `can_approve_pull_request_reviews: false` impedia o
# GITHUB_TOKEN de abrir PR. Re-medido na mesma data, à tarde: `true` (gh api
# repos/marciocar/onion-evolve/actions/permissions/workflow), e os PRs #1085 e #1087 nasceram com autor
# app/github-actions. O script continua tratando a recusa: empurra a branch, tenta o PR e, se recusado,
# escreve na issue o comando exato.
#
# Uso  : bash ops/testing/main-bench-alarm.sh --result <resultado> --sha <sha> --run-url <url>
#          [--repo dono/nome] [--reports-dir DIR --expect-reports N] [--attempt N]
#        bash ops/testing/main-bench-alarm.sh --request-rerun --run-id <id> --sha <sha> --attempt <n> [--repo dono/nome]
#        <resultado> = o `needs.selftest.result` do run (success · failure · cancelled · skipped) ou
#        `plano-<resultado>` quando nem o plano saiu. Revert SÓ em `failure` (uma faixa REPROVOU);
#        cancelado/plano quebrado abre o alarme sem revert, porque o culpado não está provado.
#        --reports-dir: onde estão os `selftest-report.tsv` das faixas (busca recursiva);
#        --expect-reports: quantas faixas o plano criou (relatório faltando = assinatura ilegível).
#        --attempt: o GITHUB_RUN_ATTEMPT. 1 ⇒ adia o revert para o re-run; ≥2 ⇒ decide (revert ou intermitência).
#        --request-rerun: o lado do workflow_run; dispara o `gh run rerun --failed` do alarme adiado daquele sha.
# Exit : 0 alarme entregue (ou nada a fazer) · 1 não consegui ler/abrir/atualizar a issue, registrar a
#        intermitência ou disparar o re-run · 2 uso inválido.
# =============================================================================
set -uo pipefail

TITLE="🚨 main quebrado — a bancada completa reprovou no push ao main"
FLAKE_TITLE="🎲 intermitência na bancada do main — o re-run passou, revert evitado"
BOT_LOGIN="app/github-actions"
RESULT=""; SHA=""; RUN_URL=""; REPO="${GITHUB_REPOSITORY:-}"; REPORTS_DIR=""; EXPECT_REPORTS=""
ATTEMPT=""; RUN_ID=""; REQUEST_RERUN=0
while [ $# -gt 0 ]; do
  case "$1" in
    --result) shift; RESULT="${1:-}" ;;
    --sha) shift; SHA="${1:-}" ;;
    --run-url) shift; RUN_URL="${1:-}" ;;
    --repo) shift; REPO="${1:-}" ;;
    --reports-dir) shift; REPORTS_DIR="${1:-}" ;;
    --expect-reports) shift; EXPECT_REPORTS="${1:-}" ;;
    --attempt) shift; ATTEMPT="${1:-}" ;;
    --run-id) shift; RUN_ID="${1:-}" ;;
    --request-rerun) REQUEST_RERUN=1 ;;
    -h|--help) sed -n '/^# Uso  :/,/^# Exit :/p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "main-bench-alarm: argumento desconhecido '$1'" >&2; exit 2 ;;
  esac
  shift
done
if [ "${REQUEST_RERUN}" = "1" ]; then
  [ -n "${REPO}" ] || { echo "main-bench-alarm: --repo (ou GITHUB_REPOSITORY) obrigatório" >&2; exit 2; }
  case "${RUN_ID}" in ""|*[!0-9]*) echo "main-bench-alarm: --request-rerun exige --run-id numérico" >&2; exit 2 ;; esac
  case "${ATTEMPT}" in ""|*[!0-9]*) echo "main-bench-alarm: --request-rerun exige --attempt inteiro" >&2; exit 2 ;; esac
else
  [ -n "${RESULT}" ] && [ -n "${REPO}" ] || { echo "main-bench-alarm: --result e --repo (ou GITHUB_REPOSITORY) obrigatórios" >&2; exit 2; }
  case "${ATTEMPT}" in *[!0-9]*) echo "main-bench-alarm: --attempt precisa ser inteiro" >&2; exit 2 ;; esac
fi
case "${SHA}" in *[!0-9a-f]*|"") echo "main-bench-alarm: --sha precisa ser um sha hexadecimal" >&2; exit 2 ;; esac
[ "${#SHA}" -ge 12 ] || { echo "main-bench-alarm: --sha curto demais (${SHA})" >&2; exit 2; }
case "${EXPECT_REPORTS}" in ""|*[!0-9]*) [ -z "${EXPECT_REPORTS}" ] || { echo "main-bench-alarm: --expect-reports precisa ser inteiro" >&2; exit 2; } ;; esac
SHA12="${SHA:0:12}"

# ── leitura do forge (cru em JSON; o filtro é daqui, para a bancada exercitá-lo de verdade) ──────
_issues_by_state() {  # <open|closed> <título, opcional> → números de título exato (default: o do alarme), do MENOR para o maior
  local raw; raw="$(gh issue list --repo "${REPO}" --state "$1" --limit 100 --json number,title 2>/dev/null)" || return 1
  TITLE="${2:-${TITLE}}" python3 -I -c '
import json, os, sys
t = os.environ["TITLE"]
for n in sorted(i["number"] for i in json.load(sys.stdin) if i.get("title") == t): print(n)
' <<< "${raw}" 2>/dev/null
}
# _issue_text <n> → corpo + comentários DO ACTIONS, separados por linha em branco; rc≠0 se ilegível.
# ⚠️ SÓ POSTS DO BOT (achado adversarial de 2026-10-13): o repo é público e qualquer conta comenta na
# issue. Um marcador colado por terceiro com `families=<todas>` calaria todo revert; um que citasse
# sha12 poria PR na lista de fechamento. A autoria vem do forge (author.login), não do texto. Medido em
# #1086: a issue tem autor `app/github-actions` e o comentário do Actions, `github-actions`.
_issue_text() {
  local raw; raw="$(gh issue view "$1" --repo "${REPO}" --json author,body,comments 2>/dev/null)" || return 1
  python3 -I -c '
import json, sys
BOTS = {"app/github-actions", "github-actions"}
d = json.load(sys.stdin)
if (d.get("author") or {}).get("login") in BOTS: print(d.get("body") or "")
for c in d.get("comments") or []:
    if (c.get("author") or {}).get("login") in BOTS: print("\n" + (c.get("body") or ""))
' <<< "${raw}" 2>/dev/null
}
# _thread_state <texto> → linhas chave=valor: markers= · known= · incomplete= · culprits= · reverts= · green=
_thread_state() {
  python3 -I -c '
import re, sys
t = sys.stdin.read()
ms = [dict(kv.split("=", 1) for kv in m.split()) for m in re.findall(r"<!-- onion-alarm v1 ([^>]*?) -->", t)]
fails = [m for m in ms if m.get("result") == "failure" and m.get("mode") in ("first", "new", "older")]
known, incomplete = set(), False
for m in ms:
    if m.get("result") != "failure" or m.get("mode") in ("rerun", "flake"): continue
    f = m.get("families", "?")
    if f == "?":
        if m in fails: incomplete = True
        continue
    known.update(x for x in f.split(",") if x)
reverts = {m["revert"] for m in ms if m.get("revert", "-") not in ("-", "")}
reverts.update(re.findall(r"revert/([0-9a-f]{12})\b", t))
reverts.update(s[:12] for s in re.findall(r"Commit culpado:\*\* `([0-9a-f]{40})`", t))
green = bool(re.search(r"<!-- onion-alarm v1 [^>]*mode=(green|dup)", t)) or "A bancada completa voltou a passar no main" in t
print("markers=%d" % len(ms)); print("failmarkers=%d" % len(fails))
print("known=" + ",".join(sorted(known))); print("incomplete=%d" % incomplete)
print("culprits=" + ",".join(m["sha"] for m in fails if "sha" in m))
print("reverts=" + ",".join(sorted(reverts))); print("green=%d" % green)
print("sticky=%d" % any(m.get("mode") == "illegible" for m in ms))
print("reruns=" + ",".join(m["sha"] for m in ms if m.get("mode") == "rerun" and "sha" in m))
print("flakes=" + ",".join(m["sha"] for m in ms if m.get("mode") == "flake" and "sha" in m))
print("greens=" + ",".join(m["sha"] for m in ms if m.get("mode") == "green" and "sha" in m))
' <<< "$1"
}
_kv() { sed -n "s/^$1=//p" <<< "$2" | head -n1; }
_marker() {  # <mode> <families|?> <revert sha12|-> [run url]
  printf '<!-- onion-alarm v1 mode=%s result=%s sha=%s families=%s revert=%s%s -->' "$1" "${RESULT}" "${SHA}" "$2" "$3" "${4:+ run=$4}"
}
_defang() { local x="${1//<!--/<! --}"; printf '%s' "${x//-->/- ->}"; }  # texto de terceiro não forja marcador
_csv_has() { case ",$1," in *",$2,"*) return 0 ;; esac; return 1; }  # <lista,csv> <item>
# _rerun_info <texto> → o último `mode=rerun` deste SHA: linhas families=, run= e CASE <caso> (os casos do post dele)
_rerun_info() {
  SHA="${SHA}" python3 -I -c '
import os, re, sys
t, sha = sys.stdin.read(), os.environ["SHA"]
it = list(re.finditer(r"<!-- onion-alarm v1 ([^>]*?) -->", t))
for i in range(len(it) - 1, -1, -1):
    kv = dict(x.split("=", 1) for x in it[i].group(1).split() if "=" in x)
    if kv.get("mode") != "rerun" or kv.get("sha") != sha: continue
    seg = t[(it[i - 1].end() if i else 0):it[i].start()]
    print("families=" + kv.get("families", "?")); print("run=" + kv.get("run", "?"))
    m = re.search(r"\*\*Casos:\*\*\n((?:  - [^\n]*\n?)+)", seg)
    for c in (m.group(1).splitlines() if m else []): print("CASE " + c[4:])
    break
' <<< "$1"
}

# _superseded <issues...> → a 1ª issue com o `mode=rerun` deste SHA e o verde de um DESCENDENTE dele:
# SUP_ISSUE e SUP_G. rc 0 = superado. Verde ilegível (fora da história do checkout) não prova: aviso no log.
SUP_ISSUE=""; SUP_G=""
_superseded() {
  local n t st g
  for n in "$@"; do
    t="$(_issue_text "${n}")" || continue
    st="$(_thread_state "${t}")"
    _csv_has "$(_kv reruns "${st}")" "${SHA}" || continue
    for g in $(tr ',' ' ' <<< "$(_kv greens "${st}")"); do
      if ! git cat-file -e "${g}^{commit}" 2>/dev/null; then echo "main-bench-alarm: ⚠ verde ${g:0:12} da issue #${n} fora da história do checkout — não provo a superação por ele" >&2; continue; fi
      git merge-base --is-ancestor "${SHA}" "${g}" 2>/dev/null && { SUP_ISSUE="${n}"; SUP_G="${g}"; return 0; }
    done
  done
  return 1
}

# ── PEDIDO DE RE-RUN (o lado do workflow_run): só para o alarme que adiou o revert deste sha ──────────
if [ "${REQUEST_RERUN}" = "1" ]; then
  [ "${ATTEMPT}" = "1" ] || { echo "main-bench-alarm: tentativa ${ATTEMPT}: o re-run único já foi gasto — nada a pedir"; exit 0; }
  _opens="$(_issues_by_state open)" || { echo "main-bench-alarm: não consegui listar as issues de alarme — re-run NÃO pedido (rode: gh run rerun ${RUN_ID} --failed)" >&2; exit 1; }
  # a tentativa VIVA do run, lida do forge: o evento repetido (ou o job deste workflow refeito) não pede um 2º re-run
  _live="$(gh run view "${RUN_ID}" --repo "${REPO}" --json attempt --jq .attempt 2>/dev/null || true)"
  case "${_live}" in ""|*[!0-9]*) : ;; *) [ "${_live}" -le 1 ] || { echo "main-bench-alarm: a run ${RUN_ID} já está na tentativa ${_live} — o re-run único já foi pedido"; exit 0; } ;; esac
  # a issue aberta, ou a última fechada: um verde de outro commit pode tê-la fechado antes deste pedido
  _target=""; _unread=""; _tst=""
  _closed="$(_issues_by_state closed)" || _unread="${_unread} (lista das fechadas)"
  for _n in ${_opens} $(tail -n3 <<< "${_closed}" | sort -rn); do
    _t="$(_issue_text "${_n}")" || { _unread="${_unread} #${_n}"; continue; }
    _tst="$(_thread_state "${_t}")"
    _csv_has "$(_kv reruns "${_tst}")" "${SHA}" && { _target="${_n}"; break; }
  done
  # SUPERADO (refutador, 2ª passada): o alarme foi fechado pelo verde de um DESCENDENTE deste sha
  if [ -n "${_target}" ] && _superseded "${_target}"; then
    gh issue comment "${SUP_ISSUE}" --repo "${REPO}" --body "⏭️ Re-run de \`${SHA12}\` NÃO pedido: a bancada completa já passou em \`${SUP_G:0:12}\`, que contém este commit. O adiado está superado; sem revert." >/dev/null \
      || { echo "main-bench-alarm: superado, mas não consegui comentar na issue #${SUP_ISSUE} — NÃO rode o re-run à mão" >&2; exit 1; }
    echo "main-bench-alarm: ${SHA12} superado pelo verde de ${SUP_G:0:12} — re-run não pedido"; exit 0
  fi
  if [ -z "${_target}" ] && [ -n "${_unread}" ]; then  # não sei se adiou: calar aqui seria perder o alarme
    echo "main-bench-alarm: não consegui ler a(s) issue(s)${_unread} — não sei se o revert de ${SHA12} foi adiado; re-run NÃO pedido (rode: gh run rerun ${RUN_ID} --failed)" >&2; exit 1
  fi
  [ -n "${_target}" ] || { echo "main-bench-alarm: nenhum alarme adiou o revert de ${SHA12} — nada a re-rodar"; exit 0; }
  if _err="$(gh run rerun "${RUN_ID}" --failed --repo "${REPO}" 2>&1)"; then
    gh issue comment "${_target}" --repo "${REPO}" --body "🔁 Re-run pedido: \`gh run rerun ${RUN_ID} --failed\` (tentativa 2 do commit \`${SHA12}\`). Verde ⇒ intermitência registrada, sem revert. Vermelho ⇒ o revert é preparado." >/dev/null \
      || echo "main-bench-alarm: ⚠ re-run disparado, mas não consegui comentar na issue #${_target}" >&2
    echo "main-bench-alarm: re-run da run ${RUN_ID} disparado (alarme #${_target}, ${SHA12})"; exit 0
  fi
  gh issue comment "${_target}" --repo "${REPO}" --body "❌ O re-run NÃO disparou ($(printf '%s' "${_err}" | head -n1 | head -c 160)). O revert segue adiado e ninguém o prepara sozinho: rode \`gh run rerun ${RUN_ID} --failed\` ou, se o main está de fato quebrado, reverta \`${SHA12}\` à mão pelo caminho verificado." >/dev/null 2>&1 || true
  echo "main-bench-alarm: re-run da run ${RUN_ID} NÃO disparou: ${_err}" >&2; exit 1
fi

# ── assinatura da quebra: famílias com falha>0, dos relatórios das faixas ─────────────────────────
SIG_OK=0; SIG_FAMS=""; SIG_CASES=""; SIG_WHY=""
_bench_signature() {
  [ -n "${REPORTS_DIR}" ] || { SIG_WHY="sem --reports-dir (os relatórios das faixas não foram entregues ao alarme)"; return; }
  [ -d "${REPORTS_DIR}" ] || { SIG_WHY="--reports-dir ${REPORTS_DIR} não existe (o download dos artefatos falhou?)"; return; }
  local out
  out="$(EXPECT="${EXPECT_REPORTS}" python3 -I -c '
import os, sys
root, exp = sys.argv[1], os.environ.get("EXPECT", "")
files = sorted(os.path.join(d, f) for d, _, fs in os.walk(root) for f in fs if f == "selftest-report.tsv")
if exp and len(files) != int(exp): print("ERR %d relatório(s) para %s faixa(s): faixa sem relatório é faixa que morreu antes da soma" % (len(files), exp)); sys.exit()
if not files: print("ERR nenhum selftest-report.tsv em %s" % root); sys.exit()
fams, cases = set(), []
for p in files:
    rows = [l.rstrip("\n").split("\t") for l in open(p, encoding="utf-8", errors="replace")]
    if not rows or rows[0][:1] != ["familia"] or not any(r[:1] == ["TOTAL"] for r in rows):
        print("ERR %s sem cabeçalho ou sem TOTAL (a bancada da faixa morreu antes da soma)" % os.path.relpath(p, root)); sys.exit()
    for r in rows[1:]:
        if r[0] == "FAIL" and len(r) > 1: cases.append(r[1])
        elif r[0] not in ("SKIP", "TOTAL") and len(r) >= 3 and r[2].isdigit() and int(r[2]) > 0: fams.add(r[0])
if not fams: print("ERR resultado failure, mas nenhum relatório tem família com falha (timeout ou faixa cancelada?)"); sys.exit()
print("OK " + ",".join(sorted(fams)))
for c in cases[:20]: print("CASE " + c)
' "${REPORTS_DIR}" 2>&1)"
  case "${out}" in
    OK*) SIG_OK=1; SIG_FAMS="$(head -n1 <<< "${out}")"; SIG_FAMS="${SIG_FAMS#OK }"; SIG_CASES="$(_defang "$(sed -n 's/^CASE /  - /p' <<< "${out}")")" ;;
    *) SIG_WHY="$(head -n1 <<< "${out}")"; SIG_WHY="${SIG_WHY#ERR }"; [ -n "${SIG_WHY}" ] || SIG_WHY="leitura dos relatórios falhou sem mensagem" ;;
  esac
}

# ── fecho dos reverts superados ─────────────────────────────────────────────────────────────────
_close_superseded_reverts() {  # <issue n> <sha12s citados, vírgula>
  local raw nums n
  [ -n "$2" ] || { echo "main-bench-alarm: nenhum revert citado na issue #$1 — nenhum PR a fechar"; return 0; }
  raw="$(gh pr list --repo "${REPO}" --state open --limit 100 --json number,headRefName,author 2>/dev/null)" \
    || { echo "main-bench-alarm: ⚠ não consegui listar os PRs de revert — os superados ficam abertos" >&2; return 0; }
  nums="$(CITED="$2" BOT="${BOT_LOGIN}" python3 -I -c '
import json, os, re, sys
cited = set(x for x in os.environ["CITED"].split(",") if x)
for p in json.load(sys.stdin):
    m = re.fullmatch(r"revert/([0-9a-f]{12})", p.get("headRefName") or "")
    if m and (p.get("author") or {}).get("login") == os.environ["BOT"] and m.group(1) in cited: print(p["number"])
' <<< "${raw}" 2>/dev/null)"
  for n in ${nums}; do
    if gh pr close "${n}" --repo "${REPO}" --comment "Superado: a bancada completa voltou a passar no main em \`${SHA12}\` (${RUN_URL}) e o alarme #$1 fechou. Este revert foi preparado pelo alarme e não foi mergeado — fecho sem mergear. A branch fica para auditoria." >/dev/null 2>&1; then
      echo "main-bench-alarm: PR de revert #${n} superado — comentado e fechado"
    else echo "main-bench-alarm: ⚠ não consegui fechar o PR de revert #${n}" >&2; fi
  done
}

# ── INTERMITÊNCIA: o re-run deste sha passou (tentativa ≥2 verde com `mode=rerun` deste sha) ─────────────
FLAKE_ISSUE=""; FLAKE_INFO=""
_find_flake() {  # <issues...> → a primeira que adiou o revert deste sha (FLAKE_ISSUE, FLAKE_INFO)
  local n t
  for n in "$@"; do
    t="$(_issue_text "${n}")" || continue
    if _csv_has "$(_kv reruns "$(_thread_state "${t}")")" "${SHA}"; then FLAKE_ISSUE="${n}"; FLAKE_INFO="$(_rerun_info "${t}")"; return 0; fi
  done
  return 1
}
_record_flake() {  # registra na issue de título fixo FLAKE_TITLE (aberta: é o registro); um por sha
  local led lt f fams cases subj
  led="$(_issues_by_state open "${FLAKE_TITLE}")" || { echo "main-bench-alarm: não consegui listar a issue de intermitência" >&2; return 1; }
  led="$(head -n1 <<< "${led}")"
  if [ -n "${led}" ] && lt="$(_issue_text "${led}")" && _csv_has "$(_kv flakes "$(_thread_state "${lt}")")" "${SHA}"; then
    echo "main-bench-alarm: intermitência de ${SHA12} já registrada na #${led}"; return 0
  fi
  fams="$(_kv families "${FLAKE_INFO}")"; cases="$(sed -n 's/^CASE /  - /p' <<< "${FLAKE_INFO}")"
  subj="$(_defang "$(git log -1 --format=%s "${SHA}" 2>/dev/null || echo '<commit ilegível no checkout>')")"; cases="$(_defang "${cases}")"
  f="$(mktemp)"
  cat > "${f}" <<EOF
🎲 **Intermitência**: a bancada completa reprovou no push ao main e o re-run do MESMO commit passou — **revert evitado**.

- **Commit:** \`${SHA}\` — ${subj}
- **Famílias que reprovaram na 1ª tentativa:** ${fams:-?}
${cases:+- **Casos:**
${cases}
}- **Run reprovado:** $(_kv run "${FLAKE_INFO}")
- **Run verde (re-run):** ${RUN_URL}
- **Alarme:** #${FLAKE_ISSUE}

Caso que aparece aqui de novo é candidato a conserto (o teste, não o commit): cada intermitência custa um re-run de faixa.

$(_marker flake "${fams:-?}" -)
EOF
  if [ -n "${led}" ]; then
    gh issue comment "${led}" --repo "${REPO}" --body-file "${f}" >/dev/null || { rm -f "${f}"; echo "main-bench-alarm: não consegui comentar na issue de intermitência #${led}" >&2; return 1; }
    echo "main-bench-alarm: intermitência de ${SHA12} registrada na #${led}"
  else
    gh issue create --repo "${REPO}" --title "${FLAKE_TITLE}" --body-file "${f}" >/dev/null || { rm -f "${f}"; echo "main-bench-alarm: não consegui abrir a issue de intermitência" >&2; return 1; }
    echo "main-bench-alarm: intermitência de ${SHA12} registrada (issue de intermitência aberta)"
  fi
  rm -f "${f}"
}

# ── VERDE: a janela fecha ─────────────────────────────────────────────────────────────────────
if [ "${RESULT}" = "success" ]; then
  _opens="$(_issues_by_state open)" || { echo "main-bench-alarm: não consegui listar as issues de alarme" >&2; exit 1; }
  _flake_rc=0
  if [ -n "${ATTEMPT}" ] && [ "${ATTEMPT}" -ge 2 ]; then
    # a issue aberta, ou uma das 3 últimas fechadas (um verde mais novo pode tê-la fechado antes deste re-run terminar)
    if ! _find_flake ${_opens}; then
      if _closed="$(_issues_by_state closed)"; then
        _find_flake $(tail -n3 <<< "${_closed}" | sort -rn) || true
      else echo "main-bench-alarm: ⚠ não consegui listar as issues fechadas — se ${SHA12} tinha adiado o revert, a intermitência NÃO foi registrada" >&2; _flake_rc=1; fi
    fi
  fi
  if [ -n "${FLAKE_ISSUE}" ]; then _record_flake || _flake_rc=1; fi
  if [ -z "${_opens}" ]; then
    # fechada à mão sem o verde? carimba UMA vez, e fecha os reverts dela
    _last="$(_issues_by_state closed 2>/dev/null | tail -n1)"
    if [ -n "${_last}" ] && _t="$(_issue_text "${_last}")"; then
      _st="$(_thread_state "${_t}")"
      if [ "$(_kv green "${_st}")" = "0" ] && [ "$(_kv markers "${_st}")" != "0" ]; then
        gh issue comment "${_last}" --repo "${REPO}" --body "✅ A bancada completa passou no main em \`${SHA12}\` (${RUN_URL}). Esta issue tinha sido fechada à mão com o main vermelho; carimbo o verde para ela não valer mais como alarme. $(_marker green - -)" >/dev/null \
          || { echo "main-bench-alarm: não consegui carimbar o verde na issue fechada #${_last}" >&2; exit 1; }
        echo "main-bench-alarm: main verde em ${SHA12} — issue #${_last} (fechada à mão) carimbada"
        _close_superseded_reverts "${_last}" "$(_kv reverts "${_st}")"
        exit "${_flake_rc}"
      fi
    fi
    if [ -n "${FLAKE_ISSUE}" ]; then  # o alarme já foi fechado (pelo verde de um descendente): o desfecho do adiado vai nele
      gh issue comment "${FLAKE_ISSUE}" --repo "${REPO}" --body "🎲 O re-run passou em \`${SHA12}\` (${RUN_URL}): a reprovação da 1ª tentativa foi INTERMITENTE — sem revert; o caso foi para a issue de intermitência." >/dev/null \
        || { echo "main-bench-alarm: não consegui comentar o desfecho na issue #${FLAKE_ISSUE}" >&2; _flake_rc=1; }
      echo "main-bench-alarm: main verde em ${SHA12} — intermitência registrada; o alarme #${FLAKE_ISSUE} já estava fechado"; exit "${_flake_rc}"
    fi
    echo "main-bench-alarm: main verde em ${SHA12}, nenhum alarme aberto — nada a fazer"; exit "${_flake_rc}"
  fi
  git fetch -q origin main 2>/dev/null || true
  for _n in ${_opens}; do
    _cited=""; _foreign=""
    if ! _t="$(_issue_text "${_n}")"; then _foreign="(issue ilegível)"
    else
      _st="$(_thread_state "${_t}")"; _cited="$(_kv reverts "${_st}")"
      # O VERDE SÓ FECHA O QUE ELE PROVA (achado do refutador, SAC-1129): culpado ou adiado que NÃO é ancestral deste
      # sha (o verde atrasado de um commit mais velho) segue em aberto, com o revert dele. Ilegível conta como não provado.
      for _c in $(tr ',' ' ' <<< "$(_kv culprits "${_st}"),$(_kv reruns "${_st}")"); do
        [ "${_c}" = "${SHA}" ] && continue
        git cat-file -e "${_c}^{commit}" 2>/dev/null && git merge-base --is-ancestor "${_c}" "${SHA}" 2>/dev/null && continue
        _csv_has "${_foreign}" "${_c:0:12}" || _foreign="${_foreign:+${_foreign},}${_c:0:12}"
      done
    fi
    _fl=""; [ "${_n}" = "${FLAKE_ISSUE}" ] && _fl="🎲 O re-run passou: a reprovação da 1ª tentativa de \`${SHA12}\` foi INTERMITENTE — sem revert; o caso foi para a issue de intermitência. "
    if [ -n "${_foreign}" ]; then
      _why="\`${_foreign}\` não é ancestral deste commit (ou não li a ordem), e o verde dele não prova o main"
      [ "${_foreign}" = "(issue ilegível)" ] && _why="não consegui ler esta issue, e sem ler os culpados o verde não prova nada"
      gh issue comment "${_n}" --repo "${REPO}" --body "${_fl}✅ A bancada completa passou em \`${SHA12}\` (${RUN_URL}), mas o alarme FICA ABERTO: ${_why}. Os reverts preparados ficam." >/dev/null \
        || { echo "main-bench-alarm: não consegui comentar na issue #${_n}" >&2; exit 1; }
      echo "main-bench-alarm: main verde em ${SHA12}, mas a issue #${_n} segue aberta (não ancestrais: ${_foreign})"
      continue
    fi
    gh issue comment "${_n}" --repo "${REPO}" --body "${_fl}✅ A bancada completa voltou a passar no main em \`${SHA12}\` (${RUN_URL}). Fecho o alarme e, em seguida, os PRs de revert que ele preparou e não foram mergeados (superados). $(_marker green - -)" >/dev/null \
      || { echo "main-bench-alarm: não consegui comentar na issue #${_n}" >&2; exit 1; }
    gh issue close "${_n}" --repo "${REPO}" >/dev/null || { echo "main-bench-alarm: não consegui fechar a issue #${_n}" >&2; exit 1; }
    echo "main-bench-alarm: main verde em ${SHA12} — issue #${_n} comentada e fechada"
    _close_superseded_reverts "${_n}" "${_cited}"
  done
  exit "${_flake_rc}"
fi

# ── VERMELHO ──────────────────────────────────────────────────────────────────────────────────
_subj="$(git log -1 --format=%s "${SHA}" 2>/dev/null || echo '<commit ilegível no checkout>')"; _subj="$(_defang "${_subj}")"
_parents="$(git rev-list --parents -n1 "${SHA}" 2>/dev/null | wc -w)"; _parents=$(( ${_parents:-1} - 1 ))
_pr="$(printf '%s' "${_subj}" | sed -n 's/.*Merge pull request #\([0-9][0-9]*\).*/\1/p')"
_is_revert_merge=0
case "${_subj}" in *"Merge pull request #"*" from "*"/revert/"*|"Revert \""*|"revert: "*) _is_revert_merge=1 ;; esac
BRANCH="revert/${SHA12}"
[ "${RESULT}" = "failure" ] && _bench_signature
git fetch -q origin main 2>/dev/null || true

_opens="$(_issues_by_state open)" || { echo "main-bench-alarm: não consegui listar as issues de alarme — não abro revert às cegas" >&2; exit 1; }
# SUPERADO NA TENTATIVA ≥2 (refutador, 3ª passada): o verde de um descendente fechou o alarme enquanto este re-run
# rodava; a bancada completa já passou num commit que contém este, e reverter agora seria reverter com o main verde
if [ -n "${ATTEMPT}" ] && [ "${ATTEMPT}" -ge 2 ] && _superseded ${_opens} $(_issues_by_state closed 2>/dev/null | tail -n3 | sort -rn); then
  gh issue comment "${SUP_ISSUE}" --repo "${REPO}" --body "⏭️ A tentativa ${ATTEMPT} de \`${SHA12}\` reprovou (\`${RESULT}\`, ${RUN_URL}), mas a bancada completa já passou em \`${SUP_G:0:12}\`, que contém este commit: **sem revert** e sem alarme novo. Se o caso é intermitente, ele volta a aparecer no registro de intermitência." >/dev/null \
    || { echo "main-bench-alarm: não consegui comentar na issue #${SUP_ISSUE}" >&2; exit 1; }
  echo "main-bench-alarm: ${SHA12} vermelho na tentativa ${ATTEMPT}, superado pelo verde de ${SUP_G:0:12} — sem revert"; exit 0
fi
ISSUE="$(head -n1 <<< "${_opens}")"
REF_ISSUE="${ISSUE}"; REF_NOTE=""; REF_TEXT=""
if [ -z "${ISSUE}" ]; then  # issue fechada à mão com o main vermelho vale como referência
  _last="$(_issues_by_state closed 2>/dev/null | tail -n1)"
  if [ -n "${_last}" ] && _t="$(_issue_text "${_last}")"; then
    _st="$(_thread_state "${_t}")"
    if [ "$(_kv green "${_st}")" = "0" ] && [ "$(_kv markers "${_st}")" != "0" ]; then
      REF_ISSUE="${_last}"; REF_TEXT="${_t}"
      REF_NOTE="a issue #${_last} foi FECHADA À MÃO sem verde da bancada; ela vale como o 1º alarme para a comparação (os marcadores dela vêm herdados abaixo)"
    fi
  fi
fi

# MODO: first · same · new · older · illegible · unreadable-sig · not-failure
MODE="first"; WHY=""; KNOWN=""; NEWF=""
if [ -n "${REF_ISSUE}" ]; then
  if ! _t="$(_issue_text "${REF_ISSUE}")"; then MODE="illegible"; WHY="não consegui ler a issue #${REF_ISSUE} (gh issue view falhou)"
  else
    _st="$(_thread_state "${_t}")"; KNOWN="$(_kv known "${_st}")"
    if [ "$(_kv markers "${_st}")" = "0" ]; then MODE="illegible"; WHY="a issue #${REF_ISSUE} não tem marcador do alarme (aberta por versão anterior ou editada à mão): não sei quais famílias o 1º alarme viu"
    elif [ "$(_kv sticky "${_st}")" = "1" ]; then MODE="illegible"; WHY="a issue #${REF_ISSUE} já foi declarada ilegível por um alarme anterior: a assinatura do 1º alarme continua desconhecida"
    elif [ "$(_kv incomplete "${_st}")" = "1" ]; then MODE="illegible"; WHY="o alarme registrado na issue #${REF_ISSUE} não teve assinatura legível: não sei quais famílias ele viu"
    elif [ "$(_kv failmarkers "${_st}")" = "0" ]; then MODE="first"   # só cancelamentos antes: esta é a 1ª reprovação
    elif [ "${RESULT}" != "failure" ]; then MODE="not-failure"
    elif [ "${SIG_OK}" != "1" ]; then MODE="unreadable-sig"; WHY="${SIG_WHY}"
    else
      NEWF="$(comm -23 <(tr ',' '\n' <<< "${SIG_FAMS}" | sed '/^$/d' | LC_ALL=C sort -u) <(tr ',' '\n' <<< "${KNOWN}" | sed '/^$/d' | LC_ALL=C sort -u) | paste -sd, -)"
      if [ -n "${NEWF}" ]; then MODE="new"
      else
        MODE="same"
        for _c in $(tr ',' ' ' <<< "$(_kv culprits "${_st}")"); do
          [ "${_c}" = "${SHA}" ] && { MODE="same"; break; }
          if git cat-file -e "${_c}^{commit}" 2>/dev/null; then
            git merge-base --is-ancestor "${SHA}" "${_c}" 2>/dev/null && { MODE="older"; WHY="\`${SHA12}\` é ANCESTRAL do culpado registrado \`${_c:0:12}\` (a bancada dele terminou depois): a quebra é mais velha"; }
          else WHY="${WHY:+${WHY}; }não consegui ler o culpado registrado \`${_c:0:12}\` para medir a ordem"; fi
        done
      fi
    fi
  fi
fi
[ "${MODE}" = "first" ] && [ "${RESULT}" = "failure" ] && [ "${SIG_OK}" != "1" ] && WHY="assinatura ilegível (${SIG_WHY}): os próximos vermelhos não poderão ser comparados com este"

# REVERT só em: first+failure · new (exceto merge de revert) · older
DO_REVERT=0
case "${MODE}" in
  first) [ "${RESULT}" = "failure" ] && DO_REVERT=1 ;;
  new|older) [ "${_is_revert_merge}" = "1" ] || DO_REVERT=1 ;;
esac
if [ "${DO_REVERT}" = "1" ]; then REVERT=""
else
  case "${MODE}" in
    first) REVERT="não tentado (resultado '${RESULT}': o culpado não está provado — só faixa REPROVADA dispara revert)" ;;
    same) REVERT="não tentado: as famílias que falharam já estavam no alarme — o commit HERDOU a quebra" ;;
    new|older) REVERT="não tentado: o commit é o merge de um revert — reverter o revert seria a máquina desfazendo o próprio conserto" ;;
    *) REVERT="não tentado: ${WHY:-sem comparação possível} — sem comparação, não abro revert às cegas" ;;
  esac
fi
REVERTED="-"
# RE-RUN ANTES DO REVERT (SAC-1129): na tentativa 1 o revert que ia sair ADIA para o re-run do workflow_run
DEFER=0
if [ "${DO_REVERT}" = "1" ] && [ "${ATTEMPT}" = "1" ]; then
  DO_REVERT=0; DEFER=1
  REVERT="ADIADO para o re-run: o workflow onion-alarm-rerun pede \`gh run rerun --failed\` quando este run terminar. Verde ⇒ intermitência, sem revert; vermelho ⇒ o revert é preparado"
fi

if [ "${DO_REVERT}" = "1" ]; then
  _gitbot=(-c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com")
  if git ls-remote --exit-code --heads origin "${BRANCH}" >/dev/null 2>&1; then
    REVERT="a branch \`${BRANCH}\` já existia (run repetido) — não refiz"; REVERTED="${SHA12}"
  elif ! git checkout -q -B "${BRANCH}" origin/main 2>/dev/null; then
    REVERT="FALHOU ao preparar a branch a partir de origin/main — revert manual"
  else
    _rv=(revert --no-edit); [ "${_parents}" -ge 2 ] && _rv+=(-m 1)
    if ! git "${_gitbot[@]}" "${_rv[@]}" "${SHA}" >/dev/null 2>&1; then
      git revert --abort >/dev/null 2>&1 || true
      REVERT="FALHOU: o revert de \`${SHA12}\` conflita com o main atual — revert manual"
    elif ! git push -q origin "HEAD:refs/heads/${BRANCH}" 2>/dev/null; then
      REVERT="FALHOU ao empurrar \`${BRANCH}\` — revert manual"
    else
      REVERTED="${SHA12}"
      _body="Revert automático de \`${SHA12}\` (${_subj}), preparado porque a bancada completa reprovou no push ao main: ${RUN_URL}

NÃO foi mergeado por automação, e não deve ser: o merge é pelo caminho verificado (\`bash ops/pr-merge-verified.sh <PR> --merge-commit\`)."
      [ "${MODE}" = "new" ] && _body="${_body}

⚠️ Quebra SOBRE a quebra: o main já estava vermelho (famílias ${KNOWN}); este commit trouxe família nova (${NEWF}). O CI deste revert fica vermelho enquanto a 1ª quebra não sair."
      if _url="$(gh pr create --repo "${REPO}" --base main --head "${BRANCH}" --title "revert: ${_subj} (main quebrado em ${SHA12})" --body "${_body}" 2>&1)"; then
        REVERT="PR de revert aberto: ${_url##*$'\n'}"
      else
        REVERT="branch \`${BRANCH}\` empurrada, mas o PR NÃO abriu ($(printf '%s' "${_url}" | head -n1 | head -c 160)). Abra: \`gh pr create --base main --head ${BRANCH} --fill\`"
      fi
      # PR/push feito por GITHUB_TOKEN não dispara workflow; workflow_dispatch dispara (exceção documentada)
      for _wf in onion-selftest.yml onion-validate.yml; do
        gh workflow run "${_wf}" --repo "${REPO}" --ref "${BRANCH}" >/dev/null 2>&1 \
          && REVERT="${REVERT} · CI disparado: ${_wf}" || REVERT="${REVERT} · CI NÃO disparado: ${_wf}"
      done
    fi
  fi
fi

_fams_line="${SIG_FAMS:-? (${SIG_WHY:-resultado não é failure — não há assinatura})}"
_f="$(mktemp)"
_case="${MODE}"; [ "${DEFER}" = "1" ] && _case="deferred"
case "${_case}" in
  deferred)
    cat > "${_f}" <<EOF
⏳ **Re-run antes do revert**: a bancada completa reprovou no push ao main (tentativa ${ATTEMPT}). Antes de preparar
o revert, o job reprovado roda de novo UMA vez (\`gh run rerun --failed\`, pelo workflow onion-alarm-rerun).

- **Commit suspeito:** \`${SHA}\` — ${_subj}${_pr:+ (PR #${_pr})}
- **Resultado:** \`${RESULT}\` · **modo do alarme:** ${MODE}${NEWF:+ (família nova: ${NEWF})}
- **Famílias que falharam:** ${_fams_line}
${SIG_CASES:+- **Casos:**
${SIG_CASES}
}- **Run:** ${RUN_URL}
- **Revert:** ${REVERT}
${REF_NOTE:+- **Nota:** ${REF_NOTE}
}${WHY:+- **Atenção:** ${WHY}
}
Se o re-run não aparecer neste fio em ~30 min, ele não disparou: rode \`gh run rerun <run> --failed\` ou reverta à
mão pelo caminho verificado. Até a 2ª tentativa terminar, trate o main como suspeito e não mergeie por cima.

$(_marker rerun "${SIG_FAMS:-?}" - "${RUN_URL}")
EOF
    ;;
  first)
    cat > "${_f}" <<EOF
A bancada completa (nível main da bancada em dois níveis) **não passou** no push ao main.

- **Commit culpado:** \`${SHA}\` — ${_subj}${_pr:+ (PR #${_pr})}
- **Resultado:** \`${RESULT}\`
- **Famílias que falharam:** ${_fams_line}
${SIG_CASES:+- **Casos:**
${SIG_CASES}
}- **Run:** ${RUN_URL}
- **Revert:** ${REVERT}
${REF_NOTE:+- **Nota:** ${REF_NOTE}
}${WHY:+- **Atenção:** ${WHY}
}
**Janela declarada:** o main pode ficar quebrado entre o merge e o merge do revert (a bancada completa do
main leva da ordem de 25 min, mais o tempo do merge verificado). É o preço aceito do nível PR rodar só as
famílias tocadas — decisão D_MERGE_PROCESS_ONION_2026_10, passo D. Enquanto este alarme está aberto, não
mergeie nada que não seja o conserto: cada merge novo alarga a janela e complica o revert.

Enquanto esta issue está aberta, um vermelho novo com as **mesmas famílias** só comenta aqui (o commit
herdou a quebra); só família **nova** nomeia suspeito novo e prepara revert dele.
Esta issue fecha sozinha quando a bancada completa voltar a passar num push ao main.

$(_marker first "${SIG_FAMS:-?}" "${REVERTED}")
EOF
    ;;
  *)
    case "${MODE}" in
      same) _head="🔁 **Mesmas famílias**: o main continua vermelho e o commit novo herdou a quebra — **sem revert novo**." ;;
      new) _head="🆕 **Quebra SOBRE a quebra**: família nova (${NEWF}) fora das já conhecidas (${KNOWN}). **Suspeito novo:** \`${SHA}\`." ;;
      older) _head="⏪ **Culpado mais velho**: ${WHY}. **Culpado:** \`${SHA}\`." ;;
      not-failure) _head="⚠️ O main continua sem verde, mas o resultado (\`${RESULT}\`) não é reprovação de faixa — sem revert." ;;
      *) _head="❓ **Comparação impossível**: ${WHY} — **sem revert às cegas**." ;;
    esac
    _sub=""
    if [ "${MODE}" = "same" ]; then
      _sub="- **Famílias agora:** ${SIG_FAMS} · **conhecidas:** ${KNOWN}"
      [ "${SIG_FAMS}" != "${KNOWN}" ] && _sub="${_sub} (parte das conhecidas voltou a passar)"
      [ "${_is_revert_merge}" = "1" ] && _sub="${_sub}
- ⚠️ Este commit é o MERGE DE UM REVERT e o main segue vermelho nas mesmas famílias: a culpa do alarme está REFUTADA ou incompleta — o conserto é para a frente."
      [ -n "${WHY}" ] && _sub="${_sub}
- **Atenção:** ${WHY}"
    fi
    cat > "${_f}" <<EOF
${_head}

- **Commit:** \`${SHA}\` — ${_subj}${_pr:+ (PR #${_pr})}
- **Resultado:** \`${RESULT}\`
- **Famílias que falharam:** ${_fams_line}
${_sub:+${_sub}
}${SIG_CASES:+- **Casos:**
${SIG_CASES}
}${REF_NOTE:+- **Nota:** ${REF_NOTE}
}- **Run:** ${RUN_URL}
- **Revert:** ${REVERT}

$(_marker "${MODE}" "${SIG_FAMS:-?}" "${REVERTED}")
EOF
    ;;
esac

if [ -z "${ISSUE}" ] && [ -n "${REF_TEXT}" ]; then  # herda as famílias da fechada à mão
  { printf '\n_Herdado da #%s:_ ' "${REF_ISSUE}"; grep -o '<!-- onion-alarm v1 [^>]* -->' <<< "${REF_TEXT}" | tr '\n' ' '; echo; } >> "${_f}"
fi
if [ -n "${ISSUE}" ]; then
  gh issue comment "${ISSUE}" --repo "${REPO}" --body-file "${_f}" >/dev/null \
    || { echo "main-bench-alarm: não consegui comentar na issue #${ISSUE}" >&2; rm -f "${_f}"; exit 1; }
  echo "main-bench-alarm: alarme ATUALIZADO na issue #${ISSUE} — modo ${MODE} · ${SHA12} · ${REVERT}"
else
  _created="$(gh issue create --repo "${REPO}" --title "${TITLE}" --body-file "${_f}" 2>/dev/null)" \
    || { echo "main-bench-alarm: não consegui abrir a issue de alarme" >&2; rm -f "${_f}"; exit 1; }
  _mine="$(sed -n 's#.*/issues/\([0-9][0-9]*\).*#\1#p' <<< "${_created}" | tail -n1)"
  echo "main-bench-alarm: alarme ABERTO${_mine:+ (#${_mine})} — modo ${MODE} · ${SHA12} · ${REVERT}"
  # corrida de dois 1ºs vermelhos: a de número maior vira comentário na menor e se fecha
  _low="$(_issues_by_state open 2>/dev/null | head -n1)"
  if [ -n "${_mine}" ] && [ -n "${_low}" ] && [ "${_low}" -lt "${_mine}" ]; then
    { cat "${_f}"; printf '\n\n_(alarme concorrente: abri a #%s ao mesmo tempo; fechei-a como duplicata desta.)_\n' "${_mine}"; } > "${_f}.dup"
    gh issue comment "${_low}" --repo "${REPO}" --body-file "${_f}.dup" >/dev/null 2>&1 \
      && gh issue comment "${_mine}" --repo "${REPO}" --body "Duplicata concorrente da #${_low}: o conteúdo foi para lá. $(_marker dup "${SIG_FAMS:-?}" "${REVERTED}")" >/dev/null 2>&1 \
      && gh issue close "${_mine}" --repo "${REPO}" >/dev/null 2>&1 \
      && echo "main-bench-alarm: corrida — #${_mine} fechada como duplicata da #${_low}" \
      || echo "main-bench-alarm: ⚠ corrida detectada (#${_low} e #${_mine} abertas) e não consegui fundir" >&2
    rm -f "${_f}.dup"
  fi
fi
rm -f "${_f}"
exit 0
