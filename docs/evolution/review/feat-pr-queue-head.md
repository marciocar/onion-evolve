---
branch: feat/pr-queue-head
pr: pendente
date: 2026-12-02
reviewed_diff_sha256: 8c2544ca89c22174bba4e0bcc4193db112b5eb5dcdc752a73ccdbd05287da5e8
reviewed_code_sha256: bf2127fdba9e0e22068468b8dd9b1072eb5a29cdd207618617700763db96867f
reviewed_head: 4cf6d663ded78dbb85cd656e0086bd47eb4f9e83
findings_total: 18
findings_real: 14
findings_blocking: 0
findings_fixed: 12
tokens: 151517
duration_min: 5
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose sonnet (refutador isolado, só leitura, sem o contexto da conversa; 4 rodadas sobre o diff inteiro)
nota: "SAC-649: a cabeça da fila vira mecanismo; toca ops/pr-merge-verified.sh (catraca do merge), então o PR é de guarda e o merge é do maestro"
---

# Passada: `feat/pr-queue-head`

## O que muda

Em 01/12 o maestro disse: «três rebases é falta de método». O #1811 rebaseou três vezes porque vários PRs fechavam
em paralelo. A regra era só disciplina: rebase só na cabeça da fila, logo antes do merge, e nada mais entra na main
enquanto a cabeça fecha. Este PR a transforma em mecanismo. A lógica fica num lugar só, o `ops/pr-queue.sh head`, e
os três scripts a usam:

- **`ops/pr-queue.sh head`** tem os subcomandos `show`, `set`, `clear`, `is`, `pre-merge` e `post-merge`. O estado
  fica fora do repo, em `~/.local/state/onion/pr-queue/`. Sem marca, vale a cabeça derivada, que é o PR pronto mais
  antigo, e a saída diz isso. O `ci_of` agora tem uma definição só, usada pela ordem de drenagem e pela cabeça.
- **`ops/pr-finalize.sh --rebase`** recusa com rc 77 quando o PR não é a cabeça. A recusa vem antes de commitar ou
  rebasear. `--force-rebase "<motivo>"` passa e grava o motivo. O mesmo escape existe pela variável
  `ONION_PR_FINALIZE_FORCE_REBASE`, porque o verificado roda o pr-finalize da branch, que pode ser antigo. A mudança
  fica num ponto só, antes do bloco do `--rebase`, mais uma linha no parser, para o conflito com o SAC-648 ser simples.
- **`ops/pr-merge-verified.sh` e `ops/merge-serial.sh`** avisam, sem barrar, quando mergeiam fora da cabeça marcada.
  O verificado leva o motivo ao auto-rebase fora da cabeça e limpa a cabeça depois do merge provado. O rc 77 e a força
  sem registro ganham mensagem própria, para não virarem «conflito de fonte».
- A **KB** `merge-to-ci-acceleration.md` ganha a seção «A cabeça da fila».

## Bancada

A família nova é `pr_queue_head`, com os casos (a) a (e). Ela e a `pr_queue` passaram 14 de 14. Mutantes medidos,
todos mordem:

| Mutante | Caso que morde |
|---|---|
| M1: a recusa rc 77 vira `:` | (a) |
| M2: o `--force` não grava o registro | (b) |
| M3: o `pre-merge` fica mudo | (c) |
| M4: o verificado não chama o `pre-merge` | (c) |
| M5: o `post-merge` não limpa a marca | (d) |
| M6: o verificado não chama o `post-merge` | (d) |
| M7: rascunho conta como pronto | (a) |
| M8: CI pendente não conta como pronto | (a) |
| M9: o merge-serial sem `--before` | (c) |
| M10: o `is -` sem resolver o PR pela lista | (e) |
| M11: sem o `10#` (zero à esquerda) | (e) |
| M12: variável vazia vale como escape | (b) |
| M13: rc 4 (força sem registro) segue em vez de morrer | (b) |

## Achados do refutador

**Rodada 1** (9 achados, 7 reais, 0 bloqueadores):

1. **Maior:** a cabeça derivada exigia CI verde, então o PR em conflito ou pendente nunca era a cabeça, e justamente
   ele precisa do rebase. **Curado:** pronto agora quer dizer fora de rascunho e CI que não está vermelho. A mensagem
   do rc 1 cita o PR parqueado.
2. Sem `HOME`, todos os modos quebravam por `set -u`. **Curado.**
3. Quando o `gh` falhava, a saída dizia «fora da fila» e o rebase ficava livre. **Curado:** o PR da branch sai da
   mesma lista do forge; se o `gh` falha, o rc é 2.
4. Aviso falso no merge-serial quando a cabeça vem antes na série. **Curado** com `--before`.
5. A bancada provava menos do que dizia. **Curado:** asserções positivas, casos novos e 13 mutantes.
6. A marca de PR aberto não vence. **Declarado** no cabeçalho; a saída mostra a idade da marca.
7. `--force-rebase --push` engolia o `--push`, e a variável vazia valia como escape. **Curado.**
8. `030` não era o #30. **Curado.**
9. Não há chave para desligar a trava. **Declarado:** a única saída é `--force-rebase` com motivo. A branch com
   pr-finalize anterior a este PR ignora a trava até envelhecer.

**Rodada 2** (6 achados, 5 reais, 0 bloqueadores):

1. A força que não conseguia gravar o registro seguia em frente. **Curado:** rc 4, e o pr-finalize morre.
2. A cabeça derivada pode ser um PR parqueado em conflito. **Declarado.** A saída é `head set`, e a mensagem diz isso.
3. Número de PR gigante dava a volta no inteiro. **Curado:** PR com 10 dígitos ou mais tem rc 3.
4. Sem `HOME`, como root, o script gravaria em `/.local`. **Curado:** sem estado, nada é lido nem gravado.
   **Limite:** a bancada só prova o rc 2, porque o «nunca na raiz» só se vê rodando como root.
5. O `--before` só vale no merge-serial. **Declarado:** é só aviso.
6. A ligação no verificado e no merge-serial é conferida no texto do código, não executada. **Declarado:** rodar o
   verificado inteiro na bancada pede o forge falso todo.

**Rodada 3** (2 achados, 2 reais, 0 bloqueadores): a força sem registro no auto-rebase do verificado virava «conflito
de fonte», e a mensagem do `head set` sem estado saía com o caminho vazio. **Curados.**

**Rodada 4:** APPROVED. Sobrou um nit hipotético: o rc 3 cai no mesmo braço do rc 4. Hoje ele não é alcançável pelo
verificado, porque o motivo é fixo.

## Lint

Na árvore, antes das curas, a passada tinha 2 HARD. O primeiro era a REGRA 100: a KB citava `ops/`, e a linha foi
marcada `(core-only)`. O segundo era a REGRA 80, a projeção `testing-inventory.md`, que o pr-finalize regenera. O
gate final é o lint do commit no pr-finalize, que tem de dar 0 HARD.

## Cura do CI vermelho (2026-12-02, passada do refutador sobre o delta)

- **Falha:** `selftest (4)`, caso `selector-per-file: (a) resíduo`, com n=43 e teto 42. O seletor por arquivo, para
  `docs/evolution/review/<x>.md`, escolhe as 42 famílias que leem o resíduo, mais o núcleo (`gitattributes_eol`).
  A 43ª é a `pr_queue_head` deste PR.
- **Causa medida:** a `pr_queue_head` é leitora legítima. Ela roda o `ops/pr-queue.sh`, que vê o resíduo na l.272,
  e também o `ops/pr-finalize.sh` (`RES=`, l.106) e o `ops/pr-merge-verified.sh`, que lê o resíduo no head. Ela
  não casa por prefixo: a entrada `docs/evolution/review/` dela é `weak` e vem dos scripts que roda.
- **Cura:** o teto do caso (a) foi de 42 para 43, com a medição no comentário, como nas subidas 30→40→42. As
  guardas que importam continuam: sem `vendor_scrub`, `plugin_bundle` nem `durable_commit`, e com
  `review_artifact`, `review_ledger` e o núcleo.
- **Refutador isolado (sonnet, sem o contexto do autor) sobre o delta:** APPROVED, 0 bloqueador. Ele mediu por
  `--dry-run` e `--map` e leu os scripts. Achado baixo, sem cura: o teto vira contador de lista branca; os
  vetos por nome seguem barrando o desvio de verdade.
- **Bancada, em primeiro plano:** `selector_per_file` 12/0. O lint e o pré-voo são os do `pr-finalize` (ver o commit).
- **Commit da cura sem o pre-commit (declarado):** saiu pelo `ops/pr-finalize.sh --push` com
  `ONION_FINALIZE_CHECKPOINT=1`. O hook rodaria o mesmo lint (14 min 45 s medidos nesta máquina) e passaria do teto
  do runner. O gate foi o do motor: contrato KG-SSOT, lint do COMMIT com 0 HARD e pré-voo das famílias alteradas,
  antes do push. O carimbo do `reviewed_diff_sha256` é dele. O gate final é o CI.

## Agrupamento com o #1821 (2026-12-02)

- **O quê:** o #1821 (`feat/merge-word-batch-and-seal`, SAC-651 e SAC-650) entrou nesta branch por merge
  (`5d91e4645`), para uma palavra só do maestro e um CI só. O resíduo dele vem junto, no arquivo próprio
  `docs/evolution/review/feat-merge-word-batch-and-seal.md` (7 passadas isoladas, veredito FIXED).
- **Conflitos resolvidos no merge:** `ops/merge-serial.sh` e `ops/pr-finalize.sh` tinham um bloco cada, de um lado
  só (HEAD vazio). Entrou o bloco do #1821 inteiro, com o contexto do HEAD e sem misturar lógica, conferido por
  `bash -n`. O `docs/onion/testing-inventory.md` foi regenerado pelo `harness-inventory.sh`. O resíduo desta
  branch ficou com o lado do #1818, porque o outro trazia o hash de diff antigo.
- **Refutador isolado (sonnet, sem o contexto do autor, só leitura, por `git -C`) sobre `origin/main...5d91e4645`:**
  **APPROVED**, com 1 achado no total, 0 real e 0 bloqueador. Os dois pontos resolvidos foram conferidos:
  (a) o comentário «UMA PALAVRA PARA O LOTE» do merge-serial descreve o código. O `--maestro` é repassado a cada PR,
  o `_guard_pr_gate` o dispensa, o `_fallback_guard_gate` não o dispensa, e a linha do MOAT existe. Ele convive com o
  aviso de cabeça da fila, que não barra. (b) O bloco da conversão do selo no pr-finalize usa `die`, `_step`, `RES`,
  `_field` e `onion_r56_reseal_legacy`, todos definidos antes. Ele roda depois da recusa da cabeça (rc 77, sem tocar
  em nada), e o stage do resíduo entra no commit de índice sujo antes do rebase.
  Achado N1, cosmético e sem cura: em `ops/merge-serial.sh` as linhas 63-65 e 69 repetem a ideia da dispensa nomeada.
- **Selo:** `reviewed_diff_sha256: pendente`, sem `reviewed_code_sha256`, e `reviewed_head` igual ao head que o
  refutador leu. O pr-finalize carimba.
- **Cura do pré-voo do agrupamento (`4cf6d663d`):** o 1º `pr-finalize --push` reprovou no pré-voo, com
  `pr-finalize: (ff-a/b/c)` vermelhos. Era a costura dos dois PRs: o caso `(ff)` veio da main (SAC-648) e grava um
  resíduo `pendente` sem `reviewed_head`, e o código do #1821 (SAC-650) passou a exigi-lo. Com isso, o motor parava no
  «1 commit». Cura: o `_ff_run` chama o `_rh`, como o `_st_run` já fazia. A família `pre_push` ficou verde, com o
  `(ff-MUT)` incluído.
- **2ª passada do refutador isolado sobre o delta `5d91e4645..4cf6d663d`:** **APPROVED**, com 1 achado no total, 0 real
  e 0 bloqueador. O `_rh` roda depois de todo o setup, inclusive os stubs. O `kgverdict` e o `verdict` voltam ao índice
  pelo `reset --soft`, e o `(ff-MUT)` segue load-bearing. N1 (procedural, curado aqui): o selo de `ef691fd48` é
  anterior à cura, então o resíduo volta a `pendente` com `reviewed_head` no head que esta passada leu.

