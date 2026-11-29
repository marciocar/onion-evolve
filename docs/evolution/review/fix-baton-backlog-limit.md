---
branch: fix/baton-backlog-limit
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: 0df10827ed2dd164dbe993b4c4fb94f1ee73b6ca592b44404957521d3eb29715
reviewed_code_sha256: 099fe9f4fe9de1ff3257e577f19aa16ec57e4b5c528c287b44a5635343b21f4c
findings_total: 4
findings_real: 2
findings_blocking: 0
tokens: 91096
duration_min: 3
findings_fixed: 1
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "subagente general-purpose isolado (sonnet), só leitura, sem o contexto da conversa, com mandato de refutar"
nota: "O teto da leitura do backlog na batida da batuta sobe de 100 para 500, ajustável por BATON_BACKLOG_LIMIT."
---

# Passada adversarial: `fix/baton-backlog-limit`

## O que muda

Em 29/11 havia 231 cards abertos no Linear, e a batida da batuta lia só 100. A oferta de card para sessão ociosa via menos da metade do backlog. O teto passa a 500, ajustável por `BATON_BACKLOG_LIMIT`. O aviso de teto usa o mesmo número, e a página do `/meta:baton` diz o teto novo.

Medido: 194 cards abertos lidos em cerca de 1,3 s, sem corte.

## Achados

O revisor isolado aprovou e mediu quatro pontos:
- **Shell e python lêem o mesmo número.** Valor inválido faz o `tm.sh` recusar a leitura nova (rc 2), e isso vira lacuna declarada.
- **Defeito real, curado.** Com valor inválido e cache vivo de 300 s, o `int()` do python levantava, e a leitura virava zero cards apresentado como medido. Valor 0 ou negativo dava um aviso de teto falso. A cura faz valor não numérico cair em 500 e valor menor que 1 virar 1. Medido nos quatro casos (`abc`, `0`, `-1` e vazio).
- **Timeout de 30 s:** folga de cerca de 8 vezes para 500 cards.
- **Cache:** não guarda o teto. Uma troca de teto vale com até 300 s de atraso, sem dano.

A bancada `baton_pulse` passa: 196 casos, 0 falhas.

## Mutantes

Nenhum caso da bancada pega a volta do teto para 100. Veja os limites.

## Limites declarados

- **Lacuna de bancada (real, não curada neste PR).** O stub do `tm.sh` na bancada ignora o `--limit`, e nenhum caso exercita o aviso de teto. O caso proposto pelo revisor tem três cenários e um mutante:
  - exigir `--limit 500` nos argumentos;
  - com `BATON_BACKLOG_LIMIT=10` e 10 cards, esperar o aviso de teto;
  - sem a variável, nenhum aviso;
  - mutante: trocar 500 por 100.

  Ele mexe no `lint-selftest.sh`, que é catraca e pede PR de guarda próprio, com a palavra do maestro. Vai como card.
- 500 cards não foram medidos ao vivo, só por extrapolação dos 194.
