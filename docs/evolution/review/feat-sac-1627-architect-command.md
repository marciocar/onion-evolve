---
branch: feat/sac-1627-architect-command
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: pendente
reviewed_head: 12a90a3b8a389979f864240bd572f3838c449edd
findings_total: 15
findings_real: 15
findings_blocking: 4
tokens: 162000
duration_min: 63
findings_fixed: 14
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "três leituras isoladas, em 4782be660, 836e0dfbf e 12a90a3b8"
nota: "tokens só da 3ª leitura; os das duas primeiras não foram medidos. Duração: 12 + 5 + 46 min, a 1ª aproximada. O total conta só o que está listado abaixo: da 2ª leitura só o bloqueante chegou a este resíduo. As curas da 3ª ainda não foram relidas: reviewed_head segue 12a90a3b8 até a releitura."
---

# Passada adversarial: `feat/sac-1627-architect-command`

## O que muda

O `/meta:architect` mostra o registro medido e o que emergiu das dissecações e do radar. O motor é o `--report` de
`.claude/validation/architecture-registry-check.sh`. Prazo de saída vencido passa a avisar a dona, sem reprovar.

## Achados

**1ª leitura, em 4782be660: reprovado, 2 bloqueantes**

1. (bloqueante, curado) O caso (i2) nascia com a fixture morta e reprovava a família.
2. (bloqueante, curado) `review_after` ilegível virava «nada vencido», sem lacuna.
3. (curado) A seção dos vencidos contava 1 e a primeira linha contava 10.
4. (limite) O rc 1 vence o rc 2: quem lê só o rc perde a lacuna.
5. (curado) Chave repetida num grafo: a última valia, calada.
6. (curado) Texto de grafo saía sem cerca, e o comando não dizia que é dado.
7. (curado) ENTRANDO e SAINDO não diziam se alguém conferiu.
8. (curado) Oito mutantes sobreviviam.

**2ª leitura, em 836e0dfbf: reprovado, 1 bloqueante**

9. (bloqueante, curado) `last_run` em 9999-12-31 e `kg:` com NUL davam traceback, com rc 1.

**3ª leitura, em 12a90a3b8: reprovado, 1 bloqueante**

10. (bloqueante, curado) Alias YAML aninhado no `id` de um eixo, em ~600 bytes, fazia str() montar o valor inteiro antes
    do corte: 3,5 GB, sem saída. O mesmo em `x_dissect_tool`. Agora só escalar vira texto; o resto é lacuna «não é texto».
    A varredura achou a mesma falha em `last_run`, `review_after`, `baseline` e no `from` de SUPERSEDES.
11. (curado) Seis mutantes sobreviviam: `>` por `>=` no prazo, perda do `#nó`, SUPERSEDES sem normalizar, falha do check
    virando «de pé», `<<` aceito no registro e `if baselines`.
12. (curado) A folga de 45 dias dos eixos não tinha caso. Tem dos dois lados, e o prazo de 30 dias também.
13. (curado) `kg: 123` passava calado.
14. (curado) `axes: []` passava calado.
15. (curado) `edges` em texto passava calado.

## Mutantes

Cada caso novo tem um mutante que morre: 4 de alias, 4 de limite de dia, 2 de referência a nó, 1 de falha do check,
1 de merge no registro e 4 de forma errada. Os de alias rodam com teto de memória e de tempo.
A família rodou em partes, fora do executor oficial, na árvore das curas: 119 casos, todos de pé, 2 deles só depois de
ajustar o sed do mutante ao código novo. A bancada e o lint inteiros não rodaram.

## Limites declarados

- Merge de YAML (`<<`) em cadeia ainda pode custar caro com PyYAML fora da versão fixada pelo CI.
- Se a saída e o erro vão para o mesmo destino e ele falha, a linha de NÃO MEDIDO também se perde; o rc 2 fica.
- Exceção não prevista vira lacuna, mas o resto da mesma fonte se perde com ela. A lacuna diz a fonte.
- O rc 1 vence o rc 2: a lacuna sai escrita na primeira linha, e o comando lê o texto.
- `owner` de nó que não é texto sai como «sem dona», sem lacuna.
- O corte antes da limpeza é só custo: nenhum caso o prova.
