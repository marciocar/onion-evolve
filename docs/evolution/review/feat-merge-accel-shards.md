---
title: 'Resíduo — a bancada do CI recalibrada: a selftest_lanes partida, a tabela re-medida e 8 faixas (SAC-625, cura B)'
date: 2026-11-30
branch: feat/merge-accel-shards
reviewed_diff_sha256: b00880d2d1cb9c71047a1df631640b4aabe89f1bcf893b68fe920a703c90a1d5
reviewed_code_sha256: 94ca3681de043633046b81d327e8ac246eb069ffbd788843a73e61a6f12bd0f3
findings_total: 9
findings_real: 4
findings_fixed: 4
tokens: 90733
duration_min: 120
verdict: FIXED
elenxo: true
elenxo_isolado: true
nota: >-
  SAC-625, cura B (ordem aprovada pelo core: A → B → trem → C). A parede de cada faixa do CI é
  max(família mais cara, soma serial ÷ 3,7), conferido em 21 faixas de 3 runs. A selftest_lanes era o piso do
  seletivo; a tabela de tempos subestimava 12 a 29%. Grafo: E_SELFTEST_LANES_PARTIDA_E_TABELA_REMEDIDA_2026_11_30
  em docs/evolution/research/merge-accel-2026-11/merge-accel-2026-11.kg.yaml.
---

# Resíduo — REGRA 56 (PR aberto carrega RESÍDUO da passada adversarial)

## O que mudou

1. **A selftest_lanes partida em duas famílias.** Os casos (0)–(g2), na bancada real, ficam na
   `selftest_lanes`. Os casos (h)–(t4), na cópia hermética com famílias sintéticas, vão para a nova
   `selftest_lanes_hermetic`. As duas metades não dividem estado: nenhuma variável da 1ª é lida na 2ª, e a 2ª
   cria a própria cópia e a apaga. A nova entra no núcleo local, e as guardas do núcleo passam a exigir as duas.
2. **A tabela `ops/testing/selftest-family-times.tsv` re-medida** com 11 runs completos de 28 a 30/11. A
   `selftest_lanes` (834 s) foi dividida em 292 + 542 s, na razão medida local (508 s : 961 s).
3. **O plano do CI vai a 8 faixas, com o corte de pesada em 0,6.** Com a tabela nova, 7 faixas projetavam
   961 s na pior faixa, acima do orçamento de 897 s (65% do teto) que o caso (h) da `shard_plan` cobra. Com 8
   faixas e o corte 0,6, a projeção é de 776 s, o piso da `kg_backlog` sozinha.

## Cobertura idêntica (a prova)

A família antiga e as duas novas rodaram na mesma máquina. Os ✓ da antiga e a união dos ✓ das novas são os
mesmos 30 casos. A única diferença é a contagem de famílias que os casos (a) e (b) imprimem, de 365 para 366.
Mutante da prova: tirar o caso (n2) da união faz a comparação acusar.

## Passada adversarial (revisor independente, sem a minha conclusão)

| # | Achado | Veredito | Cura |
|---|---|---|---|
| 1 | com a tabela re-medida, o caso (h) da `shard_plan` reprova: 9 pesadas para 7 faixas, e a separação desliga | real | 8 faixas e corte 0,6 ⇒ 776 s |
| 2 | `testing-inventory.md` defasada (365 → 366 famílias) | real | regenerada pelo pr-finalize |
| 3 | nenhuma guarda exigia a `selftest_lanes_hermetic` no núcleo; o `grep -q selftest_lanes` casava as duas | real | as três guardas exigem as duas, por nome inteiro |
| 4 | base defasada | nit | rebaseada antes da cura |
| 5–8 | prosa: descrição da `selftest_lanes` no núcleo, `defs` sem uso | nit | curados (descrição e `defs`) |

## Mutantes (`ops/mutate-and-restore.sh`)

| Mutante | Resultado |
|---|---|
| B1 o workflow volta a 7 faixas | morreu: (h) da `shard_plan`, pior faixa 1298 s acima do orçamento de 897 s |
| B2 o corte de pesada volta a 0,5 | morreu: (h) com 938 s e (n) com 9 pesadas para 8 faixas |
| B3 a `selftest_lanes_hermetic` sai do núcleo local | morreu: (e) e (i) da `selector_per_file` |

Defeito pré-existente achado pelo pré-voo e curado aqui: os casos (g)/(g2) da `machine_slots` rodam um
pr-finalize num sandbox, mas DENTRO do pré-voo de um pr-finalize real a marca `ONION_IN_PREFLIGHT` vazava, o
pré-voo do sandbox se pulava e os dois reprovavam sem defeito no SUT. Cura: `env -u ONION_IN_PREFLIGHT` no sandbox.
Prova: com `ONION_IN_PREFLIGHT=1` no ambiente, o código antigo reprova (g)/(g2), que foi o que o pré-voo mostrou, e
o novo passa 10/10.

O caso (n) da `shard_plan` passou a ler o corte do próprio script, em vez de um 0,5 fixo, que divergiria do plano
em silêncio na próxima recalibração.

## Ganho esperado (projeção; a medida real é o CI deste PR)

- Seletivo de 184 famílias: de 21–23 min para ~10 min.
- Completa: a pior faixa projetada cai de 961 s para 776 s.

## NÃO-VERIFICADO

- A queda real no runner: só o CI deste PR e os dos PRs seguintes medem.

## Recarimbo do selo de código (migração da fórmula do #1812, 2026-12-01)

O pr-finalize recusou com «o CÓDIGO mudou depois da revisão» (`2e4323c314e7 → 94ca3681de04`). A causa é a troca
da fórmula do `onion_codehash` (ab9c8ec3e, depois d5512a978), não código novo. Prova, numa worktree destacada no
head revisado original (`bcc83c1bd`, base `2a1e1c6c7`), com a lib de cada versão:

```bash
git show ab9c8ec3e^:.claude/validation/onion-regen-lib.sh > lib-old.sh   # fórmula do selo (patch-id)
git show d5512a978:.claude/validation/onion-regen-lib.sh  > lib-new.sh   # fórmula da main atual
git worktree add --detach wt bcc83c1bd
cd wt && bash -c 'source ../lib-old.sh; onion_codehash docs/evolution/review/feat-merge-accel-shards.md'
cd wt && bash -c 'source ../lib-new.sh; onion_codehash docs/evolution/review/feat-merge-accel-shards.md'
```

| Fórmula | Head | Hash |
|---|---|---|
| antiga (`ab9c8ec3e^`) | `bcc83c1bd` (revisado) | `2e4323c314e74a623016a81dd71f658743e292c3485d17091339e3b1097cfcf3` = o gravado |
| nova (`d5512a978`) | `bcc83c1bd` (revisado) | `94ca3681de043633046b81d327e8ac246eb069ffbd788843a73e61a6f12bd0f3` |
| nova (`d5512a978`) | rebaseado sobre `da68a1591` | `94ca3681de04…` (o que o pr-finalize mediu) |

A antiga bate com o gravado e a nova, no mesmo head, bate com o rebaseado: o código não mudou. O `git range-diff`
dos 3 commits também mostra o commit de código idêntico (`=`), só a projeção `testing-inventory.md` difere.
Selo novo gravado com a fórmula nova; sem nova passada adversarial (não houve delta de código).
