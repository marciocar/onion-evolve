#!/usr/bin/env bash
# Fecha um PR do core na ordem certa — projeções, commit, resíduo, painel estável, lint 0 HARD, push —
# e RECUSA qualquer passo que não se prove.
#
# ── POR QUE EXISTE (defeito medido, 2026-10-05) ─────────────────────────────────────────
# Num só dia, fechando 5 PRs à mão, errei a MESMA sequência três vezes, com o CI vermelho em dois:
#   1. regenerei backlog/índice de leitura ANTES de stagear o grafo novo — os geradores leem o índice
#      do git, então o grafo não entrou na projeção (REGRAS 62 e 84 no CI);
#   2. regenerei o painel testing-state.md ANTES de recarimbar o resíduo — o painel lê os produtores
#      que o resíduo muda, e ficou defasado no commit final (REGRA 81 no CI de #923 e #925);
#   3. encadeei `lint | grep 'Violações HARD'` com `&&` e enviei com "HARD : 2": o grep ACHAR a linha
#      é sucesso, qualquer que seja o número.
# Nenhum dos três é falta de saber a regra; é a ordem escrita à mão em cada sessão. O cuidado vira
# artefato: um caminho só, que falha fechado.
#
# Uso:
#   bash ops/pr-finalize.sh [--rebase] [--push] [--check] [-m "<assunto do commit de projeções>"]
#
#   ONION_LOAD_QUEUE_ROUNDS=N (1..20, padrão 3): esperas do lease de carga antes do exit 75 (ADIADO). TETO DECLARADO da
#             espera: N × ONION_LOAD_WAIT_MAX (padrão 1800 s ⇒ até 90 min). Quem chama com teto próprio passa 1.
#   --check   faz o pré-voo inteiro numa worktree DESCARTÁVEL e diz o que faria — projeções que
#             mudariam, o carimbo do resíduo (ou a recusa), as violações HARD do commit — sem escrever
#             nada no repo: nem árvore, nem índice, nem resíduo, nem ref, nem push. Saída 0 = a rodada
#             real passaria; 1 = recusaria, com o motivo.
#
#   --rebase  traz a branch para cima da origin/main antes de tudo. Conflito em PROJEÇÃO GERADA é
#             resolvido pela versão do commit e regenerado logo depois (até a F4 das portas, conflito em
#             plugins/<v>/ era remontado das fontes; o `plugins/` saiu do core); conflito em qualquer outro
#             arquivo = recusa (rebase abortado, nada muda). Motivo medido (2026-10-05): três PRs do
#             mesmo dia mexiam nas mesmas projeções, e o merge do primeiro deixou os outros dois em
#             conflito ou defasados — o CI nem dispara com o PR em conflito.
#
# Contrato:
#   · trabalha sobre o que JÁ ESTÁ STAGEADO: o conteúdo do PR é decisão de quem chama; este script só
#     acrescenta as projeções geradas e o carimbo do resíduo. Nunca faz `git add -A`.
#   · os commits que ele cria respeitam os hooks (sem --no-verify), salvo ONION_FINALIZE_CHECKPOINT=1,
#     que é checkpoint DECLARADO — nesse caso o gate final é o CI. EXCEÇÃO (2026-10-08, SAC-66): o commit
#     que carrega SÓ projeção gerada e o resíduo deste PR sai sem o hook. O hook rodaria o lint inteiro
#     sobre a árvore, e o passo 4 abaixo roda o MESMO lint sobre o MESMO commit, no ambiente do CI: eram
#     duas passadas por rodada (medido na leva de 2026-10-07/08). O commit que traz conteúdo do PR segue
#     pelo hook. Não é fail-open: nada é enviado sem o lint do commit dar 0 HARD.
#   · O CARIMBO SÓ FICA EM RODADA QUE TERMINA (2026-10-08, SAC-66): uma rodada que falha devolve o resíduo
#     ao estado em que o encontrou (arquivo e índice). Antes, a falha deixava o resíduo carimbado, a rodada
#     seguinte recusava "o código mudou depois da revisão", e a limpeza era à mão (3 vezes num dia).
#   · exit 0 só com: lint em "Violações HARD : 0" literal (rc lido) julgado sobre o COMMIT (worktree destacada
#     do HEAD, com o env do CI — o mesmo que o pre-push e o runner veem), resíduo ✅, painel estável.
#     Qualquer outra coisa = exit 1, nada enviado (commits locais já feitos FICAM, e a mensagem diz). Única
#     exceção: o lease de carga estourou o teto antes do commit local (e do pré-voo) = exit 75 (EX_TEMPFAIL, ADIADO, rode de novo).
#   · NÃO LAVA RESÍDUO (bloqueador B1 do Elenxo, 2026-10-05): a 1ª versão recarimbava o hash de um resíduo
#     caduco mesmo quando o CÓDIGO tinha mudado depois da revisão — código não revisado saía com carimbo de
#     revisado. Agora o resíduo guarda também `reviewed_code_sha256` (o diff SEM as projeções geradas), e o
#     recarimbo só acontece se esse hash não mudou. Resíduo novo (`reviewed_diff_sha256: pendente`) é a
#     declaração de quem revisou: carimba os dois. Código mudado depois da revisão = recusa, "re-revise".
#   · O «PENDENTE» DIZ O QUE VIU (SAC-650, 2026-12-02): ele vem com `reviewed_head: <commit>`, o head que o refutador
#     leu, e o carimbo só sai se o código de agora for o daquele head (o hash +/−, fora o resíduo e as projeções).
#     Antes gravava o que estivesse no índice: no #1816 uma cura e uma edição à mão entraram sob o selo sem refutador.
#   · O SELO NA FÓRMULA ANTIGA SE CONVERTE COM PROVA (SAC-651): onion_r56_reseal_legacy, antes do rebase (a forma
#     antiga só se reproduz na base em que foi gravada). A CLI do mesmo recálculo é ops/residue-reseal.sh.
#   · --push envia a branch atual; nunca a main (o veto de push protege, e este script recusa antes).
#   · NUNCA RODA A BANCADA COMPLETA (D_BANCADA_SEMAFORO_DA_MAQUINA_SEM_COMPLETA_LOCAL, 2026-10-13): a bancada
#     só roda em dois pontos, e os dois são estreitos. (1) O hook do commit de conteúdo: o pre-commit roda a
#     faixa local (`--affected-staged --local`), e o diff na infra da bancada NÃO compra mais a completa. (2) O
#     pré-voo (sempre, desde 2026-10-15): as famílias alteradas. A completa é do CI. Opt-in local: ONION_SELFTEST_FULL=1, que
#     vale para os dois pontos (o pré-voo a traduz, porque o `env -i` a apagaria).
set -uo pipefail

die() { echo "PR-FINALIZE: $*" >&2; exit 1; }
# A ETAPA CORRENTE (2026-10-18, decisão do maestro): rodada morta no meio deixava o log parado na última
# linha boa, sem dizer que morreu, onde, nem com que código. Medido: SIGTERM no pré-voo saiu rc=143 com o
# log terminando em "sombra: …", indistinguível de rodada ainda viva. O trap de saída diz as três coisas.
_STEP="preparação"; _SIG=""
_step() { _STEP="$1"; }
PUSH=0; REBASE=0; CHECK=0; SUBJ="docs: projeções geradas regeneradas"
while [ $# -gt 0 ]; do
  case "$1" in
    --push) PUSH=1 ;;
    --check) CHECK=1 ;;
    --rebase) REBASE=1 ;;
    --force-rebase) shift; FORCE_REBASE="${1-}" ;;   # SAC-649: rebase fora da cabeça da fila, com motivo (ver «A CABEÇA DA FILA»)
    -m) shift; SUBJ="${1:?-m exige assunto}" ;;
    *) die "argumento desconhecido: $1" ;;
  esac
  shift
done

[ "${CHECK}" = 1 ] && { [ "${PUSH}" = 1 ] || [ "${REBASE}" = 1 ]; } && die "--check não escreve nada: não combina com --push nem --rebase"
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "fora de um repositório git"
cd "${ROOT}" || die "não entrei em ${ROOT}"
# rebase de OUTRA MÃO em curso (SAC-136, 2026-10-14): não é nosso, e o motor não toca nele — nem para
# abortar. A recusa vem ANTES do trap da limpeza, então o abort do _cleanup nunca o alcança.
{ [ -d "$(git rev-parse --git-path rebase-merge)" ] || [ -d "$(git rev-parse --git-path rebase-apply)" ]; } \
  && die "há um rebase em curso nesta worktree, começado antes de mim — não mexo nele; termine-o (--continue) ou aborte-o à mão"
BR="$(git branch --show-current)"
[ -n "${BR}" ] || die "HEAD destacado — finalize numa branch de PR"
case "${BR}" in main|master|develop) die "branch '${BR}' é de integração — PR nasce em branch de trabalho" ;; esac
TRAILER="${ONION_COMMIT_TRAILER:-$(python3 -c 'import json,sys
try: print(json.load(open(".claude/settings.json",encoding="utf-8")).get("attribution",{}).get("commit",""))
except Exception: print("")' 2>/dev/null)}"
VERIFY=(); [ "${ONION_FINALIZE_CHECKPOINT:-0}" = 1 ] && VERIFY=(--no-verify)

# .claude/validation/lint-rules.md (REGRA 39) também é regenerado pelo regen-ssot-projections.sh: fora da
# lista, ficava regenerado na árvore e defasado no commit (bloqueador B2 do Elenxo).
# A lista e o hash de código vêm da FONTE ÚNICA (onion-regen-lib.sh), que o pre-commit também usa.
# shellcheck source=/dev/null
# Carregada do lado DO MOTOR (ops/../.claude/validation), não do repo onde ele roda: a bancada exercita o
# motor num sandbox sem a lib, e a 1ª forma (git rev-parse) quebrou ali — a lib é do motor, não do alvo.
_ONION_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.claude/validation/onion-regen-lib.sh"
[ -r "${_ONION_LIB}" ] || { echo "PR-FINALIZE: lib ausente (${_ONION_LIB}) — não calculo hash de código sem ela" >&2; exit 1; }
. "${_ONION_LIB}"
GENERATED="${ONION_GENERATED}"
RES="docs/evolution/review/$(printf '%s' "${BR}" | tr / -).md"
# Julga SEMPRE no contexto de PR, como o runner (antes do `gh pr create` a guarda do resíduo dizia "fora de
# escopo" e o motor aceitava — maior M3 do Elenxo). Número real se houver; 0 se ainda não há PR.
PRNUM="$(gh pr list --head "${BR}" --state open --json number --jq '.[0].number' 2>/dev/null || true)"
_ci() { GITHUB_EVENT_NAME=pull_request GITHUB_HEAD_REF="${BR}" GITHUB_REF_NAME="${PRNUM:-0}/merge" "$@"; }
_codehash() {  # identidade do CÓDIGO do índice contra a base, SEM o resíduo e SEM as projeções geradas.
  # `git patch-id --stable` (maior 4 do Elenxo 2): a 1ª forma hasheava o diff cru, e a linha `index` e o
  # contexto mudam num rebase LIMPO — o motor dizia "o código mudou" sem ninguém ter mudado nada, e o
  # falso positivo ensinava a lavar à mão. O patch-id é estável sob rebase e muda quando o hunk muda.
  # Exclui SÓ o resíduo deste PR (menor 8): outro arquivo em docs/evolution/review/ é código.
  onion_codehash "${RES}"
}
_field() {  # lê o campo como a guarda lê (só o frontmatter, sem aspas), e sem espaço nas pontas
  awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1' "${RES}" \
    | sed -n "s/^$1:[[:space:]]*//p" | head -1 | tr -d '"' | sed 's/[[:space:]]*$//'
}

# ── LIMPEZA ÚNICA E O CARIMBO TRANSACIONAL (SAC-66, 2026-10-08) ─────────────────────────────
# Um trap só: antes havia um `trap … EXIT` no passo 3, e qualquer outro trap o sobrescreveria em silêncio.
_WTS=(); _DIRS=(); _DONE=0; _RES_SNAP=""; _RES_IDX=""; _RES_HAD_IDX=0; _OWN_REBASE=0; _RES_HEAD=""
_snap_res() {  # o estado do resíduo ANTES de a rodada mexer nele: arquivo e entrada do índice
  [ -f "${ROOT}/${RES}" ] || return 0
  _RES_SNAP="$(mktemp)"; _DIRS+=("${_RES_SNAP}")
  cp "${ROOT}/${RES}" "${_RES_SNAP}"
  if _RES_IDX="$(git -C "${ROOT}" rev-parse -q --verify ":${RES}" 2>/dev/null)"; then _RES_HAD_IDX=1; else _RES_IDX=""; fi
  _RES_HEAD="$(git -C "${ROOT}" rev-parse -q --verify "HEAD:${RES}" 2>/dev/null || echo ausente)"
}
_restore_res() {  # rodada que NÃO terminou não deixa carimbo: devolve arquivo e índice como estavam
  [ "${_DONE}" = 1 ] && return 0
  [ -n "${_RES_SNAP}" ] && [ -f "${_RES_SNAP}" ] || return 0
  local cur; cur="$(git -C "${ROOT}" rev-parse -q --verify ":${RES}" 2>/dev/null || true)"
  if cmp -s "${_RES_SNAP}" "${ROOT}/${RES}" && [ "${cur}" = "${_RES_IDX}" ]; then return 0; fi
  cp "${_RES_SNAP}" "${ROOT}/${RES}"
  if [ "${_RES_HAD_IDX}" = 1 ]; then git -C "${ROOT}" update-index --cacheinfo "100644,${_RES_IDX},${RES}"
  else git -C "${ROOT}" reset -q -- "${RES}" >/dev/null 2>&1 || true; fi
  # O CARIMBO JÁ COMMITADO NESTA RODADA (SAC-782, medido no SAC-792): o passo 1 commita o resíduo carimbado, e o passo
  # 3/4 que reprova depois disso não o tira do commit. Arquivo e índice voltam ao «pendente» (a rodada seguinte recarimba
  # pela prova), mas a frase de antes («voltou ao estado em que foi encontrado») descrevia só o índice e escondia que o
  # COMMIT ficou com o carimbo. Agora ela diz qual dos dois aconteceu.
  local hb; hb="$(git -C "${ROOT}" rev-parse -q --verify "HEAD:${RES}" 2>/dev/null || echo ausente)"
  if [ "${hb}" != "${_RES_HEAD}" ] && [ "${hb}" != ausente ]; then
    echo "PR-FINALIZE: a rodada não terminou — o arquivo e o índice do resíduo voltaram ao estado em que foram encontrados, mas o carimbo FICOU no commit $(git -C "${ROOT}" rev-parse --short HEAD) desta rodada (o índice agora o desfaz; a rodada seguinte recarimba pela prova do reviewed_head)" >&2
  else
    echo "PR-FINALIZE: a rodada não terminou — o resíduo voltou ao estado em que foi encontrado (o carimbo só fica em rodada que termina)" >&2
  fi
}
_abort_own_rebase() {  # SAC-136: morto no MEIO do rebase que ELE começou, o motor desfaz o rebase
  # A 2.1.300 do Claude Code mata o comando de fundo 1,5 s depois da saída da sessão (medido pelo juiz do
  # radar E3 r11). O SIGTERM roda este trap, mas antes ele não abortava o `git rebase` do --rebase: a
  # worktree ficava em rebase e a rodada seguinte morria no pré-check do índice. Só o rebase PRÓPRIO
  # (_OWN_REBASE, ligado ao começar e desligado quando ele termina); o alheio é recusado lá em cima.
  [ "${_OWN_REBASE}" = 1 ] || return 0
  _OWN_REBASE=0
  # --path-format=absolute: o --git-path sai relativo ao -C, e o `[ -d ]` o leria contra o cwd do trap
  { [ -d "$(git -C "${ROOT}" rev-parse --path-format=absolute --git-path rebase-merge)" ] \
    || [ -d "$(git -C "${ROOT}" rev-parse --path-format=absolute --git-path rebase-apply)" ]; } || return 0
  if git -C "${ROOT}" rebase --abort >/dev/null 2>&1; then
    echo "PR-FINALIZE: a rodada morreu no meio do rebase — rebase abortado, a branch voltou ao HEAD de antes" >&2
  else
    echo "PR-FINALIZE: a rodada morreu no meio do rebase e o abort FALHOU — rode 'git rebase --abort' à mão" >&2
  fi
}
_cleanup() {
  local _rc=$?   # PRIMEIRA linha: qualquer comando antes trocaria o código de saída da rodada
  _abort_own_rebase
  _restore_res
  local w; for w in "${_WTS[@]}"; do git -C "${ROOT}" worktree remove --force "${w}" >/dev/null 2>&1; done
  local x; for x in "${_DIRS[@]}"; do rm -rf "${x}"; done
  if [ -n "${_SIG}" ]; then
    echo "PR-FINALIZE: MORREU por sinal ${_SIG} na etapa «${_STEP}» (rc=${_rc}) — a rodada não terminou" >&2
  elif [ "${_rc}" != 0 ]; then
    echo "PR-FINALIZE: parou na etapa «${_STEP}» (rc=${_rc})" >&2
  fi
}
trap _cleanup EXIT
# Sem estes dois, o sinal mata o bash SEM rodar o trap de saída (medido: nada de limpeza nem de linha).
# Ressalva do bash: o trap só roda quando o filho em primeiro plano termina; o runner que mata o GRUPO
# de processos (o caso medido) derruba o filho junto, e a linha sai na hora.
trap '_SIG=TERM; exit 143' TERM
trap '_SIG=INT; exit 130' INT

_only_generated() {  # o índice só traz projeção gerada e o resíduo deste PR?
  local f
  while IFS= read -r f; do
    [ -n "${f}" ] || continue
    [ "${f}" = "${RES}" ] && continue
    onion_is_generated "${f}" || return 1
  done < <(git diff --cached --name-only)
  return 0
}

_commit() {  # $1 = assunto; commita SÓ se há algo stageado
  git diff --cached --quiet && return 0
  local v=("${VERIFY[@]}") why=""
  # SÓ projeção + resíduo: o hook seria a 2ª passada do mesmo lint que o passo 4 faz sobre ESTE commit,
  # no ambiente do CI, antes de qualquer envio. Conteúdo do PR no índice → o hook roda, como sempre.
  if [ "${#v[@]}" = 0 ] && _only_generated; then
    v=(--no-verify); why=" — só projeção e resíduo: o lint do commit (passo 4) é o gate, uma passada em vez de duas"
  fi
  local args=(-q "${v[@]}" -m "$1")
  [ -n "${TRAILER}" ] && args+=(-m "${TRAILER}")
  local log hf; log="$(mktemp)"; hf="$(mktemp)"; _DIRS+=("${log}" "${hf}")
  if ! ONION_LINT_HARD_FILE="${hf}" git commit "${args[@]}" > "${log}" 2>&1; then
    cat "${log}" >&2
    # o QUE reprovou, por último (SAC-66): antes saía só "o gate local reprovou", e saber a regra custava
    # rodar o lint inteiro de novo
    echo "PR-FINALIZE: o que reprovou o commit:" >&2
    if [ -s "${hf}" ]; then sed 's/^/  /' "${hf}" >&2
    else grep -E 'VIOLATION|❌|✗|ABORTOU|MORREU' "${log}" | tail -15 | sed 's/^/  /' >&2; fi
    die "commit recusado ('$1') — o gate local reprovou; corrija e rode de novo"
  fi
  cat "${log}"
  [ -n "${why}" ] && echo "PR-FINALIZE: commit '$1' sem o hook${why}"
  return 0
}

# ── O TETO DA FILA DE PRs (SAC-626, decisão do maestro de 2026-11-30) ────────────────────────────────────────────
# Com a fila do core acima do teto (3), o push que ABRIRIA um PR novo é recusado AQUI, ANTES do commit do índice,
# do rebase, do pré-voo e da espera da carga: drenar vem antes de abrir, e a recusa não deixa nada local feito. A
# branch que já tem PR segue (empurrar o que existe não é PR novo), e a que cita um card isento
# (ops/pr-queue-exempt.tsv: o que ataca a causa) também — inclusive pelo assunto do -m, que ainda vai virar commit.
# Fila ilegível (rc 2) AVISA e segue: congelar todo o trabalho porque a rede caiu seria pior que a fila. Erro de uso
# ou de configuração (rc 3) morre. Escape declarado: ONION_PR_QUEUE=off.
if [ "${PUSH}" = 1 ] && [ "${ONION_PR_QUEUE:-on}" != off ] && [ -r ops/pr-queue.sh ]; then
  _step "fila de PRs (teto)"
  _pq_out="$(ONION_PR_QUEUE_SUBJECT="${SUBJ}" timeout 180 bash ops/pr-queue.sh --check-new "${BR}" 2>&1)"; _pq_rc=$?
  case "${_pq_rc}" in
    0) echo "PR-FINALIZE: ${_pq_out##*$'\n'}" ;;
    1) printf '%s\n' "${_pq_out}" | sed 's/^/PR-FINALIZE: /' >&2
       die "a fila de PRs do core está acima do teto: nada foi commitado, rebaseado nem enviado (drene antes; ONION_PR_QUEUE=off só por decisão nomeada)" ;;
    3) die "pr-queue recusou a configuração: ${_pq_out##*$'\n'}" ;;
    *) echo "PR-FINALIZE: ⚠️ a fila de PRs NÃO foi medida (pr-queue rc=${_pq_rc}: ${_pq_out##*$'\n'}) — sigo, e o pulso da batuta mede de novo" >&2 ;;
  esac
fi
# ── A CABEÇA DA FILA (SAC-649, 2026-12-02) ────────────────────────────────────────────────────────────────────────
# «três rebases é falta de método» (maestro, 01/12): o #1811 rebaseou 3 vezes porque vários PRs fechavam juntos. Rebase
# só na CABEÇA da fila (ops/pr-queue.sh head: a marcada, ou a derivada, o PR pronto mais antigo), logo antes do merge.
# Fora dela o --rebase é RECUSADO com rc 77 (EX_NOPERM: não é a vez deste PR), antes de commitar o índice ou rebasear:
# a recusa não deixa nada feito. --force-rebase "<motivo>" passa e REGISTRA o motivo (force-rebase.tsv, no estado da
# fila). ONION_PR_FINALIZE_FORCE_REBASE é o MESMO escape por ambiente, para o ops/pr-merge-verified.sh: ele roda o
# pr-finalize DA BRANCH, que pode ser anterior a esta flag, e uma flag desconhecida morreria lá. Fila ilegível (rc 2)
# avisa e segue, como o teto; uso inválido (rc 3: --force-rebase sem motivo) e força sem registro (rc 4) morrem.
if [ -n "${FORCE_REBASE+x}" ] && [ "${REBASE}" != 1 ]; then die "--force-rebase só vale com --rebase"; fi
if [ "${REBASE}" = 1 ] && [ -r ops/pr-queue.sh ]; then
  _step "cabeça da fila"
  # a flag vale mesmo vazia (e morre: motivo é obrigatório); o ambiente só vale preenchido (exportado vazio = ausente)
  _fr_args=()
  if [ -n "${FORCE_REBASE+x}" ]; then _fr_args=(--force "${FORCE_REBASE}")
  elif [ -n "${ONION_PR_FINALIZE_FORCE_REBASE:-}" ]; then _fr_args=(--force "${ONION_PR_FINALIZE_FORCE_REBASE}"); fi
  _hd_out="$(timeout 180 bash ops/pr-queue.sh head is "${PRNUM:--}" --branch "${BR}" "${_fr_args[@]}" 2>&1)"; _hd_rc=$?
  case "${_hd_rc}" in
    0) printf '%s\n' "${_hd_out}" | sed 's/^/PR-FINALIZE: /' ;;
    1) printf '%s\n' "${_hd_out}" | sed 's/^/PR-FINALIZE: /' >&2
       echo "PR-FINALIZE: --rebase RECUSADO fora da cabeça da fila: nada foi commitado, rebaseado nem enviado" >&2; exit 77 ;;
    3|4) die "pr-queue recusou o pedido da cabeça: ${_hd_out##*$'\n'}" ;;   # 4 = o --force-rebase não foi registrado
    *) echo "PR-FINALIZE: ⚠️ a cabeça da fila NÃO foi medida (pr-queue rc=${_hd_rc}: ${_hd_out##*$'\n'}) — sigo com o rebase" >&2 ;;
  esac
fi
# ── O SELO NA FÓRMULA ANTIGA SE CONVERTE ANTES DO REBASE (SAC-651, 2026-12-02) ────────────────────────────────────
# A forma antiga do hash de código (patch-id com contexto) só reproduz o código enquanto a base não muda: depois do
# rebase o contexto é outro e o selo antigo deixa de ser provável (o que se curou à mão no #1791, #1802 e #1811). Então
# a conversão, com a prova no resíduo, acontece AQUI, antes. rc 2 (já na forma nova) e rc 1 (nem a antiga bate) seguem
# calados: o _restamp adiante decide, e recusa o código mudado como sempre.
# Com o diff `pendente` o bloco não roda (achado da passada isolada): o carimbo do pendente regrava o hash de código de
# qualquer jeito, e a prova ficaria apontando para um selo que não é o final. Convertido, o resíduo entra no commit do
# índice antes do rebase (o ramo «índice sujo» abaixo) — um commit só de resíduo, declarado.
if [ "${REBASE}" = 1 ] && [ -f "${RES}" ] && [ -n "$(_field reviewed_code_sha256)" ] && [ "$(_field reviewed_diff_sha256)" != pendente ]; then
  _step "recarimbo da fórmula (antes do rebase)"
  if onion_r56_reseal_legacy "${RES}" "${RES}" >/dev/null; then
    git add -- "${RES}" || die "não stageei o resíduo convertido"
    echo "PR-FINALIZE: selo convertido da fórmula antiga para a nova antes do rebase, com a prova no resíduo"
  fi
fi
_PRECOMMIT=0
if [ "${REBASE}" = 1 ]; then
  _step "rebase sobre a origin/main"
  # ÍNDICE SUJO (2026-10-18, decisão do maestro): antes o motor RECUSAVA ("commite antes"), e o commit à mão
  # rodava o pre-commit inteiro (~20 min nesta VPS) para um commit que a etapa 4 abaixo lint de qualquer
  # forma, sobre o commit, no ambiente do CI. Agora o conteúdo stageado vira commit AQUI, pelo mesmo
  # _commit (a mesma regra de hook: com o checkpoint, sem o hook; sem ele, o hook roda), e só então o
  # rebase. Nada de stash: o --autostash devolveria o conteúdo FORA do índice, e ele sumiria do commit.
  if ! git diff --cached --quiet; then
    _step "commit do conteúdo antes do rebase"
    _commit "${SUBJ}"
    _PRECOMMIT=1
    echo "PR-FINALIZE: índice sujo — o conteúdo virou o commit '${SUBJ}' antes do rebase; as etapas 3 e 4 (contrato e lint) julgam esse commit"
    _step "rebase sobre a origin/main"
  fi
  git fetch -q origin || die "fetch falhou"
  _OWN_REBASE=1   # daqui até o fim do bloco o rebase é NOSSO: morte no meio = o _cleanup o aborta
  # DRIVER DAS FAMÍLIAS (SAC-146, 2026-10-15): o .gitattributes liga a bancada a `merge=onion-selftest-families`,
  # e a config do driver vai por `git -c` (nada persiste na config do repo). Ele resolve SÓ o conflito de
  # famílias acrescentadas lado a lado (base vazia, blocos inteiros, sem nome repetido, bash -n); qualquer
  # outro conflito do arquivo continua conflito e cai na recusa abaixo. Sem o driver no disco, merge de texto.
  _RB_CFG=(); _RB_LOG="$(mktemp)"; _DIRS+=("${_RB_LOG}")
  # Driver que não consegue rodar (python3 ausente) deixa o arquivo como o da main, SEM marcadores: só liga
  # com o interpretador presente, e o caminho vai entre aspas simples (raiz com espaço).
  [ -f "${ROOT}/ops/merge-drivers/selftest-families.py" ] && command -v python3 >/dev/null 2>&1 \
    && _RB_CFG=(-c merge.onion-selftest-families.name=onion-selftest-families \
    -c "merge.onion-selftest-families.driver=python3 -I '${ROOT}/ops/merge-drivers/selftest-families.py' %O %A %B %L %P")
  if ! git "${_RB_CFG[@]}" rebase --autostash origin/main >/dev/null 2>"${_RB_LOG}"; then
    for _r in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
      _c="$(git diff --name-only --diff-filter=U)"
      [ -n "${_c}" ] || break
      for _f in ${_c}; do
        if ! onion_is_generated "${_f}"; then
          sed -n 's/^.*SELFTEST-FAMILIES: /PR-FINALIZE: /p' "${_RB_LOG}" >&2   # o PORQUÊ do driver não resolver
          git rebase --abort >/dev/null 2>&1; die "conflito REAL em ${_f} — rebase abortado, nada mudou; resolva à mão"
        fi
        # projeção gerada em conflito: o lado da main vence aqui e a regeneração adiante a refaz.
        # (Até a F4 das portas, 2026-10-10, plugins/<vertical> tinha ramo próprio, remontado das fontes
        # mescladas — SAC-67. O `plugins/` saiu do core e o ramo saiu com ele.)
        git checkout --theirs -- "${_f}" && git add -- "${_f}"
        # o ops/pr-merge-verified.sh (core-only) lê esta linha para dizer no PR a CAUSA do auto-rebase (H5)
        echo "PR-FINALIZE: conflito de projeção resolvido em ${_f} (a regeneração refaz)"
      done
      GIT_EDITOR=true git "${_RB_CFG[@]}" rebase --continue >/dev/null 2>>"${_RB_LOG}" && break
    done
    [ -d "$(git rev-parse --git-path rebase-merge)" ] || [ -d "$(git rev-parse --git-path rebase-apply)" ] \
      && { git rebase --abort >/dev/null 2>&1; die "rebase não terminou — abortado, nada mudou"; }
  fi
  # o rebase pode falhar SEM deixar estado (ex.: arquivo não rastreado que a main traz) — e a 1ª versão
  # declarava "rebaseado" assim mesmo (maior M2 do Elenxo). A prova é a ancestralidade, não a mensagem.
  # o que o driver resolveu é DITO (uma linha por conflito): o código combinado é novo, e o hash de código
  # do resíduo muda pelo contexto — a re-revisão declarada é a do caminho de sempre (o _restamp abaixo para)
  sed -n 's/^.*SELFTEST-FAMILIES: /PR-FINALIZE: /p' "${_RB_LOG}"
  _OWN_REBASE=0   # o rebase terminou (ou não deixou estado): nada mais a abortar
  git merge-base --is-ancestor origin/main HEAD || die "o rebase NÃO trouxe a origin/main para baixo do HEAD — nada a enviar"
  echo "PR-FINALIZE: rebaseado sobre origin/main @ $(git rev-parse --short origin/main)"
fi

_kb_counts() {
  # as CONTAGENS do índice da KB (REGRA 110), derivadas do disco (SAC-625): dois PRs que acrescentam uma KB cada
  # fazem o mesmo 61→62, e o rebase sai limpo e velho (medido no #1795). Só os números; as entradas são humanas.
  # Só stageia se o índice estava LIMPO na árvore antes: edição à mão não stageada não entra de carona.
  local kbi=docs/knowledge-base/index.md
  # E só no PR que TOCA a KB (achado da passada adversarial): sem isso, os números velhos vindos da main entravam de
  # carona num PR que nem mexe em docs/knowledge-base/.
  local kbt; kbt="$(git diff --name-only origin/main...HEAD -- docs/knowledge-base/ 2>/dev/null; git diff --cached --name-only -- docs/knowledge-base/ 2>/dev/null)"
  if [ -n "${kbt}" ] && [ -f .claude/validation/kb-index-check.sh ] && [ -f "${kbi}" ] && git diff --quiet -- "${kbi}"; then
    bash .claude/validation/kb-index-check.sh . --write-counts >/dev/null || die "kb-index-check.sh --write-counts falhou"
    git diff --quiet -- "${kbi}" || git add -- "${kbi}" || return 1
  fi
  return 0
}

_regen() {  # regenera TODA projeção gerada com catraca no lint e stageia só elas
  # REGIME POSTMERGE (SAC-626, D_POSTMERGE_WRITER_LIGADO_2026_11): o PR NÃO carrega projeção. Em vez de regenerar,
  # devolve à versão da main toda projeção que a branch escreveu (a REGRA 124 barraria o commit), e anuncia cada uma.
  if [ "$(onion_projection_mode "${ROOT}")" = postmerge ]; then
    echo "PR-FINALIZE: regime postmerge — projeções NÃO regeneradas (o escritor pós-merge as escreve na main)"
    local _carried _pf
    _carried="$(onion_projection_carried "${ROOT}")" || { echo "PR-FINALIZE: ⚠️  não julguei se a branch carrega projeção (sem origin/main ou merge-base) — a REGRA 124 decide"; return 0; }
    while IFS= read -r _pf; do
      [ -n "${_pf}" ] || continue
      if git cat-file -e "origin/main:${_pf}" 2>/dev/null; then
        git checkout origin/main -- "${_pf}" && echo "PR-FINALIZE: ${_pf} devolvida à versão da main (o PR não carrega projeção)"
      else
        git rm -q --cached -- "${_pf}" && echo "PR-FINALIZE: ${_pf} não existe na main — tirada do índice (o escritor a cria na main)"
      fi
    done <<< "${_carried}"
    # as CONTAGENS do índice da KB seguem no PR: o index.md é FONTE (as entradas são da mão), não projeção
    _kb_counts || return 1
    return 0
  fi
  bash .claude/utils/adopt/regen-ssot-projections.sh "${ROOT}" >/dev/null || die "regen-ssot-projections.sh falhou"
  bash .claude/validation/kg-backlog-project.sh --write >/dev/null || die "kg-backlog-project.sh falhou"
  # --out: temporário ao lado + mv só com rc 0; rc 2 e rc 3 com índice povoado deixam o vivo intacto (no core,
  # índice vazio nunca é legítimo, então rc≠0 morre aqui como antes)
  bash .claude/validation/kg-trace.sh . --emit-index --out docs/onion/kg-read-index.tsv \
    || die "kg-trace.sh --emit-index --out falhou — o índice vivo ficou intacto"
  if [ -f .claude/validation/federation-console.sh ]; then
    local con; con="$(mktemp)"
    bash .claude/validation/federation-console.sh > "${con}" || { rm -f "${con}"; die "federation-console.sh falhou"; }
    [ -s "${con}" ] && mv "${con}" docs/onion/federation-console.html || rm -f "${con}"
  fi
  # o mapa vivo do ciclo (SAC-821, REGRA 126): projeção dos carimbos do ciclo, que o rebase traz de outros PRs
  if [ -f .claude/validation/cycle-map.sh ]; then
    local cmap; cmap="$(mktemp)"
    bash .claude/validation/cycle-map.sh > "${cmap}" || { rm -f "${cmap}"; die "cycle-map.sh falhou"; }
    [ -s "${cmap}" ] && mv "${cmap}" docs/onion/cycle-map.html || rm -f "${cmap}"
  fi
  # catálogo da raiz (REGRA 76 (marketplace.json da raiz aponta o repo PÚBLICO e é projeção dos manifestos)): projeção dos manifestos desde a F4 das portas (2026-10-10). O --write já
  # escreve por temp+mv (o gerador lê o topo do próprio arquivo).
  if [ -f .claude/validation/marketplace-root-check.sh ] && [ -f .claude-plugin/marketplace.json ]; then
    bash .claude/validation/marketplace-root-check.sh "${ROOT}" --write >/dev/null || die "marketplace-root-check.sh --write falhou"
  fi
  # mapa da federação (REGRA 38): projeção do members.yaml que o motor não regenerava (SAC-67)
  if [ -f .claude/validation/graph.sh ] && [ -f docs/evolution/federation/members.yaml ]; then
    local map; map="$(mktemp)"
    bash .claude/validation/graph.sh --map > "${map}" 2>/dev/null && [ -s "${map}" ] && mv "${map}" docs/onion/federation-map.md || rm -f "${map}"
  fi
  _kb_counts || return 1
  # lista EXPLÍCITA: docs/onion/metrics/*.jsonl churna sozinho e não pertence a PR nenhum
  local f; for f in ${GENERATED}; do
    if [ -f "${f}" ]; then git add -- "${f}" || return 1; fi
  done
  # o rc da função é o do laço, e o `[ -f ]` do ÚLTIMO item ausente devolvia 1 — com federation-map.md no
  # fim da lista, um repo sem ele recusava a rodada inteira (pego pela bancada do --check, SAC-67).
  return 0
}

_ovo_exempt() {  # rc 0 = a GUARDA declara este PR isento do resíduo (edita SÓ o workflow do revisor: ovo-galinha).
  # Uma pergunta só, à própria guarda, usada nos DOIS pontos que exigem resíduo (0a e _restamp). A 1ª cura
  # (#1226) cobriu só o _restamp, e o 0a seguia barrando o mesmo PR antes de chegar lá (medido, 2026-10-20).
  grep -qF '⊘ fora de escopo: PR-edita-o-proprio-revisor(ovo-galinha)' \
    <<< "$(_ci bash .claude/validation/review-artifact-check.sh . 2>&1)"
}

_twin_ok() {  # rc 0 = a GUARDA aceita o resíduo da MÃE para este gêmeo (SAC-1052, decisão O1): sem resíduo próprio, o
  # código do gêmeo é o revisado na mãe. A mesma pergunta à guarda nos DOIS pontos que exigem resíduo, como o _ovo_exempt.
  # Nada se carimba: o resíduo é da mãe, e o carimbo dela já é a prova.
  # Lê o CÓDIGO da saída tsv (SOFT GEMEO-DA-MAE), nunca a prosa (núcleo 15); nome fora das duas formas da convenção nem
  # chama a guarda (o pre-pr achou a guarda rodando à toa em toda branch sem resíduo). PAR: onion_r56_twin_parent da lib.
  [ ! -f "${RES}" ] || return 1
  case "${BR}" in hotfix-twin/?*|hotfix/?*-develop) ;; *) return 1 ;; esac
  awk -F'\t' '$1 == "SOFT" && $2 == "GEMEO-DA-MAE" { f = 1 } END { exit !f }' \
    <<< "$(_ci bash .claude/validation/review-artifact-check.sh . --format=tsv 2>/dev/null)"
}

_base_check() {  # recusa a rodada se a base do selo não é a do remoto
  # KG-vps-644: numa cópia com a origin/main parada, o selo contava o código de outros PRs e saía errado e calado, como no
  # pre-commit antes da KG-vps-641. Nem o --rebase garante: no clone de um ramo só, o fetch sai 0 e a origin/main fica
  # velha. Sem rede e sem fetch dos últimos 15 min, recusa dizendo NÃO MEDIDO, também com o resíduo em dia: não há como saber.
  local why
  why="$(onion_r56_base_fresh)" || die "o selo não sai: ${why}; depois rode o pr-finalize de novo"
  [ -z "${why}" ] || echo "PR-FINALIZE: ⚠️  ${why}"
}
_restamp() {  # carimba o resíduo e o STAGEIA, sem commitar. Com o índice sujo a guarda calcula o hash
  # SOBRE O ÍNDICE (--cached) e exclui o próprio resíduo — então carimbar ANTES do commit faz o
  # pre-commit já encontrar o resíduo casando. A 1ª versão commitava as projeções e SÓ DEPOIS carimbava:
  # depois de um --rebase o gate do commit de projeções reprovava pela REGRA 56 (PR aberto carrega
  # RESÍDUO da passada adversarial) antes de o carimbo chegar (dogfood no PR #924, 2026-10-05).
  local out sha decl code rcode
  out="$(_ci bash .claude/validation/review-artifact-check.sh . 2>&1)"
  # ISENÇÃO DECLARADA da guarda (vocabulário fechado dela): o PR que edita SÓ o workflow do revisor não é
  # gateado por ele (ovo-galinha: a action se auto-pula). A guarda sai 0 com "⊘ fora de escopo"; antes o
  # motor morria aqui pedindo hash ou ✅ que a guarda, por desenho, não dá (medido no pin v1.0.254, 2026-10-20).
  # Aceita SÓ esse rótulo, e o declara: qualquer outro "fora de escopo" segue recusado.
  if _ovo_exempt; then
    echo "PR-FINALIZE: isenção declarada pela guarda do resíduo: PR-edita-o-proprio-revisor(ovo-galinha) — sem carimbo; a prova é o PR seguinte" >&2
    return 0
  fi
  if _twin_ok; then
    echo "PR-FINALIZE: gêmeo sem resíduo próprio: a guarda aceitou o resíduo da mãe pela identidade do código (O1, SAC-1052) — sem carimbo" >&2
    return 0
  fi
  [ -f "${RES}" ] || die "resíduo ausente: ${RES} — escreva a passada adversarial (REGRA 56) e rode de novo"
  # `die` dentro de $(...) não aborta o script (maior 3 do Elenxo 2): o rc da substituição é lido aqui
  code="$(_codehash)" || exit 1
  grep -qE '^[0-9a-f]{64}$' <<< "${code}" || die "hash de código inválido ('${code}') — não carimbo nada"
  rcode="$(_field reviewed_code_sha256)"
  [ -z "${rcode}" ] || grep -qE '^[0-9a-f]{64}$' <<< "${rcode}" || die "reviewed_code_sha256 fora da forma canônica ('${rcode}') — corrija à mão"
  if grep -q '✅' <<< "${out}"; then
    # casando: só garante o hash de código (resíduos antigos não o tinham)
    [ -n "${rcode}" ] || { sed -i "/^reviewed_diff_sha256:/a reviewed_code_sha256: ${code}" "${RES}"; git add -- "${RES}"; }
    return 0
  fi
  sha="$(grep -oE '(atual|diff é) [0-9a-f]{64}' <<< "${out}" | grep -oE '[0-9a-f]{64}' | tail -1)"
  [ -n "${sha}" ] || die "a guarda do resíduo não deu hash nem ✅ no contexto de PR: ${out##*$'\n'}"
  # BLOQUEADOR do Elenxo 2: a forma anterior tratava QUALQUER valor não-hex como "pendente" — um hash
  # entre aspas ou com espaço no fim (4 resíduos do acervo usam aspas) caía no ramo de resíduo novo e o
  # motor recarimbava código não revisado. Só o literal `pendente` declara revisão nova.
  decl="$(_field reviewed_diff_sha256)"
  local why
  if [ "${decl}" = pendente ]; then
    # resíduo NOVO: a declaração de quem revisou — e ela tem de dizer O QUE viu (SAC-650): o reviewed_head, cujo código
    # tem de ser o de agora (mais só projeções e o próprio resíduo). Antes o carimbo gravava o que estivesse no índice.
    why="$(onion_r56_pending_check "${RES}" "${RES}")" || die "o selo não sai: ${why}"
  elif ! grep -qE '^[0-9a-f]{64}$' <<< "${decl}"; then
    die "reviewed_diff_sha256 fora da forma canônica ('${decl}') — escreva 'pendente' (revisão nova) ou o hash de 64 hex"
  elif [ -z "${rcode}" ]; then
    die "resíduo caduco e SEM reviewed_code_sha256 — não dá para provar que só as projeções mudaram; re-revise e ponha 'reviewed_diff_sha256: pendente'"
  elif [ "${rcode}" != "${code}" ]; then
    # o selo na fórmula ANTIGA (SAC-651) que ainda reproduz o código de agora: converte com prova, e segue
    if why="$(onion_r56_reseal_legacy "${RES}" "${RES}")"; then
      echo "PR-FINALIZE: selo convertido da fórmula antiga para a nova, com a prova no resíduo (${rcode:0:12} → ${code:0:12})"
    else
      die "o CÓDIGO mudou depois da revisão (hash de código ${rcode:0:12} → ${code:0:12}) — re-revise e ponha 'reviewed_diff_sha256: pendente' com o reviewed_head que o refutador leu (selo da fórmula antiga: ops/residue-reseal.sh antes do rebase); o motor não recarimba revisão que não houve"
    fi
  fi
  sed -i "s/^reviewed_diff_sha256: .*/reviewed_diff_sha256: ${sha}/" "${RES}"
  if grep -q '^reviewed_code_sha256:' "${RES}"; then sed -i "s/^reviewed_code_sha256: .*/reviewed_code_sha256: ${code}/" "${RES}"
  else sed -i "/^reviewed_diff_sha256:/a reviewed_code_sha256: ${code}" "${RES}"; fi
  git add -- "${RES}"
}

_kg_gate_digest() {  # <saída do ops/kg-gate-ci.sh> → as linhas que dizem POR QUE reprovou. Só EXIBE: quem decide é o rc.
  # A kg-ssot 4.18.0 fala inglês por padrão (a língua vem de KG_SSOT_LANG, LANGUAGE, LC_ALL, LC_MESSAGES e LANG),
  # e o kg_gate.py não tem saída de máquina; por isso o filtro aceita as duas línguas. Dívida: trocar por JSON
  # quando o gate tiver um. GATE/VENDOR QUEBRADO entrou aqui também: rc 2 do gate não mostrava linha nenhuma.
  grep -E '^✗|QUEBRAD|BROKEN|divergente|divergent|ausente|missing|Error|erro' "$1" \
    | grep -vE '\((herdado|inherited)\)' | head -20
}
# ── AS CONFERÊNCIAS BARATAS, TODAS DE UMA VEZ (KG-47, com a KG-vps-499) ─────────────────────────────────────────
# Medido em 2026-12-16 e 2026-12-23: o carimbo velho do ciclo, o grafo fora do contrato, o hex de repositório privado e o
# resíduo de outra branch só apareciam no fim do lint, de 8 a 10 min depois, e um por rodada. Aqui os MESMOS juízes
# rodam antes da espera pela carga, e as faltas saem juntas, cada uma com a cura. Nenhum juiz do fim sai: este passo só
# antecipa. Juiz ausente, ou que não julgou, sai NÃO MEDIDO e a rodada segue, porque quem decide é o do fim.
# Julgam o ÍNDICE numa worktree descartável, como o --check: na árvore viva, um arquivo não rastreado ou uma edição fora
# do commit recusariam uma rodada que o fim aprova. Com um merge em curso, a cópia nasce também do MERGE_HEAD: sem ele, o
# juiz do ciclo mede da base velha e cobra deste PR o código que veio da main.
# LIMITE: sem .kg.yaml no diff, o contrato só se julga no fim, mesmo que o PR mexa na base do gate ou no vendor dele.
_cheap_checks() {
  local base files tree wt dir out rc f b c mh=() bad=() gap=() note=() t0="${SECONDS}"
  dir="$(mktemp -d)"; _DIRS+=("${dir}"); wt="${dir}/wt"
  c="$(git rev-parse -q --verify MERGE_HEAD)" && mh=(-p "${c}")
  if ! { base="$(onion_r56_merge_base HEAD)" && files="$(git -c core.quotePath=false diff --cached --no-renames --name-only "${base}")" \
         && tree="$(git write-tree)" && c="$(git commit-tree "${tree}" -p HEAD "${mh[@]}" -m "pr-finalize: conferências baratas")" \
         && git worktree add -q --detach "${wt}" "${c}"; } >/dev/null 2>&1; then
    echo "PR-FINALIZE: conferências baratas: NÃO MEDIDO (não montei a cópia do índice) — o fim da rodada julga" >&2; return 0
  fi
  _WTS+=("${wt}")
  # (1) o carimbo do ciclo
  if [ ! -f "${wt}/.claude/validation/engineer-cycle.sh" ]; then gap+=("carimbo do ciclo: juiz ausente")
  else
    rc=0; out="$(cd "${wt}" && _ci bash .claude/validation/engineer-cycle.sh lint-pr --repo . 2>/dev/null)" || rc=$?
    f="$(awk -F'\t' '$1 == "HARD" { print $3 }' <<< "${out}")"
    if [ -n "${f}" ]; then bad+=("carimbo do ciclo: ${f//$'\n'/ · } — cura: refaça o pre-pr do card e commite o carimbo")
    elif [ "${rc}" -gt 1 ]; then gap+=("carimbo do ciclo: o juiz não julgou (rc ${rc})"); fi
  fi
  # (2) o contrato, pelo MESMO gate do fim (uns 30 s, e só com grafo no diff). O --touched do kg_gate.py leva 3 a 6 s,
  #     mas só cobra três códigos: medido em 2027-01-01, deixou passar status inválido, label longo e aresta solta.
  if grep -qE '\.kg\.yaml$' <<< "${files}"; then
    if [ ! -f "${wt}/ops/kg-gate-ci.sh" ]; then gap+=("contrato dos grafos: juiz ausente")
    else
      rc=0; out="$(cd "${wt}" && bash ops/kg-gate-ci.sh 2>&1)" || rc=$?
      if [ "${rc}" = 1 ]; then f="$(_kg_gate_digest /dev/stdin <<< "${out}" | head -5)"; bad+=("contrato dos grafos: ${f//$'\n'/ · } — cura: conserte o nó e rode bash ops/kg-gate-ci.sh")
      elif [ "${rc}" != 0 ]; then gap+=("contrato dos grafos: o juiz não julgou (rc ${rc})"); fi
    fi
  fi
  # (3) a citação de repositório privado e o hex dele: barra o que o juiz diz HARD; o SOFT (NAO-CONFERIVEL) é aviso
  if [ ! -f "${wt}/.claude/validation/private-repo-cite-check.sh" ]; then gap+=("repositório privado: juiz ausente")
  else
    rc=0; out="$(cd "${wt}" && LC_ALL=C bash .claude/validation/private-repo-cite-check.sh . --tsv 2>/dev/null)" || rc=$?
    f="$(awk -F'\t' '$1 == "HARD" && n++ < 5 { print $3 ": [" $2 "] " $4 }' <<< "${out}")"
    if [ -n "${f}" ]; then bad+=("repositório privado: ${f//$'\n'/ · }")
    elif [ "${rc}" != 0 ]; then gap+=("repositório privado: o juiz não julgou (rc ${rc})"); fi
    c="$(awk -F'\t' '$1 == "SOFT" && $2 == "NAO-CONFERIVEL" { n++ } END { print n + 0 }' <<< "${out}")"
    [ "${c}" = 0 ] || note+=("${c} citação(ões) de repositório que terceiro não confere (aviso, não barra): bash .claude/validation/private-repo-cite-check.sh . --tsv")
  fi
  # a cópia já serviu: sai daqui, e não fica no disco durante a espera pela carga (o trap cobre a morte no meio)
  git worktree remove --force "${wt}" >/dev/null 2>&1 || true
  # (4) o resíduo de OUTRA branch que NASCE neste diff: conta como código e muda o hash revisado. Passam o do PR de baixo da
  #     pilha, em qualquer versão que a branch dele já teve no remoto (ela recarimba depois que a filha nasce), e o da mãe
  #     trazido pelo gêmeo de hotfix (SAC-1052). O que já está na base e foi editado aqui só se avisa: há PR que faz isso de propósito.
  while IFS= read -r f; do
    case "${f}" in docs/evolution/review/*.md) ;; *) continue ;; esac
    [ "${f}" != "${RES}" ] || continue
    if git cat-file -e "${base}:${f}" 2>/dev/null; then note+=("o resíduo ${f}, que já está na base, muda neste PR"); continue; fi
    b="$(git show ":${f}" 2>/dev/null | sed -n 's/^branch:[[:space:]]*//p' | head -1 | tr -d '"')"
    [ -n "${b}" ] && [ "${b}" = "$(onion_r56_twin_parent "${BR}" 2>/dev/null)" ] && continue
    _had_blob "refs/remotes/origin/${b}" "${f}" && continue
    # a versão que só a branch local teve se cura empurrando: trocar pela do remoto, ou apagar, desfaria na main o registro dela
    if _had_blob "refs/heads/${b}" "${f}"; then c="empurre a branch ${b} (esta versão ainda não está no remoto) e rode de novo"
    elif [ -n "${b}" ] && git cat-file -e "refs/remotes/origin/${b}:${f}" 2>/dev/null; then c="git checkout origin/${b} -- '${f}'"
    elif [ -n "${b}" ] && git show-ref -q --verify "refs/heads/${b}"; then c="confira o arquivo contra a branch ${b}, que só existe aqui, e empurre-a"
    else c="git rm --cached -- '${f}' (a branch dele não existe nem aqui nem no remoto)"; fi
    bad+=("resíduo de outra branch no diff: ${f} — cura: ${c}")
  done <<< "${files}"
  [ "${#note[@]}" = 0 ] || printf 'PR-FINALIZE: conferências baratas: aviso: %s\n' "${note[@]}" >&2
  [ "${#gap[@]}" = 0 ] || printf 'PR-FINALIZE: conferências baratas: NÃO MEDIDO: %s — o fim da rodada julga\n' "${gap[@]}" >&2
  if [ "${#bad[@]}" -gt 0 ]; then
    printf 'PR-FINALIZE: FALTA: %s\n' "${bad[@]}" >&2
    die "${#bad[@]} falta(s) achada(s) antes do passo caro, em $((SECONDS - t0)) s — corrija todas e rode de novo (o pré-voo e o lint do commit ainda não rodaram)"
  fi
  if [ "${#gap[@]}" -gt 0 ]; then echo "PR-FINALIZE: conferências baratas: sem falta no que mediu, ${#gap[@]} não medida(s) ($((SECONDS - t0)) s)"
  else echo "PR-FINALIZE: conferências baratas sem falta ($((SECONDS - t0)) s)"; fi
}

_had_blob() {  # <ref> <arquivo> → rc 0 se alguma versão do arquivo na história da ref é a que está no índice
  local want c; want="$(git rev-parse -q --verify ":$2")" || return 1
  while IFS= read -r c; do
    [ -n "${c}" ] && [ "$(git rev-parse -q --verify "${c}:$2")" = "${want}" ] && return 0
  done <<< "$(git log --format=%H "$1" -- "$2" 2>/dev/null)"
  return 1
}

# 0a. O ESQUEMA DO RESÍDUO, antes de qualquer passo caro (SAC-142, decisão do maestro de 2026-10-15). Medido de
#     10-05 a 10-15: 12 resíduos nasceram fora do esquema, todos achados só no FIM desta rodada; desde o pré-voo
#     sempre (SAC-141) cada um passou a custar o pré-voo inteiro (3 min 51 s no caso de 2026-10-15). Sem resíduo:
#     o esqueleto sai do PRÓPRIO validador (`--skeleton`, as mesmas constantes que julgam o PR) e a rodada para
#     para ele ser preenchido. Com resíduo: `--schema` confere o frontmatter em milissegundos.
if [ -f .claude/validation/review-artifact-check.sh ] && [ ! -f "${RES}" ] && _ovo_exempt; then
  echo "PR-FINALIZE: isenção declarada pela guarda do resíduo: PR-edita-o-proprio-revisor(ovo-galinha) — sem resíduo e sem esquema a conferir" >&2
elif [ -f .claude/validation/review-artifact-check.sh ] && _twin_ok; then
  echo "PR-FINALIZE: gêmeo sem resíduo próprio: vale o resíduo da mãe, cujo código é o deste PR (O1, SAC-1052) — sem esquema a conferir" >&2
elif [ -f .claude/validation/review-artifact-check.sh ]; then
  if [ ! -f "${RES}" ]; then
    [ "${CHECK}" = 1 ] && die "resíduo ausente: ${RES} — gere com 'bash .claude/validation/review-artifact-check.sh --skeleton > ${RES}' e preencha (o --check não escreve)"
    mkdir -p "$(dirname "${RES}")" && bash .claude/validation/review-artifact-check.sh --skeleton "${BR}" > "${RES}" \
      || die "não consegui gerar o esqueleto do resíduo em ${RES}"
    die "resíduo ausente: o esqueleto foi gerado em ${RES} pelo validador. Preencha a passada adversarial (REGRA 56) e rode de novo."
  fi
  _sch="$(bash .claude/validation/review-artifact-check.sh --schema "${RES}" 2>&1)" \
    || { printf '%s\n' "${_sch}" >&2; die "o resíduo está fora do esquema — corrija e rode de novo (nada rodou ainda: nem pré-voo, nem lint)"; }
  # a base do selo, AQUI: antes da espera pela vez (que passa dos 15 min em que o fetch vale) e na árvore de origem (o
  # FETCH_HEAD é por worktree, e a descartável do --check não tem o seu). A main andar depois não muda o ponto de saída do
  # ramo. LIMITE: no PR empilhado muda, se a mãe entrar durante a espera; é o mesmo que ela entrar logo depois da rodada. Quem
  # barra é o merge verificado, que mede o PR atrás da base; o rebase então muda o código, e o selo pede re-revisão.
  _base_check
fi
# 0b. as conferências baratas, antes da espera pela carga (KG-47)
_step "conferências baratas"
_cheap_checks
_step "espera pela carga"

# LEASE DE CARGA (ops/load-lease.sh, 2026-11-06): o pré-voo e o lint são o pesado desta rodada, e na VPS
# compartilhada eles só abrem com a régua da máquina (ops/load-lease.conf). A rodada ESPERA a carga cair, e não
# falha por ela; só o teto estourado (30 min, rc 4) recusa, dizendo o load, sem nada commitado. Ela pega
# também uma das N vagas de passo pesado (as mesmas da bancada direta e dos mutantes) e a segura até o fim. Admitida, exporta
# ONION_LOAD_LEASE_HELD: o pre-commit do commit de conteúdo, disparado daqui, não espera de novo nem disputa a
# vaga que esta rodada segura. Escape declarado: ONION_LOAD_LEASE=off.
if [ -r ops/load-lease.sh ]; then
  # shellcheck source=/dev/null
  . ops/load-lease.sh
  export ONION_LOAD_LEASE_WHO=pr-finalize
  _ll_rc=0
  # o teto da fila da carga é validado ANTES da 1ª espera (achado da passada adversarial): inválido morria só depois de 30 min
  _ll_rounds="${ONION_LOAD_QUEUE_ROUNDS:-3}"
  case "${_ll_rounds}" in ''|*[!0-9]*) die "ONION_LOAD_QUEUE_ROUNDS='${_ll_rounds}' não é inteiro ≥ 1" ;; esac
  [ "$((10#${_ll_rounds}))" -ge 1 ] && [ "$((10#${_ll_rounds}))" -le 20 ] || die "ONION_LOAD_QUEUE_ROUNDS='${_ll_rounds}' fora de 1..20"
  _ll_rounds="$((10#${_ll_rounds}))"
  # SEMPRE uma vaga desde 2026-11-10 (a batuta): só com ONION_SELFTEST_FULL=1 ela era pega, e três
  # fechamentos com pré-voo, mais agentes com bancada e mutantes, rodaram juntos (load 16–19). A cura
  # improvisada foi um `flock` à mão em volta do pr-finalize; agora é a mesma vaga da bancada e dos mutantes.
  load_lease_acquire || _ll_rc=$?
  # A CARGA VIRA FILA (SAC-625, plano aprovado pelo maestro em 2026-11-30): o teto do lease estourado era o fim da rodada
  # (exit 75, «rode de novo») e alguém tinha de voltar e rodar. Agora a rodada volta à fila sozinha até
  # ONION_LOAD_QUEUE_ROUNDS esperas (padrão 3; teto declarado = rodadas × ONION_LOAD_WAIT_MAX). Nada foi enviado entre
  # uma espera e outra. Só esgotadas as rodadas vale o exit 75 de antes. O verificado passa 1: quem refaz é a série.
  _ll_round=1
  while [ "${_ll_rc}" = 4 ] && [ "${_ll_round}" -lt "${_ll_rounds}" ]; do
    _ll_round=$((_ll_round + 1))
    echo "PR-FINALIZE: carga: o teto da espera estourou sem vaga — volto à fila (espera ${_ll_round}/${_ll_rounds}); nada foi enviado" >&2
    _ll_rc=0; load_lease_acquire || _ll_rc=$?
  done
  # rc 75 (EX_TEMPFAIL) = ADIADO PELA CARGA, contrato com quem chama (o pr-merge-verified, 2026-11-22): com o rc 1 de
  # sempre, o auto-rebase lia o teto do lease como "conflito de FONTE". O rc 2 (não mediu) segue rc 1: não é adiamento.
  if [ "${_ll_rc}" = 4 ]; then
    _ll_kept=""; [ "${REBASE}" = 1 ] && _ll_kept="; o rebase local já feito FICA na worktree, sem envio"
    [ "${_PRECOMMIT}" = 1 ] && _ll_kept="${_ll_kept}; o commit '${SUBJ}' do índice sujo também FICA (o gate do commit já rodou)"
    echo "PR-FINALIZE: carga: a máquina não liberou a rodada (load-lease rc=4, teto estourado) — ADIADO, nada enviado, sem pré-voo nem lint do commit${_ll_kept}; rode de novo (bash ops/load-lease.sh status)" >&2
    exit 75
  fi
  [ "${_ll_rc}" = 0 ] || die "carga: a máquina não liberou a rodada (load-lease rc=${_ll_rc}; 2 = não mediu) — nada rodou; veja bash ops/load-lease.sh status"
  [ -n "${ONION_LOAD_LEASE_HELD:-}" ] || export ONION_LOAD_LEASE_HELD=pr-finalize
fi
# 5. PRÉ-VOO (2026-10-07; SEMPRE desde 2026-10-15, SAC-141, D_PRE_VOO_SEMPRE_E_SOMBRA): roda as famílias que o
#    diff ALTEROU por dentro (+ a catraca estática `| grep -q`) num ambiente que IMITA o runner — o corpo vive em
#    ops/testing/preflight-run.sh, que o pre-push também chama. Até 2026-10-15 ele só rodava sob
#    ONION_FINALIZE_CHECKPOINT=1, e a sessão passou a variável em 21% dos fechamentos (89 de 431, medido): 9 de 29
#    reprovações do CI de 10-07 a 10-14 eram casos que ele pegaria. Cache pela árvore do índice: a re-rodada com o
#    mesmo conteúdo pula e diz. Não substitui o CI: corta as quebras baratas antes de pagar o run.
#    E PULA PELO CARIMBO (SAC-1183, 2026-12-15): quando desde uma árvore verde, com as mesmas famílias, só entrou
#    carimbo (resíduo, projeção, carimbo do ciclo; a régua onion_is_stamp), o próprio preflight-run.sh pula e diz. Sem
#    variável a lembrar; o ONION_FINALIZE_SKIP_PREFLIGHT=1 abaixo segue como o atalho explícito (e recusado sem carimbo).
#    A SOMBRA (ops/testing/preflight-shadow.sh) roda em paralelo e grava, fora do índice, quantas famílias o CI vai
#    rodar além das do pré-voo; nunca muda o rc. Escape declarado: ONION_FINALIZE_SKIP_PREFLIGHT=1, que só vale com o carimbo
#    verde do head (SAC-1073: preflight-run.sh --stamped; sem ele, rc 2).
#    FALHA RÁPIDO (SAC-648, 2026-12-02): o pré-voo é a etapa CARA (~20 min com fixtures) e rodava ANTES do contrato
#    KG-SSOT (~5 s) e do lint (segundos). Medido no #1815: a catraca trace-not-a-path do contrato só apareceu depois de
#    uma rodada inteira de bancada. Agora a ordem é barato → caro: commit local → contrato → lint → pré-voo → push. O
#    contrato e o lint julgam o COMMIT (por isso o commit local vem antes deles); o pré-voo que reprova deixa os commits
#    locais, como o lint sempre deixou, e nada é enviado. No --check a ordem é a mesma.
_preflight() {
  _step "5 pré-voo"
  # O ATALHO SÓ VALE COM CARIMBO VERDE (SAC-1073, 2026-12-10): até aqui a variável só avisava, e no #1873 (SAC-1002) ela
  # pulou o pré-voo em todo fechamento — o CI virou o 1º juiz completo e achou um defeito por vez (9 passadas do
  # refutador). Agora o atalho vale só quando, desde a última árvore verde do pré-voo, mudou SÓ carimbo (a régua do
  # `_only_generated` mais o carimbo do ciclo: onion_is_stamp). Fora disso: rc 2, a cura dita, e o marcador do pre-push
  # não sai (o exit acontece antes dele).
  if [ "${ONION_FINALIZE_SKIP_PREFLIGHT:-0}" = 1 ] && [ ! -f ops/testing/preflight-run.sh ]; then
    echo "PR-FINALIZE: pré-voo PULADO por ONION_FINALIZE_SKIP_PREFLIGHT=1 (sem ops/testing/preflight-run.sh aqui: não há pré-voo nem carimbo a conferir)"
  elif [ "${ONION_FINALIZE_SKIP_PREFLIGHT:-0}" = 1 ]; then
    _pf_st="$(bash ops/testing/preflight-run.sh --stamped --index 2>&1)"; _pf_strc=$?
    printf '%s\n' "${_pf_st}" | sed 's/^/PR-FINALIZE: /'
    if [ "${_pf_strc}" != 0 ]; then
      echo "PR-FINALIZE: atalho RECUSADO: ONION_FINALIZE_SKIP_PREFLIGHT=1 só vale quando, desde o último pré-voo verde, mudou só carimbo (projeção, resíduo, carimbo do ciclo) — nada enviado; rode de novo sem a variável (o pré-voo roda e grava o carimbo)" >&2
      exit 2
    fi
    echo "PR-FINALIZE: pré-voo PULADO por ONION_FINALIZE_SKIP_PREFLIGHT=1 com carimbo verde do head (o código é o do último pré-voo verde)"
  elif [ -f ops/testing/preflight-run.sh ]; then
    _pf_fams="$(bash ops/testing/preflight-run.sh --families-only)" || die "pré-voo: não descobri as famílias alteradas"
    _pf_shadow=""
    if [ "${CHECK}" != 1 ] && [ -f ops/testing/preflight-shadow.sh ]; then
      _pf_shadow="$(mktemp)"; bash ops/testing/preflight-shadow.sh record "${_pf_fams}" > "${_pf_shadow}" 2>&1 & _pf_spid=$!
    fi
    bash ops/testing/preflight-run.sh 2>&1 | sed 's/^/PR-FINALIZE: /'; _pf_rc="${PIPESTATUS[0]}"
    if [ -n "${_pf_shadow}" ]; then
      wait "${_pf_spid}" 2>/dev/null; sed 's/^/PR-FINALIZE: /' "${_pf_shadow}"; rm -f "${_pf_shadow}"
    fi
    [ "${_pf_rc}" = 0 ] || die "pré-voo reprovou no ambiente do runner (rc=${_pf_rc}) — nada enviado (os commits locais ficam; o arquivo e o índice do resíduo voltam a pendente, e o trap diz o commit que ficou com o carimbo); o CI quebraria igual"
  fi
}

_lint_in() {  # <worktree com o commit a julgar> <arquivo de HARD> → _rc e _hard; o env do CI, como o runner
  _lint="$(cd "$1" && _ci env LC_ALL=C ONION_LINT_HARD_FILE="$2" bash .claude/validation/lint-artifacts.sh 2>&1)"; _rc=$?
  _hard="$(grep -oE 'Violações HARD : [0-9]+' <<< "${_lint}" | grep -oE '[0-9]+$' | tail -1)"
  [ "${_rc}" = 0 ] && [ "${_hard}" = 0 ]
}

# ── --check: a rodada inteira numa worktree DESCARTÁVEL, montada do ÍNDICE (SAC-66, 2026-10-08) ──────
# O que se quer saber antes de escrever: o que o regen mudaria, se o resíduo carimba ou é recusado, e se o
# commit resultante passa no lint. Tudo isso roda na cópia; o repo vivo (árvore, índice, resíduo, refs)
# não é tocado. Ficam só objetos soltos no banco do git, que o gc recolhe — declarado.
[ "${CHECK}" = 1 ] && _step "--check (ensaio sem escrita)"
if [ "${CHECK}" = 1 ]; then
  _ck="$(mktemp -d)"; _DIRS+=("${_ck}")
  _t0="$(git write-tree)" || die "--check: não li o índice como árvore"
  _mh=(); _c0="$(git rev-parse -q --verify MERGE_HEAD)" && _mh=(-p "${_c0}")   # merge em curso: os dois pais (KG-47)
  _c0="$(git commit-tree "${_t0}" -p HEAD "${_mh[@]}" -m "pr-finalize --check")" || die "--check: não montei o índice como commit"
  git worktree add -q --detach "${_ck}/wt" "${_c0}" >/dev/null 2>&1 || die "--check: não montei a worktree descartável"
  _WTS+=("${_ck}/wt")
  _ckrc=0
  ( cd "${_ck}/wt" && ROOT="${_ck}/wt" && _regen && _restamp ) > "${_ck}/out" 2>&1 || _ckrc=$?
  echo "PR-FINALIZE --check: o que a rodada faria (nada foi escrito no repo)"
  _proj="$(git -C "${_ck}/wt" diff --cached --name-only -- ${GENERATED} | tr '\n' ' ')"
  echo "  projeções que o regen mudaria: ${_proj:-nenhuma}"
  if [ "${_ckrc}" != 0 ]; then
    echo "  resíduo: a rodada RECUSARIA —"; grep 'PR-FINALIZE:' "${_ck}/out" | tail -3 | sed 's/^/    /'
    exit 1
  fi
  if git -C "${_ck}/wt" diff --cached --quiet -- "${RES}"; then echo "  resíduo: já casa, nada a carimbar"
  else echo "  resíduo: carimbaria —"; git -C "${_ck}/wt" diff --cached -- "${RES}" | grep -E '^\+reviewed_' | sed 's/^+/    /'; fi
  git -C "${_ck}/wt" -c user.name=pr-finalize -c user.email=check@pr-finalize commit -q --no-verify -m "pr-finalize --check" >/dev/null 2>&1 || true
  if ! (cd "${_ck}/wt" && bash ops/kg-gate-ci.sh) > "${_ck}/kggate.txt" 2>&1; then
    echo "  o contrato KG-SSOT reprovaria o commit (o mesmo passo do CI):"
    _kg_gate_digest "${_ck}/kggate.txt" | sed 's/^/    /'
    exit 1
  fi
  if ! _lint_in "${_ck}/wt" "${_ck}/hard.txt"; then
    echo "  contrato KG-SSOT verde, mas o lint do commit resultante deu rc=${_rc}, HARD=${_hard:-?} — a rodada real recusaria:"
    [ -s "${_ck}/hard.txt" ] && sed 's/^/    /' "${_ck}/hard.txt"
    exit 1
  fi
  echo "  contrato KG-SSOT verde · lint do commit resultante: 0 HARD"
  _preflight
  echo "  pré-voo verde — a rodada real passaria"; exit 0
fi

# 1. conteúdo stageado + projeções + resíduo carimbado sobre esse mesmo índice → UM commit
_step "1 commit (projeções e resíduo)"
_snap_res
_regen
_restamp
# conteúdo já commitado antes do rebase: este commit é só de projeção, e não repete o assunto do PR
if [ "${_PRECOMMIT}" = 1 ]; then _commit "docs: projeções geradas regeneradas"; else _commit "${SUBJ}"; fi
# 2. projeção que lê produtores que o commit muda: regenera até ficar ESTÁVEL (no máximo 3 voltas).
#    Desde 2026-10-13 o testing-state.md não lê mais os contadores do resíduo (passo A de
#    D_MERGE_PROCESS_ONION_2026_10: eles saem só em testing-state.sh --live); segue na lista e é regenerado
#    aqui como qualquer projeção, só que não muda mais por PR. A volta continua valendo para as demais.
_step "2 projeções estáveis"
for _i in 1 2 3; do
  _regen
  _restamp
  git diff --cached --quiet && break
  _commit "docs(testing): projeções regeneradas e resíduo recarimbado"
  [ "${_i}" = 3 ] && die "projeções não estabilizaram em 3 voltas — há gerador lendo o próprio resultado"
done
# 3/4. o veredito sobre o COMMIT, não a árvore (bloqueador B2): worktree destacada do HEAD, env do CI
_step "3 contrato KG-SSOT"
git diff --cached --quiet || die "sobrou conteúdo stageado fora do commit — nada enviado"
_tmp="$(mktemp -d)"; _DIRS+=("${_tmp}")
git worktree add -q --detach "${_tmp}/wt" HEAD || die "não montei o HEAD para julgar"
_WTS+=("${_tmp}/wt")
# 3. o contrato KG-SSOT sobre o MESMO commit, pela MESMA invocação do CI (ops/kg-gate-ci.sh): a catraca
#    da dívida SHOULD por grafo é do kg_gate.py, não do lint, e o #1106 passou aqui e reprovou no CI por
#    ela (label de 538 caracteres, 2026-10-14). ~5 s. Sem PyYAML/jsonschema o gate sai rc 2 e o envio para.
if ! (cd "${_tmp}/wt" && bash ops/kg-gate-ci.sh) > "${_tmp}/kggate.txt" 2>&1; then
  echo "PR-FINALIZE: o contrato KG-SSOT reprovou o commit (o mesmo passo do CI):" >&2
  _kg_gate_digest "${_tmp}/kggate.txt" | sed 's/^/  /' >&2
  die "contrato KG-SSOT do COMMIT reprovou — nada enviado (os commits locais ficam; o arquivo e o índice do resíduo voltam a pendente, e o trap diz o commit que ficou com o carimbo)."
fi
# 4. o lint do commit, depois do contrato (o mais barato primeiro) e antes do pré-voo
_step "4 lint do commit"
if ! _lint_in "${_tmp}/wt" "${_tmp}/hard.txt"; then
  # as HARD, nomeadas (2026-10-07): antes o motor só dizia "rode o lint", e cada reprovação custava um lint inteiro
  if [ -s "${_tmp}/hard.txt" ]; then echo "PR-FINALIZE: as violações HARD do commit:" >&2; sed 's/^/  /' "${_tmp}/hard.txt" >&2; fi
  die "lint do COMMIT rc=${_rc}, HARD=${_hard:-?} — nada enviado (os commits locais ficam; o arquivo e o índice do resíduo voltam a pendente, e o trap diz o commit que ficou com o carimbo)."
fi
_preflight
_DONE=1   # daqui em diante o carimbo é legítimo: o commit que o carrega passou no contrato, no lint e no pré-voo
# marcador para o pre-push não relintar o MESMO commit (maior M6: ~11 min por fechamento com lint duplicado)
printf '%s\n' "$(git rev-parse HEAD)" > "$(git rev-parse --git-common-dir)/onion-prefinalize-ok"
echo "PR-FINALIZE: ${BR} pronto — 0 HARD, contrato KG-SSOT verde, resíduo casando, projeções estáveis."
# 6. push só por pedido explícito
if [ "${PUSH}" = 1 ]; then
  _step "6 push"
  # --force-with-lease: depois de --rebase o push é reescrita da PRÓPRIA branch; o lease recusa se o
  # remoto andou por outra mão. Nunca é a main: a branch foi recusada lá em cima.
  # --force-if-includes: depois do `git fetch` do --rebase o lease simples fica vazio e apagava commit de
  # outra mão no remoto (maior M1 do Elenxo, reproduzido e curado com este par).
  git push -q --force-with-lease --force-if-includes origin "${BR}" || die "push recusado (o pre-push julga o commit; veja a mensagem dele)"
  echo "PR-FINALIZE: enviado ${BR} @ $(git rev-parse --short HEAD)"
fi
