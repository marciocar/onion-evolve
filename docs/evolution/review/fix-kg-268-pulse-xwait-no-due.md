---
branch: fix/kg-268-pulse-xwait-no-due
pr: pendente
date: 2026-12-22
reviewed_diff_sha256: 4ef9122328cf664481c8971ee84f6755b2d3abf6e93437a19c23c737db9cf1a6
reviewed_code_sha256: 6d437aef86846f50a4b078e5d36fcf50f3f143414e7bddda948f4baec5572eb2
reviewed_head: 1b2321ffe
findings_total: 9
findings_real: 4
findings_blocking: 1
tokens: 90073
duration_min: 25
findings_fixed: 1
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "opus: 1ª passada isolada (d09cc8869, REPROVADO, 1 bloqueio), 2ª passada isolada só da cura (1b2321ffe, APROVADO); as 4 checagens do pre-pr feitas pelo agente de execução"
nota: "tokens e duração são da 2ª passada (90073 tokens, ~25 min, ~20 de espera de carga); a 1ª: 98291 tokens, ~2 min. Contagem somada: 1ª 6 analisados/3 reais/1 bloqueante, 2ª 3 analisados/1 real/0 bloqueante. O reviewed_head 1b2321ffe é anterior ao rebase sobre 886cea6c7; o código é o mesmo (be7d0b6f4)."
---

# Passada adversarial: `fix/kg-268-pulse-xwait-no-due`

## O que muda

No `baton-pulse.sh`, na fila de dono declarado, o `x_wait:` do nó passa a valer com ou sem `x_due`. Antes, a checagem
só existia dentro do ramo do `x_due` futuro, e um nó parado pelo maestro sem data (o caso real foi
`Q_PURPOSE_IN_GRAPH_CONTRACT_1117`) voltava como fila e fazia a sessão dona sair `IDLE_WITH_QUEUE`. A regra do título
(`WAIT_TITLE`) continua valendo só com `x_due` futuro, como antes da branch.

Bancada (família `baton_pulse` do `lint-selftest.sh`): caso (cr2), nó com `x_wait` e sem `x_due` fora da fila e contado
em «espera declarada», com o mutante da forma antiga; caso (cr3), nó sem data com título de prosa («esperando») que
segue na fila, com o mutante da forma do bloqueio; mutante do (cr) re-ancorado. Família rc 0, 402 passaram, 0 falharam
(rodada pelo agente e de novo pela 2ª passada).

As 4 checagens do pre-pr (metaspec, código, documentação, testes) foram feitas pelo agente de execução, por ser diff
pequeno: o cabeçalho do script descreve a regra nova; a doutrina da batuta (cláusula 11) já prometia que o `x_wait`
vale; os 4 critérios do card estão cobertos por (cq), (cr), (cr2) e pela família verde.

Pré-voo: estrito das famílias do diff na VPS, rc 0, 569 passaram (head bf29b6c6, antes da cura); depois da cura, a
família `baton_pulse` rc 0 e a faixa local do pre-commit com 1911 passaram e 1 falhou, o `selector-per-file (a)`,
herdado. Na completa medida pelo notebook no head bf29b6c6 (rc 1, 11661 ✓ · 4 ✗ · 7 ⊘), os 4 ✗ são herdados da base:
`plugin-bundle (a)` e `(b2)`, `selector-per-file (a)` e `act-trace (b)`. Recibo do notebook c9bb00501a98, sha256
1f44b59127c238753d2ab519eff6c64c400cc54d5fcbf4d603a1a0d0346cca84.

## Achados

1ª passada (d09cc8869):

1. (blocking) O título passou a valer como espera nos nós sem `x_due`, o que o card não pedia. cenário: o nó
   `Q_BATON_IDLE_SESSIONS_1112` (owner core, sem data) tem o título «sessões ficam ociosas esperando algo…», que é uma
   pergunta aberta; `\besperando\b` casava e o nó saía da fila. **Curado** em 1b2321ffe: o `WAIT_TITLE` voltou para
   dentro do ramo do `x_due`; caso (cr3) com mutante.
2. (non-blocking) Nenhum caso cobre a regra do título em nó com data. Vai em limites.
3. (non-blocking) A contagem «nós open com owner: maestro» exclui os nós do maestro em espera. Vai em limites.

Descartados na 1ª: caminho de volta à fila pelo `NODE_LABEL` ou `ADV` (o `continue` vem antes); âncora do (cr2) não
casar (casa 1 vez); (cp), (cq) e (cr) mascararem regressão.

2ª passada (1b2321ffe): bloqueio curado, os três mutantes morrem, família rc 0 com 402 passaram.

4. (non-blocking) O (cr3) confere a contagem «nós 2», não a presença do nó na fila do dono. Vai em limites.

Descartados na 2ª: falta de caso de título com data (limite já declarado, não reaberto); casamentos de «fail» no log
que são nomes de casos «fail-closed».

## Mutantes

- (cr) apaga a linha do `x_wait`: morre (o D_WAIT entra na fila).
- (cr2) põe o `x_wait` de volta dentro do `if _due:` (forma antiga): morre (o D_WAIT_NODUE volta à fila).
- (cr3) leva o `WAIT_TITLE` para fora do ramo do `x_due` (forma do bloqueio): morre («nós» vai de 2 para 3).

## Limites declarados

- A regra do título para nós (`WAIT_TITLE` no `label`, com `x_due` futuro) não tem caso de bancada; só o `x_wait` está
  protegido por mutante.
- A contagem «nós open com owner: maestro» do pulso deixa de fora os nós do maestro em espera declarada, agora também
  os sem data.
- O caso (cr3) prova que o título sem data não conta como espera, mas não afirma a presença do nó na fila do dono.
