---
branch: feat/i3-owner-grants
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: pendente
findings_total: 31
findings_real: 31
findings_blocking: 14
findings_fixed: 28
tokens: 1100000
duration_min: 60
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (agente general-purpose novo, opus, só leitura, sem o contexto da conversa), 8 passadas sobre o diff contra a branch da doutrina, cada uma com reprodução em sandbox e efeito real medido (a main do dono movida e desfeita)"
nota: "8 passadas, cada uma com bloqueante real curado (lista fechada de formas do git, concessão amarrada à branch e ao gitdir, sem opção global além de -C e do par que desliga hooks e fsmonitor, ambiente em lista fechada, config global e perfil do shell vetados com concessão viva). A 8ª passada foi a última por ordem do líder: os dois bloqueantes dela (eval escondendo export; atribuição solta a variável já exportada) foram curados e conferidos no sandbox dele, sem 9ª passada. Lacunas declaradas na KB e no PR: script em arquivo (teto antigo), driver relativo do dono, e os vetos globais anteriores à concessão (card SAC-580)."
---

# Passada adversarial: `feat/i3-owner-grants`

## O que muda

A concessão do dono no veto de repo alheio do adotante (superação do I3, card SAC-575, subtask SAC-579). O dono
escreve, no checkout principal dele, `.claude/owner-grants.tsv` (escritor, worktree, branch, prazo ≤ 30 dias,
ref). A worktree concedida vira `allow` de caminho, e no git vale só uma lista fechada de formas, com os hooks e
o fsmonitor desligados no próprio comando.

## As 8 passadas

| # | Bloqueante achado | Cura |
|---|---|---|
| 1 | a worktree divide refs e config com o dono: `update-ref`, `config core.hooksPath` passavam; custo no caminho quente | restrição do git na worktree concedida; caminho quente sem processo |
| 2 | `rebase --exec`, troca do `.git` da worktree, commit em outra branch | lista fechada; concessão amarrada à branch e ao gitdir próprio; `.git` vetado |
| 3 | `-c core.hooksPath`, `GIT_CONFIG_*`, `GIT_EXEC_PATH` | só `-C` como opção global; sem `GIT_*` |
| 4 | `export`, `HOME=`, `XDG_CONFIG_HOME=`, config global e perfil do shell | ambiente e perfil vetados com concessão viva |
| 5 | `core.hooksPath` relativo do dono | (superada pela 6ª) |
| 6 | o trampolim de hooks do Onion faz `exec` do hook da worktree | todo git exige `-c core.hooksPath=/dev/null -c core.fsmonitor=false` |
| 7 | `EDITOR`, `PATH`, `LD_PRELOAD`, `SSH_ASKPASS` no prefixo | ambiente em lista fechada (`LC_ALL`, `LANG`, `TZ`) |
| 8 | `eval` escondendo `export`; atribuição solta a variável já exportada | `eval` e qualquer `NOME=` fora de aspas recusam; conferido no sandbox |

## Lacunas declaradas (sem 9ª passada, por ordem do líder)

- O script em **arquivo** que o escritor roda segue fora do veto, como já era antes (teto do hook).
- O driver do dono (filter, diff, merge) com caminho relativo rodaria da raiz da worktree; nenhum existe hoje.
- Os vetos globais **anteriores** à concessão (`~/.ssh`, `~/.local/bin`, `~/.gitconfig` sem concessão): card SAC-580.
