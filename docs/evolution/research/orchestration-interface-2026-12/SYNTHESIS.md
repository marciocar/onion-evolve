---
title: "Interface de orquestração e visualização do Onion e do ecossistema (dez/2026)"
date: 2026-12-04
kg: docs/evolution/research/orchestration-interface-2026-12/orchestration-interface-2026-12.kg.yaml
run_id: wf_7411ea43-94a
tokens: 8704464
agents: 106
duration_min: 22
review_after: 2027-01-03
type: research
mode: decision
---

# Interface de orquestração e visualização do Onion (dez/2026)

> **SSOT:** [`orchestration-interface-2026-12.kg.yaml`](./orchestration-interface-2026-12.kg.yaml), com 79 nós
> (radar `--integrity --schema` rc 0 e contrato rc 0). Esta página é **projeção**: se ela divergir do
> nó, vale o nó. A decisão está **ABERTA** em `D_ORCHESTRATION_INTERFACE_1204`, e quem sela é o maestro.

**Pergunta (modo decision, `Q_ORCHESTRATION_INTERFACE_1204`):** qual a melhor interface de orquestração e
visualização do Onion e do ecossistema (core e irmãs em tmux na VPS, grafo SSOT, Linear, GitHub, pulso da
batuta, maestro no terminal, no celular e no Artifact)? Opções: (1) terminal + tmux + baton, (2) painel
próprio, (3) produto de mercado, (4) híbrido.

## O que mediu

- **Telemetria nativa do Claude Code.** O CLI exporta por OpenTelemetry custo (`claude_code.cost.usage`, em
  **USD estimado**), tokens por tipo, tempo ativo, sessões, commits e PRs (`E_OTEL_COST_TOKENS_METRICS`,
  tier 10). Exporta métricas, eventos e traces por OTLP para qualquer backend (`E_SDK_OTEL_THREE_SIGNALS_OTLP`).
  Os traces (beta, `CLAUDE_CODE_ENHANCED_TELEMETRY_BETA=1`) modelam a linha do tempo em spans com `session.id`
  (`E_TRACES_TIMELINE_SPANS_SESSION_ID`) e têm o span `claude_code.tool.blocked_on_user`, que mede a espera
  pela decisão de permissão (`E_TRACES_BLOCKED_ON_USER_SPAN`, `E_BLOCKED_ON_USER_APPROVAL_LATENCY`).
- **Agent view nativo** (`claude agents`, research preview): agrupa as sessões de fundo em Pinned, Ready for
  review, Needs input, Working e Completed (`E_AGENT_VIEW_STATUS_GROUPS`). O supervisor para sessões ociosas
  depois de cerca de 1h sem anexo, e o reboot para todas (`E_AGENT_VIEW_SUPERVISOR_IDLE_STOP`).
- **Praticantes (tier 4-5).** Com 5 a 10 sessões o operador perde o rastreio
  (`E_PRACTITIONER_5_10_SESSIONS_LOSE_TRACK`). O gargalo é o humano (`E_PRACTITIONER_HUMAN_IS_BOTTLENECK`).
  O mecanismo proposto é um card por sessão com status e % de contexto (`E_PRACTITIONER_CARD_PER_SESSION_DASHBOARD`).
  Há quem rode 13 agentes em painéis tmux (`E_PRACTITIONER_13_AGENTS_TMUX`) e construa um dashboard sobre a
  mesma fonte a partir de 5 agentes (`E_PRACTITIONER_5PLUS_DASHBOARD_SAME_SOURCE`). O tmux não distingue
  bloqueado de trabalhando (`E_TMUX_NO_BLOCKED_VS_WORKING_STATE`), e uma camada de estado troca a vigilância
  por check-ins (`E_STATE_LAYER_REPLACES_BABYSITTING`).
- **Produto de mercado:** o agent-of-empires orquestra sobre sessões tmux comuns, com detecção de status,
  worktrees, dashboard web e revisão de diff (`E_AOE_HYBRID_TUI_WEB_OVER_TMUX`, tier 6).
- **Aprovação:** o Verifiable Action Card amarra a aprovação à ação exata, re-verificada na execução
  (`E_VAC_APPROVAL_BOUND_TO_ACTION`, tier 7).
- **Grafo em escala (tier 8).** Node-link tem eficácia baixa para quem lê grafo de conhecimento, sem
  número-teto (`E_KG_CONSUMERS_NODE_LINK_LOW_EFFICACY`). As alternativas são knowledge cards e linha do tempo
  (`E_KG_CARDS_TIMELINE_ALTERNATIVES`). O node-link não escala, e o artigo não dá número
  (`E_NODE_LINK_HAIRBALL_UNSCALABLE`). O BioFabric põe nós em linhas e arestas em colunas (`E_BIOFABRIC_ROWS_COLUMNS`).
- **Medido na casa pelo escritor (04/12):** `defaultMode=bypassPermissions` no settings do escopo usuário;
  0 ocorrências de `OTEL` ou `CLAUDE_CODE_ENABLE_TELEMETRY` nos settings de usuário e do repo; Claude Code
  local 2.1.337.

## Mercado

`E_MERCADO_ORCHESTRATION_INTERFACE_SEM_SINAL_DE_CAPITAL_1204`. O Thoughtworks Radar Vol. 35 (nov/2026) é o
único sinal de analista que sobreviveu. Ele põe a atenção humana como gargalo (`E_RADAR35_HUMAN_ATTENTION_BOTTLENECK`)
e a fila de atenção como o padrão para onde convergem as ferramentas de sessões paralelas, com Herdr em Assess
(`E_RADAR35_ATTENTION_QUEUE_HERDR`; a convergência é leitura do run). Põe ainda em Caution o
human-in-the-loop theater (`E_RADAR35_HITL_THEATER_CAUTION`). **Capital:** nenhuma rodada, M&A ou receita de
consoles multiagente, Langfuse, AgentOps, Devin, Factory ou Cursor background agents sobreviveu à verificação.
Isso **não prova ausência**. Do lado da oferta, o fornecedor da plataforma absorve o mecanismo (agent view com
fila por status, OTel com custo, tokens e `blocked_on_user`), e isso tira valor da opção (3).

## A decisão aberta

`D_ORCHESTRATION_INTERFACE_1204` (status **open**):

| Opção | Nó | Elenxo |
|---|---|---|
| **(1) terminal + tmux + `/meta:baton`** (status quo) | `C_OPCAO_1_TERMINAL_TMUX_BATON` | substrato que fica; sozinho não carrega estado nem fila de atos |
| **(2) painel web próprio** sobre o grafo | `C_OPCAO_2_PAINEL_WEB_PROPRIO` | o estado vem dos hooks e do pulso, não do painel |
| **(3) produto de mercado** como console principal | `C_OPCAO_3_PRODUTO_DE_MERCADO` | **descartada** como console; peças (OTel, hooks, agent view, aoe) viram insumo |
| **(4) híbrido**: tmux como execução; estado por hooks + pulso; fila de atos do maestro como vista primária (Artifact/celular); OTel local para carga; grafo em cards + linha do tempo | `C_OPCAO_4_HIBRIDO_FILA_DO_MAESTRO` | **recomendada como HIPÓTESE**, não veredito |
| **(4b) híbrido nativo-primeiro**: irmãs como sessões fixadas do agent view | `C_OPCAO_4B_HIBRIDO_NATIVO_PRIMEIRO` | só depois de dogfood com pin |

**A recomendação, «tmux como substrato, estado como interface».** O terminal, o tmux e as sessões nomeadas
seguem sendo onde o trabalho roda. Acima deles entra uma camada de estado por sessão (trabalhando, bloqueado
esperando o humano, pronto para revisão, concluído), alimentada pela telemetria OpenTelemetry nativa do Claude
Code e lida pelo `/meta:baton`. Ela se projeta numa fila de atenção e em cards no painel em Artifact, que é o
que o maestro usa no celular. A recomendação rejeita adotar produto de mercado e rejeita trocar o tmux pela
agent view nativa, que para sessões ociosas depois de ~1h e não sobrevive a reboot.

> **Divergência declarada:** essa é a formulação do sintetizador do run. O Elenxo (que vale, no nó D)
> confirma o híbrido, mas **como hipótese**, e corrige a fonte do estado. Com `bypassPermissions`,
> `blocked_on_user` fica zerado e não mede o maestro, e o USD estimado não é cota. O estado vem de hook
> Notification/Stop + pulso. O OTel entra para a carga, em tokens contra a janela de cota.

**Três objeções bloqueiam o selo** (narrative do nó D):

1. O contraponto «o terminal basta» e a aprovação móvel não têm nenhuma claim lida
   (`E_OBJECAO_SO_FONTES_PRO_PAINEL`, `E_OBJECAO_CORTE_REMOTE_CONTROL_MOVEL`, `E_OBJECAO_NAO_LIDA_APROVACAO_MOVEL_COA00`).
2. A falta de estado atribuída ao tmux se resolve por hook Notification/Stop (`E_OBJECAO_ESTADO_EXISTE_POR_HOOK`).
3. `blocked_on_user` e USD medem o objeto errado (`E_OBJECAO_BLOCKED_ON_USER_ZERADO_EM_BYPASS`,
   `E_OBJECAO_BLOCKED_ON_USER_NAO_E_O_MAESTRO`, `E_OBJECAO_USD_NAO_E_COTA`).

**Restrições do Elenxo:**

- (a) O gargalo a medir é a fila de **atos** do maestro: idade e tamanho, a partir dos selos do `/meta:decide`.
- (b) A carga se mede em tokens contra a janela de cota e na carga da VPS. O OTel se liga pelo settings do
  escopo usuário ou por managed settings, porque o do repo é ignorado e não viaja aos adotantes
  (`E_OBJECAO_CORTE_OTEL_DO_REPO_IGNORADO`).
- (c) O agent view não substitui a batuta enquanto as irmãs forem sessões tmux (`E_OBJECAO_AGENT_VIEW_SO_VE_O_QUE_DESPACHA`).
- (d) O «~50 nós» do corpus não tem fonte (`E_OBJECAO_NODE_LINK_50_SEM_FONTE`). Cards e linha do tempo são a
  vista padrão, e o node-link fica para inspeção.
- (e) O card de aprovação amarra a ação exata (estilo VAC: PR + sha re-verificado no «pode rodar»), mas a
  transferência não foi medida.

**Antes de selar:** dogfood do `/remote-control` para aprovar pelo celular, hook de estado ligado à barra do
tmux e ao pulso, e uma rodada `primaries` que leia as fontes móveis e as de contraponto cortadas por orçamento.

**Para selar:** `/meta:drive` (KIND decision) ou `/meta:decide` sobre `D_ORCHESTRATION_INTERFACE_1204`.

## Superações

As duas refutadas tiveram superação achada, e cada uma virou nó com `TRACES_TO` para `E_LACUNAS_ORCHESTRATION_INTERFACE_1204`:

- `C_SUPERACAO_20261204_AGENT_VIEW_PEEK_ANSWERS_QUESTIONS`: o peek do agent view responde **perguntas** sem
  anexar, mas **permissões** exigem anexar. A linha mostra o selo do PR pela cor dos checks, e o hook
  Notification dispara em `agent_needs_input`.
- `C_SUPERACAO_20261204_AOE_PWA_WEB_PUSH_APPROVAL`: o `aoe serve` é um PWA instalável, com visões Agent,
  Terminal, Diff e Files e Web Push (VAPID) de `approval` e `question` com deep-link. Isso enfraquece a parte
  móvel de `E_OBJECAO_AOE_TIER6_STATUS_NAO_INSPECIONADO`.

## NÃO-VERIFICADOS

Contabilidade em `E_LACUNAS_ORCHESTRATION_INTERFACE_1204` (status `unverifiable`) e no retorno do run:

- **Refutadas (2)**, ambas com superação (acima): o agent view com peek respondendo sem anexar e PR/CI por
  linha (0-3, tier 9); o `aoe serve` só com terminal no celular, sem notificação nem aprovação (0-3, tier 6).
- **Não verificadas (`unverified`): 0.**
- **Cortadas por orçamento de verificação (`notVerifiedByBudget`): 36 claims.** As que o Elenxo julgou
  pertinentes viraram os 15 `E_OBJECAO_CORTE_*`, entre elas o painel de aprovação abandonado pelo Munder
  Difflin v0.1.7, o orquestrador como proxy do humano, o `/remote-control` móvel e a convivência do agent view
  com nuvem e Projects.
- **Fontes cortadas por orçamento de fetch (`budgetDropped`): 44 URLs.** As 10 que o Elenxo nomeou são nós
  `E_OBJECAO_NAO_LIDA_*`: Better Stack sobre o aoe, Webmux (Windmill), agent teams em tmux, Omar Tech,
  aprovação móvel, agentbell, Skylands, Auth0 HITL/CIBA e Langfuse (tracing e custo).
- **Elenxo:** 50 objeções, das quais 45 sobreviveram e foram **todas** modeladas com `CONSTRAINS`. Destas,
  **9 bloqueiam**: USD não é cota; `blocked_on_user` zerado em bypass; agent view só vê o que despacha;
  `blocked_on_user` não é o maestro; só fontes pró-painel; estado existe por hook; remote-control móvel
  cortado; OTel do repo ignorado; aprovação móvel sem fonte lida. As 5 que não sobreviveram foram os achados
  9, 10, 14 e 18 e o descarte do aoe serve. O motor não recusou nenhuma objeção.
- **Ressalva do sintetizador:** nenhuma alegação de HN, Reddit, Lobsters, Discord ou GitHub Discussions
  sobreviveu. A voz de praticante vem de blogs e dev.to (tier 4-5). Nenhum produto nomeado foi comparado em
  benchmark.
- **Lacunas abertas:** contraponto «o terminal basta», aprovação móvel/assíncrona, capital, blips do Radar
  (Herdr, HITL theater) não abertos, fonte numérica do teto de node-link.

## valeu-a-pena

**8.704.464 tokens ÷ 79 nós ≈ 110k por nó** (106 agentes, 22 min). É praticamente o custo da pesquisa de
contexto de 04/12 (**113k/nó**, mesmo modo e mesma forma de run) e **2,75x** o da rodada `primaries` da
curadoria (**40k/nó**). Como lá, o Elenxo transformou as 45 objeções sobreviventes e os cortes em nós, sem
deixar nada fora do teto.

**Leitura:** valeu como varredura de descoberta. A pergunta tinha uma lacuna sem nome, a dos produtos e do
contraponto, e a varredura achou o que move a decisão: `blocked_on_user` zerado em bypass, USD que não é cota
e o OTel do repo ignorado. A próxima rodada **já tem nome**: as 10 fontes não lidas, o `/remote-control`, o
contraponto em fóruns e o capital. Ela deve rodar em `mode: 'primaries'`, com custo esperado perto de 40k/nó.
O que não se paga com pesquisa é o dogfood que o Elenxo pede antes do selo.
