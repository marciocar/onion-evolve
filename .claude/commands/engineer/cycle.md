---
name: cycle
description: Conduz um card pelo ciclo do task manager (collect, refine, start, task, validate-task, task-check, pre-pr, pr) com cada etapa travada pela medição do artefato, status e comentário no card a cada transição, e caminho leve declarado para trivial.
allowed-tools: Read Bash(bash .claude/validation/engineer-cycle.sh *) Bash(bash .claude/validation/cycle-classify.sh *) Bash(bash .claude/utils/task-manager/tm.sh *) Bash(git *)
category: engineer
tags: [cycle, task-manager, gate, workflow]
version: "1.0.0"
updated: "2026-12-02"
---

# 🔁 /engineer:cycle — o ciclo do task manager, etapa por etapa

Obriga a tarefa a passar pelo ciclo da casa: **collect → refine → start → task → validate-task →
task-check → pre-pr → pr** (e o `done`, que só mede o merge humano). Cada etapa só é aceita quando o
artefato dela existe e passa na medição; quem tenta pular é recusado com o comando da etapa devida.

- **Doutrina** (o que cada etapa mede, as cláusulas e o que o condutor NÃO promete):
  [`common:prompts:cycle-doctrine`](../common/prompts/cycle-doctrine.md). Leia antes de conduzir.
- **Executor e medidor**: `.claude/validation/engineer-cycle.sh` (estado por card, fora do git).
- **Critério importante × trivial**: `.claude/validation/cycle-classify.sh`, a fonte única (SAC-577).
- **Task manager**: `.claude/utils/task-manager/tm.sh` (`item.read`, `status.transition`, `comment.add`).
- **Bancada**: famílias `run_engineer_cycle_selftests` e `run_cycle_receipt_selftests` (a bancada do core; não viaja no plugin).
- **Gate do pre-pr**: o lint do repo conduzido, rodado na worktree dele. Onde não houver, declare o da casa
  em `CYCLE_PREPR_GATE`; sem nenhum dos dois o `pre-pr` sai «NÃO MEDI» (rc 2), nunca aceita.

## Uso

```
/engineer:cycle <CARD> [--trivial "<motivo>"]     abre ou retoma o ciclo do card
/engineer:cycle --status                           os cards em ciclo e a etapa de cada um
```

## Estado medido agora

!`bash .claude/validation/engineer-cycle.sh --status`

**«recibo: sim/não»** no `--status`: por etapa, se existe o recibo de que o comando da casa dela foi
**invocado**. O recibo nasce do hook `posttooluse-cycle-receipt.sh` (Skill chamado pelo modelo, ou comando
digitado), em `${XDG_STATE_HOME:-~/.local/state}/onion/cycle/receipts/<CARD>/`, e só para o card principal dos
args. A sessão não escreve lá. Hoje é só lido, não exigido; os limites estão na §4 da doutrina.

## Procedimento

1. **Detectar o provider** pelo fragmento `common:prompts:task-manager-provider-detection`. Provider
   `none` não tem card remoto: o condutor sai «NÃO MEDI» (rc 2); avise e pare.
2. **Abrir ou retomar**: `bash .claude/validation/engineer-cycle.sh begin <CARD> [--trivial "<motivo>"]`,
   rodado **dentro da worktree** da tarefa (ela fica gravada no estado). O `collect` é medido aqui.
   Trivial só se o diff que virá for documento ou projeção; o `pre-pr` confere pelo `cycle-classify`.
3. **Laço, até `FECHADO`:**
   1. `bash .claude/validation/engineer-cycle.sh next <CARD>` diz a etapa devida e o comando dela;
   2. rode **o comando da casa** dessa etapa (`/product:refine <CARD>`, `/engineer:start`, `/product:task
      <CARD>`, `/product:validate-task <CARD>`, `/product:task-check <CARD>`, `/engineer:pre-pr`,
      `/engineer:pr`) — nunca o substitua por trabalho à mão;
   3. `bash .claude/validation/engineer-cycle.sh advance <CARD> <etapa>` mede, transiciona o status,
      comenta no card e grava. **rc 1 é RECUSADO**: leia o motivo, faça o que falta e tente de novo.
      Nunca edite o estado à mão para passar (ele mora fora do git, em `.claude/sessions/_cycle/`).
4. **Commit depois do pre-pr** muda o HEAD e o `pr` recusa: `engineer-cycle.sh rewind <CARD> pre-pr` e
   o pre-pr de novo.
5. **`done`** só depois do merge feito pelo caminho humano da casa; o condutor mede e fecha o card.

| rc | significado | o que fazer |
|---|---|---|
| 0 | etapa aceita (ou consulta) | siga para a devida |
| 1 | RECUSADO: etapa pulada, artefato ausente ou reprovado, TM recusou | rode o comando indicado |
| 2 | NÃO MEDI: uso, provider, `gh` ou git indisponível | conserte a casa, não o card |

## O que este comando NÃO faz

- Não faz o trabalho de cada etapa: chama você ao comando dela e mede o resultado.
- Não faz merge, não agenda, não escreve em repo alheio.
- Não julga qualidade do artefato; a fronteira inteira está na §4 da doutrina.
