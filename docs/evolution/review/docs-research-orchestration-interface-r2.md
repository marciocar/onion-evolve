---
branch: docs/research-orchestration-interface-r2
pr: pendente
date: 2026-12-04
reviewed_diff_sha256: be7766780e07010bd1f25e7e268fdb2d22bcd764d316919b7bf347d029508ce1
reviewed_code_sha256: ec6604a67a4ba38e58f3c0d6fb04ca0f865977e9fb44f1e0fca7a4753b02d0c2
reviewed_head: 52315b616abf03bd818059005ee9ff18f8ad81b0
findings_total: 28
findings_real: 20
findings_blocking: 2
tokens: 1294955
duration_min: 11
findings_fixed: 20
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "Elenxo do workflow /onion-research (isolado) + ancoragem por verificador independente por fonte"
nota: "A passada adversarial desta entrega é a do próprio workflow wf_9329bd69-323 (mode primaries, 14 agentes): ancoragem de cada claim na fonte primária por verificador independente (28 claims, 20 ancoradas, 8 rejeitadas) e o Elenxo isolado (20 objeções, 12 sobreviventes, 2 bloqueiam, 0 recusadas). Total = 8 rejeitadas + 20 objeções; reais = 8 rejeitadas + 12 objeções sobreviventes; blocking = as 2 objeções triadas «bloqueia». Curado = modelado no grafo: as 8 rejeitadas estão contabilizadas em E_LACUNAS_ORCHESTRATION_INTERFACE_R2_1204 (6 com superação viraram nó C_SUPERACAO_20261204_*) e cada objeção sobrevivente virou E_OBJECAO_R2_* com CONSTRAINS. As 2 que bloqueiam travam o selo da decisão aberta, não a entrega, que é o registro da rodada. Tokens, agentes e duração vêm do retorno do run. Depois, o selo do maestro (05/12, opção 4 com as costuras) foi conferido por refutador isolado sobre 52315b616: APROVADO, 4 achados, 2 reais, 0 bloqueantes (o label segue DECISÃO ABERTA, dívida do selador; x_destination design foi escolha da sessão)."
---

# Passada adversarial: `docs/research-orchestration-interface-r2`

## O que muda

Este PR apensa 40 nós ao grafo `orchestration-interface-2026-12.kg.yaml` (de 79 para 119), sem reescrever nem
superar nó existente, e acrescenta à `SYNTHESIS.md` a seção «Rodada 2 (primárias, 04/12)» como projeção. A
decisão `D_ORCHESTRATION_INTERFACE_1204` segue aberta.

## Achados

- **Rejeitadas na ancoragem (8), todas reais e curadas** (7 EXAGERADA, 1 NAO-ENCONTRADA), contabilizadas em
  `E_LACUNAS_ORCHESTRATION_INTERFACE_R2_1204`. Seis trouxeram formulação sustentada e viraram nó:
  `C_SUPERACAO_20261204_OTEL_SEGMENT_BY_PERMISSION_MODE_AND_SOURCE`,
  `C_SUPERACAO_20261204_BLOCKED_ON_USER_DECISION_SOURCE_SPLIT`,
  `C_SUPERACAO_20261204_REMOTE_PERMISSION_PROMPT_NO_EXPIRY`,
  `C_SUPERACAO_20261204_TRUSTED_DEVICES_OPTIONAL_IDENTITY_LAYER`,
  `C_SUPERACAO_20261204_AGENT_VIEW_QUOTA_PER_SESSION` e
  `C_SUPERACAO_20261204_GIST_NOTIFICATION_HOOK_TMUX_PANE_FOCUS`. As outras duas (agent_* sem painel e a
  heurística de ociosidade do workmux) ficam só na contabilidade, sem nó de evidência.
- **Objeções do Elenxo (20):** 12 sobreviveram, todas modeladas como `E_OBJECAO_R2_*` com `CONSTRAINS`; 8 não
  sobreviveram. **Duas bloqueiam:**
  - «esperando o humano» em bypass só aparece como prosa (`E_OBJECAO_R2_ESPERANDO_HUMANO_EM_BYPASS_E_PROSA`);
  - o push móvel fica vazio em bypass (`E_OBJECAO_R2_PUSH_MOVEL_VAZIO_EM_BYPASS`).

## Mutantes

Não se aplica: a entrega é registro de pesquisa (grafo e projeção), sem código executável. O gate determinístico
é o radar `--integrity --schema` (rc 0) e o `kg-contract-check.sh` (rc 0), rodados na worktree.

## Limites declarados

As 10 objeções sobreviventes que não bloqueiam são limites modelados no grafo: nenhum evento marca
«interrompida»; o `blocked_on_user` zerado em bypass não foi medido; a fonte da cota não foi ancorada; a
aprovação no celular não amarra a ação exata; o Remote Control não diz quantas sessões carrega e pede
supervisor; a agent view herda contrato instável; o README do workmux é do autor e tem 3 estados; e a
filosofia do autor não prova que o terminal basta. `D_ONION_CONTROL_PLANE_BUILD_1204` não está em grafo
rastreado deste repo, então não há aresta externa para ele.
