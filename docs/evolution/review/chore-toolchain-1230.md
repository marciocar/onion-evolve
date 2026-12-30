---
branch: chore/toolchain-1230
pr: pendente
date: 2026-12-30
reviewed_diff_sha256: e1cd75304948419506338cf3f1c05226c0c3d91abde9d2579090929ed36fad1a
reviewed_code_sha256: b8cf78c2d7e63fa53edc8391e41772a4630d63b3b4453aada841f97008154e5a
reviewed_head: e5c0e3a35936deee5fd70d20dc2bb185b7c2aa87
findings_total: 0
findings_real: 0
findings_blocking: 0
tokens: 0
duration_min: 1
findings_fixed: 0
verdict: NO_FINDINGS
elenxo: false
reviewer: a própria sessão autora; sem leitura isolada
nota: "quatro linhas com um número de versão; o tamanho da prova segue o do risco"
---

# Passada: `chore/toolchain-1230`

## O que muda

O Node declarado sobe de 22.14.0 para 22.24.0 no `.nvmrc` e nas três citações dos docs. A 22.24.0 é a última da linha 22, com correções de segurança, e é a que já roda no servidor.

## Achados

Nenhum. Fora do histórico, nenhum outro arquivo cita a 22.14.0.

## Mutantes

Não se aplica: não há código.

## Limites declarados

- Sem leitura isolada, pelo tamanho da mudança.
- O Python dos serviços em /opt continua na 3.15.2 (KG-vps-974).
