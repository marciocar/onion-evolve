---
branch: feat/sac-1704-card-stage
pr: pendente
date: 2026-12-27
reviewed_diff_sha256: f63669676c6120c175846f37e38ba7a3fcf50398ee1da2ab1d13d804978f121b
reviewed_code_sha256: b6cc368b9e6ef1d0506625c540f92bd06b44db16ba7143157b95ea262109ff2b
reviewed_head: 8d2773c8b50d9f528d622c6224635130dc4016d3
findings_total: 8
findings_real: 8
findings_blocking: 2
tokens: 0
duration_min: 45
findings_fixed: 4
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada, com mandato de refutar, em três rodadas"
nota: "tokens: 0 = não medido. A última rodada APROVOU a árvore eb78c4c10; o código do produto deste head é idêntico. Depois dela houve rebase, a junção dos commits e a âncora de um mutante da bancada, medida: a cópia limpa passa e o mutante reprova."
---

# Passada adversarial: `feat/sac-1704-card-stage`

## O que muda

A lista única dos cards diz a etapa do ciclo que cada card deve (`stage`, `cycle_closed`), e a cena do operador ganha as entregas de hoje em `/api/work/deliveries`.

## Achados

1. **(blocking)** Entre a meia-noite de Brasília e o primeiro fetch do dia, o posto saía com zero «medido». Curado: sai `degraded`, com `total: null`.
2. **(blocking)** Um card podia levar a etapa de outro pelo `KG-<n>`, que cada armazém numera por si. Curado: o id próprio vem primeiro, e o local só vale no core.
3. O `KG-<n>` contradito pelo posto levava a etapa achada noutra casa. Curado: conta em `ambiguous`.
4. O contrato dizia que o campo «nunca é suposto» e, ao lado, declarava uma exceção. Curado.
5. Os quatro restantes estão em Limites.

## Mutantes

Cada regra nova tem o seu. Os quatro da última cura, e os dois do ajuste anterior, foram mortos também pela leitura isolada.

## Limites declarados

- O total de fora das entregas fica `null` enquanto algum posto não tem checkout nesta máquina. O total de cada posto medido sai.
- A pasta de ciclos segue link simbólico. Só sai um nome de etapa da lista fechada.
- A etapa gravada com valor vazio conta como aceita, como no próprio motor do ciclo.
- O ciclo corrido fora do core pelo id local de um card que já subiu some sem contar em `ambiguous`. Medido ao vivo: nenhum card nessa situação.
