---
branch: chore/register-onion-vps-vikunja
pr: 1897
date: 2026-12-14
reviewed_diff_sha256: 3300a98c72d0790f69f3da3e92f6b90c63936441a1a11b72a791ce5d21a2543d
reviewed_code_sha256: e553b07f0fc211157edf4e97942971255e051faf364fb70b6015038b91588f4d
reviewed_head: 279fce730645198f18a3eb0388a948cd106d274a
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 0
duration_min: 8
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: refuter-isolated-1897
nota: "refutador isolado (cópia em mktemp, só leitura) sobre o head 279fce730, 8 min, APROVOU; antes dele houve a passada própria da sessão executora, cujos achados ficam em «Achados». tokens 0 = não medido."
---

# Passada adversarial: `chore/register-onion-vps-vikunja`

## O que muda

Registro do repo de serviço `onion-vps-vikunja` (dona onion-vps-ops) no `members.yaml` e no mapa de nomes; os nós
`D_TRACKER_WINDOW_VIKUNJA_THEN_SCENE_1214` e `C_VIKUNJA_DEPLOY_BLOCKED_ON_CPU_DISK` no grafo
`tm-kg-provider-2026-12`; a seção «Janela dos cards (fonte no grafo)» na KB `task-manager-abstraction`. Nada se
instala. Card SAC-1257 (subtarefa do SAC-881).

## Achados

### Passada própria da sessão executora (antes do refutador)

1. **REAL, curado (e8b9b4f1b).** A KB e o nó de decisão afirmavam que o Vikunja «dá o celular» como fato. A
   comparação da curadoria (`tracker-window-comparison-2026-12`, critério b) diz «varia; não ancorado» para todos os
   quadros self-host. Virou «aposta que a sombra prova». O README do repo novo foi corrigido no mesmo movimento.
2. **REAL, limite declarado.** O `members.yaml` declara `integration_branch: main`, mas a main do repo novo não
   existe: a guarda PreToolUse do core barrou o `git push -u origin main` em repo alheio, e o primeiro commit foi
   para `docs/initial-readme`, que virou a branch padrão. A entrada carrega o comentário. Quem cria a main é a
   dona (vps-ops) ou o maestro.
3. **REAL, curado (174b23a33), achado pelo lint do commit.** A KB nomeava a sessão dona pelo id de membro, e a
   REGRA 106 (Superfície que viaja passa pela varredura de vazamento da publicação) o barra, porque a KB vai para as
   portas públicas. A KB agora diz «sessão de operação da VPS»; o members.yaml e o grafo, que não viajam, seguem com o id.
4. **Descartado.** As arestas para os nós da curadoria (`D_ONION_TRACKER_SOURCE_WINDOW_SPLIT_1205`,
   `Q_TRACKER_WINDOW_COMPARISON_2026_12`) não entraram como `external_edges`: o gate do contrato confere a ponta
   só contra os `.kg.yaml` rastreados neste repo (`integrity.dangling-external`). A ligação é por texto, conferido
   por `peer-ref-check.sh onion-curation` (rc 0 nos dois, origin/main 9ed3d5265 do par). Segue o molde do
   `sinais-de-campo-2026-09`.

## Mutantes

Nenhum: a fatia é só registro e documentação, sem código nem guarda nova. As guardas que julgam o diff
(`members-validate.sh`, `kg-radar.sh --integrity --schema`, `kg-contract-check.sh`, `private-name-check.sh`)
saíram rc 0 e já têm catraca própria.

## Limites declarados

- **Refutador isolado (head 279fce730), 4 achados reais, nenhum bloqueia; sem mudança de código nem de texto,
  para não reabrir a passada:**
  1. «O mais leve» contra o Kanboard é diferença desprezível no grafo da curadoria; o desempate real é a aposta no
     celular e a API.
  2. `integration_branch: main` no `members.yaml` aponta uma `main` que ainda não existe no repo novo (já declarado;
     a vps-ops cria).
  3. O bloqueio de CPU e disco é testemunho da vps-ops, não medido nesta sessão.
  4. O README do repo novo diz que a vps-ops é a única escritora, mas os 3 commits iniciais foram da sessão executora
     do core, na criação do repo.

- A passada não foi isolada (`elenxo: false`): o executor revisou o próprio diff.
- A medição de CPU e disco que bloqueia o deploy é da vps-ops, relayada pelo team-lead e não refeita aqui.
- A main do `onion-vps-vikunja` não existe (achado 2).
