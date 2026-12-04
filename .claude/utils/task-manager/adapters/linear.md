# 🟣 Linear Adapter

> Instância do padrão [SDAAL](../../../../docs/knowledge-base/concepts/specification-driven-ai-abstraction-layer.md).
> Transporte **padrão: GraphQL API**. MCP opcional via `TASK_MANAGER_TRANSPORT=mcp`.

---

## 📋 Configuração

### Variáveis de Ambiente

```bash
# Obrigatória
LINEAR_API_KEY=lin_api_xxxxx

# Opcionais
LINEAR_TEAM_ID=xxxxx-xxxxx-xxxxx   # Team padrão para novas issues

# Transporte (padrão: api)
TASK_MANAGER_TRANSPORT=api   # "api" (GraphQL) | "mcp" (MCP opcional)
```

### Obter Token

1. Acesse Linear → Settings → API → Personal API Keys
2. Clique em "Create key"
3. Copie o token e adicione ao `.env`

---

## 🚦 Seleção de Transporte

| `TASK_MANAGER_TRANSPORT` | Comportamento |
|--------------------------|---------------|
| `api` (padrão) | Chama a Linear GraphQL API diretamente via `fetch` |
| `mcp` | Usa ferramentas MCP `mcp__claude_ai_Linear__*` quando disponíveis; cai para API se não disponível |

> Regra de ouro: prefira `api`. Use `mcp` apenas quando o servidor MCP do Linear estiver ativo na sessão.

---

## 🌐 Transporte: GraphQL API (padrão)

### Endpoint

```
https://api.linear.app/graphql
```

### Autenticação

```
Authorization: Bearer {LINEAR_API_KEY}
Content-Type: application/json
```

### Campos padrão para issues (reduz payload)

```typescript
const ISSUE_FIELDS = `
  id
  identifier
  title
  description
  state { id name type }
  priority
  priorityLabel
  url
  createdAt
  updatedAt
  dueDate
  startedAt
  assignee { id name email }
  labels { nodes { id name } }
  parent { id identifier }
  children { nodes { id identifier title } }
  team { id name }
  project { id name }
`;
```

---

## 🔌 Transporte: MCP (opcional)

Ativado quando `TASK_MANAGER_TRANSPORT=mcp` **e** o servidor MCP do Linear estiver disponível no ambiente.

Quando ativo, substitui os `fetch` calls pelas funções MCP equivalentes:

| Via API (padrão) | Via MCP (opcional) |
|------------------|--------------------|
| `mutation IssueCreate` | `mcp__claude_ai_Linear__save_issue(...)` |
| `query Issue` | `mcp__claude_ai_Linear__get_issue(...)` |
| `mutation IssueUpdate` | `mcp__claude_ai_Linear__save_issue(...)` |
| `mutation IssueArchive` | `mcp__claude_ai_Linear__save_issue({ archived: true })` |
| `mutation CommentCreate` | `mcp__claude_ai_Linear__save_comment(...)` |
| `query Issue.comments` | `mcp__claude_ai_Linear__list_comments(...)` |
| `query Issues` | `mcp__claude_ai_Linear__list_issues(...)` |
| `query Teams` | `mcp__claude_ai_Linear__list_teams(...)` |
| `query Projects` | `mcp__claude_ai_Linear__list_projects(...)` |

Se `TASK_MANAGER_TRANSPORT=mcp` mas o servidor MCP não estiver disponível, o adapter cai para API automaticamente (fallback gracioso).

---

## 🔧 Implementação

### Helper GraphQL

```typescript
const LINEAR_GRAPHQL = 'https://api.linear.app/graphql';

async function linearGraphql<T>(
  apiKey: string,
  query: string,
  variables?: Record<string, unknown>
): Promise<T> {
  const res = await fetch(LINEAR_GRAPHQL, {
    method: 'POST',
    headers: {
      'Authorization': `Bearer ${apiKey}`,
      'Content-Type': 'application/json'
    },
    body: JSON.stringify({ query, variables })
  });

  if (!res.ok) {
    throw new Error(`Linear API HTTP ${res.status}: ${res.statusText}`);
  }

  const json = await res.json();

  if (json.errors?.length) {
    throw new Error(`Linear GraphQL: ${json.errors[0].message}`);
  }

  return json.data as T;
}
```

### LinearAdapter

```typescript
/**
 * Adapter Linear implementando ITaskManager.
 * Transporte padrão: Linear GraphQL API via fetch (TASK_MANAGER_TRANSPORT=api).
 * Transporte opcional: MCP Linear (TASK_MANAGER_TRANSPORT=mcp, quando servidor disponível).
 *
 * Formatação de conteúdo:
 * - Descrições e comentários: Markdown nativo (Linear suporta Markdown rico)
 */
class LinearAdapter implements ITaskManager {
  readonly provider: TaskManagerProvider = 'linear';
  readonly isConfigured: boolean;

  private apiKey: string;
  private teamId?: string;
  private useMcp: boolean;

  constructor(config: LinearAdapterConfig) {
    this.apiKey = config.apiKey;
    this.teamId = config.teamId;
    this.isConfigured = !!this.apiKey;
    this.useMcp = (process.env.TASK_MANAGER_TRANSPORT ?? 'api') === 'mcp';
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // HELPER PRIVADO
  // ═══════════════════════════════════════════════════════════════════════════

  private async gql<T>(query: string, variables?: Record<string, unknown>): Promise<T> {
    return linearGraphql<T>(this.apiKey, query, variables);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CRUD DE TASKS (ISSUES)
  // ═══════════════════════════════════════════════════════════════════════════

  async createTask(input: CreateTaskInput): Promise<TaskOutput> {
    const teamId = input.projectId ?? this.teamId;

    if (!teamId) {
      throw new Error('❌ LINEAR_TEAM_ID ou input.projectId obrigatório para criar issue');
    }

    if (this.useMcp) {
      const result = await mcp__claude_ai_Linear__save_issue({
        title: input.name,
        description: input.description,
        teamId,
        priority: this.mapPriorityToLinear(input.priority),
        dueDate: input.dueDate,
        assigneeId: input.assignees?.[0],
        labelIds: undefined
      });
      return this.normalizeIssue(JSON.parse(result.content[0].text));
    }

    const data = await this.gql<{ issueCreate: { issue: any } }>(
      `mutation IssueCreate($input: IssueCreateInput!) {
        issueCreate(input: $input) {
          success
          issue { ${ISSUE_FIELDS} }
        }
      }`,
      {
        input: {
          title: input.name,
          description: input.description,
          teamId,
          priority: this.mapPriorityToLinear(input.priority),
          dueDate: input.dueDate,
          assigneeId: input.assignees?.[0]
        }
      }
    );

    return this.normalizeIssue(data.issueCreate.issue);
  }

  async getTask(taskId: string): Promise<TaskOutput> {
    if (this.useMcp) {
      const result = await mcp__claude_ai_Linear__get_issue({ id: taskId });
      return this.normalizeIssue(JSON.parse(result.content[0].text));
    }

    const data = await this.gql<{ issue: any }>(
      `query Issue($id: String!) {
        issue(id: $id) { ${ISSUE_FIELDS} }
      }`,
      { id: taskId }
    );

    return this.normalizeIssue(data.issue);
  }

  async updateTask(taskId: string, updates: UpdateTaskInput): Promise<TaskOutput> {
    const patch: Record<string, unknown> = {};
    if (updates.name) patch.title = updates.name;
    if (updates.description !== undefined) patch.description = updates.description;
    if (updates.priority !== undefined) patch.priority = this.mapPriorityToLinear(updates.priority);
    if (updates.dueDate !== undefined) patch.dueDate = updates.dueDate;
    if (updates.assignees?.length) patch.assigneeId = updates.assignees[0];
    if (updates.status !== undefined) {
      // Status precisa ser resolvido para stateId — ver seção Status Mapping
      patch._statusLabel = updates.status; // tratado por updateStatus()
    }

    if (this.useMcp) {
      const result = await mcp__claude_ai_Linear__save_issue({ id: taskId, ...patch });
      return this.normalizeIssue(JSON.parse(result.content[0].text));
    }

    const data = await this.gql<{ issueUpdate: { issue: any } }>(
      `mutation IssueUpdate($id: String!, $input: IssueUpdateInput!) {
        issueUpdate(id: $id, input: $input) {
          success
          issue { ${ISSUE_FIELDS} }
        }
      }`,
      { id: taskId, input: patch }
    );

    return this.normalizeIssue(data.issueUpdate.issue);
  }

  async deleteTask(taskId: string): Promise<boolean> {
    // Linear arquiva em vez de deletar permanentemente
    try {
      if (this.useMcp) {
        await mcp__claude_ai_Linear__save_issue({ id: taskId, archived: true });
        return true;
      }

      const data = await this.gql<{ issueArchive: { success: boolean } }>(
        `mutation IssueArchive($id: String!) {
          issueArchive(id: $id) { success }
        }`,
        { id: taskId }
      );

      return data.issueArchive.success;
    } catch {
      return false;
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // SUBTASKS (SUB-ISSUES)
  // ═══════════════════════════════════════════════════════════════════════════

  async createSubtask(parentId: string, input: CreateTaskInput): Promise<TaskOutput> {
    const parent = await this.getTask(parentId);
    const teamId = parent.projectId ?? this.teamId;

    if (!teamId) {
      throw new Error('❌ Não foi possível determinar o teamId para a sub-issue');
    }

    if (this.useMcp) {
      const result = await mcp__claude_ai_Linear__save_issue({
        title: input.name,
        description: input.description,
        teamId,
        parentId,
        priority: this.mapPriorityToLinear(input.priority)
      });
      return this.normalizeIssue(JSON.parse(result.content[0].text));
    }

    const data = await this.gql<{ issueCreate: { issue: any } }>(
      `mutation IssueCreate($input: IssueCreateInput!) {
        issueCreate(input: $input) {
          success
          issue { ${ISSUE_FIELDS} }
        }
      }`,
      {
        input: {
          title: input.name,
          description: input.description,
          teamId,
          parentId,
          priority: this.mapPriorityToLinear(input.priority)
        }
      }
    );

    return this.normalizeIssue(data.issueCreate.issue);
  }

  async getSubtasks(parentId: string): Promise<TaskOutput[]> {
    if (this.useMcp) {
      const result = await mcp__claude_ai_Linear__list_issues({ parentId });
      return (JSON.parse(result.content[0].text).nodes ?? []).map((i: any) =>
        this.normalizeIssue(i)
      );
    }

    const data = await this.gql<{ issue: { children: { nodes: any[] } } }>(
      `query IssueChildren($id: String!) {
        issue(id: $id) {
          children { nodes { ${ISSUE_FIELDS} } }
        }
      }`,
      { id: parentId }
    );

    return (data.issue.children.nodes ?? []).map((i: any) => this.normalizeIssue(i));
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // COMENTÁRIOS
  // ═══════════════════════════════════════════════════════════════════════════

  async addComment(taskId: string, comment: string): Promise<CommentOutput> {
    if (this.useMcp) {
      const result = await mcp__claude_ai_Linear__save_comment({
        issueId: taskId,
        body: comment
      });
      const raw = JSON.parse(result.content[0].text);
      return this.normalizeComment(raw, comment);
    }

    const data = await this.gql<{ commentCreate: { comment: any } }>(
      `mutation CommentCreate($input: CommentCreateInput!) {
        commentCreate(input: $input) {
          success
          comment {
            id
            body
            createdAt
            user { id name email }
          }
        }
      }`,
      { input: { issueId: taskId, body: comment } }
    );

    return this.normalizeComment(data.commentCreate.comment, comment);
  }

  async getComments(taskId: string): Promise<CommentOutput[]> {
    const fields = 'id body createdAt user { id name email }';

    if (this.useMcp) {
      const result = await mcp__claude_ai_Linear__list_comments({ issueId: taskId });
      return (JSON.parse(result.content[0].text).nodes ?? []).map((c: any) =>
        this.normalizeComment(c, c.body)
      );
    }

    const data = await this.gql<{ issue: { comments: { nodes: any[] } } }>(
      `query IssueComments($id: String!) {
        issue(id: $id) {
          comments { nodes { ${fields} } }
        }
      }`,
      { id: taskId }
    );

    return (data.issue.comments.nodes ?? []).map((c: any) =>
      this.normalizeComment(c, c.body)
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // LEITURA COMPLETA · ANEXOS (SAC-116) — o executável é a fonte: linear.py
  // Cada método abaixo é o verbo homônimo de `tm.sh`; a prosa não reimplementa o cliente.
  // Toda conexão segue o cursor: issue.<conn>(first:50, after:$c){ nodes pageInfo{hasNextPage endCursor} }
  // ═══════════════════════════════════════════════════════════════════════════

  /** activity.list — Issue.history (IssueHistory), todas as páginas, cronológico, só pares from/to que mudaram. */
  async getActivity(taskId: string): Promise<ActivityEntry[]> {
    return tm('activity.list', taskId).activity;
  }

  /** hierarchy.context — subtask: issue.parent COMPLETO + parent.children (irmãs); mãe: issue.children recursivo. */
  async getHierarchyContext(taskId: string): Promise<HierarchyContext> {
    return tm('hierarchy.context', taskId);
  }

  /** attachment.list — refs inline no host de uploads + issue.attachments (Attachment = LINK no Linear). */
  async getAttachments(taskId: string): Promise<AttachmentListing> {
    return tm('attachment.list', taskId);
  }

  /** attachment.read — GET no host de uploads com Authorization; quarentena, teto, allowlist; DADO não confiável. */
  async readAttachment(taskId: string, ref: string): Promise<DownloadedAttachment> {
    return tm('attachment.read', taskId, ref);
  }

  /** inline.refs — URLs do host de uploads no markdown da descrição e dos comentários. */
  async getInlineRefs(taskId: string): Promise<InlineRef[]> {
    return tm('inline.refs', taskId).refs;
  }

  /** attachment.add — fileUpload → PUT na URL assinada → markdown com a assetUrl (comentário ou descrição). */
  async addAttachment(taskId: string, file: AttachmentInput): Promise<AttachmentOutput> {
    return tm('attachment.add', taskId, file.filename);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // STATUS
  // ═══════════════════════════════════════════════════════════════════════════

  async updateStatus(taskId: string, status: TaskStatus): Promise<TaskOutput> {
    // Linear status = WorkflowState, identificado por stateId dentro do team.
    // Para resolver stateId por nome, buscar estados do team primeiro.
    const issue = await this.getTask(taskId);
    const teamId = issue.projectId ?? this.teamId;

    if (!teamId) {
      throw new Error('❌ Não foi possível determinar o team para resolver stateId');
    }

    const stateId = await this.resolveStateId(teamId, status);

    if (this.useMcp) {
      const result = await mcp__claude_ai_Linear__save_issue({ id: taskId, stateId });
      return this.normalizeIssue(JSON.parse(result.content[0].text));
    }

    const data = await this.gql<{ issueUpdate: { issue: any } }>(
      `mutation IssueUpdate($id: String!, $input: IssueUpdateInput!) {
        issueUpdate(id: $id, input: $input) {
          success
          issue { ${ISSUE_FIELDS} }
        }
      }`,
      { id: taskId, input: { stateId } }
    );

    return this.normalizeIssue(data.issueUpdate.issue);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // BUSCA
  // ═══════════════════════════════════════════════════════════════════════════

  async searchTasks(query: SearchQuery): Promise<TaskOutput[]> {
    const filter: Record<string, unknown> = {};
    if (query.text) filter['title'] = { contains: query.text };
    if (query.projectId) filter['team'] = { id: { eq: query.projectId } };
    if (query.assignee) filter['assignee'] = { id: { eq: query.assignee } };
    if (query.status?.length) {
      filter['state'] = { type: { in: query.status.map(s => this.mapStatusToLinearType(s)) } };
    }

    if (this.useMcp) {
      const result = await mcp__claude_ai_Linear__list_issues({
        filter,
        first: query.limit ?? 50
      });
      return (JSON.parse(result.content[0].text).nodes ?? []).map((i: any) =>
        this.normalizeIssue(i)
      );
    }

    const data = await this.gql<{ issues: { nodes: any[] } }>(
      `query SearchIssues($filter: IssueFilter, $first: Int) {
        issues(filter: $filter, first: $first) {
          nodes { ${ISSUE_FIELDS} }
        }
      }`,
      { filter, first: query.limit ?? 50 }
    );

    return (data.issues.nodes ?? []).map((i: any) => this.normalizeIssue(i));
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // PROJETOS (TEAMS)
  // ═══════════════════════════════════════════════════════════════════════════

  async getProjectList(): Promise<ProjectOutput[]> {
    if (this.useMcp) {
      const result = await mcp__claude_ai_Linear__list_teams({});
      return (JSON.parse(result.content[0].text).nodes ?? []).map((t: any) =>
        this.normalizeTeam(t)
      );
    }

    const data = await this.gql<{ teams: { nodes: any[] } }>(
      `query Teams {
        teams {
          nodes { id name description key }
        }
      }`
    );

    return (data.teams.nodes ?? []).map((t: any) => this.normalizeTeam(t));
  }

  async getProject(projectId: string): Promise<ProjectOutput> {
    if (this.useMcp) {
      const result = await mcp__claude_ai_Linear__get_team({ id: projectId });
      return this.normalizeTeam(JSON.parse(result.content[0].text));
    }

    const data = await this.gql<{ team: any }>(
      `query Team($id: String!) {
        team(id: $id) { id name description key }
      }`,
      { id: projectId }
    );

    return this.normalizeTeam(data.team);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // VALIDAÇÃO
  // ═══════════════════════════════════════════════════════════════════════════

  validateTaskId(taskId: string): boolean {
    // Linear aceita dois formatos:
    // - Identifier: ABC-123 (team key + número)
    // - UUID: xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
    return (
      /^[A-Z]+-\d+$/.test(taskId) ||
      /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(taskId)
    );
  }

  getProviderFromTaskId(taskId: string): TaskManagerProvider | null {
    return this.validateTaskId(taskId) ? 'linear' : null;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // HELPERS PRIVADOS
  // ═══════════════════════════════════════════════════════════════════════════

  private normalizeIssue(raw: any): TaskOutput {
    return {
      id: raw.id,
      provider: 'linear',
      name: raw.title,
      description: raw.description ?? '',
      status: this.normalizeStatus(raw.state?.type),
      statusRaw: raw.state?.name,
      priority: this.normalizePriority(raw.priority),
      url: raw.url ?? `https://linear.app/issue/${raw.identifier ?? raw.id}`,
      createdAt: raw.createdAt ?? new Date().toISOString(),
      updatedAt: raw.updatedAt ?? new Date().toISOString(),
      dueDate: raw.dueDate ?? undefined,
      startDate: raw.startedAt ?? undefined,
      assignees: raw.assignee
        ? [{ id: raw.assignee.id, name: raw.assignee.name, email: raw.assignee.email }]
        : [],
      tags: (raw.labels?.nodes ?? []).map((l: any) => l.name),
      parent: raw.parent?.id,
      projectId: raw.team?.id,
      projectName: raw.team?.name
    };
  }

  private normalizeComment(raw: any, text: string): CommentOutput {
    return {
      id: raw.id ?? String(Date.now()),
      text,
      author: {
        id: raw.user?.id ?? 'unknown',
        name: raw.user?.name ?? 'Unknown'
      },
      createdAt: raw.createdAt ?? new Date().toISOString()
    };
  }

  private normalizeTeam(raw: any): ProjectOutput {
    return {
      id: raw.id,
      name: raw.name,
      description: raw.description,
      workspaceId: undefined
    };
  }

  private normalizeStatus(linearStateType?: string): TaskStatus {
    const statusMap: Record<string, TaskStatus> = {
      'triage': 'backlog',
      'backlog': 'backlog',
      'unstarted': 'todo',
      'started': 'in_progress',
      'completed': 'done',
      'cancelled': 'canceled'
    };
    return statusMap[linearStateType?.toLowerCase() ?? ''] ?? 'todo';
  }

  private mapStatusToLinearType(status: TaskStatus): string {
    const map: Record<TaskStatus, string> = {
      'backlog': 'backlog',
      'todo': 'unstarted',
      'in_progress': 'started',
      'review': 'started',
      'done': 'completed',
      'closed': 'completed',
      'canceled': 'cancelled'
    };
    return map[status] ?? 'unstarted';
  }

  /** Resolve o stateId de um WorkflowState pelo nome mapeado dentro do team. */
  private async resolveStateId(teamId: string, status: TaskStatus): Promise<string> {
    const linearType = this.mapStatusToLinearType(status);

    const data = await this.gql<{ workflowStates: { nodes: { id: string; type: string; name: string }[] } }>(
      `query WorkflowStates($teamId: String!) {
        workflowStates(filter: { team: { id: { eq: $teamId } } }) {
          nodes { id type name }
        }
      }`,
      { teamId }
    );

    const match = data.workflowStates.nodes.find(s => s.type === linearType);

    if (!match) {
      throw new Error(
        `❌ Nenhum WorkflowState do tipo "${linearType}" encontrado no team ${teamId}.\n` +
        `Estados disponíveis: ${data.workflowStates.nodes.map(s => `${s.name}(${s.type})`).join(', ')}`
      );
    }

    return match.id;
  }

  private normalizePriority(linearPriority?: number): TaskPriority | undefined {
    const map: Record<number, TaskPriority> = {
      1: 'urgent',
      2: 'high',
      3: 'normal',
      4: 'low'
    };
    return linearPriority !== undefined ? map[linearPriority] : undefined;
  }

  private mapPriorityToLinear(priority?: TaskPriority): number | undefined {
    if (!priority) return undefined;
    const map: Record<TaskPriority, number> = {
      'urgent': 1,
      'high': 2,
      'normal': 3,
      'low': 4
    };
    return map[priority];
  }
}
```

---

## 📊 Mapeamento de Campos

### Task Fields

| Interface | Linear GraphQL | Notas |
|-----------|----------------|-------|
| `name` | `title` | Direto |
| `description` | `description` | Markdown nativo |
| `status` | `state.type` | Mapeado por tipo |
| `statusRaw` | `state.name` | Nome exato do estado no team |
| `priority` | `priority` | Inteiro 0-4 |
| `storyPoints` | `estimate` | Inteiro na escala do team (`Team.issueEstimationType`) |
| `dueDate` | `dueDate` | ISO 8601 (date) |
| `startDate` | `startedAt` | ISO 8601 (datetime) |
| `assignees` | `assignee` | Apenas 1 por issue |
| `tags` | `labels.nodes[].name` | Array de strings |
| `projectId` | `team.id` | UUID do team |
| `parent` | `parent.id` | UUID da issue pai |

### Status Mapping

| Interface | Linear `state.type` |
|-----------|---------------------|
| `backlog` | `triage` / `backlog` |
| `todo` | `unstarted` |
| `in_progress` | `started` |
| `review` | `started` |
| `done` | `completed` |
| `closed` | `completed` |
| `canceled` | `cancelled` |

> Os estados do Linear são configuráveis por team. O campo `state.type` é o enum fixo usado para mapeamento; `state.name` é o label customizável exibido na UI.

### Priority Mapping

| Interface | Linear `priority` |
|-----------|-------------------|
| `urgent` | `1` |
| `high` | `2` |
| `normal` | `3` |
| `low` | `4` |
| _(sem prioridade)_ | `0` |

---

## 💬 Formatação de Conteúdo

Linear suporta **Markdown nativo** em descrições e comentários — use diretamente sem transformações.

```markdown
## Objetivo
Implementar funcionalidade X conforme spec.

## Critérios de Aceite
- [ ] Comportamento A funciona
- [ ] Cobertura de testes ≥ 80%

## Notas técnicas
> Atenção: quebra potencial de compatibilidade na API v2.
```

---

## ⚠️ Notas Operacionais

| Ponto | Detalhe |
|-------|---------|
| `LINEAR_TEAM_ID` | Obrigatório para `createTask` quando `input.projectId` não é fornecido |
| Status / stateId | Não há endpoint direto por nome; `resolveStateId` busca `workflowStates` do team. Cache esse resultado em sessões longas |
| 1 assignee por issue | Linear não suporta múltiplos assignees nativamente |
| Identificadores | Suporta UUID e identifier (`ABC-123`); ambos aceitos por `validateTaskId` |
| Archive vs Delete | `deleteTask` usa `issueArchive` — a issue permanece no histórico |
| Rate limit | Linear não publica limite fixo; adote backoff exponencial em bulk |
| GraphQL introspection | Explore em https://linear.app/graphql (requer autenticação) |

---

## ⚙️ Executável — `tm.sh` + `linear.py` (medição ao vivo de 2026-10-11)

Desde a SAC-65 (fatia 1) o adapter do Linear **executa**: `bash .claude/utils/task-manager/tm.sh <capability> [args]`
resolve o provider por `env-check.sh --provider` e entrega o verbo a [`linear.py`](./linear.py) (stdlib, urllib,
GraphQL). JSON em stdout, erro em stderr, rc 1 em erro do provedor, rc 2 em uso/configuração.
`tm.sh --capabilities` lista os verbos; a REGRA 104 cobra que essa lista e a declaração
([`linear.capabilities.tsv`](./linear.capabilities.tsv)) batam. O executável difere desta prosa em dois pontos,
declarados: `project.list` devolve **teams e projects** (a prosa acima lista só teams), e `--project` do
`item.create` é o **Project** do Linear (por nome ou id), não o team.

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
- MEDIDO AO VIVO 2026-10-11 project.list: `teams` + `projects` devolveram 1 team (SAC) e 6 projetos.
- MEDIDO AO VIVO 2026-10-11 project.read: por id de projeto devolve o Project com seus teams; pela key `SAC` devolve o team.
- Erro HTTP: chave inválida devolve **HTTP 401** e o executável sai rc 1 com a mensagem do Linear (a chave nunca é impressa).
- **Não exercitado:** `item.delete` — segue `unverified` e fora do executável. Arquivar é o `item.archive` (seção abaixo).

---

## 🗄️ Arquivar, desarquivar e listar: `item.archive`, `item.unarchive` e `item.list` (2026-11-08)

Nasceram do sinal da curadoria de 2026-11-07: o `issueCreate` recusou por "usage limit exceeded" com 275 issues não
arquivadas, e o arquivamento correu por script avulso, porque o `tm.sh` não tinha o verbo.

### `archiveTask(taskId, opts)` — `tm.sh item.archive <ID> [--dry-run]`

Chama `issueArchive(id:) { success }` e relê `archivedAt`.

- **Idempotente:** issue já arquivada volta rc 0 com `already_archived: true`, sem chamar a mutação. Um lote interrompido
  pode ser repetido.
- `--dry-run` lê a issue e devolve `would_archive: true`, sem escrever.
- `success: false`, ou `success: true` com `archivedAt` vazio na releitura, sai rc 1. Se só a releitura falhar, o retorno
  é rc 0 com `verified: false` e aviso em stderr.
- **Medição:** o verbo só rodou na bancada offline (`run_task_manager_linear_archive_selftests`) e por isso segue
  `unverified`. A mutação rodou no workspace real em 2026-11-07, por script avulso da curadoria (169 de 169, relato do
  sinal, não remedido aqui). Não medido ao vivo: `issue(id:)` achar issue arquivada, de que depende a idempotência; se
  não achar, a 2ª chamada sai rc 1 por issue não encontrada, sem escrever nada. Promover a `implemented` no primeiro
  arquivamento real relido.

### `unarchiveTask(taskId, opts)` — `tm.sh item.unarchive <ID> [--dry-run]`

Desfaz o `archiveTask`: chama `issueUnarchive(id:) { success }` e relê `archivedAt`, que tem de voltar vazio.

- **Idempotente:** issue fora do arquivo volta rc 0 sem chamar a mutação.
- `--dry-run` lê a issue e não escreve.
- **Medição:** medido ao vivo em 2026-12-03 (linha «MEDIDO AO VIVO 2026-12-03 item.unarchive» abaixo).

### `listTasks(filter)` — `tm.sh item.list [filtros]`

Filtros: `--state <nome>`, `--state-type <tipo,...>` (`triage`, `backlog`, `unstarted`, `started`, `completed`,
`canceled`; fora disso, rc 2), `--older-than-days N` (corte por `updatedAt`, declarado em `updated_before`), `--team KEY`,
`--include-archived`, `--limit N` (padrão 250). Segue o cursor até o limite; passou dele, `truncated: true` e aviso em stderr.

Medir antes de arquivar: `tm.sh item.list --state-type completed,canceled --older-than-days 30`, depois `item.archive` em cada id.

- MEDIDO AO VIVO 2026-11-08 item.list: `--state-type completed,canceled --include-archived --older-than-days 1 --limit 5` devolveu rc 0, 5 issues concluídas (SAC-297, SAC-296, SAC-295, SAC-294, SAC-291) com `archivedAt` preenchido e `truncated: true`. Só leitura, uma chamada. O `archivedAt` das 5 (2026-11-07 20:52) é posterior ao `updatedAt` delas: nessas 5, arquivar não atualizou o `updatedAt`. A 2ª página não foi exercitada ao vivo.
- MEDIDO AO VIVO 2026-11-08 estimate.points: issue de teste SAC-368, time em Fibonacci estendida: `5` e `21` gravaram e voltaram no próprio retorno; `4` recusado rc 2 pela escala, antes da mutação; `abc` rc 2; `--clear` zerou (estimate null). Só a escala `fibonacci` foi medida ao vivo; `tShirt`, `exponential` e `linear` vêm da documentação do produto.
- MEDIDO AO VIVO 2026-11-08 estimate.points_read: SAC-297 e SAC-368 devolveram `estimate` e a escala do time (`fibonacci`, `extended: true`, `allow_zero: false`, valores 1,2,3,5,8,13,21). O campo `estimate` também vem em `item.read` e `item.list`, com `startedAt`, `completedAt`, `canceledAt` e `dueDate` (e `labels`, `parent`, `priority`, só no list).
- MEDIDO AO VIVO 2026-11-09 due_date.set com autor: `--set-by` numa issue de teste gravou a data, releu e deixou comentário com quem fixou; `--clear --set-by` removeu e comentou. Sem `--set-by`, rc 2 antes da rede. Em issue arquivada (SAC-368) o prazo grava e o `commentCreate` devolve `Entity not found`; o verbo sai rc 1 dizendo que o prazo já foi gravado.
- MEDIDO AO VIVO 2026-11-09 atraso de leitura: ao aplicar 40 estimativas, 3 leituras feitas logo após `issueUpdate` (SAC-103, SAC-140, SAC-156) devolveram o valor velho, e o `item.list` seguinte devolveu o novo. A releitura agora repete com pausas de até 3 s.
- MEDIDO AO VIVO 2026-11-09 releitura: depois de `estimate.points` e `due_date.set` o executável faz leitura separada da issue (antes confiava no retorno da mutação); exercitado na SAC-368, arquivada.
- MEDIDO AO VIVO 2026-11-08 due_date.set: SAC-368: `2026-11-30` gravou e voltou igual; `2026-02-30` e `30/11` recusados rc 2 sem rede; `--clear` zerou.
- MEDIDO AO VIVO 2026-11-08 item.archive: SAC-368 arquivada, `verified: true`, `archivedAt` relido; a 2ª chamada devolveu `already_archived` sem repetir a mutação.
- MEDIDO AO VIVO 2026-12-03 item.unarchive: SAC-707 (épico arquivado por engano num lote de limpeza) desarquivado, `verified: true`, `archivedAt` relido vazio.

---

## 📖 Leitura completa, atividade, hierarquia e anexos (SAC-116, 2026-10-12)

`tm.sh item.read <ID>` é a **leitura completa** (comentários paginados, atividade, hierarquia, anexos, refs
inline; `--lean` = enxuta). Primárias, medição ao vivo (com o sha256 do round-trip) e a postura de segurança
(quarentena, teto, allowlist de mime, chave só no host de uploads, conteúdo como DADO não confiável, imagem
pelo Read do caminho): [`linear-leitura-completa.md`](linear-leitura-completa.md).

---

## 🧪 Exemplos de Uso

```typescript
// Via Factory (TASK_MANAGER_PROVIDER=linear)
const tm = getTaskManager();

// Criar issue
const issue = await tm.createTask({
  name: 'Nova Feature',
  description: '## Objetivo\nImplementar funcionalidade X',
  priority: 'high'
});

// Criar sub-issue
const subIssue = await tm.createSubtask(issue.id, {
  name: 'Fase 1: Setup'
});

// Atualizar status
await tm.updateStatus(subIssue.id, 'in_progress');

// Adicionar comentário Markdown
await tm.addComment(issue.id, [
  `## Progresso — ${new Date().toISOString()}`,
  '',
  '- [x] Estrutura inicial criada',
  '- [ ] Testes unitários'
].join('\n'));

// Buscar issues abertas do team
const open = await tm.searchTasks({
  projectId: 'team-uuid-aqui',
  status: ['todo', 'in_progress'],
  limit: 20
});
```

---

## 📚 Referências

- [Linear API Docs](https://developers.linear.app/docs)
- [Linear GraphQL Explorer](https://linear.app/graphql)
- [Interface ITaskManager](../interface.md)
- [Types](../types.md)
- [Factory](../factory.md)
- [SDAAL — Padrão-pai](../../../../docs/knowledge-base/concepts/specification-driven-ai-abstraction-layer.md)

---

**Versão**: 2.0.0
**Atualizado em**: 2026-10-11
