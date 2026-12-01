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
# O agent card (docs/onion/agent-card.json) o regen já fechava e a lista não conhecia (SAC-626, 2026-11-30): sem
# ele na lista, o escritor pós-merge o deixaria de fora e o PR seguiria carregando-o. Linha PRÓPRIA e LONGE da
# lista exata de propósito: aquela o merge-accel edita no PR-1 dele, e hunks vizinhos conflitam a cada rebase.
ONION_GENERATED="${ONION_GENERATED} docs/onion/agent-card.json"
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

# onion_codehash <resíduo> → hash do CÓDIGO do diff STAGEADO contra a base, sem o resíduo e sem as projeções geradas.
# SÓ AS LINHAS +/− POR ARQUIVO (SAC-625, 2026-11-30): a 1ª forma era `git patch-id --stable`, que inclui as linhas de
# CONTEXTO do hunk — e o selo do #1795 quebrou 2 vezes com o código idêntico, só porque a main mudou linha VIZINHA
# no rebase (medido: o +/− antes e depois deu o mesmo sha, o patch-id não). Agora entram o cabeçalho do arquivo
# (`diff --git`, modo, renomeação), as linhas +/− na ordem e, para binário, a linha `index` (o único sinal do
# conteúdo dele). Ficam fora: contexto, `@@` (números de linha) e o `index` de texto (traz o blob da BASE).
onion_codehash() {
  local res="$1" base
  base="$(git merge-base origin/main HEAD 2>/dev/null || git merge-base main HEAD 2>/dev/null)" \
    || { echo "onion_codehash: sem merge-base com origin/main nem main" >&2; return 1; }
  _onion_code_diff "${res}" "${base}" | _onion_code_lines | sha256sum | cut -c1-64
}
# a forma ANTIGA (patch-id com contexto), mantida só para o recarimbo aceitar o resíduo selado antes da troca
onion_codehash_legacy() {
  local res="$1" base
  base="$(git merge-base origin/main HEAD 2>/dev/null || git merge-base main HEAD 2>/dev/null)" || return 1
  _onion_code_diff "${res}" "${base}" 3 | git patch-id --stable | sort | sha256sum | cut -c1-64
}
# _onion_code_diff <resíduo> <base> [contexto=0] → o diff stageado contra a base, sem resíduo nem projeções
_onion_code_diff() {
  local res="$1" base="$2" u="${3:-0}" ex g
  ex=(":(exclude)${res}")
  for g in ${ONION_GENERATED}; do ex+=(":(exclude)${g}"); done
  for g in ${ONION_GENERATED_DIRS}; do ex+=(":(exclude)${g%/}"); done
  # o índice da KB fica fora do hash da forma NOVA (SAC-625): o pr-finalize regrava as CONTAGENS dele depois do
  # rebase, e isso mudaria o «código revisado» sem ninguém ter mudado código — a quebra do #1795 de novo
  [ "${u}" = 0 ] && ex+=(":(exclude)docs/knowledge-base/index.md")
  local bin=(); [ "${u}" = 0 ] && bin=(--binary)
  git -c core.abbrev=40 -c diff.noprefix=false diff --no-ext-diff --no-color "${bin[@]}" "-U${u}" --cached "${base}" -- . "${ex[@]}"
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

# onion_r56_restamp <caminho do resíduo> <caminho relativo ao repo> <sha do diff> → rc 0 = recarimbou
# (o chamador STAGEIA), rc 1 = NÃO recarimbou (avisa por quê no stdout). Só recarimba o que a revisão VIU:
#   · `pendente`  → a declaração de quem revisou: carimba o diff E o código;
#   · hash de código IGUAL ao revisado → o caso legítimo (o auto-fix mexeu só em projeções): só o diff;
#   · qualquer outra coisa (código mudado, ou resíduo sem reviewed_code_sha256) → NÃO toca.
onion_r56_restamp() {
  local f="$1" rel="$2" sha="$3" decl rcode code
  decl="$(sed -n 's/^reviewed_diff_sha256:[[:space:]]*//p' "${f}" | head -1 | tr -d '"')"
  rcode="$(sed -n 's/^reviewed_code_sha256:[[:space:]]*//p' "${f}" | head -1 | tr -d '"')"
  if ! code="$(onion_codehash "${rel}")" || [ -z "${code}" ]; then
    echo "⚠️  ${rel}: hash de código indisponível — NÃO recarimbo (a REGRA 56 decide)"; return 1
  fi
  if [ "${decl}" = pendente ]; then
    LC_ALL=C sed -i "s|^reviewed_diff_sha256: .*|reviewed_diff_sha256: ${sha}|" "${f}"
    if LC_ALL=C grep -q '^reviewed_code_sha256:' "${f}"; then
      LC_ALL=C sed -i "s|^reviewed_code_sha256: .*|reviewed_code_sha256: ${code}|" "${f}"
    else LC_ALL=C sed -i "/^reviewed_diff_sha256:/a reviewed_code_sha256: ${code}" "${f}"; fi
    return 0
  fi
  # resíduo selado com a forma ANTIGA do hash (antes de 2026-11-30): vale se a forma antiga do código de agora bate,
  # e o recarimbo já grava a forma nova — a troca do algoritmo não pode virar «o código mudou» em PR aberto
  if [ -n "${rcode}" ] && [ "${rcode}" != "${code}" ] && [ "${rcode}" = "$(onion_codehash_legacy "${rel}" 2>/dev/null)" ]; then
    LC_ALL=C sed -i "s|^reviewed_diff_sha256: .*|reviewed_diff_sha256: ${sha}|; s|^reviewed_code_sha256: .*|reviewed_code_sha256: ${code}|" "${f}"
    return 0
  fi
  if [ -n "${rcode}" ] && [ "${rcode}" = "${code}" ]; then
    LC_ALL=C sed -i "s|^reviewed_diff_sha256: .*|reviewed_diff_sha256: ${sha}|" "${f}"
    return 0
  fi
  echo "⚠️  ${rel}: o CÓDIGO mudou depois da revisão (ou o resíduo não tem reviewed_code_sha256) — NÃO recarimbo; re-revise e ponha 'reviewed_diff_sha256: pendente'"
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
