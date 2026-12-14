---
branch: fix/selftest-crm-order
pr: pendente
date: 2026-12-14
reviewed_diff_sha256: 11f2b67c757af55bba5febc79eed1ca1e2b4837d65a98d8a20dce58a0a6233fe
reviewed_code_sha256: cf6122cdaa1411e03c2872b27d49a7ed2fb58ebde87dd5772925405e93a3eb9b
reviewed_head: 8fe4ebfc0
findings_total: 2
findings_real: 2
findings_blocking: 0
tokens: 101228
duration_min: 4
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: refuter-1234
nota: "Uma passada isolada (cópia mktemp por git archive do 8fe4ebfc0, só leitura, sem rodar a bancada) APROVOU com 0 bloqueantes e 2 limites. tokens e duration_min medidos pelo uso do subagente (101228 tokens, 230 s). Pré-voo verde antes da passada (501 ✓, --stamped HEAD rc 0)."
---

# Passada adversarial: `fix/selftest-crm-order`

## O que muda

Em `.claude/validation/lint-selftest.sh`, na família `run_pr_merge_verified_selftests`, a definição do `_crm()`
(com o comentário) sobe da l.30696 para a l.30682, antes dos dois usos que a precediam: (op7-MUT) e (op3-MUT). A
lógica não muda: 7 linhas saem, as mesmas 7 entram. Antes: rc 0, 496 ✓, 0 ✗, stderr com 2× «_crm: command not
found» e os dois mutantes pulados em silêncio. Depois: rc 0, 498 ✓, 0 ✗, zero «command not found», op7-MUT e
op3-MUT ✓.

## Achados

1. (limite) A varredura estática de «helper chamado antes de definido» no arquivo inteiro parou no teto de tempo; os
   nomes abertos (`_fr_run`, `_dsj`, `_fixture_sane`, `_hpi_mutate`) são ligação tardia legítima (a chamada mora no
   corpo de outra função que roda depois). A prova em execução é o stderr da família, que só acusava o `_crm`.
2. (limite, cosmético) O cabeçalho «a revisão separada do cf2729c53 … A1, A2, A3, M1 e B1» perdeu o `_crm` logo abaixo
   dele; o helper agora mora na seção (op). Sem efeito.

## Mutantes

- (op7-MUT) tira o amarre `tolower(substr(opt, at + 1)) == want` em `ops/pr-merge-verified.sh:492`: o opt-in de orgx
  vale em orgz e o merge sai com «registro do merge de organização» (só emitido com `_ORG_OPTIN` não vazio). O op7
  intacto recusa: o caso pega o mutante.
- (op3-MUT) troca o teste da base em `ops/pr-merge-verified.sh:1659` por `true`: o PR na base main mergeia. O op3
  intacto recusa: o caso pega o mutante.
- As duas âncoras casam uma vez cada (conferido por `sed | diff` pelo autor e pelo refutador).

## Limites declarados

- Os dois achados acima, nenhum bloqueante.
- A bancada completa é do CI; localmente rodou só a família tocada (e a catraca do pré-voo).
