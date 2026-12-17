---
branch: docs/decide-seals-1217
pr: 1927
date: 2026-12-17
reviewed_diff_sha256: b857632c4590d52142a2e4b905b50d00c6bfafcfddcaf9cc25dd90a26c1108d1
reviewed_code_sha256: 77fd76956712a735a0e045cdcc6d995781689875259dc4b281bbcbc4c788cb35
reviewed_head: b8e33536b
findings_total: 3
findings_real: 1
findings_blocking: 0
tokens: 105238
duration_min: 5
findings_fixed: 1
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado (agente separado, sonnet, só leitura em cópia mktemp)
nota: "O refutador conferiu os onze selos por parse YAML contra a origin/main, o radar em cada grafo e a projeção do backlog byte a byte; o contrato por grafo não imprimiu saída e fica NÃO MEDIDO."
---

# Passada adversarial: `docs/decide-seals-1217`

## O que muda

Onze selos de 2026-12-17: quatro decisões já entregues na main registradas como decididas, o desenho da versão do adotante aprovado, a pergunta do diário horário fechada (parte 2 no KG-61) e as cinco perguntas de lição só lembrada respondidas com «o core desenha» (KG-60).

## Achados

Três, nenhum bloqueante:
1. `reviewed_head` defasado (7a65649f0 contra o head b8e33536b): real, curado neste resíduo.
2. A `provenance` anterior vai para a narrativa no selo: comportamento documentado do selador, não defeito.
3. D_PULO_PELO_CARIMBO_NO_CACHE_1183 sem «verified_against anterior»: correto, não havia valor.

## Mutantes

Não se aplica: sem código.

## Limites declarados

O contrato KG-SSOT por grafo não imprimiu saída na cópia do refutador; o pr-finalize o mediu verde no head.
