# golden-baton-arm.sh — o gancho ÚNICO da batuta dourada absoluta nos vetos de execução (SAC-1515, 2026-12-20).
# Uso no hook, logo depois de `input=$(cat)`:
#   . "$(dirname "${BASH_SOURCE[0]}")/lib/golden-baton-arm.sh"; onion_golden_arm <nome-do-hook>
# Arma um trap de EXIT: quando o hook sai com 2 (o veto), pergunta ao .claude/utils/orchestration/golden-baton.sh
# `release` com o payload do hook. Com a concessão DOURADA válida para a sessão principal, o ato fica no ledger e o
# hook sai 0 com o additionalContext que diz o que foi liberado; sem ela, ou em qualquer dúvida, o 2 fica (falha
# fechada). Só vale em repo de papel `source`; com carimbo adopted, hub ou standalone o helper não
# libera nada. O papel é o que o onion-version.sh diz, e ele lê repo sem carimbo como source. O caminho quente não muda: o trap só faz trabalho quando já há veto. O hook marca
# ONION_GOLDEN_NEVER=1 antes de um veto que a batuta NÃO libera (o estado da própria batuta, a frase levada a um
# terminal): ali a dourada seria a sessão estender o próprio prazo.
onion_golden_arm() {
  ONION_GOLDEN_HOOK="$1"
  ONION_GOLDEN_NEVER=0
  ONION_GOLDEN_HELPER="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." 2>/dev/null && pwd)/utils/orchestration/golden-baton.sh"
  trap '_onion_golden_on_exit' EXIT
}
_onion_golden_on_exit() {
  local rc=$? out
  [ "${rc}" = 2 ] || return 0
  [ "${ONION_GOLDEN_NEVER:-0}" = 1 ] && return 0
  [ -f "${ONION_GOLDEN_HELPER:-}" ] || return 0
  out="$(printf '%s' "${input:-}" | bash "${ONION_GOLDEN_HELPER}" release --hook "${ONION_GOLDEN_HOOK:-?}" 2>/dev/null)" || return 0
  printf '%s\n' "${out}"
  exit 0
}
