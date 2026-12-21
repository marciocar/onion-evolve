---
branch: fix/sac-1520-r56-merge-base
pr: pendente
date: 2026-12-21
reviewed_diff_sha256: 14ee0796b8ba603d1664fbc3a750f4c6580c52bbf5f236b5db5a1d2e5c9d087a
reviewed_code_sha256: afa0ac18710d5dd01361952d4582e6fe81489cc1c7c7ff507c7f2a441162d635
reviewed_head: 153a449cc
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 45000
duration_min: 25
findings_fixed: 0
verdict: APPROVED
elenxo: true
reviewer: opus (1 passada isolada, mktemp, só leitura)
nota: "hook_regen_table rodada pelo refutador na cópia: rc 0 em 11m43s"
---

# Passada adversarial: `fix/sac-1520-r56-merge-base`

## O que muda

Durante o merge da main na branch do PR (MERGE_HEAD presente e o commit pedido é `HEAD`), `onion_r56_merge_base` sobe a base para o merge-base com o MERGE_HEAD, se ele descende da base antiga. Assim o código que veio da main não conta como código do PR no selo do resíduo. Sem MERGE_HEAD, ou sem medir, a base é a de sempre.

## Achados

APROVADO, 0 bloqueante. Cenários sintéticos rodados com a lib do head:
- merge limpo, depois o commit: o selo bate com o hash do CI;
- conflito resolvido com uma linha nova enfiada: recusa (`a.txt`);
- resolução que desfaz a linha da main: recusa;
- merge de uma branch com código próprio: recusa (`f.txt`, falha fechada).

Quem chama: pre-commit, pr-finalize, pr-ready, residue-reseal, review-artifact-check. No CI não há MERGE_HEAD, então nada muda lá.

## Mutantes

`(pm) MUT: a base sem a elevação pelo MERGE_HEAD` reprova. O sed confere a aplicação por `cmp -s`, então o mutante não é vácuo.

## Limites declarados

- No merge da main, como no rebase, só as linhas +/− contam no arquivo que a main também tocou: mover a própria linha do PR dentro do merge passa.
- Merge com conflito na linha do PR pede re-revisão (falha fechada).
- `git merge --squash` não cria MERGE_HEAD: fica a base antiga, e o código da main conta como do PR (falha fechada).
- A bancada exercita o restamp; o selo igual ao hash do CI depois do commit foi medido pelo refutador, sem caso que o trave (candidato a (pm3)).
- O rename do resíduo entre branches não é curado aqui: SAC-1526.
