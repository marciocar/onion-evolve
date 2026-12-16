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
- `kg_gate_ci`: o preparo que cai vira falha nomeada; antes matava o worker sem dizer o motivo.
- 11 leituras `printf | awk '…exit'` passam a here-string.
- Guarda nova na família `shell_pipefail_robustness`: leitor que fecha cedo onde o status arma. Os 14 sítios que sobram
  ficam em `_early_close_baseline`, por forma e função, e a lista só encolhe.
- O comentário do `_emit` dizia que ele era imune ao leitor que fecha cedo. Medido, não é; o texto foi corrigido.

## Achados

Passada ainda não feita: o core abre o refutador. O frontmatter fica em `PREENCHA` até lá.

## Mutantes

- `(MUT)` a forma curada volta ao `_act` de `currency_census`: acusada como NOVO, com a linha.
- `(MUT)` o `_mtag` de `publish` é curado sem baixar a linha de base: acusado como FROUXA.
- Linha de base vazia: todo sítio é acusado.
- A varredura acusa 6 fixtures das 5 formas e cala em 8 inofensivas.
- `(ot23-MUT)`, `(p-MUT)` e os demais de `load_lease` mordem.

## Famílias tocadas

No código de a13f2aeb2, uma por vez, pelo lease (passaram/puladas/falharam): `shell_pipefail_robustness` 8/0/0,
`currency_census` 68/0/0, `kg_gate_ci` 9/0/0, `dissect` 63/0/0, `forge` 10/0/0, `guard_io_classify` 6/0/0,
`load_lease` 92/0/0, `pr_merge_verified` 498/0/0. Total: 754. Pré-voo em 6dcac5425, no ambiente do
runner: verde, 803 casos em 10 famílias (as 8 mais `corpus_grep` e `kg_freshness`). A bancada completa é do CI.

## Limites declarados

- Falso positivo medido no arquivo inteiro: 0 em 14. De 562 ocorrências de `head`, 5 armam. Na versão da main, sem as
  curas, a varredura acha os 9 `awk` em atribuição ou função que este PR curou; os outros 2 eram argumento de `printf`.
- A guarda é textual. Não vê: produtor externo grande (`cat`, `grep`) ligado a `head` ou `grep -q`; `awk -f arquivo`;
  programa em aspas duplas; leitor que fecha cedo depois de um estágio intermediário, salvo `awk` e `sed q`.
- Os 14 sítios da linha de base seguem com a corrida possível. Os 3 de `awk` têm produtor externo abaixo de 4096 bytes.
- O `_emit` segue matável por SIGPIPE: 4 a 6 falhas em 1500, com 1430 bytes e 1 CPU. Quase todos os usos são mensagem.
- Produção com a mesma forma fica fora: 7 sítios em 6 arquivos, um deles em `ops/pr-merge-verified.sh`.
- `diary-beat (c)` (execução 49715939185) é defeito de produção, diagnosticado pelo core: card KG-3 (local).
- SAC-1188: o aborto da própria família `corelay` não se reproduziu; quem morria era a `kg_gate_ci`.
- O ciclo formal abriu depois das curas. As etapas de `refine` a `work` fase 1 documentam o trabalho; não o guiaram.
- A cura do `kg_gate_ci` foi provada à mão (código antigo aborta em 5 de 5, o novo falha com nome); não há mutante na bancada.
- Os quatro revisores de branch do `/engineer:pre-pr` não rodaram; a leitura independente é a da passada isolada.
