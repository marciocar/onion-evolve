# STATE — sac-1732-refusal-needs-comment

## Objective
O fim de turno só aceita a recusa com prazo quando o motivo também está no card (SAC-1732).

## Constraints
- Comentário sem recusa e agente aberto continuam valendo como antes.
- PR de guarda: o merge espera a palavra do maestro.

## Map
- context.md → critérios, limites e fase
- task-manager → main: SAC-1732 · provider: linear

## NEXT
phase: 1
phase_title: Recusa só fecha o turno com o motivo no card
status: in_progress
next_action: "Rodar a família inteira com a carga baixa, depois leitor isolado, resíduo e PR"
blocked_by: none
files_in_flight: []
validate_with: "bash .claude/validation/lint-selftest.sh --families baton_stop_guard"
last_checkpoint: 2026-12-29T12:49Z
