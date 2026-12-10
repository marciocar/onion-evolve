---
branch: docs/seal-second-brain-1210
pr: pendente
date: 2026-12-10
reviewed_diff_sha256: 26eb178c0d794850d74802d80866d2a8dfb5dd2650c50e4e3fae219cec1299e0
reviewed_code_sha256: f8fc3b4fdc29134b6c6220f1b9fc7906744347844427fb02bd6e20c622c42d0a
reviewed_head: 64833ff5c
findings_total: 0
findings_real: 0
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 0
verdict: NO_FINDINGS
elenxo: false
reviewer: "o próprio Delphi second-brain-1210 (3 rodadas, 7 sessões: core, company-brain, onion-central, onion-messaging, onion-kg-ssot, um adotante privado, onion-curation), que refutou a proposta antes da pergunta ao maestro; não houve passada separada sobre o diff"
nota: "PR só de grafo (um nó de decisão selado pelo kg-decide-seal.sh, que já roda radar, contrato e lint de nomes antes de aceitar). A refutação foi o próprio Delphi: na rodada 3 as 7 sessões aceitaram e nenhuma objetou. Tokens e duração em 0: o custo do Delphi não foi medido em separado e o selo é escrita determinística de 0 tokens."
---

# Passada adversarial: `docs/seal-second-brain-1210`

## O que muda

Entra no grafo `second-brain-company-brain-2026-11` o nó `D_SECOND_BRAIN_SHAPE_DELPHI_1210`, selado `done`
por decisão do maestro de 2026-12-10 (síntese do Delphi como está e TTL de 30 dias para o dado bruto de
terceiros), com `DEPENDS_ON` para `D_SECOND_BRAIN_CENTRAL_FRAME_1208` e `CONSTRAINS` para
`D_SECOND_BRAIN_VERTICAL_2026_11`. O teto do grafo sobe de 73 para 74 nós, justificado no `meta:`.

## Achados

Nenhum sobre o diff. A refutação da decisão foi o próprio Delphi: posições independentes, crítica cruzada e
convergência, sem objeção na rodada 3. O selador passou radar `--integrity --schema` (exit 0), contrato do
kg-ssot (rc 0) e lint de nomes sem achado novo.

## Mutantes

Não se aplica: o diff é dado de grafo, sem código. A guarda que julga o nó (radar, contrato e lint de nomes)
é do selador e tem bancada própria no `lint-selftest.sh`.

## Limites declarados

- **Defeito de condução do Delphi**: a condutora (o core) mandou a rodada 3 antes de enviar às sessões a
  crítica cruzada anonimizada da rodada 2. As sessões aceitaram a síntese sem ver o anon da rodada 2, e a
  posição do core não é independente. Está declarado na narrative do nó.
- A citação de `Q_BRAIN_DELEGATED_PRIVILEGE` aponta um nó do grafo do company-brain, fora deste repo: o
  radar do core não a resolve.
- Consenso não é verdade: as 7 sessões leem parte do mesmo corpus, e as confianças são declaração delas.
