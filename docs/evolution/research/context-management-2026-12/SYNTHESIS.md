---
title: "Gerenciamento de contexto das sessões do Claude Code — o Onion pode assumir, e como? (dez/2026)"
date: 2026-12-04
kg: docs/evolution/research/context-management-2026-12/context-management-2026-12.kg.yaml
run_id: wf_5f586beb-fcd
tokens: 8589734
agents: 106
duration_min: 22
review_after: 2027-01-03
type: research
mode: decision
---

# Gerenciamento de contexto das sessões do Claude Code (dez/2026)

> **SSOT:** [`context-management-2026-12.kg.yaml`](./context-management-2026-12.kg.yaml), com 76 nós
> (radar `--integrity --schema` rc 0 e contrato rc 0). Esta página é **projeção**: se ela divergir do
> nó, vale o nó. A decisão está **ABERTA** em `D_CONTEXT_MANAGEMENT_CC_SESSIONS_1204`, e quem sela é o maestro.

**Pergunta (modo decision, `Q_CONTEXT_MANAGEMENT_CC_SESSIONS_1204`):** o Onion pode assumir o
gerenciamento de contexto das sessões do Claude Code? Se pode, como: quando compactar e quando abrir sessão
nova com bilhete, o que vai para memória, grafo, worklog e transcrito, qual o orçamento por etapa do ciclo
e como medir a perda?

## O que mediu

- **O gatilho nativo mudou.** Desde a 2.1.334 (01/12/2026), o auto-compact dos modelos de 1M dispara perto
  de **400K tokens**, em rollout gradual e configurável por `/autocompact`
  (`E_CC_AUTOCOMPACT_NEAR_400K_2_1_334`, tier 10, 3-0). A 2.1.336 passou a contar o `used_percentage` da
  status line contra essa janela (`E_CC_AUTOCOMPACT_WINDOW_CONFIG_LINE`). A versão local é a 2.1.336.
- **Context editing e memory tool são da API/SDK.** O `clear_tool_uses` limpa por padrão em 100K, mantém
  os 3 tool uses mais recentes e mede tokens removidos, não perda de sentido (`E_API_CLEAR_TOOL_USES_DEFAULTS`,
  `E_API_CONTEXT_EDITING_MEASURES_TOKENS_NOT_MEANING`). O memory tool roda no cliente e se replica com
  arquivos locais (`E_MEMORY_TOOL_CLIENT_SIDE_REPLICABLE`).
- **A orientação da Anthropic:** `/clear` a cada tarefa nova. O auto-compact é pior quando o modelo não
  prevê a direção do trabalho, e `/compact <dica>` proativo é preferível (`E_ANTHROPIC_CLEAR_PER_NEW_TASK`,
  `E_AUTOCOMPACT_WORST_UNPREDICTABLE_DIRECTION`).
- **Papers.** O ganho de gerenciar o contexto cai de 35,7 pp (32k) para 2,7 pp (128k)
  (`E_MANAGEMENT_GAIN_SHRINKS_WITH_WINDOW`). Não há limiar fixo de degradação (`E_DEGRADATION_NO_FIXED_ONSET`).
  A perda se mede pelo **comportamento** depois da compactação, não pela retenção (`E_LOSS_MEASURED_BY_BEHAVIOR`).
  Monitores perdem detecção depois de ~800K (`E_MONITORS_MISS_AFTER_800K`).
- **Fonte interessada.** Grep no transcrito recupera de 77% a 94%, e contexto novo apontando para o registro
  preserva o recall (`E_TRANSCRIPT_GREP_RECALL_77_94`, `E_FRESH_CONTEXT_POINTER_KEEPS_RECALL`,
  `E_COMPACTION_LOSES_EXACT_VALUES`). Vem de autor único da CtrlB, que avalia o próprio produto; conta como
  sinal, não como base.
- **Comunidade:** o `claude-auto-handoff` troca o auto-compact por bilhete + `/clear` aos 160K, numa janela
  de 200k (`E_AUTO_HANDOFF_160K_COMMUNITY`). O mecanismo transfere; o número, não.
- **Medido na casa pelo Elenxo e pelo escritor:** o breadcrumb do PreCompact faz `exit 0` na `main`
  (`E_OBJECAO_BREADCRUMB_NO_OP_NA_MAIN`). O MEMORY.md estoura o teto e perde linhas (26.516 bytes;
  `E_OBJECAO_MEMORY_INDEX_TETO_PERDE_LINHAS`). Os settings não têm `cleanupPeriodDays` nem
  `autoCompactWindow`, e o JSONL mais antigo é de 2026-11-05 (`E_OBJECAO_TRANSCRITO_NAO_DURAVEL_E_FONTE_INTERESSADA`).

## Mercado

`E_MERCADO_CONTEXT_ENGINEERING_SEM_SINAL_DE_CAPITAL_1204`. A técnica está consolidada: o Thoughtworks
Radar pôs context engineering em **Adopt** em abr/2026 (`E_RADAR_CONTEXT_ENGINEERING_ADOPT`) e trata a janela
como superfície de design (`E_RADAR_WINDOW_AS_DESIGN_SURFACE`). **Capital:** nenhuma rodada, M&A ou valuation
de quem vende memória para agentes sobreviveu à verificação. É a mesma leitura do corpus em 09/2026
(`poda-instruction-bloat-2026-09`). A Anthropic entrega o mecanismo dentro do produto. Pela ressalva do
Elenxo, «sem sinal» é ausência de busca bem-sucedida, não prova de ausência (`E_OBJECAO_EIXO_MERCADO_CAPITAL_VAZIO`).

## A decisão aberta

`D_CONTEXT_MANAGEMENT_CC_SESSIONS_1204` (status **open**):

| Opção | Nó | Elenxo |
|---|---|---|
| **A — contexto-medido**: instrumentar primeiro (limiar efetivo, PreCompact com marcador em qualquer branch, `cleanupPeriodDays` + arquivo dos JSONL, guarda do teto do MEMORY.md) e só então decidir `autoCompactWindow` | `C_OPCAO_A_CONTEXTO_MEDIDO` | **recomendada agora** (menor fatia, pré-requisito de B e C) |
| **B — bilhete-antes-do-auto**: hook mede o contexto; no limiar medido, nega ferramenta nova, grava o bilhete e sai pelo `/meta:restart` | `C_OPCAO_B_BILHETE_ANTES_DO_AUTO` | **só piloto**, num A/B de continuação contra C |
| **C — compactação-guiada**: auto-compact nativo + `/compact <dica>` no fim de cada etapa + STATE.md reinjetado no SessionStart | `C_OPCAO_C_COMPACTACAO_GUIADA` | braço de comparação da B |
| **D — status quo 400K** | `C_OPCAO_D_STATUS_QUO_400K` | **reprovada** (compacta na main sem rastro) |
| **E — transcrito como memória** | `C_OPCAO_E_TRANSCRITO_COMO_MEMORIA` | **reprovada** até haver retenção e arquivo |

> **Divergência declarada:** o sintetizador do run recomendou «troca com bilhete na fronteira de etapa»,
> que fica perto da B. O Elenxo reprovou essa leitura como padrão e pôs a A primeiro. O nó D carrega a
> recomendação do Elenxo, e é ela que vale.

**As 8 restrições do Elenxo** (narrative do nó D):

1. O limiar efetivo da casa não está medido (rollout gradual, `Q_LINEAR_SAC_663` aberta). Nenhum número
   entra em `autoCompactWindow` ou no limiar do handoff antes dessa medida. O 160K não transfere.
2. O transcrito **não é durável**: sem `cleanupPeriodDays` (o padrão é 30 dias). Um bilhete que aponte
   para o transcrito exige antes a retenção fixada e o arquivamento.
3. Os achados 18 a 20 (CtrlB) contam como sinal, não como base de padrão. As claims independentes de
   retenção foram refutadas.
4. Recall não é continuação. A B só vira padrão depois de um A/B de continuação ou dos probes da Factory.
   Na sessão orquestradora, é preciso fixar o estado externo (Linear, PRs, pares) ou usar probes.
5. Agentes não buscam sozinhos (`recall_event` nunca chamado em 36 de 64 configurações). O essencial vai
   **injetado** pelo SessionStart a partir do STATE.md.
6. O MEMORY.md estoura o teto e perde linhas. A memória precisa de guarda de tamanho e de leitura sob
   demanda por tópico.
7. O orçamento por etapa, o eixo de mercado/capital e o emergente (Codex, Cursor, Gemini CLI, Devin, Letta)
   são lacunas sem claim. O orçamento sai dos transcritos da casa.
8. Context editing e memory tool são da API/SDK. Na sessão interativa, o equivalente é isolar saída grande
   em subagente.

**Divisão proposta, sujeita a medida:** a memória guarda preferências e doutrina do maestro (índice curto
com teto). O grafo guarda decisões e evidências datadas. O worklog/STATE.md guarda intenção, decisões da
sessão, próximo passo e índice de artefatos. O transcrito vira arquivo bruto, só depois da retenção fixada.

**Para selar:** `/meta:drive` (KIND decision) ou `/meta:decide` sobre `D_CONTEXT_MANAGEMENT_CC_SESSIONS_1204`.

## Superações

As quatro refutadas tiveram superação achada, e cada uma virou nó com `TRACES_TO` para `E_LACUNAS_CONTEXT_MANAGEMENT_1204`:

- `C_SUPERACAO_20261204_SERVER_COMPACT_TRIGGER_150K`: o `compact_20260112` server-side dispara por
  padrão em **150K** (mínimo 50K). Os 100K e as 5 seções eram do `compaction_control` client-side do SDK,
  que está depreciado.
- `C_SUPERACAO_20261204_ANCHOR_EXTRACTION_LITERAL_ONLY`: um extrator determinístico retém 79,1% contra
  16,0% em retenção **literal**, mas reter strings não garante continuar a tarefa. Mecanismo: extrair âncoras
  (paths, SHAs, PRs) no PreCompact ou no bilhete, como complemento.
- `C_SUPERACAO_20261204_COMPACT_BENCH_CC_PROMPT_NOT_PRODUCT`: o 15,0% é do **prompt** do CC com o
  resumidor Kimi-K3, em fronteira artificial, e não do produto rodando com modelo Anthropic.
- `C_SUPERACAO_20261204_FROZEN_OBLIGATIONS_LIST_AT_STOP`: reapresentar no stop a lista congelada de
  obrigações passou 10/10 contra 5/10 (p=0,0325, n=10, uma tarefa, gpt-5.4-mini). Mecanismo: reinjetar
  no stop a lista do worklog ou do grafo.

## NÃO-VERIFICADOS

Contabilidade em `E_LACUNAS_CONTEXT_MANAGEMENT_1204` (status `unverifiable`):

- **Refutadas (4)**, todas citadas acima: compact 100K/5 seções (0-3, tier 10); extração 79,1% contra 16,0%
  (1-2, tier 7); retenção em produção com «o CC reteve 15,0%» (1-2, tier 7); checklist externo 10/10 contra
  5/10 (0-3, tier 6). Por consequência, a externalização em worklog/grafo fica **sem p-valor próprio** e se
  apoia em mecanismo e prática.
- **Não verificadas (`unverified`): 0.**
- **Cortadas por orçamento de verificação (`notVerifiedByBudget`): 45 claims.** As que o Elenxo julgou
  pertinentes viraram objeção: os 11 `E_OBJECAO_CORTE_*` e o `E_OBJECAO_PROBES_FACTORY_CORTADOS`, entre eles
  os probes da Factory, o resumo ancorado incremental, o artifact tracking, o `recall_event` e a poda T4.
- **Fontes cortadas por orçamento de fetch (`budgetDropped`): 41 URLs.** As 10 que o Elenxo nomeou são nós
  `E_OBJECAO_NAO_LIDA_*`, entre elas `anthropic effective-context-engineering`, a doc do memory tool, o
  cookbook e os arXiv 2511.13998, 2607.22711, 2608.11242, 2608.16370 e 2608.06503.
- **Elenxo:** 54 objeções, das quais 42 sobreviveram e foram **todas** modeladas com `CONSTRAINS`. Destas,
  **7 bloqueiam**: limiar efetivo, MEMORY.md, transcrito não durável/CtrlB, recall não é continuação,
  breadcrumb na main, probes da Factory e `recall_event`. Nenhuma objeção foi recusada pelo motor.
- **Lacunas abertas:** orçamento por etapa do ciclo, capital, emergente em outros harnesses e as
  primárias da lente 1.

## valeu-a-pena

**8.589.734 tokens ÷ 76 nós ≈ 113k por nó** (106 agentes, 22 min). Fica entre os dois pontos de referência
da skill: **~42k/nó** no modo `primaries` e **~291k/nó** na varredura `decision` de 2026-09. É 2,6x melhor
que a varredura anterior. O motivo é que o Elenxo transformou as 42 objeções sobreviventes e os cortes em
nós, sem deixar nada fora do teto. Ainda é 2,7x mais caro que o modo primárias.

**Leitura:** valeu como varredura de descoberta, porque o campo tinha lacunas sem nome. A próxima rodada
**já tem nome**: as 10 fontes não lidas, os probes da Factory, o capital e os changelogs de outros
harnesses. Ela deve rodar em `mode: 'primaries'`, com custo esperado perto de 42k/nó.
