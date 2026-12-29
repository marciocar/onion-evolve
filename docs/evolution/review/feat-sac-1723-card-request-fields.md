---
branch: feat/sac-1723-card-request-fields
pr: 2073
date: 2026-12-29
reviewed_diff_sha256: cfe3cb25444020bd23c045976ce62e3d2dc76a498fb28320d47eac149b169425
reviewed_code_sha256: 866bd3a6f1e299c851e6ecfd3421d8967b3c125f1cc8f5a539a33ee6d3b5e855
reviewed_head: 70b6833da049f33e1c7a876d521c813e9ac56b26
findings_total: 7
findings_real: 7
findings_blocking: 1
tokens: 0
duration_min: 0
findings_fixed: 7
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "cinco leituras isoladas, com mandato de refutar"
nota: "tokens e duration_min: 0 = não medidos. A última leitura cobriu o encaixe com a rota das previsões e a cura do sétimo achado."
---

# Passada adversarial: `feat/sac-1723-card-request-fields`

## O que muda

O pedido feito pela ficha do card leva o card, a ação e o aceite no sinal. A cena do operador responde os pedidos de um card em `/api/work/requests`, e o card local ganha a troca de prioridade. O pedido não autoriza merge, segredo nem trava.

## Achados

1. A rota dizia `unreadable: 0` quando um registro já lido ficava ilegível. Curado: a releitura que falha conta.
2. Onze mutantes sobreviviam aos casos novos. Curado: cada um morre por um caso próprio.
3. `card` vazio junto de um válido passava. Curado: 400.
4. A lista tirava só o autor da resposta. Curado: sai apenas o que está na lista fechada de campos.
5. Tirar `refs` da lista fechada não reprovava nenhum caso. Curado: o caso exige o aceite e a referência, e o mutante correspondente morre por ele.
6. **(blocking)** A primeira versão do caso do item 5 gravava a referência na forma da linha de comando, que o registro recusa, e reprovava com o código certo. Curado: a forma do registro.
7. O código novo da prioridade repetia uma linha que servia de âncora a um mutante, e ele deixou de se aplicar. Curado: cada âncora tem o seu contexto.

## Mutantes

A família `session_signal` passou inteira antes do encaixe com a rota das previsões: 165 passaram, 0 falharam. A família `scene` também: 609 passaram, 0 falharam. A `task_manager_kg` passou com 23 casos e 60 mutantes. Rodaram em outra máquina, num checkout limpo.

## Limites declarados

- As famílias `scene` e `scene_forecasts` rodam de novo, sobre o encaixe, no fechamento do PR.
- Com 5.000 registros, a primeira leitura da rota leva 1,5 s.
- A rota herda a postura do servidor: um proxy que reescreva o Host precisa barrá-la.
- A prioridade no provedor remoto e a página no navegador não foram medidas aqui.
