---
branch: feat/chat-purpose-batch
pr: pendente
date: 2026-12-22
reviewed_diff_sha256: a4479a037446bdd11a9d50d6894c983b8bc5b55776d85ee10176b0b67fa00c41
reviewed_code_sha256: b9c36273d5c24eec41bcd5141c5b9c17fd64aeec09f67beaecf33b7c29d11623
reviewed_head: ace67cdba
findings_total: 11
findings_real: 11
findings_blocking: 0
tokens: 203799
duration_min: 4
findings_fixed: 5
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: subagente refutador isolado (cópia mktemp só leitura, 2 passadas)
nota: "1ª passada REPROVOU (6 achados, 2 bloqueantes) sobre a árvore antes do commit; curada e re-revisada no HEAD beb8a6841: APROVA, 3 achados, 0 bloqueantes"
---

# Passada adversarial: `feat/chat-purpose-batch`

## O que muda

`onion.chat/v1` ganha `purpose` e `batch` opcionais no evento recebido (SAC-1539, card KG-355). Com `purpose`
presente o handle nunca responde, e valor desconhecido também não (falha fechada); o juiz cobra (`PROPOSITO`). O
`batch {id, seq, total}` diz quando o lote fechou; o juiz cobra `seq <= total`, inteiro JSON, total fixo e seq única
no fluxo (`LOTE`).

## Achados

1ª passada (REPROVA):
1. bloqueante, curado: `seq` ou `total` como float de valor inteiro (5.0) passava no schema e desligava `seq <= total`.
2. bloqueante, curado: o mesmo float furava total fixo e seq única no fluxo.
3. não-bloqueante, curado: faltavam casos de float e mutantes da coerência do lote (M4 e M5 somados).
4. não-bloqueante, curado: `purpose` e `batch.id` só com espaço passavam (`pattern \S`).
5. nit, curado: a resposta podia carregar `purpose`/`batch` (o juiz recusa, `PROPOSITO`/`LOTE`).
6. nit, limite: resposta fora do fluxo não é vista (declarado na interface).

2ª passada no HEAD (APROVA): os furos fecharam; 3 achados, 0 bloqueantes (limites abaixo).

3ª passada (delta de texto 1acb046ac, outro refutador, APROVA): o lote fecha pelos `total` seq distintos, em qualquer
ordem; 2 achados, 0 bloqueantes (limites abaixo). O custo dela não foi medido e não está somado.

## Mutantes

M1 sem `seq <= total`, M2 purpose desconhecido responde, M3 sem checagem de purpose, M4 lote muda de total, M5 float
no lote: os cinco morrem, com controle positivo da cópia limpa no mesmo arranjo.

## Limites declarados

- O schema sozinho não proíbe `purpose`/`batch` na resposta (o `false` no schema sai como erro na raiz, sem
  código nomeado); quem recusa é o juiz.
- Caractere invisível sem ser espaço (`\u200b`) passa como `purpose` não vazio; a falha fechada impede a resposta.
- O juiz não cobra que o lote feche (lacuna de seq); o pedido exige só `seq <= total`.
- Resposta por fora do fluxo mede-se na bancada da peça.
- O texto diz «do mesmo `id`»; o juiz agrupa por provedor e `id`. Vale: mesmo `id` no mesmo provedor.
- O juiz confere o fluxo emitido, antes da fila (dito só na interface): rodado sobre o fluxo entregue, ele acusa a
  reentrega legítima como `LOTE`.
