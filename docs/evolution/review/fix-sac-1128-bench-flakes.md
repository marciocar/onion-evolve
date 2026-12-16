---
branch: fix/sac-1128-bench-flakes
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: PREENCHA
findings_real: PREENCHA
findings_blocking: PREENCHA
tokens: PREENCHA
duration_min: PREENCHA
findings_fixed: PREENCHA
verdict: PREENCHA
elenxo: PREENCHA
reviewer: PREENCHA
nota: ""
---

# Passada adversarial: `fix/sac-1128-bench-flakes`

> Preencha o frontmatter: os campos numéricos são números (0 = não medido, dito em `nota:`); `verdict` é um
> de: APPROVED FIXED REJECTED REJECTED_AND_FIXED NO_FINDINGS; `elenxo` é true ou false. `reviewed_diff_sha256: pendente` fica: o pr-finalize carimba.
> `reviewed_head` é o commit que o refutador LEU: código escrito depois dele faz o carimbo recusar (re-revise e troque o head). Commite o código ANTES de pedir a revisão.
> `findings_blocking` = quantos dos reais BLOQUEIAM (0 ≤ blocking ≤ real); o resto é LIMITE e vai em
> `## Limites declarados`. Aqui 0 quer dizer "nenhum bloqueia": se a passada não triou, APAGUE a linha
> (ausente = não triado). Régua: `.claude/commands/common/prompts/review-triage.md`.
> Confira com `bash .claude/validation/review-artifact-check.sh --schema <este arquivo>`. Apague este bloco.

## O que muda

Só `.claude/validation/lint-selftest.sh` (SAC-1128, SAC-1185, SAC-1188).

- `(ot23)`: a última entrada do transcript recua 10 s, para as duas palavras não caírem no mesmo segundo.
- `load_lease` (d, p, p2, p3, p7, v2): a espera passa a ser por evento, com um `sleep` de teste que conta as sondagens.
- `load_lease` (l): o corte de 10 s, que só serve ao laço sem fim do mutante de `(m)`, passa a 60 s; `(m)` segue em 10.
- `kg_gate_ci`: o preparo que cai vira falha nomeada; antes matava o worker sem dizer o motivo.
- 11 leituras `printf | awk '…exit'` passam a here-string.
- Guarda nova na família `shell_pipefail_robustness`: leitor que fecha cedo onde o status arma. Os 13 sítios que sobram
  ficam em `_early_close_baseline`, por forma e função, e a lista só encolhe.
- O comentário do `_emit` dizia que ele era imune ao leitor que fecha cedo. Medido, não é; o texto foi corrigido.

## Achados

1ª passada isolada, em 55574c8d7: REPROVADO, com 2 bloqueios, curados neste delta. O frontmatter fica em `PREENCHA` até a 2ª.

1. (bloqueio) O caso `(v2)` da `load_lease` ficou sem dente: o mtime 1 min à frente dava idade negativa, e até a carência
   0 passava. Cura: `date` de mentira no PATH; com 0 e 4 s o dono conta, com 5 s não. Mutantes: carência 0, carência 4 e `-gt`.
2. (bloqueio) Havia 1 falso positivo na linha de base, declarado como 0: `head run_diary_crumbs_selftests`, texto de
   `record_fail`. A regex tomava o `; rc=` de dentro das aspas por atribuição. Cura: atribuição dentro de aspas não conta.

## Mutantes

- `(MUT)` a forma curada volta ao `_act` de `currency_census`: acusada como NOVO, com a linha.
- `(MUT)` o `_mtag` de `publish` é curado sem baixar a linha de base: acusado como FROUXA.
- Linha de base vazia: todo sítio é acusado.
- A varredura acusa 7 fixtures das 5 formas e cala em 9 inofensivas.
- `(ot23-MUT)`, `(p-MUT)` e os demais de `load_lease` mordem.

## Famílias tocadas

No código de a13f2aeb2, uma por vez, pelo lease (passaram/puladas/falharam): `shell_pipefail_robustness` 8/0/0,
`currency_census` 68/0/0, `kg_gate_ci` 9/0/0, `dissect` 63/0/0, `forge` 10/0/0, `guard_io_classify` 6/0/0,
`load_lease` 92/0/0, `pr_merge_verified` 498/0/0. Total: 754. Pré-voo em 6dcac5425, no ambiente do
runner: verde, 803 casos em 10 famílias (as 8 mais `corpus_grep` e `kg_freshness`). A bancada completa é do CI.

Depois das curas da 1ª passada só as duas famílias que elas tocam foram refeitas. Os 6 casos a mais da `load_lease` são
`(p3b)`, `(v2b)` e `(v2c)`, com seus mutantes.

| Código | `load_lease` | `load_lease` com `awk` atrasado em 0,4 s | `shell_pipefail_robustness` |
|---|---|---|---|
| 8a5bba10f | 98/0/0 (49 mutantes mortos) | 96 passaram, `(l)` e seu mutante falharam (rc 124) | 8/0/0 (2 mutantes mortos) |
| 09767a460, sobre 6ac709c14, com `(l)` curado | 98/0/0 (49) | 98/0/0 (49) | 8/0/0 (2) |

Lint em 09767a460: 0 HARD, 23 SOFT. Antes do rebase havia 1 HARD, a REGRA 126 (mapa vivo do ciclo em sincronia com as
fontes), por `cycle-map.html` defasado; regenerado.

## Limites declarados

- Das 562 ocorrências de `head` no arquivo (medidas em d95df5f40), 4 armam. Nos 13 sítios da base, 0 falso positivo depois da
  cura; a 1ª versão tinha 14, com 1 falso.
- Formas plantadas pelo revisor: a guarda cala em 39 de 88 que deveriam ser acusadas (braço de `case`, `a+=()`, `$( )`
  aninhado, `|&`, `{ …; } | head`, `sed 5Q`, `while … break`) e acusa 11 de 20 seguras (`x="$(…)" || true`, por exemplo).
  Os números são da versão anterior a este delta.
- A base conta por função, não por sítio: trocar um sítio por outro da mesma forma na mesma função passa.
- A guarda é textual. Não vê: produtor externo grande (`cat`, `grep`) ligado a `head` ou `grep -q`; `awk -f arquivo`;
  programa em aspas duplas; leitor que fecha cedo depois de um estágio intermediário, salvo `awk` e `sed q`.
- Os 13 sítios da linha de base seguem com a corrida possível. Os 3 de `awk` têm produtor externo abaixo de 4096 bytes.
- O `_emit` segue matável por SIGPIPE: 4 a 6 falhas em 1500, com 1430 bytes e 1 CPU. Quase todos os usos são mensagem.
- Produção com a mesma forma fica fora (SAC-1346). Só de `awk` são 7 sítios em 6 arquivos; a mesma corrida está também em
  `ops/pr-merge-verified.sh:2056` (`printf | head -1`) e `ops/registry-pins.sh:89-90` (`grep -m1`).
- `diary-beat (c)` (execução 49715939185) é defeito de produção, diagnosticado pelo core: card KG-3 (local).
- SAC-1188: o aborto da própria família `corelay` não se reproduziu; quem morria era a `kg_gate_ci`.
- O ciclo formal abriu depois das curas. As etapas de `refine` a `work` fase 1 documentam o trabalho; não o guiaram.
- A cura do `kg_gate_ci` foi provada à mão (código antigo aborta em 5 de 5, o novo falha com nome); não há mutante na bancada.
- Os quatro revisores de branch do `/engineer:pre-pr` não rodaram; a leitura independente é a da passada isolada.
- As outras seis famílias e o pré-voo não se repetiram depois das curas nem do rebase. A máquina lenta foi simulada só com
  o `awk` atrasado, uma rodada por código; atraso em outros comandos não foi medido.
