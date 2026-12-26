---
title: Radar E4 de 2026-12-26 — capital no espaço de agentes
date: 2026-12-26
kg: docs/evolution/research/radar-E4-2026-12-26/radar-E4-2026-12-26.kg.yaml
run_id: "sem run de Workflow (rodada da curadoria, KG-vps-724)"
tokens: 45569   # só o agente de leitura; as buscas da sessão principal não foram medidas
agents: 1
duration_min: 7   # aproximado
review_after: 2027-01-25
type: research
metodo: "2 buscas web (1 extended + 1 standard) + 1 agente web-fetch sobre os comunicados primários da F5 e da Zenity; megarrodadas por trackers; só fonte pública"
juiz_adversarial: "passada Elenxo pela curadoria; F5/Zenity confirmado em PRIMÁRIO (comunicados da F5 e da Zenity); correção ('Runtime Boundaries' NÃO está no primário — descartado); megarrodadas de trackers (secundário, nó aberto); 0 C_SUPERACAO"
---

# Radar E4 — capital (2026-12-26)

## Resposta primeiro
O delta decisório: **a F5 vai comprar a Zenity por ~US$700M** (anúncio 03/12, pendente, fecha no FQ2 FY2027). A Zenity é governança/segurança de agentes, e o núcleo dela — na frase primária da própria empresa — é **"deterministically allows, modifies or blocks an action before it occurs"**: o bloqueio antes da ação, decidido pela intenção do agente. Isso **supera em parte** o nó-baseline (só a Zenity) (era "levantou US$125M").

## O que muda uma decisão da casa
**O capital reforça o bloqueio antes da ação, não a regra fixa.** Os dois eixos concordam no momento, não no modo:
- **E5 (padrão):** a NIST (tenet 08) diz que o determinístico é o mecanismo primário de decisão de acesso.
- **E4 (capital):** a F5 paga ~US$700M por bloqueio antes da ação, mas a opõe a regras fixas («Instead of relying on fixed rules»); Runlayer (US$90M) e Kernel (US$60M) capitalizam camadas de controle/identidade de agentes.

O ponto comum com a casa é o momento: bloquear antes da ação. O modo é outro: a Zenity decide por intenção e comportamento, e a casa por regra fixa. **Nada novo a absorver agora**; o capital reforça o bloqueio antes da ação e não valida a regra fixa.

## Delta sobre a baseline
| item | baseline (2026-08-31) | agora (2026-12-26) |
|---|---|---|
| Zenity | levantou US$125M Série C (governança de agentes) | **sendo adquirida pela F5 ~US$700M** (primário) |
| centro do capital | SpaceX/Cursor US$60B; OpenAI/Ona | agentes de código: Cognition ~US$78B; Replit adquire Cline (secundário) |
| camada de controle | — | Runlayer US$90M, Kernel US$60M (secundário) |
| KG/memória | (ver E1) | Graphon US$35M — medido no eixo E1 (primário) |

## Panorama (TRACKERS, secundário — não ancorado)
Cognition ~US$3B+ a US$78B (03/12); Databricks US$4B a US$236B; Exa US$500M a US$7B; Baseten, Ramp US$3B; Pickle US$73M; Viktor US$100M; Conduct US$100M. Agentes de código são o centro do capital — panorama competitivo, não concorrência da casa (que roda sobre o Claude Code).

## NÃO-VERIFICADOS / lacunas
- Só F5/Zenity confirmado em **PRIMÁRIO**; megarrodadas de **trackers** (números divergem).
- Aquisição ainda **PENDENTE** (não fechada); valuation da Zenity **não divulgada**; a Zenity não publicou nada próprio sobre a aquisição.
- Itens da baseline não re-medidos: SpaceX/Cursor (conclusão não confirmada), HappyRobot, OpenAI/Ona.
- "Runtime Boundaries" (secundárias) **não está** no primário — descartado.

## Aufhebung (REGRA 89)
`external_edges` SUPERSEDES: E_F5_ZENITY_ACQUISITION_20261203 → maestro-vivo-2026-08#E_F1_E4_CAPITAL (supera em parte: só a Zenity). Alvo existe no repo do core; `dangling-external` só no scratchpad isolado.

## Valeu a pena
Custo baixo (1 agente, 2 buscas); um delta primário (F5/Zenity) que supera a baseline e, cruzado com o E5, dá a leitura: padrão e capital sustentam bloquear antes da ação; só o padrão sustenta a regra determinística.

## Fontes
- F5, "F5 to acquire AI agent security leader Zenity" (f5.com, 2026-12-03) — primário
- Zenity, press release 2026-08-03 (zenity.io) — primário (frase do gate determinístico)
- trackers de funding (newmarketpitch, genztech, theaiinsider) — secundário (megarrodadas)
