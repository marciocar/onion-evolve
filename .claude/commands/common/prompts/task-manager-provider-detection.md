# 🚨 Detecção de Provedor — Task Manager (PASSO 0 OBRIGATÓRIO)

> Fragmento canônico de detecção de provedor reutilizado por comandos que operam
> com tasks. Citar como `common:prompts:task-manager-provider-detection`.
> A lógica de detecção/parsing vive no adapter: [`.claude/utils/task-manager/detector.md`](../../../utils/task-manager/detector.md).

**⚠️ CRÍTICO — EXECUTAR ANTES DE QUALQUER OUTRA AÇÃO. NUNCA assumir o provedor.**

1. **Obter o provider sem ler o `.env`**: `bash .claude/utils/task-manager/env-check.sh --provider` (e `--check` para a
   presença das chaves) — **nunca** abrir o `.env` com a ferramenta de leitura de arquivo, que entrega os segredos ao modelo. Extrair `TASK_MANAGER_PROVIDER`
   (valores: `jira` | `clickup` | `asana` | `linear` | `zoho` | `kg` | `none`). A resposta `ilegivel` (rc 4) quer dizer que o
   `.env` existe e não pôde ser lido, em geral por sandbox: avise, **não** trate como ausente nem assuma `none`. A resposta
   `worktree-sem-env` (rc 5) quer dizer que você está numa worktree e o `.env` mora no checkout principal: rode com `--env`. Provider sem executável no `tm.sh` (jira, asana, zoho) lê só o AMBIENTE: confira com
   `env-check.sh --env-only --check <p>` (rc 6 se faltar no ambiente; o `.env` não é consultado), porque o `--check`
   comum cai no arquivo e daria ✅ com o adapter cego.
2. **Validar a variável obrigatória do provedor ativo:**

   | Provedor | Variável obrigatória | Adapter (transporte: REST API default; MCP opcional) |
   |----------|----------------------|----------------------------|
   | `jira` | `JIRA_HOST`, `JIRA_EMAIL`, `JIRA_API_TOKEN` | `.claude/utils/task-manager/adapters/jira.md` |
   | `clickup` | `CLICKUP_API_TOKEN` | `.claude/utils/task-manager/adapters/clickup.md` |
   | `asana` | `ASANA_ACCESS_TOKEN` | `.claude/utils/task-manager/adapters/asana.md` |
   | `linear` | `LINEAR_API_KEY` | `.claude/utils/task-manager/adapters/linear.md` |
   | `zoho` | `ZOHO_CLIENT_ID`, `ZOHO_CLIENT_SECRET`, `ZOHO_PORTAL_ID` | `.claude/utils/task-manager/adapters/zoho.md` |
   | `none` / ausente | — | modo offline (sessões locais em `.claude/sessions/`) |

3. **(Quando o comando recebe um `task-id`)** Validar compatibilidade do task-id
   com o provedor ativo via `detectProviderFromTaskId` / `validateProviderMatch` —
   se houver incompatibilidade, avisar o usuário antes de prosseguir.
4. **Fallback gracioso:** se a variável obrigatória faltar, avisar em pt-BR qual
   variável está ausente, sugerir `/meta:setup-integration` e seguir em **modo offline**
   (usar apenas o contexto local da sessão, sem chamadas de API). Não inventar
   valores nem assumir outro provedor.

> Detalhes de detecção, parsing do `.env` e validação de ID:
> [`.claude/utils/task-manager/detector.md`](../../../utils/task-manager/detector.md).
