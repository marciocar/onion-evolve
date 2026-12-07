---
branch: feat/baton-snapshot-alarms-615
pr: pendente
date: 2026-12-07
reviewed_diff_sha256: 9b3d196f965ab2490f4e30aef7c07d73262b08de63209c1a046939b8a593d462
reviewed_code_sha256: 6b582259872ffab25f94e1f96bc8fa51e54a7f332398446e8d943076ec7490cc
reviewed_head: 7ffe83279
findings_total: 8
findings_real: 8
findings_blocking: 0
tokens: 423611
duration_min: 6
findings_fixed: 6
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado (agente general-purpose, contexto novo, só leitura) em três passadas; e os quatro revisores do /engineer:pre-pr
nota: "tokens e duração somam as três passadas do refutador (122162+140808+160637 tokens; 221+64+61 s). Commit 7ffe83279 com --no-verify como checkpoint declarado: a REGRA 5 da base antiga, curada na origin/main antes do rebase."
---

# Passada adversarial: `feat/baton-snapshot-alarms-615`

## O que muda

O SAC-615 entrega o retrato do pulso da batuta para o painel da vps-ops e a leitura dos alarmes locais.

- `baton-pulse.sh --snapshot` grava `pulse-latest.tsv`, com cabeçalho fixo, e `pulse-latest.meta`, com `at`, `rc`,
  `sha`, `duration_s`, `state_sha`, `lines` e `gaps`. A gravação é atômica e com modo 0600.
- Uma rodada que falha ou sai parcial não substitui o retrato anterior. Sem a lista de peers, o retrato é gravado
  com `rc=3` (degradado).
- O leitor de `~/.local/state/onion/alarms/` segue o contrato do onion-vps-vaultwarden. As fontes esperadas vêm de
  `ops/alarm-sources.txt`, que é core-only.
- O ato `ops/baton-pulse-timer.sh` cria um timer de usuário que roda a cada 10 min. O `--apply` dele é veto do MOAT
  e fica com o maestro.
- A bancada ganha 18 casos com mutante na família `run_baton_pulse_selftests`.

## Achados

Primeira passada, sobre o diff antes do commit:

1. Alto, curado. A unit rodava sem `~/.local/bin` no PATH. O pulso não lia a lista de peers, e o retrato saía
   «ok» (`rc=0`) mesmo cego. Agora a unit leva `Environment=PATH=%h/.local/bin:…`, o retrato degradado sai com
   `rc=3`, e os casos sn5, sn5b e tm1 cobrem isso.
2. Médio, curado. `BATON_ALARM_DIR` e `BATON_ALARM_SOURCES` não eram declarados como override. Eles entraram na
   regex OVR.
3. Médio, curado. A fonte esperada ficava fixa no código. Nesta máquina, sem a pasta, o pulso acusava `NO_SUCCESS`
   em toda batida, e num adotante a acusação seria permanente.
   - O revisor do pré-PR mediu o lado do adotante.
   - A cura: as fontes vêm de `ops/alarm-sources.txt` (core-only). No core vale o contrato, por decisão do core em
     07/12, e o `NO_SUCCESS` diz que a pasta não existe.
   - Casos al5 e al5b.
4. Baixo, curado. No al3, o temporário com ponto passava por vacuidade. O nome agora termina em `.json`, e o al3b
   tem mutante.
5. Baixo, curado. O mutante do al2 era grosso demais. A fronteira agora é 26 h e 2 min contra 26 h exatas, com
   mutantes `+0.5` e `>=`.
6. Baixo, limite. O painel não lê `pulse-last-fail.meta` e acusa a falha pela idade do retrato (25 min). Fica com a
   vps-ops, que abre o card.

Segunda passada, sobre `35aac33f0`:

7. Baixo, curado em parte. O critério do degradado lia a prosa das lacunas e tinha um ramo morto. Agora lê a linha
   de máquina `measure\tsessions`, e sem ela também é degradado. O resto vai em limites.

Terceira passada, sobre `7ffe83279`:

8. Muito baixo, limite. Uma corrida no `listdir` emite `NO_SUCCESS` junto com `UNMEASURED`. A falha é fechada.

Revisores do pré-PR (branch-code-reviewer, test-planner, metaspec, docs). Curados:

- o trap antes do `mktemp`;
- `9>&-` no filho;
- `flock` ausente declarado;
- `listdir` protegido;
- `.json` que não é arquivo regular;
- o isolamento da bancada do cycle-classify;
- o cabeçalho e o Exit do script;
- o aviso de `rc≠0` no ato;
- os casos al1b e al4.

## Mutantes

Cada caso novo tem mutante provado por `_prove_mutation`. A família `baton_pulse` saiu verde isolada depois de cada
cura (rc 0). O pre-commit completo do 1º commit passou nas 129 famílias.

| caso | regra | mutante |
|---|---|---|
| sn1 | cabeçalho fixo | troca o cabeçalho |
| sn2 | falha não substitui | `if false` |
| sn3 | parcial não substitui | afrouxa o marcador |
| sn4 | conflito com `--quiet` | tira o conflito |
| sn5 | degradado | `_mrc=0` |
| sn5b | linha de máquina | `not peers_ok` → `False` |
| al1 | ilegível | `pass` |
| al1b | `changed` | tira o `ALARM_ACT` |
| al2, al2b | fronteira de 26 h | `+0.5`, `>=` |
| al3 | seção «Com o maestro» | cala a seção |
| al3b | temporário com ponto | tira o `startswith` |
| al4 | fora do contrato | `if True` |
| al5 | fontes por arquivo | lista fixa |
| al5b | `NO_SUCCESS` | `OK` |
| tm1 | PATH da unit | tira a linha |

## Limites declarados

- O degradado (`rc=3`) cobre a lista de peers principal e a parada ilegível. A lista de peers de uma pasta de config
  extra, o farol e o leitor de posse saem como lacuna, com `rc=0`. O timer não usa pasta extra.
- O painel não lê `pulse-last-fail.meta`; vai para a vps-ops.
- A ordem do rollout está no corpo do PR. A unit só se instala depois do ff do clone do vaultwarden e da 1ª gravação
  de `.last-ok`. Até lá, o pulso acusa `offsite-vaultwarden NO_SUCCESS` (pasta ausente), por contrato.
- Uma rodada manual em curso durante o `install --apply` segura a trava, e o ato acusa «não regravou».
- Uma corrida no `listdir` produz dizeres contraditórios, mas a falha é fechada.
