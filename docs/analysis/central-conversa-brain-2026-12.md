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

A central já tem o canal, as ações e a busca no grafo. Para receber uma 2ª pessoa, ela precisa
primeiro de três coisas: lembrar a conversa, responder com a fonte ou dizer «não sei», e saber
quem pode ver o quê.

## Ações para virar card

As prioridades são **propostas** da pesquisa. Quem sela é o maestro. Cada ação aponta o nó do grafo.

### P0: antes da 2ª pessoa

| Ação | Nó no grafo | Hoje |
|---|---|---|
| Guardar uma memória curta da conversa por pessoa e reescrever a última pergunta antes de buscar no grafo | `C_FEATURE_CONVERSATION_MEMORY`, `C_PAIN_LOST_CONTEXT` | falta |
| Citar o nó de origem em toda resposta | `C_FEATURE_CITED_SOURCE_RETRIEVAL` | tem em parte |
| Dizer «não achei no grafo» quando a busca não sustenta a resposta, e contar o que buscou | `C_UX_CALIBRATED_FALLBACK`, `C_PAIN_HALLUCINATION_WITHOUT_SOURCE` | tem em parte |
| Perguntar de volta quando a pergunta é vaga, em vez de casar com uma decisão sem relação | `C_UX_CLARIFY_VAGUE_QUESTION` | falta |
| Conferir a permissão da pessoa antes de buscar (lista de quem entra, com pareamento) | `C_FEATURE_PER_PERSON_PERMISSIONS` | falta |
| Separar o cérebro privado de cada pessoa e filtrar pelo participante | `C_PAIN_PRIVACY` | tem em parte |

### P1: logo depois

| Ação | Nó no grafo | Hoje |
|---|---|---|
| Ler a mídia que chega: transcrever áudio, ler imagem e PDF, com alternativa local | `C_FEATURE_MULTIMODAL_MEDIA` | falta |
| Desambiguar: reescrever sem perguntar quando a confiança é alta, perguntar quando é baixa | `C_UX_DISAMBIGUATION` | falta |
| Manter o custo por mensagem perto de zero ao ganhar memória e mídia | `C_PAIN_COST` | tem |

### P2: depois do P1

| Ação | Nó no grafo | Hoje |
|---|---|---|
| Conversa livre, sempre presa ao grafo | `C_PAIN_NO_FREE_CONVERSATION` | falta |
| Entrada guiada da nova pessoa | `C_PAIN_ONBOARDING` | tem em parte |
| Capturar mídia e nota longa como card | `C_FEATURE_CAPTURE` | tem em parte |
| Medir o tempo de resposta quando entrar LLM, transcrição e visão | `C_UX_ACCEPTABLE_LATENCY` | tem |

O P3 (ação na conversa, repetição já curada, retorno e tom) é manutenção: está no grafo.
Ficam fora: pagamento no chat, trocar o WAHA pelos Channels do Claude Code (eles não têm WhatsApp)
e respostas longas com todas as leituras da pergunta.

## Cuidados antes de selar

- A coluna «hoje» veio da descrição da central, não da leitura do código. A sessão dona da
  onion-central deve conferir, sobretudo se a resposta já cita o nó.
- Latência, tom, onboarding e custo por mensagem no WhatsApp não tiveram fonte confirmada.
  Uma próxima rodada com fontes nomeadas resolve isso por menos custo.
- O resumo da pesquisa põe a memória em P1 e o grafo a põe em P0. Este relatório segue o grafo.

## Custo

12.138.536 tokens, 160 agentes e 24 minutos, para 65 nós (cerca de 187 mil tokens por nó).
