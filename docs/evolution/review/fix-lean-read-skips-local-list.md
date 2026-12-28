---
branch: fix/lean-read-skips-local-list
pr: pendente
date: 2026-12-28
reviewed_diff_sha256: 9455f58907be9d8279e9dbb6f43d3d79f6694c0003996ce0e02c191692689051
reviewed_code_sha256: c7eaa38f5df385fd1ad6cd4b2fde29e38f1d4231c38c80aa9c76c2b8961ad154
reviewed_head: ed2ba1b250efaec9ce8f30e3ac0457ad9d15055f
findings_total: 2
findings_real: 2
findings_blocking: 1
tokens: 0
duration_min: 8
findings_fixed: 1
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada, com mandato de refutar, em duas rodadas"
nota: "tokens: 0 = não medido. A família task_manager_quota_fallback roda à parte, no notebook."
---

# Passada adversarial: `fix/lean-read-skips-local-list`

## O que muda

A leitura enxuta de um card (`item.read --lean`) deixa de listar todos os cards locais. Ela não mostra subtarefa nem relação, então a lista nunca mudava a resposta, e só atrasava a ficha da tela.

## Achados

1. **(blocking)** O piso da bancada ficava abaixo da contagem real, e apagar o caso novo passaria verde. Curado: 71 casos e 189 mutantes.
2. O segundo mutante também desliga a listagem do `hierarchy.subtask_list`. Fica declarado.

A saída antiga e a nova foram comparadas no provider falso (JSON, stderr e rc), com uma filha local pendente: iguais.

## Mutantes

São dois novos: o `--lean` volta a listar, e a leitura completa deixa de listar. Os dois morrem pelo motivo certo.

## Limites declarados

- Com o armazém local ilegível, o `--lean` deixa de avisar «lacuna»: ele nunca mostrou as filhas locais.
- O ganho de tempo na ficha se mede na página, depois do merge.
