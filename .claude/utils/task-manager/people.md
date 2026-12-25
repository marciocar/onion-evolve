# 👥 Task Manager — pessoas: responsável, seguidor e solicitante (SAC-1007) <a id="pessoas"></a>

> **Irmão de [`interface.md`](interface.md) por *progressive disclosure* ([`sdaal.md` §14.5](../../../docs/sdaal/sdaal.md)).**
> A interface guarda o vocabulário (as quatro capacidades no bloco de capacidades) e os métodos; este arquivo guarda o
> contrato dos verbos de pessoa. O corte veio da REGRA 5, que acusou a interface em 515 linhas contra o alvo de 500
> (SAC-1007, 2026-12-08).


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
- **Queda por cota (Linear)**: responsável, solicitante e seguidores ficam no card local e sobem no `tm.sh sync`; ali o
  `me` se guarda como veio, porque quem o resolve é o Linear. A guarda vale quando o card nasce: o `sync` não a reaplica.
  Com a mãe ainda local, a pessoa não é conferida ao nascer; se o Linear não a achar, o card fica pendente e o erro a nomeia.
- **O medidor não vê o armazém local**: no Linear, card pendente de `sync` sem responsável fica fora da conta.
- **O solicitante mora na descrição** (Linear e ClickUp): `item.update --description` que reescreve o corpo apaga a
  linha `Solicitante:`, e o `assignee.list` passa a devolver `requester: null`. O seguidor continua.
- **Resposta malformada no Linear**: o medidor do Linear não tem teto de páginas; o rc 1 por «paginação cortada» é
  defesa contra página que diz haver mais e não dá cursor.
- **Teto declarado**: o seguidor do ClickUp vai por `PUT /task/{id}` com `watchers {add, rem}` (documentado na
  referência v2) e o hub relatou recusa pela API; o executável relê e sai rc 1 nomeado se não aplicou. Sem chave
  do ClickUp no core, as quatro capacidades lá ficam `unverified`.
