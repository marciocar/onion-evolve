#!/usr/bin/env bash
# residue-reseal.sh — converte o selo do resíduo da REGRA 56 da fórmula ANTIGA do hash de código para a NOVA, com a
# prova no próprio resíduo (core-only; SAC-651, 2026-12-02).
#
# Uso: bash ops/residue-reseal.sh [--check] [<resíduo>]
#   <resíduo>  default: docs/evolution/review/<branch atual com / → ->.md
#   --check    só diz o que faria (nada é escrito)
#
# POR QUE EXISTE: o #1812 trocou a fórmula do onion_codehash (patch-id com contexto → só as linhas +/−). Um resíduo
# selado na forma antiga continuava valendo só enquanto a forma antiga do código de agora batesse, e ela muda no rebase
# seguinte. O recálculo foi feito à mão em três PRs (#1791, #1802, #1811). A decisão mora na lib
# (onion_r56_reseal_legacy em .claude/validation/onion-regen-lib.sh), a mesma que o pre-commit e o ops/pr-finalize.sh
# usam: grava a forma nova SÓ se a antiga reproduz o selo gravado, e acrescenta a prova no corpo do resíduo.
# Rode ANTES do rebase: depois dele o contexto mudou e a forma antiga não prova mais nada.
#
# Saída: 0 = convertido (o resíduo fica stageado) ou --check que converteria · 1 = recusa (o código mudou depois da
# revisão, ou não há selo) · 2 = nada a fazer (o selo já está na fórmula nova) · 3 = uso.
set -uo pipefail
CHECK=0; RES=""
while [ $# -gt 0 ]; do
  case "$1" in
    --check) CHECK=1 ;;
    -h|--help) sed -n '/^# Uso:/,/^set -uo/p' "${BASH_SOURCE[0]}" | sed '$d;s/^# \{0,1\}//'; exit 0 ;;
    -*) echo "residue-reseal: flag desconhecida: $1" >&2; exit 3 ;;
    *) [ -z "${RES}" ] || { echo "residue-reseal: um resíduo só" >&2; exit 3; }; RES="$1" ;;
  esac
  shift
done
ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "residue-reseal: fora de um repositório git" >&2; exit 3; }
cd "${ROOT}" || exit 3
if [ -z "${RES}" ]; then
  BR="$(git branch --show-current)"; [ -n "${BR}" ] || { echo "residue-reseal: HEAD destacado — nomeie o resíduo" >&2; exit 3; }
  RES="docs/evolution/review/$(printf '%s' "${BR}" | tr / -).md"
fi
[ -f "${RES}" ] || { echo "residue-reseal: resíduo ausente: ${RES}" >&2; exit 3; }
LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.claude/validation/onion-regen-lib.sh"
[ -r "${LIB}" ] || { echo "residue-reseal: lib ausente (${LIB})" >&2; exit 3; }
# shellcheck source=/dev/null
. "${LIB}"
if [ "${CHECK}" = 1 ]; then
  t="$(mktemp)"; trap 'rm -f "${t}"' EXIT
  cp "${RES}" "${t}"
  out="$(onion_r56_reseal_legacy "${t}" "${RES}")"; rc=$?
  case "${rc}" in
    0) echo "residue-reseal --check: converteria ${RES} —"; diff "${RES}" "${t}" | sed -n 's/^> /  + /p' ;;
    *) echo "residue-reseal --check: ${out}" ;;
  esac
  exit "${rc}"
fi
out="$(onion_r56_reseal_legacy "${RES}" "${RES}")"; rc=$?
if [ "${rc}" = 0 ]; then
  git add -- "${RES}" || { echo "residue-reseal: convertido, mas não stageei ${RES}" >&2; exit 1; }
  echo "residue-reseal: ${RES} convertido para a fórmula nova, com a prova no corpo (stageado; commite junto do próximo passo)"
else
  echo "residue-reseal: ${out}"
fi
exit "${rc}"
