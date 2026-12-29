---
branch: docs/parts-with-contract
pr: pendente
date: 2026-12-29
reviewed_diff_sha256: 1c8cf875f620c62c4a52fc5c7d441aeaa9bbf28aed6d96dca8d01b22007561df
reviewed_code_sha256: c6ec6053073def7a1943231da45955b33039e47061636d43e3f8d604ee97d468
reviewed_head: d546e00d1734e960ca7f1be5b2a42bb1c32a75e5
findings_total: 29
findings_real: 29
findings_blocking: 7
tokens: 0
duration_min: 0
findings_fixed: 27
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "agente separado de quem escreveu, em cinco leituras, com mandato de refutar"
nota: "tokens e duration_min: 0 = não medidos. A última leitura cobriu os ajustes finais: cinco trocas de frase, a mudança do link com uma seção curta no contexto de design, e as projeções."
---

# Passada adversarial: `docs/parts-with-contract`

## O que muda

Nasce o método «Peças com contrato», com o grafo da decisão, a linha no índice das bases e a ligação no contexto de design. Só documento.

## Achados

Bloquearam sete, todos curados: o teste não conferia ações nem eventos e o texto dava a entender que sim; o exemplo quebrava as próprias regras; dois fatos de fora estavam errados ou vencidos; faltava a ressalva mais forte da fonte; a versão do A2UI era lida como versão da peça; e havia três critérios de uso diferentes. Os outros eram de precisão e linguagem; dois não foram curados por inteiro (abaixo).

## Mutantes

Não se aplica: não há código.

## Limites declarados

- A quarta conferência do método ainda não foi construída em lugar nenhum; o texto diz isso.
- O nome do método é proposta e espera a confirmação do maestro.
- «Arquiteto» e «core», citados no texto, seguem sem explicação para quem é de fora.
- O cabeçalho do índice do contexto de design segue com a data de junho, que já estava vencida.
- O leitor não mediu o lint completo.
