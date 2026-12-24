#!/usr/bin/env bash
# ===========================================================================
# onion-regen-lib.sh — o motor do auto-fix de PROJEÇÃO GERADA (sourçado pelo .githooks/pre-commit)
#
# ── POR QUE É LIB, e não um bloco dentro do hook ───────────────────────────────────────────
# A 1ª versão vivia no hook e a bancada a extraía por `sed -n '/^_onion_regen/,/^}/p'`. A guarda
# `selftest-lanes: (0) âncora morta` reprovou na hora: ela cobra que símbolo citado por âncora de
# `sed` EXISTA em `.claude/validation/*.sh`, e o meu existia só no hook. A guarda estava certa — e a
# cura dela é melhor engenharia que o contorno: a função vira LIB, o hook fica fino, e a bancada
# sourça o artefato REAL em vez de uma cópia recortada ([[bancada-espelha-o-runner]]).
#
# ── O QUE ELE CURA ────────────────────────────────────────────────────────────────────────
# "Projeção gerada defasada no commit" barrou esta casa 3x num dia pelo painel (REGRA 81) e QUATRO
# vezes em 2026-10-01 por projeções DIFERENTES: `lint-rules.md` (REGRA 39, editado à MÃO num PR cujo
# tema era "o número sai da medição, nunca da prosa"), `inventory.md` (REGRA 16), 
# `testing-inventory.md` (REGRA 80) e as projeções de KG (REGRAS 62/84, regeneradas ANTES de
# estagiar e por isso nascidas obsoletas).
# O maestro nomeou o ponto: lição que se repete é problema de MECANISMO, não de atenção. A cura de
# disciplina ("lembrar de regenerar") é cura nula nesta casa.
# ===========================================================================

# ⚠️ ESTA LIB NÃO DECLARA `set -euo pipefail`, e é decisão, não esquecimento: ela é SOURÇADA pelo
# hook, e `set` num arquivo sourçado VAZA para o shell do chamador — endureceria o hook no meio da
# execução, que é mudança de comportamento por efeito colateral. Em vez disso, cada função é robusta
# INDEPENDENTE das opções do chamador: nenhum pipe com fechador precoce, nenhum rc descartado.
# (A guarda de shell acusou a ausência de `pipefail`; a cura certa era esta, não o cargo-cult.)

# onion_regen <target-relativo> <numero-da-regra> <gerador...>   (o gerador imprime em STDOUT)
onion_regen() {
  local _target="$1" _rule="$2"; shift 2
  local _tmp; _tmp="$(mktemp)"
  # temp+mv: redirecionar DIRETO no alvo o TRUNCA antes de o gerador falhar, e aí a projeção SOME em
  # vez de ficar defasada — e o que some é pior ([[generated-projection-needs-ratchet]]).
  # E o rc do gerador é LIDO: `[ -s ]` sozinho não basta ([[exit-code-nao-e-a-verificacao]]) — as
  # DUAS metades são load-bearing, e a bancada mata um mutante de cada.
  if "$@" > "${_tmp}" 2>/dev/null && [ -s "${_tmp}" ]; then
    if ! cmp -s "${_tmp}" "${REPO_ROOT}/${_target}"; then
      mv "${_tmp}" "${REPO_ROOT}/${_target}"
      echo "🔁 ${_target} regenerado (REGRA ${_rule}; auto-fix com rastro, a regra segue HARD no CI)"
      git add "${REPO_ROOT}/${_target}" || echo "⚠️  git add de ${_target} FALHOU — stagee à mão."
    else rm -f "${_tmp}"; fi
  else
    rm -f "${_tmp}"
    echo "⚠️  ${_target} NÃO regenerado (gerador falhou ou saiu vazio) — a REGRA ${_rule} vai acusar no CI."
  fi
}

# onion_staged <pathspec...> → imprime o 1º caminho staged que casa (vazio = nada tocado)
#
# ⚠️ SEM PIPE, e os dois motivos são defeitos medidos nesta casa. A 1ª versão era
# `git diff … 2>/dev/null | head -1`, e ela trazia DUAS classes de uma vez:
#   · `| head -1` é FECHADOR PRECOCE — sob o `pipefail` do chamador, o `git` leva EPIPE e a função
#     devolve não-zero com o caminho PRESENTE, invertendo o veredito ([[pipefail-epipe-early-closer-class]]);
#   · `2>/dev/null` faz git-que-FALHOU e nada-staged devolverem o MESMO vazio — erro engolido virando
#     dado ([[exit-code-nao-e-a-verificacao]]).
# A forma abaixo captura, LÊ o rc e corta a 1ª linha por expansão de parâmetro. Zero pipe.
onion_staged() {
  local _out
  if ! _out="$(git diff --cached --name-only --diff-filter=ACMR -- "$@")"; then
    echo "⚠️  onion_staged: git diff FALHOU — trato como NADA TOCADO, e isso pode mascarar" >&2
    return 1
  fi
  printf '%s' "${_out%%$'\n'*}"
}

# ── A IDENTIDADE DO CÓDIGO REVISADO (2026-10-06) ────────────────────────────────────────────────────
# FONTE ÚNICA, usada pelo ops/pr-finalize.sh E pelo pre-commit. Antes ela vivia só no motor, e o
# pre-commit recarimbava o resíduo da REGRA 56 (PR aberto carrega RESÍDUO da passada adversarial)
# SEM conferi-la: código mudado depois da revisão saía com carimbo de revisado — o B1 que o motor
# curou seguia vivo no hook (provado em sandbox pela avaliação do pr-finalize).
# shellcheck disable=SC2034
ONION_GENERATED="docs/onion/inventory.md docs/onion/graph.md docs/onion/testing-state.md docs/onion/testing-inventory.md docs/onion/kg-read-index.tsv docs/onion/federation-console.html docs/backlog.md .claude/validation/lint-rules.md docs/onion/federation-map.md .claude-plugin/marketplace.json"
# Diretórios INTEIROS gerados (SAC-67, 2026-10-08): plugins/<vertical>/ é montado pelo assemble-plugin.sh
# a partir das fontes em .claude/ (REGRA 19). Medido: dois PRs paralelos que tocam fontes DIFERENTES
# conflitam SÓ aqui (provenance.json e README.md de cada plugin, 4 arquivos, 0 de fonte), e a lista
# exata acima não os conhecia — o --rebase do pr-finalize recusava como "conflito REAL" e o rebase
# virava trabalho à mão (3 vezes na leva de 2026-10-07/08). O mapa da federação (REGRA 38) entrou na
# lista pelo mesmo motivo: o motor não o regenerava e o lint do commit o cobrava depois.
# ⚠️ ESVAZIADO NA F4 DAS PORTAS (2026-10-10, SAC-93): o `plugins/` saiu do core — o bundle é montado na
# publicação, nunca versionado aqui —, e o conflito que motivou esta variável deixou de poder existir. Ela
# fica (vazia) porque o mecanismo é genérico: diretório gerado novo entra aqui. O catálogo da raiz
# (`.claude-plugin/marketplace.json`, REGRA 76 (marketplace.json da raiz aponta o repo PÚBLICO e é projeção dos manifestos)) virou projeção dos manifestos e entrou na lista exata acima.
ONION_GENERATED_DIRS=""
# o diretório do carimbo do ciclo (engineer-cycle.sh, STAMP_DIR): fora do hash de código (SAC-782)
ONION_CYCLE_STAMP_DIR="docs/evolution/cycle"
# O agent card (docs/onion/agent-card.json) o regen já fechava e a lista não conhecia (SAC-626, 2026-11-30): sem
# ele na lista, o escritor pós-merge o deixaria de fora e o PR seguiria carregando-o. Linha PRÓPRIA e LONGE da
# lista exata de propósito: aquela o merge-accel edita no PR-1 dele, e hunks vizinhos conflitam a cada rebase.
ONION_GENERATED="${ONION_GENERATED} docs/onion/agent-card.json"
# O mapa vivo do ciclo (SAC-821, REGRA 126): projeção dos carimbos do ciclo, que quase todo PR de maquinaria toca.
# Linha PRÓPRIA pelo mesmo motivo da de cima: a lista exata conflita entre PRs.
ONION_GENERATED="${ONION_GENERATED} docs/onion/cycle-map.html"
# PROJEÇÃO PARCIAL: o arquivo tem um bloco gerado (entre marcadores) E linhas escritas à mão. O glossário da glosa
# é o caso: as linhas `term` saem dos x_term dos grafos, e as outras são da mão. O escritor pós-merge regenera o
# bloco; o PR pode tocar o arquivo (as linhas à mão são fonte), então ele NÃO entra na lista exata, que a guarda
# «projeção gerada não viaja no PR» trata como intocável. As lentes da REGRA 31 ficam em onion_is_lens.
# shellcheck disable=SC2034
# O índice da KB entrou em 2026-12-01 (SAC-625 + SAC-626): as entradas são da mão e as CONTAGENS saem do disco
# (kb-index-check.sh --write-counts); o PR regrava as contagens dele e o escritor as do merge combinado.
ONION_GENERATED_PARTIAL=".claude/validation/house-codes.tsv docs/knowledge-base/index.md"

# onion_is_generated <caminho> → rc 0 = projeção gerada (lista exata ou dentro de um diretório gerado)
onion_is_generated() {
  local p="$1" d
  case " ${ONION_GENERATED} " in *" ${p} "*) return 0 ;; esac
  for d in ${ONION_GENERATED_DIRS}; do case "${p}" in "${d}"*) return 0 ;; esac; done
  return 1
}

# onion_is_stamp <caminho> <resíduo-da-branch> → rc 0 = CARIMBO, não código (SAC-1073, 2026-12-10): projeção gerada, o
# resíduo desta branch ou o carimbo versionado do ciclo (docs/evolution/cycle/*.json). É a mesma régua do «commit só de
# projeção e resíduo» do pr-finalize (_only_generated) somada ao carimbo do ciclo que o tolerated() do engineer-cycle
# já tolera. Quem a usa: o `preflight-run.sh --stamped`, que decide se o atalho do pré-voo vale.
onion_is_stamp() {
  local p="$1" r="${2:-}"
  [ -n "${r}" ] && [ "${p}" = "${r}" ] && return 0
  case "${p}" in docs/evolution/cycle/*.json) case "${p#docs/evolution/cycle/}" in */*) ;; *) return 0 ;; esac ;; esac
  onion_is_generated "${p}"
}

# ── A BASE DO HASH DE CÓDIGO É A BRANCH-ALVO DO PR (SAC-1052, 2026-12-09) ─────────────────────────────────────────────
# Antes era `merge-base origin/main` fixo. No adotante em GitFlow a base é outra: a feature e o gêmeo do hotfix miram a
# integração (develop), e o hotfix e a release miram a produção (master). Contra origin/main, que ali nem existe, o hash
# não se media. A base agora sai do tipo da branch, sem forge: hotfix/* e release/* →
# resolve-production-branch.sh; o gêmeo do hotfix e o resto → o integration_branch: do carimbo. ONION_R56_BASE força a branch. No core os dois
# resolvem main: nada muda. Sem os resolvedores ao lado da lib (sandbox de bancada), vale main, como antes.
_ONION_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"
# onion_r56_current_branch → o nome da branch julgada: GITHUB_HEAD_REF (CI destacado) ou a do HEAD
onion_r56_current_branch() {
  [ -n "${GITHUB_HEAD_REF:-}" ] && { printf '%s\n' "${GITHUB_HEAD_REF}"; return 0; }
  git rev-parse --abbrev-ref HEAD 2>/dev/null
}
# onion_r56_base_branch [branch] → o nome da branch-alvo (sem origin/)
onion_r56_base_branch() {
  local br="${1:-$(onion_r56_current_branch)}" root res="" r
  [ -n "${ONION_R56_BASE:-}" ] && { printf '%s\n' "${ONION_R56_BASE}"; return 0; }
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || root=.
  # SEM o carimbo .claude/.onion-version (o core, que não o tem) a base segue main, como sempre: uma develop local ou um
  # gitflow.branch.develop na máquina não muda o hash do core (achado da passada isolada: o resolvedor lê os dois, e
  # eles não viajam no clone).
  [ -f "${root}/.claude/.onion-version" ] || { printf 'main\n'; return 0; }
  # o GÊMEO vem antes do prefixo: `hotfix/<n>-develop` mira a integração, não a produção (a convenção dele, abaixo).
  # A INTEGRAÇÃO é SÓ a declarada no carimbo (integration_branch:), sem ref local nem config da máquina: a mesma base
  # local e no CI (achado da 2ª passada isolada). Sem o campo, main, como antes.
  if onion_r56_twin_parent "${br}" >/dev/null || case "${br}" in hotfix/*|release/*) false ;; *) true ;; esac; then
    res="$(awk '/^integration_branch:/{gsub(/\r/,"",$2); print $2; exit}' "${root}/.claude/.onion-version" 2>/dev/null)"
  else
    r="${_ONION_LIB_DIR}/resolve-production-branch.sh"
    [ -r "${r}" ] && res="$(bash "${r}" "${root}" 2>/dev/null)"
  fi
  printf '%s\n' "${res:-main}"
}
# onion_r56_merge_base <commit> [branch] → o merge-base do commit com origin/<alvo>, senão <alvo> local, senão origin/main
# e main (o comportamento antigo, para a cópia sem a ref do alvo)
onion_r56_merge_base() {
  local c="$1" b r
  b="$(onion_r56_base_branch "${2:-}")"
  local own; own="${2:-$(onion_r56_current_branch)}"
  # a base RESOLVIDA nunca é a própria branch (achado da passada isolada: com origin/HEAD nela, o diff saía vazio e casava
  # qualquer mãe); o fallback origin/main e main segue como antes, inclusive na própria main (regressão achada no pre-pr,
  # e a 6ª passada mediu que filtrar pelo TEXTO pulava o fallback no core, onde a base resolvida também é main)
  if [ "${b}" != "${own}" ]; then
    for r in "origin/${b}" "${b}"; do
      git rev-parse -q --verify "${r}^{commit}" >/dev/null 2>&1 || continue
      _onion_r56_mb_merging "${r}" "${c}" && return 0
    done
  fi
  for r in origin/main main; do
    git rev-parse -q --verify "${r}^{commit}" >/dev/null 2>&1 || continue
    _onion_r56_mb_merging "${r}" "${c}" && return 0
  done
  return 1
}
# _onion_r56_mb_merging <ref> <commit> → o merge-base de <ref> com <commit>. SAC-1520: durante um MERGE (MERGE_HEAD existe)
# e quando <commit> é a palavra HEAD (o código de AGORA; o head que o refutador leu vem como sha e fica na base antiga), a base sobe para o merge-base de <ref> com o MERGE_HEAD, SE ele é
# descendente da base antiga: o que a main trouxe fica na base e não conta como código do PR. Sem MERGE_HEAD, ou sem
# poder medir, é o merge-base de sempre (falha fechada: a base antiga recusa o que não prova). No commit de merge já feito
# o merge-base de <ref> com o commit já inclui a main, sem tratamento.
_onion_r56_mb_merging() {
  local r="$1" c="$2" old mh up
  old="$(git merge-base "${r}" "${c}" 2>/dev/null)" || return 1
  if mh="$(git rev-parse -q --verify MERGE_HEAD 2>/dev/null)" \
     && [ "${c}" = HEAD ] \
     && up="$(git merge-base "${r}" "${mh}" 2>/dev/null)" && [ -n "${up}" ] && [ "${up}" != "${old}" ] \
     && git merge-base --is-ancestor "${old}" "${up}" 2>/dev/null; then old="${up}"; fi
  printf '%s\n' "${old}"
}

# ── O GÊMEO DO HOTFIX ACHA O RESÍDUO DA MÃE PELA IDENTIDADE DO CÓDIGO (SAC-1052, decisão O1 do maestro, 2026-12-09) ──
# Medido no hub: o gêmeo (a cópia da correção para a integração) não achava o resíduo da passada adversarial da mãe, e a
# REGRA 56 cobrava resíduo novo de código já revisado. A busca é por convenção FECHADA de nome; a PROVA é o código: o
# reviewed_code_sha256 da mãe (só as linhas +/−, que não dependem da base) tem de bater com o hash do gêmeo contra a
# base DELE. Cherry-pick limpo bate; conflito resolvido com outro código não bate, e o resíduo próprio segue exigido.
# TETO DECLARADO: o nome segue chave de BUSCA (a O2, `twin_of:`, foi a alternativa recusada); o que aceita é o hash.
# onion_r56_twin_parent <branch> → a branch-mãe; rc 1 = fora da convenção, e aí não se procura nada. A convenção é FECHADA
# no hotfix (achado da passada isolada: `?*-develop` pegava qualquer branch): `hotfix-twin/<n>` → `hotfix/<n>`;
# `hotfix/<n>-develop` → `hotfix/<n>` (a forma medida no hub)
onion_r56_twin_parent() {
  local b="$1" m
  case "${b}" in
    hotfix-twin/?*) m="hotfix/${b#hotfix-twin/}" ;;
    hotfix/?*-develop) m="${b%-develop}" ;;
    *) return 1 ;;
  esac
  case "${m}" in */|''|hotfix/) return 1 ;; esac
  # só [A-Za-z0-9._/-]: o nome entra em filtro jq e em caminho (3ª passada isolada: aspas no nome desfaziam o filtro da mãe)
  [[ "${m}" =~ ^[A-Za-z0-9._/-]+$ ]] || return 1
  printf '%s\n' "${m}"
}
# onion_r56_twin_mother <branch> → «<ref da mãe>» (origin/<mãe> ou <mãe>, o que existir); rc 1 = não há. O resíduo vem SÓ
# dela: o índice do gêmeo NÃO é fonte (achado bloqueante da passada isolada: o PR trazia o próprio «resíduo da mãe», de
# uma mãe que nem existia). A mãe mergeada e apagada não se acha aqui: o gêmeo traz resíduo próprio (teto declarado).
onion_r56_twin_mother() {
  local m r
  m="$(onion_r56_twin_parent "$1")" || return 1
  for r in "origin/${m}" "${m}"; do
    git rev-parse -q --verify "${r}^{commit}" >/dev/null 2>&1 && { printf '%s\n' "${r}"; return 0; }
  done
  return 1
}
# _onion_fm_field <frontmatter> <campo> → o valor, lido como a guarda lê (sem aspas nem espaço nas pontas)
_onion_fm_field() {
  sed -n "s/^$2:[[:space:]]*//p" <<< "$1" | head -1 | tr -d '"' | sed 's/[[:space:]]*$//'
}
# _onion_ctx_id <resíduo> <base> [commit] → a identidade COM CONTEXTO: os arquivos tocados e o diff -U3 sem os números do
# `@@` e sem a linha `index`. Pega o que o hash +/− não vê (achado maior da passada isolada): a mesma linha movida para antes
# da checagem. Fica fora o mesmo que o hash de código exclui (o resíduo, as projeções geradas, o índice da KB e o carimbo do
# ciclo): a projeção se julga pelas regras dela (REGRAS 62/84), não pela identidade (teto declarado).
_onion_ctx_id() {
  local res="$1" base="$2" to="${3:-}" g
  local -a ex=(":(exclude)${res}" ":(exclude)docs/knowledge-base/index.md" ":(exclude)${ONION_CYCLE_STAMP_DIR}")
  for g in ${ONION_GENERATED}; do ex+=(":(exclude)${g}"); done
  for g in ${ONION_GENERATED_DIRS}; do ex+=(":(exclude)${g%/}"); done
  local -a t=(--cached "${base}"); [ -n "${to}" ] && t=("${base}" "${to}")
  {
    git -c core.quotepath=off diff --no-renames --name-only "${t[@]}" -- . "${ex[@]}" | LC_ALL=C sort
    git -c core.abbrev=40 -c diff.noprefix=false diff --no-ext-diff --no-color --binary -U3 "${t[@]}" -- . "${ex[@]}" \
      | LC_ALL=C sed -e '/^index /d' -e 's/^@@ [^@]* @@/@@/'
  } | sha256sum | cut -c1-64
}
# onion_r56_twin_check <branch> → rc 0 = aceita (stdout: «<ref>:<caminho> <hash>») · rc 1 = recusa, com o porquê no
# stdout · rc 3 = fora da convenção ou sem a ref da mãe (a guarda segue cobrando o resíduo próprio, como antes).
# A PROVA, toda ela medida aqui e nenhuma lida do PR: (1) o resíduo está na ref da MÃE e, se o gêmeo também traz o
# arquivo, é o MESMO blob; (2) ele está carimbado (diff e código, 64 hex) e o verdict passa; (3) o reviewed_code_sha256
# dele é o código do head da mãe (a revisão cobre a mãe de agora); (4) o código do gêmeo tem o mesmo hash +/−, não vazio;
# (5) e a mesma identidade com contexto e os mesmos arquivos (_onion_ctx_id). TETO: contexto diferente na integração
# (a vizinhança mudou) recusa um cherry-pick legítimo, e o gêmeo traz resíduo próprio, como antes da O1.
onion_r56_twin_check() {
  local mref m rel loc body fm rcode rdiff verd code mcode mbase tbase ib mb empty
  mref="$(onion_r56_twin_mother "$1")" || return 3
  m="$(onion_r56_twin_parent "$1")"
  rel="docs/evolution/review/$(printf '%s' "${m}" | tr '/' '-').md"; loc="${mref}:${rel}"
  body="$(git show "${loc}" 2>/dev/null)" || return 3
  ib="$(git rev-parse -q --verify ":${rel}" 2>/dev/null || true)"; mb="$(git rev-parse -q --verify "${loc}" 2>/dev/null)"
  [ -z "${ib}" ] || [ "${ib}" = "${mb}" ] \
    || { echo "o gêmeo traz ${rel} diferente do da mãe (${mref}): o resíduo da mãe vale só como está na branch dela"; return 1; }
  fm="$(awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1' <<< "${body}")"
  rcode="$(_onion_fm_field "${fm}" reviewed_code_sha256)"
  rdiff="$(_onion_fm_field "${fm}" reviewed_diff_sha256)"
  verd="$(_onion_fm_field "${fm}" verdict | tr 'a-z-' 'A-Z_')"
  LC_ALL=C grep -qE '^[0-9a-f]{64}$' <<< "${rdiff}" \
    || { echo "o resíduo da mãe (${loc}) não está carimbado (reviewed_diff_sha256: '${rdiff}')"; return 1; }
  LC_ALL=C grep -qE '^[0-9a-f]{64}$' <<< "${rcode}" \
    || { echo "o resíduo da mãe (${loc}) não tem reviewed_code_sha256 carimbado: sem ele não há identidade de código a comparar"; return 1; }
  case " APPROVED FIXED REJECTED_AND_FIXED NO_FINDINGS " in *" ${verd} "*) ;;
    *) echo "o verdict do resíduo da mãe (${loc}) é '${verd}', e só APPROVED, FIXED, REJECTED_AND_FIXED ou NO_FINDINGS passam para o gêmeo"; return 1 ;;
  esac
  mcode="$(onion_codehash_at "${rel}" "${mref}" "${m}" 2>/dev/null)" && [ "${mcode}" = "${rcode}" ] \
    || { echo "o reviewed_code_sha256 da mãe (${rcode:0:12}) não é o código do head dela (${mcode:0:12}, ${mref}): a mãe mudou depois de revisada"; return 1; }
  code="$(onion_codehash "${rel}" 2>/dev/null)" && [ -n "${code}" ] \
    || { echo "o hash de código do gêmeo não se mede (base $(onion_r56_base_branch))"; return 1; }
  empty="$(printf '' | sha256sum | cut -c1-64)"
  [ "${code}" != "${empty}" ] || { echo "o gêmeo não tem código no diff (hash vazio): nada a herdar da mãe"; return 1; }
  [ "${code}" = "${rcode}" ] \
    || { echo "o código do gêmeo (${code:0:12}, base $(onion_r56_base_branch)) não é o revisado na mãe (${rcode:0:12}, ${loc})"; return 1; }
  mbase="$(onion_r56_merge_base "${mref}" "${m}")" && tbase="$(onion_r56_merge_base HEAD)" \
    || { echo "não medi a base da mãe ou a do gêmeo"; return 1; }
  [ "$(_onion_ctx_id "${rel}" "${mbase}" "${mref}")" = "$(_onion_ctx_id "${rel}" "${tbase}")" ] \
    || { echo "as linhas +/− batem, mas o contexto ou a lista de arquivos do gêmeo não é a da mãe (${loc}): linha em outro lugar, ou arquivo a mais"; return 1; }
  printf '%s %s\n' "${loc}" "${code}"
}

# onion_codehash <resíduo> → hash do CÓDIGO do diff STAGEADO contra a base, sem o resíduo e sem as projeções geradas.
# SÓ AS LINHAS +/− POR ARQUIVO (SAC-625, 2026-11-30): a 1ª forma era `git patch-id --stable`, que inclui as linhas de
# CONTEXTO do hunk — e o selo do #1795 quebrou 2 vezes com o código idêntico, só porque a main mudou linha VIZINHA
# no rebase (medido: o +/− antes e depois deu o mesmo sha, o patch-id não). Agora entram o cabeçalho do arquivo
# (`diff --git`, modo, renomeação), as linhas +/− na ordem e, para binário, a linha `index` (o único sinal do
# conteúdo dele). Ficam fora: contexto, `@@` (números de linha) e o `index` de texto (traz o blob da BASE).
onion_codehash() {
  local res="$1" base
  base="$(onion_r56_merge_base HEAD)" \
    || { echo "onion_codehash: sem merge-base com a branch-alvo ($(onion_r56_base_branch)) nem com main" >&2; return 1; }
  _onion_code_diff "${res}" "${base}" | _onion_code_lines | sha256sum | cut -c1-64
}
# a forma ANTIGA (patch-id com contexto), mantida só para o recarimbo aceitar o resíduo selado antes da troca
onion_codehash_legacy() {
  local res="$1" base
  base="$(onion_r56_merge_base HEAD)" || return 1
  _onion_code_diff "${res}" "${base}" 3 | git patch-id --stable | sort | sha256sum | cut -c1-64
}
# onion_codehash_at <resíduo> <commit> → o hash de código (a forma NOVA) de um COMMIT contra a base DELE (SAC-650,
# 2026-12-02). É o que o refutador viu no `reviewed_head:` do resíduo: o mesmo +/− estável sob rebase, então o head
# revisado antes do rebase e o índice depois dele dão o mesmo hash quando o código é o mesmo.
onion_codehash_at() {  # [branch] = a branch do commit, quando não é a corrente (a mãe medida de dentro do gêmeo)
  local res="$1" c="$2" br="${3:-}" base
  git rev-parse -q --verify "${c}^{commit}" >/dev/null 2>&1 \
    || { echo "onion_codehash_at: o commit '${c}' não existe nesta cópia" >&2; return 1; }
  base="$(onion_r56_merge_base "${c}" "${br}")" \
    || { echo "onion_codehash_at: sem merge-base de '${c}' com a branch-alvo ($(onion_r56_base_branch)) nem com main" >&2; return 1; }
  _onion_code_diff "${res}" "${base}" 0 "${c}" | _onion_code_lines | sha256sum | cut -c1-64
}
# _onion_code_changed <A> <B> (dois arquivos com a saída de _onion_code_lines) → os arquivos cujo bloco +/− difere, um
# por linha: para NOMEAR o que mudou entre o head revisado e o código de agora, e não só dizer «mudou»
_onion_code_changed() {
  local h f
  { grep -h '^diff --git ' "$1" "$2" || true; } | LC_ALL=C sort -u | while IFS= read -r h; do
    [ "$(LC_ALL=C awk -v h="${h}" '/^diff --git /{on=($0==h)} on' "$1")" = "$(LC_ALL=C awk -v h="${h}" '/^diff --git /{on=($0==h)} on' "$2")" ] && continue
    f="${h#diff --git a/}"; printf '%s\n' "${f%% b/*}"
  done
}
# _onion_code_diff <resíduo> <base> [contexto=0] [commit] → o diff contra a base, sem resíduo nem projeções: o do ÍNDICE
# (stageado), ou o do COMMIT quando ele vem
_onion_code_diff() {
  local res="$1" base="$2" u="${3:-0}" to="${4:-}" ex g
  ex=(":(exclude)${res}")
  for g in ${ONION_GENERATED}; do ex+=(":(exclude)${g}"); done
  for g in ${ONION_GENERATED_DIRS}; do ex+=(":(exclude)${g%/}"); done
  # o índice da KB fica fora do hash da forma NOVA (SAC-625): o pr-finalize regrava as CONTAGENS dele depois do
  # rebase, e isso mudaria o «código revisado» sem ninguém ter mudado código — a quebra do #1795 de novo
  [ "${u}" = 0 ] && ex+=(":(exclude)docs/knowledge-base/index.md")
  # o carimbo do ciclo (docs/evolution/cycle/<CARD>.json) também (SAC-782, medido no fechamento do SAC-709): commitá-lo
  # depois da revisão mudava o «código revisado» e o pr-finalize pedia re-revisão de um JSON. O code_id do condutor já o
  # exclui (engineer-cycle.sh, STAMP_DIR). Só na forma NOVA, como o índice da KB: a antiga fica como selou
  [ "${u}" = 0 ] && ex+=(":(exclude)${ONION_CYCLE_STAMP_DIR}")
  local bin=(); [ "${u}" = 0 ] && bin=(--binary)
  local tgt=(--cached "${base}"); [ -n "${to}" ] && tgt=("${base}" "${to}")
  git -c core.abbrev=40 -c diff.noprefix=false diff --no-ext-diff --no-color "${bin[@]}" "-U${u}" "${tgt[@]}" -- . "${ex[@]}"
}
# _onion_code_lines (stdin = diff -U0) → só o que é código: cabeçalho do arquivo, modo, renomeação, +/− e o index de binário
# O cabeçalho do arquivo só vale ANTES do 1º `@@` (achado da passada adversarial): depois dele, `--- x` é uma linha
# REMOVIDA que começava com `-- ` (comentário SQL/Lua), não o cabeçalho. Do `@@` fica só o CONTEXTO DE FUNÇÃO que o
# git imprime depois do 2º `@@` (`@@ -1 +1 @@ _foo() {`), e SÓ quando é cabeçalho de função (isfn): não muda com a
# linha vizinha, e pega o `return 0` que foi parar em OUTRA função. TETO DECLARADO: a mesma linha movida dentro da mesma função (ou em arquivo sem
# contexto de função) não muda o hash.
_onion_code_lines() {
  LC_ALL=C awk '
    /^diff --git / { flush(); hdr = $0; idx = ""; bin = 0; n = 0; inh = 0; next }
    !inh && /^index /      { idx = $0; next }
    !inh && (/^(old|new|deleted file|new file) mode / || /^(rename|copy) (from|to) / || /^similarity index /) { body[++n] = $0; next }
    !inh && (/^GIT binary patch/ || /^Binary files /) { bin = 1; next }
    !inh && /^(\+\+\+|---) / { next }
    /^@@ /         { inh = 1; f = $0; sub(/^@@ [^@]* @@ ?/, "", f); if (isfn(f)) body[++n] = "@@ " f; next }
    /^[-+\\]/      { body[++n] = $0; next }
    END { flush() }
    # o contexto do `@@` só conta quando é CABEÇALHO DE FUNÇÃO de verdade: o heurístico padrão do git usa a última
    # linha que começa por letra, e num texto comum essa linha é a VIZINHA — mudada pela main, ela quebrava o selo de
    # novo (medido na bancada pre_push, «rebase limpo sobre main que mexe noutra linha»)
    function isfn(t) {
      return t ~ /^[[:space:]]*(function[[:space:]]+)?[A-Za-z_][A-Za-z0-9_:.-]*[[:space:]]*\(\)[[:space:]]*\{?/ \
          || t ~ /^[[:space:]]*(def|class|func|fn|function|sub|module|interface|struct|impl)[[:space:]]/
    }
    function flush(   i) {
      if (hdr == "") return
      print hdr; if (bin) print idx
      for (i = 1; i <= n; i++) print body[i]
      hdr = ""
    }'
}

# _onion_res_field <arquivo> <campo> → o valor do campo, lido como a guarda lê: só o frontmatter, sem aspas nem espaço nas pontas
_onion_res_field() {
  awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} NR>1' "$1" 2>/dev/null \
    | sed -n "s/^$2:[[:space:]]*//p" | head -1 | tr -d '"' | sed 's/[[:space:]]*$//'
}

# ── O «PENDENTE» TEM DE DIZER O QUE A REVISÃO VIU (SAC-650, 2026-12-02) ─────────────────────────────────────────────
# `reviewed_diff_sha256: pendente` era a declaração de quem revisou, e o carimbo gravava o código QUE ESTIVESSE no índice
# na hora. Medido no #1816: a cura do _bot_git e uma edição à mão do índice da KB entraram DEPOIS do refutador e saíram
# carimbadas como revisadas. Agora o «pendente» vem com `reviewed_head: <commit>`, o head que o refutador leu, e o
# carimbo só sai se o código de agora for o daquele head: o hash +/− (onion_codehash, estável sob rebase) do índice
# igual ao do commit. Fica de fora o que o hash já exclui: o próprio resíduo e as projeções geradas. O índice da KB, que o
# hash exclui por causa das CONTAGENS regravadas, entra aqui com os números normalizados: as ENTRADAS são da mão.
# TETO DECLARADO (achado da passada isolada): o reviewed_head é DECLARADO por quem escreve o resíduo. A função prova que
# nada mudou DEPOIS do head declarado, não que o refutador leu aquele head; por isso o esqueleto não o preenche sozinho
# (e no arquivo que a main também tocou desde o head, só as linhas +/− contam: a mesma linha movida ali passa)
# (`reviewed_head: PREENCHA`, que o esquema reprova), e quem o escreve nomeia o commit que entregou ao refutador.
# onion_r56_pending_check <arquivo do resíduo> <caminho relativo> → rc 0 = pode carimbar · rc 1 = recusa, com o porquê no stdout
onion_r56_pending_check() {
  local f="$1" rel="$2" head seen code base t
  head="$(_onion_res_field "${f}" reviewed_head)"
  if [ -z "${head}" ]; then
    echo "${rel}: 'reviewed_diff_sha256: pendente' sem 'reviewed_head:' — diga no frontmatter o commit que o refutador leu (reviewed_head: <sha>); sem ele o carimbo gravaria código que ninguém revisou"
    return 1
  fi
  if ! printf '%s' "${head}" | LC_ALL=C grep -qE '^[0-9a-f]{7,40}$'; then
    echo "${rel}: reviewed_head fora da forma ('${head}') — o sha do commit que o refutador leu, de 7 a 40 hex"; return 1
  fi
  local err
  if ! seen="$(onion_codehash_at "${rel}" "${head}" 2>/dev/null)" || [ -z "${seen}" ]; then
    err="$(onion_codehash_at "${rel}" "${head}" 2>&1 >/dev/null)"
    echo "${rel}: o reviewed_head ${head} não se mede nesta cópia (${err:-sem detalhe}) — não carimbo o que não comparo"; return 1
  fi
  if ! code="$(onion_codehash "${rel}" 2>/dev/null)" || [ -z "${code}" ]; then
    echo "${rel}: hash de código do índice indisponível — não carimbo"; return 1
  fi
  local bh bn kseen know changed
  bh="$(onion_r56_merge_base "${head}")"
  bn="$(onion_r56_merge_base HEAD)"
  kseen="$(_onion_kbi_lines "${bh}" "${head}")"; know="$(_onion_kbi_lines "${bn}")"
  # O ARQUIVO INTEIRO, onde a main não mexeu (achado da 2ª passada isolada): o hash +/− não vê a MESMA linha movida de
  # lugar no mesmo arquivo (o @@ fica fora, para o selo sobreviver ao rebase). Arquivo do PR que a main não tocou desde a
  # base do head tem de ter, no índice, o MESMO blob do head; só o que a main também tocou fica com o hash +/− (teto).
  # Os nomes vêm de --name-only -z (achado da 3ª passada): o cabeçalho `diff --git` cita caminho não-ASCII entre aspas e,
  # na renomeação, o regex pegava o nome VELHO — os dois escapavam da conferência.
  local -a moved=(); local mf hb ib
  while IFS= read -r -d '' mf; do
    [ -n "${mf}" ] || continue
    hb="$(git rev-parse -q --verify "${head}:${mf}" 2>/dev/null || echo ausente)"
    ib="$(git rev-parse -q --verify ":${mf}" 2>/dev/null || echo ausente)"
    [ "${hb}" = "${ib}" ] && continue
    # :(literal): o nome com [ ] * ? não pode casar o irmão que a main tocou (achado da 4ª passada)
    git diff --quiet "${bh}" "${bn}" -- ":(literal)${mf}" 2>/dev/null || continue   # a main tocou: decide o hash +/−
    moved+=("${mf}")
  done < <( { _onion_code_names "${rel}" "${bh}" "${head}"; _onion_code_names "${rel}" "${bn}"; } | LC_ALL=C sort -zu )
  [ "${seen}" = "${code}" ] && [ "${kseen}" = "${know}" ] && [ "${#moved[@]}" = 0 ] && return 0
  # NOMEIA o que mudou: os arquivos cujo bloco +/− difere entre o head revisado e o índice
  t="$(mktemp -d)"
  _onion_code_diff "${rel}" "${bh}" 0 "${head}" | _onion_code_lines > "${t}/seen"
  _onion_code_diff "${rel}" "${bn}" | _onion_code_lines > "${t}/now"
  changed="$( { _onion_code_changed "${t}/seen" "${t}/now"; [ "${#moved[@]}" = 0 ] || printf '%s\n' "${moved[@]}"; } | LC_ALL=C sort -u | paste -sd' ' -)"
  [ "${kseen}" = "${know}" ] || changed="${changed:+${changed} }${ONION_KB_INDEX} (entradas)"
  echo "${rel}: o código de agora não é o que o refutador viu em ${head:0:12} (hash ${seen:0:12} → ${code:0:12}); mudou depois da revisão: ${changed:-o contexto de função de um hunk (o @@ fn), sem arquivo de bloco +/− diferente} — re-revise e ponha o head novo em reviewed_head"
  rm -rf "${t}"
  return 1
}
# _onion_code_names <resíduo> <base> [commit] → os caminhos (NUL) do diff de código, com os mesmos excluídos do hash e o
# nome NOVO na renomeação
_onion_code_names() {
  local res="$1" base="$2" to="${3:-}" ex g
  ex=(":(exclude)${res}" ":(exclude)${ONION_KB_INDEX}" ":(exclude)${ONION_CYCLE_STAMP_DIR}")
  for g in ${ONION_GENERATED}; do ex+=(":(exclude)${g}"); done
  for g in ${ONION_GENERATED_DIRS}; do ex+=(":(exclude)${g%/}"); done
  local tgt=(--cached "${base}"); [ -n "${to}" ] && tgt=("${base}" "${to}")
  git diff --no-ext-diff --name-only -z "${tgt[@]}" -- . "${ex[@]}" 2>/dev/null
}
# _onion_kbi_lines <base> [commit] → as linhas +/− que o PR escreveu no índice da KB, com os NÚMEROS normalizados (as
# contagens o pr-finalize regrava; as entradas são da mão e contam como código revisado). Só as FORMAS que o
# kb-index-check.sh --write-counts regrava: `**N`, `(N)` de seção, `# N` da árvore e `+ N README` — um número de
# entrada (o id de um ADR) segue contando
ONION_KB_INDEX="docs/knowledge-base/index.md"
_onion_kbi_lines() {
  local tgt=(--cached "$1"); [ -n "${2:-}" ] && tgt=("$1" "$2")
  git -c diff.noprefix=false diff --no-ext-diff --no-color -U0 "${tgt[@]}" -- "${ONION_KB_INDEX}" 2>/dev/null \
    | _onion_code_lines | LC_ALL=C sed -E 's/\*\*[0-9]+/**N/g; s/\(([+] )?[0-9]+\)/(N)/g; s/# [0-9]+/# N/g; s/[+] [0-9]+ README/+ N README/g'
}

# ── O RECARIMBO DA FÓRMULA, COM PROVA (SAC-651, 2026-12-02) ─────────────────────────────────────────────────────────
# O #1812 trocou a fórmula do onion_codehash (patch-id com contexto → só as linhas +/−). O resíduo selado na forma ANTIGA
# continuava aceito só enquanto a forma antiga do código de agora batesse — e ela muda no rebase seguinte (o contexto
# muda), então o selo quebrava ali e se curava à mão (#1791, #1802, #1811). Esta função faz o recálculo UMA vez, antes
# do rebase: se o `reviewed_code_sha256` gravado é a forma ANTIGA do código de agora, grava a forma NOVA do mesmo código
# e acrescenta a PROVA no corpo do resíduo (o hash antigo, a fórmula que o reproduziu, o novo e a base). Se nem a forma
# antiga bate, o código mudou depois da revisão, e ela recusa.
# onion_r56_reseal_legacy <arquivo do resíduo> <caminho relativo> → rc 0 = regravou com prova · rc 1 = recusa (o código
# mudou, ou não há o que medir) · rc 2 = nada a fazer (já na forma nova). O porquê vai no stdout.
onion_r56_reseal_legacy() {
  local f="$1" rel="$2" rcode code leg base
  rcode="$(_onion_res_field "${f}" reviewed_code_sha256)"
  if ! printf '%s' "${rcode}" | LC_ALL=C grep -qE '^[0-9a-f]{64}$'; then
    echo "${rel}: sem reviewed_code_sha256 carimbado — não há selo antigo a converter"; return 1
  fi
  if ! code="$(onion_codehash "${rel}")" || [ -z "${code}" ]; then echo "${rel}: hash de código indisponível"; return 1; fi
  if [ "${rcode}" = "${code}" ]; then echo "${rel}: o selo já está na fórmula nova"; return 2; fi
  leg="$(onion_codehash_legacy "${rel}" 2>/dev/null)"
  if [ -z "${leg}" ] || [ "${rcode}" != "${leg}" ]; then
    echo "${rel}: nem a fórmula nova nem a antiga reproduzem o selo (${rcode:0:12}) — o código mudou depois da revisão (ou o rebase já mudou o contexto); re-revise"
    return 1
  fi
  base="$(onion_r56_merge_base HEAD)"
  LC_ALL=C sed -i "s|^reviewed_code_sha256: .*|reviewed_code_sha256: ${code}|" "${f}"
  LC_ALL=C grep -q '^## Recarimbo da fórmula do hash de código$' "${f}" \
    || printf '\n## Recarimbo da fórmula do hash de código\n\n' >> "${f}"
  printf -- '- %s · selo antigo `%s` = onion_codehash_legacy (patch-id com contexto) do código de agora, sobre a base `%s` · gravado `%s` = onion_codehash (só +/−) do MESMO código · por onion_r56_reseal_legacy (SAC-651)\n' \
    "$(date -u +%FT%TZ)" "${rcode}" "${base:0:12}" "${code}" >> "${f}"
  return 0
}

# onion_r56_base_fresh → a base do selo é a do REMOTO? (KG-vps-641, medido 2026-12-24.) Num clone com a origin/main parada, e
# o ramo saído de uma main mais nova, o merge-base cai antes do ponto de saída: o selo somava o código de outros PRs e saía
# errado e calado (três resíduos do mesmo dia). rc 0 = a mesma base, ou não há com o que comparar (e o aviso diz isso);
# rc 1 = base velha; rc 2 = não medido (sem rede, ou o remoto passou do teto). O porquê vai no stdout.
# O FETCH RECENTE BASTA: se um `git fetch` desta cópia, de até 15 min, trouxe a PRÓPRIA branch-alvo, do PRÓPRIO origin, e na ponta que a origin/<alvo> tem, não vai à rede (a hora só não basta: o fetch de outra branch, ou de um fork, também renova o FETCH_HEAD).
# É o que faz o conselho «rode git fetch» curar também onde a ida à rede daqui não autentica sozinha.
# Senão, uma ida à rede (medido: 0,7 a 1,1 s), só quando o «pendente» vai virar selo. Roda dentro de um commit, então NUNCA
# PERGUNTA: sem terminal, sem janela de senha (nem a que responderia sozinha) e com ssh em BatchMode, ANTES das opções que a pessoa já tem (no ssh vale a primeira), no comando de ssh
# dela (GIT_SSH_COMMAND, core.sshCommand ou GIT_SSH). Programa que não é o ssh (plink) não entende a opção: ali não
# se vai à rede por ssh. O teto é ONION_R56_REMOTE_TIMEOUT (10 s); sem `timeout` na máquina não há teto, e não se vai à rede.
onion_r56_base_fresh() {
  local b own out tip mine theirs ssh prog fh url rest gone='' adv s="${ONION_R56_REMOTE_TIMEOUT:-10}" t
  url="$(git remote get-url origin 2>/dev/null)" || { echo "sem remoto origin: a base do selo não foi comparada"; return 0; }
  b="$(onion_r56_base_branch)"; own="$(onion_r56_current_branch)"
  [ "${b}" = "${own}" ] && b=main   # na própria integração, o onion_r56_merge_base cai na main: compara a ref que ele usa
  tip="$(git rev-parse -q --verify "refs/remotes/origin/${b}" 2>/dev/null)"
  fh="$(git rev-parse --git-path FETCH_HEAD 2>/dev/null)"
  url="$(LC_ALL=C sed -E 's#^([a-z+]+://)[^/@]*@#\1#; s#^[^/:@]+@([^/:]+:)#\1#; s#/+$##; s#\.git$##' <<< "${url}")"
  #   a forma que o git grava no FETCH_HEAD: sem usuário nem senha (https://u:s@host, git@host:caminho), sem a barra e o .git
  if [ -n "${tip}" ] && [ -f "${fh}" ] && [ -n "$(find "${fh}" -mmin -15 2>/dev/null)" ] \
     && H="${tip}" N="branch '${b}' of ${url}" awk -F'\t' '$1==ENVIRON["H"] && $3==ENVIRON["N"]{f=1} END{exit !f}' "${fh}"; then return 0; fi
  if command -v timeout >/dev/null 2>&1; then t=timeout; elif command -v gtimeout >/dev/null 2>&1; then t=gtimeout
  else echo "NÃO MEDIDO: esta máquina não tem o comando timeout, e sem teto não vou à rede; rode: git fetch origin ${b}"; return 2; fi
  ssh="${GIT_SSH_COMMAND:-$(git config --get core.sshCommand 2>/dev/null)}"; prog="${ssh%% *}"; rest="${ssh#"${prog}"}"; ssh="${prog}"
  [ -n "${ssh}" ] || { prog="${GIT_SSH:-ssh}"; ssh="'${prog}'"; case "${prog}" in *"'"*) prog='?' ;; esac; }
  case "${prog}" in ssh|*/ssh|ssh.exe|*/ssh.exe) ssh="${ssh} -o BatchMode=yes${rest}" ;; *) ssh=false ;; esac
  if ! out="$(GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=false SSH_ASKPASS=false GCM_INTERACTIVE=never GIT_SSH_COMMAND="${ssh}" \
      "${t}" -k 2 "${s}" git ls-remote origin "refs/heads/${b}" refs/heads/main 2>/dev/null </dev/null)"; then
    echo "NÃO MEDIDO: não consegui perguntar ao remoto, e não sei se a base do selo (${b}) está em dia; rode: git fetch origin ${b}"; return 2
  fi
  # o alvo no remoto; sem ele lá, main, na mesma ordem do onion_r56_merge_base
  tip="$(awk -v r="refs/heads/${b}" '$2==r{x=$1} END{print x}' <<< "${out}")"
  [ -n "${tip}" ] || { b=main; gone=1; tip="$(awk '$2=="refs/heads/main"{print $1}' <<< "${out}")"; }
  adv="git fetch origin ${b}"; [ -z "${gone}" ] || adv="git fetch --prune origin"
  [ -n "${tip}" ] || { echo "o remoto não tem a branch-alvo nem main: a base do selo não foi comparada"; return 0; }
  # sem o alvo no remoto o atalho não vale: a cópia pode guardar a ref dele, velha, e é dela que o selo contaria
  [ -z "${gone}" ] && [ "$(git rev-parse -q --verify "refs/remotes/origin/${b}" 2>/dev/null)" = "${tip}" ] && return 0
  mine="$(onion_r56_merge_base HEAD)" || { echo "NÃO MEDIDO: sem merge-base com ${b}"; return 2; }
  # a ponta do remoto já está nesta cópia: basta que o ponto de saída do ramo seja o mesmo. GIT_ALLOW_PROTOCOL=none: no clone
  # parcial, perguntar por um commit ausente abriria outra ida à rede, sem teto
  if GIT_ALLOW_PROTOCOL=none git cat-file -e "${tip}^{commit}" 2>/dev/null; then
    theirs="$(_onion_r56_mb_merging "${tip}" HEAD)" || { echo "NÃO MEDIDO: o ramo não tem ponto de saída na ${b} do remoto"; return 2; }
    [ "${theirs}" = "${mine}" ] && return 0
    echo "a base desta cópia está velha: na ${b} do remoto o ramo sai de ${theirs:0:12}, e o selo contaria desde ${mine:0:12}, com código de outros; rode: ${adv}"; return 1
  fi
  echo "a origin/${b} desta cópia está atrás do remoto (${tip:0:12} não está aqui), e daqui não sei se o ramo já tem código que entrou lá; rode: ${adv}"
  return 1
}

# onion_r56_restamp <caminho do resíduo> <caminho relativo ao repo> <sha do diff> → rc 0 = recarimbou
# (o chamador STAGEIA), rc 1 = NÃO recarimbou (avisa por quê no stdout). Só recarimba o que a revisão VIU:
#   · `pendente` + `reviewed_head` cujo código é o de agora → carimba o diff E o código (SAC-650);
#     com a base velha ou não medida contra o remoto → fica pendente e diz o git fetch (KG-vps-641);
#   · hash de código IGUAL ao revisado → o caso legítimo (o auto-fix mexeu só em projeções): só o diff;
#   · selo na fórmula ANTIGA que ainda reproduz o código de agora → converte com prova (SAC-651) e carimba o diff;
#   · qualquer outra coisa (código mudado, pendente sem head, ou resíduo sem reviewed_code_sha256) → NÃO toca.
onion_r56_restamp() {
  local f="$1" rel="$2" sha="$3" decl rcode code
  decl="$(_onion_res_field "${f}" reviewed_diff_sha256)"
  rcode="$(_onion_res_field "${f}" reviewed_code_sha256)"
  if ! code="$(onion_codehash "${rel}")" || [ -z "${code}" ]; then
    echo "⚠️  ${rel}: hash de código indisponível — NÃO recarimbo (a REGRA 56 decide)"; return 1
  fi
  if [ "${decl}" = pendente ]; then
    local why
    if ! why="$(onion_r56_pending_check "${f}" "${rel}")"; then echo "⚠️  NÃO recarimbo: ${why}"; return 1; fi
    if ! why="$(onion_r56_base_fresh)"; then echo "⚠️  ${rel}: o selo fica pendente. ${why}, e só então commite o resíduo (se o commit já passou, quem sela é o pr-finalize). A causa é a base, não o resíduo; com PR aberto, a REGRA 56 barra o commit até lá"; return 1; fi
    [ -z "${why}" ] || echo "ℹ️  ${rel}: ${why}"
    LC_ALL=C sed -i "s|^reviewed_diff_sha256: .*|reviewed_diff_sha256: ${sha}|" "${f}"
    if LC_ALL=C grep -q '^reviewed_code_sha256:' "${f}"; then
      LC_ALL=C sed -i "s|^reviewed_code_sha256: .*|reviewed_code_sha256: ${code}|" "${f}"
    else LC_ALL=C sed -i "/^reviewed_diff_sha256:/a reviewed_code_sha256: ${code}" "${f}"; fi
    return 0
  fi
  # resíduo selado com a forma ANTIGA do hash (antes de 2026-11-30): converte com prova (a ferramenta do SAC-651)
  if [ -n "${rcode}" ] && [ "${rcode}" != "${code}" ] && onion_r56_reseal_legacy "${f}" "${rel}" >/dev/null; then
    LC_ALL=C sed -i "s|^reviewed_diff_sha256: .*|reviewed_diff_sha256: ${sha}|" "${f}"
    return 0
  fi
  if [ -n "${rcode}" ] && [ "${rcode}" = "${code}" ]; then
    LC_ALL=C sed -i "s|^reviewed_diff_sha256: .*|reviewed_diff_sha256: ${sha}|" "${f}"
    return 0
  fi
  echo "⚠️  ${rel}: o CÓDIGO mudou depois da revisão (ou o resíduo não tem reviewed_code_sha256) — NÃO recarimbo; re-revise e ponha 'reviewed_diff_sha256: pendente' com o reviewed_head que o refutador leu"
  return 1
}

# ── O REGIME DAS PROJEÇÕES: no PR ou depois do merge (SAC-626, 2026-11-30) ─────────────────────────
# Decisão D_POSTMERGE_WRITER_LIGADO_2026_11 (grafo merge-accel-2026-11). No regime `inpr` (o de sempre,
# e o default de TODO repo) o PR regenera e commita as projeções, e o lint reprova a defasagem. No regime
# `postmerge` (só o core) o PR NÃO carrega projeção: o escritor pós-merge (ops/postmerge-writer.sh (core-only), pelo
# workflow onion-postmerge-writer) as regenera na main, publica os checks e faz fast-forward, sem bypass.
# Medido antes de mudar: 41% dos commits da main eram de projeção, e 6 de 18 esperas de CI depois de
# rebase vinham de projeção regenerada diferente.
#
# ⚠️ DUAS CHAVES, E AS DUAS TÊM DE ESTAR LIGADAS. O arquivo de modo diz `postmerge` E o workflow do
# escritor existe na árvore. A segunda chave é o que protege quem NÃO tem escritor: as portas não levam
# `.github/workflows/` e o adotante não recebe o workflow do core, então se o arquivo de modo viajar com
# `postmerge`, o repo cai no `inpr` sozinho — sem escritor, projeção defasada não pode passar calada.
# ⚠️ O AMBIENTE SÓ APERTA: `ONION_PROJECTION_MODE=inpr` força o regime estrito (o escritor usa isso para
# rodar o lint que reprova defasagem na árvore que ele vai empurrar). Ele NÃO afrouxa: `postmerge` pelo
# ambiente é ignorado, senão uma variável exportada desligaria a catraca de qualquer repo.
ONION_PROJECTION_MODE_FILE=".claude/validation/projection-mode.conf"
ONION_POSTMERGE_WORKFLOW=".github/workflows/onion-postmerge-writer.yml"

# onion_projection_mode [<raiz>] → imprime `postmerge` ou `inpr` (rc 0 sempre).
onion_projection_mode() {
  local _root="${1:-${REPO_ROOT:-.}}" _v=""
  if [ "${ONION_PROJECTION_MODE:-}" = inpr ]; then printf 'inpr'; return 0; fi
  if [ -r "${_root}/${ONION_PROJECTION_MODE_FILE}" ]; then
    _v="$(sed -n '/^mode=/{s/^mode=//;s/[[:space:]]*$//;p;q;}' "${_root}/${ONION_PROJECTION_MODE_FILE}")"
  fi
  if [ "${_v}" = postmerge ] && [ -f "${_root}/${ONION_POSTMERGE_WORKFLOW}" ]; then printf 'postmerge'
  else printf 'inpr'; fi
}

# onion_is_lens <caminho relativo> → rc 0 = lente da REGRA 31 (Lente do grafo: DERIVADA e em paridade com
# o motor): `<x>-radar.md` com o `<x>.kg.yaml` ao lado. Fica FORA da lista exata porque o conjunto nasce
# do corpus (uma lente por grafo que a tem), e a lista exata envelheceria no primeiro grafo novo.
onion_is_lens() {
  case "$1" in *-radar.md) [ -f "${REPO_ROOT:-.}/${1%-radar.md}.kg.yaml" ] && return 0 ;; esac
  return 1
}

# onion_projection_carried <raiz> → imprime, uma por linha, as projeções que o PR ESCREVEU (o juiz da REGRA 124,
# Projeção gerada não viaja no PR quando o escritor pós-merge está ligado). rc 0 = julgou · rc 3 = NÃO julgou (sem
# origin/main ou sem merge-base). O JUIZ: o blob no índice (o que o commit em curso grava; sem staging é o HEAD)
# difere do blob na base do PR E do blob na ponta da main. Assim o PR que ficou para trás (= base) ou que trouxe
# a main por merge (= main) não é acusado. Lentes contam; a projeção PARCIAL (linhas à mão) não.
onion_projection_carried() {
  local _r="$1" _tip _base _files _f _hb _bb _tb
  _tip="$(git -C "${_r}" rev-parse -q --verify origin/main 2>/dev/null)" || return 3
  _base="$(git -C "${_r}" merge-base "${_tip}" HEAD 2>/dev/null)" || return 3
  [ -n "${_base}" ] || return 3
  # --no-renames: a projeção RENOMEADA para fora apareceria só pelo nome novo e passaria (achado da passada isolada)
  if ! _files="$(git -C "${_r}" -c core.quotepath=off diff --no-renames --name-only "${_base}" HEAD)"; then return 3; fi
  local _staged; if ! _staged="$(git -C "${_r}" -c core.quotepath=off diff --no-renames --cached --name-only)"; then return 3; fi
  _files="${_files}"$'\n'"${_staged}"
  while IFS= read -r _f; do
    [ -n "${_f}" ] || continue
    ( REPO_ROOT="${_r}"; onion_is_generated "${_f}" || onion_is_lens "${_f}" ) || continue
    _hb="$(git -C "${_r}" rev-parse -q --verify ":${_f}" 2>/dev/null || echo ausente)"
    _bb="$(git -C "${_r}" rev-parse -q --verify "${_base}:${_f}" 2>/dev/null || echo ausente)"
    _tb="$(git -C "${_r}" rev-parse -q --verify "${_tip}:${_f}" 2>/dev/null || echo ausente)"
    [ "${_hb}" = "${_bb}" ] && continue
    [ "${_hb}" = "${_tb}" ] && continue
    printf '%s\n' "${_f}"
  done < <(printf '%s\n' "${_files}" | sort -u)
  return 0
}
