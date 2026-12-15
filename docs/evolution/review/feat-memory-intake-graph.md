---
branch: feat/memory-intake-graph
pr: pendente
date: 2026-12-15
reviewed_diff_sha256: pendente
reviewed_head: 56afe35e3fdb09c550beefff1a0b55165394e579
findings_total: 13
findings_real: 13
findings_blocking: 1
tokens: 211160
duration_min: 10
findings_fixed: 10
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: subagente isolado (clone sem remoto, só leitura, reprova na dúvida), duas passadas
nota: "tokens é a leitura do harness ao fim da 2ª passada; não separei por passada. Bancada e mutantes NÃO MEDIDOS pelo refutador (limite de CPU da VPS)."
---

# Passada adversarial: `feat/memory-intake-graph`

## O que muda

O checador `memory-mechanism-check.sh` acusa a memória de feedback que nenhum nó do grafo hospeda (SAC-1235, a entrada
das memórias no grafo). O repo é público, então o nome da memória fica num mapa local e o grafo guarda só a contagem.

## Achados

1ª passada, sobre `96ccbfff7`: REPROVADO, 10 achados, 1 bloqueante. 2ª passada, sobre a cura: APROVADO COM RESSALVAS,
3 achados menores.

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
| 11 | menor | outros formatos raros de `type:` são lidos errado | aberto, ver limites |
| 12 | menor | o cabeçalho diz «logo dentro de metadata:», e o código aceita qualquer profundidade | aberto |
| 13 | menor | a prova negativa do caso (a) também passaria se o checador saísse com rc 2 | aberto |

## Mutantes

Rodados pelo autor, só o trecho tocado da família, no conteúdo do commit revisado: 29 casos sem falha, entre eles 8 mutantes
que mordem (sem o achado, filtro de tipo, catraca, mapa ausente, contagem, precedência, BOM, `type:` recuado). A família
`memory_mechanism` inteira não rodou neste head: o pré-voo verde (201 casos) é do `96ccbfff7`. A validação deste head
é do CI.

## Limites declarados

- O CI não tem a lista dos nomes: nome escrito em label, id ou campo fora de `x_memor*` não é visto. Os 21 nomes que já
  estavam em rótulos na main são de outro card.
- Achados 11 a 13 ficam abertos. Na pasta real, a busca por `metadata: {` e `"type"` em começo de linha deu 0 arquivos.
- O lint local acusa a REGRA 16 (Contagem de inventário-TOTAL divergente da SSOT) em dois `SYNTHESIS.md` de pesquisa que
  esta branch não toca. É falso positivo: ela lê o contrato de custo da pesquisa como inventário. A cura é o SAC-1303.
- As métricas do `gh` e os lembretes do maestro no grafo são medição do autor; o refutador não as refez.
