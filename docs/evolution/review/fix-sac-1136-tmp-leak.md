---
branch: fix/sac-1136-tmp-leak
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
nota: "revisão ainda não feita: os campos PREENCHA são do refutador, que o core abre"
---

# Passada adversarial: `fix/sac-1136-tmp-leak`

## O que muda

A bancada deixava cópias em `/tmp` (SAC-1136): 11.276 pastas em 2026-12-16, cerca de 31 GB por amostra. Cada processo da
bancada passa a ter uma raiz temporária só (`onion-bench.*`), exportada como `TMPDIR` e apagada no EXIT. O pai paralelo que
morre avisa os workers. `ops/docker-engine-migrate.sh` e `ops/workspace-adopt-sync.sh` tinham um trap que lia uma variável
`local` já extinta; agora ele grava o caminho ao ser armado.

## Achados

Pendente: o refutador ainda não leu este código.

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
- Só 30 famílias rodaram com a raiz nova. As demais ficam para o CI.
- A evidência de falha da `outbox_channel` (`outbox-severidade-*`) fica fora da raiz de propósito e sobra quando ela reprova.
- As pastas antigas não foram apagadas por este PR.
- As etapas do ciclo de `refine` a `task-check` foram registradas depois da cura. Elas documentam o trabalho; não o guiaram.
