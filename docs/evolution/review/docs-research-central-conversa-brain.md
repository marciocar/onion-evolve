---
branch: docs/research-central-conversa-brain
pr: pendente
date: 2026-12-10
reviewed_diff_sha256: 30af5a7ec2fdddad663e110e91a774b067df9bb7a73ba1a086caa39e365953f8
reviewed_code_sha256: 221c89c445d23eee136ff727af1dfdf784fb4fccde3d120cdfc552e9fdce72a1
reviewed_head: 9dc1795f5
findings_total: 23
findings_real: 23
findings_blocking: 0
tokens: 12747446
duration_min: 27
findings_fixed: 21
verdict: FIXED
elenxo: false
reviewer: "2ª passada (2026-12-10): agente refutador separado, só leitura, sobre o diff da medida da onion-central (diff + medida, sem a conclusão do autor). 1ª passada: verificação adversarial do próprio workflow /onion-research (run wf_5544e4be-161): votação 3/2 por claim na fase Verify e verificador separado, que não escreveu o grafo, rodando radar e contrato no write(KG)"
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
- A coluna «a central já tem» vinha da descrição da pergunta; desde a 2ª passada vem da medida da sessão dona no código (ver abaixo).
- Divergência entre o resumo do sintetizador (memória em P1) e o grafo (memória em P0): a projeção segue o grafo.
- Sem termo `T_CENTRAL_PRIORITY_P0`: ele deixava ambíguo o `P0` do `backbone-piece-shape-2026-11`. O `P0`
  deste grafo resolve pelo termo do `problem-formula-2026-11` (severidade de incidente), sentido errado que o
  lint não pega (teto declarado no `ops/kg-vocab-ci.sh`).
- Na 1ª passada, nenhuma passada separada sobre o diff foi rodada; a 2ª passada (abaixo) é separada.

## 2ª passada (2026-12-10): a medida da onion-central

O diff aplica ao grafo, à SYNTHESIS e ao relatório a medida da sessão dona no código da onion-central
(main 29c384b): evidência `E_CENTRAL_MEDIDA_NO_CODIGO_1210` (fonte privada como `private-cite`, REGRA 121),
três nós `_MEASURED_1210` com `SUPERSEDES` sobre os que afirmavam o contrário (fonte citada, clarificação,
mídia) e aresta da evidência para outros onze nós. Seis linhas seguem sem medida e a tabela diz isso.

Um agente refutador separado, só leitura, recebeu o diff e a medida, sem a minha conclusão. Ele rodou o radar
(rc=0) e devolveu 12 achados, nenhum bloqueante. Corrigidos 10:

1. três linhas das tabelas marcadas como medidas sem medida (privacidade, desambiguação, onboarding): agora
   dizem o que foi medido e o que é inferido ou vem da descrição;
2. o resumo do relatório dizia «tem as ações» sem a ressalva do card no Linear;
3. o nó de mídia chamava «não consegui baixar» de fallback explícito: é o sintoma da ferramenta ausente;
4. a evidência dizia `method: measured`, mas é testemunho repassado (princípio 2): agora `reported`;
5. o rótulo da dor de alucinação podia ser lido como «falta a fonte»;
6. a narrativa de `C_FEATURE_CAPTURE` apontava só o nó de mídia substituído;
7. eu tinha editado a narrativa de um nó já `superseded` (kg.md: nunca editar o antigo além do status): revertida;
8. as arestas das evidências de mercado e o `CONSTRAINS` da superação de empate apontavam só os nós
   substituídos: 14 arestas copiadas para os nós novos, mais a `external_edges` da mídia.

Não corrigidos (2): a frase «os 22 nós respondem» no `verified_against` do `Q_` (nó `done`, que não reabro
por isso) e a agenda por iCal, que fica só no grafo e na SYNTHESIS, porque a linha de ação na conversa (P3)
não está no relatório.

Os três `confirmed` de maior impacto do arquivo foram conferidos contra o diff (REGRA 87):
`E_UNDER_CLARIFICATION_BIAS`, `E_RAG_DOES_NOT_ELIMINATE_HALLUCINATION` e `E_RAG_DELEGATED_USER_AUTHORITY`.
Nenhum é contrariado: a medida diz que a fonte existe e falta a recusa, e que só há gate por intent e papel.

Limite: o core não leu o código da onion-central. A medida é relato da sessão dona, e assim está rotulada.
Os tokens somados são os do refutador (136.851). O custo da minha edição não foi medido.

Conferência das correções (mesmo refutador, sobre o commit b560d1456): 10 corrigidas, 2 fora de propósito,
1 em parte (a evidência segue `confirmed`/`primary`/`locality: repo`, com o método já como `reported`; não
bloqueia). Sem erro novo contra a medida, radar rc=0, e ele aprovou o código desse commit como revisado. Ficou
uma redação a alinhar na SYNTHESIS (o «não consegui baixar» citado junto do fallback), não bloqueante e não
aplicada para não mudar o código depois da revisão. Tokens somados: 148.860 da conferência.

Rodada do contrato (2026-12-10): o pr-finalize parou no contrato KG-SSOT (12 rótulos acima de 280 caracteres e
o `provenance.method` fora da classe canônica). A medida foi para a `narrative` e o método virou `testimony:`
(commit ee5d58e48). O mesmo refutador conferiu e achou 5 pontos nos rótulos encurtados: um rótulo falso («falta
permissão antes da busca», quando falta a permissão POR PESSOA), a «fonte já existe» perdida na alucinação, o
carimbo «medido» sobre partes vindas da descrição, a ressalva do card no Linear e a «alternativa local» na mídia.
Os 5 foram corrigidos em 9dc1795f5, e ele aprovou esse commit como revisado (radar rc=0, contrato verde,
nenhum rótulo acima de 280). Tokens somados: 160.904 e 162.695 das duas conferências.
