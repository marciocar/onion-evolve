---
branch: chore/vendor-kg-ssot-4.58.0
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: 34636215430d0a0331c2ce09861c42a47cebd44ac49f15dc52d40cb52f55d0b0
reviewed_code_sha256: 3280dfb4235e17061e2aa8b91c72e29d4c9deb1388527dd004d1e4f6436230e0
findings_total: 10
findings_real: 5
findings_blocking: 1
tokens: 246046
duration_min: 9
findings_fixed: 3
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose (refutador isolado, só leitura, sem o contexto da conversa)
nota: "atualização de dependência em caminho leve declarado: vendor kg-ssot 4.57.0 → 4.58.0 pelo kg_vendor.py; o PR não toca guarda nem catraca do merge; 1ª passada REPROVED, 2ª passada APPROVED sobre a cura"
---

# Passada: `chore/vendor-kg-ssot-4.58.0`

## O que muda
`vendor/kg-ssot` 4.57.0 → 4.58.0 (tag `kg-ssot-v4.58.0`, 1099 arquivos), contrato v4.29, só SHOULD.
- `integrity.trace-not-a-path`: 1664 ocorrências medidas na 1ª rodada; as sem mudança entram como dívida do contrato.
  Cinco perguntas tocadas tinham `trace:` em prosa: viraram o caminho, e o texto antigo foi para o `verified_against`.
  A base grava 1659.
- `integrity.answered-question-open`: 45 perguntas. 12 fechadas, 8 curadas por direção de aresta (a pergunta
  `TRACES_TO` a decisão de onde nasceu; num dos casos a segunda aresta virou `CONSTRAINS`) e 25 aceitas.
  As 25 têm **um motivo só**, o registro «contract v4.29: answered questions still open», não um por pergunta.

## Achados do refutador
1. **O selo de `Q_KG_MULTI_GRAPH_VIEW_0904` não decidia tudo** (raiz do backlog, console com vários arquivos e
   normalização da atenção). Real, bloqueava. Curado: `Q_KG_MULTI_GRAPH_RESIDUE_1129`. 2ª passada APPROVED.
2. **A medida de fidelidade da persona ficou sem nó aberto.** Real, não bloqueava. Curado:
   `Q_PERSONA_FIDELITY_MEASURE_1129`. Os demais restos vivos apontados (A2A empresa, Zoho, Nanochat) têm nó; a
   sequência «depois B» do Second Brain fica só na decisão.
3. **Texto velho nas fechadas** («Segue open», «PERMANECE ABERTA»). Real, não bloqueia, não curado: o texto é
   histórico, e o fechamento está datado no `verified_against`.
4. As 8 inversões, o `CONSTRAINS` e os 5 `trace` se sustentam (achados 4 a 6). Não são defeito.
7. **Candidatas a fechar num passo seguinte:** quatro perguntas de guarda «aberta até o merge humano» (vetos no
   adotante, veto do ato de deploy, diff sem nome privado, citação não conferível). Real, não bloqueia, não curado:
   pede medir o merge e a passada adversarial de cada uma.
8. A base do gate não esconde outra regressão. Não é defeito.
9. As duas linhas novas da `kg-grammar.md` batiam com o leitor, com duas omissões. Real, curado.
10. `docs/backlog.md` defasado no commit revisado: o `pr-finalize` regenera.

## Catraca
O PR atualiza vendor, grafos, a base `.kg-ssot/gate/` e a `kg-grammar.md`; nenhum caminho de `_guard_paths` do
`ops/pr-merge-verified.sh`.
