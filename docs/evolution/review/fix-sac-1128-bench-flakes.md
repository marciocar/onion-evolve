---
branch: fix/sac-1128-bench-flakes
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: 1d20cda990fd711b79476de5b3f749faee67abb19524d3502a7ac01c0da1a5b7
reviewed_code_sha256: e760c69347134690c270e9e8f03374712b3aaa623be87161a150c0fb01cc1bd1
reviewed_head: d3e14ddc69655e707309b099bfcfe96339daf2af
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 0
duration_min: 123
findings_fixed: 2
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "passada adversarial isolada (agente separado, só leitura, cópia própria)"
nota: "tokens: 0 é não medido; os números são da 2ª passada, e os 2 bloqueios da 1ª foram curados antes dela; dos 4 achados, c e d eram texto deste resíduo e foram corrigidos, a e b são limites declarados; duration_min é quase todo fila"
---

# Passada adversarial: `fix/sac-1128-bench-flakes`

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

1ª passada isolada, em 55574c8d7: REPROVADO, com 2 bloqueios, curados neste delta.

1. (bloqueio) O caso `(v2)` da `load_lease` ficou sem dente: o mtime 1 min à frente dava idade negativa, e até a carência
   0 passava. Cura: `date` de mentira no PATH; com 0 e 4 s o dono conta, com 5 s não. Mutantes: carência 0, carência 4 e `-gt`.
2. (bloqueio) Havia 1 falso positivo na linha de base, declarado como 0: `head run_diary_crumbs_selftests`, texto de
   `record_fail`. A regex tomava o `; rc=` de dentro das aspas por atribuição. Cura: atribuição dentro de aspas não conta.

2ª passada isolada, em d3e14ddc6: APROVADO, com 4 achados que não bloqueiam. O código não mudou depois dela.

- (a) O `_llr` não tem timeout. Limite declarado; a cura vai no card KG-46 (local, sobe ao Linear no sync).
- (b) A guarda nova cala em formas conhecidas e acusa uma segura. Limite declarado.
- (c) A contagem de `head` deste resíduo não se reproduzia. Corrigida.
- (d) O cabeçalho estava por preencher, e um limite já tinha sido medido. Corrigidos.

Medido pela 2ª passada, famílias inteiras, todas com rc 0 e 0 falhas: `shell_pipefail_robustness` 8, `guard_io_classify` 6,
`forge` 10, `kg_gate_ci` 9, `currency_census` 68, `dissect` 63, `load_lease` 98, `pr_merge_verified` 498 (com o `(ot23)`).
Com o `awk` atrasado em 0,4 s, a main falha em `(d)` e `(p3)`, e a branch em nenhum dos dois. Ela leu 10 mutantes: todos morrem.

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

- O `_llr` não tem timeout: com um lease quebrado que não re-julga a carga, o caso `(p)` não terminou em cerca de 4 min. A main
  tem o mesmo risco. A cura vai no card KG-46 (local, sobe ao Linear no sync).
- Das 585 ocorrências de `| head` no arquivo (`grep -oE '\| *head\b'`, igual em d95df5f40 e em d3e14ddc6), 4 armam. Nos 13 sítios
  da base, 0 falso positivo depois da cura; a 1ª versão tinha 14, com 1 falso.
- Formas plantadas pelo revisor: a guarda cala em 39 de 88 que deveriam ser acusadas (braço de `case`, `a+=()`, `$( )`
  aninhado, `|&`, `{ …; } | head`, `| tr | head`, `sed 5Q`, `while … break`) e acusa 11 de 20 seguras (`x="$(…)" || true`, por exemplo).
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
- A máquina lenta foi simulada só com o `awk` atrasado. Não foram medidos: `git` lento, CPU concorrente, a `load_lease` da 2ª
  passada e a `pr_merge_verified` inteiras com o `awk` lento, e a taxa do `(ot23)` na main. A 2ª passada não rodou o lint.
