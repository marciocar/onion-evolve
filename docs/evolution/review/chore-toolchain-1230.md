---
branch: chore/toolchain-1230
pr: 2081
date: 2026-12-30
reviewed_diff_sha256: f335c72ff6e2acfecd5e1699c43e9fbd98d04034a3e108c84d206fe8a80a6160
reviewed_code_sha256: 5c413e817d92e24fd454239be2b8b1e5f2d16599798ccf55a2ee2a2c0e68cb6f
reviewed_head: d16210058af8f04a62dabdfdb7fdc93c7050b650
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 61535
duration_min: 3
findings_fixed: 3
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: leitor isolado (subagente), só leitura
nota: "três leituras do mesmo leitor: a 1c82a28e, o delta até a f246672b e o delta até a d1621005, todas aprovadas; tokens é o total que o harness informou na última"
---

# Passada adversarial: `chore/toolchain-1230`

## O que muda

- O Node do repositório sobe de 22.14.0 para 22.24.0 no `.nvmrc`. É a última da linha 22, com correções de segurança, e a que já roda no servidor.
- Nos guias, o mínimo passa de 22.14.0 para 22.20, o que o `site/package-lock.json` pede, com a 22.24.0 como recomendada.

## Achados

Nenhum bloqueava.

- **Curado:** a primeira versão exigia a 22.24.0 de quem instala o Onion, sem motivo.
- **Curado:** a segunda baixava o mínimo para 22, abaixo do que o site pede.
- **Curado:** este registro dizia que não houve leitura isolada.
- **Fica, anterior a este PR:** um exemplo em `.claude/agents/development/nodejs-specialist.md` cita Node 20 ou superior.

## Mutantes

Não se aplica: não há código.

## Limites declarados

- O build do site não foi rodado com a 22.24.0.
- O Python dos serviços em /opt continua na 3.15.2 (KG-vps-974).
