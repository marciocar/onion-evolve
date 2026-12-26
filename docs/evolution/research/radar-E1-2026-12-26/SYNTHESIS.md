---
title: Radar E1 de 2026-12-26 — grafos e memória para agentes
date: 2026-12-26
kg: docs/evolution/research/radar-E1-2026-12-26/radar-E1-2026-12-26.kg.yaml
run_id: "sem run de Workflow (rodada da curadoria, KG-vps-724)"
tokens: 53361   # só o agente de leitura; as buscas da sessão principal não foram medidas
agents: 1
duration_min: 6   # aproximado
review_after: 2027-01-25
type: research
metodo: "1 busca web extended + 1 agente web-fetch sobre o site oficial da Graphon; categoria de memória por fontes secundárias; só fonte pública"
juiz_adversarial: "passada Elenxo pela curadoria; Graphon confirmado em primário; data e clientes NÃO confirmados (descartados/declarados); categoria de memória só secundária (nó aberto, conf 0.5); 0 C_SUPERACAO"
---

# Radar E1 — kg-agente (2026-12-26)

## Resposta primeiro
O mercado de **grafos+memória para agentes** adensou e capitalizou desde a baseline. O delta mais forte: a **Graphon saltou de seed US$8,3M ("não é player") para Série A de US$35M** (líder RRE Ventures, total US$43,3M) — confirmado no site da própria empresa. Isso **supera em parte** o nó-baseline (só a Graphon) (Aufhebung, external_edges SUPERSEDES).

## O que muda uma decisão da casa
- A aposta da casa num **KG GOVERNADO** (fonte única da verdade com gates HARD de escrita, leitura determinística) **não é ameaçada** — os players capitalizados fazem MEMÓRIA/BUSCA (recall episódico, ontologia multimodal), não verdade governada com gate de escrita. A distinção [kg-vs-plataforma] da baseline **sobrevive**.
- O capital **VALIDA a direção** KG-para-agente e nomeia **mecanismos a observar/absorver**: construção automática de ontologia e a compressão "graphon" para guiar busca (Graphon); memória open-source vetor+KG (Cognee).
- Não é um "trocar de rumo"; é "a aposta está no caminho que o mercado está financiando, e o diferencial (governança por gate) segue nosso".

## Delta sobre a baseline
| item | baseline (2026-08-31) | agora (2026-12-26) |
|---|---|---|
| Graphon | seed US$8,3M, "não é player" | **Série A US$35M, total US$43,3M, RRE** (primário) |
| Cognee | US$7,5M seed, memória vetor+KG | persiste (~US$7,5M; secundário) |
| categoria "memória de agente" | Cloudflare Agent Memory + Cognee | adensada: +Mem0 (~US$24M), Zep (secundário) |

## NÃO-VERIFICADOS / lacunas
- Data exata da Série A da Graphon: não confirmada em primário (valid_from aproximado nov/2026).
- Clientes da Graphon (49ers, Hitachi Rail) relatados por secundárias **não constam** no site primário — descartados.
- Cognee/Mem0/Zep: só fontes secundárias, números divergentes — não ancorados.
- Cloudflare "Agent Memory" (da baseline) não re-medido nesta rodada.
- Ameaça ao grafo de GOVERNANÇA da casa (distinta de memória) segue **não medida** — lacuna herdada da baseline.

## Aufhebung (REGRA 89)
`external_edges` SUPERSEDES: E_GRAPHON_SERIE_A_35M_20261226 → maestro-vivo-2026-08#E_F1_E1_KG_AGENTE (supera em parte: só a Graphon). Alvo existe no repo do core; o `dangling-external` só aparece no scratchpad isolado.

## Valeu a pena
Baixo custo (1 agente, 1 busca), um delta de capital bem fundamentado em primário que atualiza a baseline e reforça — não derruba — a tese da casa.

## Fontes
- graphon.ai/blog/understanding-our-world e graphon.ai/about (primário — Série A, total, produto)
- buscas web (secundário — Cognee, Mem0, Zep; números divergentes, declarados)
