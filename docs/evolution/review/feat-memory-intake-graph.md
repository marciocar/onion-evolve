---
branch: feat/memory-intake-graph
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: 9c173be5c508484a1d376d441f935e8bc0e069885edad8cf044bf37b6c11e92c
reviewed_code_sha256: 701da2eb49c8bfa847382d24fb16ccb27e17e9f3775b7088a963a7dfb36a322e
reviewed_head: ef47418135eaefd992be303b349abd13777ace5b
findings_total: 16
findings_real: 16
findings_blocking: 1
tokens: 234360
duration_min: 12
findings_fixed: 14
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: subagente isolado (clone sem remoto, só leitura, reprova na dúvida), três passadas
nota: "tokens é a leitura do harness ao fim da 3ª passada; não separei por passada. Bancada e mutantes NÃO MEDIDOS pelo refutador (limite de CPU da VPS)."
---

# Passada adversarial: `feat/memory-intake-graph`

## O que muda

O checador `memory-mechanism-check.sh` acusa a memória de feedback que nenhum nó do grafo hospeda (SAC-1235, a entrada
das memórias no grafo). O repo é público, então o nome da memória fica num mapa local e o grafo guarda só a contagem.

## Achados

1ª passada, sobre `96ccbfff7`: REPROVADO, 10 achados, 1 bloqueante. 2ª passada, sobre a cura: APROVADO COM RESSALVAS,
3 achados menores. 3ª passada, sobre o delta das curas e o rebase (`ef4741813`): APROVADO, 3 achados menores.

**Nome de memória no repo público:** não, em nenhum commit da branch. O refutador comparou 317 nomes (mapa e pasta) com
o diff e a mensagem de cada commit; os 20 que aparecem em linhas acrescentadas já estavam na base.

| # | Gravidade | Achado | Destino |
|---|---|---|---|
| 1 | bloqueante | a catraca `memory-name-in-graph` não reprovava nada no CI: a bancada aceitava qualquer rc 0 ou 1 no grafo real | curado: caso (a) sobre o grafo real, com prova numa cópia |
| 2 | importante | a catraca só via a chave exata `x_memories` em nó | curado para campos `x_memor*`; texto fica como limite |
| 3 | importante | sem `HOME` o checador morria com rc 1 | curado |
| 4 | importante | linha do mapa cuja memória sumiu passava calada | curado: `memory-map-stale` |
| 5 | menor | o corpo da memória chegava a ser decodificado | curado: leitura em bytes até o 2º `---` |
| 6 | menor | três formatos válidos de `type:` sumiam calados | curados os três; o resto é o achado 11 |
| 7 | menor | `x_memory_count` não era validado | curado |
| 8 | menor | grafo avulso com a pasta real gera ruído | declarado no cabeçalho: usar `--no-memory` |
| 9 | menor | aresta da assinatura de commit sem mérito e um label que adiantava a data do `--skeleton` | curado no grafo |
| 10 | menor | a precisão do revisor não se reproduz depois da data | o `locator` declara o corte |
| 11 | menor | outros formatos raros de `type:` são lidos errado | curado: frontmatter lido como YAML |
| 12 | menor | o cabeçalho diz «logo dentro de metadata:», e o código aceita qualquer profundidade | curado: só o filho direto |
| 13 | menor | a prova negativa do caso (a) também passaria se o checador saísse com rc 2 | curado: exige a linha do achado |
| 14 | menor | na leitura de reserva (frontmatter que não é YAML válido), `"type":` e `type :` somem calados | aberto, ver limites |
| 15 | menor | `type` duplicado, herdado por `<<:`, ou mapa na raiz com YAML inválido somem calados | aberto, ver limites |
| 16 | menor | este resíduo estava atrás do código | curado |

## Mutantes

O refutador não rodou a bancada nem mutantes. No CI, a família `memory_mechanism` inteira passou no head da 1ª cura
(`49dedd945`, 57 casos, com os mutantes). Nas curas seguintes o autor rodou só o trecho tocado: 29 casos sem falha, entre
eles 8 mutantes que mordem. A bancada do head final é a do CI deste PR.

## Limites declarados

- O CI não tem a lista dos nomes: nome escrito em label, id ou campo fora de `x_memor*` não é visto. Os 21 nomes que já
  estavam em rótulos na main são de outro card.
- Achados 14 e 15 ficam abertos: na pasta real, hoje, 0 arquivos têm `"type":`, `type :`, `<<:` ou `type` repetido no
  frontmatter. Curar mudaria de novo o código já revisado por casos que não existem.
- As métricas do `gh` e os lembretes do maestro no grafo são medição do autor; o refutador não as refez.
