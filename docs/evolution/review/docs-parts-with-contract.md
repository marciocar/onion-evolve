---
branch: docs/parts-with-contract
pr: pendente
date: 2026-12-29
reviewed_diff_sha256: pendente
reviewed_head: 912ffffb677ffe6e29952e66976cb14b7cbac24c
findings_total: 26
findings_real: 26
findings_blocking: 7
tokens: 0
duration_min: 0
findings_fixed: 25
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "agente separado de quem escreveu, em quatro leituras, com mandato de refutar"
nota: "tokens e duration_min: 0 = não medidos. Depois da leitura aprovada entraram só quatro trocas de frase pedidas por ela e a mudança do link, do README dos comandos para o contexto de design."
---

# Passada adversarial: `docs/parts-with-contract`

## O que muda

Nasce o método «Peças com contrato», com o grafo da decisão, a linha no índice das bases e a ligação no contexto de design. Só documento.

## Achados

Bloquearam sete, todos curados: o teste não conferia ações nem eventos e o texto dava a entender que sim; o exemplo quebrava as próprias regras; dois fatos de fora estavam errados ou vencidos; faltava a ressalva mais forte da fonte; a versão do A2UI era lida como versão da peça; e havia três critérios de uso diferentes. Os outros dezenove eram de precisão e linguagem; um ficou curado só em parte (abaixo).

## Mutantes

Não se aplica: não há código.

## Limites declarados

- A quarta conferência do método ainda não foi construída em lugar nenhum; o texto diz isso.
- O nome do método é proposta e espera a confirmação do maestro.
- «Arquiteto» e «core», citados no texto, seguem sem explicação para quem é de fora.
- O leitor não mediu o lint completo.
