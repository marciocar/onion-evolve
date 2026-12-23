---
branch: feat/kg-vps-487-quick-new-family
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: 102373565f40e9a14323768a5ee3f1d2cc392c35142d55b837d3917ce0d8b8e3
reviewed_code_sha256: 9fc2d047d21388957b49c34be31f857384afe400b6da4e8de133512a3bda2122
reviewed_head: 5d883d3b82085dfee5cc9667c05733a4826dca82
findings_total: 13
findings_real: 13
findings_blocking: 2
tokens: 125494
duration_min: 18
findings_fixed: 11
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado no notebook, só leitura, cinco leituras; a última, sobre o 5d883d3b, aprovou"
nota: "18,1 minutos medidos pelo harness, arredondados; tokens são a diferença do contexto do refutador entre o fim da KG-vps-481 e o fim desta; a bancada roda na guarda da ponta da pilha, desde o 986b6fea, e não no commit"
---

# Passada adversarial: `feat/kg-vps-487-quick-new-family`

## O que muda

- A checagem rápida (`preflight-run.sh --quick`) roda também a família que ainda não tem tempo na tabela, com teto de 60 s
  para cada uma. Antes ela só a nomeava, e é justamente a que o PR acabou de escrever.
- Reprovou: vermelho, mesmo que estoure o teto depois. Passou do teto: «SEM VEREDITO», verde parcial, fora do cache.
- A bancada da própria checagem roda os mutantes em quatro filas, para caber no teto que ela cobra das outras.

## Achados

Bloqueantes, os dois curados com caso e mutante:

| Achado | Cura |
|---|---|
| A família que já tinha reprovado um caso e depois passava do teto saía rc 0, sem mostrar o ✗ | O ✗ no log reprova, com a linha do caso |
| A família que abortava sozinha com rc 124 saía como teto, rc 0 | O teto exige o rc E o aviso do `timeout` |

Dos 11 que não bloqueiam, 9 foram curados e 2 estão declarados abaixo. Nenhum aberto.

## Mutantes

39, com 33 casos, todos reprovados pela bancada.

## Limites declarados

- Um `timeout -v` de dentro da família que a aborte sob `set -e` ainda passa por teto, se nenhum ✗ saiu antes. Nenhuma
  família o usa hoje; está no cabeçalho do script.
- As famílias sem tempo na tabela rodam todas ao mesmo tempo, além dos quatro workers da rodada principal: só as vagas da
  máquina limitam.
