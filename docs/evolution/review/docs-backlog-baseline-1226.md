---
branch: docs/backlog-baseline-1226
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: 12aa41389a5ce47d18f539692946d419d42207ace337cd8b9a522d7aa59c6b20
reviewed_code_sha256: 697f84f6f8e2a32452ec1bd12fd34193923397951eb220647da2953fee3ce5ca
reviewed_head: c74095911a8fb68aa95bca802cc42e5270656351
findings_total: 6
findings_real: 6
findings_blocking: 1
tokens: 311801
duration_min: 9
findings_fixed: 4
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, duas leituras: a primeira reprovou com 1 bloqueante, a segunda aprovou"
nota: "leituras no a70d7fc1 e no c7409591"
---

# Passada adversarial: `docs/backlog-baseline-1226`

## O que muda

A linha de base da entrada e da saída de cards em quatro semanas (SAC-1341), com o achado de que o freio de entrada não conta os cards guardados fora do
Linear, e a correção da entrada do Conductor no registro do Arquiteto, que dizia esperar um selo já dado. Só documento e grafo.

## Achados

1ª leitura, no `a70d7fc1`, **REPROVADO**: os números fecharam por recálculo próprio, e uma frase era falsa.
- Bloqueante: o texto dizia que o armazém local não guarda a hora do fechamento. Guarda, no histórico do card. Curado, e os totais não mudam.
- Curados sem bloquear: o rótulo do freio dizia que ele pode soltar, e ele já esteve solto de 18 a 24/12; faltava o alcance dos 710 abertos; a entrada do
  Conductor aponta agora o nó que prova a execução.

2ª leitura, no `c7409591`, **APROVADO**: os quatro caíram, e duas sobras de redação ficaram nos limites.

## Mutantes

Não se aplica: nenhuma linha de código.

## Limites declarados

- A conta cobre o time do Linear e o armazém local deste repo na VPS. Os armazéns de outros repos e o do notebook ficam fora.
- «Sem nó no grafo» conta 521 abertos, sem os arquivados: não se compara com os 710.
- A série diária de 18 a 26/12 foi reconstruída pelas datas dos cards; não são leituras que o freio fez em cada dia. Quantos cards passaram por ele não se mediu.
- No rótulo do freio, «a soma cresceu até +144» é o saldo de 7 dias das duas fontes, não o total de cards.
