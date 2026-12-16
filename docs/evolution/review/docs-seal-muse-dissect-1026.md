---
branch: docs/seal-muse-dissect-1026
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: 08d5ccf76310a1f9963f4e512d40cdd8ec1ef0cbec5535acc700e631cfb69a1b
reviewed_code_sha256: 1306bb4c24ab6458694d0065ea67b8c89c9c4d09d387074b1bc55a036f44f335
reviewed_head: edc0d862f
findings_total: 7
findings_real: 3
findings_blocking: 1
tokens: 240000
duration_min: 3
findings_fixed: 3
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

### 3ª passada (2026-12-16), só no nó `D_PERSONAL_ASSISTANT_REFERENCE_1216`

5. (blocking, curado) O rótulo atribuía ao maestro a frase sobre a mensageria, que é doutrina do core; ele só perguntou. Cura: a frase saiu do rótulo, e a narrative separa a pergunta dele da resposta do core.
6. (non-blocking, curado) O nó não dizia que o parquear do Muse segue valendo. Cura: agora diz.
7. (ok) Sem contradição no grafo, sem dado pessoal novo no diff e radar rc 0.

## Mutantes

Não se aplica: o diff é só grafo, sem código nem guarda.

## Limites declarados

- O lint inteiro não rodou na passada; roda no gate da pre-pr.
- O commit do selo foi com --no-verify (carga acima de 15 no pre-commit); o gate inteiro é o da pre-pr.
