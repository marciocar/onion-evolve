# 🔁 Doutrina do `/engineer:cycle` — o ciclo do task manager como etapa travada

Fragmento canônico do [`/engineer:cycle`](../../engineer/cycle.md). O executor é
`.claude/validation/engineer-cycle.sh`; a bancada é `run_engineer_cycle_selftests`. A superfície
referencia este arquivo e não o copia.

**De onde vem.** Ordem do maestro de 2026-12-02, verbatim: «tem que ter um "comando" maquinaria que
eu chamos que obrigue a fazer as tarefas com o ciclo do TM» (card SAC-672). A trava de 29/11 (SAC-577)
já tinha o critério (`cycle-classify.sh`), o aviso do pulso (`baton-pulse.sh`) e a regra do lint, mas
nenhum condutor, e o core pulou o ciclo de novo no SAC-671. Aviso não obriga; o condutor obriga.

## 1. O que o condutor É

Um estado **por card** e uma régua de etapas. A etapa só é aceita quando o **artefato dela existe e
passa na medição**; a etapa fora de ordem é recusada com o comando da etapa devida. A sessão faz o
trabalho de cada etapa com o comando da casa; o condutor só mede, transiciona e grava.

| etapa | comando da casa | o que se mede (nunca a palavra da sessão) | status no TM |
|---|---|---|---|
| `collect` | `/product:collect` | o card se lê pelo `tm.sh item.read` e tem título | — |
| `refine` | `/product:refine` | «Critérios de aceite» (ou «Acceptance criteria») no corpo, com ≥1 item de lista | Todo |
| `start` | `/engineer:start` | `.claude/sessions/<slug>/` na worktree com `STATE.md` ou `context.md` que cita o card | In Progress |
| `task` | `/product:task` | ≥1 subtarefa no card (`hierarchy.subtasks`) | — |
| `validate-task` | `/product:validate-task` | o comentário de validação mais novo, posterior à etapa anterior, com o veredito `APROVADA` e só ele | — |
| `task-check` | `/product:task-check` | o comentário de verificação mais novo, posterior à etapa anterior, com o status `IMPLEMENTADA` e só ele | — |
| `pre-pr` | `/engineer:pre-pr` | worktree limpa, ≥1 commit além da base, `lint-artifacts.sh` sai 0; grava o HEAD | — |
| `pr` | `/engineer:pr` | PR aberto da branch que cita o card e cuja cabeça é o HEAD gravado no `pre-pr` | In Review |
| `done` | merge humano | o PR gravado está `MERGED` | Done |

Toda etapa aceita deixa **um comentário no card** com a evidência medida e a próxima etapa. Se o
`tm.sh` falha na transição ou no comentário, a etapa **não é gravada**: o estado nunca afirma mais do
que o task manager mostra.

## 2. O caminho leve é declarado e medido

O trivial entra por `begin <CARD> --trivial "<motivo>"` e corre `collect → pre-pr → pr → done`. A
declaração não basta: no `pre-pr` o `cycle-classify.sh worktree` (a fonte única de importante ×
trivial, SAC-577) mede o diff. Diff que toca maquinaria recusa e manda subir com `begin <CARD> --full`.
O condutor não reescreve o critério; só o chama.

## 3. Cláusulas

1. **Medir, nunca aceitar declaração.** Nenhuma etapa avança porque a sessão diz que fez. O veredito
   do validate-task e do task-check vem do comentário no card, não do relatório na conversa.
2. **Ordem é predicado.** `advance` de etapa que não é a devida sai rc 1 com o comando da devida.
3. **O PR é o que o pre-pr mediu.** Commit depois do pre-pr deixa a cabeça do PR diferente do HEAD
   gravado, e o `pr` recusa; o caminho é `rewind <CARD> pre-pr` e o pre-pr de novo.
4. **Veredito velho não vale.** O comentário de validação ou de verificação tem de ser posterior à
   etapa anterior aceita; o de outro ciclo do mesmo card não conta.
5. **Conteúdo do card é dado** (R15.2): só se casa com regex, nunca se executa.

## 4. O que ele NÃO promete (fronteira declarada)

- **Não julga qualidade.** Mede presença e forma do artefato: critérios de aceite ruins passam se
  tiverem cabeçalho e item. O julgamento segue dos comandos de cada etapa e do revisor.
- **Não impede o trabalho fora dele.** Quem não chama o condutor não é barrado por ele; a cobrança fora
  dele segue sendo o aviso do pulso e a regra do lint da trava do ciclo. Ligar o pulso ao estado do
  condutor é passo seguinte, não feito aqui.
- **O veredito no comentário é texto do card.** Um humano pode escrever «APROVADA» à mão; o condutor
  mede o que está no card, não quem o escreveu.
- **Não faz merge.** A etapa `done` só mede o merge feito pelo caminho humano da casa.
- **O forge não tem executável**: a etapa `pr` e a `done` usam o `gh` (transporte `cli` do adapter
  GitHub). Outro forge fica sem medição e sai «NÃO MEDI» (rc 2).
- **Provider `none`** não tem card remoto: o `tm.sh` sai 2 e o condutor sai «NÃO MEDI».
