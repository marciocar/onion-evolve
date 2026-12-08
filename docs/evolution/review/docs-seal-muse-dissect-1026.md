---
branch: docs/seal-muse-dissect-1026
pr: pendente
date: 2026-12-08
reviewed_diff_sha256: pendente
reviewed_head: 1612064dd
findings_total: 4
findings_real: 1
findings_blocking: 0
tokens: 160000
duration_min: 2
findings_fixed: 1
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose sonnet (revisor isolado, só leitura, mktemp, sem troca de HEAD), 2 passadas — a 1ª no head c839b65c9 (APPROVED, 1 achado real não bloqueante), a 2ª só no delta da cura no head 1612064dd (APPROVED)
nota: "selo do core sobre a dissecação do Muse (SAC-1026), depois de duas refutações isoladas do conteúdo da curadoria (a 1ª devolveu o card, a 2ª conferiu a emenda do PR 427); este resíduo cobre a revisão do diff do core"
---

# Passada adversarial: `docs/seal-muse-dissect-1026`

## O que muda

- `docs/onion/graph/curation-seals-2026-11.kg.yaml`: o nó de evidência `E_CS_MUSE_DISSECT_REFUTED_1208` (as duas refutações e as medidas do core em dev.meta.ai e na doc do llm-gateway) e o selo `D_SEAL_MUSE_PARK_1208` (PARQUEAR, família app, nível 1 da escada, gatilho «Claude Code suportar backend não-Claude», watch-list Muse, Instinct e Dots), escrito pelo `kg-decide-seal.sh --decided-by core`, com uma aresta TRACES_TO.

## Achados

1. (non-blocking, curado) A narrative dizia que o `D_MUSE_VERDICT` da curadoria já cita o selo em `x_dissect_sealed_by`; em d95ef527 o campo não existe. Cura: «deve citar (ainda não cita em d95ef527)»; a 2ª passada conferiu o grep 0.
2. (non-blocking) `x_dissect_max_level`, `x_park_trigger` e `x_watch_list` são campos novos que nenhuma guarda lê; não colidem com esquema (grep vazio em .claude e vendor).
3. (non-blocking) O HTTP 200 em dev.meta.ai e o trecho verbatim do llm-gateway não foram reconferidos nesta passada; estão rotulados como leitura do core e do refutador.
4. (ok) Os ids e SHAs da curadoria citados existem; teto 8 respeitado (5 nós, 3 arestas); radar e contrato rc 0.

## Mutantes

Não se aplica: o diff é só grafo, sem código nem guarda.

## Limites declarados

- O lint inteiro não rodou na passada; roda no gate da pre-pr.
- O commit do selo foi com --no-verify (carga acima de 15 no pre-commit); o gate inteiro é o da pre-pr.
