---
branch: fix/bench-gate-env-leak
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: ec231d72c4e162c08f6607faa26a805d02cbfc46a91874f1b3f8c00bb9d53df6
reviewed_code_sha256: e8f7146cc3d8c399fd107bcfdf513b6afe73bbfa08a96064cf79cd5a85fcce49
reviewed_head: 335aa3b1f7533d135c8ea5301d5ee1dc7758660b
findings_total: 15
findings_real: 15
findings_blocking: 2
tokens: 261295
duration_min: 15
findings_fixed: 12
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado no notebook, só leitura, cinco leituras; a última, sobre o 335aa3b1, aprovou"
nota: "15,3 minutos medidos pelo harness, arredondados; tokens são o contexto do refutador na última leitura; a bancada não rodou nos dois commits, que usam o checkpoint declarado do pre-commit"
---

# Passada adversarial: `fix/bench-gate-env-leak`

## O que muda

- Casos que afirmam a FALTA de uma variável de ambiente passam a limpá-la com `env -u`, e a exportam antes de propósito.
  Cinco famílias: `kg_gate_ci`, `pre_push`, `migrate_python_service`, `plugin_version_derived` e `assemble_plugin`.
- A `pre_push` roda num clone próprio e não apaga nem regrava mais o `onion-prefinalize-ok`, que mora no `.git` comum a
  todas as worktrees. Um caso novo fotografa o `.git` comum e reprova se a família escrever nele.
- O comentário do teto 52 da `selector_per_file` diz o que se mediu.

## Achados

Bloqueantes, os dois curados:

| Achado | Cura |
|---|---|
| O `env -u` do caso (f) da `plugin_version_derived` escondia um defeito do produto que o caso pegava | O (f) roda sem `env -u`: quem limpa a variável é o `materialize` |
| O juiz da foto acusava a família quando outra sessão fazia um merge com conflito | A foto olha uma lista fechada, com o caso `merge-alheio` |

Dos 13 que não bloqueiam, 10 foram curados, 1 está declarado e 2 seguem abertos:

- A `preflight_quick`, que veio da KG-vps-481 (checagem rápida), lê `Q_KG`, `Q_LINT`, `Q_FIX` e `Q_ONLY` do ambiente sem
  limpá-las. Só daria vermelho falso se alguém exportasse esses nomes. A cura vai no próximo PR com guarda, o da KG-vps-489
  (lint).
- A mensagem do commit 1 não cita `ONION_PLUGIN_VERSION_DERIVED` nem `ONION_PREPUSH_LINT`, que o diff também limpa. O texto
  do PR as cita.

## Mutantes

8, rodados pelo autor na `pre_push`, todos reprovados pela bancada. O refutador não os executou.

## Limites declarados

- Escrita da família no `.git` comum sem marca nenhuma (um `git config` no repo real) sai como de outra sessão; ref, objeto e
  índice não são vistos.
- Outra sessão que feche um PR neste mesmo HEAD, entre as fotos, sai como da família: é o lado seguro.
- No caso (a) da `kg_gate_ci`, o `env -u` é só higiene: o caso passa com ou sem ele.
