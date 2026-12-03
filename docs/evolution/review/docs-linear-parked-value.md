---
branch: docs/linear-parked-value
pr: pendente
date: 2026-12-03
reviewed_diff_sha256: 175865b7bbce8cdc2d4a2c68ec7bd54f076949b310443b9e8f46ebe40f75eda5
reviewed_code_sha256: 16076788bc6d3e6a6ee0bff32b99b945b6a99fb42d1c30fcf0f83db2de15a964
reviewed_head: 57a0b24fb
findings_total: 26
findings_real: 24
findings_blocking: 0
tokens: 172878
duration_min: 12
findings_fixed: 24
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "subagente code-reviewer isolado, só leitura, cinco passadas no mesmo contexto"
nota: "tokens = contexto acumulado do refutador na última passada (o harness informa o total, não a soma por passada); duração = soma das cinco passadas, 11,6 min arredondado para 12 (476,6 + 88,1 + 15,0 + 47,4 + 71,3 s)"
---

# Passada adversarial: `docs/linear-parked-value`

## O que muda

O grafo `docs/onion/graph/linear-parked-2026-12.kg.yaml` (card SAC-764) ganha valor nos 193 nós de cards estacionados
do Linear, a partir dos backups integrais de 03/12:

- tema (`x_theme`, 17 temas);
- duplicados (6 `SUPERSEDES`, alvos `superseded`);
- dependências (17 `DEPENDS_ON` novas);
- dor e quem paga (`x_pain`);
- narrativa em português simples com glosa;
- 5 candidatos a fechar (`x_close_candidate`);
- 16 nós com `x_reopen_proposal`: 15 do topo mais o pai SAC-419.

A projeção legível fica em `docs/analysis/linear-parked-reopen-proposal-2026-12.md`. Nenhum card foi reaberto.

## Achados

Primeira passada (head 1f8e4d29e), 78 cards conferidos contra o backup: 20 achados, nenhum bloqueante.

- **9 a curar**, todos curados:
  - três candidatos a fechar que o próprio card desmente (488, 606, 424);
  - a dependência inventada 392→396;
  - ondas acima do teto de 3 PRs;
  - prazo do épico SAC-74;
  - exclusão do SAC-562 incoerente com a regra da janela;
  - o verbo `item.unarchive`, que não existe no `tm.sh`;
  - a fonte dos pontos do SAC-184.
- **11 menores**, todos curados:
  - P80 conformal de 2,83 h/ponto;
  - contagem das exclusões;
  - frase do SAC-402 rotulada como medida;
  - dor do SAC-560;
  - 535/506 rebaixado de duplicado para parecido;
  - quatro arestas inferidas removidas;
  - evidência do SAC-258;
  - ritmo das ondas;
  - glosas de catraca, campainha, batuta e resíduo;
  - temas do 688 e da VPS;
  - circularidade do grau declarada.

Segunda passada (75b326c6a): 4 achados.

- **Curados:**
  - o SAC-419 sumiu sem explicação, embora seja pai do SAC-509, ativo;
  - a dor do SAC-258 contradizia a evidência.
- **Não eram defeito:**
  - 37 contra 41 cards: eu conto só os fechados com início e conclusão;
  - o merge do onion-bridge#104 foi conferido no GitHub (MERGED 2026-11-12).

Terceira passada (714aaa765): o SAC-419 estava só no md e não no grafo. Curado.

Quarta passada (59573a2d5): a contagem do `x_value_pass` estava errada. Curado.

Quinta passada (57a0b24fb): APPROVED.

## Mutantes

Não se aplica: o PR é dado de grafo e projeção, sem código executável novo. Os gates rodaram sobre o grafo:

- `kg-radar.sh --integrity --schema`, rc 0;
- `kg-contract-check.sh`, rc 0;
- `ops/kg-vocab-ci.sh`, rc 0 (nenhum código novo sem termo);
- `projection-safety.sh` no grafo e no md, rc 0;
- `private-name-check.sh --base origin/main`, rc 0 (0 achados).

## Limites declarados

- O prazo usa um P80 de horas por ponto medido em só 4 cards: é provisório. O `velocity-meter.py` diria
  `insufficient_sample`.
- Os pontos de 12 dos 15 nós do topo foram estimados nesta proposta e precisam de validação ao reabrir.
- A ordem do radar é em parte circular, porque o grau conta arestas criadas nesta leitura. Isso está declarado no md.
- A volta do SAC-562 depende de o SAC-563 estar ativo, o que não foi medido daqui (sem API).
- O refutador rodou um `git fetch -q origin` no checkout principal: a escrita foi só nas refs remotas, e ele a declarou.
