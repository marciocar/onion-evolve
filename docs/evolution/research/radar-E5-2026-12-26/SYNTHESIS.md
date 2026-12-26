---
title: Radar E5 de 2026-12-26 — gates determinísticos
date: 2026-12-26
kg: docs/evolution/research/radar-E5-2026-12-26/radar-E5-2026-12-26.kg.yaml
run_id: "sem run de Workflow (rodada da curadoria, KG-vps-724)"
tokens: 57120   # só o agente de leitura; as buscas da sessão principal não foram medidas
agents: 1
duration_min: 7   # aproximado
review_after: 2027-02-24
type: research
metodo: "2 buscas web (1 extended + 1 standard) + 1 agente web-fetch sobre o blog oficial da NIST e o resumo de comentários do NCCoE; só fonte pública"
juiz_adversarial: "passada Elenxo pela curadoria; tenets 07/08 confirmados em PRIMÁRIO (blog NIST); correções aplicadas (CAISSI, não CAISI; 'policy fora do agente'/'risk score' = paráfrase CSA); PDF do NCCoE não lido; 0 C_SUPERACAO"
---

# Radar E5 — gates determinísticos (2026-12-26)

## Resposta primeiro
O mundo-padrão **convergiu para a aposta da casa**. A NIST publicou (2026-10-27) **10 design tenets propostos** para identidade/autorização de agentes, com dois diretamente sobre o nosso diferencial:
- **Tenet 08 — Deterministic Access Decisions:** o determinístico é o "primary mechanism for making access decisions"; o probabilístico é só insumo.
- **Tenet 07 — Separation of Policy from Reasoning:** "guardrails alone are insufficient" (literal).

## O que muda uma decisão da casa
- **Validação externa citável.** A doutrina de gate determinístico da casa (hooks exit-2, REGRAs HARD, política fora do modelo) agora tem uma **âncora de autoridade** — a NIST — para citar. Não é trocar de rumo; é ganhar respaldo.
- **Mapeamento 1:1 dos tenets na maquinaria da casa:** 05 Human-in-the-Loop ≈ prompts ASK/aprovação · 06 Mandates/Constraints ≈ REGRAs HARD · 08 ≈ hooks exit-2 · 10 Immutable Evidence ≈ log de auditoria / proveniência do KG.
- **Cross-ref ao cedar-policy PARQUEADO (SAC-1651 item 1):** no **resumo dos comentários públicos** do NCCoE, **comentaristas apontaram Cedar** (ao lado de OPA/NGAC/AuthZEN) como opção de linguagem de política — **não** é o concept paper que o nomeia, **nem** recomendação da NIST. Ainda assim mostra interesse de mercado em Cedar — insumo (com essa ressalva) para a decisão do anel cedar que está com o maestro.

## Delta sobre a baseline
| item | baseline (2026-08-31) | agora (2026-12-26) |
|---|---|---|
| NIST | "CAISI lançou a iniciativa (fev/2026)" | **10 design tenets propostos (out/2026)**; nome hoje é **CAISSI** |
| concept paper | — | NCCoE (fev/2026): adaptar padrões existentes (OAuth 2.0, SPIFFE/SPIRE); 614 comentários. Comentaristas apontaram Cedar/OPA/NGAC/AuthZEN (não é recomendação da NIST) |
| tendência | ferramentas isoladas (Sponsio, Statewright, FailproofAI) | vocabulário convergido: hooks ALLOW/ASK/DENY, tool-registration, rollout audit-first |

## NÃO-VERIFICADOS / lacunas
- Os tenets são **PROPOSTOS**, não padrão final — podem mudar.
- Deriva de nome na baseline (**CAISI → CAISSI**) — corrigir no registro.
- PDF do concept paper do NCCoE **não lido**: OAuth 2.1 e OIDC não confirmados por nome.
- Ferramentas da baseline (Sponsio, Statewright, FailproofAI) **não re-medidas** (estrelas/estado).
- "Política fora do agente" e "risk score" são **paráfrase da CSA** (secundária), não literal da NIST.

## Aufhebung (REGRA 89)
`external_edges` SUPERSEDES: E_NIST_10_TENETS_20261027 → maestro-vivo-2026-08#E_F1_E5_GATES_DETERMINISTICOS (supera a parte da NIST). Alvo existe no repo do core; o `dangling-external` só aparece no scratchpad isolado.

## Valeu a pena
Custo baixo (1 agente, 2 buscas) para o achado de maior valor do radar até aqui: uma autoridade (NIST) que valida a aposta estrutural da casa e um cross-ref direto a uma decisão parqueada (cedar).

## Fontes
- NIST Cybersecurity Insights, "Design Tenets for Agent Identity Management Systems", 2026-10-27 (primário)
- NCCoE "summary of comments" (pages.nist.gov/nccoe-ai-identity) (primário)
- CSA research note 2026-11-09 (secundário — corrobora data e tenets)
