# Task Manager Abstraction Layer

> **Esta camada é uma instância concreta do padrão SDAAL (Specification-Driven AI Abstraction Layer).**
> Consulte o padrão-pai em [`docs/knowledge-base/concepts/specification-driven-ai-abstraction-layer.md`](../../../docs/knowledge-base/concepts/specification-driven-ai-abstraction-layer.md) para entender os princípios de design, terminologia e diretrizes de extensão que regem esta implementação.

## Propósito

Camada de abstração que permite trocar o gerenciador de tarefas (ClickUp, Asana, Jira, Linear) sem modificar os comandos do Sistema Onion.

## Transporte: API-first, MCP opcional

Cada adapter usa a **REST API do provider como transporte padrão e preferencial**. O MCP é uma alternativa opcional, ativada explicitamente via variável de ambiente:

```bash
TASK_MANAGER_TRANSPORT=api   # padrão — REST API direta
TASK_MANAGER_TRANSPORT=mcp   # opcional — usa servidor MCP do provider quando disponível;
                              # se o provider não tiver MCP, cai automaticamente para API
```

Não existem wrappers MCP por provider. Cada adapter documenta as duas vias (API default; MCP opcional) de forma uniforme na sua própria documentação.

---

## Estrutura

```
task-manager/
├── README.md          # Este arquivo
├── interface.md       # Interface ITaskManager + vocabulário de capacidades (lido por máquina)
├── types.md           # Tipos compartilhados
├── detector.md        # Detecção de provedor
├── factory.md         # Factory para adapters
├── tm.sh              # EXECUTÁVEL: tm.sh <capability> [args] → adapter executável do provider ativo (JSON)
├── quota-fallback.py  # Queda para o kg local quando o provider recusa por cota, e o `tm.sh sync`
├── card-node.py       # Todo card tem nó no grafo: cria, fecha, mede e importa os antigos
├── velocity-meter.py  # Planejado × executado por categoria e data proposta com faixa (só leitura, sobre o tm.sh)
└── adapters/
    ├── clickup.md     # Adapter ClickUp
    ├── asana.md       # Adapter Asana
    ├── jira.md        # Adapter Jira
    ├── linear.md      # Adapter Linear (API-first; MCP opcional)
    ├── linear.py      # Adapter EXECUTÁVEL do Linear (stdlib, GraphQL) — chamado pelo tm.sh
    ├── clickup.py     # Adapter EXECUTÁVEL do ClickUp (stdlib, REST v2) — chamado pelo tm.sh (2026-11-06)
    ├── zoho.md        # Adapter Zoho Projects (API V3 apenas — sem MCP nativo)
    ├── kg.md          # Adapter kg: a FONTE das tarefas no grafo (local, sem rede; SAC-853)
    ├── kg.py          # Adapter EXECUTÁVEL do kg (kg_store da kg-ssot: vendor, ou o tools/ do repo dela; + PyYAML) — chamado pelo tm.sh
    └── <p>.capabilities.tsv  # O que cada adapter implementa, não implementa e ninguém verificou, com fonte
```

Antes de chamar uma capacidade **opcional** (anexo, iteração, vínculo, lote, `searchPage`…), consulte
a declaração do adapter ativo: `not_implemented` não se emula em silêncio no comando. O formato está em
[`interface.md`](interface.md) §Capacidades, e o lint (REGRA 103) cobra que toda declaração esteja
completa e com fonte.

## Uso Rápido

### 1. Configurar provedor e transporte

No `.env`:
```bash
# Provider ativo (obrigatório)
TASK_MANAGER_PROVIDER=clickup   # clickup | asana | jira | linear | zoho | kg | none

# Transporte (opcional — default: api)
TASK_MANAGER_TRANSPORT=api      # api (default) | mcp
```

### 2. Usar nos comandos

```typescript
// Importar factory
import { getTaskManager } from '.claude/utils/task-manager/factory';

// Obter adapter configurado (respeita TASK_MANAGER_PROVIDER e TASK_MANAGER_TRANSPORT)
const taskManager = getTaskManager();

// Usar interface comum — independente de provider ou transporte
const task = await taskManager.createTask({
  name: 'Minha Task',
  description: 'Descrição da task'
});
```

## Provedores Suportados

| Provedor | Status | Transporte padrão | MCP disponível |
|----------|--------|--------------------|----------------|
| ClickUp | Completo | REST API | Sim (opcional via `TASK_MANAGER_TRANSPORT=mcp`) |
| Asana | Completo | REST API | Sim (opcional via `TASK_MANAGER_TRANSPORT=mcp`) |
| Jira | Completo | REST API v3 (Cloud) / v2 (Server/DC) | Sim (opcional via `TASK_MANAGER_TRANSPORT=mcp`) |
| Linear | Completo | GraphQL API | Sim (opcional via `TASK_MANAGER_TRANSPORT=mcp`) |
| None | Funcional | — (modo offline) | — |

## Fluxo de Execução

```
Comando Onion
     │
     ▼
┌─────────────┐
│   Factory   │ → TASK_MANAGER_PROVIDER + TASK_MANAGER_TRANSPORT
└─────────────┘
     │
     ▼
┌─────────────┐
│  Adapter    │ → ClickUp | Asana | Jira | Linear | None
└─────────────┘
     │
     ▼
┌──────────────────────────────────┐
│  Transporte                      │
│  • api  (default) → REST API     │
│  • mcp  (opcional) → MCP server  │
│    (fallback para API se indis.) │
└──────────────────────────────────┘
     │
     ▼
  Operação executada
```

## Buscar antes de abrir card (portão do `item.create`)

Palavra do maestro em 2026-12-14: antes de abrir um card, ver o que já existe nos cards e nos grafos, «não pode ficar
só na memoria». O `tm.sh` passa todo `item.create` pelo `create-search-gate.py` (SAC-1233):

| Chamada | O que acontece |
|---|---|
| sem `--related` e sem `--no-match` | busca com os termos do título nos cards (`search.query` do executável, um termo por vez, com placar) e nos grafos (`kg-corpus-grep --json`); grava o recibo; **rc 1 sempre**, com os candidatos ou pedindo o `--no-match` |
| `--related <id,id>` | cria e grava «Relacionados (busca antes de abrir): …» no corpo |
| `--no-match "<termos>"` | com o recibo da busca deste título (24 h), cria e grava «Busca antes de abrir: …» e os candidatos descartados; sem recibo, busca agora e recusa se houver candidato |
| busca falhou (rede, timeout, rc, `--capabilities` quebrado, resposta `truncated` antes de encher o `--limit`, grafo listado e não lido) | **rc 2**, LACUNA no stderr, nada criado: falha fechada, porque «não consegui buscar» não é «não achei» |

- **Por que no `tm.sh` e não num hook:** o dispatcher é o ponto que todo chamador atravessa (sessão, script, comando)
  em todo provedor com executável; um hook PreToolUse só veria o Bash do modelo.
- **Lacunas declaradas, que não bloqueiam:** executável sem `search.query` (só os grafos), repo sem `.kg.yaml` de
  conhecimento (só vendor, fixture ou material, o mesmo filtro do `kg-corpus-grep`), instalação sem o
  `kg-corpus-grep.sh` (só os cards) e termo comum que enche os 25 resultados pedidos (só os 25 primeiros vistos). A lacuna vai no stderr e no corpo do card.
- **Fora do portão:** `hierarchy.subtask_create` (a mãe é a relação); provedor `none` e provedor sem executável (o
  `tm.sh` sai rc 2 antes, nada é criado).
- **O recibo vale uma criação, neste repo:** a chave é provedor + raiz do repo buscado + título, para o recibo de um
  repo não liberar o `--no-match` em outro (o estado mora em `~/.local/state`). Os grafos se buscam da raiz do repo,
  também quando o `tm.sh` roda de uma subpasta. O `--no-match` consome o recibo ao criar; repetir o mesmo comando busca de novo e acha o
  card que acabou de nascer. `--title` ou `--description` repetidos e `--title=valor` saem rc 2 (o executável ficaria
  com o último valor e a busca com outro).
- **O `--related` é declaração, não verificação:** o id passa pela forma, não pela existência; a prova é a linha no
  corpo, auditável. Conferir que o id existe é passo seguinte.
- **Custo:** uma chamada de `search.query` por termo (até 5). No Linear, ~1 s cada; no ClickUp, cada chamada varre a
  lista inteira (o endpoint não filtra texto), e num workspace grande o teto de 30 s ou o teto de páginas do executável (`truncated` com menos de 25 achados) pode
  vencer: aí sai rc 2, lacuna. Em todo provedor, cada termo traz até 25 cards: termo muito comum pode deixar o
  duplicado fora dos 25 (lacuna declarada).
- **Placar:** o termo casa no início de palavra; com 1 ou 2 termos no título basta 1 casado, com 3 ou mais pedem-se 2.
  Título sem palavra de 4+ letras fora das vazias sai rc 2 até com `--no-match`: reescreva o título ou use `--related`.
- **O rc 1 do `item.create` pode ser a recusa do portão:** diferencie pelo campo `gate` do JSON (`create-search`,
  `create-origin`, `create-brake` ou `create-replaces`).
- **Origem e freio de entrada (SAC-1295):** `--origin pedido|achado|ideia|subtarefa` é obrigatória (vai no corpo como
  «Origem: <x>»). Com o saldo de 7 dias positivo (`backlog-balance.py`, cache de 1 h), card `[core]` sem `--parent`,
  no Backlog, de `achado`/`ideia` e prioridade ausente, 0, 3 ou 4 sai rc 1 (`create-brake`), salvo `--replaces <id>`
  (gravado no corpo como «Substitui») ou prioridade 1/2. Saldo que não se mede é lacuna rc 2; executável sem
  `item.list` declara a lacuna e não freia. Repo com `all` em `ops/backlog-brake-owners.txt` (core-only) (SAC-1655) estende o freio a
  todo dono, e nele o `--replaces` confere o trocado (recusa: `create-replaces`) e o fecha depois que o novo nasce;
  fechamento que falha sai rc 4, com o card novo criado. `backlog-balance.py daily` dá o recorte por dia. Doutrina: `docs/knowledge-base/concepts/backlog-inflow-brake.md`.
- **Limite:** a busca é por termo, não semântica. Relacionado que não divide palavra com o título não aparece
  (medido: o SAC-767 para o título do SAC-1231). O mercado (Linear, GitHub) sugere por embeddings e não bloqueia;
  o bloqueio com escape declarado é escolha nossa, porque o chamador é agente e o conselho falhou.
- **Bancada:** `.claude/validation/task-manager-create-search-bench.py` (família `run_task_manager_create_search_selftests`):
  61 casos e 145 mutantes (os da origem, do freio, do saldo e da troca inclusos), cada mutante revertendo uma cura. Sem caso: a falha com rc diferente de zero do
  `kg-corpus-grep` (a bancada prova o «zero grafos lidos»); fora de git, o recibo vale só para o mesmo diretório.

## Teto do provider: grava local e sincroniza depois (`tm.sh sync`)

O plano grátis do Linear para em 250 issues ativas e recusa criar com «usage limit exceeded». Desde o SAC-1294
(2026-12-16) isso não para o trabalho: o `tm.sh` passa o Linear pelo `quota-fallback.py`.

| Situação | O que acontece |
|---|---|
| `item.create`, `hierarchy.subtask_create` ou `comment.add` recusado **por cota** | grava pelo adapter `kg` local, **rc 0**, «gravado local, aguardando sync» no stderr, JSON com o id `KG-<n>`, `"local": true` e `"pending_sync": true` |
| qualquer outro erro (rede, chave, uso, limite de requisições) | falha como antes; nada se grava local |
| o repo não tem o `kg_store` (nem em `vendor/kg-ssot/tools`, nem no `tools/` do repo da própria kg-ssot) | **rc 2**, o que falta e o que fazer, e «NÃO foi gravado em lugar nenhum» |
| o local também não grava (sem PyYAML, pasta sem escrita) | rc da recusa e «NÃO foi gravado em lugar nenhum»; se o card entrou e só o registro de entrega falhou, rc 0, o id `KG-<n>` e «não repita a criação» |
| registro de entrega ilegível | os comandos que o leem falham e dizem o arquivo a consertar |
| id `KG-<n>` ou `KG-<origem>-<n>` num verbo | pendente: opera no card local; já enviado: vira o id remoto, e o stderr manda **citar o id remoto** daqui em diante |
| `item.read` e `hierarchy.subtask_list` da mãe remota | as subtarefas locais pendentes entram na lista, marcadas `"local": true` |
| `tm.sh sync --dry-run` | lista os pendentes, com o título |
| `tm.sh sync` | sobe na ordem em que nasceram, com a mãe e os relacionados já no id remoto; rc 0 tudo subiu, **rc 1** algum item falhou e segue pendente (ou o provider recusou uma relação, que fica em `links_failed` com o motivo), **rc 3** ficou pendência para retentar: cota, ou falha transitória de relação (rede, tempo, 5xx, 429), dita em `stopped` |

- **Onde:** `~/.local/state/onion/tm-local/<repo>-<hash>/` (pasta 0700, fora do repo), um armazém por repositório, comum
  às worktrees dele. `TM_LOCAL_ROOT` troca o caminho. Não é o `KG_TASKS_ROOT`, que é a fonte do provider `kg`.
- **Não duplica:** o uuid do envio se grava antes da chamada e vai como id da issue ou do comentário. Queda entre criar e
  marcar: o `sync` seguinte procura o uuid no Linear, sobe só os campos (título, descrição, estado) editados
  no local desde o envio e então marca. O portão «buscar antes de abrir» também vê os pendentes.
- **Mesmo campo editado nos dois lados:** vence o local. Antes, o valor do Linear é guardado num arquivo 0600 em
  `overwritten/`, e o stderr e o `conflicts` do JSON dizem o campo, o id e o caminho. Sem conseguir guardar, não
  sobrescreve: o card segue pendente, rc 1. O responsável é a exceção: vence o do Linear ([`people.md`](people.md#pessoas)).
- **A origem no id (KG-62, 2026-12-18):** cada máquina tem o próprio armazém, e um `KG-1` da VPS e um `KG-1` do
  notebook eram cards diferentes com o mesmo nome. O card local nasce `KG-<origem>-<n>` (`KG-vps-3`, `KG-nb-3`). A
  origem é um rótulo curto (2 a 8 letras minúsculas), nunca endereço nem hostname, lido de `TM_LOCAL_ORIGIN` ou do
  arquivo `${XDG_STATE_HOME:-~/.local/state}/onion/tm-local/origin` (com `TM_LOCAL_ROOT` definido, o `origin` da pasta-mãe dele), gravado uma vez por quem opera a máquina (passo de rollout:
  `printf 'vps\n'` na VPS, `printf 'nb\n'` no notebook). Sem rótulo, ou com rótulo inválido, o card nasce `KG-<n>`
  como antes, com aviso: o fallback nunca perde card por configuração. O card antigo `KG-<n>` segue lido por `KG-<n>`
  e também por `KG-<origem>-<n>` (alias na leitura; nada é renomeado no disco), e o `sync` troca as duas formas pelo id
  remoto. O provider `kg` puro segue `KG-<n>`.
- **Dependência (SAC-1692):** «A depende de B» se grava só por `tm.sh link.create A B --type blocked_by` (ou, do outro
  lado, `B A --type blocks`): a relação vai ao provider e o nó de A ganha a aresta `DEPENDS_ON`. O `item.read` completo do
  `linear` e do `kg` devolve `dependencies: {depends_on, needed_by, recorded}`, com a que ainda espera o `sync`;
  `recorded: true` é há relação gravada; `false`, li tudo e ninguém registrou (nunca «não depende de nada»); `null`, não achei e a
  leitura não foi completa. Limite: relação removida no provider não tira a aresta `DEPENDS_ON` do nó; quem quer saber a
  dependência lê a relação (`dependencies`), não a aresta.
- **Card da sessão (SAC-1692):** o `status.transition` declara no `work_now.py` o card que a sessão pôs em andamento, e o tira
  quando ele fecha ou volta à fila; `work_now.py set|clear|list` faz o mesmo à mão. Limite: só se declara ref
  da forma `SAC-12`, `KG-12` ou `KG-vps-12`; o id nativo do ClickUp (`86adfe9eb`) não se declara.
- **Done não pula o ciclo (SAC-1733):** em todo provider com executável, `tm.sh status.transition <CARD> Done` com o ciclo do
  `/engineer:cycle` aberto sai rc 1, com o card intocado, a etapa devida e o comando dela. Estado do ciclo que não se lê sai rc 2
  («não medido») e diz o que fazer; link quebrado no caminho do estado e registro de entrega cortado também. O ciclo que não vai
  ser cumprido se encerra com `engineer-cycle.sh close <CARD> --reason "<motivo>"`, que comenta no card o que faltou. Passam como antes: card sem ciclo, ciclo fechado, repo sem o `engineer-cycle.sh`, estado
  intermediário e cancelamento. O Done do próprio `advance <CARD> done` passa pelo sinal `TM_CYCLE_ADVANCE`, que é conveniência, não
  fronteira de segurança. Card que nasceu local responde pelos dois ids (`KG-vps-3` e `SAC-70`). **Vale o ciclo do repo da pasta
  atual** (fora de um repo, o do `tm.sh`), com dois efeitos: um falso bloqueio, se o armazém em uso é de outra casa e o repo daqui
  tem ciclo aberto de um card com o mesmo id (`KG-3` existe em mais de um armazém), e uma passagem, se o `tm.sh` é chamado da pasta
  de outra casa, que não tem o ciclo. Rode da pasta da casa do card. Outros limites: com ciclo aberto, nome de
  estado intermediário que o `tm.sh` não conhece também recusa; o UUID do Linear e o outro id do ClickUp não se ligam ao ciclo
  aberto sob o id legível; o `sync` e o adapter chamado direto não passam pela trava.
- **Relações (KG-63, 2026-12-18):** `tm.sh link.create <de> <para> [--type relates|blocks|blocked_by|duplicates]`. No
  `kg`, a relação fica em `x_task.relations` do card de origem; o `item.read` devolve `relations` e `inverseRelations`, e
  o `item.list` devolve `relations`. O `--related` do `item.create` grava a relação `relates` além do texto no corpo
  (nos providers com o verbo: `kg` e `linear`). Com card local de um dos lados, a relação fica no armazém local e o
  `sync` a leva depois dos cards, mesmo quando a cota parou os cards (relação não conta na cota de issues), sem
  duplicar. Relação que o provider recusa (verbo ausente, issue de destino inexistente, como um `--related`
  com id errado) não prende o card: fica em `links_failed` no registro de entrega, com aviso e a cura à mão
  (`tm.sh link.create`), e o sync segue com rc 1. Falha **transitória** (rede, tempo, 5xx, 429, limite de taxa) não
  entra em `links_failed`: a relação segue pendente, volta no próximo sync, e este sai rc 3 com `stopped: "transient"`.
  A retentativa tem teto: na 5ª falha transitória seguida da mesma relação (`TM_LINK_RETRIES` troca o número), ela
  vai para `links_failed` com o motivo. A falha real vence a pendência: com um card que não subiu ou uma relação
  recusada no mesmo sync, a saída diz as duas e o rc é 1. O limite de taxa se reconhece pelo código `RATELIMITED` ou
  por uma mensagem que COMEÇA com «rate limit»; uma recusa de validação que só cita «limit» é recusa. LIMITE da âncora:
  sem o código `RATELIMITED`, frases como «Your request was rate limited» ou «API rate limit exceeded» deixam de ser
  transitórias e viram recusa (rc 1, em `links_failed`). O `TM_LINK_RETRIES` inválido (0, não inteiro, vazio) para o
  `sync` com rc 2 antes de qualquer envio, quando há o que enviar; o `sync --dry-run` e o sync com a fila vazia não o
  leem. **Mudança de rc:** com cota e falha real no mesmo sync o rc agora é 1, não
  3; quem retentava por rc 3 não retenta a cota nesse caso (leia `stopped` no JSON, que segue `"quota"`).
  A `relates` é simétrica: `B relates A` já gravada vale como `A relates B` (no `kg` e no Linear), sem segunda. O id de
  fora é maiúsculo (`SAC-12`); `sac-12` é recusado. No Linear, o `link.create` usa `issueRelationCreate` e relê as relações antes de criar; o caminho real
  ainda NÃO foi medido com a chave (só contra o GraphQL falso da bancada); o mesmo vale para a leitura de
  `inverseRelations`, que faz a `relates` simétrica não duplicar no Linear.
- **Depois do sync, cite o id remoto:** o id local passa a ser só caminho de volta; em commit, PR, card e mensagem a
  outra sessão vale o `SAC-<n>`.
- **Limite nomeado (próxima fatia):** o card local de uma máquina não é legível pela outra; a cura provável é subir ao
  provider antes de despachar, ou ler o armazém da outra pelo bridge.
- **Nada agenda o `sync`:** a sessão ou a batida da batuta o chama, depois de arquivar cards fechados.
- **Limites:** só o Linear (o único com a recusa medida); `item.list` e `search.query` não mostram os pendentes; o
  comentário sobe com a hora do `sync`; o comentário pendente num card remoto não aparece no `item.read` dele; todo
  `KG-<n>` já enviado que o texto cite, mesmo como exemplo, é trocado pelo id remoto, e o ainda não enviado sobe com o
  id local; mover ou renomear o repositório troca o `<hash>` e deixa os pendentes na pasta antiga (aponte o
  `TM_LOCAL_ROOT` para ela); a proteção de leitura é a da pasta 0700, não a de cada arquivo; nenhum backup cobre a pasta.
  Se o Linear reescreveu o markdown ou o time tem outro estado inicial que não Backlog, um conflito falso gera aviso e
  cópia guardada, nunca perda. Edição feita no Linear entre a leitura e o envio do mesmo `sync` não é vista. Valor do
  Linear igual a um já enviado ou já guardado não conta como edição. O aviso de conflito sai uma vez por valor
  guardado, na rodada que guardou a cópia; se o envio falhou nela, a rodada posterior que de fato sobrescreve não repete
  esse aviso nem lista esse campo em `conflicts` (sem outro conflito nem falha, sai rc 0 com `conflicts` vazio). Morte entre
  gravar o card e renomear o registro de entrega perde o `--team` (e o `--state` que o kg não conhece) sem aviso. Toda
  mensagem que comece com «usage limit exceeded» cai para o local, mesmo que fale em requisições.
  A recusa do id repetido vem do schema público do Linear e não foi medida ao vivo.
- **Bancada:** `.claude/validation/task-manager-quota-fallback-bench.py` (família
  `run_task_manager_quota_fallback_selftests`), contra um Linear falso com teto; `--demo` mostra uma execução inteira.

## Todo card tem nó no grafo (`card-node.py`)

Palavra do maestro em 2026-12-14: «temos que rumar para isso, todo card tem que ter grafo». Desde o SAC-1244 o `tm.sh`
cria o nó junto com o card, sem passo a mais.

| Situação | O que acontece |
|---|---|
| `item.create`, `hierarchy.subtask_create` | o card nasce com nó próprio e arestas para o `--related` e a mãe; o JSON traz `"node"` |
| `--node <arquivo.kg.yaml#ID>` | confere que o nó existe, liga o card a ele e cita o nó no corpo; aceita também o nome curto do grafo |
| nó que não existe, ou armazém que não abre | **rc 1**, com a cura; nada é criado |
| o card foi criado e o nó falhou | **rc 0** com aviso, porque repetir duplicaria o card; cura: `card-node.py ensure <ID>` |
| instalação sem a kg-ssot | o card nasce, e a falta do nó sai como lacuna declarada |
| `status.transition` | fecha, cancela ou reabre o nó (Done com o ciclo da casa aberto recusa antes: SAC-1733) |
| card gravado local por cota | o grafo do `KG-<n>` recebe as arestas; o `tm.sh sync` as leva ao id remoto |

- **Onde:** `~/.local/state/onion/card-nodes/<repo>-<hash>/store/<card>/card.kg.yaml` (pasta 0700, arquivo 0600), um
  armazém por card: num armazém só, cada gravação conferia todos os outros grafos e o custo crescia com o acervo (+0,43 s
  com ~280 nós); hoje fica entre 30 e 60 ms com 1 ou 560 nós (medido em 2026-12-17). Fica fora do repo porque ele é
  público e o título de um card pode trazer nome de cliente. `TM_CARD_NODES_ROOT` troca o caminho. Ressalva: onde a
  pasta de estado tem ACL padrão, ela vence o umask e `store/` nasce 0755; a barreira é a raiz `<repo>-<hash>/`, que o
  código força a 0700.
- **Medir:** `python3 -I -B .claude/utils/task-manager/card-node.py measure [--json]`. O pulso da batuta mostra a mesma linha, uma vez por hora. «Aberto» é
  o card do provider em `triage`, `backlog`, `unstarted` ou `started`, mais o card local à espera do sync. «Com nó» soma
  o nó próprio (o card local já é um grafo) e o id citado em `.kg.yaml` rastreado do repo, fora de fixture, vendor da
  kg-ssot e material didático (`kg-fixture-paths.sh --filter-knowledge`); a aresta para fora só se mede no nó próprio.
  Leitura que falha diz NÃO MEDI, e o provider se lê onde o `tm.sh` lê (numa worktree, o arquivo de ambiente da árvore
  principal).
- **Catraca:** o número de abertos sem nó só pode cair. Subiu, a linha diz «CATRACA SUBIU»; nada bloqueia.
- **Card fechado pelo merge do PR** não passa pelo `tm.sh`: o medidor o conta como divergente, e
  `card-node.py reconcile --apply` alinha.
- **Cards antigos:** `card-node.py import-triage <tsv>` mostra o plano sem gravar; só `--apply` grava. Título e motivo da
  triagem nunca saem na tela.
- **Busca antes de abrir:** o `create-search-gate.py` lê também os nós de card, pelo título e pelo vizinho.
- **Limites:** os nós ficam só nesta máquina, sem backup e fora do `kg-corpus-grep`; o id de card do `--related` não é
  conferido no provider; título mudado depois não chega ao nó; `item.create` sem `--title` nem chega ao nó.
- **Bancada:** `.claude/validation/task-manager-card-node-bench.py` (família `run_task_manager_card_node_selftests`),
  com provider falso. Toda bancada que passa pelo `tm.sh` aponta `TM_CARD_NODES_ROOT` (ou `XDG_STATE_HOME`) para pasta
  própria, e o caso `real` reprova a que gravar na pasta de verdade.

## Referências internas

- [Interface ITaskManager](./interface.md)
- [Tipos Compartilhados](./types.md)
- [Detector de Provedor](./detector.md)
- [Factory](./factory.md)
- [Adapter ClickUp](./adapters/clickup.md)
- [Adapter Asana](./adapters/asana.md)
- [Adapter Jira](./adapters/jira.md)
- [Adapter Linear](./adapters/linear.md)
- [Adapter Zoho Projects](./adapters/zoho.md)
- [Adapter kg (fonte no grafo)](./adapters/kg.md)

## Documentação relacionada

- [`docs/knowledge-base/concepts/specification-driven-ai-abstraction-layer.md`](../../../docs/knowledge-base/concepts/specification-driven-ai-abstraction-layer.md) — padrão SDAAL (padrão-pai desta camada)
- `docs/knowledge-base/concepts/task-manager-abstraction.md` — Knowledge Base completa desta instância
- `.env.example` — variáveis de ambiente disponíveis

---

**Criado em**: 2025-11-24 | **Atualizado em**: 2026-06-13

