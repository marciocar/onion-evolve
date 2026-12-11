# kg-gate-excludes.sh — os --exclude do gate do contrato KG-SSOT, numa fonte só (sourced, não executa).
#
# Por que existe (2026-12-11, SAC-1094): o pre-commit passou a julgar a REGRA 52 pelo `kg_gate.py --staged`, e o
# corpus que ele lê tem de ser o MESMO do gate do contrato que grava a base (.kg-ssot/gate/) com estes --exclude.
# Duas cópias da lista divergiriam em silêncio: um grafo fora do corpus num lado e dentro no outro.
# Quem lê esta lista: .claude/validation/kg-radar-integrity.sh (modo --staged) e o script do gate do CI (core-only).
#
# FORA DO CORPUS, explícito (política selada pelo maestro, 2026-10-08): propostas arquivadas do kg-inbox são
# história. Mudou a lista? Regrave a base do gate com os mesmos --exclude (kg_gate.py --update).
# shellcheck disable=SC2034  # lida por quem faz o source
KG_GATE_EXCLUDES=(
  'docs/evolution/kg-inbox/_rejected/*'
  'docs/evolution/kg-inbox/_sealed/*'
)
