<!-- adapter-auxiliar: linear -->
# 🟣 Linear — o executável `tm.sh` + `linear.py` (medição ao vivo de 2026-10-11)

> **Irmão de [`linear.md`](linear.md) por *progressive disclosure* ([`sdaal.md` §14.5](../../../../docs/sdaal/sdaal.md)).**
> O adapter guarda o contrato e os métodos; este arquivo guarda o que o **executável** faz e a **medição ao vivo** de
> cada verbo da fatia 1. O corte seguiu a fronteira de responsabilidade (contrato × evidência), no molde de
> [`clickup-executavel.md`](clickup-executavel.md): a REGRA 5 acusou o adapter em 911 linhas contra 900 (SAC-887, 2026-12-07).

Desde a SAC-65 (fatia 1) o adapter do Linear **executa**: `bash .claude/utils/task-manager/tm.sh <capability> [args]`
resolve o provider por `env-check.sh --provider` e entrega o verbo a [`linear.py`](./linear.py) (stdlib, urllib,
GraphQL). JSON em stdout, erro em stderr, rc 1 em erro do provedor, rc 2 em uso/configuração.
`tm.sh --capabilities` lista os verbos; a REGRA 104 cobra que essa lista e a declaração
([`linear.capabilities.tsv`](./linear.capabilities.tsv)) batam. O executável difere desta prosa em dois pontos,
declarados: `project.list` devolve **teams e projects** (a prosa de [`linear.md`](linear.md) lista só teams), e `--project` do
`item.create` é o **Project** do Linear (por nome ou id), não o team. Todo `item.create` passa antes pelo portão «buscar
antes de abrir card» do `tm.sh` (SAC-1233), que exige `--related` ou `--no-match`: [README](../README.md) §Buscar antes de abrir card.

Cada linha abaixo é uma medição contra o workspace real, com a escrita **relida** (exit 0 não é a prova).
Issue de teste: **SAC-109** (subtask SAC-110), no projeto "Onion — core: próximas levas", deixada em Canceled.
Nada foi deletado nem arquivado.

- MEDIDO AO VIVO 2026-10-11 item.read: `issue(id:)` aceita o identificador `SAC-65`; id inexistente devolve HTTP 200 com `errors` ("Entity not found: Issue") e o executável sai rc 1.
- MEDIDO AO VIVO 2026-10-11 item.create: `issueCreate` com `projectId` resolvido pelo nome do projeto e `teamId` pelo team do projeto criou SAC-109; relida, o projeto bate.
- MEDIDO AO VIVO 2026-10-11 item.update: `issueUpdate` com `description` — relida, o texto novo está lá, **mas normalizado**: o Linear reescreve a descrição pelo ProseMirror e auto-linka token com cara de domínio fora de crase (`tm.sh` nu voltou como `[tm.sh](<http://tm.sh>)`; entre crases, no create, voltou intacto). Quem compara o texto relido com o enviado tem de contar com isso.
- MEDIDO AO VIVO 2026-10-11 comment.add: `commentCreate` com `body` markdown e acento — o `comment.list` devolve o body idêntico ao enviado.
- MEDIDO AO VIVO 2026-10-16 comment.add --body-file: o corpo vem do arquivo (SAC-154, relido idêntico, com acento). Antes da cura o 2º posicional era o corpo, e `--body-file <arq>` publicava o texto literal "--body-file" com rc 0 (4 issues reais); hoje flag desconhecida, posicional extra e corpo vazio saem rc 2 antes da rede.
- MEDIDO AO VIVO 2026-10-11 comment.list: `issue.comments` contou 1 e depois 2 comentários, na ordem das escritas.
- MEDIDO AO VIVO 2026-10-11 priority.set: `issueUpdate` com `priority: 2` — relida, `priority 2 / priorityLabel High` (escala 0-4).
- MEDIDO AO VIVO 2026-10-11 status.transition: `issueUpdate` com `stateId` resolvido por NOME no team (Backlog → Todo → Canceled) e por stateId direto; estado inexistente sai rc 1 listando os 7 estados do team. A transição Backlog → Todo → Canceled foi livre (sem workflow que barre).
- MEDIDO AO VIVO 2026-10-11 hierarchy.subtask_create: `issueCreate` com `parentId` criou SAC-110; relida, `parent` = SAC-109 e o projeto herdado do pai.
- MEDIDO AO VIVO 2026-10-11 hierarchy.subtask_list: `issue.children` devolveu exatamente SAC-110.
  Desde o SAC-1592 (2026-12-25) a consulta traz também `estimate` e lê todas as páginas (50 por página, teto de 40,
  2.000 subtarefas); acima do teto sai `"truncated": true` com aviso. Essa forma foi exercida só contra resposta falsa.
- MEDIDO AO VIVO 2026-10-11 search.query: `issues(filter:{title:{containsIgnoreCase}})` achou SAC-109 e SAC-110 pelo prefixo do título, e SAC-65 por uma palavra do título.
- MEDIDO AO VIVO 2026-10-11 project.list: `teams` + `projects` devolveram 1 team (SAC) e 6 projetos.
- MEDIDO AO VIVO 2026-10-11 project.read: por id de projeto devolve o Project com seus teams; pela key `SAC` devolve o team.
- Recusa por cota (recebida em 2026-11-21 e 2026-12-14): `errors[].message` = «usage limit exceeded» em `issueCreate`. O executável sai rc 1 com `{"ok": false, "reason": "quota"}` no stdout, e o `tm.sh` grava local: [README](../README.md) §Teto do provider.
- `--id <uuid>` em `item.create` e `comment.add` manda o id escolhido por quem chama (`IssueCreateInput.id`, `CommentCreateInput.id`, schema público lido em 2026-12-16); **não exercitado ao vivo**, só na bancada.
- Erro HTTP: chave inválida devolve **HTTP 401** e o executável sai rc 1 com a mensagem do Linear (a chave nunca é impressa).
- **Não exercitado:** `item.delete` — segue `unverified` e fora do executável. Arquivar é o `item.archive` (seção «Arquivar» de [`linear.md`](linear.md)).

## Pessoas (SAC-1007, 2026-12-08) <a id="pessoas"></a>

Contrato em [`people.md`](../people.md#pessoas). Fontes primárias:
introspecção do schema vivo em 2026-12-08 (`IssueCreateInput`/`IssueUpdateInput` com `assigneeId` e `subscriberIds`;
mutações `issueSubscribe(id, userId, userEmail)` e `issueUnsubscribe`; `users(filter: UserFilter)` com `email`;
`IssueFilter.assignee` do tipo `NullableUserFilter`, com `null`).

setAssignee(taskId, person) → `tm.sh assignee.set <ID> <pessoa>|--clear`: `issueUpdate(assigneeId)` (`null` no `--clear`), relido. \
getAssignees(taskId?) → `tm.sh assignee.list [<ID>] [--query T]`: responsável, `subscribers` e `Solicitante:`; sem ID, os `users` ativos. \
addWatcher(taskId, person) → `tm.sh watcher.add <ID> <pessoa>`: `issueSubscribe`, idempotente, relido (teto: 100 `subscribers`). \
listUnassigned(filter) → `tm.sh assignee.unassigned`: `issues(filter:{assignee:{null:true}})` abertas; TSV, rc 0/3/1/2.

- Pessoa: `me` → `viewer`; com `@` → `users(filter:{email:{eqIgnoreCase}})`; UUID → `user(id:)`; senão o nome ou o
  `displayName` exato (sem diferenciar caixa), só se único. Ambíguo, inativo ou não achado: rc 1 com as opções, nada
  escrito, e o motivo no JSON (`reason: "person"`). UUID ausente: reconhecido pelo erro «Entity not found: User» ou por
  `user` nulo; a forma real desse erro **não foi medida ao vivo**, só na bancada.
- `assignee.set`: relido com as pausas do `REREAD_PAUSES`; o responsável que não voltou é rc 1.
- `watcher.add`: a releitura traz os 100 primeiros `subscribers`; num card com mais, pode não ver a pessoa e sair rc 1.
- `assignee.unassigned [--team K] [--project P] [--state-type a,b] [--limit N] [--format tsv|json]`: fora de
  `completed`/`canceled`, paginado; paginação cortada antes do fim sem achado sai rc 1, nunca 0.
- `item.create --assignee --requester`: o `assigneeId` vai no `issueCreate`; o solicitante vira a linha `Solicitante:`
  no topo da descrição e é inscrito por `issueSubscribe` depois do create. Sem `--assignee`, decide a guarda
  `TM_ASSIGNEE_GUARD` (warn, refuse, off).

### Medições (2026-12-08, pelo `tm.sh`, em dois cards de teste cancelados e arquivados no fim: SAC-1018 e SAC-1021)

- MEDIDO AO VIVO 2026-12-08 assignee.set: `assignee.set SAC-1018 me` gravou e a releitura trouxe o responsável (`verified: true`); a 2ª chamada devolveu `unchanged` sem mutação; `--clear` zerou e foi relido; por e-mail resolveu a pessoa e gravou; e-mail inexistente saiu rc 1 sem escrita; sem pessoa, rc 2.
- MEDIDO AO VIVO 2026-12-08 assignee.list: sem ID devolveu as 10 pessoas ativas do workspace (`truncated: false`); com ID devolveu responsável, seguidores e o solicitante relido da linha `Solicitante:` do SAC-1021.
- MEDIDO AO VIVO 2026-12-08 watcher.add: com o único seguidor removido por `issueUnsubscribe` (0 seguidores relidos), `watcher.add SAC-1018 <e-mail>` chamou `issueSubscribe` e a releitura trouxe 1 seguidor (`verified: true`); a 2ª chamada devolveu `unchanged`.
- MEDIDO AO VIVO 2026-12-08 assignee.unassigned: `assignee.unassigned --team SAC` devolveu TSV com cabeçalho e 169 cards abertos sem responsável, o SAC-1018 entre eles, rc 3; `--format json --limit 3` declarou `truncated: true` e saiu rc 3; `--format xml` saiu rc 2.
- MEDIDO AO VIVO 2026-12-08 item.create --assignee --requester: o SAC-1021 nasceu com o responsável, a 1ª linha `Solicitante:` antes do corpo preservado e `watcher_applied: true`; `--assignee` inexistente saiu rc 1 sem criar card; sem `--assignee` o create avisou em stderr e com `TM_ASSIGNEE_GUARD=refuse` saiu rc 2 sem criar (a busca pelo título achou 0).
