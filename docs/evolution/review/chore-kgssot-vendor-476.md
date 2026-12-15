---
branch: chore/kgssot-vendor-476
pr: pendente
date: 2026-12-15
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: PREENCHA
findings_real: PREENCHA
findings_blocking: PREENCHA
tokens: 0
duration_min: PREENCHA
findings_fixed: PREENCHA
verdict: PREENCHA
elenxo: PREENCHA
reviewer: PREENCHA
nota: "passada isolada ainda não feita: tokens 0 = não medido; os campos PREENCHA esperam por ela"
---

# Passada adversarial: `chore/kgssot-vendor-476`


## O que muda

`vendor/kg-ssot` sobe de 4.75.0 para 4.77.0 pela tag oficial `kg-ssot-v4.77.0` (commit público 7c0a33a48ae7), com
`kg_vendor.py update --verify-attestation` e `check` rc 0 (1356 arquivos). A 4.76.0 foi um passo intermediário da
branch e não subiu sozinha. O `change` do `spec/release.json` diz class security, contract_changed true,
verdicts_changed true, advisories CVE-2026-142207.

- **PyYAML 6.0.5** no `requirements.txt` com hash. Depois do merge, o venv `~/.venvs/onion-core` se reinstala por ele.
- **Contrato v4.37**, só SHOULD: o perfil `x_event`, julgado só quando presente.
- **Efeito nos vereditos dos grafos do core: zero mudança.** Medido no GitHub sobre o mesmo corpus: a main 809be9da3
  com a 4.75.0 (run 49661512704) e esta branch com a 4.77.0 (run 49672683197). Os 299 grafos passam no MUST nas duas, e
  as 11 contagens SHOULD são idênticas. Ressalva: o SHOULD foi comparado pelo total de cada código, não grafo a grafo.
- **Linha de base do gate** (`.kg-ssot/gate`), regravada com `kg_gate.py --update` pelos `--exclude` do CI, sem aceitar
  regressão:
  - identidade em `contract.json`: contrato 4.36 para 4.37 e kit 4.73.0 para 4.77.0;
  - 8 registros regravados, só com hashes de nós que outros PRs já puseram na main: `curation-verdicts-core-seal-2026-11`,
    `federation-health-2026-07`, `memory-mechanisms-2026-11`, `merge-accel-2026-11`, `peek-ledger-2026-11`,
    `preflight-gap-2026-10`, `rito-task-manager-2026-09` e `tm-kg-provider-2026-12`;
  - 3 registros novos, com MUST e SHOULD vazios: `codetavern-factory-2026-12`, `hourly-diary-2026-12` e
    `transcript-search-2026-12`.

A passada isolada (refutador) está PENDENTE. Os campos PREENCHA esperam essa passada. Card SAC-1280.

## Achados

## Mutantes

## Limites declarados
