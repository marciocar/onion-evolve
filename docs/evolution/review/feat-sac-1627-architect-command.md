---
branch: feat/sac-1627-architect-command
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: 3baa139af23cb73551cf6f675eed88fd031d86984b042eb7ae8b556d272dead1
reviewed_code_sha256: bf6fc0aa5145791fc25cbe59c99a712571034bd72ca30c54422999624b596708
reviewed_head: 5e464bf1ccc1337e5baf7afb561f5d6b101a843f
findings_total: 18
findings_real: 18
findings_blocking: 4
tokens: 162000
duration_min: 68
findings_fixed: 16
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "cinco leituras isoladas: 4782be660, 836e0dfbf e 12a90a3b8 reprovadas; o delta até 38059285a aprovado; a quinta, depois do rebase até 87a2d1d33, aprovada; o delta de uma linha até 5e464bf1c aprovado"
nota: "tokens só da 3ª leitura; os das duas primeiras não foram medidos. Duração: 12 + 5 + 46 min, a 1ª aproximada. O total conta só o que está listado abaixo: da 2ª leitura só o bloqueante chegou a este resíduo. O custo da 4ª leitura não foi informado e fica fora das duas contas."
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

**4ª leitura, só do delta 12a90a3b8..38059285a: aprovado, sem bloqueante**

16. (curado) Este resíduo dizia que, com a saída e o erro no mesmo destino que falha, o rc 2 ficava. É 120.
17. (curado) Ele dizia também que a família só rodara em partes; a rodada oficial está abaixo.
18. (limite, com card) Falta o caso de uma lista `edges` com um item que não é mapa: um mutante que cale o item
    sobreviveria.

## Mutantes

Cada caso novo tem um mutante que morre: 4 de alias, 4 de limite de dia, 2 de referência a nó, 1 de falha do check,
1 de merge no registro e 4 de forma errada. Os de alias rodam com teto de memória e de tempo.
A família inteira rodou pelo executor oficial na 38059285a limpa: 119 passaram, 0 falharam, 0 pulados. A bancada e o
lint inteiros não rodaram naquela árvore.

## Limites declarados

- Merge de YAML (`<<`) em cadeia ainda pode custar caro com PyYAML fora da versão fixada pelo CI.
- Se a saída e o erro vão para o mesmo destino e ele falha, a linha de NÃO MEDIDO também se perde e o rc é 120;
  com a saída fechada, o rc é 0 sem relatório.
- Exceção não prevista vira lacuna, mas o resto da mesma fonte se perde com ela. A lacuna diz a fonte.
- O rc 1 vence o rc 2: a lacuna sai escrita na primeira linha, e o comando lê o texto.
- `owner` de nó que não é texto sai como «sem dona», sem lacuna.
- O corte antes da limpeza é só custo: nenhum caso o prova.
- Lista em `x_dissect_tool` sai como «não é texto» e perde o nome; a lacuna aponta o arquivo.
- `axes: []`, `kg` vazio ou em lista, `edges` como mapa e `from` em lista passam de rc 0 a rc 2. Em `axes: []` a frase
  «sem lista de eixos legível» confunde, porque a lista só está vazia. Nenhum arquivo do repo cai nisso.

## Leitura depois do rebase

A main ganhou uma base de conhecimento, e a linha de contagem do `docs/onion/agents-reference.md` passou de 135 para 136.
Um leitor isolado comparou o que o PR muda antes e depois do rebase: só essa linha difere, ela bate com o inventário, e
nada da main se perdeu.

## Sexta leitura: o delta até 5e464bf1c

A completa de 24/12 reprovou o role-cut (k): o conferidor viaja e citava um comando que não viaja. A citação saiu, sem
exceção na guarda. O leitor refez o predicado do caso: antes órfão, depois vazio. A família role_cut passou no notebook,
no topo conjunto 48c7e558f. Aprovado.
