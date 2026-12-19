---
branch: perf/sac1127-precommit-slice
pr: pendente
date: 2026-12-19
reviewed_diff_sha256: 7e6a87fd04136c3f7365e67a4e5d12f2dc6d8fe484a9507234b7b5d33014a54e
reviewed_code_sha256: 631f168301606576aa710a5b1c0f3c3ef7acf9bbb2574554f4c406b748a595f2
reviewed_head: a45fe62c3
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 60000
duration_min: 8
findings_fixed: 4
verdict: APPROVED
elenxo: true
reviewer: refutador isolado refute137 (sonnet, worktree destacada em mktemp, só leitura) sobre 23e5702ab; o delta da cura (a45fe62c3) foi conferido pelo core com mutantes
nota: "A passada leu 23e5702ab. Os 4 LIMITES (non-blocking) foram curados em a45fe62c3, e o delta foi provado pelo caso (e2b) e por 3 mutantes à mão; reviewed_head aponta a cura. Tokens declarados pelo refutador (~60 mil)."
---

# Passada adversarial: `perf/sac1127-precommit-slice`

## O que muda

Com `ONION_KG_INTEGRITY_STAGED=1`, que só o `.githooks/pre-commit` exporta, as regras `check_kg_view_sync` e
`check_kg_census_parity` do `lint-artifacts.sh` julgam só os grafos e lentes staged (`_kg_staged_scope`). Motor,
baseline ou o próprio lint staged devolvem o acervo inteiro. O CI e o lint manual não têm a variável e seguem
varrendo tudo. O autor mediu o lint do pre-commit cair de 571 s para 380 s: `view_sync` de 94,8 s para 2,6 s e
`census_parity` de 82,0 s para 1,5 s.

## Achados

1. (non-blocking) Nome com acento saía entre aspas no `git diff --cached --name-only` e o filtro `\.kg\.yaml$` o
   descartava. **Curado:** `-c core.quotePath=false`.
2. (non-blocking) `lib/status-factor.awk`, que o `kg-view.sh` e o `kg-radar.sh` carregam, não estava na regex de
   motor: com só ele staged, o escopo saía vazio. **Curado:** entrou na regex.
3. (non-blocking) O mutante «`|| return 1` vira `|| true`» sobrevivia: sem caso de git que falha, a falha
   viraria lista vazia. **Curado:** o (e2b) roda com `REPO_ROOT` inexistente e exige rc 1.
4. (non-blocking) O (e2) não prendia rename nem `lint-artifacts.sh` staged (mutantes M2 e M3 sobreviviam).
   **Curado:** o (e2b) exige o rename pelo nome novo e o lint staged como motor.

Atacado sem defeito: a variável não vaza (só `.githooks/pre-commit:276` a exporta); lista staged vazia pula as
duas regras por desenho; delete fica fora por `ACMR`; o helper de censo inclui grafo novo staged.

## Mutantes

- Refutador, em 23e5702ab: M1 (tirar a trava da variável) morre no (e2); M2, M3 e M4 sobreviviam (achados 3 e 4).
- Core, em a45fe62c3, família `kg_census_parity` 13/0: sem o `core.quotePath=false`, sem o `status-factor.awk`
  na regex, e com `|| true` no lugar do `|| return 1`, o (e2b) reprova nos três.

## Limites declarados

- Não medido pelo refutador: o `git diff --cached` dentro de worktree e durante merge/rebase (só leitura de código,
  `git -C REPO_ROOT`), e os tempos do autor (571 s → 380 s).
- O pre-commit fica rápido por desenho; a dívida que ele não vê é pega no CI e no lint completo, que julgam o acervo.
