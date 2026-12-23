---
branch: feat/kg-vps-487-quick-new-family
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: 102373565f40e9a14323768a5ee3f1d2cc392c35142d55b837d3917ce0d8b8e3
reviewed_code_sha256: 9fc2d047d21388957b49c34be31f857384afe400b6da4e8de133512a3bda2122
reviewed_head: 5d883d3b82085dfee5cc9667c05733a4826dca82
findings_total: 28
findings_real: 28
findings_blocking: 4
tokens: 386789
duration_min: 33
findings_fixed: 23
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado no notebook, só leitura, cinco leituras por card; a última, sobre o 5d883d3b, que contém os dois, aprovou"
nota: "números somados dos dois cards: KG-vps-487 com 13 achados, 2 bloqueantes, 11 curados, 125494 tokens e 18 min; KG-vps-485 com 15, 2, 12, 261295 e 15 min; a guarda única da ponta rodou 34 famílias, 744 casos, 0 falhas"
---

# Passada adversarial: `feat/kg-vps-487-quick-new-family`

## O que muda

- A checagem rápida (`preflight-run.sh --quick`) roda também a família que ainda não tem tempo na tabela, com teto de 60 s
  para cada uma. Antes ela só a nomeava, e é justamente a que o PR acabou de escrever.
- Reprovou: vermelho, mesmo que estoure o teto depois. Passou do teto: «SEM VEREDITO», verde parcial, fora do cache.
- A bancada da própria checagem roda os mutantes em quatro filas, para caber no teto que ela cobra das outras.

## Achados

Bloqueantes, os dois curados com caso e mutante:

| Achado | Cura |
|---|---|
| A família que já tinha reprovado um caso e depois passava do teto saía rc 0, sem mostrar o ✗ | O ✗ no log reprova, com a linha do caso |
| A família que abortava sozinha com rc 124 saía como teto, rc 0 | O teto exige o rc E o aviso do `timeout` |

Dos 11 que não bloqueiam, 9 foram curados e 2 estão declarados abaixo. Nenhum aberto.

## Mutantes

39, com 33 casos, todos reprovados pela bancada.

## Limites declarados

- Um `timeout -v` de dentro da família que a aborte sob `set -e` ainda passa por teto, se nenhum ✗ saiu antes. Nenhuma
  família o usa hoje; está no cabeçalho do script.
- As famílias sem tempo na tabela rodam todas ao mesmo tempo, além dos quatro workers da rodada principal: só as vagas da
  máquina limitam.

## KG-vps-485: os casos que vazam para o ambiente, no mesmo PR


### O que muda

- Casos que afirmam a FALTA de uma variável de ambiente passam a limpá-la com `env -u`, e a exportam antes de propósito.
  Cinco famílias: `kg_gate_ci`, `pre_push`, `migrate_python_service`, `plugin_version_derived` e `assemble_plugin`.
- A `pre_push` roda num clone próprio e não apaga nem regrava mais o `onion-prefinalize-ok`, que mora no `.git` comum a
  todas as worktrees. Um caso novo fotografa o `.git` comum e reprova se a família escrever nele.
- O comentário do teto 52 da `selector_per_file` diz o que se mediu.

### Achados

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

### Mutantes

8, rodados pelo autor na `pre_push`, todos reprovados pela bancada. O refutador não os executou.

### Limites declarados

- Escrita da família no `.git` comum sem marca nenhuma (um `git config` no repo real) sai como de outra sessão; ref, objeto e
  índice não são vistos.
- Outra sessão que feche um PR neste mesmo HEAD, entre as fotos, sai como da família: é o lado seguro.
- No caso (a) da `kg_gate_ci`, o `env -u` é só higiene: o caso passa com ou sem ele.
