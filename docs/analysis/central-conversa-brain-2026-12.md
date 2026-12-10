---
kg: docs/evolution/research/central-conversa-brain-2026-12/central-conversa-brain-2026-12.kg.yaml
synthesis: docs/evolution/research/central-conversa-brain-2026-12/SYNTHESIS.md
date: 2026-12-10
para: maestro e onion-central
---

# O que a central de conversa precisa, por ordem de prioridade

**Para quem:** o maestro e a sessão da onion-central.
**De onde vem:** uma pesquisa de 10/12/2026 sobre centrais de conversa (chat e WhatsApp) que respondem
a partir de um Company Brain ou de um Second Brain.
**Onde está a fonte:** o grafo
`docs/evolution/research/central-conversa-brain-2026-12/central-conversa-brain-2026-12.kg.yaml`.
A versão longa está na `SYNTHESIS.md` da mesma pasta. Se este texto e o grafo divergirem, vale o grafo.

Este relatório não traz dado pessoal.

## Em uma frase

A central já tem o canal, as ações (o card no Linear ainda não rodou ao vivo), a busca no grafo e a
fonte em cada resposta (medido no código em 10/12). Para receber uma 2ª pessoa, ela precisa primeiro de três coisas: lembrar a conversa,
dizer «não sei» quando a busca não sustenta a resposta, e saber quem pode ver o quê.

## Ações para virar card

As prioridades são **propostas** da pesquisa. Quem sela é o maestro. Cada ação aponta o nó do grafo.
A coluna «Hoje» foi medida no código em 10/12 pela sessão da onion-central (main 29c384b), salvo
onde diz «sem medida».

### P0: antes da 2ª pessoa

| Ação | Nó no grafo | Hoje |
|---|---|---|
| Guardar uma memória curta da conversa por pessoa e reescrever a última pergunta antes de buscar no grafo (card SAC-1070, já em P0) | `C_FEATURE_CONVERSATION_MEMORY`, `C_PAIN_LOST_CONTEXT` | falta |
| Dar escore à busca: hoje ela devolve o 1º nó achado. A citação do nó já existe | `C_FEATURE_CITED_SOURCE_RETRIEVAL_MEASURED_1210` | tem em parte |
| Dizer «não achei no grafo» quando a busca não sustenta a resposta, e contar o que buscou | `C_UX_CALIBRATED_FALLBACK`, `C_PAIN_HALLUCINATION_WITHOUT_SOURCE` | tem em parte |
| Perguntar de volta quando a busca tem pouca confiança. Hoje só a pergunta sem assunto pede o tema, por regra de palavras | `C_UX_CLARIFY_VAGUE_QUESTION_MEASURED_1210` | tem em parte |
| Conferir a permissão da pessoa antes de buscar. Hoje há o papel de quem entra e o externo é barrado, mas sem pareamento | `C_FEATURE_PER_PERSON_PERMISSIONS` | falta |
| Separar o cérebro privado de cada pessoa e filtrar pelo participante | `C_PAIN_PRIVACY` | tem em parte (só o papel externo barrado foi medido) |

### P1: logo depois

| Ação | Nó no grafo | Hoje |
|---|---|---|
| Ler a mídia que chega. A leitura por tipo já existe, mas depende de uma ferramenta fora da main da mensageria. Ao vivo, a resposta é «não consegui baixar» | `C_FEATURE_MULTIMODAL_MEDIA_MEASURED_1210` | tem em parte |
| Desambiguar: reescrever sem perguntar quando a confiança é alta, perguntar quando é baixa | `C_UX_DISAMBIGUATION` | falta (inferido da medida) |
| Manter o custo por mensagem perto de zero ao ganhar memória e mídia | `C_PAIN_COST` | tem (sem medida) |

### P2: depois do P1

| Ação | Nó no grafo | Hoje |
|---|---|---|
| Conversa livre, sempre presa ao grafo | `C_PAIN_NO_FREE_CONVERSATION` | falta (sem medida) |
| Entrada guiada da nova pessoa | `C_PAIN_ONBOARDING` | tem em parte (só a falta de pareamento foi medida) |
| Capturar mídia e nota longa como card. Hoje o card coleta só o título, sem confirmação | `C_FEATURE_CAPTURE` | tem em parte |
| Medir o tempo de resposta quando entrar LLM, transcrição e visão | `C_UX_ACCEPTABLE_LATENCY` | tem (sem medida) |

O P3 (ação na conversa, repetição já curada, retorno e tom) é manutenção: está no grafo.
Ficam fora: pagamento no chat, trocar o WAHA pelos Channels do Claude Code (eles não têm WhatsApp)
e respostas longas com todas as leituras da pergunta.

## Cuidados antes de selar

- A coluna «hoje» foi medida no código em 10/12 pela sessão dona da onion-central (main 29c384b).
  É o relato dela, e o core não leu o código. O card no Linear criado pela conversa ainda não rodou
  ao vivo. Custo, latência, tom, retorno, repetição e conversa livre ficaram sem medida.
- Latência, tom, onboarding e custo por mensagem no WhatsApp não tiveram fonte confirmada.
  Uma próxima rodada com fontes nomeadas resolve isso por menos custo.
- O resumo da pesquisa põe a memória em P1 e o grafo a põe em P0. Este relatório segue o grafo.

## Custo

12.138.536 tokens, 160 agentes e 24 minutos, para 69 nós (cerca de 176 mil tokens por nó). A medida de 10/12 somou 4 nós ao grafo.
