---
branch: docs/seal-vikunja-deploy-1215
pr: 1899
date: 2026-12-15
reviewed_diff_sha256: a8e2f77afc8ed2f6d6a66b3311642321f7a3d43135e87b247f2e04fbf02703f8
reviewed_code_sha256: cf65b3fe9aa8a2864d0e144cb58699f74900d15add1c56a00fa42a642413720c
reviewed_head: 7598b5497
findings_total: 2
findings_real: 2
findings_blocking: 0
tokens: 77540
duration_min: 1
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: refuter-isolated-1899
nota: "passada isolada por agente separado, só leitura, radar --integrity --schema rc 0 numa cópia em mktemp"
---

# Passada adversarial: `docs/seal-vikunja-deploy-1215`

## O que muda

Um nó novo, D_VIKUNJA_DEPLOY_DELEGATED_TO_VPSOPS_1215, em docs/onion/graph/tm-kg-provider-2026-12.kg.yaml, selado pelo kg-decide-seal.sh com a decisão do maestro de 15/12: o deploy do Vikunja é da sessão vps-ops, só esse serviço; segredo, DNS e Caddy seguem com ele. Aresta TRACES_TO para D_TRACKER_WINDOW_VIKUNJA_THEN_SCENE_1214.

## Achados

1. (non-blocking) A procedência cita «PR #94 da vps-ops» sem dizer o repo.
2. (non-blocking) Falta aresta para C_VIKUNJA_DEPLOY_BLOCKED_ON_CPU_DISK: a delegação não tira a restrição de CPU e disco.

## Mutantes

Não se aplica: o PR não tem código, só um nó selado pelo gerador.

## Limites declarados

- O achado 1 fica como limite: o PR #94 é do repo da vps-ops (onion-vps-ops), dito aqui.
- O achado 2 fica como limite: a restrição de CPU e disco segue valendo e está no próprio nó C_VIKUNJA_DEPLOY_BLOCKED_ON_CPU_DISK; a aresta entra no próximo toque do grafo.
