---
branch: fix/kg-vps-413-quota-bench-pool
pr: 1976
date: 2026-12-23
reviewed_diff_sha256: dc7d992c6eef4f0c3d8b2c98836dc7e067c6b9094b55eb52a27d4e1de990b52a
reviewed_code_sha256: 0b453bb3a6fc84dc58aa057d2a4f8607833a8f2b0c712b55bd430ff09d50ed79
reviewed_head: 32b215a84bd801cdcf96962deccd7eec422c0fce
findings_total: 7
findings_real: 7
findings_blocking: 0
tokens: 492293
duration_min: 0
findings_fixed: 2
verdict: APPROVED
elenxo: true
reviewer: "refutador isolado, só leitura, em clone temporário: o diff inteiro e depois o delta 718466c67..d7e2c62fb"
nota: "duration_min 0 = não medido no total; a 2ª passada levou cerca de 13 min. Tokens somados do transcrito, sem cache lido"
---

# Passada adversarial: `fix/kg-vps-413-quota-bench-pool`

## O que muda

- A bancada da queda por cota roda os 79 mutantes num pool fixo de até 4 vagas, com os mesmos casos, a mesma cópia
  limpa antes deles e um piso de 43 casos e 79 mutantes.
- A bancada do sinal de sessão ganha a cópia limpa que faltava desde o PR #1970.

## Achados

1. Mutante que estourava o tempo contava como mordido. Curado em parte: `TimeoutExpired` agora sai «não julguei».
2. `SystemExit(0)` dentro do trabalhador passava por verde. Curado.
3. Faltava piso para casos e mutantes. Curado: um a menos reprova.

O pool não deixa mutante sem rodar contar verde: exceção no trabalhador propaga e o juiz exige mortos = total.

## Mutantes

Família `task_manager_quota_fallback` em `LC_ALL=C`: 43/43 casos, 79/79 mutantes, cópia limpa verde, 406 s.

## Limites declarados

- O estouro ainda conta como mordida quando a espera de 60 s do `c_edit_during_send` vence e vira `AssertionError`.
  Exige um mutante já inerte e atraso acima de 60 s só naquela fase.
- O teto de 1200 s reprova como defeito, com rc 124, sem dizer que o tempo acabou, e deixa a pasta temporária.
- Dois mutantes dependem de janela de tempo.
- As até 4 vagas do pool contam como uma só no controle de carga da bancada.
- A folga de cerca de 20% até o teto, com a máquina disputada, não foi medida pelo revisor.
