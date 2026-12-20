---
branch: feat/sac-1510-baton-all-sources
pr: pendente
date: 2026-12-20
reviewed_diff_sha256: 467674a0b16adf991133706251f424ceb54eb45bdada7ce3ea163df2d96d1a70
reviewed_code_sha256: 3f8e3a300ab51d2a7a365af6d826605b36548fd4a20e4bbece21b734ec8cb0cf
reviewed_head: 2da3e68b5
findings_total: 8
findings_real: 1
findings_blocking: 0
tokens: 60000
duration_min: 9
findings_fixed: 1
verdict: FIXED
elenxo: true
reviewer: sonnet isolado (ref1510), duas passadas
nota: "tokens estimados (~8 chamadas na 1ª passada e 3 na 2ª); a 2ª passada leu só o delta 9c0f7b601..2da3e68b5"
---

# Passada adversarial: `feat/sac-1510-baton-all-sources`

## O que muda
O baton-pulse soma ao backlog os cards abertos do armazém local de queda por cota (quota-fallback.py local.pending), com a mesma régua de prioridade e os mesmos filtros; deduplica por id remoto, título igual e id repetido; declara a fonte (linear ou kg-local) em cada oferta, DESPACHAR e degrau da escada; armazém ilegível vira lacuna «backlog kg-local NÃO MEDIDO».

## Achados
1. (non-blocking) Título com metacaractere de shell: vai por JSON ao python, nada executa (medido com $(touch …)).
2. (non-blocking) Fail-open coberto: ausente, rc≠0, timeout, saída vazia ou JSON torto viram lacuna; armazém inexistente é zero legítimo.
3. (non-blocking) Dedupe só local contra provider por título; dois locais iguais seguem separados; Done cortado pelo filtro de estado.
4. (non-blocking) ce2 e mutante não vazios; mutante do caso co reancorado.
5. (real, curado em 2da3e68b5) TM_LOCAL_ROOT no regex de override acusava falso «NÃO é a medição de produção» em produção.
6. (non-blocking) Provider ilegível: backlog NÃO MEDIDO mesmo com local legível (conservador).
7. (non-blocking) Sha estável por construção; não medido entre duas batidas reais.
8. (non-blocking) Doc bate com o código; não menciona o gate de pronto/espera para locais (o código aplica).

## Mutantes
(ce2 MUT): tirar `_ingest(_liss,'kg-local')` reprova o caso. No vivo, a factory volta a mostrar só SAC-1511.

## Limites declarados
- Provider ilegível mantém o backlog NÃO MEDIDO mesmo com o local legível.
- Dedupe por título é igualdade exata.
- Leitura local sem cache, ~0,4 s com 173 cards.
- A escada do core fica mais longa (73 cards locais prontos).
- Estabilidade do sha entre batidas reais não medida.
