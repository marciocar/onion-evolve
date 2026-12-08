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
- MEDIDO AO VIVO 2026-10-11 search.query: `issues(filter:{title:{containsIgnoreCase}})` achou SAC-109 e SAC-110 pelo prefixo do título, e SAC-65 por uma palavra do título.
- Pessoas (SAC-1007, 2026-12-08): `assignee.set`, `assignee.list`, `watcher.add`, `assignee.unassigned` e
  `item.create --assignee --requester` executam; as medições ao vivo estão em [`linear.md` §Pessoas](./linear.md).
- MEDIDO AO VIVO 2026-10-11 project.list: `teams` + `projects` devolveram 1 team (SAC) e 6 projetos.
- MEDIDO AO VIVO 2026-10-11 project.read: por id de projeto devolve o Project com seus teams; pela key `SAC` devolve o team.
- Recusa por cota (recebida em 2026-11-21 e 2026-12-14): `errors[].message` = «usage limit exceeded» em `issueCreate`. O executável sai rc 1 com `{"ok": false, "reason": "quota"}` no stdout, e o `tm.sh` grava local: [README](../README.md) §Teto do provider.
- `--id <uuid>` em `item.create` e `comment.add` manda o id escolhido por quem chama (`IssueCreateInput.id`, `CommentCreateInput.id`, schema público lido em 2026-12-16); **não exercitado ao vivo**, só na bancada.
- Erro HTTP: chave inválida devolve **HTTP 401** e o executável sai rc 1 com a mensagem do Linear (a chave nunca é impressa).
- **Não exercitado:** `item.delete` — segue `unverified` e fora do executável. Arquivar é o `item.archive` (seção «Arquivar» de [`linear.md`](linear.md)).
