---
title: Radar E2 de 2026-12-26 — agentes que melhoram a si mesmos
date: 2026-12-26
kg: docs/evolution/research/radar-E2-2026-12-26/radar-E2-2026-12-26.kg.yaml
run_id: "sem run de Workflow (rodada da curadoria, KG-vps-724)"
tokens: 30373   # só o agente de leitura; as buscas da sessão principal não foram medidas
agents: 1
duration_min: 7   # aproximado
review_after: 2027-01-25
type: research
metodo: "2 buscas web (1 extended + 1 standard) + 1 agente web-fetch sobre o post primário da Anthropic; delta acadêmico por abstracts de arXiv; só fonte pública"
juiz_adversarial: "passada Elenxo pela curadoria; headline E FIGURAS da Anthropic confirmados no post PRIMÁRIO lido por inteiro (com correções: restrição era pesquisa de capacidades, não 'só segurança'; 'legal waiting period' é paráfrase); delta acadêmico de abstracts (secundário, nó aberto); 0 C_SUPERACAO"
---

# Radar E2 — self-improving (2026-12-26)

## Resposta primeiro
A auto-melhoria de agentes **amadureceu e não mudou de direção** — e um evento de fronteira entra como contexto: a **Anthropic pilotou um "speed limit" de 14 dias** na auto-melhoria (sobre o Model 8; só a pesquisa de **capacidades** vedada, o resto permitido por padrão). Nenhum claim da baseline foi refutado; a rodada **acrescenta** (por isso `x_supersedes_none`, sem reabrir nós).

## O que muda uma decisão da casa
Apoio **em parte** à aposta da casa (dois dos trabalhos citados, lidos só pelo resumo, SAGE e LifeSkill, mexem em pesos, e a casa não) (auto-melhoria GOVERNADA: experiência → skill/rule em markdown, com gate de promoção + selo humano, sem mexer em pesos):
- **Pesquisa:** Memento-Skills (mar/2026) é quase o nascimento-de-peça da casa — skills em markdown refinadas por experiência, sem atualizar pesos. O **ContinualSkillBench** (ago/2026) mede a falha que o gate existe para pegar: agentes "struggle to consolidate experience into robust and transferable skills".
- **Fronteira:** a Anthropic adota voluntariamente um freio/gate na auto-melhoria, ecoando a postura promoção-gated + humano-no-laço — noutra escala (treino de modelo, não workflow de agente).

**Nada novo a absorver** (a casa já faz). A **ação proposta**: medir a casa contra o problema do ContinualSkillBench — as skills nascidas pelo gate são transferíveis entre projetos/sessões, ou só adaptação local?

## Delta sobre a baseline
| plano | baseline (2026-08-31) | agora (2026-12-26) |
|---|---|---|
| nível-agente | Warp, PrimeIntellect /refine, self-learning-skills, KiroCrew | campo acadêmico amadureceu: Memento-Skills, SAGE, LifeSkill, ContinualSkillBench, survey (players da baseline não re-medidos) |
| governança de fronteira | — | Anthropic "speed limit" 14 dias (Model 8): uso em capacidades 0,3% vs ~12% (Model 7), queda ~98% |

## O piloto da Anthropic (primário, corrigido)
- Restrição: **só pesquisa de capacidades** ("make future frontier models better at solving harder problems"); todo o resto, incluindo mat/ciência, **permitido por padrão** (corrige o "usável só para segurança" das secundárias).
- Figuras: capacidades **0,3%** (IC 95% 0,1–1,1%) no Model 8 vs **~12%** (IC 95% 11–14%) no Model 7; **~98%** de queda; "preliminary"/"estimate".
- Violações "generally minor and unintentional". A regra de manter resultados fora do treino **não pôde ser aplicada de forma confiável** e foi suspensa após o período.
- Enquadra como **"proof of concept"**; fala em legislação que "could be workable" (NÃO a expressão "legal waiting period"); publicou política interna redigida.
- Anúncio 30/11 (post do Dario Amodei, não lido); resultados 21/12; 14 dias **a partir de 03/12**.

## NÃO-VERIFICADOS / lacunas
- Players da baseline (Warp, PrimeIntellect, self-learning-skills, KiroCrew) **não re-medidos**.
- Papers acadêmicos vêm de **abstracts** por busca, não lidos por inteiro.
- Política interna redigida da Anthropic e o post de anúncio do Dario **não lidos**.
- Robustez/transferibilidade das skills nascidas pelo **gate da casa** não medida contra o ContinualSkillBench (é a ação proposta, ainda não feita).

## Aufhebung (REGRA 89)
`x_supersedes_none`: a rodada acrescenta (campo amadureceu + evento de governança novo); nenhum claim da baseline E_F1_E2 foi refutado. Sem SUPERSEDES/external_edges.

## Valeu a pena
Custo baixo (1 agente, 2 buscas), fecha com contrato rc 0 limpo, e entrega um apoio em parte à aposta da casa + uma ação de medição nomeada (transferibilidade de skill).

## Fontes
- Anthropic, "Piloting a speed limit" (anthropic.com/news/piloting-a-speed-limit, 2026-12-21) — primário, lido por inteiro
- arXiv/HuggingFace abstracts: Memento-Skills, SAGE (2512.17102), LifeSkill (2606.04815), ContinualSkillBench, survey jul/2026 — secundário/preprint
