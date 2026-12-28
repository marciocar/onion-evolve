---
branch: fix/push-judge-note-owner
pr: pendente
date: 2026-12-28
reviewed_diff_sha256: aece8dc4c0340c7a008028379a35c5babc0e4eb881ebd110c9c017f343bbf8c8
reviewed_code_sha256: 31cf199ec54fdb46e77f5d0c87720c3821cb12ff6dfca20cedae7f0247272623
reviewed_head: 88118b1a2a5202c8efafa00be113e361b7d6d723
findings_total: 2
findings_real: 2
findings_blocking: 1
tokens: 0
duration_min: 0
findings_fixed: 1
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "a sessão dona da operação da máquina, separada de quem escreveu, em três rodadas"
nota: "tokens e duration_min: 0 = não medidos."
---

# Passada adversarial: `fix/push-judge-note-owner`

## O que muda

As duas guardas do push passam a negar o comando que leva um push e que elas não conseguem ler por inteiro. O texto de uma nota longa só vale para o comando que a recebe.

## Achados

1. **(blocking)** Um caso da mesma família continuava passando depois da primeira cura. Curado pela classe, não pelo caso.
2. Uma forma que já existia antes deste PR segue aberta, em card próprio. O detalhe não fica em repo público.

A leitura final rodou 129 casos sem regressão e 25 formas do dia a dia sem falso positivo.

## Mutantes

São 34 na mudança, e os 34 morrem. A âncora de um mutante antigo tinha deixado de casar depois de uma mudança anterior; agora casa e ele volta a morder.

## Limites declarados

- Comando com push de destino montado na hora, dentro de um `eval`, agora é negado mesmo quando é legítimo: escreva o destino por extenso.
- Medido num corpus de 852 comandos reais: 1 falso positivo.
