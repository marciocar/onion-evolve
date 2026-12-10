---
branch: docs/research-central-conversa-brain
pr: pendente
date: 2026-12-10
reviewed_diff_sha256: 3c9cd779682f08491aa90058f0fc49055d2bcdfda8ae563c6838f001cd694e1d
reviewed_code_sha256: d752f7de7dd8385697fc2abe367248785ad946569b23fdbd0bde8b429eb6fbca
reviewed_head: 7d7f5aa3a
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

Entra o grafo `central-conversa-brain-2026-12` (65 nós, 125 arestas, radar exit 0 antes e depois da edição),
a `SYNTHESIS.md` como projeção dele, o relatório `docs/analysis/central-conversa-brain-2026-12.md` e o
`docs/backlog.md` regenerado com os nós abertos. O `kg-read-index.tsv` vem do auto-fix da REGRA 84.

Únicas edições no grafo depois do run, ambas em `trace:` já existente (todos os 65 nós tinham `trace:`, e
uma segunda chave a repetiria): o `trace:` do `E_LACUNAS_CENTRAL_CONVERSA_2026_12` passou a apontar a
SYNTHESIS (antes apontava o próprio grafo, que segue na `provenance.source`), e o do
`Q_CENTRAL_CONVERSA_BRAIN_2026_12` ganhou o caminho do relatório no mesmo valor.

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
- Nenhuma passada separada sobre o diff foi rodada.
