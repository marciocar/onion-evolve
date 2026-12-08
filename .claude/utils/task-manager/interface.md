# 📐 Interface ITaskManager

## 🎯 Propósito

Define o contrato que todos os adapters de gerenciadores de tarefas devem implementar, garantindo consistência e permitindo troca transparente de provedores.

Desde a **Onda 2 da SDAAL do Task Manager** (SAC-63, 2026-10-11) o contrato tem duas metades:

1. **as assinaturas** — o vocabulário canônico e cada operação tipada (abaixo);
2. **a declaração de capacidades** — cada adapter diz, num arquivo irmão `adapters/<provedor>.capabilities.tsv`,
   o que implementa, o que não implementa e o que **ninguém verificou**, com a fonte de cada afirmação.

A segunda metade existe porque a primeira, sozinha, mentia por omissão: uma interface de 14 métodos
que todo adapter "implementa" não diz qual deles foi **medido** contra o provedor. A Onda 1 (pesquisa
de primárias de 2026-10-11, grafo `task-manager-vocabulario-2026-10`) mostrou o tamanho disso: das 12
capacidades pesquisadas, nenhuma fechou para todos os provedores, e a célula de **versão de API** não
fechou para nenhum.

---

## 🧭 Vocabulário canônico

Os conceitos que a interface fala. O adapter traduz cada um para o provedor; o consumidor nunca vê a
forma do provedor.

| Conceito | Forma canônica | Observação |
|---|---|---|
| **Item** | `TaskOutput` com `level: 'epic' \| 'task' \| 'subtask'` | `epic` é o agrupador acima da task (épico no Jira, milestone no Zoho); a profundidade máxima de subtask **não foi ancorada** para nenhum provedor |
| **Status** | `TaskStatus` (7 valores) + **transição** por `updateStatus` | o adapter resolve o nome do provedor; nunca inventa status que o projeto/lista não tem |
| **Prioridade** | `TaskPriority` (`urgent` \| `high` \| `normal` \| `low`) | normalizada; o mapa por provedor está em [Prioridade](#prioridade), com a fonte de cada coluna |
| **Estimativa** | `storyPoints?: number` (complexidade) e `timeEstimate?: number` (minutos) | duas grandezas, nunca uma: pontos não são tempo |
| **Progresso** | `percent` + `method` (`story_points` \| `count` \| `mixed` \| `none`), **derivado** das subtasks | nunca lido do provedor nem escrito à mão: é a [derivação `progress`](progress-derivation.md#derivacao-progress), executada por `progress.sh` |
| **Comentário** | corpo canônico em **Markdown**; a conversão é do adapter | string no Jira DC e `text`/`html_text` no Asana (ancorados); ADF no comentário do Jira Cloud **não** ancorado — a interface não vê o formato ([texto rico](#texto-rico-é-assunto-do-adapter)) |
| **Anexo** | `AttachmentInput { filename, contentType, bytes }` | |
| **Label** | `tags: string[]` | no ClickUp a escrita de tag **não** vai no corpo do update (medido em 2026-10-02) |
| **Iteração** | `Iteration { id, name, startDate?, endDate? }` | sprint (Jira, ClickUp) ou cycle (Linear) |
| **Vínculo** | `createLink(from, to, type: LinkType)` | `LinkType = 'blocks' \| 'blocked_by' \| 'relates' \| 'duplicates'` |
| **Busca** | `searchTasks` (1ª página) e `searchPage` (iterador opaco) | o consumidor nunca vê offset, índice nem cursor ([paginação](#paginação-é-iterador-opaco)) |
| **Lote** | `bulkCreate` / `bulkUpdate`, **declarados por operação** | o limite é do adapter e vai na declaração ([lote](#lote-é-por-operação)) |

### Paginação é iterador opaco

Herdado de `C_PAGINATION_AS_OPAQUE_ITERATOR` (Onda 1). Os cinco provedores lidos usam cinco
mecanismos: `nextPageToken` que **expira em 7 dias** (Jira Cloud `/search/jql`), `startAt` (Jira DC),
índice de página com 100 por página (ClickUp), offset opaco que expira (Asana) e cursor Relay (Linear).
A interface expõe só **próxima página ou fim**:

```typescript
type PageCursor = string & { readonly __opaque: unique symbol };   // o consumidor só repassa
interface Page<T> { items: T[]; next: PageCursor | null }          // null = fim
```

Restrições que a Onda 1 deixou e que esta interface respeita:

- o cursor **pode expirar** (Jira Cloud, Asana). O consumidor não guarda cursor entre sessões;
- a paginação do **search do Asana** e a do `/rest/api/2/search` do DC **não foram ancoradas**
  (a do DC veio de uma seção genérica da doc). As declarações dizem `unverified` onde é o caso.

### Texto rico é assunto do adapter

Herdado de `C_RICH_TEXT_FORMAT_IS_ADAPTER_CONCERN`. O corpo de comentário e de descrição entra e sai em
**Markdown**; o adapter converte. Onde o formato do provedor **não foi ancorado**, a capacidade fica
`unverified` na declaração, e não `implemented`:

- o comentário do **Jira Cloud** em ADF tem apoio só na nota de rejeição da Onda 1;
- o corpo do comentário do **ClickUp** não foi ancorado (a descrição, sim: `markdown_content`);
- o formato de **escrita** do comentário do **Linear** não foi ancorado (o de leitura é markdown
  derivado do ProseMirror, o que muda a ida e volta);
- no Jira **DC** o corpo é string, e o wiki markup **não** foi provado.

### Lote é por operação

Herdado de `C_BULK_IS_PER_OPERATION_NOT_UNIFORM`. Não existe "o provedor tem bulk": o Jira ancorou só
**criação** em lote (até 50 no Cloud), o Asana tem um **batch genérico** de 10 ações (não é bulk de
tasks) e o Linear tem `issueBatchCreate`/`issueBatchUpdate` sem limite nem atomicidade ancorados.
Por isso são duas capacidades (`bulk.create`, `bulk.update`), e o limite vai na coluna `note` da
declaração de cada adapter.

---

## 📋 Interface Completa

```typescript
/**
 * Interface abstrata para gerenciadores de tarefas.
 * Todos os adapters (ClickUp, Asana, Jira, Linear, Zoho Projects, kg) devem implementar esta interface.
 * Os membros marcados com `?` são capacidades OPCIONAIS: o adapter que não as implementa as declara
 * `not_implemented` no seu .capabilities.tsv e o consumidor consulta a declaração antes de chamar.
 */
interface ITaskManager {
  // ═══════════════════════════════════════════════════════════════════════════
  // IDENTIFICAÇÃO
  // ═══════════════════════════════════════════════════════════════════════════

  /** Nome do provedor: 'clickup' | 'asana' | 'jira' | 'linear' | 'zoho' | 'kg' | 'none' */
  readonly provider: TaskManagerProvider;

  /** Indica se o provedor está configurado corretamente */
  readonly isConfigured: boolean;

  // ═══════════════════════════════════════════════════════════════════════════
  // ITEM (CRUD)                                  capacidades item.*
  // ═══════════════════════════════════════════════════════════════════════════

  /** item.create — cria uma task (level 'task'). Descrição em Markdown; o adapter converte.
   *  No executável, o tm.sh exige antes a busca declarada (--related | --no-match): README §Buscar antes de abrir card. */
  createTask(input: CreateTaskInput): Promise<TaskOutput>;

  /** item.read — LEITURA COMPLETA por padrão (SAC-116): comentários, atividade, hierarquia, anexos; `--lean` só por flag. DADO (R15.2). */
  getTask(taskId: string, opts?: { lean?: boolean }): Promise<TaskOutput>;

  /** item.update — atualização parcial. Campo que o provedor ignora em silêncio é OMITIDO com aviso. */
  updateTask(taskId: string, updates: UpdateTaskInput): Promise<TaskOutput>;

  /** item.delete — remove (ou arquiva, onde o provedor só arquiva). */
  deleteTask?(taskId: string): Promise<boolean>;

  /** item.archive — arquiva sem apagar. Idempotente: item já arquivado não repete a escrita. */
  archiveTask?(taskId: string, opts?: { dryRun?: boolean }): Promise<boolean>;

  /** item.unarchive — desfaz o item.archive. Idempotente: item fora do arquivo não repete a escrita. */
  unarchiveTask?(taskId: string, opts?: { dryRun?: boolean }): Promise<boolean>;

  /** item.list — lista por filtro de estado e idade, para medir antes de operar em massa. Truncamento declarado no retorno. */
  listTasks?(filter: { state?: string; stateTypes?: string[]; olderThanDays?: number; team?: string; includeArchived?: boolean; limit?: number }): Promise<TaskOutput[]>;

  // ═══════════════════════════════════════════════════════════════════════════
  // HIERARQUIA                                   capacidades hierarchy.*
  // ═══════════════════════════════════════════════════════════════════════════

  /** hierarchy.subtask_create — cria uma subtask (level 'subtask') vinculada ao pai. */
  createSubtask(parentId: string, input: CreateTaskInput): Promise<TaskOutput>;

  /** hierarchy.subtask_list — subtasks de uma task. */
  getSubtasks(parentId: string): Promise<TaskOutput[]>;

  /** hierarchy.epic — cria o agrupador acima da task (épico, milestone). */
  createEpic?(input: CreateTaskInput): Promise<TaskOutput>;

  // ═══════════════════════════════════════════════════════════════════════════
  // STATUS                                       capacidade status.transition
  // ═══════════════════════════════════════════════════════════════════════════

  /**
   * status.transition — move a task para o status canônico. O adapter resolve o nome/id do
   * provedor (transição no Jira, WorkflowState no Linear, status da List no ClickUp, objeto
   * {id} ou completion_percentage no Zoho). Sem equivalente: omite com aviso, nunca inventa.
   */
  updateStatus(taskId: string, status: TaskStatus): Promise<TaskOutput>;

  // ═══════════════════════════════════════════════════════════════════════════
  // COMENTÁRIOS                                  capacidades comment.*
  // ═══════════════════════════════════════════════════════════════════════════

  /** comment.add — corpo canônico em Markdown; o adapter converte (ADF, string, html_text…). */
  addComment(taskId: string, comment: string): Promise<CommentOutput>;

  /** comment.list — comentários de uma task, corpo devolvido em Markdown. TODAS as páginas (seguir o cursor até o fim). */
  getComments(taskId: string): Promise<CommentOutput[]>;

  getActivity?(taskId: string): Promise<ActivityEntry[]>;              // activity.list — histórico, cronológico
  getHierarchyContext?(taskId: string): Promise<HierarchyContext>;     // hierarchy.context — mãe completa + irmãs, ou subtasks recursivas
  // ═══════════════════════════════════════════════════════════════════════════
  // ANEXO · ITERAÇÃO · VÍNCULO                   capacidades opcionais
  // ═══════════════════════════════════════════════════════════════════════════

  /** attachment.add — envia um arquivo e o insere na task (comentário ou descrição). Teto e allowlist de mime. */
  addAttachment?(taskId: string, file: AttachmentInput): Promise<AttachmentOutput>;

  getAttachments?(taskId: string): Promise<AttachmentListing>;         // attachment.list — baixáveis numerados + vínculos-anexo
  readAttachment?(taskId: string, ref: string): Promise<DownloadedAttachment>; // attachment.read — QUARENTENA, teto, mime×bytes; DADO
  getInlineRefs?(taskId: string): Promise<InlineRef[]>;                // inline.refs — imagens/arquivos no markdown, com a origem
  /** iteration.assign — coloca a task numa sprint/cycle (lista as disponíveis com listIterations). */
  assignIteration?(taskId: string, iterationId: string): Promise<TaskOutput>;
  listIterations?(projectId: string): Promise<Iteration[]>;

  /** link.create — vínculo entre duas tasks. Tipo sem equivalente no provedor: erro, não aproximação. */
  createLink?(fromTaskId: string, toTaskId: string, type: LinkType): Promise<boolean>;

  // ═══════════════════════════════════════════════════════════════════════════
  // BUSCA                                        capacidades search.*
  // ═══════════════════════════════════════════════════════════════════════════

  /** search.query — 1ª página (até query.limit). Filtro que o provedor ignora é aplicado NO CLIENTE. */
  searchTasks(query: SearchQuery): Promise<TaskOutput[]>;

  /** search.paginate — iterador opaco: passe `next` de volta até vir null. */
  searchPage?(query: SearchQuery, cursor?: PageCursor): Promise<Page<TaskOutput>>;

  // ═══════════════════════════════════════════════════════════════════════════
  // LOTE (por operação)                          capacidades bulk.*
  // ═══════════════════════════════════════════════════════════════════════════

  /** bulk.create — cria N tasks; o adapter fatia pelo limite declarado e devolve o resultado por item. */
  bulkCreate?(inputs: CreateTaskInput[]): Promise<BulkResult<TaskOutput>>;

  /** bulk.update — atualiza N tasks. */
  bulkUpdate?(updates: Array<{ taskId: string; updates: UpdateTaskInput }>): Promise<BulkResult<TaskOutput>>;

  // ═══════════════════════════════════════════════════════════════════════════
  // PROJETOS/LISTAS                              capacidades project.*
  // ═══════════════════════════════════════════════════════════════════════════

  /** project.list — projetos/listas disponíveis. */
  getProjectList(): Promise<ProjectOutput[]>;

  /** project.read — detalhes de um projeto. */
  getProject(projectId: string): Promise<ProjectOutput>;

  // ═══════════════════════════════════════════════════════════════════════════
  // VALIDAÇÃO (local, sem chamada ao provedor)    capacidade id.validate
  // ═══════════════════════════════════════════════════════════════════════════

  /** id.validate — o formato do id é válido para este provedor? */
  validateTaskId(taskId: string): boolean;

  /** Detecta o provedor de origem de um id (null quando o formato não identifica com certeza). */
  getProviderFromTaskId(taskId: string): TaskManagerProvider | null;
}
```

Os tipos novos (`ItemLevel`, `Page`, `PageCursor`, `AttachmentInput`, `AttachmentOutput`, `Iteration`,
`LinkType`, `BulkResult`; SAC-116: `ActivityEntry`, `HierarchyContext`, `AttachmentListing`, `DownloadedAttachment`,
`InlineRef`) e os campos `level` e `storyPoints` estão em [`types.md`](./types.md).

---

## 🧾 Capacidades — o vocabulário que toda declaração usa

Bloco **lido por máquina** (a guarda do lint o parseia; não mude o formato sem mudar a guarda).
Colunas separadas por TAB:

- `capability` — id canônico;
- `requirement` — `required` (todo adapter tem de implementar; `not_implemented` aqui reprova) ou
  `optional`;
- `scope` — `remote` (fala com o provedor: exige fonte para virar `implemented`) ou `local` (sem
  chamada ao provedor: a fonte é `local`);
- `surface` — o que o adapter tem de conter para a declaração bater com o que ele faz: `método(` para
  operação, `field:<campo>` para campo dos tipos de entrada.

<!-- capabilities:begin -->
```tsv
capability	requirement	scope	surface
item.create	required	remote	createTask(
item.read	required	remote	getTask(
item.update	required	remote	updateTask(
item.delete	optional	remote	deleteTask(
item.archive	optional	remote	archiveTask(
item.unarchive	optional	remote	unarchiveTask(
item.list	optional	remote	listTasks(
hierarchy.subtask_create	required	remote	createSubtask(
hierarchy.subtask_list	required	remote	getSubtasks(
hierarchy.epic	optional	remote	createEpic(
status.transition	required	remote	updateStatus(
priority.set	optional	remote	field:priority
estimate.points	optional	remote	field:storyPoints
estimate.points_read	optional	remote	field:storyPoints
estimate.time	optional	remote	field:timeEstimate
due_date.set	optional	remote	field:dueDate
comment.add	required	remote	addComment(
comment.list	required	remote	getComments(
activity.list	optional	remote	getActivity(
hierarchy.context	optional	remote	getHierarchyContext(
attachment.add	optional	remote	addAttachment(
attachment.list	optional	remote	getAttachments(
attachment.read	optional	remote	readAttachment(
inline.refs	optional	remote	getInlineRefs(
label.set	optional	remote	field:tags
iteration.assign	optional	remote	assignIteration(
link.create	optional	remote	createLink(
search.query	required	remote	searchTasks(
search.paginate	optional	remote	searchPage(
bulk.create	optional	remote	bulkCreate(
bulk.update	optional	remote	bulkUpdate(
project.list	required	remote	getProjectList(
project.read	required	remote	getProject(
assignee.set	optional	remote	setAssignee(
assignee.list	optional	remote	getAssignees(
watcher.add	optional	remote	addWatcher(
assignee.unassigned	optional	remote	listUnassigned(
id.validate	required	local	validateTaskId(
```
<!-- capabilities:end -->

### Formato da declaração por adapter

Cada provedor de `TaskManagerProvider` (em [`types.md`](./types.md), menos `none`, que é o Null Object)
tem um arquivo irmão do adapter: `adapters/<provedor>.capabilities.tsv`. Uma linha por capacidade do
bloco acima — **nenhuma faltando, nenhuma fora dele** —, separada por TAB, com cabeçalho:

```tsv
capability	requirement	status	api_version	source	note
```

| Coluna | Valores | Regra |
|---|---|---|
| `requirement` | `required` \| `optional` | igual à do bloco acima (a declaração não rebaixa o contrato) |
| `status` | `implemented` \| `not_implemented` \| `unverified` | ver abaixo |
| `api_version` | texto livre não vazio | a versão que **o adapter mira** — não a "vigente", que a Onda 1 não ancorou para nenhum provedor |
| `source` | refs separadas por `;`, ou `-` | `kg:<id-do-grafo>#<NÓ>` (evidência ancorada; objeção `E_ELENXO_*` sozinha não prova `implemented`) · `adapter:<arquivo>§<trecho literal>` (medição datada registrada no adapter **deste** provedor, trecho de 12+ caracteres) · `local` (só para `scope: local`) |
| `note` | texto livre | limite de lote, restrição, a lacuna que deixou a célula aberta |

O que cada `status` afirma:

- **`implemented`** — o adapter tem a superfície **e** uma fonte mostra que ela funciona contra o
  provedor (evidência ancorada num grafo, ou medição ao vivo datada no próprio adapter). Exige `source`.
- **`unverified`** — o adapter tem a superfície, mas ninguém ancorou nem mediu o comportamento contra o
  provedor. É a marca honesta das células que a Onda 1 deixou abertas (`Q_TASK_MANAGER_VOCABULARY_MATRIX`,
  `Q_WAVE2_PRIMARIES_CELLS`). Não é defeito: é o que falta medir, à vista.
- **`not_implemented`** — o adapter não tem a superfície. O provedor pode suportar (a `note` e a `source`
  dizem quando a Onda 1 ancorou o suporte do lado do provedor); o adapter não chama.

**O consumidor consulta a declaração antes de chamar uma capacidade opcional.** Capacidade
`not_implemented` não se emula em silêncio no comando; ou o fluxo degrada declarando, ou o adapter
ganha a implementação, e a declaração muda no mesmo commit.

### A guarda que cobra a declaração (REGRA 103)

A REGRA 103 (Adapter do task-manager declara todas as capacidades da interface, com fonte) do lint do
Onion reprova (HARD):

- provedor sem `.capabilities.tsv`, ou `.capabilities.tsv` de provedor que não existe;
- capacidade da interface faltando, capacidade fora da interface, ou linha duplicada;
- `requirement` diferente do bloco acima; valor fora do enum; `api_version` vazia;
- `required` declarada `not_implemented`;
- `implemented` sem fonte, ou com fonte que não resolve (`kg:` aponta nó inexistente; `adapter:` cita
  trecho que não está no adapter), ou fonte fraca demais (trecho curto, adapter de outro provedor, só
  objeção do Elenxo);
- vocabulário inválido neste bloco (capacidade duplicada, enum ou superfície mal formada);
- **declaração que não bate com o adapter**: `implemented`/`unverified` sem que o adapter **defina** a
  superfície (linha de código que começa pelo método, ou cabeçalho que o nomeia), ou `not_implemented`
  com o método definido. Citar o método em prosa não conta para nenhum dos dois lados.

O que a guarda **não** faz: julgar se a fonte **sustenta** a afirmação. Na passada adversarial de
2026-10-11, quatro trechos `adapter:` registravam a medição da **falha** (o 400, o filtro ignorado)
e estavam citados como prova do positivo; e três `kg:` do Linear ancoravam o campo de **leitura**
enquanto o adapter escreve por outro tipo de entrada. Os sete viraram `unverified`. Isso é juízo,
e continua sendo da revisão.

Onde ela roda: no core e em todo repo que recebe o lint (adotante, porta `onion-core`, `onion-standalone`).
**Não roda na porta `onion-mini`**, que leva o task-manager mas não leva o lint — por desenho da allowlist
didática, não por esquecimento. Num repo derivado, a ref `kg:` cujo grafo não viajou **não é
conferida** (a pesquisa do core não viaja); o core a conferiu antes de publicar.

---

## 📈 Derivação `progress` — o % da task-mãe por story points <a id="derivacao-progress"></a>

O % de uma task-mãe é **derivado** das subtasks normalizadas, por uma fórmula e com o **método** que a produziu
(`story_points` | `count` | `mixed` | `none`), executada por [`progress.sh`](./progress.sh). A regra inteira (entrada,
fórmula por caso de borda, saída, dependência de `estimate.points_read` e teto) mora no irmão
[`progress-derivation.md`](progress-derivation.md#derivacao-progress), por *progressive disclosure* ([`sdaal.md` §14.5](../../../docs/sdaal/sdaal.md)).

---

## 👥 Pessoas: responsável, seguidor e solicitante (SAC-1007) <a id="pessoas"></a>

De onde vem: sinal do hub de 08/12, 29 cards abertos em 48 h sem responsável (22 abertos pelo agente), e o
`tm.sh` sem nenhum verbo de pessoa. O contorno era um script de API fora do repo.

| verbo | uso | o que devolve |
|---|---|---|
| `assignee.set` | `tm.sh assignee.set <ID> <pessoa>` · `--clear` | o card relido, com o responsável que voltou |
| `assignee.list` | `tm.sh assignee.list <ID>` · sem ID: `tm.sh assignee.list [--query <texto>]` | com ID: responsável, seguidores e solicitante do card; sem ID: as pessoas atribuíveis (id, nome, e-mail) |
| `watcher.add` | `tm.sh watcher.add <ID> <pessoa>` | os seguidores relidos; idempotente |
| `assignee.unassigned` | `tm.sh assignee.unassigned [filtros] [--format tsv\|json]` | os itens abertos sem responsável |
| `item.create` | `--assignee <pessoa>` · `--requester <pessoa>` | o card criado, com `assignee`, `requester` e `watcher_applied` |

- **Pessoa**: `me` (o dono da chave), e-mail (tem `@`), id do provedor, ou nome exato quando único. Ambíguo ou
  não achado sai rc 1 listando as opções; nada é escrito.
- **Solicitante**: no `kg` é campo (`x_task.requester`). Linear e ClickUp não têm o campo: o solicitante vira
  seguidor e a linha `Solicitante: <nome> <e-mail>` no topo da descrição, que o `assignee.list` relê.
- **Medidor** (`assignee.unassigned`): saída TSV por padrão (`id`, `title`, `state`, `created_at`, `url`, com
  cabeçalho) e rc **0** sem achado, **3** com ao menos um item sem responsável, **1** erro do provedor, **2** uso.
  O 3 é separado do 1 para a vigia distinguir defeito achado de falha da medição.
- **Guarda** (`TM_ASSIGNEE_GUARD`, lida do ambiente e, na falta, da configuração do repo como dado):
  `warn` (padrão) avisa em stderr quando o `item.create` sai sem `--assignee`; `refuse` recusa com rc 2 antes da
  rede; `off` silencia. Valor fora disso é rc 2.
- **Forma comum**: `assignee.list <ID>`, `assignee.set` e `watcher.add` devolvem `issue`, `title`, `assignee`
  (`{id, name, email}` ou `null`), `watchers` (lista da mesma forma) e `requester` (texto); o ClickUp, que admite
  vários responsáveis, traz também `assignees`. O medidor em JSON devolve `count`, `truncated` e `issues`.
- **Medição incompleta não é «nenhum»**: o medidor que parou antes do fim sem achado sai rc 1 (no ClickUp, cuja
  busca é local, pelo teto de páginas; no Linear, pela paginação cortada). Com achado e truncado, rc 3 e o aviso em stderr.
- **Fora da guarda**: `hierarchy.subtask_create` não passa pela guarda nem aceita `--assignee` nesta fatia; a subtarefa
  sem dono aparece no medidor.
- **`me` no kg**: o armazém não tem dono de chave, então `me` sai rc 2 (passe e-mail ou nome).
- **O solicitante mora na descrição** (Linear e ClickUp): `item.update --description` que reescreve o corpo apaga a
  linha `Solicitante:`, e o `assignee.list` passa a devolver `requester: null`. O seguidor continua.
- **Resposta malformada no Linear**: o medidor do Linear não tem teto de páginas; o rc 1 por «paginação cortada» é
  defesa contra página que diz haver mais e não dá cursor.
- **Teto declarado**: o seguidor do ClickUp vai por `PUT /task/{id}` com `watchers {add, rem}` (documentado na
  referência v2) e o hub relatou recusa pela API; o executável relê e sai rc 1 nomeado se não aplicou. Sem chave
  do ClickUp no core, as quatro capacidades lá ficam `unverified`.

---

## 📊 Métodos por Categoria

| Categoria | Métodos | Capacidades |
|-----------|---------|-------------|
| **Identificação** | `provider`, `isConfigured` | — |
| **Item** | `createTask`, `getTask`, `updateTask`, `deleteTask?`, `archiveTask?`, `unarchiveTask?`, `listTasks?` | `item.*` |
| **Hierarquia** | `createSubtask`, `getSubtasks`, `createEpic?` | `hierarchy.*` |
| **Status** | `updateStatus` | `status.transition` |
| **Campos** | `priority`, `storyPoints`, `timeEstimate`, `dueDate`, `tags` em Create/UpdateTaskInput | `priority.set`, `estimate.*`, `due_date.set`, `label.set` |
| **Derivação** | `progress` (sobre `getSubtasks` + `storyPoints` lido), executada por [`progress.sh`](./progress.sh) | lê `hierarchy.subtask_list` e `estimate.points_read`; não é capacidade do adapter |
| **Comentários · Atividade · Contexto** | `addComment`, `getComments`, `getActivity?`, `getHierarchyContext?` | `comment.*`, `activity.list`, `hierarchy.context` |
| **Anexo · Iteração · Vínculo** | `addAttachment?`, `getAttachments?`, `readAttachment?`, `getInlineRefs?`, `assignIteration?`/`listIterations?`, `createLink?` | `attachment.*`, `inline.refs`, `iteration.assign`, `link.create` |
| **Pessoas** (SAC-1007) | `setAssignee?`, `getAssignees?`, `addWatcher?`, `listUnassigned?`; `assignee` e `requester` em CreateTaskInput | `assignee.*`, `watcher.add` |
| **Busca** | `searchTasks`, `searchPage?` | `search.*` |
| **Lote** | `bulkCreate?`, `bulkUpdate?` | `bulk.*` |
| **Projetos** | `getProjectList`, `getProject` | `project.*` |
| **Validação** | `validateTaskId`, `getProviderFromTaskId` | `id.validate` |

---

## 🔄 Mapeamento por Provedor

### Status

| Interface | ClickUp | Asana | Jira | Linear | Zoho Projects |
|-----------|---------|-------|------|--------|---------------|
| `backlog` | "backlog" | - | "Backlog" | "Backlog" | "Open" |
| `todo` | "to do" | - | "To Do" | "Todo" | "Open" |
| `in_progress` | "in progress" | - | "In Progress" | "In Progress" | "In Progress" **se o mapa tiver**; senão `Open` + `completion_percentage` |
| `review` | "review" | - | "In Review" | "In Review" | ⚠️ sem nativo — status customizado do projeto (NÃO MEDIDO) |
| `done` | "done" | completed: true | "Done" | "Done" | o status com `is_closed_type: true` |
| `closed` | "closed" | completed: true | "Closed" | "Canceled" | idem (`is_closed_type: true`) |
| `canceled` | "closed" | completed: true | "Cancelled" | "Canceled" | idem (`is_closed_type: true`) |

⚠️ **Os nomes acima são o ponto de partida, não o contrato.** No ClickUp os status são da **List** (medido
em 2026-10-02: uma List real tinha `to do / in progress / complete`, sem `review`), e o adapter casa por
sinônimo. No Linear o status é `WorkflowState` do team (ancorado na Onda 1); se a transição entre estados
é livre **não** foi ancorado. No Jira a transição existe como endpoint, mas a **obrigatoriedade** dela
(que `PUT /issue` não mude status) segue sem âncora (`Q_JIRA_STATUS_BY_PUT_MEASURE`).

⚠️ **Zoho resolve status por NOME, não por id fixo.** Os ids são por projeto e **não existe endpoint que
os liste** (medido 2026-09-30: seis caminhos candidatos devolvem 400). O adapter lê uma task do projeto
para descobrir o mapa `{id, name, is_closed_type}`, e usa `is_closed_type` para saber qual é o terminal.
A escrita é `{"status":{"id":"…"}}` — objeto, não nome, e **não** `custom_status`.

⚠️ **O layout padrão do Zoho só tem `Open` e `Closed`** (medido por um adotante em 2026-10-07, num portal
só). Não há `In Progress` para resolver por nome, e ler uma task nunca acha o resto do mapa quando todas
estão `Open`. O caminho que funciona sem saber ids é o `completion_percentage`: `100` fecha a task e a
resposta traz o id de `Closed`. Detalhe em [`adapters/zoho.md`](adapters/zoho.md) §`updateStatus`.

### Prioridade

| Interface | ClickUp | Asana | Jira | Linear | Zoho Projects |
|-----------|---------|-------|------|--------|---------------|
| `urgent` | 1 | - | Highest | 1 | "High" ⚠️ |
| `high` | 2 | - | High | 2 | "High" ⚠️ |
| `normal` | 3 | - | Medium | 3 | "Medium" ⚠️ |
| `low` | 4 | - | Low | 4 | "Low" ⚠️ |
| **fonte** | medição ao vivo (2026-10-02): só inteiro 1–4; `"high"` → `400 Priority invalid` | não nativo (custom field ou tag); **não verificado** | nomes do esquema padrão; **não verificado** na Onda 1 | ancorado: `0` sem prioridade, `1` urgente … `4` baixa | da UI; **não medido** contra a API |

⚠️ O Zoho tem **quatro** níveis (`None`/`Low`/`Medium`/`High`), então `urgent` e `high` **colapsam** no
mesmo valor — perda de informação declarada, não escondida. E este mapeamento vem da UI: **não foi
medido contra a API**, por isso o adapter Zoho declara `priority.set` como `not_implemented` (ele não
envia prioridade) em vez de afirmar um mapa que ninguém conferiu.

---

## 🧪 Exemplo de Uso

```typescript
// Obter adapter
const taskManager = getTaskManager();

// Verificar configuração
if (!taskManager.isConfigured) {
  console.warn('⚠️ Provedor não configurado. Execute /meta/setup-integration');
  return;
}

// Criar task
const task = await taskManager.createTask({
  name: 'Implementar feature X',
  description: 'Descrição detalhada...',
  priority: 'high',
  tags: ['feature', 'v2']
});

console.log(`✅ Task criada: ${task.url}`);

// Criar subtask
const subtask = await taskManager.createSubtask(task.id, {
  name: 'Fase 1: Setup'
});

// Adicionar comentário (Markdown canônico; o adapter converte)
await taskManager.addComment(task.id, '🚀 Desenvolvimento iniciado!');

// Atualizar status
await taskManager.updateStatus(subtask.id, 'in_progress');

// Capacidade OPCIONAL: a presença do método NÃO basta — consulte a declaração do adapter ativo
// (adapters/<provedor>.capabilities.tsv). Hoje bulk.create é not_implemented nos 5 adapters,
// então o fluxo faz N chamadas e DIZ que fez.
for (const input of [{ name: 'A' }, { name: 'B' }]) {
  await taskManager.createTask(input);
}
```

---

## 📚 Referências

- [Tipos Compartilhados](./types.md)
- [Factory](./factory.md)
- [Adapters](./adapters/) e suas declarações `adapters/*.capabilities.tsv`

---

**Versão**: 2.0.0 (Onda 2 — assinaturas e declaração de capacidades, SAC-63)
**Criado em**: 2025-11-24 · **Atualizado em**: 2026-10-11
