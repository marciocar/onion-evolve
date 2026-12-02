---
branch: feat/pr-queue-head
pr: pendente
date: 2026-12-02
reviewed_diff_sha256: bab9476201a78c489b8a3b6989ab658a78003c6bc2665337135d1cdcf8e638e3
reviewed_code_sha256: 7b207748c1b0099cf0ea850e304f25219a93c2f8c85bf39b45248a759be54556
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
