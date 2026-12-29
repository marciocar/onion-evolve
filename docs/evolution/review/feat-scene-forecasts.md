---
branch: feat/scene-forecasts
pr: pendente
date: 2026-12-28
reviewed_diff_sha256: 16297738909b512f92a40df901126b5a36231168e1b6a5d70a55711900ec9715
reviewed_code_sha256: fb03a5862125358a2e0476fe74c5f99ff879ab0349339fecd6ac8c51e3b6d37a
reviewed_head: c21ac1d65b661bc9c59e646b0f55ddb4a2fdb94f
findings_total: 11
findings_real: 11
findings_blocking: 2
tokens: 0
duration_min: 0
findings_fixed: 8
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada, com mandato de refutar, em três rodadas"
nota: "tokens e duration_min: 0 = não medidos."
---

# Passada adversarial: `feat/scene-forecasts`

## O que muda

As previsões de entrega dadas ao maestro ganham um registro local, só de acréscimo, e a cena do operador as publica em `/api/work/forecasts`. Trocar uma previsão exige o motivo.

## Achados

1. **(blocking)** Uma linha com `op` que não é texto derrubava a leitura, a rota e a gravação. Curado: ela conta como ilegível.
2. **(blocking)** O mutante do ano antigo sobrevivia no Python 3.15, onde o `strftime` já completa os zeros. Curado: a mutação erra em qualquer versão.
3. Curados sem bloquear: pedido recusado que criava o registro, texto com caractere invisível, permissão da pasta, piso do `from`, casos que faltavam e a pasta padrão que é um link.

Foram 286 combinações de tipo errado nos campos, sem nenhum estouro.

## Mutantes

São 54, com os dois da rota, e todos morrem. A família `scene_forecasts` deu 56 passaram e 0 falhas no Python 3.15.2.

## Limites declarados

- Um texto como «rota /media/fotos do site» é recusado por parecer caminho de máquina; o motivo aparece, e basta reescrever.
- O `from` não aceita mais de um dia antes da hora em que a previsão é dada.
- Falta um caso para a recusa com o registro existente e vazio.
