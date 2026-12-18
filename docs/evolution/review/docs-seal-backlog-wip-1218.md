---
branch: docs/seal-backlog-wip-1218
pr: pendente
date: 2026-12-18
reviewed_diff_sha256: 07f4c722d227dd986677de41842bd636df4a3658adab2e847ff1bbfc8be6aa81
reviewed_code_sha256: dccf89019b09fcfb5d50cc440da6079cbf4f8a7d7bc4897784e95966c053cc29
reviewed_head: 07b6b0f11
findings_total: 3
findings_real: 2
findings_blocking: 0
tokens: 86806
duration_min: 1
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado (agente novo, sonnet, só leitura em mktemp)
nota: "selo de decisão do maestro; um achado era falso alarme por falta de texto no brief"
---

# Passada adversarial: `docs/seal-backlog-wip-1218`

## O que muda

Um nó novo, D_BACKLOG_WIP_OPTION_DRAWER_1218, em docs/onion/graph/rito-task-manager-2026-09.kg.yaml, gravado pelo
kg-decide-seal.sh com a resposta do maestro às três perguntas do /meta:decide de 18/12 sobre a pesquisa KG-77 da
curadoria. Destino mechanism, guarda a construir KG-98.

## Achados

1. (non-blocking, falso alarme) O label diz «descartar só o descartável por desenho» e o refutador não achou a
   frase no brief. Ela está na descrição da opção escolhida, «Medir e limitar»: «Descartar só o que nasce
   descartável: pesquisa e exploração». O brief do refutador resumiu a opção sem essa frase; o selo está fiel.
2. (non-blocking) A aresta é TRACES_TO para D_BACKLOG_INFLOW_BRAKE_1217; DEPENDS_ON diria melhor que o limite se
   apoia no freio. TRACES_TO é o tipo que o selador grava com --link e o mais usado no arquivo.
3. (non-blocking) KG-98 ainda não aparece em grafo do repo: é card local do kg, e a guarda está a construir.

Radar --integrity --schema rc 0 na cópia, 33 nós e 33 arestas.

## Mutantes

Não se aplica: o PR não traz código, só o nó do selo.

## Limites declarados

- A aresta fica TRACES_TO, como o selador grava; trocar o tipo seria edição à mão do grafo.
- A guarda KG-98 não existe ainda; o selo declara mechanism com guarda a construir.
