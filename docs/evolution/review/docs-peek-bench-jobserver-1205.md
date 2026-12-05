---
branch: docs/peek-bench-jobserver-1205
pr: 1846
date: 2026-12-05
reviewed_diff_sha256: c894c4e311129a21eb68a3e86f0b9373e767e8bcf0afd3c0b7964a29fddb6ee7
reviewed_code_sha256: 57ba8c0ee238e7ece5249a3b32a0e6d6a8b5150c6feedb39f2093051e6f2b337
reviewed_head: d30ce1846820b50defe569c99190973d6391f284
findings_total: 10
findings_real: 10
findings_blocking: 3
tokens: 208000
duration_min: 15
findings_fixed: 9
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: subagente refutador isolado (só leitura, sem o contexto da conversa), 2 passadas; antes, a conferência própria da sessão
nota: "Três rodadas: a conferência própria da sessão (3 achados de contagem e de trace, curados), a 1ª passada do refutador isolado sobre 3f9d0462 (REPROVA: 3 bloqueantes e 4 limites) e a 2ª sobre f9b8e5af4 (APROVA: 3 limites, curados em 6ba0390c4: backlog e procedência). tokens soma os relatórios do subagente (99,9k e 108k); duration_min é a soma aproximada."
---

# Passada adversarial: `docs/peek-bench-jobserver-1205`

## O que muda

Dois nós entram no `docs/onion/graph/peek-ledger-2026-11.kg.yaml`:
- a espiada de nível 1 `E_PEEK_BENCH_JOBSERVER_1205`, sobre o jobserver do GNU make e os PRs de dezembro de 2026 em torno do modo fifo do make 4.4;
- a decisão aberta `D_BENCH_JOBSERVER_FIFO_1205` do card SAC-812.

O `docs/backlog.md` foi regenerado.

## Achados

Conferência própria:
1. Menor: o Lobsters estava contado como 1 achado; foram 2. **Curado.**
2. Menor: o PR do rocm é de um fork. **Curado.**
3. Menor: um `trace:` com comandos subia a dívida `trace-not-a-path` de 1664 para 1665. **Curado.**

1ª passada isolada (3f9d0462, REPROVA):
4. **Bloqueante:** «16 PRs, todos pegam fichas». São 13 PRs e 3 issues, e há PRs no sentido oposto. **Curado.**
5. **Bloqueante:** «adotado fora do make». Só o spack foi mergeado; os outros estão abertos, fechados sem merge ou são de bot num fork. **Curado**: o texto diz «proposto» e dá o estado de cada PR.
6. **Bloqueante:** «dispensa um semáforo nosso». Sem make na cadeia, o core cria e serve o fifo. **Curado.**
7. Menor: faltava a contra-evidência do deadlock (ROCm/TheRock#9750). **Curado.**
8. Menor: os achados do hn-comments e do Lobsters são ruído. **Curado**, agora declarado.
9. Menor: a classificação two-way/3/low criava um override falso. **Curado**: two-way/4/med, nível 1 pela tabela.

2ª passada isolada (f9b8e5af4, APROVA):
10. Menor: o backlog estava defasado e o `verified_against` não dizia de onde vinham os estados dos PRs. **Curado** em 6ba0390c4.

## Mutantes

Não se aplica: o diff não traz maquinaria. O radar (`--integrity --schema`) sai 0, e o `peek-census.sh` lista a espiada sem `invalid`, só com o aviso de que passou do teto de chamadas (13 de 10).

## Limites declarados

- A conferência própria (achados 1 a 3) só checou contagens, não o sentido: foi a passada isolada que pegou os bloqueantes.
- A espiada não leu a documentação do make 4.4 nem a dos recursos locais do Bazel e do Buck2.
