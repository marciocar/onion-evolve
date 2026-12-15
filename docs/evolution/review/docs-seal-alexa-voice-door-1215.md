---
branch: docs/seal-alexa-voice-door-1215
pr: 1900
date: 2026-12-15
reviewed_diff_sha256: e6c5dbdcb28aa2fc56a6eef7b960e455ff591bdbf5ea32b21c5cd5e6c71cae21
reviewed_code_sha256: 5087a5f73914f941cb6ccf87dd383b5429f5f77bbff4aa49f6e3cf7520a8e068
reviewed_head: f2e6f3f74
findings_total: 8
findings_real: 8
findings_blocking: 2
tokens: 274774
duration_min: 8
findings_fixed: 5
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: refuter-isolated-1900
nota: "o commit f2e6f3f74 só move texto do rótulo à narrativa (teto de 280 do contrato), sem conteúdo novo; três passadas isoladas pelo mesmo agente separado, só leitura: a 1ª REJECTED (1 bloqueante), a 1ª de delta REJECTED (1 bloqueante), a 2ª de delta APPROVED (0 bloqueantes); radar --integrity --schema rc 0 em cópia mktemp nas três"
---

# Passada adversarial: `docs/seal-alexa-voice-door-1215`

## O que muda

Selo do core sobre o veredito «parquear» da curadoria para a porta de voz Alexa/Echo Show (SAC-1209), no grafo
docs/onion/graph/curation-verdicts-core-seal-2026-11.kg.yaml: o nó D_SEAL_ALEXA_VOICE_DOOR_PARK_1215 (decidido pelo
core, revisão do maestro pendente) e a evidência própria E_CURATION_ALEXA_VOICE_DOOR_SIGNAL_1213, lida na origin/main
da curadoria. O review_after do grafo foi para 2027-01-15. O grafo fica em 25 nós, no teto declarado.

## Achados

1ª passada (REJECTED):
1. (blocking, curado) A aresta TRACES_TO ia para E_CURATION_VERDICTS_SERIES_1111, a série de 11/11, que não cobre o veredito de 13/12. Cura: evidência própria e a aresta apontando para ela.
2. (non-blocking, curado) A data do selo se confundia com a da concordância.
3. (non-blocking, curado) O gatilho de reabertura era inventado; passou a ser o da curadoria (2 SUPERSEDES em torno de C_SUPERACAO_LOCAL_VOICE).
4. (non-blocking, curado) O review_after do grafo estava vencido.

1ª passada de delta (REJECTED):
5. (blocking, curado) «O core concordou em 13/12» contradizia E_CORE_CONCORDANCIA_PARQUEAR (recebida em 14/12). Cura: a data vem do nó da curadoria.
6. (non-blocking, limite) O gatilho lê as duas direções e pode disparar pela razão errada (objeção E4 da curadoria): declarado no rótulo.
7. (non-blocking, processo) A cura estava só na worktree local: o envio vem pelo pr-finalize.

2ª passada de delta (APPROVED):
8. (non-blocking, limite) «2026-12-14 UTC» acrescenta um fuso que o nó da curadoria não declara; o commit dela é de 14/12 00:15Z.

## Mutantes

Não se aplica: o PR não tem código, só nós de grafo; o radar --integrity --schema é o gate e saiu rc 0.

## Limites declarados

- Achado 6: o gatilho da curadoria lê as duas direções; o selo o adota com o limite dito no rótulo.
- Achado 8: a data «2026-12-14 UTC» é a do registro da curadoria; a concordância pode ter sido no fim de 13/12 UTC.
- Achado 7 é de processo e se fecha com o envio pelo pr-finalize.
