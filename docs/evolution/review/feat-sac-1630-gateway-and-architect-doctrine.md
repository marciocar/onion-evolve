---
branch: feat/sac-1630-gateway-and-architect-doctrine
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: cb4173bfbf779367dfe7bc36fac8377168c748d3dbfc04f8a0e409a339955457
reviewed_code_sha256: 5646dc865721b29367ca86bf206552cb2adf58a235ff5f9cd3263638bfa8c11a
reviewed_head: a4b0427b9
findings_total: 9
findings_real: 9
findings_blocking: 2
tokens: 0
duration_min: 15
findings_fixed: 6
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "dois refutadores isolados, agentes novos, só leitura, em cópias próprias"
nota: "tokens não medidos; a 1ª leitura reprovou f98dba01 e a 2ª, só do delta, aprovou a4b0427b9"
---

# Passada adversarial: `feat/sac-1630-gateway-and-architect-doctrine`

## O que muda

- A página do contrato do gateway de execução e o conferidor da mensagem (pedido e resposta), com a família
  `gateway_message`.
- Duas decisões do maestro de 2026-12-24 no grafo da orquestração entre sessões.

## Achados

1. (blocking, curado) O conferidor aceitava 40 falhas contadas com um nome só. A lista passa a ter o tamanho da contagem,
   para mais e para menos.
2. (blocking, curado) O nó do gateway dizia «um pesado por vez», e a página, «dois ou três».
3. (curado) Quatro regras sem caso na bancada: rc acima de 255, contagem negativa, carga booleana e aninhamento profundo.
4. (curado) A página omitia os limites do recibo: 24 h, e o parcial só com `--baseline-main`.
5. (curado) A base da main com falha conhecida não tinha exceção na página.
6. (curado) TAB no comando saía com causa enganosa.

## Mutantes

Cada linha de recusa tem o mutante dela: 54 casos passam e 0 falham. A 2ª leitura aplicou 8 mutantes próprios, e todos
morreram; 990 respostas hostis saíram em uma linha, sem traceback.

## Limites declarados

Os três primeiros entram na fatia 2 do card.

- A exceção da seção 6 só fala da base; o andar que herda a mesma falha também poderia subir.
- A ordem de puxar trabalho está na página e ainda não no grafo, e a Origem ainda diz «duas ordens».
- A concessão da seção 9 (registro no card, prazo, duas falhas) é disciplina, não máquina.
- Nada obriga a passar a mensagem pelo conferidor.
