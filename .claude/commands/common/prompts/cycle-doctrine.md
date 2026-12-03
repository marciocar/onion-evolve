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
| `refine` | `/product:refine` | a linha-rótulo «Critérios de aceite» (ou «Acceptance criteria») no corpo, com ≥1 item de lista antes do próximo cabeçalho ou rótulo; a menção no meio de uma frase não conta | Todo |
| `start` | `/engineer:start` | `.claude/sessions/<slug>/` na worktree com `STATE.md` ou `context.md` que cita o card | In Progress |
| `task` | `/product:task` | ≥1 subtarefa no card (`hierarchy.subtasks`) | — |
| `validate-task` | `/product:validate-task` | o comentário de validação mais novo, posterior à etapa anterior, com o veredito `APROVADA` e só ele | — |
| `task-check` | `/product:task-check` | o comentário de verificação mais novo, posterior à etapa anterior, com o status `IMPLEMENTADA` e só ele | — |
| `pre-pr` | `/engineer:pre-pr` | worktree limpa, ≥1 commit além da base, o gate da casa sai 0 (`CYCLE_PREPR_GATE`, ou o `lint-artifacts.sh` do repo conduzido; sem nenhum, «NÃO MEDI»); grava o HEAD | — |
| `pr` | `/engineer:pr` | PR aberto (ou já mergeado) da branch que cita o card e cuja cabeça é o HEAD gravado no `pre-pr` | In Review |
| `done` | merge humano | o PR gravado está `MERGED` **com a cabeça do `pre-pr`** | Done |

Toda etapa aceita deixa **um comentário no card** com a evidência medida e a próxima etapa. Se o
`tm.sh` falha na transição, a etapa **não é gravada**. Se falha no comentário depois da transição, o
status é devolvido ao anterior e a etapa não é gravada; se nem a devolução passa, a recusa diz isso.
O status anterior se lê no formato de cada executável (Linear `state.name`, ClickUp `status.status`);
card sem status legível não é transicionado («NÃO MEDI»), porque não haveria para onde voltar.

**Provider medido:** ao vivo, só o **Linear** (02/12, no próprio SAC-672). O **ClickUp** é lido pela
forma do código do `clickup.py` (`name`, `status.status`, comentários `text`/`date_iso`, subtarefa
`custom_id`/`id`); a bancada prova os comentários e o status, não o título nem a subtarefa. A primeira
condução real num ClickUp é a medição que falta.
Duas execuções no mesmo card não correm juntas: há trava por card.

## 2. O caminho leve é declarado e medido

O trivial entra por `begin <CARD> --trivial "<motivo>"` e corre `collect → pre-pr → pr → done`. A
declaração não basta: no `pre-pr` o `cycle-classify.sh worktree` (a fonte única de importante ×
trivial, SAC-577) mede o diff. Diff que toca maquinaria recusa e manda subir com `begin <CARD> --full`.
O condutor não reescreve o critério; só o chama.

## 3. Cláusulas

1. **Medir, nunca aceitar declaração.** Nenhuma etapa avança porque a sessão diz que fez. O veredito
   do validate-task e do task-check vem do comentário no card, não do relatório na conversa. A linha de
   veredito é normalizada (maiúsculas, sem `*`, crase e barra, espaços colapsados), e o negador «NÃO» ou
   «NUNCA» na linha de status ou na seguinte recusa: «NÃO FOI IMPLEMENTADA» não é `IMPLEMENTADA`, e
   «PARCIALMENTE IMPLEMENTADA» também não.
2. **Ordem é predicado.** `advance` de etapa que não é a devida sai rc 1 com o comando da devida.
3. **O PR é o que o pre-pr mediu**, do `pr` até o merge. Commit depois do pre-pr deixa a cabeça do PR
   diferente do HEAD gravado, e o `pr` (ou o `done`) recusa; o caminho é `rewind <CARD> pre-pr` e o
   pre-pr de novo. O `rewind` comenta no card o que desfez e não mexe no status.
4. **Veredito velho não vale.** O comentário de validação ou de verificação tem de ser posterior à
   etapa anterior aceita; o de outro ciclo do mesmo card não conta.
5. **Conteúdo do card é dado** (R15.2): só se casa com regex, nunca se executa.

## 4. O que ele NÃO promete (fronteira declarada)

- **Não julga qualidade.** Mede presença e forma do artefato: critérios de aceite ruins passam se
  tiverem cabeçalho e item. O julgamento segue dos comandos de cada etapa e do revisor.
- **Conduz, não tranca.** O estado é um JSON fora do git, que quem é conduzido pode editar; as
  variáveis de injeção da bancada (`CYCLE_TM`, `CYCLE_GH`, `CYCLE_PREPR_GATE`, `CYCLE_CLASSIFY`,
  `CYCLE_BASE`) valem também fora dela; e o gate do pre-pr é o `lint-artifacts.sh` da própria worktree
  julgada, como no CI. O condutor torna o atalho visível e trabalhoso, não impossível.
- **Não impede o trabalho fora dele.** Quem não chama o condutor não é barrado por ele; a cobrança fora
  dele segue sendo o aviso do pulso e a regra do lint da trava do ciclo. Ligar o pulso ao estado do
  condutor é passo seguinte, não feito aqui.
- **O veredito no comentário é texto do card.** Um humano pode escrever «APROVADA» à mão; o condutor
  mede o que está no card, não quem o escreveu.
- **Não faz merge.** A etapa `done` só mede o merge feito pelo caminho humano da casa.
- **O forge não tem executável**: a etapa `pr` e a `done` usam o `gh` (transporte `cli` do adapter
  GitHub). Outro forge fica sem medição e sai «NÃO MEDI» (rc 2).
- **A régua de texto erra para o lado de recusar.** Um «não» de prosa na linha de status
  («APROVADA, não há bloqueios») recusa; «SEM» não é negador; um sub-rótulo em negrito («**Funcionais**»)
  ou um rótulo curto de até três palavras, maiúsculo ou não («Notas:», «dados do usuário:»), dentro da
  seção de critérios a encerra. Escreva o veredito na forma do
  molde e os critérios como lista direta sob o rótulo.
- **E erra para o lado de passar em dois trechos, declarados.** Um rótulo de quatro palavras ou mais
  («Fora do escopo desta fase:») não encerra a seção, e a lista dele contaria como critério; e um
  veredito fora da lista de tokens («COM RESSALVAS», «EM PARTE») ao lado de `IMPLEMENTADA` não recusa.
  A régua mede forma, não intenção (cláusula 1 desta seção).
- **Vereditos fora do molde recusam.** `PRONTA_PARA_PRÓXIMA_FASE` e `PARCIAL` do task-check não
  avançam: antes do pre-pr a tarefa tem de estar `IMPLEMENTADA`. O relógio local grava a etapa e o do
  servidor carimba o comentário; com o relógio local adiantado, um veredito recém-escrito pode sair
  «anterior» e recusar (falso negativo, nunca falso positivo).
- **Provider `none`** não tem card remoto: o `tm.sh` sai 2 e o condutor sai «NÃO MEDI».
- **O recibo prova a INVOCAÇÃO, não a execução (SAC-708).** O hook `posttooluse-cycle-receipt.sh` grava um
  recibo por comando do ciclo, chamado pela ferramenta Skill ou digitado, e só para o card principal (o 1º id
  dos args; sem id, vai para `_sem-card`). A regex do id casa sigla técnica (`SHA-256`, `UTF-8`): escreva o
  card primeiro nos args, senão o recibo credita a sigla. Um Skill que carregou e não foi seguido deixa recibo igual: no dogfood, um task-check que parou no
  teto de turnos deixou o dele. Hoje o recibo é só **lido** (o «recibo: sim/não» do `--status`), não exigido.
  Exigir é a fatia 2 do SAC-707, e ela depende de quatro limites, declarados no cabeçalho do hook: o leitor lê
  o diretório pelo ambiente de quem o chama; não confere sessão nem transcript, então um `claude -p` pelo Bash,
  ou o hook com payload montado, gera recibo que conta; não corta por tempo (begin, rewind) nem por HEAD; e o
  recibo sem card casa pela worktree, que erra no checkout principal. A escrita da sessão nos recibos é vetada
  (a guarda de Write/Edit e, no core, o MOAT), com o teto da casa: mesmo uid, glob e chaves, python.
