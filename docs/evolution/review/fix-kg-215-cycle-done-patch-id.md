---
branch: fix/kg-215-cycle-done-patch-id
pr: pendente
date: 2026-12-22
reviewed_diff_sha256: 16d19a72f638f39b4c70f74325b40f4c1463aadfbc2c088600842df348530556
reviewed_code_sha256: 973c784a1c81e2d7333bd59a1a2b8cbc215cc185fe4e8dbc616416c0c701c2ee
reviewed_head: 3f3ce67e7059063870ebe894adb690eac25ef24a
findings_total: 6
findings_real: 6
findings_blocking: 2
tokens: 149630
duration_min: 14
findings_fixed: 2
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: general-purpose (subagente isolado, cópia mktemp, sem escrita no repo), 1 passada + 2 re-revisões
nota: "tokens = contexto final do refutador (a 1ª passada sozinha declarou 132604); duração = trechos ativos do transcrito do refutador. Bancada completa no 873f590 (notebook): 11690 ✓ · 3 ✗ · 7 ⊘, rc 1, recibo sha256 7b9e57fb6f86db3b8167754cf22d9fd550a2e2beaa92bb741415acba12873f95; os 3 ✗ são herdados da base: act-trace (b), plugin-bundle (a), plugin-bundle (b2). As curas (ace348d, 3f3ce67) tocam só engineer-cycle.sh e a família engineer_cycle: estrita 294/0 na VPS em 3f3ce67; a completa do head novo volta ao notebook."
---

# Passada adversarial: `fix/kg-215-cycle-done-patch-id`

## O que muda

O `done` (e o `pr` com PR mergeado) do condutor `.claude/validation/engineer-cycle.sh` mede o PR contra a integração
de ANTES do merge. Merge commit vale com a cabeça do PR no 2º pai; merge de 1 pai (rebase ou squash) só com prova
por patch-id contra `refs/pull/<n>/head`. A tolerância ao delta de integração compara modo+blob e recusa a base que já
traz o pre-pr (SAC-1519 + KG-215, empilhados).

## Achados

1. (blocking) `stamp_delta`/`merge_parent`: os caminhos vinham de `git diff --name-only` sem `-z`; nome com acento,
   aspas, barra invertida ou tab chegava citado, o `ls-tree` não o achava e a comparação saía `'' == ''` nos quatro
   lados. cenário: guarda `decisões.sh` criada depois do pre-pr e mergeada era aceita como integração. **Curado** em
   ace348d (`changed()` com `-z`; leitura falha do `tree_entry` devolve `object()`), caso x12 com mutante.
2. (blocking) re-revisão: nome `:(top)z.sh` na raiz virava mágica de pathspec no `ls-tree` (rc 0, saída vazia) e a
   tolerância aceitava. cenário: arquivo `:(top)z.sh` com código não revisado depois do pre-pr, aceito aberto e
   mergeado. **Curado** em 3f3ce67 (`--literal-pathspecs`), caso x13 com mutante; a 2ª re-revisão testou 12 nomes
   (`:(glob)`, `:(icase)`, `:(exclude)`, `:!`, `:/a`, quebra de linha, `*`) e o caso legítimo: APROVADO.
3. (non-blocking) mutantes sobreviventes da igualdade `refs/pull/<n>/head == headRefOid` e da contagem de commits.
4. (non-blocking) patch-id com 3 linhas de contexto: rebase/squash com a main mudando linha vizinha fica sem prova.
5. (non-blocking) `refs/pull/<n>/head` local defasada não é rebuscada, e a mensagem manda «git fetch origin».
6. (non-blocking) o `commits` do gh vem de `commits(first: 100)`: PR com mais de 100 commits não bate a contagem.

## Mutantes

x12 (volta ao caminho citado) e x13 (tira `--literal-pathspecs`) morrem; os 3 mutantes antigos cuja âncora a cura
mudou foram reancorados e morrem. Família `engineer_cycle` estrita: 294 ✓ · 0 ✗.

## Limites declarados

- A igualdade refs/pull/<n>/head == headRefOid e a contagem de commits contra o gh não têm caso de bancada; os mutantes que as retiram sobrevivem.
- A prova por patch-id usa o diff com 3 linhas de contexto: rebase ou squash com a main mudando linhas vizinhas a um trecho do PR fica sem prova e recusa fechada.
- refs/pull/<n>/head local defasada não é rebuscada; apague-a ou rode `git fetch origin +refs/pull/<n>/head:refs/pull/<n>/head`.
- PR com mais de 100 commits mergeado por rebase ou squash recusa: o gh trunca `commits` em 100.
- Fora do escopo, virou card: SAC-1596 (o lint-pr da REGRA 125 e o delta do carimbo ainda leem `--name-only` sem `-z`; falha fechada, recusa a mais).
- Bancada: 3 ✗ herdados da base (act-trace (b), plugin-bundle (a), plugin-bundle (b2)), não tocados por este diff.
