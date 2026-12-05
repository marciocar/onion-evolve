---
branch: docs/peek-bench-jobserver-1205
pr: 1846
date: 2026-12-05
reviewed_diff_sha256: 73475fced92889d2d4dc66c5fc08223d8c0799df546bd0a0b67fb601d0abe914
reviewed_code_sha256: 7eab868034654519875c21313acec70a60e02a9395e61f501cd3a8d2c396f229
reviewed_head: 3f9d0462a271c7ff28f2374963e77b366e2d1dda
findings_total: 3
findings_real: 3
findings_blocking: 0
tokens: 0
duration_min: 5
findings_fixed: 3
verdict: FIXED
elenxo: false
reviewer: sessão do core, conferência própria das contagens contra a saída do community-peek.sh (sem refutador isolado)
nota: "PR só de grafo e projeção, pequeno: a passada foi a conferência de cada número do nó contra a saída medida; tokens 0 = não medido."
---

# Passada adversarial: `docs/peek-bench-jobserver-1205`

## O que muda

Dois nós no `docs/onion/graph/peek-ledger-2026-11.kg.yaml`: a espiada de nível 1 `E_PEEK_BENCH_JOBSERVER_1205` (jobserver do
GNU make e a adoção do modo fifo do make 4.4 fora do make, em dezembro de 2026) e a decisão aberta
`D_BENCH_JOBSERVER_FIFO_1205` do card SAC-812. `docs/backlog.md` regenerado.

## Achados

1. Menor: o Lobsters estava contado como 1 achado; foram 2 (o mesmo item nas duas primeiras consultas). **Curado.**
2. Menor: o nó dizia «rocm-libraries#6», e o PR é de um fork (haampie-llms/rocm-libraries). **Curado**, o fork é nomeado.

3. Menor: o nó trazia `trace:` com comandos, e o contrato KG-SSOT do pr-finalize mediu a dívida `trace-not-a-path` subindo de 1664 para 1665. **Curado**: o `trace` sai; os comandos já estão no `verified_against`.

## Mutantes

Não se aplica: sem maquinaria no diff. O radar (`--integrity --schema`) sai 0 e o `peek-census.sh` lista a espiada sem `invalid`.

## Limites declarados

- Sem refutador isolado: o diff é só grafo e projeção.
- A espiada não leu a documentação do make 4.4 nem a dos recursos locais do Bazel e do Buck2 (declarado no nó).
