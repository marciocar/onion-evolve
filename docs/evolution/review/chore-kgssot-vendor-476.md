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

`vendor/kg-ssot` sobe de 4.75.0 para 4.77.0 pela tag oficial `kg-ssot-v4.77.0` (commit público 7c0a33a48ae7), com
`kg_vendor.py update --verify-attestation` e `check` rc 0 (1356 arquivos). A 4.76.0 foi um passo intermediário da
branch e não subiu sozinha. O `change` do `spec/release.json` diz class security, contract_changed true,
verdicts_changed true, advisories CVE-2026-142207.

- **PyYAML 6.0.5** no `requirements.txt` com hash. Depois do merge, o venv `~/.venvs/onion-core` se reinstala por ele.
- **Contrato v4.37**, só SHOULD: o perfil `x_event`, julgado só quando presente.
- **Efeito nos vereditos dos grafos do core:** PENDENTE da medição no GitHub.

A passada isolada (refutador) está PENDENTE. Os campos PREENCHA esperam essa passada. Card SAC-1280.

## Achados

## Mutantes

## Limites declarados
