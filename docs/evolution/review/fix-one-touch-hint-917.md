---
branch: fix/one-touch-hint-917
pr: pendente
date: 2026-12-07
reviewed_diff_sha256: 45b000f993e47ea919588c0abb93c8d7eefb5b33d569f4bc02e267b646a54dc5
reviewed_code_sha256: 37697f54c82dab7cae3613e2efc1006af8bf2a3e1dcb22b483fcf9edd36680cc
reviewed_head: ab589e578
findings_total: 25
findings_real: 25
findings_blocking: 5
tokens: 717256
duration_min: 23
findings_fixed: 19
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "Refutador separado (general-purpose), seis passadas, cada uma num subagente novo sem o contexto da conversa, só leitura, mktemp próprio, mandato de refutar."
nota: "PR de GUARDA que toca a catraca (ops/pr-merge-verified.sh): o merge é do maestro. Tokens e duração somam as seis passadas."
---

# Passada adversarial: `fix/one-touch-hint-917`

## O que muda

Medido no merge do #1857 (07/12): o hook do «pode rodar» ecoava o `executor.run` do pedido, texto livre de quem pediu.
O pedido feito à mão com `--run "… --maestro"` virou «Rode agora: … --maestro», que o veto do MOAT nega à sessão.

- `one_touch.py`: `run_problem(run, target)` é lista permitida da forma que o executor grava (`[cd DIR &&] bash
  <…>/pr-merge-verified.sh <N> [--repo] [--foreign-repo] [--merge-commit] [--keep-branch] [--assert-ancestor] --one-touch`),
  lida por shlex, sem caractere de controle, sem metacaractere no `cd` e no script, valor de flag sem «-» na frente,
  e o mesmo PR e repo do pedido. `session_run` diz o canônico quando o `run` gravado não passa. O `request` à mão recusa
  o `--run` fora da forma. As mensagens de pedir apontam `<N> --one-touch-request`.
- `ops/pr-merge-verified.sh`: só o texto de duas recusas.
- `README.md` do approval: o fluxo diz como pedir e o que o hook manda rodar.
- Nenhuma recusa afrouxou; `verify` e `consume` não mudaram.

## Achados

Seis passadas. As cinco primeiras reprovaram ou aprovaram com ressalva; a de confirmação, sobre o head final, aprovou.

1. **1ª (REJECTED, 4 reais, 1 bloqueante):** a linha do «Uso» citava `ops/` sem `(core-only)` (REGRA 100, curado); o split
   por espaço deixava passar `'--maestro'` entre aspas (curado com shlex); faltava mutante de dentro do `run_problem`
   (curado); o canônico perdia `--repo`/`cd` no pedido à mão (declarado: falha fechada no verify).
2. **2ª (REJECTED, 5 reais, 2 bloqueantes):** o `(core-only)` foi para a linha errada (curado); o mutante do shlex não
   mordia porque as aspas também estavam no caminho (curado); a lista negra deixava encadear por quebra de linha,
   redirecionamento e substituição (curado: lista permitida e recusa de caractere de controle); o `$'…'` do printf %q
   (declarado como teto); o (ot26b) só provava hash vazio (curado).
3. **3ª (REJECTED, 3 reais, 1 bloqueante):** operador e chaves colados no `cd` e no script (`cd /tmp;{touch,F} && …`)
   passavam, porque o shlex só separa por espaço (curado com `SHELL_META`); mutantes faltando nas regex das flags (curado).
4. **4ª (REJECTED, 3 reais, 1 bloqueante):** a flag do maestro entrava como VALOR de `--assert-ancestor` (curado: valor
   não começa por «-»); script relativo (curado); faltava mutante só do `SHELL_META` do script (curado).
5. **5ª (APPROVED, 7 reais, 0 bloqueantes):** sem o hash, um `/x/pr-merge-verified.sh` plantado passa (declarado);
   o motivo do «hash fora» estava errado na docstring (curado: cópia com outro nome ou symlink); o `run` não conferia PR
   e repo do pedido (curado); caminho com espaço quebra o `$(_ot_target_args)` sem aspas (antigo, card SAC-924);
   `_otm26` não provava a recusa do intacto (curado); o canônico sem aspas e com `<N>` (curado); mensagem imprecisa
   sobre quem nega `--allow-draft`/`--baton` (curado).
6. **Confirmação (APPROVED, 3 reais, 0 bloqueantes):** PR com zero à esquerda falha fechado com mensagem genérica;
   repo errado no `--run` tem mensagem genérica; nomes de variável `_otr26`/`_otm26` herdados do rótulo antigo. Os três
   ficam declarados.

A bancada achou um defeito que nenhuma passada viu: a conferência do hash do script no `run` recusava o pedido
legítimo do executor (o `run` nomeia `${_PMV_DIR}/ops/…`, o `--script` é o arquivo invocado). Curado trocando o hash
pelo nome exato e caminho absoluto; o conteúdo segue amarrado pelo `verify`. Ela também achou o (ot10), que gravava o
pedido com `--run x` e quebrou em silêncio com a recusa nova (curado, agora com `record_fail` se o pedido não grava).

## Mutantes

Família `pr_merge_verified` de `.claude/validation/lint-selftest.sh`, verde (459 ✓, 0 ✗) no head `470749928`:

- (ot30) + mutante: ecoando o `run`, o hook mandaria rodar o `--maestro`.
- (ot31) e um mutante por peça, cada um com o motor intacto recusando o caso antes: sem conferir o `--run`, sem a lista
  permitida, sem o nome do executor, sem caminho absoluto, sem metacaractere no script, sem a recusa de caractere de
  controle, sem metacaractere no `cd`, valor de flag começando por «-», forma do `--assert-ancestor`, forma do `--repo`,
  PR do pedido, repo do pedido.
- (ot31c) polaridade: o `--run` na forma do executor grava; mutante sem shlex recusaria.
- (ot32) polaridade: o pedido do executor é ecoado sem nota.

## Limites declarados

- O conteúdo do script não se confere no `run`: um `/qualquer/pr-merge-verified.sh` plantado passa na mensagem. Não
  dá nada a quem plantou: o `verify` amarra o conteúdo do executor que de fato roda.
- `$'…'` do printf %q (caractere de controle, acento sob locale C), metacaractere ou apóstrofo no caminho real do
  executor e ref fora de `[A-Za-z0-9._/-]`: falha fechada.
- Caminho com espaço quebra o `$(_ot_target_args)` sem aspas, e o executor por symlink grava um `run` para um caminho
  que não existe: defeitos antigos do executor, fora deste escopo, no card SAC-924.
- PR com zero à esquerda e repo errado no `--run` recusam com mensagem genérica; nomes de variável herdados na bancada.
- URL com token no `--repo` vai para o pedido e para a mensagem do hook (já era assim antes desta mudança).
