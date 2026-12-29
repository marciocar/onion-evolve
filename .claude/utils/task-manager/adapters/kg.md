# Adapter `kg` — a FONTE das tarefas no grafo (local, sem rede)

> Provider local do task manager (SAC-853, 2026-12-07). Executa a decisão D_ONION_TRACKER_SOURCE_WINDOW_SPLIT_1205
> (opção A, grafo da curadoria): a **fonte** é o grafo, e a **janela** (Linear hoje) vira projeção de mão única.
> O executável é `kg.py`; a declaração é `kg.capabilities.tsv` (REGRA 103 e REGRA 104).

## Configuração

| Variável | Obrigatória | O que é |
|---|---|---|
| `TASK_MANAGER_PROVIDER` | sim | `kg` |
| `KG_TASKS_ROOT` | sim | caminho **absoluto** do armazém, **fora** de worktree git (o `kg_store` recusa disco e versionado dentro de worktree). Não é segredo: o `env-check.sh --get` o entrega. |
| `KG_TASKS_RETRIES` | não | tentativas no conflito dos verbos que relêem (default 20) |
| `KG_TASKS_HOLD_S` | não | só para a bancada: segundos de pausa entre ler e gravar (teto 10), para sobrepor processos de verdade |

Sem `KG_TASKS_ROOT` o executável sai com rc 2: nunca cai num default dentro do repo. Não há default no código; o
caminho **recomendado, PROVISÓRIO** `$HOME/.local/share/onion/kg-tasks/<repo>`, combinado com a vps-ops: ele ainda depende da decisão de como sessões em outras máquinas escrevem no armazém (SAC-881, a troca do Linear pelo grafo);
o primeiro uso de verdade espera o backup cifrado desse caminho (SAC-879).

**Durabilidade:** o armazém é `VersionedStore` (cabeça em disco, `.kg-store/events.jsonl` e `.kg-store/blobs/`): o
histórico por card fica, sem git, e é verificável: cada evento aponta para um blob cujo sha256 confere, e os seq são
contínuos (caso `history` da bancada, com blob apagado, adulterado e buraco no seq reprovando). Nenhum backup o cobre
ainda: o caminho provisório entra no backup cifrado antes da primeira escrita de verdade (SAC-879).

**Limites declarados:** o `env-check.sh --test` roda um `item.list`, e o init do armazém cria a raiz se ela não existe
(o teste de conexão tem esse efeito). Raiz dentro de pasta `.git` sai rc 2; um repo bare fora de `.git` não é
detectado (o `kg_store` só reconhece worktree). Argumento que não é texto UTF-8 sai rc 2 antes de qualquer gravação.

**Dependências:** `python3`, PyYAML e a kg-ssot vendorizada em `vendor/kg-ssot/` (o `kg_store` e o `kg_validate`). No
repo da própria kg-ssot, que não tem o vendor, vale o `tools/` da raiz, e só quando o `spec/release.json` declara a tag
`kg-ssot-v*` (regra única em `utils/kg/kgssot_tools.py`, SAC-1527). Repo sem nenhum dos dois (uma porta, por exemplo) não roda o provider: os verbos saem com rc 2 nomeando o
que falta. O `--capabilities` responde mesmo sem ela (rc 0, a lista): o armazém só carrega depois dele, para a
REGRA 104 conferir a lista também no adotante (SAC-1191). Teste de conexão: `env-check.sh --test` com `TASK_MANAGER_PROVIDER=kg` abre o armazém e lista, sem rede.

## Topologia (medida antes do código)

Um armazém `VersionedStore` do `kg_store` (kg-ssot vendorizada) por instalação, **um grafo por card**
(`cards/kg-<n>.kg.yaml`). O flock do armazém serializa todas as sessões (um escritor por vez); o sha otimista é por
grafo, logo por card. Medição e escolha em `docs/onion/graph/tm-kg-provider-2026-12.kg.yaml`
(D_TM_KG_TOPOLOGIA_CARD_PARTITION_20261207): o grafo por repo recusava 19-66% das escritas por sha; a partição por
card, 0-3,6%. As leituras com 250 e 775 cards (E_TM_KG_LEITURAS_20261207): o item.list do pulso leva
0,8-1,8 s, e o armazém, fora do repo, não acrescenta grafo à varredura do lint, do pulso nem do CI.

## Modelo do card

- Nó `KG_<n>` (`node_type: artifact`; `label` = título; `narrative` = descrição) e a âncora `KG_<n>_BOARD` no
  mesmo grafo (o contrato reprova nó solto: `integrity.orphan-node`).
- `x_task` (extensão `x_*`, **fora** do contrato v4): `key`, `state`, `created_at`, `updated_at`, `priority`,
  `estimate` (story points, SAC-1592), `project`, `parent`, `history[]`, `comments[]` e, desde o SAC-1007, `assignee`, `watchers[]` e `requester`.
- `status` do contrato deriva do estado: `Done` → `done`, `Canceled` → `superseded`, o resto → `open`.
- O `state.type` devolvido segue o vocabulário do Linear (`backlog`, `unstarted`, `started`, `completed`,
  `canceled`), que o pulso da batuta e o `/engineer:cycle` já leem.
- A mãe de uma subtarefa vai em `x_task.parent`; nunca aresta entre grafos.

## Mapa da interface → executável

```text
createTask(input)            → tm.sh item.create --title T [--description D] [--parent KG-n] [--state S] [--priority 0-4] [--project P] (--related <ids> | --no-match "<termos>": portão do tm.sh, README §Buscar antes de abrir card)
getTask(id)                  → tm.sh item.read KG-n [--lean]
updateTask(id, patch)        → tm.sh item.update KG-n [--title T] [--description D] [--expected-sha256 SHA]
listTasks(filter)            → tm.sh item.list [--state N] [--state-type a,b] [--older-than-days N] [--project P] [--with-description] [--limit N]
createSubtask(parent, input) → tm.sh hierarchy.subtask_create KG-n --title T [--description D]
getSubtasks(id)              → tm.sh hierarchy.subtask_list KG-n
updateStatus(id, state)      → tm.sh status.transition KG-n <estado> [--expected-sha256 SHA] [--by quem]
addComment(id, body)         → tm.sh comment.add KG-n "texto" | --body-file <arquivo>
getComments(id)              → tm.sh comment.list KG-n
searchTasks(query)           → tm.sh search.query "<texto>" [--limit N]
getProjectList()             → tm.sh project.list
getProject(name)             → tm.sh project.read <nome>
validateTaskId(id)           → tm.sh id.validate <id>
createLink(from, to, type)   → tm.sh link.create KG-n <KG-n|ID de fora> [--type relates|blocks|blocked_by|duplicates]  (KG-63)
setAssignee(id, person)      → tm.sh assignee.set KG-n <pessoa> | --clear   (x_task.assignee, texto livre)
getAssignees(id?)            → tm.sh assignee.list [KG-n]   (sem id: as pessoas citadas nos cards)
setPriority (priority)       → tm.sh priority.set KG-n <0-4|none|urgent|high|normal|low> [--expected-sha256 SHA]   (x_task.priority, SAC-1723)
setStoryPoints (storyPoints) → tm.sh estimate.points KG-n <pontos> | --clear   (x_task.estimate, SAC-1592)
getStoryPoints (storyPoints) → tm.sh estimate.points_read KG-n   (também em `estimate` no item.read, no item.list e no hierarchy.subtask_list)
addWatcher(id, person)       → tm.sh watcher.add KG-n <pessoa>   (x_task.watchers[], idempotente)
listUnassigned(filter)       → tm.sh assignee.unassigned [--project P] [--state-type a,b] [--limit N] [--format tsv|json]
```

Pessoas (SAC-1007): `item.create` aceita `--assignee` e `--requester` (campo `x_task.requester` de 1ª classe). O armazém
não tem diretório de pessoas: a pessoa é texto (e-mail ou nome) gravado como veio. Sem `--assignee`, a guarda
`TM_ASSIGNEE_GUARD` (warn, refuse, off) decide. O medidor sai TSV e rc 0 (nenhum) ou 3 (achado); contrato em
[`people.md`](../people.md#pessoas).

Estados: `Backlog`, `Todo`, `In Progress`, `In Review`, `Done`, `Canceled` (o nome casa sem diferenciar caixa).
Transição para o estado atual devolve `{"unchanged": true}` e não grava. Prioridade vai de 0 a 4 (a escala do Linear);
fora disso, opção sem valor, `--state-type` desconhecido, `--older-than-days` fora de 0-36500, `--parent` vazio,
id fora da forma `KG-<n>` (inclusive com quebra de linha) e `--limit` < 1 saem rc 2. A transição sem mudança ainda
confere o `--expected-sha256`: sha velho é conflito. Um texto que começa com `--` vai depois do
separador `--`. As listas usam os envelopes do adapter do Linear: `item.list` e `search.query` em `issues`,
`comment.list` em `comments` e `hierarchy.subtask_list` em `subtasks`, todos com `count`.

Pessoas (SAC-1007): a pessoa é texto (e-mail ou nome); `me` sai rc 2, porque o armazém não tem dono de chave. A guarda
`TM_ASSIGNEE_GUARD` vem do ambiente ou da configuração do repo pelo `env-check.sh --get`; configuração ilegível sai rc 2
sem gravar.

Story points (SAC-1592): inteiro de 0 a 999999. Negativo, texto, decimal ou vazio sai rc 2 sem gravar. O armazém não tem
escala de time, então `scale` sai `null` (no Linear ela vem do time). O card que espera subir ao provider remoto
(`quota-fallback.py`) recusa `estimate.points` com rc 2: o sync não leva pontos, e aceitar os perderia em silêncio.

Prioridade (SAC-1723): 0 sem, 1 urgente, 2 alta, 3 normal, 4 baixa, ou o nome em inglês. No card que espera subir ela vale na hora e
sobe com ele. Só o card com envio começado e sem confirmação recusa (rc 2): a retomada do sync não compara prioridade.

## Concorrência

- `item.create`, `hierarchy.subtask_create` e `comment.add` relêem e tentam de novo no conflito: não dependem do que
  o outro escreveu.
- `status.transition`, `item.update`, `priority.set` e `estimate.points` **não** tentam de novo: gravam com o sha lido (ou o `--expected-sha256` do
  chamador). No conflito saem rc 1 com `reason: conflict` e `head_sha256` no stdout, e quem chamou relê e decide.

## Fora desta fatia

Arquivar (`item.archive`), estimativa de tempo, prazo, anexos, atividade como verbo, lote e a projeção para a janela (o
projetor de mão única para o Linear). O servidor kg-writer (`ops/mcp-onion-kg-writer`) não escreve no armazém de
tarefas: os escritores são as sessões, pelo `tm.sh`.

## Medições

Todas com `TASK_MANAGER_PROVIDER=kg` e `KG_TASKS_ROOT` num diretório de `mktemp -d`, pelo `tm.sh`, na worktree do
SAC-853 (kg-ssot 4.66.1). A bancada `.claude/validation/task-manager-kg-bench.py` refaz o comportamento no lint.

- MEDIDO AO VIVO 2026-12-07 item.create: `tm.sh item.create --title "Card A" --description "desc A" --project Core` devolveu KG-1 com rc 0; o grafo `cards/kg-1.kg.yaml` existe no armazém e passa no kg_validate (rc 0) e no kg_gate (3 grafos, 3 passam MUST, 0 de dívida).
- MEDIDO AO VIVO 2026-12-07 item.read: `tm.sh item.read KG-1` devolveu título, descrição, estado, comentários, atividade e as subtarefas KG-2 e KG-3; card inexistente (KG-99) sai rc 1.
- MEDIDO AO VIVO 2026-12-07 item.update: `tm.sh item.update KG-1 --title "Card A2"`, relido pelo item.read, traz o título novo e a descrição intacta.
- MEDIDO AO VIVO 2026-12-07 item.list: `tm.sh item.list --state-type started,backlog` devolveu 3 cards, do mais novo ao mais velho, com o state.type do vocabulário do Linear.
- MEDIDO AO VIVO 2026-12-07 hierarchy.subtask_create: `tm.sh hierarchy.subtask_create KG-1 --title "Sub C"` criou KG-3 com x_task.parent KG-1.
- MEDIDO AO VIVO 2026-12-07 hierarchy.subtask_list: `tm.sh hierarchy.subtask_list KG-1` devolveu KG-2 e KG-3.
- MEDIDO AO VIVO 2026-12-07 status.transition: `tm.sh status.transition KG-1 "in progress"` gravou In Progress (type started) com o histórico Backlog → In Progress; estado desconhecido sai rc 2.
- MEDIDO AO VIVO 2026-12-07 comment.add: `tm.sh comment.add KG-1 "primeiro comentário"` gravou o corpo com acento, devolvido idêntico pelo comment.list.
- MEDIDO AO VIVO 2026-12-07 comment.list: `tm.sh comment.list KG-1` devolveu o comentário com id KG-1#c1 e a data da gravação.
- MEDIDO AO VIVO 2026-12-07 search.query: `tm.sh search.query sub` achou os 2 cards com «sub» no título.
- MEDIDO AO VIVO 2026-12-07 project.list: `tm.sh project.list` devolveu o projeto Core, o único com card.
- MEDIDO AO VIVO 2026-12-07 project.read: `tm.sh project.read Core` devolveu 1 card, contado por estado.
- MEDIDO AO VIVO 2026-12-18 link.create: `kg.py link.create KG-1 KG-2 --type blocks` gravou a relação em x_task.relations (created true); repetir devolveu created false sem segunda entrada; `item.read KG-2` trouxe inverseRelations blocked_by KG-1; destino de fora (SAC-9) aceito; auto-relação e tipo sem equivalente (parent) saem rc 2 (KG-63).
- MEDIDO AO VIVO 2026-12-08 assignee.set: (SAC-1007, armazém em diretório temporário) `assignee.set KG-1 carla@example.com` gravou e voltou com `verified`; a 2ª chamada devolveu `unchanged` sem gravar; `--clear` removeu; sem pessoa, rc 2.
- MEDIDO AO VIVO 2026-12-08 assignee.list: `assignee.list KG-2` devolveu responsável, seguidores e solicitante; sem id, as 3 pessoas citadas nos cards.
- MEDIDO AO VIVO 2026-12-08 watcher.add: `watcher.add KG-1 bia@example.com` gravou o seguidor; a 2ª chamada devolveu `unchanged`.
- MEDIDO AO VIVO 2026-12-08 assignee.unassigned: com KG-1 sem responsável, TSV com cabeçalho e KG-1, rc 3; com todos atribuídos, só o cabeçalho e rc 0; `--format xml` rc 2.
- MEDIDO AO VIVO 2026-12-08 item.create --assignee --requester: KG-2 nasceu com `x_task.assignee`, `requester` e o solicitante em `watchers`, e o grafo passa no kg_validate (rc 0); sem `--assignee` avisou em stderr; com `TM_ASSIGNEE_GUARD=refuse` saiu rc 2 sem gravar (o card seguinte nasceu KG-2).
- MEDIDO AO VIVO 2026-12-28 priority.set: (SAC-1723, armazém em diretório temporário) `tm.sh priority.set KG-1 urgent` gravou x_task.priority 1, e o `item.read --lean` devolveu 1; `alta` e `7` saíram rc 2, e repetir `1` devolveu rc 0, os três com o sha do arquivo igual.
- MEDIDO AO VIVO 2026-12-25 estimate.points: (SAC-1592, armazém em diretório temporário) `tm.sh estimate.points KG-2 5` gravou x_task.estimate e devolveu `previous` null; o grafo passa no kg_validate (rc 0); `-3`, `tres`, vazio, `1.5` e `1000000` saíram rc 2 com o sha do arquivo igual; `--clear` tirou o campo.
- MEDIDO AO VIVO 2026-12-25 estimate.points_read: `tm.sh estimate.points_read KG-2` devolveu 5, e o mesmo valor veio na lista de subtarefas do `item.read KG-1` e do `hierarchy.subtask_list KG-1`; o TSV montado dela deu 62% por story points no progress.sh.
