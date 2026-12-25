# 📈 Task Manager — derivação `progress` (o % da task-mãe por story points) <a id="derivacao-progress"></a>

> **Irmão de [`interface.md`](interface.md) por *progressive disclosure* ([`sdaal.md` §14.5](../../../docs/sdaal/sdaal.md)).**
> A interface guarda o contrato e os métodos; este arquivo guarda a **regra derivada** do progresso, que nenhum
> adapter implementa. O corte seguiu a fronteira de responsabilidade (contrato × regra derivada): a REGRA 5 acusou
> a interface em 513 linhas contra o alvo de 500 (SAC-887, 2026-12-07).

Desde a **Onda 3** (SAC-64, 2026-10-11). O % de progresso de uma task com subtasks (a task-mãe) é
**derivado**, não declarado: sai das subtasks normalizadas pelo adapter, por **uma** fórmula, e sempre
com o **método** que a produziu. Esta seção é a regra; quem a executa é o helper determinístico
[`progress.sh`](./progress.sh) (com `--selftest` de 34 casos). Comando nenhum recalcula o % em prosa:
monta a lista e chama o helper.

**Entrada** — uma linha por subtask, separada por TAB: `id`, status e `storyPoints` (vazio
ou `-` = sem pontos). O status é o canônico (`TaskStatus`) ou o nome que o adapter devolve: **quem normaliza é o
helper**, num lugar só (SAC-1592). Caixa, espaço e hífen não contam (`In Progress` = `in_progress`), e `To Do`,
`In Review` e `Cancelled` viram `todo`, `review` e `canceled`. Nome fora disso, como `Open`, reprova. No Linear e no kg
a lista sai direto da leitura:

```bash
set -o pipefail
tsv="$(mktemp)"
bash .claude/utils/task-manager/tm.sh hierarchy.subtask_list <ID> \
  | jq -r 'if .truncated then error("lista truncada") else .subtasks[] | [.identifier, .state.name, .estimate] | @tsv end' > "$tsv" \
  && bash .claude/utils/task-manager/progress.sh "$tsv"
```

Sem o `pipefail`, a leitura que falha (card inexistente) viraria lista vazia, e a conta diria «nenhuma subtask» com rc 0.

**A fórmula, por caso de borda:**

| Caso | Total | Método | % |
|---|---|---|---|
| todas as subtasks do total com pontos, soma > 0 | sem as canceladas | `story_points` | pontos das feitas ÷ pontos do total |
| nenhuma com pontos | sem as canceladas | `count` | feitas ÷ total |
| algumas com pontos, outras sem | sem as canceladas | `mixed` | feitas ÷ total — e os ids sem pontos saem **nomeados** |
| todas com pontos e soma 0 | sem as canceladas | `count` | feitas ÷ total, com o motivo declarado |
| sem subtasks, ou todas canceladas | 0 | `none` | `n/a` — o progresso é o status da própria task |

- **Feita** = `done` ou `closed`. **Fora do total** = `canceled` (some do numerador e do denominador).
  `backlog`, `todo`, `in_progress` e `review` estão no total e **não** contam como feitas.
- **Por que `mixed` cai na contagem:** ponderar só as pontuadas dá peso zero a trabalho real, e imputar
  a média inventaria pontos que ninguém estimou. A contagem é a base neutra, e o rótulo diz que os pontos
  ficaram de fora — com os ids, para alguém estimar.
- **Arredondamento para baixo**, e **100 só quando todas as do total estão feitas**: uma subtask aberta
  de 0 ponto segura a task-mãe em 99. (É também o que o Zoho precisa: `completion_percentage` entre 1 e
  99 mantém `Open`, e 100 fecha a task.)
- **Entrada que não se entende reprova** (rc 2): status fora do vocabulário, pontos negativos, não
  numéricos, com vírgula ou acima de 999999, id vazio ou repetido, linha sem exatamente 3 colunas,
  argumento vazio. Nunca vira 0% calado. Comentário é a linha que começa por `#` **sem TAB** — um id
  `#123` é dado. Arquivo vazio é "sem subtasks" (`none`): se o produtor da lista falhou, quem confere é o
  consumidor, antes de chamar.

**Saída** — linha 1 de máquina (`percent=… method=… done=… total=… excluded=… done_points=…
total_points=… unpointed=…`, separados por TAB) e linha 2 `declared: <frase>`. **A frase vai no
comentário de progresso**: o número sem o método é a omissão que esta derivação existe para fechar.

**A dependência, declarada:** ponderar exige **ler** os pontos, e isso é a capacidade
`estimate.points_read` — distinta de `estimate.points` (escrever), porque um adapter pode fazer uma e
não a outra. O Linear a implementa desde 2026-11-08 e o kg desde 2026-12-25 (SAC-1592); nos outros quatro adapters ela segue `not_implemented`,
e neles **o progresso sai `count`, e diz isso**. Um consumidor que passe os pontos lidos passa a ponderar
sem tocar em comando nenhum. O `due_date.set` é irmão dela: verbo próprio para gravar o prazo, com releitura.
Teto herdado da REGRA 103: a superfície das duas é o mesmo `field:storyPoints`, e a guarda confere só a
presença da palavra — não distingue ler de escrever. Declarar `estimate.points_read` como `implemented`
exige fonte que mostre a **leitura**, e isso é juízo da revisão, não da guarda.

**Teto:** o status é binário por subtask (sem crédito fracionário); numa task-mãe de task-mãe, cada
filha entra com os próprios pontos e o próprio status, não com o % dela.
