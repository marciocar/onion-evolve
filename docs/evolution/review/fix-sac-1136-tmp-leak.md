---
branch: fix/sac-1136-tmp-leak
pr: pendente
date: 2026-12-16
reviewed_diff_sha256: 79166d93ee9803e166302fd01dfe336fb962ee31a468e8ee582f1733b7b48fd9
reviewed_code_sha256: 160205328b42a36663c75e5c5fa28b2afd955a864e9d2edb1b50e2be2c108ce8
reviewed_head: 528e64a97
findings_total: 5
findings_real: 5
findings_blocking: 0
tokens: 0
duration_min: 91
findings_fixed: 1
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "passada adversarial isolada (agente separado, só leitura)"
nota: "tokens: 0 é não medido; nenhum achado bloqueia: o (c) era texto deste resíduo e foi corrigido, os outros quatro são limites declarados"
---

# Passada adversarial: `fix/sac-1136-tmp-leak`

## O que muda

A bancada deixava cópias em `/tmp` (SAC-1136): 11.276 pastas em 2026-12-16, cerca de 31 GB por amostra. Cada processo da
bancada passa a ter uma raiz temporária só (`onion-bench.*`), exportada como `TMPDIR` e apagada no EXIT. O pai paralelo que
morre avisa os workers. `ops/docker-engine-migrate.sh` e `ops/workspace-adopt-sync.sh` tinham um trap que lia uma variável
`local` já extinta; agora ele grava o caminho ao ser armado.

## Achados

A passada isolada leu o `528e64a97` e aprovou: 5 achados, nenhum bloqueia. O código não mudou depois dela.

- (a) `TMPDIR` relativo vaza a raiz. Limite declarado; a cura vai em card próprio.
- (b) O conserto do trap nos dois scripts de `ops/` não tem caso próprio. Limite declarado; vai no mesmo card.
- (c) Este resíduo dizia que só 30 famílias tinham rodado, e o pré-voo completo já tinha rodado todas. Corrigido aqui.
- (d) O neto solto que recria a raiz depois do `rm` não estava declarado. Declarado abaixo.
- (e) O comentário do código sobre o INT é amplo demais. Declarado abaixo.

Medido pela passada, sobras na `main` e no head: kg_ratchet_direction 37 e 0, docker_engine_migrate 13 e 0, kg_verification
8 e 0, a2a_verify 5 e 0. TERM no meio da a2a_verify: 81 na `main`, 0 no head. Ela matou 10 mutantes.

## Mutantes

Família `bench_tmp_root`, 3 casos e 4 mutantes, todos mortos:

- (a) fim normal: sem a raiz (`noroot`) e sem o desvio do `TMPDIR=/tmp` (`noliteral`) sobra pasta.
- (b) TERM no meio da família: a limpeza só no fim normal (`normalonly`) passa em (a) e deixa sobra aqui.
- (c) TERM no pai com 2 workers: o pai que não avisa os workers (`orphanworkers`) deixa as raízes no ar.

Sobras por família num `TMPDIR` isolado, antes e depois: vendor_branch 39 e 0, kg_ratchet_direction 37 e 0,
docker_engine_migrate 13 e 0, kg_verification 8 e 0, a2a_verify 5 e 0, de_identification 3 e 0, mutant_leftover 1 e 0.

## Limites declarados

- `kill -9` não roda trap: a raiz sobra em `/tmp`, com nome próprio (`onion-bench.*`).
- Script que a bancada roda sob `env -i` perde o `TMPDIR` e usa `/tmp` direto; se não limpar, a pasta sobra.
- A `kg_writer_backup` reprova 11 casos sob `nohup`, que faz os filhos herdarem o HUP ignorado, e a família testa o HUP.
  Reproduzido em 2026-12-16 com o mesmo código: 11 falhas com `nohup`, 36 de 36 sem ele. Não foi medido na `main`.
- O pré-voo completo rodou todas as famílias com a raiz nova no `528e64a97`: 10.708 casos, verde. A contagem de sobras antes
  e depois só foi feita nas famílias listadas acima.
- `TMPDIR` relativo: a limpeza faz `cd /` antes do `rm`, o caminho deixa de resolver e a raiz sobra.
- O conserto do trap em `ops/docker-engine-migrate.sh` e `ops/workspace-adopt-sync.sh` não tem caso próprio na bancada.
- Processo neto solto, ainda vivo depois do `rm`, pode recriar a raiz, e ninguém a apaga de novo.
- O comentário da bancada diz que o bash roda o EXIT na hora ao morrer por INT, mesmo esperando filho. Não vale para o INT
  mandado só ao pai serial: ele espera o filho acabar (90 s no teste) e sai 0, igual à `main`.
- A passada não mediu: `kg_writer_backup` sob `nohup`, `kill -9`, `env -i` e `vendor_branch` na `main`.
- A evidência de falha da `outbox_channel` (`outbox-severidade-*`) fica fora da raiz de propósito e sobra quando ela reprova.
- As pastas antigas não foram apagadas por este PR.
- As etapas do ciclo de `refine` a `task-check` foram registradas depois da cura. Elas documentam o trabalho; não o guiaram.
