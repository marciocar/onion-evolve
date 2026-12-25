---
branch: feat/tm-assignee-verbs-1007
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 57098019244b77a997af06abdd569a367e2927deb4a1b9d2cc1ed100544c5d7d
reviewed_code_sha256: 8b17c9fe8908813e6f7df300199e06638dd7825b37785ba9ed852294391a4d7c
reviewed_head: 7be066f858a5561fb4d63e95f38ed233b3e14f26
findings_total: 34
findings_real: 34
findings_blocking: 6
tokens: 1098047
duration_min: 34
findings_fixed: 22
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "refutadores isolados: 6 passadas em 08/12 (até fe89e88c3) e, na retomada de 25/12, 3 passadas: o diff inteiro em c78f0f361 (REPROVADO, 4 bloqueantes), o delta das curas em 64dc35f4f (APROVADO) e o último delta em e61a4981e (APROVADO)"
nota: "tokens e duração somam as 9 passadas; o último delta não acrescentou à conta de tokens"
elenxo_isolado: true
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

## Retomada de 25/12/2026

O ramo estava 513 commits atrás. Foi trazido para a main, e a queda por cota no armazém local, que nasceu depois dele, passou a guardar
responsável e solicitante e a levá-los no `sync`. A passada sobre o diff inteiro achou 7, com 4 bloqueantes, todos curados com caso e mutante:

1. **(bloqueia, curado)** Card local com pessoa que não existe no provider prendia a si, à filha e ao `sync`. Agora sobe sem a pessoa, com
   aviso e o nome em `people_failed`. Falha de rede, limite ou chave segue retentável.
2. **(bloqueia, curado)** Envio retomado trocava em silêncio o responsável alterado no provider. Agora vale o de lá, e a divergência sai em `conflicts`.
3. **(bloqueia, curado)** Configuração ilegível dava traceback na criação sem pessoas. Agora é aviso.
4. **(bloqueia, curado)** No ClickUp, task criada com releitura falha não dizia que existia. Agora sai id, url e `verified: false`.
5. **(não bloqueia, curado)** Seguidor recusado no `sync` sai também em `warnings`.
6. **(não bloqueia, curado)** UUID de usuário inativo recusa no Linear.
7. **(não bloqueia, declarado)** `--assignee ""` cria sem responsável, com o aviso genérico.

O delta das curas trouxe 3, nenhum bloqueante: a sugestão de `--clear` que apagaria o responsável certo (curada), a sugestão com pessoa inativa
(curada) e a regra de que a troca feita só no local não sobe num envio retomado (declarada em `people.md`).

Limites da retomada: Linear e ClickUp reais não foram exercitados em 25/12; a adoção pelo hub e o `--requester-origin` seguem no card; o
medidor do Linear não conta card local pendente.

O pré-voo reprovou depois da passada: dois comentários do `adapters/kg.py` citavam só Linear e ClickUp, e a família `zoho_adapter` barra lista de
providers sem o Zoho. Ficaram «adapters remotos»; nenhuma linha executável mudou, e o refutador leu esse delta.
