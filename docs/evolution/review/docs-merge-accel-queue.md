---
title: 'Resíduo — a fila de merge pronta e inerte: merge_group nos checks exigidos e o ruleset com merge_queue à parte (SAC-625, cura 2)'
date: 2026-11-30
branch: docs/merge-accel-queue
reviewed_diff_sha256: a2a3f168ca0facbddcde3f23d1dde8ab421576505f1a272efc8290df14a7a995
reviewed_code_sha256: dd4b94292eca251465763193f2dd1919e4d59f6e181765290b55cb3389b70c4b
findings_total: 8
findings_real: 2
findings_fixed: 1
tokens: 65858
duration_min: 40
verdict: FIXED
elenxo: true
nota: >-
  A fila de merge do GitHub só existe em repo de organização, e o core é de dono User (fonte primária
  github/docs, gated-features/merge-queue.md; nó E_MERGE_QUEUE_SO_EM_ORGANIZACAO do grafo merge-accel-2026-11,
  que vem no PR feat/merge-accel-fastpath com o passo a passo). Este PR deixa as peças prontas e inertes; o
  spec ops/github-ruleset-main.merge-queue.json NÃO é aplicado, e o ops/github-ruleset-main.json não muda.
---

# Resíduo — REGRA 56 (PR aberto carrega RESÍDUO da passada adversarial)

## O que mudou

- `onion-selftest.yml` e `onion-validate.yml` respondem a `merge_group` (`checks_requested`). Num repo sem fila o
  evento nunca dispara. Na fila, os campos `pull_request.*` chegam vazios, o `ref` cai em `github.sha` (o commit
  do grupo), o nível da bancada é a completa e o `alarme-main` não dispara (ele exige `push`).
- `ops/github-ruleset-main.merge-queue.json`: o ruleset de hoje mais a regra `merge_queue` (ALLGREEN, REBASE,
  até 5 PRs por lote, 2 lotes testando, 75 min de teto por check).

## Passada adversarial (revisor independente)

| # | Achado | Veredito | Destino |
|---|---|---|---|
| 1 | o `pr-merge-verified.sh` não conhece a fila: com a regra, o `gh pr merge` enfileira, o estado fica OPEN e o script declara não-merge; o `--merge-commit` deixa de existir com `merge_method: REBASE` | real | fora deste PR, de propósito: o modo fila só se prova num repo de organização. Fica como condição para APLICAR o spec |
| 2 | a bancada completa roda duas vezes por merge (no `merge_group` e no push ao main) | real (custo) | decisão do maestro no dia da fila: rebaixar o push ao main ou aceitar o custo |
| 3 | o teto de 45 min por check fica apertado (35 min de caminho crítico, mais a espera por runner com mais de 20 jobs) | provável | CURADO: 75 min |
| 4 | um push com 5 PRs: o `alarme-main` culpa a ponta e o `kg-gate` usa `HEAD^1` | provável | condição para aplicar, junto com o 1 |
| 5 | o bypass do admin em `pull_request` deixa o admin mergear fora da fila | nit | declarado: é o mesmo bypass de hoje, usado pelo caminho rápido |
| 6 | comentário do validate falava do nível da bancada | nit | CURADO |
| 7–8 | cabeçalhos que dizem «sem merge_group» ficam defasados no dia da fila | nit | ficam: seguem verdade enquanto o core for de dono User |

## Prova

- O YAML dos dois workflows carrega e lista `merge_group` nos gatilhos (`yaml.safe_load`).
- Os sete parâmetros do `merge_queue` são os da API REST de rulesets, com enums e limites válidos.
- NÃO-VERIFICADO: nenhum lote real, porque não há fila num repo de dono User.
