---
branch: fix/sac-1631-local-card-stamp
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: 2ea3a2d3787cd6068817320a477fc20d4de0e0776f4a63b7a9a158e926311ef2
reviewed_code_sha256: b313e0639d3d92f998613b91a73badba7259bdf310c562e89246fb137d0026c2
reviewed_head: 60cea91384ed14d8c3e0134e16a20aa660ab08be
findings_total: 3
findings_real: 3
findings_blocking: 0
tokens: 0
duration_min: 4
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado, agente novo, só leitura, num repo de teste próprio"
nota: "tokens não medidos; o refutador rodou a guarda antiga e a nova sobre 33 nomes e leu a bancada sem rodá-la, por carga"
---

# Passada adversarial: `fix/sac-1631-local-card-stamp`

## O que muda

- A isenção do carimbo do ciclo passa a reconhecer o card criado numa máquina (`KG-<origem>-<n>`), na mesma forma que o
  gravador do carimbo aceita. As outras condições da isenção ficam iguais.
- A bancada ganha o caso `s6-local`, com 8 nomes parecidos que seguem acusados, e o mutante `s6-local-mut`.

## O que resistiu

Guarda antiga e nova sobre os mesmos 33 nomes: a nova acusa 8 linhas a menos, todas o hex do `pre_pr_head` em carimbo de
card local, e nenhuma linha a mais. O mesmo hex noutro campo, caminho de máquina e nome de repo seguem acusados.

## Limites declarados

- A guarda de nomes privados não julga a origem do card no nome do arquivo quando o termo só vem de clone irmão. Já era
  assim, e vira card próprio.
- No CI, sem os clones, o carimbo forjado com commit privado passa, como já passava no card comum.
- A expressão do gravador aceita uma quebra de linha no fim; a da guarda, não.
