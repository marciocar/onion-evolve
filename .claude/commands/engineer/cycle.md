---
name: cycle
description: Conduz um card pelo ciclo do task manager (collect, refine, start, task, validate-task, work, task-check, pre-pr, pr) com cada etapa travada pela medição do artefato e pelo recibo do comando dela, status e comentário no card a cada transição, e caminho leve declarado para trivial.
allowed-tools: Read Bash(bash .claude/validation/engineer-cycle.sh *) Bash(bash .claude/validation/cycle-classify.sh *) Bash(bash .claude/utils/task-manager/tm.sh *) Bash(git *)
category: engineer
tags: [cycle, task-manager, gate, workflow]
version: "1.3.0"
updated: "2026-12-04"
---

# 🔁 /engineer:cycle — o ciclo do task manager, etapa por etapa

Obriga a tarefa a passar pelo ciclo da casa: **collect → refine → start → task → validate-task →
work → task-check → pre-pr → pr** (e o `done`, que só mede o merge humano). Cada etapa só é aceita quando o
artefato dela existe e passa na medição **e** há o recibo do comando dela depois da etapa anterior (SAC-709);
quem tenta pular é recusado com o comando da etapa devida.

- **Doutrina** (o que cada etapa mede, as cláusulas e o que o condutor NÃO promete):
  [`common:prompts:cycle-doctrine`](../common/prompts/cycle-doctrine.md). Leia antes de conduzir.
- **Executor e medidor**: `.claude/validation/engineer-cycle.sh` (estado por card, fora do git).
- **Critério importante × trivial**: `.claude/validation/cycle-classify.sh`, a fonte única (SAC-577).
- **Task manager**: `.claude/utils/task-manager/tm.sh` (`item.read`, `status.transition`, `comment.add`).
- **Bancada**: famílias `run_engineer_cycle_selftests` e `run_cycle_receipt_selftests` (a bancada do core; não viaja no plugin).
- **Mapa vivo** (SAC-821): `docs/onion/cycle-map.html`, a página que mostra cada etapa, o reflexo no card e o verbo por
  provedor, projetada das fontes por `.claude/validation/cycle-map.sh` (o motor expõe `engineer-cycle.sh describe-json`).
  A REGRA 126 (Mapa vivo do ciclo em sincronia com as fontes da máquina) reprova a página defasada. O mapa e o gerador
  são do core e não viajam no plugin: no consumidor do plugin a página e a REGRA 126 não existem.
- **Gate do pre-pr**: o lint do repo conduzido, rodado na worktree dele. Onde não houver, declare o da casa
  em `CYCLE_PREPR_GATE`; sem nenhum dos dois o `pre-pr` sai «NÃO MEDI» (rc 2), nunca aceita.

## Uso

```
/engineer:cycle <CARD> [--trivial "<motivo>"] [--delivery push --target <branch>]   abre ou retoma o ciclo do card
/engineer:cycle --status                           os cards em ciclo e a etapa de cada um
engineer-cycle.sh close <CARD> --reason "<motivo>"  encerra o ciclo que não vai ser cumprido, dizendo o que faltou
```

## Estado medido agora

!`bash .claude/validation/engineer-cycle.sh --status`

**«recibo: sim/não»** no `--status`: por etapa, se existe o recibo de que o comando da casa dela foi
**invocado**. O recibo nasce do hook `posttooluse-cycle-receipt.sh` (Skill chamado pelo modelo, ou comando
digitado), em `${XDG_STATE_HOME:-~/.local/state}/onion/cycle/receipts/<CARD>/`, e só para o card principal dos
args (escreva o card primeiro). A sessão não escreve lá. **No ciclo aberto desde o SAC-709 o recibo é EXIGIDO**:
o `advance` recusa «sem recibo» quando o comando da etapa não deixou recibo depois da etapa anterior, e
«artefato reprovado» quando deixou e o artefato não passa. O ciclo aberto antes sai no `--status` como
«sem exigência de recibo (legado)» e segue a régua antiga (sem `work`). A §5 da doutrina tem o desenho.

## Procedimento

1. **Detectar o provider** pelo fragmento `common:prompts:task-manager-provider-detection`. Provider
   `none` não tem card remoto: o condutor sai «NÃO MEDI» (rc 2); avise e pare.
2. **Abrir ou retomar**: `bash .claude/validation/engineer-cycle.sh begin <CARD> [--trivial "<motivo>"]`,
   rodado **dentro da worktree** da tarefa (ela fica gravada no estado). O `collect` é medido aqui.
   Trivial só se o diff que virá for documento ou projeção; o `pre-pr` confere pelo `cycle-classify`.
3. **Laço, até `FECHADO`:**
   1. `bash .claude/validation/engineer-cycle.sh next <CARD>` diz a etapa devida e o comando dela;
   2. rode **o comando da casa** dessa etapa (`/product:refine <CARD>`, `/engineer:start`, `/product:task
      <CARD>`, `/product:validate-task <CARD>`, `/engineer:work <CARD> fase N` uma vez por fase do
      Phase-Subtask Mapping, `/product:task-check <CARD>`, `/engineer:pre-pr`, `/engineer:pr`) — nunca o
      substitua por trabalho à mão: sem o comando não há recibo, e sem recibo a etapa não avança;
   3. `bash .claude/validation/engineer-cycle.sh advance <CARD> <etapa>` mede, transiciona o status,
      comenta no card e grava. **rc 1 é RECUSADO**: leia o motivo, faça o que falta e tente de novo.
      Nunca edite o estado à mão para passar (ele mora fora do git, em `.claude/sessions/_cycle/`).
4. **Carimbo do ciclo**: ao aceitar o `pre-pr`, o condutor escreve `docs/evolution/cycle/<CARD>.json`.
   Commite-o antes de fechar o PR: a REGRA 125 o cobra no PR de maquinaria.
5. **Commit depois do pre-pr**: o de carimbo (o resíduo da branch, as projeções do `ONION_GENERATED` e o
   carimbo do ciclo) o `pr` tolera; o de código muda o que o pre-pr mediu e o `pr` recusa:
   `engineer-cycle.sh rewind <CARD> pre-pr` e o pre-pr de novo. A cabeça rebaseada (o rebase de rotina do
   pr-finalize) vale no `pr` e no `done` quando a identidade do código é a do pre-pr e o resto é carimbo; sem
   rebase decide só o delta desde o pre-pr, que pega até linha movida (a identidade do código não a vê).
   Junção limpa com `origin/<integração>` depois do pre-pr também vale: o condutor a refaz e compara a árvore; conflito ou edição própria recusa.
6. **`done`** só depois do merge feito pelo caminho humano da casa; o condutor mede e fecha o card.
7. **Entrega por push direto, sem PR** (SAC-774): `begin <CARD> --delivery push --target <branch>`, com o
   destino sem prefixo, já no origin e nunca a branch do próprio card. O `pr`
   mede o push em fast-forward em `origin/<branch>` (sem recibo: push é git direto) e o `done` mede o comentário
   «ACEITE DA ENTREGA» com `ACEITA` no card. A base do pre-pr: `CYCLE_BASE`; no push, o ponto de fork com
   `origin/<branch>` (congelado no pre-pr aceito e recongelado se o card for rebaseado sobre o colega); no PR,
   `origin/<integração>`; por fim `origin/main`. Pipeline não medido e REGRA 125 (PR de maquinaria traz o carimbo do ciclo com recibos) só em PR: §6 da doutrina.

| rc | significado | o que fazer |
|---|---|---|
| 0 | etapa aceita (ou consulta) | siga para a devida |
| 1 | RECUSADO: etapa pulada, artefato ausente ou reprovado, TM recusou | rode o comando indicado |
| 2 | NÃO MEDI: uso, provider, `gh` ou git indisponível | conserte a casa, não o card |

## O que este comando NÃO faz

- Não faz o trabalho de cada etapa: chama você ao comando dela e mede o resultado.
- Não faz merge, não agenda, não escreve em repo alheio.
- Não julga qualidade do artefato; a fronteira inteira está na §4 da doutrina.
