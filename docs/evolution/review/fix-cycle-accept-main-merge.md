---
branch: fix/cycle-accept-main-merge
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: pendente
reviewed_head: c9a901914fd3a0904afeaecaea624126235bce04
findings_total: 14
findings_real: 14
findings_blocking: 4
tokens: 768989
duration_min: 24
findings_fixed: 7
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "refutador isolado (opus), só leitura, em clone temporário, três leituras: o diff e dois deltas"
nota: "tokens somados do transcrito, sem cache lido; duração aproximada pelo horário das três leituras"
---

# Passada adversarial: `fix/cycle-accept-main-merge`

## O que muda

- O condutor do ciclo e a REGRA 125 (PR de maquinaria traz o carimbo do ciclo com recibos) aceitam a junção limpa com
  a branch de integração feita depois do pre-pr. A junção é refeita com `git merge-tree` e a árvore tem de ser a mesma.

## Achados

Bloqueantes, todos curados:

1. `git merge -s ours` passava: a árvore ficava igual à do pre-pr e a junção nunca era refeita. Anterior ao PR.
2. Gitlink trocado passava com `ignore = all` no `.gitmodules`. Anterior ao PR.
3. Driver de merge do git config com nome reservado (`text`, `unspecified`) passava edição escondida.
4. Documento mais gitlink trocado saía como trivial no caminho leve e no `lint-pr`. Anterior ao PR.

Não bloqueantes curados: `merge=union`, a base do PR não era lida, e a REGRA 125 recusava a junção limpa.

## Mutantes

Um por condição, todos pegos. `engineer_cycle`, `cycle_receipt`, `cycle_classify` e `shell_pipefail_robustness`:
413 verificações certas, 0 falhas. O caso real da onion-factory (PR 72 dela) é aceito num clone.

## Limites declarados

- O `done` aceita se alguém empurrar direto na integração um merge com os pais trocados.
- `origin/main` local velha pode aceitar um commit que o remoto já reescreveu, porque a etapa não busca.
- A integração sai da worktree, e sem ref dela o condutor cai para `origin/main`.
- Junção em que os dois lados mexeram num arquivo com atributo `merge` recusa; no core, é o caso da bancada.
- Conflito só em projeção gerada recusa.
- O `lint-pr` local, sem `GITHUB_BASE_REF`, não prevê o CI para PR de hotfix.
- Config global do git quebrada recusa com mensagem que não diz a causa.
