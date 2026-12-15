---
branch: chore/kgssot-vendor-476
pr: pendente
date: 2026-12-15
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: PREENCHA
findings_real: PREENCHA
findings_blocking: PREENCHA
tokens: PREENCHA
duration_min: PREENCHA
findings_fixed: PREENCHA
verdict: PREENCHA
elenxo: PREENCHA
reviewer: PREENCHA
nota: ""
---

# Passada adversarial: `chore/kgssot-vendor-476`


## O que muda

`vendor/kg-ssot` sobe de 4.75.0 para 4.76.0 pela tag oficial `kg-ssot-v4.76.0` (5ea96854f201), com
`kg_vendor.py update` e `check` intacto (1342 arquivos, nenhum novo). O `change` do `spec/release.json` diz class
feature, contract_changed false, verdicts_changed false, scope «release change.scope»; o contrato segue v4.36. Em
`spec/` mudam só `release.json` e `kg-contract-identities.json` (a tag nova na identidade v4). O CHANGELOG pede
que consumidor com lista fechada do 1º token do `change.scope` aceite `release`; medido no core, nenhum leitor
confere essa lista (os do `release.json` leem `version` e `tag`). Radar de integridade rc 0 sobre 302 grafos
(`git ls-files '*.kg.yaml' | kg-fixture-paths.sh --filter`), REGRA 52. Card SAC-1280.

A passada isolada (refutador) está PENDENTE: é do core. Os campos PREENCHA esperam essa passada.

## Achados

## Mutantes

## Limites declarados
