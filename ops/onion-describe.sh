#!/usr/bin/env bash
# =============================================================================
# onion-describe.sh — a VERSÃO LEGÍVEL de um pin do core, no estilo `git describe` (core-only, SAC-1285).
#
# ── POR QUE EXISTE (pedido do maestro em 2026-12-15) ─────────────────────────────────────────────
# «precisamos versionar o Onion para saber a versao que o adotante esta usando». Medido no mesmo dia: o
# carimbo `.claude/.onion-version` dos adotantes trazia só `source_commit` e datas; as releases da família
# (`onion-vX.Y.Z`) moram nas TAGS DAS PORTAS (D_VERSIONAR_AS_PORTAS_POR_RELEASE, publish-doctrine §6) e o
# core não tem nenhuma tag `onion-v*`. A decisão já dizia a forma: «pin que não é release tem a versão
# derivada no estilo git describe». Faltava quem a derivasse para um pin QUALQUER, não só para a ponta
# (o `publish-door.sh --status` deriva só a da ponta da integração).
#
# ── O QUE EMITE ───────────────────────────────────────────────────────────────────────────────────
#   onion-vX.Y.Z-N-g<sha12>    N commits depois do pin da release-âncora (N=0: o commit É o pin da
#                              release); <sha12> = os 12 primeiros hex do commit (largura FIXA, sem o
#                              alargamento por ambiguidade do --short, para o mesmo commit dar sempre a
#                              mesma string). É a forma do `git describe --long`, SEMPRE, inclusive com N=0:
#                              a forma curta `onion-vX.Y.Z` não carrega o sha, e o escritor do carimbo não
#                              teria como conferir que a versão nomeia o pin dele. Achado da revisão do PR
#                              (2026-12-15, medido): `--version onion-v9.9.9` passava ao lado de qualquer pin.
# A ÂNCORA é a release de MAIOR versão (sort -V) entre as que têm o pin ANCESTRAL do commit
# (`git merge-base --is-ancestor`). Isto é cunhagem NOSSA: o `git describe` ancora na tag mais PRÓXIMA
# por distância de commits e lê tags LOCAIS; aqui a âncora vem das tags das PORTAS (lidas no remoto, o
# `source_commit` do carimbo de cada tag) e o critério é a maior versão, porque o número da família é
# único e cresce (cláusula 6: o selado tem de ser maior que o máximo da família).
#
# ── O QUE NÃO EMITE (e por quê) ─────────────────────────────────────────────────────────────────────
#   · sem release ancestral → LACUNA (rc 1, nada no stdout). Não inventa `onion-v0.0.0-N-g<sha>`: isso
#     afirmaria uma release 0.0.0 que nunca existiu (o card: «nada de número sem release»). É também o
#     que o `git describe` faz sem `--always`: falha em vez de inventar um nome.
#   · releases ilegíveis (remoto que falha ou passa de ONION_NET_TIMEOUT segundos, default 60; tag sem carimbo, pin de release fora da história
#     do core, mesmo número em pins diferentes) → NÃO MEDIDO (rc 3). Nunca vira lacuna: "não li" não
#     é "não há", e escolher com a lista incompleta daria uma âncora mais velha, em silêncio.
#
# A versão é RÓTULO de um pin, nunca verdade (C_VERSAO_NUNCA_E_GUARDA): nenhuma guarda deve ler a saída
# deste script para decidir. Quem consome: o /meta:adopt (Fase 5 e re-carimbo do --update, pelo
# `write-stamp.sh --derive-version`, que roda este script na FONTE — o adotante não tem `ops/` e nunca calcula) e o
# `ops/adopter-versions.sh` (o medidor por adotante).
#
# Uso:
#   onion-describe.sh [--core DIR] [--members FILE | --releases FILE] <commit>
#   onion-describe.sh [--core DIR] [--members FILE] --releases-tsv
#     --releases-tsv   emite `X.Y.Z<TAB><pin40>` da família (uma linha por release, ordenada por versão) —
#                      quem deriva para N commits lê a rede UMA vez e passa o arquivo em --releases
#     --releases FILE  usa essa lista (mesmo formato; `#` comenta) em vez de ler as portas (bancada, medidor)
#     --members FILE   registro fora da ref (só bancada); default: docs/evolution/federation/members.yaml de
#                      origin/<integração> do core — o mesmo critério do motor de publicação
# rc: 0 emitido · 1 lacuna (sem release ancestral) · 2 uso · 3 NÃO MEDIDO · 4 commit não é deste core
# Leitura por git puro (ls-remote + fetch raso das tags), sem `gh` nem credencial. Sem LLM.
# Bancada: run_onion_describe_selftests (lint-selftest.sh), mundo falso sem rede.
# =============================================================================
set -uo pipefail
export GIT_TERMINAL_PROMPT=0
# porta que aceita a conexão e não responde prenderia a adoção (0 desligaria o `timeout`, então cai no default)
NET_T="${ONION_NET_TIMEOUT:-60}"; case "${NET_T}" in ''|0*|*[!0-9]*) NET_T=60 ;; esac

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CORE="$(cd "${HERE}/.." && pwd)"
MEMBERS_OVERRIDE=""; RELEASES_FILE=""; EMIT_TSV=0; COMMIT=""
while [ $# -gt 0 ]; do
  # flag de valor no fim da linha: sem isto o `shift 2` falha, não anda, e o laço não termina
  case "$1" in --core|--members|--releases) [ $# -ge 2 ] || { echo "onion-describe: $1 exige um valor" >&2; exit 2; } ;; esac
  case "$1" in
    --core)         CORE="${2:-}"; shift 2 ;;
    --members)      MEMBERS_OVERRIDE="${2:-}"; shift 2 ;;
    --releases)     RELEASES_FILE="${2:-}"; [ -n "${RELEASES_FILE}" ] || { echo "onion-describe: --releases sem arquivo" >&2; exit 2; }; shift 2 ;;
    --releases-tsv) EMIT_TSV=1; shift ;;
    -h|--help)      sed -n '2,/^# =====/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*)             echo "onion-describe: flag desconhecida: $1" >&2; exit 2 ;;
    *)              [ -z "${COMMIT}" ] || { echo "onion-describe: um commit só (veio '$1' além de '${COMMIT}')" >&2; exit 2; }
                    COMMIT="$1"; shift ;;
  esac
done
[ -d "${CORE}/.git" ] || [ -f "${CORE}/.git" ] || { echo "onion-describe: --core não é repo git: ${CORE}" >&2; exit 2; }
if [ "${EMIT_TSV}" -eq 1 ]; then
  [ -z "${COMMIT}" ] || { echo "onion-describe: --releases-tsv não leva commit" >&2; exit 2; }
  [ -z "${RELEASES_FILE}" ] || { echo "onion-describe: --releases-tsv lê as portas; não combina com --releases" >&2; exit 2; }
else
  [ -n "${COMMIT}" ] || { echo "uso: onion-describe.sh [--core DIR] [--members FILE | --releases FILE] <commit> | --releases-tsv" >&2; exit 2; }
fi

# história incompleta responde "não é ancestral" e "não existe" sem errar: num core raso nada se mede
[ "$(git -C "${CORE}" rev-parse --is-shallow-repository 2>/dev/null)" = false ] \
  || { echo "onion-describe: NÃO MEDIDO — core raso ou ilegível (${CORE}): a ancestralidade pede a história inteira" >&2; exit 3; }

TAG_PREFIX="onion-v"
SEMVER_RE='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
WORK="$(mktemp -d)" || { echo "onion-describe: mktemp -d falhou" >&2; exit 3; }
trap 'rm -rf "${WORK}"' EXIT

_why() { case "$1" in 124|137) printf 'não respondeu em %s s (rc %s)' "${NET_T}" "$1" ;; *) printf 'falhou (rc %s)' "$1" ;; esac; }
_full() { git -C "${CORE}" rev-parse --verify --quiet "$1^{commit}" 2>/dev/null; }

# ── as releases da família: versão → pin (resolvido no core) ─────────────────────────────────────
# Sai em ${WORK}/releases.tsv (X.Y.Z<TAB>pin40), ou rc 3 com o motivo no stderr.
_read_doors() {
  local lib="${CORE}/ops/door-published-stamp.sh" scan="${CORE}/.claude/validation/door-leak-scan.sh" members
  [ -f "${lib}" ] && [ -f "${scan}" ] || { echo "onion-describe: NÃO MEDIDO — falta ${lib} ou ${scan}" >&2; return 3; }
  # shellcheck source=door-published-stamp.sh
  . "${lib}"
  if [ -n "${MEMBERS_OVERRIDE}" ]; then
    members="${MEMBERS_OVERRIDE}"
    [ -f "${members}" ] || { echo "onion-describe: registro ausente: ${members}" >&2; return 3; }
  else
    local integ; integ="$(bash "${CORE}/.claude/validation/resolve-integration-branch.sh" "${CORE}" 2>/dev/null || true)"
    members="${WORK}/members.yaml"
    git -C "${CORE}" show "origin/${integ:-main}:docs/evolution/federation/members.yaml" > "${members}" 2>/dev/null && [ -s "${members}" ] \
      || { echo "onion-describe: NÃO MEDIDO — não li o members.yaml de origin/${integ:-main}" >&2; return 3; }
  fi
  local doors; doors="$(bash "${scan}" --members "${members}" --emit-members-tsv 2>/dev/null | awk -F'\037' '$2=="door" {print $1 "\037" $4}')" \
    || { echo "onion-describe: NÃO MEDIDO — a leitura das portas no registro falhou" >&2; return 3; }
  [ -n "${doors}" ] || { echo "onion-describe: NÃO MEDIDO — nenhuma porta (kind: door) no registro" >&2; return 3; }
  : > "${WORK}/raw.tsv"
  local id remote url d tags t ref st pin prov full
  while IFS=$'\037' read -r id remote; do
    [ -n "${id}" ] || continue
    url="$(_url_of "${remote}")"
    [ -n "${url}" ] || { echo "onion-describe: NÃO MEDIDO — porta ${id} sem remoto clonável no registro" >&2; return 3; }
    d="${WORK}/door-${id}"; git init -q "${d}" 2>/dev/null || return 3
    # `ls-remote` primeiro: porta SEM tag nenhuma é resposta legítima (fetch de refspec vazio falha)
    tags="$(timeout -k 5 "${NET_T}" git ls-remote --tags "${url}" "refs/tags/${TAG_PREFIX}*" 2>/dev/null)" \
      || { echo "onion-describe: NÃO MEDIDO — ls-remote $(_why $?) na porta ${id} (${url})" >&2; return 3; }
    tags="$(awk '$2 !~ /\^\{\}$/ {sub("refs/tags/", "", $2); print $2}' <<< "${tags}")" \
      || { echo "onion-describe: NÃO MEDIDO — não separei as tags da porta ${id}" >&2; return 3; }
    [ -n "${tags}" ] || continue
    timeout -k 5 "${NET_T}" git -C "${d}" fetch -q --depth 1 --no-tags "${url}" "+refs/tags/${TAG_PREFIX}*:refs/tags/${TAG_PREFIX}*" >/dev/null 2>&1 \
      || { echo "onion-describe: NÃO MEDIDO — fetch das tags $(_why $?) na porta ${id}" >&2; return 3; }
    while IFS= read -r t; do
      [ -n "${t}" ] || continue
      [[ "${t#"${TAG_PREFIX}"}" =~ ${SEMVER_RE} ]] || continue   # onion-v-qualquer-coisa não é release da família
      ref="refs/tags/${t}^{commit}"
      st="$(git -C "${d}" show "${ref}:.claude/.onion-version" 2>/dev/null || true)"
      if [ -n "${st}" ]; then pin="$(_stamp_pin "${st}")"
      else
        prov="$(git -C "${d}" ls-tree -r --name-only "${ref}" -- plugins 2>/dev/null | grep '/\.claude-plugin/provenance\.json$' | LC_ALL=C sort | sed -n '1p' || true)"
        pin=""; [ -n "${prov}" ] && pin="$(git -C "${d}" show "${ref}:${prov}" 2>/dev/null | sed -n 's/.*"ref"[[:space:]]*:[[:space:]]*"\([0-9a-f]*\)".*/\1/p' | sed -n '1p')"
      fi
      [ -n "${pin}" ] || { echo "onion-describe: NÃO MEDIDO — a tag ${t} da porta ${id} não traz carimbo com pin" >&2; return 3; }
      full="$(_full "${pin}")" || full=""
      [ -n "${full}" ] || { echo "onion-describe: NÃO MEDIDO — o pin ${pin} da release ${t} (porta ${id}) não é commit deste core" >&2; return 3; }
      printf '%s\t%s\t%s\n' "${t#"${TAG_PREFIX}"}" "${full}" "${id}" >> "${WORK}/raw.tsv"
    done <<< "${tags}"
  done <<< "${doors}"
}

# Comum às duas leituras: raw.tsv (versão, pin40, origem) → releases.tsv.
_settle() {
  # número único da família: a mesma versão em pins diferentes é a invariante quebrada — não escolho uma
  local clash; clash="$(awk -F'\t' '{ if (($1 in p) && p[$1] != $2) print $1 " (" d[$1] "=" substr(p[$1],1,12) ", " $3 "=" substr($2,1,12) ")"; else { p[$1]=$2; d[$1]=$3 } }' "${WORK}/raw.tsv" | sed -n '1p')" \
    || { echo "onion-describe: NÃO MEDIDO — não conferi número repetido entre as releases" >&2; return 3; }
  [ -z "${clash}" ] || { echo "onion-describe: NÃO MEDIDO — a família tem ${TAG_PREFIX}${clash} em pins diferentes" >&2; return 3; }
  cut -f1,2 "${WORK}/raw.tsv" | LC_ALL=C sort -u | sort -t$'\t' -k1,1V > "${WORK}/releases.tsv"
}

_read_file() {
  [ -f "${RELEASES_FILE}" ] || { echo "onion-describe: NÃO MEDIDO — --releases ausente: ${RELEASES_FILE}" >&2; return 3; }
  [ -s "${RELEASES_FILE}" ] || { echo "onion-describe: NÃO MEDIDO — --releases vazio: ${RELEASES_FILE} (lista lida e sem release leva ao menos uma linha de comentário)" >&2; return 3; }
  : > "${WORK}/raw.tsv"
  local v p full
  while IFS=$'\t' read -r v p || [ -n "${v}" ]; do   # `|| -n`: a última linha sem quebra também conta
    case "${v}" in ''|'#'*) continue ;; esac
    [[ "${v}" =~ ${SEMVER_RE} ]] || { echo "onion-describe: NÃO MEDIDO — linha de --releases fora da forma X.Y.Z<TAB>pin: '${v}'" >&2; return 3; }
    full="$(_full "${p}")" || full=""
    [ -n "${full}" ] || { echo "onion-describe: NÃO MEDIDO — o pin '${p}' da release ${v} não é commit deste core" >&2; return 3; }
    printf '%s\t%s\t--releases\n' "${v}" "${full}" >> "${WORK}/raw.tsv"
  done < "${RELEASES_FILE}"
}

if [ -n "${RELEASES_FILE}" ]; then _read_file || exit 3; else _read_doors || exit 3; fi
_settle || exit 3

if [ "${EMIT_TSV}" -eq 1 ]; then cat "${WORK}/releases.tsv"; exit 0; fi

C="$(_full "${COMMIT}")"; crc=$?   # 1 = não existe aqui; outro rc (128: objeto corrompido) = não li
[ "${crc}" -le 1 ] || { echo "onion-describe: NÃO MEDIDO — o git não leu '${COMMIT}' no core (rc ${crc})" >&2; exit 3; }
[ -n "${C}" ] || { echo "onion-describe: '${COMMIT}' não é commit deste core (pin fora da história)" >&2; exit 4; }

best=""; best_pin=""
while IFS=$'\t' read -r v p; do
  [ -n "${v}" ] || continue
  # rc 1 sozinho não basta: com objeto faltando no meio da história o git sai 1 e só o stderr conta a falha
  git -C "${CORE}" merge-base --is-ancestor "${p}" "${C}" 2> "${WORK}/mb.err"; mb=$?
  if [ "${mb}" -gt 1 ] || [ -s "${WORK}/mb.err" ]; then
    echo "onion-describe: NÃO MEDIDO — a ancestralidade de ${p:0:12} (${v}) não se leu (rc ${mb}): $(head -n1 "${WORK}/mb.err")" >&2; exit 3
  fi
  [ "${mb}" -eq 0 ] || continue
  if [ -z "${best}" ] || [ "$(printf '%s\n%s\n' "${best}" "${v}" | sort -V | tail -n1)" = "${v}" ]; then
    best="${v}"; best_pin="${p}"
  fi
done < "${WORK}/releases.tsv"

if [ -z "${best}" ]; then
  echo "onion-describe: LACUNA — nenhuma release da família tem o pin ancestral de ${C:0:12} (sem número: não há release a nomear)" >&2
  exit 1
fi
n="$(git -C "${CORE}" rev-list --count "${best_pin}..${C}" 2>/dev/null)" || n=""
case "${n}" in ''|*[!0-9]*) echo "onion-describe: NÃO MEDIDO — rev-list falhou em ${best_pin:0:12}..${C:0:12}" >&2; exit 3 ;; esac
printf '%s%s-%s-g%s\n' "${TAG_PREFIX}" "${best}" "${n}" "${C:0:12}"
