#!/usr/bin/env bash
# =============================================================================
# adopter-versions.sh — o MEDIDOR de versão por adotante (core-only, SAC-1285).
#
# Pedido do maestro em 2026-12-15: «precisamos versionar o Onion para saber a versao que o adotante esta
# usando». Para cada membro do `members.yaml` que NÃO é porta nem a fonte e tem checkout local com carimbo,
# lista: adotante · papel · versão do carimbo · versão derivada AGORA · commits atrás da origin/<integração>
# · pin · data do pin · data do último carimbo.
#
# AS DUAS COLUNAS DE VERSÃO (e por que não é uma):
#   carimbo   o `version:` que o /meta:adopt gravou no dia do carimbo (write-stamp.sh --derive-version). Pode faltar:
#             adotante carimbado antes do SAC-1285, ou carimbo sem release ancestral (lacuna).
#   agora     a mesma derivação (ops/onion-describe.sh) contra as releases de HOJE. Difere do carimbo quando
#             uma release nova ganhou pin entre a âncora antiga e o pin do adotante.
# Nenhuma das duas decide nada: é EXIBIÇÃO (C_VERSAO_NUNCA_E_GUARDA). Quem decide é o pin.
#
# O QUE LÊ: o registro de origin/<integração> do core (o mesmo critério do motor de publicação; `--members`
# só para a bancada), o `.claude/.onion-version` do DISCO de cada checkout (só leitura; nada de fetch no repo
# alheio, então "disco" é o que a sessão do adotante vê, não necessariamente o origin dele), e as releases
# da família pela rede UMA vez (`onion-describe.sh --releases-tsv`).
# TETO DECLARADO: «atrás» conta TODOS os commits do core entre o pin e a ponta, não só os da superfície que
# viaja para o papel do adotante (o `door-staleness-check.sh --count` filtra por superfície; aqui não). Mede a
# distância de história, superestima a de conteúdo.
#
# Uso: adopter-versions.sh [--tsv] [--core DIR] [--members FILE] [--releases FILE]
#   --tsv            id · kind · papel · versão_carimbo · versão_agora · atrás · pin · data_pin · carimbado_em
#   --releases FILE  lista X.Y.Z<TAB>pin já lida (bancada); default: lê as portas pela rede
# O carimbo do adotante é DADO de outro repo: pin que não é hex e versão fora da forma longa saem como
# `inválido`, e papel ou data com caractere fora do esperado também. Versão bem formada que nomeia outro commit sai
# como `de-outro-pin`, e sem pin para conferir, como `não-conferida` (nada cru vai ao terminal nem desloca coluna do TSV).
# rc: 0 medido · 2 uso · 3 NÃO MEDIDO (registro, ponta ou releases ilegíveis, ou qualquer linha NÃO MEDIDA: a
#     tabela sai, e o rc diz que ela não está inteira — "não li" nunca é "em dia").
# FRONTEIRA (decisão da sessão coordenadora do core, 2026-12-15): o alvo é o adotante real e a adoção normal, e nesses a
# resposta errada com rc 0 é defeito. Repositório git corrompido, permissão de arquivo quebrada e ferramenta do
# sistema quebrada (git, python3) ficam FORA do alvo: os casos a6, a9 a a9c e a12 a a14 cobrem os que já se acharam,
# sem promessa de cobrir todos.
# Bancada: run_adopter_versions_selftests (lint-selftest.sh). Sem LLM.
# =============================================================================
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CORE="$(cd "${HERE}/.." && pwd)"
FMT=table; MEMBERS_OVERRIDE=""; RELEASES_FILE=""
while [ $# -gt 0 ]; do
  case "$1" in --core|--members|--releases) [ $# -ge 2 ] || { echo "adopter-versions: $1 exige um valor" >&2; exit 2; } ;; esac
  case "$1" in
    --tsv)      FMT=tsv; shift ;;
    --core)     CORE="${2:-}"; shift 2 ;;
    --members)  MEMBERS_OVERRIDE="${2:-}"; shift 2 ;;
    --releases) RELEASES_FILE="${2:-}"; shift 2 ;;
    -h|--help)  sed -n '2,/^# =====/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)          echo "adopter-versions: argumento desconhecido: $1" >&2; exit 2 ;;
  esac
done
DESCRIBE="${HERE}/onion-describe.sh"; SCAN="${CORE}/.claude/validation/door-leak-scan.sh"
[ -f "${DESCRIBE}" ] && [ -f "${SCAN}" ] || { echo "adopter-versions: falta ${DESCRIBE} ou ${SCAN}" >&2; exit 3; }
WORK="$(mktemp -d)" || exit 3
trap 'rm -rf "${WORK}"' EXIT

integ="$(bash "${CORE}/.claude/validation/resolve-integration-branch.sh" "${CORE}" 2>/dev/null || true)"; integ="${integ:-main}"
tip="origin/${integ}"
git -C "${CORE}" rev-parse --verify --quiet "${tip}^{commit}" >/dev/null \
  || { echo "adopter-versions: NÃO MEDIDO — não resolvi ${tip} no core" >&2; exit 3; }
[ "$(git -C "${CORE}" rev-parse --is-shallow-repository 2>/dev/null)" = false ] \
  || { echo "adopter-versions: NÃO MEDIDO — core raso ou ilegível: contar commits pede a história inteira" >&2; exit 3; }
# objeto apagado ou pacote sem permissão também dá rc 1 no rev-parse, igual a "não existe": antes de aceitar um «fora da
# história», a história da ponta tem de se ler inteira (sem o commit-graph, que responderia sem abrir os objetos)
git -C "${CORE}" -c core.commitGraph=false rev-list --count "${tip}" >/dev/null 2>&1 \
  || { echo "adopter-versions: NÃO MEDIDO — a história de ${tip} não se lê inteira (objeto ausente, ilegível ou corrompido)" >&2; exit 3; }
if [ -n "${MEMBERS_OVERRIDE}" ]; then
  members="${MEMBERS_OVERRIDE}"; [ -f "${members}" ] || { echo "adopter-versions: registro ausente: ${members}" >&2; exit 3; }
else
  members="${WORK}/members.yaml"
  git -C "${CORE}" show "${tip}:docs/evolution/federation/members.yaml" > "${members}" 2>/dev/null && [ -s "${members}" ] \
    || { echo "adopter-versions: NÃO MEDIDO — não li o members.yaml de ${tip}" >&2; exit 3; }
fi

# releases: lidas UMA vez; ilegíveis = coluna «agora» NÃO MEDIDA (e rc 3 no fim), nunca "sem release"
rel_ok=1; rel_err=""
if [ -n "${RELEASES_FILE}" ]; then cp "${RELEASES_FILE}" "${WORK}/rel.tsv" 2>/dev/null || { rel_ok=0; rel_err="--releases ilegível"; }
else
  _da=(--core "${CORE}"); [ -n "${MEMBERS_OVERRIDE}" ] && _da+=(--members "${members}")
  printf '# releases lidas das portas\n' > "${WORK}/rel.tsv"   # lida e sem release ≠ arquivo vazio (não lida)
  bash "${DESCRIBE}" "${_da[@]}" --releases-tsv >> "${WORK}/rel.tsv" 2> "${WORK}/rel.err" || { rel_ok=0; rel_err="$(tail -n1 "${WORK}/rel.err")"; }
fi

_sf() { grep -m1 "^$2:" "$1" 2>/dev/null | sed "s/^$2:[[:space:]]*//; s/[[:space:]]*#.*\$//; s/[[:space:]]*\$//" || true; }
# o caminho do carimbo, dito por PALAVRA no stdout: regular · ausente · inverificavel (pasta que não se atravessa, ou
# carimbo que não é arquivo). O `[ -f ]` do shell responde «não» aos dois últimos, e rc não serve: 1 é o rc genérico de
# falha do python e do shell, e "não existe" com rc 1 sumia com todos os adotantes. A leitura quem julga é a cópia.
_stamp_state() {
  python3 -I - "$1" <<'PY_STATE'
import os, stat, sys
p = sys.argv[1]
try:
    s = os.stat(p)
except (FileNotFoundError, NotADirectoryError):
    print("inverificavel" if os.path.islink(p) else "ausente")
except OSError:
    print("inverificavel")
else:
    print("regular" if stat.S_ISREG(s.st_mode) else "inverificavel")
PY_STATE
}
_plain() { local LC_ALL=C; [[ -z "$1" || "$1" =~ ^[A-Za-z0-9._:+\ -]{1,40}$ ]] && printf '%s' "$1" || printf 'inválido'; }
_cell() { [ -n "$1" ] && printf '%s' "$1" || printf '—'; }

# o registro em TSV: vazio (o parser falhou ou o arquivo não é registro) é NÃO MEDIDO, nunca "nenhum adotante"
if ! bash "${SCAN}" --members "${members}" --emit-members-tsv > "${WORK}/members.tsv" 2> "${WORK}/scan.err" || [ ! -s "${WORK}/members.tsv" ]; then
  echo "adopter-versions: NÃO MEDIDO — o registro não rendeu membro nenhum ($(tail -n1 "${WORK}/scan.err" 2>/dev/null))" >&2; exit 3
fi
: > "${WORK}/rows.tsv"; skipped=""; unmeasured=0
# o parser do registro corta o valor no primeiro espaço: o caminho cortado pareceria "sem checkout"
lps="$(grep -vE '^[[:space:]]+local_path:[[:space:]]*n/a([[:space:]]|$)' "${members}")"; [ $? -le 1 ] \
  || { echo "adopter-versions: NÃO MEDIDO — não li os local_path do registro" >&2; exit 3; }
grep -qE '^[[:space:]]+local_path:[[:space:]]*[^#[:space:]][^#]*[^#[:space:]][[:space:]]+[^#[:space:]]' <<< "${lps}"; lrc=$?
[ "${lrc}" -le 1 ] || { echo "adopter-versions: NÃO MEDIDO — não conferi os local_path do registro" >&2; exit 3; }
if [ "${lrc}" -eq 0 ]; then
  echo "adopter-versions: NÃO MEDIDO — há local_path com espaço no registro, que o parser corta" >&2; unmeasured=1
fi
while IFS=$'\037' read -r id kind role remote pin lp; do
  [ -n "${id}" ] || continue
  case "${kind}" in door|source) continue ;; esac
  st="${lp}/.claude/.onion-version"
  if [ -z "${lp}" ] || [ "${lp}" = "n/a" ]; then skipped="${skipped} ${id}"; continue; fi
  sst="$(_stamp_state "${st}" 2>/dev/null)"
  if [ "${sst}" = ausente ]; then skipped="${skipped} ${id}"; continue; fi
  # lê UMA vez, para uma cópia: erro de leitura no meio (disco) não pode virar "campo ausente", e os campos são do mesmo dia
  [ "${sst}" != regular ] || cp -f "${st}" "${WORK}/stamp" 2>/dev/null || sst=ilegivel
  # carimbo que não pude verificar não é "sem pin" nem "sem checkout" (python que falha não diz palavra nenhuma e cai aqui)
  if [ "${sst}" != regular ]; then
    unmeasured=$((unmeasured + 1))
    printf '%s\t%s\t—\tNÃO-MEDIDO\tNÃO-MEDIDO\tNÃO-MEDIDO\t—\t—\t—\n' "${id}" "${kind}" >> "${WORK}/rows.tsv"; continue
  fi
  st="${WORK}/stamp"
  spin="$(_sf "${st}" source_commit)"; [ -n "${spin}" ] || spin="$(_sf "${st}" onion_version)"
  srole="$(_plain "$(_sf "${st}" role)")"; sver="$(_sf "${st}" version)"
  [[ -z "${sver}" || "${sver}" =~ ^onion-v[0-9]+\.[0-9]+\.[0-9]+-[0-9]+-g[0-9a-f]{12,40}$ ]] || sver="inválido"
  [[ "${spin}" =~ ^[0-9a-f]{7,40}$ || "${sver}" != onion-v* ]] || sver="não-conferida"
  case "${sver}" in onion-v*) case "${sver##*-g}" in "${spin}"*) : ;; *) case "${spin}" in "${sver##*-g}"*) : ;; *) sver="de-outro-pin" ;; esac ;; esac ;; esac
  sdate="$(_plain "$(_sf "${st}" source_commit_date)")"
  stamped="$(_sf "${st}" updated_at)"; [ -n "${stamped}" ] || stamped="$(_sf "${st}" adopted_at)"
  stamped="$(_plain "${stamped}")"
  behind="—"; now="—"
  if [ -z "${spin}" ]; then behind="sem-pin"; now="sem-pin"
  elif ! [[ "${spin}" =~ ^[0-9a-f]{7,40}$ ]]; then spin="inválido"; behind="pin-inválido"; now="pin-inválido"   # um nome de ref resolveria no core
  elif git -C "${CORE}" rev-parse --verify --quiet "${spin}^{commit}" >/dev/null 2>&1; prc=$?; [ "${prc}" -gt 1 ]; then
    behind="NÃO-MEDIDO"; now="NÃO-MEDIDO"   # 128: o objeto está lá e não se lê (corrompido); só rc 1 é "não existe"
  elif [ "${prc}" -eq 1 ]; then
    behind="pin-fora-da-história"; now="pin-fora-da-história"
  else
    behind="$(git -C "${CORE}" rev-list --count "${spin}..${tip}" 2>/dev/null || echo "NÃO-MEDIDO")"
    if [ "${rel_ok}" -eq 1 ]; then
      now="$(bash "${DESCRIBE}" --core "${CORE}" --releases "${WORK}/rel.tsv" "${spin}" 2>"${WORK}/od.err")"; rc=$?
      # rc 1 é o rc genérico do shell: só é lacuna se o derivador disse LACUNA
      [ "${rc}" -ne 1 ] || grep -q 'LACUNA' "${WORK}/od.err" || rc=3
      case "${rc}" in 0) : ;; 1) now="lacuna" ;; 4) now="pin-fora-da-história" ;; *) now="NÃO-MEDIDO" ;; esac
    else now="NÃO-MEDIDO"; fi
  fi
  case "${now}|${behind}" in *NÃO-MEDIDO*) unmeasured=$((unmeasured + 1)) ;; esac
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "${id}" "${kind}" "$(_cell "${srole}")" "$(_cell "${sver}")" "${now}" \
    "${behind}" "$(_cell "${spin:0:12}")" "$(_cell "${sdate}")" "$(_cell "${stamped}")" >> "${WORK}/rows.tsv"
done < "${WORK}/members.tsv"

# os mais atrás primeiro; o que não é número (pin fora, sem pin) vai para o fim
sorted="$(awk -F'\t' 'BEGIN{OFS="\t"} {k = ($6 ~ /^[0-9]+$/) ? $6 : -1; print k, $0}' "${WORK}/rows.tsv" | LC_ALL=C sort -t$'\t' -k1,1nr -k2,2 | cut -f2-)" \
  || { echo "adopter-versions: NÃO MEDIDO — não ordenei a tabela" >&2; exit 3; }

if [ "${FMT}" = tsv ]; then
  printf 'id\tkind\tpapel\tversao_carimbo\tversao_agora\tatras\tpin\tdata_pin\tcarimbado_em\n'
  [ -n "${sorted}" ] && printf '%s\n' "${sorted}"
  [ -n "${skipped}" ] && echo "adopter-versions: sem checkout local com carimbo (fora da tabela):${skipped}" >&2
else
  printf '══ versão por adotante — carimbo do disco × %s (%s)\n' "${tip}" "$(git -C "${CORE}" rev-parse --short=12 "${tip}")"
  printf '%-28s %-10s %-26s %-30s %7s  %-12s %-10s %s\n' "adotante" "papel" "versão (carimbo)" "versão (agora)" "atrás" "pin" "data pin" "carimbado"
  while IFS=$'\t' read -r id kind role sver now behind pin sdate stamped; do
    [ -n "${id}" ] || continue
    printf '%-28s %-10s %-26s %-30s %7s  %-12s %-10s %s\n' "${id}" "${role}" "${sver}" "${now}" "${behind}" "${pin}" "${sdate}" "${stamped}"
  done <<< "${sorted}"
  echo
  echo "  versão (carimbo) = o version: gravado pelo /meta:adopt (— = carimbo anterior ao SAC-1285 ou lacuna)."
  echo "  versão (agora)   = ops/onion-describe.sh contra as releases das portas hoje; lacuna = nenhuma release com pin ancestral."
  echo "  atrás            = commits de ${tip} que o pin não tem (história inteira, não só a superfície do papel)."
  echo "  É EXIBIÇÃO: nenhuma guarda decide pela versão — quem decide é o pin."
  [ -n "${skipped}" ] && echo "  sem checkout local com carimbo (não medidos):${skipped}"
fi
if [ "${rel_ok}" -ne 1 ]; then
  echo "adopter-versions: releases NÃO MEDIDAS — ${rel_err}" >&2; exit 3
fi
if [ "${unmeasured}" -gt 0 ]; then
  echo "adopter-versions: ${unmeasured} linha(s) NÃO MEDIDA(s) — não li não é em dia" >&2; exit 3
fi
exit 0
