---
branch: docs/member-onion-construction
pr: pendente
date: 2026-12-21
reviewed_diff_sha256: 75a9d444c197193d45673b4bb1b669ebf9a60d65ddd9bab6cb40d3b48789cbd1
reviewed_code_sha256: c6b7469830e2f0de69f580c7059112c56a35eff9e16bf6a95ac3e00307d2ac0f
reviewed_head: 5b3b032e3
findings_total: 7
findings_real: 5
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 1
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: refute-member (opus, passada isolada em cópia mktemp)
nota: "tokens e duração NÃO MEDIDOS: o agente foi parado depois da 2ª passada sem o relatório de uso; 1ª passada REPROVOU (B1), 2ª passada só do delta APROVOU"
---

# Passada adversarial: `docs/member-onion-construction`

## O que muda

Registra a onion-construction como peça do ecossistema no `members.yaml`, com a KB
`docs/evolution/federation/world-factory-and-construction.md` e o nó D_WORLD_CONSTRUCTION_PIECE_1221 no grafo de
identidade.

## Achados

- **B1 (bloqueante, curado em 5b3b032e3):** a KB chamava a onion-factory-notebook de dona do render e dizia que
  nenhuma peça escreve no repo da outra. Ela não é membro: é sessão auxiliar da fábrica, sem merge, e os PRs do
  render moram no repo da fábrica. A KB e o rótulo do nó foram reescritos; o radar deu rc 0 e nenhuma projeção
  carrega o rótulo antigo.
- **N1 (não bloqueante):** o nó D_OWNER_MERGE_FALLBACK_PRIVATE_REPOS_1221 é exceção sem guarda.
- **N2 (não bloqueante):** a KB mora fora de docs/knowledge-base.
- **N3 (não bloqueante):** «não faz merge» não tem mecanismo; a trava do merge identifica a dona pelo cwd.
- **N4 (não bloqueante):** a personality_summary do members.yaml não diz «auxiliar».
- Dois achados da 1ª passada foram descartados como não reais (findings_total 7, findings_real 5).

## Mutantes

Não se aplica: o diff é registro e documentação, sem código de guarda.

## Limites declarados

- L1: o checkout do core no notebook não foi medido.
- L2: o lint cheio não rodou por causa da carga da VPS; os helpers das REGRAS 119 e 121 deram rc 0.
- N1, N3 e N4 ficam como limites até um card de guarda: nenhum muda o veredito do registro.
