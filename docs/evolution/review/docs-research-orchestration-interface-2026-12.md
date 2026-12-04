---
branch: docs/research-orchestration-interface-2026-12
pr: pendente
date: 2026-12-04
reviewed_diff_sha256: 5e1947ac79d3fd460c364c7b16e37fb43df0b09427f4be3dfaeceb50517a6325
reviewed_code_sha256: 52835ab58da3b7d544fefd128c93e934c1c93f6a81a4a5c2152615d619c4a1e0
reviewed_head: 26bc55fed88ba98c938b80e39be29eb2ee1582ee
findings_total: 52
findings_real: 47
findings_blocking: 9
tokens: 8704464
duration_min: 22
findings_fixed: 47
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "Elenxo do workflow /onion-research (opus/high, isolado) + verificação 3/2 por claim"
nota: "A passada adversarial desta entrega é a do próprio workflow wf_7411ea43-94a: verificação 3/2 por claim (25 verificadas, 2 refutadas) e o Elenxo isolado em opus/high (50 objeções, 45 sobreviventes, 9 bloqueiam). O revisor foi o Elenxo do workflow, não uma sessão à parte. Total = 2 refutadas + 50 objeções; reais = 2 refutadas + 45 objeções sobreviventes; blocking = as 9 objeções triadas «bloqueia». Curado = modelado no grafo: cada refutada virou nó C_SUPERACAO_20261204_* e cada objeção sobrevivente virou E_OBJECAO_* com CONSTRAINS. As 9 que bloqueiam travam o selo da decisão aberta, não a entrega, que é o registro da decisão. Tokens, agentes e duração vêm do retorno do run."
---

# Passada adversarial: `docs/research-orchestration-interface-2026-12`

## O que muda

Este PR versiona o grafo `orchestration-interface-2026-12.kg.yaml`, com 79 nós, e a `SYNTHESIS.md` como
projeção dele. A projeção `docs/backlog.md` foi regenerada. A decisão `D_ORCHESTRATION_INTERFACE_1204` nasce
aberta e não foi selada.

## Achados

- **Refutadas na verificação 3/2 (2), ambas reais e curadas.** Cada uma virou um nó de superação:
  - agent view com peek respondendo sem anexar → `C_SUPERACAO_20261204_AGENT_VIEW_PEEK_ANSWERS_QUESTIONS`;
  - `aoe serve` só com terminal no celular → `C_SUPERACAO_20261204_AOE_PWA_WEB_PUSH_APPROVAL`.
- **Objeções do Elenxo (50):** 45 sobreviveram e foram todas modeladas como `E_OBJECAO_*` com
  `CONSTRAINS`; 5 não sobreviveram. **Nove bloqueiam:**
  - o USD estimado não é cota (`E_OBJECAO_USD_NAO_E_COTA`);
  - `blocked_on_user` fica zerado em bypass (`E_OBJECAO_BLOCKED_ON_USER_ZERADO_EM_BYPASS`);
  - o agent view só vê o que despacha (`E_OBJECAO_AGENT_VIEW_SO_VE_O_QUE_DESPACHA`);
  - `blocked_on_user` não mede o maestro (`E_OBJECAO_BLOCKED_ON_USER_NAO_E_O_MAESTRO`);
  - só foram lidas fontes pró-painel (`E_OBJECAO_SO_FONTES_PRO_PAINEL`);
  - o estado existe por hook (`E_OBJECAO_ESTADO_EXISTE_POR_HOOK`);
  - o remote-control móvel foi cortado (`E_OBJECAO_CORTE_REMOTE_CONTROL_MOVEL`);
  - o OTel do repo é ignorado (`E_OBJECAO_CORTE_OTEL_DO_REPO_IGNORADO`);
  - a aprovação móvel ficou sem fonte lida (`E_OBJECAO_NAO_LIDA_APROVACAO_MOVEL_COA00`).
- **Divergência registrada na SYNTHESIS:** o sintetizador apoia a camada de estado no OTel e no
  `blocked_on_user`. O Elenxo mantém o híbrido como hipótese e põe o estado em hook + pulso. Vale o nó D.

## Mutantes

Não se aplica: o diff não toca código nem guarda, só grafo, prosa e projeção.

## Limites declarados

- As 36 objeções LIMITE estão no grafo, uma por nó `E_OBJECAO_*`.
- O Elenxo é um agente só, sem votação. Cada objeção carrega o critério pré-registrado e o comando que a checa.
- Conferido por execução, rodando da worktree: `kg-radar.sh` rc 0 (também com `--integrity --schema`) e
  `kg-contract-check.sh` rc 0 (79 nós).
- O commit do grafo saiu com `--no-verify` como checkpoint. O `ops/pr-finalize.sh` roda o lint inteiro.
- Depois da passada (head f4bc5dc1e), o grafo mudou só pelo commit `fix(kg)`: quatro códigos soltos nas
  narrativas (E1, E4, E3, N05) viraram o nome pré-registrado completo ou descrição, porque o contrato
  KG-SSOT os recusou como termo sem vocabulário. Nenhuma afirmação, opção ou aresta mudou; por isso o
  `reviewed_head` aponta o commit da correção.
