---
branch: docs/research-central-conversa-brain
pr: pendente
date: 2026-12-10
reviewed_diff_sha256: 1cefb1803cf0062ad9156a8f8ec018b5c635c3041ace21a27ee596109032db5a
reviewed_code_sha256: 246e0bde8d763cf0159178d75e3d2ffe4725d3a12e4d2c2732f0c8a4c134c9ce
reviewed_head: 61e97f42d
findings_total: 6
findings_real: 6
findings_blocking: 0
tokens: 12138536
duration_min: 24
findings_fixed: 6
verdict: FIXED
elenxo: false
reviewer: "Verificação adversarial do próprio workflow /onion-research (run wf_5544e4be-161): votação 3/2 por claim na fase Verify e verificador separado, que não escreveu o grafo, rodando radar e contrato no write(KG)"
nota: "A passada adversarial deste PR é a do próprio run, não uma passada separada sobre o diff. Na Verify, 40 claims foram à votação de 3 juízes (2 refutam): 6 refutadas, todas por fonte fraca ou formulação esticada, e nenhuma virou nó de evidência. Cada refutação trouxe superação, e as 6 viraram nós C_SUPERACAO_20261210_* com a formulação corrigida, por isso findings_fixed é 6 e nenhuma bloqueia. O verificador separado aprovou o grafo na 1ª tentativa (writeAttempts 1, radar exit 0). Sem modo decision, não houve Elenxo. Tokens e duração são os do run inteiro (a passada não tem custo separado medido)."
---

# Passada adversarial: `docs/research-central-conversa-brain`

## O que muda

Entra o grafo `central-conversa-brain-2026-12` (69 nós, 129 arestas, radar exit 0 antes e depois das edições),
a `SYNTHESIS.md` como projeção dele, o relatório `docs/analysis/central-conversa-brain-2026-12.md` e o
`docs/backlog.md` regenerado com os nós abertos. O `kg-read-index.tsv` vem do auto-fix da REGRA 84.

Edições no grafo depois do run:

- dois `trace:` já existentes trocados (todos os 65 nós do run tinham `trace:`, e uma segunda chave a
  repetiria): o do `E_LACUNAS_CENTRAL_CONVERSA_2026_12` aponta a SYNTHESIS (antes, o próprio grafo, que segue
  na `provenance.source`) e o do `Q_CENTRAL_CONVERSA_BRAIN_2026_12` aponta o relatório (antes, o grafo
  `second-brain-company-brain-2026-11`, que segue ligado pela `external_edges` do `Q_`);
- carimbo (`verified_at` e `verified_against`) no `Q_`, que nasceu `done` sem ele (REGRA 58, achada na 2ª rodada
  do pr-finalize);
- 4 nós de termo (`T_CENTRAL_PRIORITY_P1`, `_P2`, `_P3` e `T_BM25`, com `x_term`) e 4 arestas `TRACES_TO`
  ao `Q_`.

As duas edições curam a 1ª rodada do pr-finalize, que parou no contrato KG-SSOT: a minha 1ª versão dos
`trace:` era prosa (dívida `trace-not-a-path` de 1664 para 1666), e o lint de nomes achou `P2` e `BM25` sem
termo. Uma lista no `trace:` também reprova (MUST `form.type.node.trace`), embora o `.claude/rules/kg-grammar.md`
diga «ou lista deles»: a regra e o contrato divergem.

## Achados

As 6 claims refutadas na votação 3/2 (nenhuma entrou como evidência; cada uma tem superação no grafo):

1. Queda de acurácia em memória interativa longa (arXiv 2410.10813, voto 1-2): virou formulação datada.
2. Clarificar só quando a entrada é ambígua (arXiv 2410.13788, 1-2): em empate, preferir a resposta direta.
3. Falhas multi-hop previsíveis pela estrutura (arXiv 2609.22056, 1-2): só com reranking por juiz LLM.
4. Desalinhamento pergunta e contexto sustenta clarificar ou recusar (arXiv 2403.01193, 0-3): superado por
   "Sufficient Context" e perguntas de clarificação.
5. Melhor detector de suficiência é escore de busca (arXiv 2610.40966, 0-3): o leitor que lê o contexto vence.
6. Embeddings retêm as permissões da origem (pinecone.io, 1-2): filtro de autorização em toda recuperação.

## Mutantes

Nenhum: o PR não traz código. O que foi conferido é o dado: radar antes e depois da edição dos `trace:` e a
REGRA 29 (`kg-provenance-coverage.sh`) sem acusar a SYNTHESIS nem o relatório.

## Limites declarados

- 63 claims cortadas por `maxVerify` e 32 fontes cortadas por `maxFetch` não passaram por juiz nenhum; estão
  nomeadas na SYNTHESIS e não viraram nó.
- A coluna «a central já tem» vem da descrição da pergunta, não da leitura do código da onion-central.
- Divergência entre o resumo do sintetizador (memória em P1) e o grafo (memória em P0): a projeção segue o grafo.
- Sem termo `T_CENTRAL_PRIORITY_P0`: ele deixava ambíguo o `P0` do `backbone-piece-shape-2026-11`. O `P0`
  deste grafo resolve pelo termo do `problem-formula-2026-11` (severidade de incidente), sentido errado que o
  lint não pega (teto declarado no `ops/kg-vocab-ci.sh`).
- Nenhuma passada separada sobre o diff foi rodada.
