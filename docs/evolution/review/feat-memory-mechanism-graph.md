---
branch: feat/memory-mechanism-graph
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: 6e59bca75c8a6cce28a709a4bda5aacb720f2631c285820a58c09e9537e35809
reviewed_code_sha256: 5db37bc1cee074571fa76890e4f65f4686f61426016c4138cd1326985c0be4b3
findings_total: 14
findings_real: 13
findings_blocking: 1
tokens: 263229
duration_min: 17
findings_fixed: 13
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "subagente general-purpose (opus), refutador independente, só leitura, com as 4 lentes do pre-pr num agente só (teto de 1 subagente em voo)"
nota: "Refutador pediu mudanças (1 bloqueante, 6 reais, 4 nits). Curei 10. O bloqueante: o núcleo, o projetor e o checador viajavam às portas sem o grafo, e a REGRA 123 daria HARD de projeção órfã na publicação. Agora saem de todo destino. Um item não é defeito, é convenção declarada: o mecanismo parcial de um princípio pode ser confirmed, porque a lacuna mora numa question; a cura de recorrência, não."
---

# Passada adversarial: `feat/memory-mechanism-graph`

## O que muda

- **Grafo fonte única** `docs/onion/graph/memory-mechanisms-2026-11.kg.yaml` (SAC-597, fase 2, subtarefa SAC-598). Vem do
  piloto da kg-ssot e foi ampliado com a auditoria das memórias e com a revisão da curadoria do núcleo. Tem 15 `rule` de
  impact 5, os mecanismos (`artifact CONSTRAINS rule`) ou a `question` aberta, 21 recorrências com 70 eventos, as curas
  (só a que fecha a classe é confirmed) e 4 métricas com `reverify_every`.
- **Checador** `.claude/validation/memory-mechanism-check.sh`. Acusa princípio sem mecanismo, métrica sem medida recente
  e recorrência com 3 ou mais ocorrências sem cura que pegou. O pulso da batuta o chama numa linha. No `--quiet` do
  `/loop`, a linha só sai quando o resumo muda.
- **Núcleo** `.claude/rules/core-principles.md`, sem `paths:`, que carrega sempre. Ele é projeção do grafo pelo
  `core-principles-project.sh`, e a **REGRA 123 (Núcleo de princípios é projeção do grafo, teto 15)** o confere no lint.
- A **REGRA 53 (Regra path-scoped declara `paths:` que casa algo real)** isenta só esse caminho.

## Achados do refutador e o que foi feito

| # | Sev. | Achado | Destino |
|---|---|---|---|
| 1 | bloqueante | A exclusão valia só para adoção. O núcleo, o projetor e o checador iam às portas sem o grafo, e a REGRA 123 daria HARD de projeção órfã, que barra o `publish-door` (etapa 5c). | **Curado.** `_CORE_GRAPH_PROJECTION_EXCLUDES` vale em todo destino. Medido: `--kind door` e `--kind adoption` listam as 3 exclusões. |
| 2 | real | O índice de leitura do KG estava defasado (REGRA 84, Índice de leitura do KG em sincronia com os traces). | **Curado.** Foi regenerado pelo `kg-trace.sh --emit-index` e ganhou 20 linhas. |
| 3 | real | A raiz vinha do diretório atual. Rodado de outro lugar, o cabeçalho saía com caminho absoluto e a REGRA 123 dava HARD falso. | **Curado.** A raiz agora vem do local do script. A bancada ganhou o caso «de outro diretório atual». |
| 4 | real | No `--quiet` do `/loop`, a linha do pulso não saía, e o comentário dizia o contrário. | **Curado.** Entrou o `--if-changed` no checador: no `--quiet`, a linha sai quando o resumo muda. Há caso de bancada para a 1ª vez, a repetida e a mudança. |
| 5 | real | A isenção da REGRA 53 comparava só o nome do arquivo. | **Curado.** A comparação agora é pelo caminho inteiro. A cópia em subpasta é acusada (caso de bancada). |
| 6 | real | Os 5 eventos da espera de fundo citavam a auditoria, que não os contém. | **Curado.** A proveniência agora é o relato ao piloto da kg-ssot, e declara que a auditoria conta 1 lembrete. |
| 7 | real | A linha 6 do núcleo (o piso) omitia o que o MOAT reserva ao maestro: PR de guarda e deploy. | **Curado.** O piso passou a incluir «PR de guarda, deploy». |
| 8 | nit | Hex de sessão no comentário do lint. | **Curado.** O comentário cita o hook `instructions-loaded-log.sh`. |
| 9 | nit | «SDAAL» e «R15.2» apareciam sem glosa no texto sempre carregado. | **Curado.** A linha 11 sem «SDAAL». Os códigos I3 e R15.2 viraram termo (`x_term`) dos nós que os definem, como pede o lint de nomes da kg-ssot; o texto da linha 13 ficou sem o código. |
| 10 | nit | Ramos sem bancada. | **Curado em parte.** Entraram casos para a projeção órfã, o diretório atual, o `x_core_order` repetido, o label com quebra de linha e o `--if-changed`. **Teto declarado:** o ramo «a guarda NÃO RODOU» e uma batida real do pulso ficam sem caso. O pulso custa ~15 s de censo e o `gh`. |
| 11 | nit | Semântica do checador. | **Curado:** evento refutado ou superado não conta. **Declarado, não é defeito:** o evento no mesmo dia da cura conta como curado, e o mecanismo parcial de um princípio pode ser confirmed, porque a lacuna fica na question. Os dois estão no cabeçalho do checador. |

## Depois da passada

- A kg-ssot fechou o ajuste do piloto. O `verified_at` da métrica sobe a cada medida, e o `kg_validate --due` nativo a
  cobra: medido com `--due 2026-12-30`, saem as 4 métricas. O checador ganhou `metric-verified-at-mismatch`, que confere
  o `verified_at` contra a evidence mais nova, com um caso de bancada e um mutante. O delta passou por um 2º refutador isolado
  (só ele, ~95 mil tokens): APPROVED, com 1 real e 2 nits, os 3 curados. O real: uma evidence refutada ainda contava
  como a medida vigente. O 1º nit: o ramo «verified_at ausente» não tinha caso. O 2º nit: esta frase.

- A curadoria APROVOU o núcleo e propôs 4 polimentos de uma linha (L1, L5, L12, L15), aplicados no grafo e projetados.
  A revisão desse delta é a dela: o texto é o que ela escreveu. Não rodei refutador novo, porque a mudança é só de texto
  e não toca código. Conferi o radar, o contrato, o lint de nomes e o `--check` do projetor (todos rc 0), e o pré-voo
  passou 191 casos.

- O CI da bancada inteira pegou duas falhas, e as duas são deste PR:
  - **role-cut (b3, m-hub, p):** por decisão do maestro, o hub e a porta source recebem a superfície inteira do core,
    menos a identidade. A exclusão do núcleo, do projetor e do checador agora vale só para adopted, standalone e plugins.
    Nos derivados sem o grafo, a REGRA 123 (Núcleo de princípios é projeção do grafo, teto 15) e a família da bancada
    se declaram sem objeto (a família pula com aviso visível). Os 3 arquivos saíram da lista de aposentados do
    `--update`, porque ninguém os teve.
  - **shard-plan (m):** o aviso do plano de fatias mostrava só 12 nomes. Com a família nova, a 13ª sumia do aviso,
    contra o «nunca em silêncio» do próprio plano. A mesma cura entrou na main pelo #1801, e no rebase fiquei com a versão dela.
  - Rodei de novo `role_cut, shard_plan, memory_mechanism, hub_role_guard, core_only_role, ops_citation_travel, door,
    door_mini`: 155 casos verdes. São curas pegas pela própria bancada, sem refutador novo.

- **Decisão do maestro (2026-11-30, ~03:05Z):** o núcleo fica só no core, fora de todo destino, hub e porta source
  inclusive. Ela reverte a cura anterior do role-cut, que levava o núcleo ao hub e à porta. A decisão está selada no
  grafo (D_CORE_PRINCIPLES_CORE_ONLY_1130). A bancada do recorte por papel declara a exceção pelo nome, lida do array
  `_CORE_GRAPH_PROJECTION_EXCLUDES` do manifesto, e o hub segue levando todo o resto. O caso novo (b3-core-only) prova o
  corte no hub e na porta, com mutante. A versão portátil, sem biografia, ficou no card SAC-622.
- O pré-voo e o CI pegaram dois defeitos nos casos novos da bancada, os dois curados. Um era um `produtor | grep -q` sob
  pipefail, trocado por here-string. O outro era uma âncora `sed -n '/^X/'` apontando para fora de `.claude/validation`,
  trocada por `awk`. São curas pegas pela própria bancada, sem refutador novo.

## Verificação

- O radar (`kg-radar --integrity --schema`) e o `kg-contract-check` dão rc 0 no grafo.
- O `core-principles-project.sh --check` dá rc 0, inclusive rodado de `/tmp`.
- A bancada da família `memory_mechanism` passa verde.
- A carga foi medida por comando: o Claude Code carrega o `core-principles.md` com `load_reason: session_start`, e numa
  sessão `claude -p` o modelo respondeu com o título da linha 4 sem ler arquivo.
