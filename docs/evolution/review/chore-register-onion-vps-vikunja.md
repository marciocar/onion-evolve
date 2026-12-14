---
branch: chore/register-onion-vps-vikunja
pr: pendente
date: 2026-12-14
reviewed_diff_sha256: 527998f60e49164712c9174e6675183f91c38afe7bebe88ebdf1b948514ef61b
reviewed_code_sha256: 32a58eb43ffa4f31baa1759da877b3676b3af6c9d3697bd92853ad2f6229adfa
reviewed_head: e8b9b4f1b19526f24ce9958b0dea62ad0f3e9dcb
findings_total: 3
findings_real: 2
findings_blocking: 0
tokens: 0
duration_min: 10
findings_fixed: 1
verdict: FIXED
elenxo: false
reviewer: self
nota: "passada feita pela própria sessão executora, sem refutador isolado: o brief do team-lead proibiu abrir subagentes nesta tarefa. tokens 0 = não medido."
---

# Passada adversarial: `chore/register-onion-vps-vikunja`

## O que muda

Registro do repo de serviço `onion-vps-vikunja` (dona onion-vps-ops) no `members.yaml` e no mapa de nomes; os nós
`D_TRACKER_WINDOW_VIKUNJA_THEN_SCENE_1214` e `C_VIKUNJA_DEPLOY_BLOCKED_ON_CPU_DISK` no grafo
`tm-kg-provider-2026-12`; a seção «Janela dos cards (fonte no grafo)» na KB `task-manager-abstraction`. Nada se
instala. Card SAC-1257 (subtarefa do SAC-881).

## Achados

1. **REAL, curado (e8b9b4f1b).** A KB e o nó de decisão afirmavam que o Vikunja «dá o celular» como fato. A
   comparação da curadoria (`tracker-window-comparison-2026-12`, critério b) diz «varia; não ancorado» para todos os
   quadros self-host. Virou «aposta que a sombra prova». O README do repo novo foi corrigido no mesmo movimento.
2. **REAL, limite declarado.** O `members.yaml` declara `integration_branch: main`, mas a main do repo novo não
   existe: a guarda PreToolUse do core barrou o `git push -u origin main` em repo alheio, e o primeiro commit foi
   para `docs/initial-readme`, que virou a branch padrão. A entrada carrega o comentário. Quem cria a main é a
   dona (vps-ops) ou o maestro.
3. **Descartado.** As arestas para os nós da curadoria (`D_ONION_TRACKER_SOURCE_WINDOW_SPLIT_1205`,
   `Q_TRACKER_WINDOW_COMPARISON_2026_12`) não entraram como `external_edges`: o gate do contrato confere a ponta
   só contra os `.kg.yaml` rastreados neste repo (`integrity.dangling-external`). A ligação é por texto, conferido
   por `peer-ref-check.sh onion-curation` (rc 0 nos dois, origin/main 9ed3d5265 do par). Segue o molde do
   `sinais-de-campo-2026-09`.

## Mutantes

Nenhum: a fatia é só registro e documentação, sem código nem guarda nova. As guardas que julgam o diff
(`members-validate.sh`, `kg-radar.sh --integrity --schema`, `kg-contract-check.sh`, `private-name-check.sh`)
saíram rc 0 e já têm catraca própria.

## Limites declarados

- A passada não foi isolada (`elenxo: false`): o executor revisou o próprio diff.
- A medição de CPU e disco que bloqueia o deploy é da vps-ops, relayada pelo team-lead e não refeita aqui.
- A main do `onion-vps-vikunja` não existe (achado 2).
