---
branch: docs/rnd-vertical-delphi-seal
pr: pendente
date: 2026-12-07
reviewed_diff_sha256: bdf48609075f91eb6642882f031c76df78c0149d3a634a29d66e6c38daea5957
reviewed_code_sha256: 0c1d32c3cddb97669e918b0934334da01eaa24c8e8d4cbde09afdbbbdda51088
reviewed_head: 17ada44a3
findings_total: 8
findings_real: 6
findings_blocking: 2
tokens: 68000
duration_min: 9
findings_fixed: 4
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente code-reviewer, só leitura), 3 passadas"
nota: "PR só de grafo: 3 selos de decisão do maestro (kg-decide-seal.sh) e 1 nó de espiada; commits de checkpoint com --no-verify, declarados"
---

# Passada adversarial: `docs/rnd-vertical-delphi-seal`

## O que muda

Três selos no `docs/onion/graph/onion-identity-2026-07.kg.yaml`, todos gravados pelo `kg-decide-seal.sh` com radar e contrato rc 0:
- `D_RND_VERTICAL_1207`: Delphi da vertical de P&D, 5 aceites;
- `D_SEAL_CHRONICLE_GENTS_STITCH_1207`: veredito COSTURAR do dissect da curadoria;
- `D_MONITOR_1207`: Delphi do monitor do ecossistema, com 5 aceites e a objeção da messaging resolvida no selo.

Um nó de espiada nível 1 (`E_PEEK_AGENT_SESSION_DASHBOARD_1207`) no `peek-ledger-2026-11.kg.yaml`.

## Achados

1ª passada, no head 4003fbf99: gates e guardas de privacidade rc 0.
- **BLOQUEANTE:** o `x_guard` do `D_MONITOR_1207` apontava o SAC-615, que não cobre o eliminatório. Curado no fc4826ca3: aponta o SAC-901.
- A narrative não registrava a objeção nem os dissensos. Curado.
- `x_peek_changed_decision: pending` com a decisão já selada. Curado para `"no"`.

2ª passada, no fc4826ca3:
- **BLOQUEANTE:** o critério com mutante estava só num comentário do SAC-901, que o refutador não lê. Curado na descrição do card.

## Mutantes

Não se aplica: o PR não traz código. A guarda prometida (bancada com mutante de página que escreve ou lê .env) é critério de aceite do SAC-901.

## Limites declarados

- O dissenso da vps-ops na P&D (default (c) depois do spike) não está na narrative do `D_RND_VERTICAL_1207`; ele está na síntese do Delphi e no card SAC-896.
- A aresta `D_MONITOR_1207 --TRACES_TO--> D_NORTHSTAR_NS1_KG` é fraca: o painel é observabilidade da batuta, não grafo.
- Não há external_edge da espiada para o selo do monitor; o vínculo está só no texto.
