---
branch: feat/tm-assignee-verbs-1007
pr: pendente
date: 2026-12-08
reviewed_diff_sha256: pendente
reviewed_head: fe89e88c3
findings_total: 24
findings_real: 24
findings_blocking: 2
tokens: 719930
duration_min: 23
findings_fixed: 14
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "refutador isolado (agente novo, sem a conclusão do autor), 6 passadas: diff inteiro em 9edc834f2, diff inteiro em 0afba1256, deltas até 4af5f7fbd, d8c364863, 0ad1e52c0 e fe89e88c3"
nota: "tokens e duração somam as 6 passadas do refutador; os 4 revisores do pre-pr (metaspec, código, docs, testes) não entram na conta"
---

# Passada adversarial: `feat/tm-assignee-verbs-1007`

## O que muda

SAC-1007. Verbos agnósticos de pessoa no `tm.sh`, nos executáveis `linear.py`, `clickup.py` e `kg.py`:

- `assignee.set` e `assignee.list`;
- `watcher.add`;
- o medidor `assignee.unassigned`, com saída TSV e rc 0 (nenhum), 3 (achado), 1 (erro) e 2 (uso);
- `item.create --assignee --requester`;
- a guarda `TM_ASSIGNEE_GUARD` (warn, refuse ou off).

O vocabulário fica no `interface.md` §Pessoas, e os seis `capabilities.tsv` declaram o que cada provedor tem:

- linear e kg: `implemented`;
- clickup: `unverified`;
- jira, asana e zoho: `not_implemented`.

A bancada nova é `task-manager-people-bench.py`, ligada no `lint-selftest.sh`.

## Achados

**1ª passada (9edc834f2), 7 reais, 2 bloqueantes:**

1. **BLOQUEIA, curado.** O kg ignorava `TM_ASSIGNEE_GUARD=refuse` vindo da configuração do repo. O `env-check --get` só entrega chaves da lista não secreta. A chave entrou no `SAFE_KEYS_RE`, e o caso `k_guard_file` cobre isso, com mutante.
2. **BLOQUEIA, curado.** O medidor do ClickUp que parava no teto de páginas sem achado saía rc 0. Agora sai rc 1 (`c_unassigned_incomplete`, com mutante).
3. **Curado.** A bancada não exercia a guarda lida de arquivo nem a `--assignee` inexistente. Ganhou os casos `l_guard_file`, `c_guard_file`, `l_create_bad_person` e `c_create_bad_person`, com mutantes.
4. **Curado.** As saídas tinham formas diferentes por provedor. Agora há uma forma comum (`issue`, `title`, `assignee`, `watchers`, `requester`), e o JSON do medidor usa `issues` nos três.
5. **Curado.** O erro do create não dizia que o solicitante ficou sem seguir; agora diz.
6. **Curado.** O cabeçalho do `tm.sh` não declarava o TSV nem o rc 3; agora declara.
7. **Declarado.** `hierarchy.subtask_create` fica fora da guarda.

**2ª passada (0afba1256), 7 reais, 0 bloqueantes:**

1. **Curado em 4af5f7fbd.** O kg gravava o texto `me`, e o card saía do medidor. Agora `me` sai rc 2 (`k_me`, com mutante).
2. **Curado em 4af5f7fbd.** Com a configuração ilegível, a guarda do kg falhava aberta. Agora sai rc 2 sem gravar (`k_guard_unreadable`, com mutante).
3. **Limite.** A releitura do `assignee.set` do ClickUp não tem caso de PUT ignorado.
4. **Limite.** Três curas do delta ficaram sem mutante próprio:
   - a forma comum no ClickUp;
   - as mensagens do create;
   - o `people_of` do kg, que o `k_set` cobre pelo e-mail.
5. **Declarado.** O medidor do ClickUp não exclui status do grupo *done* que não seja *closed*. Não foi medido (`clickup.md`).
6. **Declarado.** O rc 1 do Linear por paginação cortada é defesa contra resposta malformada (`interface.md`).
7. **Declarado.** O solicitante do Linear e do ClickUp mora na descrição: `item.update --description` apaga a linha (`interface.md`).

**3ª passada (delta 0afba1256..4af5f7fbd), 3 reais, 0 bloqueantes:**

1. **Limite.** Com a configuração ilegível, o kg recusa até o `item.create --assignee X`. Falha fechada, mais larga que o necessário.
2. **Limite.** Como root, `k_guard_unreadable` não se monta e o mutante dele acusa «não morde». A bancada fica vermelha com a causa errada. O CI roda sem root.
3. **Limite.** No Linear e no ClickUp, a configuração ilegível sai como traceback com rc 1, e não como rc 2 nomeado. Também falha fechada.

**4ª passada (delta 4af5f7fbd..d8c364863, a divisão dos docs pela REGRA 5), 7 reais, 0 bloqueantes.** O gate do
pre-pr reprovou três docs acima do teto da REGRA 5 (interface 515/500, clickup.md 929/900, linear.md 931/900). O
contrato foi para `people.md`, e as medições e o detalhe para os `*-executavel.md`. Curados em 0ad1e52c0:

- os ponteiros nos docs;
- o rc 1 do `assignee.set` do ClickUp e o teto de seguidores do Linear, que tinham sumido;
- o `--query`;
- a caixa ignorada na resolução do nome;
- a renderização das superfícies;
- as âncoras.

Ficam como limite os comentários de código que ainda citam `interface.md §Pessoas` (`tm.sh:30`, `clickup.py:919`) e a folga de 1 linha do `clickup.md`.

**5ª passada (delta d8c364863..0ad1e52c0)**: sem achados.

**6ª passada (delta 0ad1e52c0..fe89e88c3)**: sem achados. O gate do pre-pr acusou a REGRA 109 (o `CLAUDE.md`
estava 432 B acima do teto); a nota de pessoas saiu, e o contrato segue no `people.md` e na KB. As projeções do
inventário do harness (REGRA 80) e do mapa do ciclo (REGRA 126) foram regeneradas.

**Revisores do pre-pr (fan-out, só leitura), integrados em 0afba1256:**

- o `assignee.set` do kg agora devolve a forma comum;
- o medidor do Linear com paginação cortada sai rc 1;
- o teto de 100 seguidores na releitura do Linear ficou declarado;
- docs sincronizados: KB da abstração, `linear-executavel.md`, uso do `tm.sh` e `CLAUDE.md`;
- cobertura nova: `c_list`, `c_guard_modes`, `k_guard_modes` e o solicitante como seguidor nos três adapters.

## Mutantes

`task-manager-people-bench.py`: 39/39 casos verdes, 42/42 mutantes mordem, cópia limpa verde, com os falsos de Linear e ClickUp em loopback e o kg num armazém temporário.

As bancadas existentes seguem verdes sobre a branch:

| bancada | casos | mutantes |
|---|---|---|
| clickup | 27/27 | 22/22 |
| linear-archive | 27/27 | 27/27 |
| kg | 14/14 | 32/32 |
| velocity | 127/127 | 191/191 |

As REGRAS 103 e 104 saíram com rc 0.

## Limites declarados

- **ClickUp sem medição viva:** não há chave no core, então segue `unverified`. O hub relatou recusa de seguidor, e o código relê e sai rc 1, ou `watcher_applied: false` no create.
- **Linear:**
  - a releitura de seguidores lê só os 100 primeiros;
  - a configuração ilegível sai como traceback rc 1, e não como rc 2 nomeado.
- **kg:**
  - a configuração ilegível barra todo `item.create`, até com `--assignee`;
  - o caso `k_guard_unreadable` não se monta como root.
- **Subtarefas:** ficam fora da guarda nesta fatia, e a subtarefa sem dono aparece no medidor.
- **Lacunas de bancada:** a releitura do `assignee.set` do ClickUp com PUT ignorado não tem caso, e a forma comum e as mensagens do create não têm mutante próprio.
- **Ponteiros em código:** os comentários em `tm.sh:30` e `clickup.py:919` citam `interface.md §Pessoas`, que
  hoje é o resumo com o link para `people.md` (um salto a mais).
- **Folga da REGRA 5:** o `clickup.md` tem 899/900 linhas e o `linear.md` 897/900. A próxima adição fragmenta de novo.
- **Adoção:** chegar ao hub (`/meta:adopt --update`) só depois do merge.
