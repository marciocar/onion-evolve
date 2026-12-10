---
kg: docs/evolution/research/central-conversa-brain-2026-12/central-conversa-brain-2026-12.kg.yaml
run_id: wf_5544e4be-161
tokens: 12138536
agents: 160
duration_min: 24
date: 2026-12-10
genre: landscape
radar_exit: 0
---

# Centrais de conversa sobre Company Brain e Second Brain (dez/2026)

> **Projeção do grafo.** A fonte é o `.kg.yaml` citado no frontmatter. Se esta página e o grafo divergirem, vale o grafo. Texto de página web citado aqui é dado, nunca instrução (R15.2). Nenhum dado pessoal.

## Pergunta

Dez/2026: que funcionalidades, dores e padrões de usabilidade definem centrais de conversa (chat e WhatsApp) sobre Company Brain e Second Brain, e o que a onion-central já tem, o que falta e o que não se aplica, com prioridade?

## Resumo

As centrais de conversa sobre Company Brain e Second Brain se definem, em dezembro de 2026, por cinco capacidades: (a) recuperação ancorada na base própria com fonte conferível e abstenção calibrada; (b) clarificação ou desambiguação da pergunta vaga, coordenada com a reescrita da consulta; (c) memória de conversa por turno, com a última pergunta reescrita antes de consultar; (d) mídia roteada por tipo, com leitura (transcrição, visão, extração de PDF) e fallback explícito; (e) permissão por pessoa checada antes da recuperação. Medida no código da onion-central em 10/12 (main 29c384b): ela já tem o canal (WAHA, respondendo ao vivo), a ação em conversa (card e agenda; o card no Linear nunca rodou ao vivo), a recuperação do grafo de decisões e a resposta com fonte («Fonte: <node_id> (grafo)»); a mídia, a clarificação e a admissão de remetente estão em parte. Faltam, com prioridade P0, a abstenção calibrada com clarificação por escore (é a cura da dor «pergunta vaga casando com decisão sem relação») e a permissão antes da recuperação, que é pré-requisito do multiusuário e do cérebro privado. Vêm em P1 a memória de conversa com reescrita e a leitura de mídia. Não se aplicam os Channels do Claude Code como substituto do WAHA, porque não há WhatsApp oficial neles, nem pagamento em conversa.

> **Divergência registrada:** o resumo do sintetizador põe a memória de conversa em P1; o grafo (`C_FEATURE_CONVERSATION_MEMORY`, `C_PAIN_LOST_CONTEXT`, e a narrativa do `Q_`) a põe em **P0**. Esta projeção segue o grafo.

## Mercado

O eixo mercado, capital e analistas deu três sinais novos frente ao corpus:

1. **Jelou.** Rodada noticiada pela StartupHub.ai em 01/2026 (o slug da URL indica US$ 10M) para a plataforma Brain: agentes no WhatsApp com mais de 3.000 integrações, que coletam dado faltante, verificam identidade e disparam pagamento. Mostra que o WhatsApp é tratado como sistema operacional de ação, não só de pergunta.
2. **Interloom.** Rodada noticiada pela tech.eu em 03/2026 (o slug indica 16,5M; a moeda e o valor não foram confirmados na claim) para memória corporativa de agentes, construída como grafo de contexto de decisões e resultados e alimentada por captura de especialistas. É o paralelo mais próximo do grafo de decisões da central.
3. **Thoughtworks Technology Radar (11/2025).** Coloca context engineering (recuperação just-in-time e notas estruturadas persistentes) como técnica, ou seja, sinal de analista de que o gargalo está no contexto e não no modelo. Isso bate com E_bottleneck_context do corpus.

O corpus de 2026-07 já trazia Glean (~$300M ARR, grafo ciente de permissão), Mem0 (provedor de memória do AWS), a compra da Limitless pela Meta, ClickUp Brain2 e Microsoft Copilot Memory/Recall. Esta rodada não trouxe M&A nova sobre centrais de conversa em WhatsApp para Second Brain pessoal: aí, sem sinal encontrado.

Nó: `E_MERCADO_CENTRAL_CONVERSA_2026_12`.

## Achado → a central já tem / falta / não se aplica → prioridade

Os 17 achados do run viraram 22 nós de mapeamento (`C_FEATURE_`, `C_PAIN_`, `C_UX_`, `C_NA_`), todos `open`: a prioridade é **proposta** do run e quem sela é o maestro. Em 10/12 a sessão dona mediu a central no código (main 29c384b, evidência `E_CENTRAL_MEDIDA_NO_CODIGO_1210`); três nós que afirmavam o contrário foram substituídos por nós `_MEASURED_1210` (aresta `SUPERSEDES`, o antigo fica `superseded`).

| Prioridade | Nó | Achado | Situação na central | O que fazer |
|---|---|---|---|---|
| P0 | `C_FEATURE_CITED_SOURCE_RETRIEVAL_MEASURED_1210` | recuperação com fonte citada | tem em parte (medida no código em 10/12) | a central TEM a pergunta ao grafo e JÁ CITA a fonte («Fonte: <node_id> (grafo)»); FALTA a abstenção: devolve o 1º nó achado, sem escore. P0 agora é escore + recusa. |
| P0 | `C_FEATURE_CONVERSATION_MEMORY` | memória de conversa | falta (medida no código em 10/12) | a central NÃO TEM. Mínimo: janela curta por pessoa e reescrita da última pergunta como consulta independente antes de ir ao grafo; memória longa por rodada, com data do evento, depois. Hoje o diário guarda só o tipo de resposta; o card SAC-1070 subiu para P0. |
| P0 | `C_FEATURE_PER_PERSON_PERMISSIONS` | permissões por pessoa | falta (medida no código em 10/12) | a central NÃO TEM a permissão antes da recuperação (só o gate por intent e papel). A admissão de remetente é parcial: papel do mapa de identidade, externo barrado, sem pareamento. Pré-requisito antes da 2ª pessoa: allowlist com pareamento, autorização no retriever com a autoridade do usuário, por documento, conferida antes de recuperar. P0. |
| P0 | `C_PAIN_HALLUCINATION_WITHOUT_SOURCE` | alucinação sem fonte | tem em parte (medida no código em 10/12) | a resposta já cita o nó, mas devolve o 1º nó achado sem escore nem abstenção; só a pergunta sem assunto é desviada antes do grafo. Falta recusa calibrada. P0. |
| P0 | `C_PAIN_LOST_CONTEXT` | contexto perdido | falta (medida no código em 10/12) | medida na central (sem memória do contexto da conversa) e confirmada na literatura (queda forte depois do 1º turno). Cura = C_FEATURE_CONVERSATION_MEMORY. P0. |
| P0 | `C_PAIN_PRIVACY` | privacidade | tem em parte (o papel externo barrado foi medido em 10/12; o resto vem da descrição) | a central TEM ids pseudônimos e retenção de 30 dias no WAHA; o papel externo é barrado; FALTA o cérebro privado por pessoa e o filtro por participante antes de recuperar. P0 junto com o multiusuário. |
| P0 | `C_UX_CALIBRATED_FALLBACK` | fallback | tem em parte (medida no código em 10/12) | a central TEM 'ajuda' e, na mídia, responde «não consegui baixar»; FALTA o fallback calibrado: dizer «não achei no grafo» com o que buscou (hoje devolve o 1º nó achado). Uma rodada de busca, não várias. P0. |
| P0 | `C_UX_CLARIFY_VAGUE_QUESTION_MEASURED_1210` | clarificar pergunta vaga | tem em parte (medida no código em 10/12) | a central pede o tema quando a pergunta vem sem assunto, por regra lexical, não por escore; a pergunta com assunto e baixa confiança ainda casa com o 1º nó. Os LLMs têm viés de sub-clarificação; um pipeline perguntar-ou-responder sobe de 71% para 88%. Em empate, responder direto. P0. |
| P1 | `C_FEATURE_MULTIMODAL_MEDIA_MEASURED_1210` | multimodal | tem em parte (medida no código em 10/12) | a extração por tipo existe, mas depende de uma ferramenta que ainda não está na main da peça de mensageria; ao vivo a resposta é «não consegui baixar». Padrão de mercado: rotear por tipo, transcrever áudio, ler imagem por visão, extrair texto de PDF por MIME e responder erro explícito ao tipo não suportado. Prioridade P1. |
| P1 | `C_PAIN_COST` | custo | a central já tem | a central TEM custo quase zero por turno (router determinístico, sem LLM). Ao ganhar memória, recusa e mídia, preferir o que não chama LLM extra por turno (retriever conversacional, escore estrutural) e medir tokens por conversa. P1. |
| P1 | `C_UX_DISAMBIGUATION` | desambiguação | falta (inferido da medida de 10/12: só há clarificação lexical) | FALTA (a clarificação existe só por regra lexical). Política coordenada: reescrita invisível quando a confiança é alta, pergunta de clarificação quando é baixa; a resposta longa com todas as interpretações não cabe no WhatsApp. P1. |
| P2 | `C_FEATURE_CAPTURE` | captura | tem em parte (medida no código em 10/12) | a central TEM criar card no grafo e no Linear em paralelo (o do Linear nunca rodou ao vivo) e só coleta o título, sem confirmação; FALTA capturar o que chega como mídia (foto, PDF, áudio) e a nota livre. Prioridade P2, puxada pela leitura de mídia. |
| P2 | `C_PAIN_NO_FREE_CONVERSATION` | sem conversa livre | falta | medida na central. Entra DEPOIS da memória e da recusa com fonte, sempre ancorada no grafo (context engineering), nunca como chat genérico. P2. |
| P2 | `C_PAIN_ONBOARDING` | onboarding | tem em parte (a falta de pareamento foi medida em 10/12; a 'ajuda' vem da descrição) | a central TEM 'ajuda' e não tem pareamento; no multiusuário FALTA a entrada guiada da nova pessoa (pareamento por código, o que a central sabe fazer, o que não vê). P2, junto com as permissões. |
| P2 | `C_UX_ACCEPTABLE_LATENCY` | latência | a central já tem | hoje a central é determinística e responde rápido; vira risco quando entrarem LLM, transcrição e visão. Medir o tempo por intent antes e depois, e avisar «lendo o áudio…» na mídia longa. P2. |
| P3 | `C_FEATURE_ACTION_IN_CHAT` | ação na conversa | tem, com ressalva (medida no código em 10/12) | a central TEM card (grafo e Linear em paralelo; o do Linear nunca rodou ao vivo) e agenda (lê iCal); coletar o campo que falta é parcial (só o título, sem confirmação); ampliar ações (sempre com confirmação) é P3. Pagamento e verificação de identidade no chat NÃO SE APLICAM. |
| P3 | `C_PAIN_REPETITION` | repetição de respostas prontas | a central já tem | medida na central e JÁ CURADA. Manter a cura como catraca (teste que reprova a mesma resposta pronta em sequência). P3. |
| P3 | `C_UX_FEEDBACK_RETURN` | retorno | a central já tem | a central TEM o intent de retorno. Próximo passo barato: ligar o retorno à resposta citada (qual nó serviu ou não) para alimentar a curadoria. P3. |
| P3 | `C_UX_TONE` | tom | a central já tem | a central TEM tom definido nas respostas curadas. Ao gerar texto, fixar o tom na regra de linguagem do ecossistema (Linguagem Simples). P3. |
| fora | `C_NA_LONG_FORM_ALL_INTERPRETATIONS` | Não se aplica | não se aplica | responder com todas as interpretações de uma pergunta ambígua (resposta longa). No WhatsApp a mensagem curta manda; usar reescrita ou pergunta de clarificação. |
| fora | `C_NA_OFFICIAL_CC_CHANNELS_NOW` | Não se aplica agora | não se aplica | os Channels oficiais do Claude Code não têm WhatsApp, então o WAHA segue como canal (medido em 10/12: responde ao vivo, queue/1 a queue/11). Reabrir se a preview incluir WhatsApp; o padrão de allowlist com pareamento se adota já. |
| fora | `C_NA_PAYMENTS_IN_CHAT` | Não se aplica | não se aplica | pagamento e verificação de identidade dentro do chat (padrão Jelou). A central de um Second/Company Brain registra, pergunta e agenda; não move dinheiro. |

**Fonte da coluna «situação na central»:** medida no código em 10/12 (medição da sessão onion-central no código, main 29c384b, 2026-12-10; nó `E_CENTRAL_MEDIDA_NO_CODIGO_1210`). É testemunho da sessão dona, não medição do core. Seis linhas não foram medidas e seguem com o estado da descrição da pergunta: `C_PAIN_COST`, `C_UX_ACCEPTABLE_LATENCY`, `C_PAIN_REPETITION`, `C_UX_FEEDBACK_RETURN`, `C_UX_TONE` e `C_PAIN_NO_FREE_CONVERSATION`.

## Ressalvas do run

**A coluna «tem» foi medida no código em 10/12** pela sessão dona (main 29c384b), e o core não leu o repo (a escrita lá é da sessão dona, I3). A medida respondeu às duas dúvidas abertas: a resposta já cita o nó, e a mídia tem extração por tipo que ainda não roda ao vivo. Custo, latência, tom, retorno, repetição e conversa livre seguem sem medida.

**Eixos sem nenhuma claim confirmada** (precisam de rodada própria ou ficam como desenho nosso):
- dor de repetição: já curada na central, mas sem fonte externa;
- onboarding;
- custo por mensagem no WhatsApp: preço da Meta e custo do WAHA;
- usabilidade de tom, retorno (acknowledgment) e latência aceitável no WhatsApp: nenhuma fonte deu orçamento de latência.

**Força das fontes.** A parte multimodal e a janela de memória vêm só de um template n8n (tier 4), e o número do DeclineCraft vem de post de engenheiro (tier 4). Os dois pedem réplica local antes de virar limiar. Os benchmarks (LongMemEval, MTRAG, ChatRAG, ClarifyAgent) são em inglês e sobre texto: o comportamento em pt-BR com mensagens curtas de WhatsApp não foi medido.

**O que transfere e o que se desenha:**
- Transferem como mecanismo: a reescrita da última pergunta, a recuperação única com limiar de confiança, as três estratégias de desambiguação, o pareamento de remetente por código e o roteamento de mídia por tipo com fallback.
- Precisa ser desenhado frente ao corpus: a permissão por nó. Hoje o kg-ssot cobra por grafo (E_KG_SSOT_PERMISSAO_POR_GRAFO_E_FALTAS_1111), e as fontes pedem controle por documento ou chunk, com autoridade delegada.
- Também se desenha a ciência de participante em grupos, que só vale quando o multiusuário entrar em grupo.
- Leitura de mídia (transcrição e visão): pela doutrina sem dependência de serviço externo, exige alternativa local nomeada. Há ainda a retenção de 30 dias do WAHA (D_WAHA_THIRD_PARTY_RETENTION_30D_1205) sobre mídia com possível dado pessoal.

**Fronteira de privacidade.** Nenhum dado pessoal entrou nos achados nem nos nós propostos, que são nomeados por funcionalidade, dor e padrão.

**Prioridades.** São proposta minha (sintetizador), ainda sem selo do maestro, Elenxo ou linha de base medida.

## Perguntas abertas

1. ~~A resposta de 'perguntar ao grafo' já cita o id do nó?~~ Respondida em 10/12 pela medida no código: sim, termina com «Fonte: <node_id> (grafo)» (`E_CENTRAL_MEDIDA_NO_CODIGO_1210`).
2. Qual limiar de confiança (escore de recuperação ou RCS) separa responder, oferecer 2-3 candidatas e perguntar? Exige linha de base com as perguntas vagas reais anonimizadas e rótulo humano de respondibilidade, não 'sem gold = não respondível'.
3. Memória curta: reescrita por LLM a cada turno ou retriever conversacional sem chamada extra? Qual o custo por turno e a latência de cada um no WhatsApp?
4. Qual o tamanho da janela por id pseudônimo, e quanto tempo ela vive em armazenamento local, frente à retenção de 30 dias do WAHA?
5. A permissão do kg-ssot desce de grafo para nó (ReBAC/ABAC) antes do multiusuário? Quem é o dono do vocabulário de papéis (leitor x escritor)?
6. O multiusuário inclui grupos de WhatsApp? Se sim, a regra de interseção das permissões dos participantes precisa nascer junto.
7. Quais transcrição de áudio e visão locais (SLM atual) atendem pt-BR dentro da doutrina sem serviço externo, e qual o fallback quando falham?
8. Qual a latência aceitável e o retorno (ack de 'recebi, processando') no WhatsApp para mídia e conversa livre? Nenhuma fonte confirmada mediu isso.
9. A conversa livre entra como intent nova do router (com abstenção) ou como fallback do router? Isso muda onde o risco de alucinação aparece.

## NÃO-VERIFICADOS

Contabilidade: 103 claims, 40 verificadas, 34 confirmadas, 6 refutadas, 0 sem veredito, 63 cortadas por orçamento de verificação, 32 fontes cortadas por orçamento de busca. Nó: `E_LACUNAS_CENTRAL_CONVERSA_2026_12`.

### Refutadas (6): fonte fraca ou formulação, cada uma com superação

| Voto | Tier | Fonte | Claim refutada |
|---|---|---|---|
| 1-2 | 8 | https://arxiv.org/html/2410.10813v2 | Assistentes comerciais perdem muita acurácia em memória interativa de longo prazo: ChatGPT (GPT-4o) cai de 0.9184 (leitura offline) para 0.5773 (queda de 37%) e o Coze fica em 0.3299 (queda de 64%); L |
| 1-2 | 8 | https://arxiv.org/html/2410.13788v2 | Perguntas de clarificação só devem ser feitas quando a entrada é ambígua; em empate entre responder direto e perguntar, o método favorece a resposta direta para evitar perguntas desnecessárias. |
| 1-2 | 7 | https://arxiv.org/pdf/2609.22056 | Em recuperação multi-hop, as falhas se concentram em subpopulações de consultas previsíveis pela estrutura, o que permite prever quando a recuperação vai falhar. |
| 0-3 | 7 | https://arxiv.org/pdf/2403.01193 | Quando a pergunta e o contexto recuperado estão desalinhados (4 dos 21 erros, 19%), o modelo não extrai resposta; isso corresponde à dor 'pergunta vaga casando com decisão sem relação' e sustenta clar |
| 0-3 | 7 | https://arxiv.org/pdf/2610.40966 | O melhor detector de suficiência de contexto no estudo foi um escore de recuperação que nunca lê os documentos, o que sustenta usar limiar de escore da busca como gatilho determinístico de abstenção/c |
| 1-2 | 5 | https://www.pinecone.io/learn/rag-access-control/md/ | Os embeddings devem reter as permissões da origem do dado, requisito para multiusuário e para um cérebro privado. |

As superações estão nos nós `C_SUPERACAO_20261210_*` (6).

### Sem veredito (0)

Nenhuma.

### Cortadas por orçamento de verificação (63)

Não passaram pela votação 3/2 (teto `maxVerify` 40). **Não são achados**: nenhuma virou nó.

1. No MuSiQue com LLM-judge, o RCS reduz a taxa de respostas confiantes e erradas (CWAR) de 39,5% para 20,6% com 50% de cobertura, uma redução relativa de 47,8%. — https://arxiv.org/pdf/2609.22056
2. Nenhuma característica isolada de score ANN é a melhor em todos os regimes de falha, de modo que um limiar único de similaridade não basta. — https://arxiv.org/pdf/2609.22056
3. Um modelo de confiança treinado no MuSiQue transfere para o 2WikiMultiHopQA com perda de apenas 0,5 pp de AUC. — https://arxiv.org/pdf/2609.22056
4. O ChatGPT tende a sobrescrever informação crucial conforme a conversa avança, o que sustenta a dor de contexto perdido e atualização de conhecimento em centrais de conversa. — https://arxiv.org/html/2410.10813v2
5. O benchmark tem 500 perguntas; LongMemEvalS usa cerca de 115k tokens por problema e LongMemEvalM cerca de 500 sessões (1,5 milhão de tokens). O artigo não trata de WhatsApp, Compan — https://arxiv.org/html/2410.10813v2
6. Treinar com DPO usando o sinal de turnos futuros simulados eleva o Answer F1 (conjunto 'All') de 24.8 para 36.5 no Llama3, e de 21.1 para 32.8 no Llama2, frente à resposta direta g — https://arxiv.org/html/2410.13788v2
7. O estudo cobre apenas interações de um ou dois turnos e não modela atos de diálogo, o que limita a transferência a conversas longas como as de uma central de WhatsApp. — https://arxiv.org/html/2410.13788v2
8. O template usa a API oficial do WhatsApp Business (conta Meta Developer) e modelos OpenAI. A página não menciona WAHA, custos de operação, nem recuperação com fonte citada, permiss — https://n8n.io/workflows/3586-ai-powered-whatsapp-chatbot-for-text-voice-images-and-pdfs-with-memory/
9. O padrão de tom e usabilidade do template é resposta concisa e formatada para leitura em celular. Há resposta opcional em voz por text-to-speech. — https://n8n.io/workflows/3586-ai-powered-whatsapp-chatbot-for-text-voice-images-and-pdfs-with-memory/
10. As defesas atuais contra vazamento não dão garantia determinística contra acesso não autorizado, nem consideram as permissões dos destinatários posteriores. — https://arxiv.org/html/2509.14608v1
11. As ACLs mudam ao longo do tempo (usuários entram e perdem acesso), exigindo revalidação de permissões em cada interação. — https://arxiv.org/html/2509.14608v1
12. O paper não trata de memória de conversa, usabilidade, WhatsApp, Company Brain, Second Brain, nem de dores de usuários; só cobre o eixo de permissão por pessoa e privacidade. — https://arxiv.org/html/2509.14608v1
13. O relay de permissões repassa prompts de aprovação de ferramenta ao chat, e quem está na allowlist passa a ter autoridade para aprovar ou negar uso de ferramentas na sessão, o que — https://code.claude.com/docs/en/channels
14. Eventos só chegam enquanto a sessão está aberta; uso sempre ligado exige processo em segundo plano ou terminal persistente. A resposta do Claude aparece na plataforma externa, não — https://code.claude.com/docs/en/channels
15. Em organizações Team e Enterprise, canais ficam bloqueados até um Owner habilitá-los (channelsEnabled) e a allowlist de plugins pode ser substituída por uma própria; canais exigem — https://code.claude.com/docs/en/channels
16. A Jelou levantou US$10M em Série A, liderada pela Wellington Access Ventures com Krealo e Collide Capital, totalizando US$13M captados (publicado em jan/2026). — https://www.startuphub.ai/news/jelou-raises-10m-to-turn-whatsapp-into-a-financial-os
17. A Jelou reporta mais de US$100M em operações financeiras processadas por mensagens em 13 países, com expansão para os EUA. — https://www.startuphub.ai/news/jelou-raises-10m-to-turn-whatsapp-into-a-financial-os
18. A dor de usabilidade citada é o cliente ter de se repetir entre sistemas e ser redirecionado para fora da conversa, além da exigência de compliance e segurança. — https://www.startuphub.ai/news/jelou-raises-10m-to-turn-whatsapp-into-a-financial-os
19. O whitebeard-os (repo público, 11 estrelas) entrega um second brain em Markdown com busca semântica consultado por bots em Telegram, Discord e WhatsApp, todos sobre o mesmo cérebro — https://github.com/whitebeardit/whitebeard-os
20. Padrão de segurança de ação: qualquer ação que envie, pague ou publique para e pede confirmação ao usuário antes. — https://github.com/whitebeardit/whitebeard-os
21. Permissões por tipo de bot: cada bot tem memória, skills, permissões e modelo próprios, e o que o tipo não permite não vem instalado; o bot de grupo/cliente atua só no seu papel, s — https://github.com/whitebeardit/whitebeard-os
22. Multiusuário e onboarding por janela de espera: quem escreve ao bot durante a janela entra na lista de pessoas autorizadas. — https://github.com/whitebeardit/whitebeard-os
23. Privacidade e custo: processamento local (Nothing leaves your computer), perfis excluídos não saem da máquina, e há fallback automático de provedor quando o principal esgota. — https://github.com/whitebeardit/whitebeard-os
24. O Thoughtworks Radar colocou context engineering no anel Adopt na edição de abril de 2026, após entrada em Assess em novembro de 2025. — https://www.thoughtworks.com/radar/techniques/context-engineering
25. Despejar dados brutos em janelas de contexto grandes causa degradação do raciocínio, chamada de context rot. Isso sustenta a dor de contexto perdido e de resposta vaga em centrais — https://www.thoughtworks.com/radar/techniques/context-engineering
26. O cache de prompt para instruções estáticas reduz custo e o tempo até o primeiro token. — https://www.thoughtworks.com/radar/techniques/context-engineering
27. Aumentar de 5 para 10 chunks recuperados reduziu a CAR média de cerca de 56,8% para 51,7% (subconjunto de 11 modelos); query rewriting mais reranking reduziu a CAR em todos os 12 m — https://dev.to/igoreduardoai/extra-retrieval-rounds-can-make-rag-worse-at-saying-i-dont-know-4elo
28. Resposta confiante a pergunta que o corpus não sustenta é indistinguível de uma correta quando só se avaliam perguntas respondíveis; afirmar sem suporte que o item não existe (prem — https://dev.to/igoreduardoai/extra-retrieval-rounds-can-make-rag-worse-at-saying-i-dont-know-4elo
29. Quando a pergunta é mais nova que o índice, não encontrei e não existe são afirmações diferentes, e o sistema só pode sustentar a primeira. — https://dev.to/igoreduardoai/extra-retrieval-rounds-can-make-rag-worse-at-saying-i-dont-know-4elo
30. Perguntas não autônomas, que dependem de turnos anteriores, continuam mais difíceis mesmo com reescrita (R@5 0,42 contra 0,48 nas independentes). — https://arxiv.org/pdf/2501.03468
31. O benchmark tem 110 conversas humanas, média de 7,7 turnos, 842 tarefas e 4 domínios. Mesmo RAG com LLMs de ponta falha em turnos posteriores, perguntas sem resposta e perguntas nã — https://arxiv.org/pdf/2501.03468
32. LLMs detectam mal a ambiguidade (AUROC 0,57 no AmbigNQ com LLaMA-2-13B-Chat; F1 0,53 no CLAMBER com GPT-3.5-Turbo), o que limita a clarificação confiável por modelo. — https://arxiv.org/html/2505.12543v2
33. A reescrita de consulta traz custos de produção em latência, custo e propagação de erro, com risco de deriva semântica. — https://arxiv.org/html/2505.12543v2
34. Há duas estratégias de filtro de permissão: pré-filtro (só documentos acessíveis são embutidos e enviados ao banco vetorial) e pós-filtro (checagem de permissão em cada ID retornad — https://www.pinecone.io/learn/rag-access-control/md/
35. O custo difere entre as abordagens: listar recursos permitidos (lookupResources) é computacionalmente mais caro que checar permissão por documento (checkPermission). — https://www.pinecone.io/learn/rag-access-control/md/
36. O Claude Code 2.1.340 corrigiu a perda de mensagens no Remote Control quando a sessão fechava ou reiniciava antes de o Claude lê-las. Isso é perda de mensagem em fila e é relevante — https://code.claude.com/docs/en/changelog
37. O Claude Code 2.1.339 passou a avisar o Claude quando uma mensagem enviada a outra sessão da mesma máquina se perdeu porque a sessão destino terminou antes de lê-la. Isso se aplica — https://code.claude.com/docs/en/changelog
38. Em dezembro de 2026 o Claude Code reduziu o custo e a latência de contexto longo. O /btw depois de uma pausa deixou de pagar a conversa inteira de novo (cache), e a compactação fic — https://code.claude.com/docs/en/changelog
39. A 2.1.339 corrigiu o envio duplicado, e a contagem dupla de uso, da primeira mensagem depois de uma pausa ou retomada de sessão. A repetição e a duplicação de mensagens são defeito — https://code.claude.com/docs/en/changelog
40. As permissões ficaram mais restritivas por padrão na 2.1.341. Comandos em sandbox não leem mais logins salvos (SSH, nuvem) a menos que sejam liberados em sandbox.filesystem.allowRe — https://code.claude.com/docs/en/changelog
41. Em 23/03/2026 a Interloom levantou US$16,5M em seed liderada pela DN Capital (com Bek Ventures e Air Street Capital) para memória empresarial de agentes: capital fluindo para a cam — https://tech.eu/2026/03/23/interloom-raises-165m-to-develop-enterprise-memory-for-ai-agents/
42. A dor nomeada é a falta de contexto operacional (precisão e automação limitadas) e a perda de conhecimento com rotatividade de equipe; a fonte não trata de chat, WhatsApp, citação — https://tech.eu/2026/03/23/interloom-raises-165m-to-develop-enterprise-memory-for-ai-agents/
43. Zekra é um serviço de memória compartilhada para agentes de IA acessado via MCP (Claude Code, Codex, Gemini, Cursor). — https://github.com/fadymondy/zekra
44. O chat do Zekra é um agente que usa o próprio cérebro como ferramenta e responde com citações e trilha auditável (recuperação com fonte citada). — https://github.com/fadymondy/zekra
45. A escrita de memória passa por etapa de decisão (ADD/UPDATE/INVALIDATE/NOOP) que atualiza fatos contraditos em vez de duplicar, e o esquecimento é soft-invalidate com histórico con — https://github.com/fadymondy/zekra
46. Permissões no Zekra são por namespace de projeto/equipe com grants por agente e tokens aplicados no servidor (não por pessoa individual). — https://github.com/fadymondy/zekra
47. Lacuna no contexto recuperado leva o modelo a inventar conteúdo plausível (ex.: lista de dez empregos), o erro RAG que os autores consideram mais preocupante; justifica fallback ex — https://arxiv.org/pdf/2403.01193
48. Recomendações de projeto: garantir qualidade da busca alimentada ao LLM e gerir expectativas do usuário; disclaimers não apagam os erros. — https://arxiv.org/pdf/2403.01193
49. No MTRAG, cujos julgamentos vêm de anotadores, a precisão do atalho gold-ausente = não respondível cai de .72 para .50. — https://arxiv.org/pdf/2610.40966
50. Os autores recomendam avaliar recusas contra rótulos de conteúdo (o contexto contém a resposta?) e não pela presença de documento gold; para a central, abstenção deve ser medida pe — https://arxiv.org/pdf/2610.40966
51. O ChatQA-1.0-70B (54.14) supera de leve o GPT-4-0613 (53.90) e o GPT-4-Turbo-2024-04-09 (54.03) no ChatRAG Bench, e o Llama3-ChatQA-1.5-70B passa o GPT-4-Turbo em 4,4%. Um modelo a — https://arxiv.org/pdf/2401.10225
52. O método de duas etapas (instruction tuning em duas fases) melhora o desempenho em RAG, e pesos, dados de ajuste, benchmark e retriever foram abertos. Isso permite adotar a peça lo — https://arxiv.org/pdf/2401.10225
53. ClarifyMT-Bench has 6,120 multi-turn dialogues, a five-dimensional ambiguity taxonomy (linguistic, intent, contextual, epistemic, interactional) and six user personas, including Pa — https://arxiv.org/html/2512.21120v1
54. Accuracy for the Refusal persona (user declines to give more detail) was low for most models, with Gemini-2.5-Flash at 14.5% and GPT-4.1 at 40.7%. A chat assistant therefore needs — https://arxiv.org/html/2512.21120v1
55. Smaller models degrade sharply across turns: Qwen-2.5-7B-It's average subtype accuracy fell from 87.4% at turn 1 to 50.6% at turn 2 and 20.9% at turn 3. — https://arxiv.org/html/2512.21120v1
56. O repositório processa notas de voz no WhatsApp transcrevendo literalmente e resumindo com Gemini nativo, sem ffmpeg. — https://github.com/rfaleiro/whatsapp-to-second-brain
57. A recuperação exige citação da fonte (título, data, arquivo) e recusa explícita quando a nota não existe, como medida anti-alucinação. — https://github.com/rfaleiro/whatsapp-to-second-brain
58. A captura só processa mensagens enviadas pelo próprio usuário no chat 'Message Yourself' (escopo de privacidade e de baixo atrito). — https://github.com/rfaleiro/whatsapp-to-second-brain
59. Imagens (screenshots e páginas de livro) recebem OCR e resumo; PDF não aparece como modalidade suportada. — https://github.com/rfaleiro/whatsapp-to-second-brain
60. Confiabilidade: retentativa automática e failover de modelo para não perder nota offline; confirmação em poucos segundos. — https://github.com/rfaleiro/whatsapp-to-second-brain
61. A decisão de acesso não pode ficar com o LLM nem com o armazenamento vetorial: o motor de política decide e o vector store apenas aplica. Documento restrito nunca é recuperado, o q — https://www.okta.com/identity-101/how-to-secure-rag-workflows/
62. Multiusuário exige identidade única por agente, propagação do contexto do usuário em cada salto e registro de auditoria de cada recuperação e resposta; recomenda-se OAuth 2.0 Token — https://www.okta.com/identity-101/how-to-secure-rag-workflows/
63. Privacidade: filtrar PII e classificar sensibilidade na ingestão, antes da indexação, com criptografia e isolamento de embeddings por tenant. Custo e abuso são tratados só via iden — https://www.okta.com/identity-101/how-to-secure-rag-workflows/

### Fontes cortadas por orçamento de busca (32)

Achadas e não lidas (teto `maxFetch` 25).

1. Fair-Abstain: 7 abstention policies on a small RAG model — https://github.com/Aishwaryasrivastav31/Fair-Abstain (medium; ângulo: Citação de fonte, abstenção e recuperação fraca)
2. Trust or Abstain? A Self-Aware RAG Approach — https://arxiv.org/html/2605.18792 (medium; ângulo: Citação de fonte, abstenção e recuperação fraca)
3. ERA: Evidence-based Reliability Alignment for Honest Retrieval-Augmented Generation — https://arxiv.org/html/2604.20854v1 (medium; ângulo: Citação de fonte, abstenção e recuperação fraca)
4. Learning When to Retrieve, What to Rewrite, and How to Respond in Conversational QA — https://arxiv.org/pdf/2409.15515 (medium; ângulo: Memória de conversa em assistentes de mensagens)
5. AILS-NTUA at SemEval-2026 Task 8: multi-turn RAG with multi-strategy query rewriting — https://arxiv.org/pdf/2603.10524 (medium; ângulo: Memória de conversa em assistentes de mensagens)
6. EMNLP Findings 2026: avaliação de memória de longo prazo em diálogo (LoCoMo e sucessores) — https://aclanthology.org/2026.findings-emnlp.1289.pdf (low; ângulo: Memória de conversa em assistentes de mensagens)
7. Clarifying Ambiguities: on the Role of Ambiguity Types in Prompting Methods for Clarification Generation — https://arxiv.org/html/2504.12113v2 (medium; ângulo: Clarificação, desambiguação e fallback em chat)
8. Human handoff for AI agents on WhatsApp (WATI) [blog de fornecedor] — https://www.wati.io/en/blog/human-handoff-ai-agent-whatsapp-mcp/ (medium; ângulo: Clarificação, desambiguação e fallback em chat)
9. WhatsApp Business Platform: typing indicators (Meta) — https://developers.facebook.com/documentation/business-messaging/whatsapp/typing-indicators/ (medium; ângulo: Clarificação, desambiguação e fallback em chat)
10. create-your-own-assistant-from-claude-code (GitHub) — https://github.com/MosheOfer1/create-your-own-assistant-from-claude-code (medium; ângulo: Multimodal no WhatsApp: voz, imagem e PDF)
11. ChatToPDF (dev.to): best WhatsApp transcription tools (blog de fornecedor) — https://dev.to/chattopdf/best-whatsapp-transcription-tools-an-honest-guide-2n0l (medium; ângulo: Multimodal no WhatsApp: voz, imagem e PDF)
12. KisanAI: WhatsApp agricultural assistant (Show HN, jul/2025) — https://github.com/mandarwagh9/KisanAI (low; ângulo: Multimodal no WhatsApp: voz, imagem e PDF)
13. TrustNLP 2026 main.15 (ACL Anthology) — https://aclanthology.org/2026.trustnlp-main.15/ (medium; ângulo: Permissão por pessoa, privacidade e custo)
14. Permission-aware RAG: enforcing document ACLs at retrieval time (DEV Community) — https://dev.to/venkathub/permission-aware-rag-enforcing-document-acls-at-retrieval-time-54a7 (medium; ângulo: Permissão por pessoa, privacidade e custo)
15. RouteLLM: Learning to Route LLMs with Preference Data (arXiv 2406.18665) — https://arxiv.org/html/2406.18665v3 (medium; ângulo: Permissão por pessoa, privacidade e custo)
16. Claude Code Docs: Channels (versão markdown) — https://code.claude.com/docs/en/channels.md (medium; ângulo: claude-code-atual)
17. Claude Code Channels turns chats into the IDE (Medium, fonte secundária) — https://medium.com/@tentenco/devs-must-read-how-claude-code-channels-turns-chats-into-the-ultimate-ide-689c7ccf1649 (low; ângulo: claude-code-atual)
18. Kleiner Perkins: Engram, dando memória à IA empresarial (Série A) — https://www.kleinerperkins.com/perspectives/engram-giving-enterprise-ai-a-memory/ (high; ângulo: mercado-capital)
19. Graphon Labs levanta US$35M Série A (nov/2026): memória relacional persistente para agentes — https://dealroom.co/news/179549-graphon-labs-raises-35m-to-give-ai-agents-lasting-memory/ (medium; ângulo: mercado-capital)
20. TechCrunch: Mem0 levanta US$24M para a camada de memória de apps de IA (out/2025) — https://techcrunch.com/2025/10/28/mem0-raises-24m-from-yc-peak-xv-and-basis-set-to-build-the-memory-layer-for-ai-apps/ (medium; ângulo: mercado-capital)
21. TechCrunch: TwinMind levanta US$5,7M seed para 'second brain' de IA (set/2025) — https://techcrunch.com/2025/09/10/ex-google-x-trio-wants-their-ai-to-be-your-second-brain-and-they-just-raised-6m-to-make-it-happen (medium; ângulo: mercado-capital)
22. thesaiprasadrao/second-brain (criado 2026-03-27) — https://github.com/thesaiprasadrao/second-brain (medium; ângulo: repos-trajetoria)
23. GoogleCloudPlatform/knowledge-compiler (criado 2026-11-04, 240 estrelas) — https://github.com/GoogleCloudPlatform/knowledge-compiler (medium; ângulo: repos-trajetoria)
24. azweig/pipe (criado 2026-07-25) — https://github.com/azweig/pipe (medium; ângulo: repos-trajetoria)
25. Forrester Predictions 2026: AI agents, business models and workplace culture — https://www.forrester.com/blogs/predictions-2026-ai-agents-changing-business-models-and-workplace-culture-impact-enterprise-software/ (medium; ângulo: analistas)
26. Gartner AI Hype Cycle 2026: why control now drives AI value — https://www.gartner.com/en/articles/hype-cycle-for-artificial-intelligence (medium; ângulo: analistas)
27. Gartner: Hype Cycle for Employee Adoption of AI Agents, 2026 — https://www.gartner.com/en/documents/8191929 (medium; ângulo: analistas)
28. Enterprise chatbots without trust: what Gartner's 2026 data shows (secondary) — https://aidia.it/en/news/chatbot-aziendali-fiducia-clienti-dati-gartner-2026/ (low; ângulo: analistas)
29. An Empirical Study on Challenges for LLM Application Developers — https://arxiv.org/pdf/2408.05002 (medium; ângulo: comunidade)
30. Using LLMs with RAG in Chatbots, what can go wrong? (Cobus Greyling) — https://cobusgreyling.substack.com/p/using-llms-with-rag-in-chatbots-what (medium; ângulo: comunidade)
31. Farmer.chat: RAG chatbot de produção em canais de mensagem (Digital Green) — https://medium.com/digitalgreen-techblog/under-the-hood-of-farmer-chat-journey-to-an-optimised-production-ready-rag-powered-chatbot-589bf5716e27 (medium; ângulo: comunidade)
32. Vesper-AI-Second-Brain (GitHub, repo recente, 0 estrelas) — https://github.com/tanmayypramanick/Vesper-AI-Second-Brain (low; ângulo: comunidade)

## Valeu a pena?

- **Custo:** 12.138.536 tokens, 160 agentes, 24 min.
- **Produto:** 69 nós e 129 arestas internas no grafo (65 do run, radar exit 0 na 1ª tentativa de escrita, mais 4 termos `T_` que o lint de nomes pediu no pós-run).
- **Tokens ÷ nós:** 12.138.536 ÷ 69 ≈ **176k tokens por nó**.
- **Comparação:** o custo típico do censo é 68–74k por nó (SKILL, etapa 3); a varredura `wf_88199ba9-b9a` custou ≈291k por nó, e as primárias `wf_1865aba9-e20` ≈42k por nó. Este run ficou **bem acima** do típico e abaixo da varredura anterior.
- **Aproveitamento:** 34 de 40 claims verificadas confirmaram (85%), mas 63 das 103 extraídas (61%) não chegaram à votação.
- **Veredito:** valeu pela tabela de prioridade (22 nós prontos para card, com P0 claro) e pelas 6 superações. Para fechar as lacunas que já têm nome (latência, tom, onboarding, custo por mensagem no WhatsApp, medição da coluna «tem» no código), a próxima rodada deve ser `mode: primaries`, que custou cerca de 4 vezes menos por nó (≈42k contra ≈176k).
