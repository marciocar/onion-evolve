---
branch: perf/sac-939-fixtures-batch
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 8dadb532c772e66a0956c8f738b917652c899507b30b26496ea2909d6220dec9
reviewed_code_sha256: c0a929e813076abf134ad7e7db81c0ef608479a64cc51aaa0a1bdd24bbf03079
reviewed_head: 9d958f7f8340ca06e4425ec48565d2f522b5221d
findings_total: 8
findings_real: 8
findings_blocking: 4
tokens: 1596108
duration_min: 29
findings_fixed: 6
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em cinco leituras: a mudança e três curas (REPROVADO, 1 bloqueante em cada) e a última cura (APROVADO)"
nota: "a última leitura foi no ee662c82; depois dela entraram só a linha LIMITE 2 do comentário, que o leitor pediu, e o rebase para a d9c8a670 com as linhas idênticas, conferidas por sha256. O card da entrega é o SAC-1646; o nome da branch e os commits citam a mãe, SAC-939"
---

# Passada adversarial: `perf/sac-939-fixtures-batch`

## O que muda

As 99 fixtures da bancada que só rodam o lint passam a rodar em lote, numa rodada, com o veredito de cada uma lido pela citação. Uma
fixture por regra segue rodando sozinha com `--only`, porque o lote não vê regra que fique cega nesse modo. A conferência reprova pelo
nome a regra citada sem representante.

## Achados

1. **(blocking)** O lote deixava de provar o `--only`: uma regra cega nesse modo passava com 147 verdes. Curado com as representantes.
2. O n7 não separava as checagens de fim do lint, e uma encobria a outra. Curado, um caso para cada.
3. A conta do sumário aceitava sobra, e até 12 linhas podiam sumir. Curado: tem de ser igual.
4. **(blocking)** A derivação não via regra cega pelo argumento do `_find`. Curado.
5. **(blocking)** A regra julgada «sem recorte» ficava sem representante (REGRA 89 (Rodada de radar selada reconcilia o corpus que
   superou (Aufhebung), com catraca)). Curado: toda regra com `bad` no lote tem a sua, sem adivinhar.
6. Cegueira em um ramo só não é vista. Limite declarado no código.
7. **(blocking)** Uma fixture ambígua alheia dispensava a representante de uma regra. Hoje nenhuma caía nisso. Curado, caso n9b.
8. Duas condições raras juntas ainda deixam uma `bad` passar calada. Limite declarado no código.

## Mutantes

- Casos n4 a n12, com mutantes no n4, n7, n9b, n11 e n12. Família `selftest_lanes_hermetic` inteira: 0 falhas.
- Os do refutador no lint verdadeiro (REGRAS 1, 14, 51, 53, 71, 89 e uma REGRA 999 plantada) reprovam desde as curas.
- 147 casos comparados um a um e em lote: nenhuma divergência.

## Medida

Em worktrees git de verdade, família `fixtures` inteira, 8 trabalhadores, ordem antigo, novo, novo, antigo: 485, 301, 320 e 450 s. Média
de 468 para 311 s, 34% menos; no pior par, 29%. O critério, fixado antes, era 30%. A 1ª rodada antiga dividiu a máquina com o pulso da
batuta. Uma medida anterior, em cópias sem git, dava 50% e foi descartada: não é o caminho em que a família roda.

## Limites declarados

- Os achados 6 e 8. O modo `ONION_SELFTEST_FIXTURES_BATCH=0` roda uma a uma e os vê.
- Não medidos: faixas do CI hospedado, com a conta travada, e repo adotado.
