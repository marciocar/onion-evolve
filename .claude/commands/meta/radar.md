---
name: radar
description: >
  Percepção externa do Onion — re-mede os 7 eixos de mundo (KG-agente, self-improving,
  ecossistema Claude Code, capital, gates determinísticos, fronteira de modelos, treino e
  inferência) contra a baseline DATADA da última rodada, com juiz adversarial por eixo. Maestro-invocado, nunca
  agendado (MOAT W7); a REGRA 65 detecta a idade no lint e o humano dispara.
category: meta
tags: [radar, research, market, external-perception, orchestration]
version: "1.1.0"
updated: "2026-10-26"
argument-hint: "[E1..E7 | vazio = eixos vencidos pela REGRA 65 | --all]"
related_commands:
  - /meta:kg-freshness
  - /meta:evolve
  - /meta:orchestrate
related_agents:
  - research-agent
allowed-tools: Bash, Read, Write, Edit, Task, WebSearch, WebFetch
---

# 📡 /meta:radar — o mundo, re-medido contra a baseline

## 🎯 Objetivo

Fechar o buraco que o programa MAESTRO-VIVO mediu (2026-08-31): o Onion tinha 7 instrumentos de
introspecção e **zero percepção externa recorrente** (S9 parada desde 07-06). Cada rodada mede o
**DELTA** de um ou mais eixos contra a baseline datada — nunca re-deriva o que já foi selado.

## Invariantes (não negociáveis)

- **Maestro-invocado** (W7 = MOAT): nenhum cron/loop/auto-start. A detecção de idade é da
  REGRA 65 (lint, SOFT por eixo vencido — default 45 dias) — a máquina detecta, o humano roda.
- **Juiz-fixo por eixo** (`opus/high`, mandato REFUTAR, ABRE as fontes): calibrado no programa
  (13/47 findings reprovados por fonte fabricada — sem juiz, entrariam na síntese). Reprovar exige
  **critério pré-registrado + superação** (SAC-151): os critérios do eixo entram no prompt do juiz
  ANTES dele rodar, todo finding reprovado devolve `criterio: {id, comando}` e `superacao: {classe,
  achada, o_que, medida}` (a fonte, variante ou caminho que entregaria o que o finding prometia), e a sessão
  roda `bash .claude/validation/judge-verdict-check.sh <vereditos.json>` antes da síntese: rc 1 =
  reprovação recusada, contada, e o finding fica não-julgado. Superação achada vira nó
  `C_SUPERACAO_<AAAAMMDD>_…` com `TRACES_TO` à reprovação.
- **write(KG) por rodada**: grafo próprio `docs/evolution/research/radar-<eixo|all>-<data>/`,
  reconciliando o que a rodada derrubar da **baseline anterior do eixo** (Aufhebung) — e são
  **três** desfechos, não um. Cobrado pela **REGRA 89 (Rodada de radar selada reconcilia o corpus
  que superou (Aufhebung), com catraca)**:
  1. `SUPERSEDES` no próprio grafo, quando o nó derrubado vive nele;
  2. `external_edges` no topo do grafo, quando o nó derrubado vive na rodada ANTERIOR — e este caso é
     a regra, não a exceção. Um item por nó derrubado, sem `from` (quem supera é a rodada inteira):
     ```yaml
     external_edges:
       - to: "docs/evolution/research/radar-E3-<data>-rN/radar-E3-<data>-rN.kg.yaml#<NÓ>"
         edge_type: SUPERSEDES
     ```
     É a forma do contrato v4.3 (2026-10-10, SAC-98), e o gate do CI **confere que o alvo existe**
     (`integrity.dangling-external`, contra todos os `.kg.yaml` rastreados): alvo inventado reprova.
     Até a v4.2 a aresta do motor era INTRA-ARQUIVO, e a forma era a chave própria
     `meta.x_supersedes_external`, que **não conta mais** na REGRA 89 (não se conferia o alvo);
     o corpus foi migrado por `kg-migrate-v3.py --external-edges` (core-only);
  3. `meta.x_supersedes_none: <razão>`, quando a rodada genuinamente não derrubou nada — desfecho de
     1ª classe. **Forçar `SUPERSEDES` inventado é pior que a dívida**, e a razão tem de dizer
     contra QUAL baseline se mediu (a do eixo, não um corpus qualquer). Exige **valor**: campo vazio
     não conta. ⚠️ **Escreva com o prefixo `x_`**: o contrato só reconhece extensão com `x_`, e o
     gate do CI reprova rodada nova que traga a chave sem ele (medido em 2026-10-08).
- **Lacuna declarada é desfecho de 1ª classe** (molde `E_REDDIT_INALCANCAVEL`): fonte
  inalcançável vira `lacunas_declaradas`, nunca finding.

## Os eixos

Os eixos e as datas vivem em `docs/onion/radar-baselines.yaml` (SSOT); esta tabela diz o escopo.

| Eixo | Mede | Fronteira |
|---|---|---|
| `E1-kg-agente` | KG para agentes, memória e grafos de conhecimento | — |
| `E2-self-improving` | sistemas que se auto-melhoram | — |
| `E3-claude-code-delta` | o delta do Claude Code contra a versão da última rodada | gatilho de versão da REGRA 65; `/meta:cc-update` |
| `E4-capital` | rodadas, M&A, parcerias e down rounds | invariante de toda pesquisa |
| `E5-gates-deterministicos` | gates e guardas determinísticos no mercado | — |
| `E6-fronteira-modelos` | o modelo da **sessão**: lançamento, capacidade, lineup e preço | guarda `session_models`/`session_floor`, lidos pela PreModelSwitch (libera e corrige: modelo mais novo que a escada abre a pendência de selo) |
| `E7-treino-inferencia` | a **trajetória do mercado** de treino e inferência: treino próprio, retreino e fine-tuning, APIs de ajuste que abrem e fecham, plataformas de pesos abertos, modelos pequenos, inferência e custo | não toca a escada de modelos (isso é E6); fontes no grupo `treino-inferencia` de `docs/onion/radar-sources.yaml` |

O **E7** foi aberto em 2026-10-26 por decisão do maestro, **sem rodada**: a curadoria mediu que o E6
não tinha nenhuma menção a treino, fine-tuning, LoRA, destilação, quantização ou inferência, e que o fim
do fine-tuning self-serve da OpenAI (desde 2026-05-07) passou pelo radar sem ser visto. Enquanto não
roda, ele declara `never_run:` no baseline e a REGRA 65 o acusa SOFT como nunca-rodado (nunca HARD).
Ao selar a 1ª rodada, entram `last_run` e `kg:`, e sai o `never_run:`.

## Etapas

1. **Escopo**: sem argumento → eixos acusados pela REGRA 65 (`bash .claude/validation/lint-artifacts.sh`
   ou leia `docs/onion/radar-baselines.yaml`); `E<N>` → só o eixo; `--all` → os 7.
   `--axis <slug>` → eixo AD-HOC (tema livre fora de E1–E7): a rodada usa a lente de
   `common/prompts/research-doctrine.md` e o workflow `/onion-research`; ao selar, o eixo entra em
   `docs/onion/radar-baselines.yaml` como `AX-<slug>` com `last_run` e `kg:` — a REGRA 65 passa a
   cobrar a idade dele como dos demais. Fontes por eixo: `docs/onion/radar-sources.yaml`.
2. **Fan-out** via skill `onion-orchestration` — molde EXECUTÁVEL: o F1 do programa
   (`data/f1-scan-mundo.json` guarda o shape; pipeline scan `sonnet/medium` → juiz `opus/high`
   por eixo, schemas com `source`+`source_date` obrigatórios, `.filter(Boolean)` + contagem de
   descarte). Método nos prompts: **search-by-trajectory** (created:> + sort=stars, HN Algolia)
   e **follow-the-money** — buscar por nome conhecido só acha incumbente.
   A lente inteira (corpus primeiro, tiers de fonte, bi-temporal, revisita) vive em
   [`common/prompts/research-doctrine.md`](../common/prompts/research-doctrine.md) — referencie, não copie.
3. **write(KG)** + radar exit 0 + SYNTHESIS com contrato de custo (run_id/tokens/agents/duration).
4. **Selar a baseline**: atualizar `last_run` e `kg:` do eixo em `docs/onion/radar-baselines.yaml`
   **no mesmo commit** do grafo — baseline sem rodada é o carimbo-sem-medição que o
   `/meta:kg-freshness` existe para impedir.
5. **PR** com resíduo REGRA 56; vereditos que derrubam decisão selada ficam PROPOSTOS (flip é humano).

## Referências

- Programa-mãe (rodada 0, 2026-08-31): `docs/evolution/research/maestro-vivo-2026-08/`
- REGRA 65: `.claude/validation/lint-artifacts.sh` · bancada `run_radar_staleness_selftests`
- Doutrina de pesquisa: memórias `search-by-trajectory-not-by-name` · `follow-the-money-e-eixo-de-pesquisa` · `verify-external-for-current`
