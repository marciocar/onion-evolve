---
branch: fix/sac-1653-brake-local-store
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: a5986a7463e171f0b3d7d64684a06acd220d981717b04a28130cdad96b22f846
reviewed_code_sha256: e1b061dd42568ae72f65b4f1e8a37ae3c4059d05c13089199802e0f844797175
reviewed_head: f48a5a4f2755cd525ee7c4415e8ddb97f752c341
findings_total: 12
findings_real: 12
findings_blocking: 2
tokens: 543572
duration_min: 24
findings_fixed: 5
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, duas leituras: a primeira reprovou com 2 bloqueantes, a segunda aprovou"
nota: "Leituras no 623f8148 e no 2b84cf11, antes do rebase; o reviewed_head é o mesmo código rebaseado sobre a main bfcd05f6, sem conflito. A duração é aproximada."
---

# Passada adversarial: `fix/sac-1653-brake-local-store`

## O que muda

O saldo que o freio de cards e o pulso leem passa a somar os cards guardados no armazém local, que o provider não vê. Medido em
26/12: saldo de 7 dias mostrado +10, real +256; abertos 410 contra 710. Card que já subiu conta uma vez, e armazém ilegível sai
NÃO MEDI, nunca um número menor.

## Achados

1ª leitura, no `623f8148`, **REPROVADO**:

1. **(blocking)** A KB dizia que o erro fica sempre para mais, e o saldo podia sair a menos: card contado duas vezes, nascido há mais
   de 7 dias e fechado na semana. Curado no código (o id da entrega reconhece o card que já subiu) e no texto.
2. **(blocking)** Sete de dez erros plantados neste ramo passavam verdes: id `KG-<origem>-<n>`, tempo esgotado, card local fechado e a
   ordem das leituras. Curado, com um caso e um mutante para cada um.
3. **(non-blocking)** Raiz como symlink sem destino, estado torto com traceback e cache adulterado. Curados, com casos.
4. **(non-blocking)** Card apagado do disco, motivo cortado no pulso, `card-node.py` que ignora `unreadable` e sobra local de quem trocou de
   provider. Viram limite.

2ª leitura, no `2b84cf11`, **APROVADO**: os dois bloqueantes caíram nos cenários repetidos, e três achados novos ficaram nos limites.

## Mutantes

Bancada `create-search`: 42 de 42 casos e 69 de 69 mutantes. Dos dez erros replantados na 2ª leitura, nove morrem; o vivo é uma guarda
anterior ao ramo e está nos limites.

## Limites declarados

- Só a raiz do armazém é conferida: symlink sem destino em `store/`, em `cards/` ou na pasta-mãe vale como sem armazém.
- Quando o `kg.py` cai com traceback, o motivo mostra o fim dele, que pode não nomear a causa.
- A bancada não prova a recusa de cache com data no futuro.
- Card cujo arquivo sumiu do armazém não é detectado, e o número sai menor.
- O `card-node.py measure` ainda ignora o campo `unreadable`: com um card ilegível, conta um a menos.
- Quem trocou de provider segue contando os pendentes antigos, que não sobem.
- Com a conta certa, o freio passa a segurar card de prioridade baixa que antes entrava. É o efeito pedido no card.
- NÃO MEDIDO: `sync` com envio real, o pulso inteiro com o campo novo e o Linear real durante a revisão.
