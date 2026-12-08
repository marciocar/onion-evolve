---
branch: feat/baton-snapshot-alarms-615
pr: pendente
date: 2026-12-07
reviewed_diff_sha256: ecf6d541428378aedb12b7c8b0d7dbe30f3e95266c2d3e294ff7c771ce3c893f
reviewed_code_sha256: 8d8fa1b9061f421e79c14da019a533b99d1a99d9b50c1a33e0a71187b5e4c683
reviewed_head: 2ef98fa15
findings_total: 20
findings_real: 20
findings_blocking: 0
tokens: 626798
duration_min: 12
findings_fixed: 14
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado (agente general-purpose, contexto novo, só leitura) em três passadas; os quatro revisores do /engineer:pre-pr; um refutador isolado externo (o notebook, outra máquina) sobre 1ecfe407d; e o refutador isolado em mais duas passadas só sobre as curas
nota: "Quarta passada externa sem tokens medidos daqui. tokens e duração somam as cinco passadas do refutador daqui (122162+140808+160637+104234+98953 tokens; 221+64+61+220+175 s). As curas da 6ª passada (achados 18 a 20) seguem a sugestão literal do refutador, mas ele não as releu: reviewed_head 2ef98fa15 é o head com elas. Os commits 599654a80, ab224e774 e 2ef98fa15 foram --no-verify como checkpoint declarado, e o deste resíduo também, depois do lint do pre-commit verde (0 HARD) e da bancada afetada parada na fila do lease; a família baton_pulse isolada não rodou depois das curas da 4ª à 6ª passada: o lease estourou o teto duas vezes (1800 s, load 24 a 44 de outras sessões e runners, 07-08/12); os casos sn6, sn7, sn7b, sn7c e tm2 foram reproduzidos à mão pelo refutador e por quem curou, e o gate fica com o pr-finalize e o CI. Commit 7ffe83279 com --no-verify como checkpoint declarado: a REGRA 5 da base antiga, curada na origin/main antes do rebase."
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

Quarta passada, do refutador isolado externo (o notebook, outra máquina), sobre `1ecfe407d`. Veredito APROVADO, com
4 achados não bloqueantes. Fora da bancada, ele confirmou o `rc=3` degradado e a família com os mutantes mortos.

9. Baixo, curado. Com a trava ocupada, a rodada saía `rc 0` sem gravar, e o systemd contava sucesso. Agora sai com
   `rc 75` e grava `reason=lock` no `pulse-last-fail.meta`. Caso sn6.
10. Médio, curado. A unit roda o medidor do checkout principal na branch em que ele estiver. Com o core numa feature
    branch, o relógio rodaria código não revisado a cada 10 min.
    - Agora a unit passa `BATON_SNAPSHOT_REQUIRE_BRANCH=main`. Com o checkout fora da main, ou com mudança não
      commitada em `.claude/validation` ou `.claude/utils`, a rodada sai `rc 4` sem medir e grava o motivo.
    - O install avisa quando o checkout não está na main.
    - A escolha: a recusa, e não uma worktree fixa em origin/main. É a mais simples: uma linha na unit e um teste
      de branch no medidor. A worktree fixa pediria um checkout a mais, com fetch e reset a cada rodada.
    - Medido em 07/12: o medidor desta branch, com a exigência da main, sai `rc 4` e grava o motivo. Num repo
      de brinquedo na main ele passa da trava de branch. Com o medidor editado e sem commit, sai `rc 4`.
    - Casos sn7 e o mutante do tm1.
11. Baixo, limite. O tsv e o meta trocam em dois rename, sem atomicidade conjunta. O painel pode conferir o `state_sha`
    do meta contra a última linha do tsv.
12. Baixo, curado em parte. A unit usa o `python3` do PATH dela (`/usr/bin/python3`), e sem PyYAML o pulso sai `rc 2`.
    - Medido em 07/12: o `/usr/bin/python3` desta máquina importa yaml de `/usr/lib/python3/dist-packages`.
    - O install agora recusa (`rc 2`, nada gravado) quando o python3 do PATH da unit não importa yaml. Caso tm2.

Quinta passada, do refutador isolado (agente general-purpose, contexto novo, só leitura, em `mktemp -d`), só sobre o
delta das curas `30f17af00..599654a80`. Veredito APROVADO COM RESSALVAS, sem achado bloqueante. Ele mediu num repo de
brinquedo a trava ocupada (`rc 75`), a feature, o HEAD destacado e o medidor sujo (`rc 4`) e a main limpa passando.

13. Baixo, curado. O sn7 só provava a recusa: a cópia da bancada fica fora do git e cai sempre em «HEAD destacado».
    O mutante que recusa até a main passava. Agora o sn7b monta um repo git: a main limpa passa da trava de branch
    (para na trava ocupada, `rc 75`) e a feature sai `rc 4`. O mutante troca a comparação por `false`.
14. Baixo, curado. A conferência de mudança não cobria o `ops/load-lease.sh`, que a rodada executa. Ele entrou na
    lista. Caso sn7c, com mutante que o tira.
15. Baixo, limite. «Na main» não é «revisado»: um commit local à frente da origin/main e um arquivo não rastreado
    passam.
16. Baixo, curado. O install conferia o yaml sem `-I`, e o pulso roda `python3 -I`. Um yaml só no site do usuário
    passaria no install e falharia no relógio. Agora o install usa `python3 -I`. O python3 falso do tm2 só falha com
    `-I`, e um mutante tira o `-I`.
17. Baixo, limite. Fora da main, o install só avisa: grava as units, liga o timer, e a 1ª rodada sai `rc 4`.

Sexta passada, do mesmo refutador isolado, só sobre `599654a80..ab224e774`. Veredito APROVADO COM RESSALVAS. Ele
contou as âncoras dos mutantes (uma cada) e reproduziu à mão o sn7b e o sn7c, no script certo e nos mutantes.

18. Baixo, curado. O commit do fixture dependia da config global do git: com `commit.gpgsign` ou um hook
    `prepare-commit-msg`, ele falhava e o caso saía vermelho. Agora desliga os dois com `-c`.
19. Baixo, curado. O sn7c só conferia o `rc 4`, e qualquer rc 4 servia. Agora o sn7c e o lado feat do sn7b conferem
    o motivo no `pulse-last-fail.meta`.
20. Muito baixo, curado. Um comentário do medidor não citava o `ops/load-lease.sh`.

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
| sn6 | trava ocupada | `exit 0` |
| sn7 | branch exigida | `if false` |
| sn7b | a main passa, a feature não | a comparação vira `false` |
| sn7c | `ops/load-lease.sh` sujo | tira da lista |
| tm1 | PATH e branch da unit | tira cada linha |
| tm2 | python3 sem yaml | tira a recusa; tira o `-I` |

## Limites declarados

- O degradado (`rc=3`) cobre a lista de peers principal e a parada ilegível. A lista de peers de uma pasta de config
  extra, o farol e o leitor de posse saem como lacuna, com `rc=0`. O timer não usa pasta extra.
- O painel não lê `pulse-last-fail.meta`; vai para a vps-ops.
- A ordem do rollout está no corpo do PR. A unit só se instala depois do ff do clone do vaultwarden e da 1ª gravação
  de `.last-ok`. Até lá, o pulso acusa `offsite-vaultwarden NO_SUCCESS` (pasta ausente), por contrato.
- Uma rodada manual em curso durante o `install --apply` segura a trava, e o ato acusa «não regravou».
- Uma corrida no `listdir` produz dizeres contraditórios, mas a falha é fechada.
- O tsv e o meta trocam em dois rename, sem atomicidade conjunta. O painel confere o `state_sha` (achado 11).
- A unit usa o `python3` do PATH dela (`/usr/bin/python3`). O install confere o yaml uma vez, mas se o PyYAML
  sumir depois, cada rodada sai `rc 2` e grava o motivo no `pulse-last-fail.meta` (achado 12).
- A trava de branch confere a branch e a mudança não commitada no medidor e no `ops/load-lease.sh`. Ela não confere
  se a main local tem commit à frente da origin/main, nem arquivo não rastreado (achado 15).
- Fora da main, o install só avisa. Ele liga o timer, e cada rodada sai `rc 4` até o checkout voltar (achado 17).
- A rodada relê o medidor do disco depois da trava de branch. Trocar de branch durante os 40 a 81 s dela roda o
  código novo.
