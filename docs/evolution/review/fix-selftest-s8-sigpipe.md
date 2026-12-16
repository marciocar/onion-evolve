---
branch: fix/selftest-s8-sigpipe
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: ecde7f7cb1ee935e083580caeaf2a2aff83262879d0618e4dddc982bace31396
reviewed_code_sha256: 91d13d07fd95fd46040333c5ddc6da5f348d926e8b8d318540bb46000ba9ee69
reviewed_head: 200058f2f15ab97242ed23352d309d3a5949cd50
findings_total: 2
findings_real: 2
findings_blocking: 0
tokens: 0
duration_min: 12
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: revisor isolado, aberto pelo core, 1 passada em 200058f2f
nota: "tokens não medido; 2 achados reais não bloqueantes, 0 corrigidos neste PR"
---

# Passada adversarial: `fix/selftest-s8-sigpipe`

## O que muda

Leitor que sai cedo, ligado por pipe a um produtor de mais de 4096 bytes, levava SIGPIPE ao produtor de vez em quando, e o
rc 141 sob `pipefail` matava o worker da bancada (SAC-1338). O caso (s8) de `adopt_update_source` passa a usar um `awk`
só; 7 atribuições da mesma forma em `kg_coverage` e `kg_born_marker` passam a here-string.

## Achados

1. (non-blocking) A mesma forma segue em outras linhas do arquivo. Vai para a frente das intermitências (SAC-1128).
2. (non-blocking, anterior ao delta) O caso do baseline de `kg_coverage` compara só `h2` com `h0` e passa com o HARD preso
   em 0; o caso P1 vizinho reprova nessa situação.

Contra-prova do revisor no trecho do (s8): 24 (C.UTF-8) e 31 (C) falhas em 3000 antes, 0 e 0 depois.

## Mutantes

Nenhum caso novo: o (s8) e os casos por delta já existiam e seguem verdes (42 casos nas três famílias). A prova é por
repetição: (s8) 22 falhas em 3000 antes, 0 em 3000 depois; total SOFT 1 em 9000 antes, 0 em 3000 depois; total HARD 0 em
6000 antes, 0 em 3000 depois. O bloco extraído pelo (s8) é idêntico byte a byte.

## Limites declarados

- Sem guarda que impeça a forma de voltar; a mesma forma segue em outras linhas do arquivo (SAC-1128).
- A varredura do `lint-selftest.sh` foi por texto (96 atribuições e 25 funções) e mediu 13 famílias; as outras 41 não foram
  medidas. A lista está no SAC-1338.
- Nas 7 atribuições, só a leitura do total SOFT falhou de fato; as de HARD foram curadas por terem a mesma forma e tamanho.
- As etapas do ciclo de `refine` a `task-check` foram registradas depois da cura: o ciclo abriu no caminho leve e o gate do
  pre-pr pediu o completo. Elas documentam o trabalho; não o guiaram.
- Os quatro revisores de branch do `/engineer:pre-pr` não rodaram, por decisão do core: o delta tem 19 linhas, só de
  bancada, e a passada isolada reproduziu a falha e a cura por conta própria.
