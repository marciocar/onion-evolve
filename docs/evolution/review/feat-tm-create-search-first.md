---
branch: feat/tm-create-search-first
pr: 1894
date: 2026-12-14
reviewed_diff_sha256: 12a0f5559f5e790e6a016b4f7b50f7bff70187e11e9dd02acf22201f8dfd600c
reviewed_code_sha256: a972bbe0883871480aabe8e38c4d2b705b1b6e383354a20bbe84def2939259a4
reviewed_head: bc486b5d9
findings_total: 15
findings_real: 15
findings_blocking: 5
tokens: 189830
duration_min: 31
findings_fixed: 10
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente só leitura, cópia mktemp por git archive, três lentes), três rodadas: c4f00ed6f, delta 469c3d0be, delta bc486b5d9"
nota: "Pré-voo local não fechou: a carga de fora chegou a 28,6 e o vigia dos 20 o parou duas vezes. O juiz da bancada foi o CI (7 de 8 shards verdes em a982f106a; o shard 5 caiu no door-mini, curado em c4f00ed6f e com a família door_mini local 13/13). As bancadas kg e clickup foram re-rodadas depois das curas com a carga em 17, acima do teto de 15 (deslize declarado)."
---

# Passada adversarial: `feat/tm-create-search-first`

## O que muda

O `tm.sh item.create` passa pelo `create-search-gate.py`: sem `--related` e sem `--no-match`, busca os termos do título
nos cards (`search.query`) e nos grafos (`kg-corpus-grep`), sai rc 1 com os candidatos ou pedindo o `--no-match`; a
busca que falha é LACUNA rc 2 (falha fechada). Card SAC-1233.

## Achados

Rodada 1, sobre c4f00ed6f: REPROVADO, blocking=3 non_blocking=5.
1. (blocking, curado) Rodado de uma subpasta, o `git ls-files` do cwd não via o grafo da raiz: lacuna falsa e o
   `--no-match` criava sem ver o nó. Cura: a busca parte do `--show-toplevel`.
2. (blocking, curado) A chave do recibo era provedor + título: o recibo de um repo liberava o `--no-match` em outro.
   Cura: `corpus_scope()` (raiz do repo buscado) entra na chave.
3. (blocking, curado) Resposta `truncated` do executável virava zero candidatos. Cura: LACUNA rc 2.
4. (non-blocking, curado) Falha do `--capabilities` e do lado dos grafos sem caso: casos `capfail` e `graphfail`.
   Junto, o `kg-corpus-grep` que lê zero grafos de um corpus listado (rc 0, hits vazio) passou a ser LACUNA.
5. (non-blocking, curado) Limiar de termos e início de palavra sem caso: caso `threshold`, e o README diz o placar.
6. (non-blocking, curado) Prazo do recibo sem caso: caso `expired`.
7. (non-blocking, curado em parte) O cabeçalho do `tm.sh` dizia «rc 1 = erro do provedor»: agora nomeia a recusa do
   portão e o campo `gate`. Os documentos que citam `createTask` sem a flag (feature.md, hotfix.md,
   test-strategy/create.md, agents/meta/onion.md) ficam como limite abaixo.
8. (non-blocking, declarado) Título sem palavra buscável sai rc 2 até com `--no-match`; corrida entre creates
   simultâneos não testada; layout do bundle de plugins não medido.

Rodada 2, delta 469c3d0be: REPROVADO, blocking=2 non_blocking=3.
9. (blocking, curado) O `truncated` do ClickUp também marca o corte pelo `--limit` que o portão pediu: termo comum
   fechava o `--no-match`. Cura: só o corte antes de encher os 25 é LACUNA; com 25 linhas é lacuna declarada.
10. (blocking, curado) A pré-checagem não usava o filtro do `kg-corpus-grep`: repo cujo único `.kg.yaml` é do vendor
    ou de fixture nunca criava card. Cura: `kg-fixture-paths.sh --filter-knowledge` na pré-checagem.
11. (non-blocking, declarado) O rc diferente de zero do `kg-corpus-grep` não tem caso.
12. (non-blocking, declarado) Fora de git, o recibo vale só para o mesmo diretório de trabalho.
13. (non-blocking, curado) O README falava do `truncated` só para workspace grande.

Rodada 3, delta bc486b5d9: APROVADO, blocking=0 non_blocking=2.
14. (non-blocking, declarado) A fronteira `truncated` com menos de 25 é provada em 0 e em 25 linhas.
15. (non-blocking, declarado) Com `ONION_KG_CORPUS_ROOT` fora do cwd, o filtro de vendor olha o repo do cwd (falha
    fechada, não aberta).

## Mutantes

A bancada saiu de 12 casos e 11 mutantes para 21 e 21 (`task-manager-create-search-bench: 21/21 caso(s) verdes;
21/21 mutante(s) mordem; cópia limpa verde`, rodada pelo refutador com a carga em 6,4). Os 5 mutantes que o refutador
deixou vivos na rodada 1 (falha aberta dos grafos e do `--capabilities`, prazo infinito, limiar de 1 termo, sem início
de palavra) viraram mutantes da bancada, e entraram os das curas (grafo só abaixo do cwd, recibo sem o repo na chave,
busca cortada vira zero, corte do `--limit` bloqueia, pré-checagem sem o filtro). Seguem vivos e declarados: o rc≠0 do
`kg-corpus-grep` virando `return []`, e `< TERM_LIMIT` trocado por `< 1` (vivo pela leitura, não rodado).

## Limites declarados

- `--related` é declaração, não verificação: o id passa pela forma, não pela existência.
- A busca é por termo, não semântica (a híbrida virou o SAC-1245); cada termo traz até 25 cards.
- A falha com rc diferente de zero do `kg-corpus-grep` não tem caso; a bancada prova o «zero grafos lidos».
- A fronteira `truncated` com menos de 25 é provada em 0 e em 25 linhas; de 1 a 24 não há caso.
- Com `ONION_KG_CORPUS_ROOT` fora do cwd, o filtro de vendor do portão olha o repo do cwd (resultado: LACUNA rc 2).
- Fora de git, o recibo vale só para o mesmo diretório de trabalho.
- Título sem palavra de 4+ letras fora das vazias sai rc 2 até com `--no-match`; só o `--related` cria.
- Corrida entre creates simultâneos não testada (n=1 sem duplicata); layout do bundle de plugins não medido.
- `feature.md`, `hotfix.md`, `test-strategy/create.md` e `agents/meta/onion.md` citam `createTask` sem a flag: quem
  segue esses comandos recebe a recusa do portão com a cura no JSON, que é o próprio mecanismo funcionando.
