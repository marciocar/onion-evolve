---
title: 'Resíduo — o raio-x do PR antes do merge e o selo estável sob rebase (SAC-625, PR-1 do plano aprovado)'
date: 2026-11-30
branch: feat/merge-accel-pr-ready
reviewed_diff_sha256: 0ebc7165ab819df041134338beeaa1ff15ab2a67ef81b6c3b55a52a2259b4f7f
reviewed_code_sha256: 297c2a0c4fb245059a898ca02fb8e3a2228d503a563a08a143310946216369bb
findings_total: 16
findings_real: 6
findings_fixed: 6
tokens: 84599
duration_min: 240
verdict: FIXED
elenxo: true
elenxo_isolado: true
nota: >-
  Plano aprovado pelo maestro em 2026-11-30 («Aprovo, com 2º agente»), PR-1: zero recusa de merge por causa
  CONHECIDA. (a) o hash de código do resíduo deixa de quebrar sob rebase com o código idêntico (o #1795 quebrou 2
  vezes); (b) as contagens do índice da KB são regravadas do disco no PR que toca a KB (o #1795 trouxe 61 contra
  62); (c) ops/pr-ready.sh mede tudo o que o verificado cobra, com as funções do próprio verificado; (d) o gate
  local grava o log inteiro e a recusa cita o arquivo. Nó D_MERGE_ACCEL_ORDEM_2026_11 atualizado com a ordem selada.
---

# Resíduo — REGRA 56 (PR aberto carrega RESÍDUO da passada adversarial)

## O que mudou

1. **`onion_codehash`** (`.claude/validation/onion-regen-lib.sh`). Entram só:
   - o cabeçalho de cada arquivo, antes do 1º `@@` (`diff --git`, modo, renomeação);
   - o contexto de função que o git imprime depois do `@@`;
   - as linhas `+`/`−` e `\ No newline`;
   - o `index`, só de binário.

   Ficam fora as linhas de contexto, os números de linha, o `index` de texto (que traz o blob da BASE) e o
   `docs/knowledge-base/index.md`, cujas contagens o pr-finalize regrava. O `onion_codehash_legacy` (o
   patch-id antigo) existe só para o recarimbo aceitar um resíduo selado antes da troca, gravando já a forma nova.
2. **`kb-index-check.sh --write-counts`** regrava só os números do índice: a seção de pasta única com título único
   (inclusive o M do `(N + M README)`), as estatísticas e a árvore, fora de bloco cercado e de comentário. A escrita
   é atômica (`os.replace`). O **pr-finalize** roda o modo no `_regen`, mas só no PR que toca `docs/knowledge-base/`
   e só se o índice estava limpo na árvore. O `index.md` NÃO entrou no `ONION_GENERATED`: sem gerador das entradas,
   o conflito resolvido «pela versão do commit» apagaria a entrada do outro lado.
3. **`ops/pr-ready.sh <N>`** dá PRONTO ou uma linha `FALTA … — cura: …` por pendência: rascunho, conflito,
   `behind_by`, checks exigidos no head, guarda e catraca, resíduo (pela regra do verificado), carimbo contra o
   código da worktree, rodada viva na worktree e carga.
   - **Fonte única:** `_slug_norm`, `_guard_paths`, `_guard_hits`, `_ratchet_hits`, `_isolated_residue_ok` e
     `_behind_base` são extraídas do texto do verificado.
   - **Recusa (rc 2):** função ausente, bloco que engole outra definição de topo, ou `eval`/`declare -F` que
     falha.
   - **Arquivos do PR:** são lidos como o verificado os lê, pelo REST paginado com o `previous_filename`.
   - **Registro:** entrou no `moat-targets.tsv` como `fecho`, porque o verificado o executa.
4. **`ops/pr-merge-verified.sh`**:
   - roda o pr-ready no começo, como **informativo** (`|| true`, teto de 120 s, sem o `ONION_PR_READY_*`
     herdado). Não roda na bancada nem no merge alheio;
   - o gate local grava a saída inteira do lint, da bancada e do gate declarado num arquivo, e a recusa cita o caminho.

## Bancada

| Família | Caso | Prova |
|---|---|---|
| hook_regen_table | hs1 | a main muda uma linha do contexto do hunk e o PR é reaplicado: o hash NÃO muda (o patch-id antigo muda: controle) |
| | hs2 | uma linha + do PR muda: o hash muda |
| | hs3 | resíduo com o hash antigo: aceito e recarimbado com o novo |
| | hs4 | `return 0` em outra função: hash diferente |
| | hs5 | remover `-- um` e remover `-- dois`: hashes diferentes |
| kb_index | w | números velhos: regravados do disco; as entradas não mudam |
| pr_ready | a–f, e2 | PRONTO; 4 pendências de uma vez; rascunho e conflito; catraca e guarda pelas funções do verificado; função ausente; bloco que engole topo; renomeação da catraca |
| pr_merge_verified | nc3 | o gate local vermelho cita o arquivo com o log inteiro |

## Passada adversarial (revisor independente, sem a minha conclusão)

| # | Achado | Veredito | Cura |
|---|---|---|---|
| A1 | o verificado roda o pr-ready, que não estava na guarda; e `ONION_PR_READY_PMV` herdado escolhia o que ia ao `eval` | real | `fecho` no moat-targets; `env -u` na chamada |
| A2 | o hash não via posição nem remoção de linha `-- …` (lida como cabeçalho) | real | cabeçalho só antes do 1º `@@`; contexto de função entra (hs4, hs5). Teto declarado: a mesma linha movida dentro da mesma função |
| A3 | o write-counts depois do rebase mudaria o hash; e números velhos entravam de carona em PR sem KB | provável | `index.md` fora do hash novo; só no PR que toca a KB |
| A4 | título repetido; bloco cercado reescrito | provável | só título único; pula bloco e comentário |
| A5 | o M do `(N + M README)` ficava velho; escrita não atômica | provável | M do disco; `os.replace` |
| A6 | o verificado chamando o raio-x de dentro da worktree se acusava; `grep`/`vim` com o nome também | real | pula os ancestrais; só o `argv[1]` do bash conta |
| A7 | `eval` sem conferência; bloco que engole topo | provável | rc do `eval`, `declare -F` de cada uma, recusa do bloco (e2) |
| A8 | a lista de arquivos vinha de outra fonte (sem `previous_filename`) | real | o REST paginado do verificado (f) |
| 9–16 | lib que não carrega; 2 leituras do lease; timeout; logs que acumulam; mktemp BSD; prazo do legado; commit statuses | nit | curados: lib, lease único, timeout. Declarados: o resto |

## Mutantes (`ops/mutate-and-restore.sh`)

| Mutante | Resultado |
|---|---|
| H1 o hash volta ao patch-id com contexto | morreu (hs1) |
| H2 o hash sem as linhas +/− | morreu (hs2) |
| H3 sem aceitar o resíduo com hash antigo | morreu (hs3) |
| H4 sem o contexto de função do `@@` | morreu (hs4) |
| H5 o filtro de cabeçalho vale também dentro do hunk | morreu (hs5) |
| K1 o total das estatísticas não é regravado | morreu (w) |
| R1 o raio-x não cobra o behind_by | morreu (b) |
| R2 a função ausente do verificado não recusa | morreu (e) |
| R5 a leitura dos arquivos sem o previous_filename | morreu (f) |
| G1 a recusa do lint não cita o log | morreu (nc3) |
| H6 qualquer contexto do `@@` entra (não só cabeçalho de função) | morreu (hs6; rodado à mão com cópia e restauração) |

11 de 11. Na 1ª rodada, três mutantes não valiam: H5 e R5 sobreviviam por falha do caso, não do código (o
contexto de função distinguia as duas remoções sem o `-` da linha; o `gh` de mentira devolvia o nome antigo
mesmo sem a leitura pedir), e o G1 estava mal escrito. Os casos foram endurecidos e os três refeitos.
Também foi curado um defeito do próprio caso (hs): o `out` dele morava dentro do repo do sandbox, o `git add -A` o
rastreava, e o rebase o reescrevia por baixo do fd aberto, de modo que a saída sumia.

## Achado do CI (depois da 1ª abertura do PR)

A bancada `pre_push` («rebase limpo sobre main que mexe noutra linha → passa») reprovou no CI. O contexto do `@@`
que o git imprime para um texto comum é a última linha que começa por letra — e essa linha era a VIZINHA, mudada pela
main: o selo quebrava de novo. Cura: o contexto só entra quando é cabeçalho de função de verdade (`isfn`), e o caso
(hs6) reproduz o modo de falha. As duas famílias passam (70/70).

## NÃO-VERIFICADO

- O raio-x num merge real do maestro: só a bancada com o `gh` de mentira, mais as rodadas contra o #1811 e o #1795
  vivos (PRONTO no #1811; no #1795, FALTA atrás 5 commits e rodada viva na worktree).
- O pr-ready só lê check-runs, não commit statuses; e não pagina além de 100 check-runs.
- Os `pmv-gate-*.log` não são podados.
