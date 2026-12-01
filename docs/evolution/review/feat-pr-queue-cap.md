---
title: 'Resíduo — a fila de PRs do core vira maquinaria: teto 3, congelamento no pr-finalize e ordem de drenagem (SAC-626)'
date: 2026-12-01
branch: feat/pr-queue-cap
reviewed_diff_sha256: a5d9abe6265d80ae28f5a556ea525638a829b54db095a5d4f5b5843dbab77a6a
reviewed_code_sha256: 1005b616f6a10c89438708f71575d64b2a92027458ea96d1def365f39fe54d2d
findings_total: 13
findings_real: 6
findings_fixed: 9
tokens: 66304
duration_min: 120
verdict: FIXED
elenxo: true
elenxo_isolado: true
nota: >-
  Decisão do maestro em 2026-11-30 (card SAC-626): «seguir assim, vamos organizar a maquinaria para nos livrar deste
  problema». Eram 10 PRs abertos, 2 esquecidos pela batuta e 1 de autor externo sem triagem. Nó D_PR_QUEUE_CAP_2026_11
  em docs/evolution/research/merge-accel-2026-11/merge-accel-2026-11.kg.yaml.
---

# Resíduo — REGRA 56 (PR aberto carrega RESÍDUO da passada adversarial)

## O que mudou

1. **`ops/pr-queue.sh`** (novo) mede a fila de PRs abertos do core. Para cada PR, mostra a ociosidade, o estado, o
   `behind_by`, o resíduo e a prioridade do card no Linear. Marca três bandeiras:
   - `PR_QUEUE_OVER_CAP`: a fila passou do teto, que é 3 por padrão;
   - `PR_STALE`: o PR está há mais de 24 h sem movimento;
   - `PR_EXTERNAL_UNTRIAGED`: o autor não é o dono do repo nem um bot.

   A ordem de drenagem segue um critério único:
   1. a prioridade do card;
   2. o PR CLEAN e na ponta da main;
   3. o mais ocioso.

   O `--check-new <branch>` devolve um destes códigos:

   | rc | Significado |
   |---|---|
   | 0 | pode abrir PR |
   | 1 | congelado |
   | 2 | a fila não foi medida |
   | 3 | uso ou configuração inválidos |
2. **`ops/pr-finalize.sh`** consulta a fila só com `--push`, ANTES do commit do índice, do rebase, do pré-voo e da
   carga:
   - rc 1 e rc 3 morrem;
   - rc 2 avisa e o finalize segue.

   O assunto do `-m` entra na isenção. Escape declarado: `ONION_PR_QUEUE=off`.
3. **`ops/pr-queue-exempt.tsv`** lista os cards isentos: SAC-625 e SAC-626, os que atacam a causa.
4. **`baton-pulse.sh`** ganha a seção «Fila de PRs do core». Ela usa um cache de 10 min no estado da batuta e não
   aparece com `--no-gh` nem fora do core.
5. **`ops/moat-targets.tsv`**: linha `fecho` do `ops/pr-queue.sh` (REGRA 117), porque o pr-finalize o executa.

## Bancada (família `pr_queue`, 7 casos)

| Caso | Prova |
|---|---|
| a | 7 abertos com teto 3: PR_QUEUE_OVER_CAP e a ordem única; o aviso do gh no stderr não quebra a leitura |
| b | PR_STALE: com 25 h sim, com 23 h não. PR_EXTERNAL_UNTRIAGED só para o autor de fora: o bot e o dono não recebem |
| c | relatório: resíduo pelo nome da branch, behind_by medido; a chamada que estoura o prazo vira «?» |
| d | PR novo acima do teto: CONGELADO, com a fila e a ordem. Citar SAC-6250 não isenta pelo SAC-625 |
| e | passam: a branch com PR, o card isento no commit ou no assunto ainda por commitar, e a fila no teto |
| f | gh que falha dá rc 2 «NÃO MEDI», nunca fila vazia; teto inválido dá rc 3 |
| g | o pr-finalize consulta antes do commit e do rebase; rc 1 e rc 3 morrem |

## Passada adversarial (revisor independente, sem a minha conclusão)

| # | Achado | Veredito | Cura |
|---|---|---|---|
| 1 | a trava vinha depois do commit do índice e do rebase, e a mensagem dizia «nada rodou» | real | bloco antes do `_PRECOMMIT` (g) |
| 2 | a isenção dependia do caminho: o `-m` vira commit antes ou depois do check | real | `ONION_PR_QUEUE_SUBJECT` com o assunto pendente (e); cabeçalho alinhado |
| 3 | `TimeoutExpired` fora do `try` derrubava a medição e abria o gate | real | `try` no `run()`, prazo configurável (c) |
| 4 | stderr do gh misturado no JSON | real | stderr em arquivo à parte (a) |
| 5 | todo push pagava 2N chamadas de API | real | o `--check-new` decide pelo JSON da lista antes da medição por PR |
| 6 | `gh pr create` direto fura o teto | real | declarado no cabeçalho e na KB; o pulso mostra a fila |
| 7 | `updatedAt` sobe com comentário de bot | provável | declarado no cabeçalho |
| 8 | `mergeStateStatus` UNKNOWN | provável | conta como não pronto; declarado |
| 9 | o pulso paga a medição a cada batida | provável | cache de 10 min |
| 10 | erro de configuração com o mesmo rc da rede | provável | rc 3, que morre no pr-finalize (f) |
| 11 | controle no título quebra o TSV | nit | caracteres de controle viram espaço |
| 12 | `--head` por nome casa fork; slug vazio; `grep -F` | nit | a lista vem do JSON por `headRefName` (fork de mesmo nome segue casando: declarado); guarda de slug; `-wF` |
| 13 | prioridade só no Linear | nit | declarado (sem card ou ilegível = 5) |

## Mutantes (`ops/mutate-and-restore.sh`, família `pr_queue`)

| Mutante | Morreu em |
|---|---|
| P1 teto +9 | a, d, e |
| P2 ordem sem a prioridade | a, d |
| P3 PR_STALE em 30 h | b |
| P4 bot conta como externo | b |
| P5 sem isenção | e |
| P6 sem «já tem PR» | e |
| P7 gh que falha vira fila vazia | f |
| P8 o pr-finalize não morre no congelado | g |
| P9 ordem sem o behind_by | a, d |
| P10 resíduo pelo nome errado | c |
| P11 isenção sem palavra inteira | e |
| P12 `except` que não pega o prazo | a, b, c, d |
| P13 sem o assunto pendente | e |
| P14 stderr no JSON | a a e |
| P15 teto inválido com rc 2 | f |

15 de 15. Na 1ª rodada, seis mutantes não valiam: cinco quebravam a sintaxe, porque o comentário do marcador
engolia o resto da linha, e um não tinha o marcador. Foram refeitos com o marcador num lugar inerte, e os seis
morreram pelo caso certo, sem erro de sintaxe.

## Dogfood

Contra a fila real (10 PRs), o `--summary` levou 17 s e apontou PR_EXTERNAL_UNTRIAGED no #1804 e PR_STALE no #1791,
no #1792 e no #1796. O `--check-new feat/pr-queue-cap` sem commit congelou (rc 1). O
`--check-new feat/merge-accel-pr-ready` passou, porque a branch já tem PR.

## NÃO-VERIFICADO

- O PR_STALE usa o `updatedAt` do forge, então comentário de bot conta como movimento.
- Um fork com branch de mesmo nome passa como «já tem PR».
- A prioridade só é lida do Linear.
- Nenhum PR novo foi recusado de verdade pelo pr-finalize: a prova é a bancada (g) mais o `--check-new` real.
