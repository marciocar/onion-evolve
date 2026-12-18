---
branch: research/kg-79-second-company-brain
pr: pendente
date: 2026-12-18
reviewed_diff_sha256: 89721223454e82256360be04e9e5374dde894bc7ea6d8d10ede8ee8023b0ed1c
reviewed_code_sha256: da17d3c4c35a153aa312bc0b6d3eb31ff7a00f9b4d449c7ef376ea2c9a31c085
reviewed_head: 370db6b91c50cde1e633ffcecc2afb203877ad6b
findings_total: 7
findings_real: 7
findings_blocking: 0
tokens: 396309
duration_min: 6
findings_fixed: 3
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador general-purpose novo, só leitura em mktemp, default REPROVADO; 3 rodadas (a 2ª e a 3ª só o delta)"
nota: "1ª rodada leu 4d0a71446 inteiro (APROVADO, blocking=0 non_blocking=7); 3 achados curados no commit seguinte e a 2ª rodada, só o delta, aprovou (blocking=0 non_blocking=0). Os outros 4 são limite declarado abaixo. 3ª rodada, só o delta de uma palavra (M365 → Microsoft 365, exigido pelo contrato KG-SSOT, commit 370db6b91): APROVADO, blocking=0."
---

# Passada adversarial: `research/kg-79-second-company-brain`

## O que muda

A pesquisa KG-79 («a empresa tem o seu Company Brain e cada pessoa o seu Second Brain») estende o grafo
`second-brain-company-brain-2026-11` de 74 para 234 nós, com a seção KG-79 na SYNTHESIS, os dois retornos do run em
`data/`, o `docs/backlog.md` e o `docs/onion/kg-read-index.tsv` regenerados. O escritor trocou o `trace` de 49 nós
antigos, com o texto original em `x_trace_note`, e marcou a `Q_SECOND_BRAIN_COMPANY_BRAIN_2026_11` como done.

## Achados

O refutador conferiu 20 nós novos contra as páginas das fontes (Anthropic, OpenAI, Microsoft, Google, Glean, Notion,
Mem, Ollie, HN, Obsidian). Todos batem, menos o achado 4. Conferiu também a lei no planalto.gov.br: LGPD art. 6º
(I, III, VI, X), art. 18 (IV, V, VI, §7º) e art. 37; Lei 9.609 art. 4º; Lei 9.279 arts. 88, 90 e 91; CLT arts.
611-A (caput e X) e 611-B. Tudo confere, com inciso e parágrafo certos. Os 49 `x_trace_note` são idênticos ao trace
antigo, nenhum nó e nenhuma aresta antiga saiu, e o done da pergunta antiga se sustenta: a
`D_SECOND_BRAIN_VERTICAL_2026_11` responde a parte (3), o run responde a parte (1), e a parte (2) segue aberta em
`C_OPCAO_D_COMPLEMENTARY_ROUND`. Nenhum dado pessoal: os dois e-mails são de suporte público de fornecedor.

1. (non-blocking) A SYNTHESIS dizia 43 traces trocados, e o medido é 49. **Curado.**
2. (non-blocking) A frase «cada URL nova já estava no arquivo antigo» escondia que 40 dos 49 traces novos são
   caminho de arquivo, 24 deles para a própria SYNTHESIS. **Curado**: o texto agora diz o medido.
3. (non-blocking) A soma de tokens estava errada por mil: 4.094.260 em vez de 4.095.260. **Curado.**
4. (non-blocking) `E_KG79_MEM_HELP_TIMELINE_READ_ONLY_SHUTDOWN` atribui ao guia oficial a data de anúncio de 16/11,
   que vem do agregador da `E_F15`. Fica como limite.
5. (non-blocking) A seção LGPD da SYNTHESIS cita só o art. 18, VI para eliminação e deixa de fora o inciso IV, que o
   grafo tem. Fica como limite.
6. (non-blocking) A seção sobre a Ollie omite a promessa de exportação por mensagem. Fica como limite.
7. (non-blocking, clareza) As seções de 25/11 da SYNTHESIS, e o rótulo da pergunta antiga, não dizem que são do run de
   25/11. Fica como limite.

Os três `confirmed` de maior impacto do grafo, conferidos contra o que a KG-79 propõe:
`E_OBJECAO_37_OPTION_A_PREMISE_CONTRADICTS_CODE` (a premissa da opção A não confere com o código),
`E_OBJECAO_36_SNYK_TOXICSKILLS_UNREAD` (o modo de falha do marketplace de skills não foi lido) e
`E_OBJECAO_23_GPT_STORE_COUNTEREXAMPLE_CUT` (a GPT Store é o contraexemplo de monetização de criador). A KG-79 não
toca a opção A nem o mercado de skills, e não refuta nenhum dos três. Eles seguem carregando a parte (2), os
mercados, que o done da pergunta antiga deixa aberta em `C_OPCAO_D_COMPLEMENTARY_ROUND`.

## Mutantes

Não se aplica: a mudança é só documento e grafo, sem guarda nem código.

## Limites declarados

- A data do anúncio do fim da Mem (16 ou 17/11) vem do agregador da `E_F15`, não do guia oficial.
- O art. 18, IV da LGPD dá também a eliminação de dados desnecessários, excessivos ou desconformes, qualquer que seja
  a base legal. A SYNTHESIS cita só o inciso VI; o grafo tem os dois.
- A carta da Ollie promete exportação por mensagem, sem formato nem prazo. O que ela não diz é a eliminação.
- As seções de 25/11 da SYNTHESIS, «lei brasileira ausente» e «perguntas abertas», são do run de 25/11. A lei
  brasileira foi ancorada na rodada KG-79.
- Em 40 dos 49 nós antigos o `trace` virou caminho de arquivo, e o modo de re-medir original vive só em
  `x_trace_note`. Não foi medido se o `/meta:kg-freshness` lê o `x_trace_note`.
- Não foram medidos: o MC1478965, o artigo 9450526 da Anthropic, a página do usuário do Glean, o texto dos itens 5.x
  da Nota Técnica nº 20/2026 da ANPD, e os arts. 4º, I e 7º da LGPD. O grafo já declara os dois artigos como não
  ancorados.
