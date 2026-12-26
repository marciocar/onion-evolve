---
title: Radar E7 de 2026-12-26 — treino e inferência
date: 2026-12-26
kg: docs/evolution/research/radar-E7-2026-12-26/radar-E7-2026-12-26.kg.yaml
run_id: "sem run de Workflow (rodada da curadoria, KG-vps-724)"
tokens: 24226   # só o agente de leitura; as buscas da sessão principal não foram medidas
agents: 1
duration_min: 6   # aproximado
review_after: 2027-01-25
type: research
metodo: "1 busca web extended + 1 agente web-fetch sobre a página oficial de deprecations da OpenAI; preço de inferência por trackers; só fonte pública"
juiz_adversarial: "passada Elenxo pela curadoria; fim do FT self-serve da OpenAI (15/12) confirmado em PRIMÁRIO; alta de preço de inferência é SECUNDÁRIA (nó aberto); dobra do Gemini 4 Argon não re-confirmada; pesos abertos não re-medidos; 0 C_SUPERACAO"
---

# Radar E7 — treino-inferência (2026-12-26)

## Resposta primeiro
A porta do **fine-tuning proprietário fecha mais rápido do que o anunciado**: a OpenAI encerrou a API self-serve de FT em **15/12/2026**, antes do corte original de 06/01/2027 (confirmado no primário). Preços de inferência de fronteira proprietária **subindo** (secundário). É o eixo **menos decisório** para a casa, por desenho — a casa não treina e é acoplada ao Claude Code.

## O que muda (pouco) uma decisão da casa
- A casa **não treina** → os fechamentos de FT são **panorama**, não ação.
- A casa **é exposta ao preço de inferência de fronteira via Claude Code**. O delta (FT proprietário fechando, preço de fronteira subindo) **reforça disciplinas já seladas**: (a) *capitalizar sempre / quem paga* fica mais urgente com o custo subindo; (b) o **degrau de modelo barato** na escada (eixo E6) e a postura *capacidade-local/aberta* (pesos abertos seguem em centavos) ganham valor quando o topo encarece.
- **Nada a absorver.**

## Delta sobre a baseline
| item | baseline (2026-10-27) | agora (2026-12-26) |
|---|---|---|
| fim do FT self-serve OpenAI | previa 2027-01-06 (novos jobs) | **antecipado para 2026-12-15** (primário) — SUPERA o nó-baseline |
| bases OpenAI | — | gpt-4.1/gpt-4o descontinuam 2027-01-14 (→ gpt-6-luna) |
| preço de inferência | Gemini 4 Argon com dobra prevista p/ 01/12 | fronteira proprietária subindo (GPT-5.5 US$5/US$30; OpenRouter +49–92%) — secundário |

## NÃO-VERIFICADOS / lacunas
- Só o fim do FT self-serve da OpenAI foi confirmado em **PRIMÁRIO**; a alta de preço de inferência é **secundária**, não ancorada.
- Dobra do **Gemini 4 Argon** (prevista 01/12 na baseline) **NÃO re-confirmada** nesta rodada.
- Preço de **pesos abertos** (Together/Fireworks) e o **Bedrock RFT** não re-medidos.
- A exposição real da casa ao preço do Claude Code **não quantificada** aqui — é do eixo E6 / da disciplina de custo.

## Aufhebung (REGRA 89)
`external_edges` SUPERSEDES: E_OPENAI_FT_SELFSERVE_CLOSED_20261215 → radar-E7-2026-10-27#E_OPENAI_FT_CLOSED_ALL_NEW_JOBS_20270106 (a data prevista 06/01 foi superada pelo fim real em 15/12). Alvo existe no repo do core; `dangling-external` só no scratchpad isolado.

## Valeu a pena
Custo baixo (1 agente, 1 busca) para o eixo menos decisório: confirma em primário a aceleração do fechamento do FT proprietário e fecha o Job 2 com honestidade sobre o que é secundário.

## Fontes
- OpenAI, página oficial de deprecations (developers.openai.com/api/docs/deprecations) — primário (fim do FT 15/12; bases 14/01)
- trackers de preço (pricingsaas, explainx, digitalapplied) citando OpenRouter — secundário (alta de inferência)
