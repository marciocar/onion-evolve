---
title: Radar E6 de 2026-12-26 — fronteira de modelos
date: 2026-12-26
kg: docs/evolution/research/radar-E6-2026-12-26/radar-E6-2026-12-26.kg.yaml
run_id: "sem run de Workflow (rodada da curadoria, KG-vps-724)"
tokens: 64332   # só o agente de leitura; as buscas da sessão principal não foram medidas
agents: 1
duration_min: 8   # aproximado
review_after: 2027-01-25
type: research
metodo: "buscas web diretas (1 extended + 2 standard) + 1 agente web-fetch sobre páginas OFICIAIS da Anthropic; só fonte pública"
juiz_adversarial: "passada Elenxo aplicada pela curadoria; 0 achados reprovados (todos de página oficial); 0 nós C_SUPERACAO"
---

# Radar E6 — fronteira de modelos (2026-12-26)

## Resposta primeiro
A **escada de modelos da casa está ATUAL**. Opus 5.6 e Sonnet 5.6 (lançados 2026-12-21) são o lineup mais novo que existe; **nenhum modelo Claude posterior** foi anunciado até 2026-12-26. A escada selada por palavra do maestro em 2026-12-22 — Opus 5.6 primário, Sonnet 5.6 secundário, Fable 5.2 degrau, piso Sonnet 5.5 — **não precisa mudar**. Resultado negativo de valor.

## O que a rodada ACRESCENTA (não supera nada — `x_supersedes_none`)
1. **Preço de catálogo do lineup atual** (por Mtok): Opus 5.6 **$4/$20**; Sonnet 5.6 **$2/$10**; Haiku 5.5 **$0.10/$0.50**; Fable 5.2 **$8/$40**. Leitura de cache a $0.20 (Opus 5.6 e Fable 5.2); modo rápido do Opus $8/$40; US-only 1.1x. Preço inalterado vs geração 5.5.
2. **Fable 5.2 é o modelo mais caro** do lineup — 2× o Opus 5.6. A premissa de "Fable como worker/juiz **barato**" por trás das perguntas 42–46 (Q_EXP_*) é **contradita** pelo catálogo. Como *degrau de fallback* a ordenação segue válida (degradação, não preço). O maestro decide as 42–46.
3. **Capacidade 3D nativa** ("Claude 3D Builds"; Opus "cria experiências 3D a partir de fotos", design de CAD). **Insumo direto para a frente da fábrica 3D da casa (KG-278)**: parte do trabalho pode vir do modelo. Existência confiável (oficial); ajuste à casa **não medido**.
4. **Salvaguardas**: o Opus 5.6 teve lançamento público adiado (atingiu o limiar CB-2 de risco em biologia sem salvaguardas); requisições de **biologia, criptografia e pesquisa de pré-treino de LLM** podem ser **redirecionadas a modelos anteriores**; em cibersegurança, a página não diz o destino. Corrobora a pergunta aberta da guarda-de-modelo (Q_SALVAGUARDA..._1218, grafo r32).

## O que muda uma decisão da casa
- **Escada de modelos:** nada muda (confirmada atual). **Esta é a razão de o E6 vir primeiro:** fecha a dúvida de "estamos no modelo certo?" com um não-precisa-mexer fundamentado.
- **Dois insumos para OUTRAS decisões** (não desta rodada): o preço do Fable (para as 42–46, do maestro) e a capacidade 3D (para a fábrica 3D / KG-278).

## NÃO-VERIFICADOS / lacunas
- Preço é **catálogo**, não custo real de uso da casa (mix×tokens) — não medido.
- Qualidade/ajuste da capacidade 3D à fábrica da casa — não testada.
- Claims de liderança em benchmark — do fornecedor, não verificados por terceiro.
- Título do item de notícias da Anthropic de 26/12 — não lido (resolvido como "não é modelo" por busca, não por leitura da página).
- Adiamento do próximo frontier p/ jan/2027 — fonte secundária.

## Aufhebung (REGRA 89 — rodada de radar reconcilia o corpus)
`x_supersedes_none`: a rodada confirma a escada selada em 22/12; nada da baseline é derrubado. Os achados acrescentam evidência. **Nota ao core:** ao gravar no onion-evolve, cablar as `external_edges` de proveniência (TRACES_TO à baseline E6 fable-5-1-superacao; SUPPORTS a Q_SALVAGUARDA no r32) — não possíveis no scratchpad isolado.

## Valeu a pena
Baixo custo (1 agente, 3 buscas), resultado acionável: fecha a dúvida da escada e entrega dois insumos (preço do Fable, 3D nativo) a frentes abertas.

## Fontes (públicas)
- platform.claude.com/docs — about-claude/models/overview (lineup, IDs, preço de catálogo, 1M contexto)
- anthropic.com/claude/opus e anthropic.com/claude-opus-5-6-and-sonnet-5-6 (lançamento 21/12, 3D, salvaguardas)
- claude.com/changelog/claude-opus-5-6-and-sonnet-5-6 (preço inalterado)
- anthropic.com/news (nenhum modelo após 21/12)
