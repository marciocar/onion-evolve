---
branch: chore/sac-1514-register-onion-factory
pr: pendente
date: 2026-12-20
reviewed_diff_sha256: pendente
reviewed_head: e076b99d0
findings_total: 2
findings_real: 2
findings_blocking: 2
tokens: 0
duration_min: 5
findings_fixed: 2
verdict: FIXED
elenxo: false
reviewer: lint-artifacts (REGRAS 66 e 92) e conferência do core
nota: "caminho trivial (registro de membro); sem refutador isolado: o juiz é o validador do registro (members-validate) e a REGRA 92; tokens 0 = não medido"
---

# Passada adversarial: `chore/sac-1514-register-onion-factory`

## O que muda
O repo privado onion-factory entra no members.yaml com owner_session onion-factory e sponsor maestro, e na tabela do ecosystem-naming-map.md.

## Achados
1. (blocking, curado) REGRA 92: registro `adopted` com carimbo `adopted` não é par permitido; o registro passou a `standalone` (par standalone→adopted).
2. (blocking, curado) REGRA 66: faltava `specializations` e a linha no mapa de nomes; acrescentados.

## Mutantes
Não se aplica (documento de registro, sem código).

## Limites declarados
- O onion_version registrado (496895c3afb4) é o pin da adoção; envelhece com o próximo --update.
