---
branch: chore/vendor-kg-ssot-4.58.0
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: 742d9a56197cb8ffae8d0ab5f506e5c7632e919ce2b2e2f2ba93c21a40a5309a
reviewed_code_sha256: 9ea0ab1c7c779cda031596ca9cf3e0b909d1019b7c668fcf63953e27bcc48095
findings_total: 11
findings_real: 6
findings_blocking: 1
tokens: 278199
duration_min: 11
findings_fixed: 4
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose (refutador isolado, só leitura, sem o contexto da conversa)
nota: "atualização de dependência em caminho leve declarado: vendor kg-ssot 4.57.0 → 4.58.0 pelo kg_vendor.py; o PR não toca guarda nem catraca do merge; 1ª passada REPROVED, 2ª e 3ª passadas APPROVED sobre as curas"
---

# Passada: `chore/vendor-kg-ssot-4.58.0`

## O que muda
`vendor/kg-ssot` 4.57.0 → 4.58.0 (tag `kg-ssot-v4.58.0`, 1099 arquivos), contrato v4.29, só SHOULD.
- `integrity.trace-not-a-path`: 1664 ocorrências medidas na 1ª rodada; as sem mudança entram como dívida do contrato.
  Cinco perguntas tocadas tinham `trace:` em prosa: viraram o caminho, e o texto antigo foi para o `verified_against`.
  A base grava 1659.
- `integrity.answered-question-open`: 45 perguntas. 11 fechadas, 9 curadas por aresta (em 8 a pergunta
  `TRACES_TO` a decisão de onde nasceu, e num desses casos a segunda aresta virou `CONSTRAINS`; na 9ª, a de vários
  grafos, a pergunta segue aberta e a decisão passa a `CONSTRAINS`) e 25 aceitas.
  As 25 têm **um motivo só**, o registro «contract v4.29: answered questions still open», não um por pergunta.

## Achados do refutador
1. **O selo de `Q_KG_MULTI_GRAPH_VIEW_0904` não decidia tudo** (raiz do backlog, console com vários arquivos e
   normalização da atenção). Real, bloqueava. A 1ª cura, um nó novo (2ª passada APPROVED), estourou o teto de nós do
   grafo (REGRA 58). Cura final, a alternativa que o próprio refutador deu: a pergunta é reaberta, a narrativa diz o
   que falta e a aresta vira `CONSTRAINS`.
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

## Achado do pr-finalize
11. **REGRA 100 acusava `ops/x.sh` no CHANGELOG do vendor**, um caminho de exemplo do upstream. O baseline só encolhe
    e o vendor não se edita. Curado no `ops-citation-travel-check.sh`: dentro de `vendor/kg-ssot/`, `ops/<arquivo>` que
    não existe no core cala; o que existe segue acusado. Caso (xxvi), 26/26, e o mutante sem o filtro reprova.
    Teto declarado no comentário: script do core já removido passa, e citação com curinga é testada ao pé da letra
    (apontado pela 3ª passada). 3ª passada isolada: APPROVED (sem o filtro, só o caso (xxvi) reprova; sem a restrição
    ao vendor, a bancada cai a 18/26).

## Catraca
O PR atualiza vendor, grafos, a base `.kg-ssot/gate/`, a `kg-grammar.md` e o checador da REGRA 100; nenhum caminho de `_guard_paths` do
`ops/pr-merge-verified.sh`.
