---
branch: chore/vendor-kg-ssot-4.58.0
pr: 1797
date: 2026-11-29
reviewed_diff_sha256: e7bf7451d0c8cc7b142c6958647c6f669f4d0f47a43c4cbe9c392706f5e7efae
reviewed_code_sha256: 9b3132263784107fb1539620d3805403ada4de3f62b4d133577da2869711fcfe
findings_total: 27
findings_real: 22
findings_blocking: 0
tokens: 413242
duration_min: 24
findings_fixed: 12
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose (refutador isolado, só leitura, sem o contexto da conversa)
nota: "atualização de dependência (vendor kg-ssot 4.57.0 → 4.58.0) mais a cura do selador do /meta:decide que o contrato v4.29 quebrou; 4 bloqueadores ao longo das passadas, todos curados (findings_blocking 0 no estado final); 5ª passada APPROVED; o PR toca guarda (linhas fecho do moat-targets): merge do maestro"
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

## O CI e o selador
12. **O CI reprovou cinco superfícies** que o pré-voo não roda: o selador (`decide` s17), a semente de adoção, o molde de
    update, uma fixture do escritor de grafo e a contagem do selftest da REGRA 100. Real, bloqueava o CI. Causa do
    selador medida antes da cura: rc 3, o contrato acusava `integrity.answered-question-open` no grafo selado.
    Curado; a 1ª cura fechava a pergunta por padrão.

## 4ª passada (REPROVED, 8 achados)
13. **`--partial` reescrevia a narrative de outro nó** (a troca valia no arquivo inteiro). Bloqueava. Curado: a troca
    fica no bloco `edges:` e o YAML antes e depois é conferido.
14. **O selo fechava a pergunta que é guarda de outra decisão.** Bloqueava. Curado: rc 2.
15. **Fechar por padrão fechava pergunta não respondida** («Depois» fechava). Bloqueava. Decisão do core, opção A:
    `--answers` ou `--partial`, e sem uma das duas rc 2 antes de escrever.
16–20. Pergunta `PROD` (rebaixada a DEV), pergunta `confirmed` (agora pendente), casos de bancada e doutrina: curados.
    Texto velho no `label` e na `narrative` da pergunta fechada: não curado (card filho).

## 5ª passada (APPROVED)
21–27. Não bloqueiam, no card filho SAC-610: guarda de decisão em outro grafo; dono `superseded` ainda trava;
    comandos sugeridos sem as flags; `edges:` com comentário recusa o `--partial`; arestas repetidas; bancada sem caso
    para `SUPERSEDES`, `--batch` e campo cego; texto velho no nó fechado. A família `decide` não rodou no clone do
    refutador (teto de carga); rodou local, com `seed_adoption_graph`, `adopter_shape`, `ops_citation_travel` e
    `decide_delphi`: 147 passaram, 0 falharam.

## Painel
O painel do `/meta:decide` não leva `--answers`/`--partial`: o selo volta recusado, sem escrever. O campo precisa ser
por opção (SAC-610).

## Catraca
**O PR toca caminho de guarda do merge.** O `_guard_paths` do `ops/pr-merge-verified.sh` soma à lista fixa as linhas
`fecho` do `ops/moat-targets.tsv`, e três arquivos do PR estão lá: `.claude/validation/kg-decide-seal.sh`,
`.claude/validation/lint-selftest.sh` e `.claude/validation/ops-citation-travel-check.sh`. Por decisão do core nesta
frente, o merge é do maestro. As redações anteriores deste resíduo diziam o contrário, por conferir só a lista fixa.
