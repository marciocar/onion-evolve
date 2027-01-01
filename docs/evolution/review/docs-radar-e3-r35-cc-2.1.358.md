---
branch: docs/radar-e3-r35-cc-2.1.358
pr: pendente
date: 2027-01-01
reviewed_diff_sha256: 68c7c77445aaf357fd6759f8e5209e2c4e0b3dad5ddb60fb9ea7fce76314591d
reviewed_code_sha256: c79258ab5dcae36ba30f46c7483d9ac0da0917855e3a6e37735855952d1d0dd6
reviewed_head: 10b72815d5f01ca1422572440be00fa77d7e4c90
findings_total: 17
findings_real: 17
findings_blocking: 1
tokens: 0
duration_min: 0
findings_fixed: 17
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "juiz isolado (opus não-fork, effort high) que não escreveu a rodada, em três leituras"
nota: "tokens e duration_min = 0: não medidos. O juiz leu e63fb90b9; depois dele entraram só as curas que ele deu por extenso (o nome trocado e a contagem de nós) e as siglas escritas por extenso nos rótulos e narrativas, pedidas pelo gate de nomes."
---

# Passada adversarial: `docs/radar-e3-r35-cc-2.1.358`

## O que muda

Três rodadas do radar do Claude Code (r33, r34 e r35), a baseline do eixo E3 na 2.1.358, a espiada de como outros
frameworks seguem versões e três linhas de documentação. Nenhum código.

## Achados

- **Bloqueante, curado:** a r33 citava pelo nome um serviço da configuração local, que não está na main. Trocado por uma
  descrição, e os commits locais foram juntados antes do push.
- **Seis exageros, curados:** contagem da sonda, condição do revisor do CI (no nó e no SUPERSEDES), limites do `/goal`,
  alcance das skills por MCP e obstáculos da sandbox.
- **Dez omissões ou afirmações velhas, curadas:** síntese ausente, SUPERSEDES do revisor, SubagentStop, duas novidades da
  2.1.354, quatro pontos da r34 (na nota datada dela), a baseline do E3 e o modelo primário no `agent-orchestration.md`.

## Mutantes

Não se aplica: só documento e grafo.

## Limites declarados

- limite: a r33 e a r34 foram julgadas em dezembro pelos juízes delas; aqui só se conferiu o que envelheceu.
- limite: as fontes dos outros frameworks na espiada não foram relidas pelo juiz, só as do gstack.
- limite: o exemplo de modelo do `claude-code-specialist.md` segue no Opus 5.5 e vai no PR de código do KG-360.
