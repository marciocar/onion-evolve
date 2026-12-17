---
branch: feat/sac-577-cycle-leftovers
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: f30e6212602e194691bb12789b83c34e0ea140e96f7afc6d210b80623abf952e
reviewed_code_sha256: 925b97693093ff2715a8309fc9fb33a0dd31a8ac68b41430e8f6c23ad919ba66
reviewed_head: 12a20aa1b
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 2
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "Passada isolada aberta pelo core sobre o head 24c40a791, só leitura, com mandato de refutar: APPROVED, sem bloqueante. 4 achados: o mutante sem GITHUB_SHA no pr_head sobrevivia (curado com o caso y15b), a docstring do lint_pr dizia que só o adotante passa --event-body (corrigida), e os limites L2 e L3."
nota: "tokens e duration_min 0 = não medido nesta sessão (a passada é do core). A passada isolada leu 24c40a791; o delta 24c40a791..12a20aa1b (docstring e caso y15b, sem lógica de produção) foi conferido pelo core por leitura."
---

# Passada adversarial: `feat/sac-577-cycle-leftovers`

## O que muda

- **SAC-592** (a trava do ciclo no CI do adotante): a REGRA 125 (PR de maquinaria traz o carimbo do ciclo com
  recibos) passa a valer em source, adopted, hub e standalone. Fora da fonte, todo achado sai SOFT, com a dica do
  `Trivial: <motivo>`. O juiz (`engineer-cycle.sh lint-pr --event-body`) lê o corpo do PR do `GITHUB_EVENT_PATH`.
  No merge-ref do Actions ele mede a cabeça do PR (`HEAD^2`), acha o carimbo de card nativo do ClickUp, e a base do
  aviso é a branch de integração da casa. No core, o HARD não muda e o `Trivial:` do corpo não tem efeito. O molde
  `ci-workflow-onion.tpl` declara a regra e a origem do corpo, sem passá-lo por expressão do Actions (injeção).
- **SAC-590** (a linha do próximo passo): `tm.sh item.create` e `kg-decide-seal.sh` imprimem
  `▶ Próximo: /engineer:start <card>` em stderr. O JSON do stdout e o rc saem como vieram.

## Achados

Achados da bancada e do gate do pre-pr, antes da passada isolada, cada um curado num commit próprio:

1. **Âncoras de mutante sem efeito** (0f57d14f6). O y15 trocou `'HEAD'` por `hd` no juiz, e as âncoras dos mutantes
   y9 («linha movida depois do pre-pr reprova») e y5b («a data de autor forjada não compra o SOFT») deixaram de casar:
   o sed não mudava nada, e a guarda-da-guarda reprovou os dois na família engineer_cycle.
2. **Registro das REGRAS defasado** (47c798d99). O `aplica-se` da REGRA 125 mudou e o `lint-rules.md` não foi
   regenerado. A família rules_registry reprovou os casos (a) e (f).
3. **Inventário do harness defasado** (98e672fe5). Os casos novos mudaram a contagem. A REGRA 80 (Números do
   harness saem de SSOT gerada, nunca de comentário) barrou, como HARD, o 1º gate do pre-pr.

## Mutantes

- task-manager-create-search-bench direto: 22/22 casos e 23/23 mutantes (medido pelo agente anterior).
- Famílias tocadas, rodadas sobre o código rebaseado em c91877f33: engineer_cycle 244/244, cycle_classify 30,
  cycle_receipt 52, cycle_map 12, task_manager_dispatcher 40, env_exposure 66, private_repo_cite 59,
  remeasure_contract 27, secret_gitignore 6, decide 57, adopter_shape 37, rules_registry 9,
  task_manager_create_search rc 0.

## Limites declarados

- **L2.** Adotante sem `.onion-version` (ou source sem `decoupled_from`) cai no papel errado, e a REGRA 125 o barra
  em HARD em vez de avisar. Quem protege é a REGRA 40 (Adotante: .onion-version DEVE estar trackeado no git).
- **L3.** Os números da bancada desta branch foram medidos sobre c91877f33. Depois do rebase em 96d3a7ecc rodaram o
  pré-voo (545) e o engineer_cycle de novo, mas não todas as famílias do lote.
- O caminho do fork (PR vindo de fork, com evento e permissões de outro dono) não foi medido.
- Editar só o corpo do PR não dispara o workflow: o aviso some na próxima rodada do lint (declarado no molde).
- Fora do Actions não há arquivo de evento, e a regra cala fora da fonte.
