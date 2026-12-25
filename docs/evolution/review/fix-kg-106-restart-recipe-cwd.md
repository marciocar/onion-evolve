---
branch: fix/kg-106-restart-recipe-cwd
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 2c6095ffd4750e1505dbd69695bbea6d969dad8b04b33cb0e67032bc91be29f1
reviewed_code_sha256: 00bcf5648ff2d910cfe6d68800a00ce566f19c87007b306f9453147215fafc4b
reviewed_head: 57c42751228d9eb92c723f16dde0f3cc00c3eb2f
findings_total: 10
findings_real: 10
findings_blocking: 1
tokens: 355794
duration_min: 10
findings_fixed: 6
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em duas leituras: a receita com a pasta (REPROVADO, 1 bloqueante) e as curas (APROVADO)"
nota: "as leituras foram no f5faa040 e no 57c42751, sobre a 453360b3"
---

# Passada adversarial: `fix/kg-106-restart-recipe-cwd`

## O que muda

A receita de retomada do `restart-drain.sh` passa a começar pelo `cd` até a raiz do repo da sessão, e a raiz fica no bilhete. Na volta,
o `--resume-check` avisa quando a pasta atual é de outro lugar, sem mudar o código de saída.

## Achados

1ª leitura, no `f5faa040`, **REPROVADO**. O que bloqueia:
- com a pasta de nascimento sumida, ou sendo subpasta da raiz, o abridor recusava a receita; no fundo nativo, depois de já ter parado a
  sessão. Curado: `--dir <raiz>` nas três formas, conferido com o abridor real em ensaio. A main tem a mesma falha.

Curados sem bloquear: `GIT_DIR` do ambiente mudando a raiz; bilhete de outro repo com aviso indevido no `--all`; worktree do mesmo repo
com aviso falso; caractere de controle no caminho; e oito mutantes vivos.

2ª leitura, no `57c42751`, **APROVADO**, com quatro achados que não bloqueiam, todos nos limites.

## Mutantes

Família `restart_drain`: 92 de 92. Dos oito que a 1ª leitura achou vivos, sete morrem e um perdeu o alvo, porque o teste redundante saiu.

## Limites declarados

- A receita que o `ops/session-open.sh` imprime quando acha uma cópia viva não repete o `--dir`: com a pasta sumida, ela para a cópia e é
  recusada. Já era assim na main; vai em card próprio.
- Raiz não medida: a receita sai sem o `cd`, e o bilhete diz. No fundo nativo, ela só funciona se a pessoa for à pasta antes.
- Se nenhuma pasta do transcript bate com a da conversa, a raiz vem da primeira, sem conferência. Nas 554 conversas medidas, nenhuma.
- Quebra de linha no fim do nome da pasta ainda escapa do teste de caractere de controle. A guarda contra `git-common-dir` vazio nos dois
  lados não tem caso próprio.
- NÃO MEDIDO: `claude stop` e `claude --resume` reais, e a abertura no tmux de verdade.
