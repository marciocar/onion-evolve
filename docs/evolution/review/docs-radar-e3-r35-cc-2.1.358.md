---
branch: docs/radar-e3-r35-cc-2.1.358
pr: pendente
date: 2027-01-01
reviewed_diff_sha256: 8b380f85fd98c3fba5747791b08676efd10834c22520e02189b8f8bec583e91e
reviewed_code_sha256: fb9af5ce8ce1fae0dd5f5c848567142d92bb4ad4c487a5ee63ba1ff2d75fe29a
reviewed_head: d20a38284d473e1ff4ab1778a839ba39b8659cc8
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
nota: "tokens e duration_min = 0: não medidos. O juiz leu e63fb90b9; d20a38284 é o mesmo conteúdo num commit só, mais as curas que ele deu por extenso (o nome trocado e a contagem de nós)."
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
