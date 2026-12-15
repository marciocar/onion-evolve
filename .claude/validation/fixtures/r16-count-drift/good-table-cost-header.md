# Fixture de drift — caso GOOD (Regra 16, tabela de CUSTO com as grandezas no cabeçalho)

| Run | Agentes | Tokens | Duração | Nós | Tokens/nó |
|---|---|---|---|---|---|
| `wf_a` (varredura) | 106 | 7.771.867 | 30 min | 81 | ~96 mil |
| `wf_b` (primárias) | 12 | 960.982 | 14 min | 34 | ~28 mil |
| **Total** | **118** | **8.732.849** | **44 min** | **115** (+5 selos) | **~76 mil** |

`118` é o número de subagentes da rodada, não o inventário: a Regra 16 deve CALAR. Reproduz o
falso-positivo medido em 2026-12-15 na síntese messaging-standards-2026-11 (SAC-1303).
