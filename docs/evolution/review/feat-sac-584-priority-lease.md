---
branch: feat/sac-584-priority-lease
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: 7be1d3050dbee1b99b715feea8626b1e901222ea25f1b93f4d5ae3e654966948
reviewed_code_sha256: 845d088f067c188651b476f9ae39aea2e46b7344178f9a1bf36c4b9ed755529f
findings_total: 33
findings_real: 30
findings_blocking: 10
tokens: 864799
duration_min: 39
findings_fixed: 22
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "Agente refutador separado (general-purpose), só leitura, sem o contexto da conversa, com mandato de refutar; não escreveu o código. Cinco passadas, cada uma sobre as curas da anterior: 1ª REPROVA (3 médios a altos), 2ª REPROVA (2 médios), 3ª REPROVA (o filho órfão e a regex), 4ª REPROVA (o Ctrl-C quebrado pelo 2º plano e o parser de shell), 5ª REPROVA só pelo trap da espera e APROVA o carimbo. A cura da 5ª (tirar o trap) volta o run à forma exata da origin/main. 6ª passada, sobre a cura do achado do CI (o aviso do plano de fatias): APROVA."
nota: "tokens somam as cinco passadas, medidos pelo harness: 195362 + 182927 + 136388 + 126845 + 137392 + 85785 (6ª passada incluída; uma 3ª passada anterior travou numa aprovação sem quem respondesse, foi parada e não entra na conta). duration_min é o relógio do harness (10 + 12 + 4 + 5 + 6 + 2 min). Incidente da 4ª passada, relatado pelo próprio refutador: um cd falho fez ele criar mut.py no checkout principal; ele apagou e o git status foi conferido limpo. O PR toca guarda (ops/load-lease.sh, .claude/hooks/, .claude/settings.json, lint-selftest.sh): o merge espera o maestro."
---

# Passada adversarial: `feat/sac-584-priority-lease`

## O que muda

Primeiro PR do card SAC-584, o gargalo de priorização medido na noite de 29/11:

- **(a) A classe vai no pedido de vaga de carga.** O `ops/load-lease.sh` aceita `--priority P1|P2|P3` ou
  `ONION_LOAD_PRIORITY`; sem classe, vale P3.
  - Quem passou a régua da própria classe deixa um bilhete `queue.<pid>`. Quem tem classe mais baixa cede enquanto
    houver bilhete vivo de classe mais alta.
  - O P1 retoma abaixo de HIGH, e não de RESUME, e conta N+1 vagas, com teto em `ONION_LOAD_SLOTS_MAX`.
  - Com load ≥ HIGH ninguém entra.
- **(b) O pulso da batida exige o despacho.** A linha `DESPACHAR: <card>` sai na 1ª linha (no TSV, `dispatch`) quando
  há, ao mesmo tempo:
  - vaga livre;
  - load abaixo de RESUME;
  - card pronto da sessão que roda o pulso, fora de drenagem.

  A linha não deixa o `--quiet` calar. O pulso grava o carimbo `last-pulse-<sessão>.tsv`. As vagas de agente contam
  os colegas de time vivos, que são processos `--agent-id <nome>@session-<prefixo>`.
- **(c) Um hook Stop cobra a batida.** `.claude/hooks/stop-baton-dispatch-guard.sh` barra:
  - o turno do `/loop` do `/meta:baton` que não rodou o medidor;
  - o turno que rodou o medidor, com o carimbo deste turno exigindo DESPACHAR, sem Agent aberto nem registro no card
    pelo `tm.sh`.
- **(d) A regra fica escrita.** O modo `/loop` do `baton.md` passa a dizê-la, e a doutrina da batuta e o preâmbulo dos
  agentes também.

## Achados do refutador

### 1ª passada: REPROVA

1. **O hook barrava o turno errado por carimbo alheio** (o restart-drain, um subagente com o mesmo id, a injeção `!`).
   Real, bloqueava. Curado: o caso do DESPACHAR exige que o turno tenha rodado o medidor, e o pulso não emite
   DESPACHAR para sessão em drenagem. Bancada: (s10) e (dp7).
2. **O anti-laço não segurava com o contador sem escrita, e a sessão ficava presa.** Real, bloqueava. Curado: sem
   contador, o hook sai 0 e avisa. Bancada: (s11).
3. **Inversão P2 contra P3 na faixa 12–15:** o bilhete do P2, que ainda esperava a carga, travava o P3. Real,
   bloqueava. Curado: o bilhete entra só depois da régua da própria classe e sai enquanto o processo volta a esperar a
   carga. Bancada: (p7).
4. **O DESPACHAR saía para card de sessão vizinha e se duplicava em toda sessão.** Real. Curado: o DESPACHAR é só da
   sessão que roda o pulso. Bancada: (dp6). Repassar à dona é a escada de escalada (card filho SAC-599).
5. **O +1 do P1 furava `SLOTS_MAX`.** Real. A 1ª cura ficou parcial (achado 17).
6. **Bilhete de outro namespace de PID e bilhete órfão.** Real. Curado: o bilhete grava o teto de espera do dono e
   cai com idade > teto + 60 s; o `run` apaga o bilhete no TERM/INT.
7. **O mutante do (p4) mordia por acidente, e o `_ll_outranked` falha aberto calado.** Real, não bloqueia. Não
   curado. Dívida declarada: erro dentro do `_ll_outranked` vira «não fui superado».
8. **A fixture do (s7) era irreal** (o feedback do Stop vem com `isMeta`). Real. Curado: o (s7) usa a forma medida e
   o (s7b), a forma sem `isMeta`.
9. **`or bool(DISPATCH)` era código morto** (DISPATCH ⊆ OFFERS). Real. Removido.
10. **Colisão de `queue.$$` entre subshells do mesmo pai.** Plausível, nenhum chamador faz isso. Não curado.
11. **Corrida de microssegundos no `status`.** Real, baixo. Não curado.
12. **Qualquer Agent aberto cumpre o DESPACHAR, e um `echo "tm.sh comment.add …"` também.** Real, baixo. Não
    curado: o hook mede o ato, não a intenção.
13. **Mensagem de usuário no meio do turno vira início de turno.** Plausível. Não curado.
14. **A classe é autodeclarada** (`ONION_LOAD_PRIORITY=P1`). Governança, não defeito de código. Fica visível no
    holder e no `status`.
15. **Bilhete mais velho que `ORPHAN_MAX` era apagado com o dono vivo.** Real. Curado pelo teto gravado no bilhete.

### 2ª passada: REPROVA

16. **A1: o trap do `run` segurava o TERM até o comando acabar e trocava o rc por 143.** Real, bloqueava. Curado:
    `trap - TERM INT` depois da pegada. Bancada: (p8).
17. **A2: a vaga do P1 não era monotônica** (barrado em load 11, admitido em 13). Real, bloqueava. Curado: N+1 em
    toda carga abaixo de HIGH, com teto em `SLOTS_MAX`. Bancada: (p1b).
18. **A3: com `SLOTS_MAX` 1 o P1 furava o teto.** Real. Curado pelo mesmo teto. Bancada: (p1c).
19. **A4: o pulso rodado por um colega de time com o próprio `--self` não vê o time do líder.** Real, baixo e
    latente (o colega sai UNREACHABLE e não recebe oferta). Não curado; vai como dívida na escada de escalada
    (SAC-599).
20. **A5: «rodou o medidor» era substring.** Real, baixo. Curado: a regex de invocação exclui grep, cat, sed e afins.
    Bancada: (s12).
21. **A6: o comentário dizia que a injeção `!` não cobra.** Real, baixo. Curado: o limite ficou declarado (no
    `/meta:baton` manual o DESPACHAR da injeção fica sem cobrança).

### 3ª passada: REPROVA

22. **A1-n: sem trap, o TERM ao wrapper deixava o filho órfão fora do lease.** Real, mas é **limite herdado da
    origin/main** (o `run` de lá não tinha trap; a 5ª passada mediu os dois iguais). A cura tentada (2º plano com sinal
    encaminhado) foi derrubada pela 4ª passada (achado 24). Vai como card filho SAC-608 (grupo de processo próprio).
23. **A5-a/b: a regex de «rodou o medidor» contava leitura como batida e não via `bash -c` nem aspas.** Real,
    bloqueava. A cura por parser de tokens foi derrubada pela 4ª passada (achado 25).

### 4ª passada: REPROVA

24. **O comando em 2º plano nasce com INT ignorado: o Ctrl-C parou de funcionar; o neto seguia órfão; o HUP não era
    coberto.** Real, alto. Curado voltando o `run` ao primeiro plano (a forma da origin/main).
25. **O parser de shell por tokens ainda errava** (aspas, heredoc, comentário, `if …; then`, `sudo`, `source`). Real,
    bloqueava. Curado trocando a heurística pelo sinal determinístico: o carimbo do pulso com hora no turno. Bancada:
    (s2), (s6b), (s10), (s12).
26. **O wrapper declarava 130 com o comando terminado normal.** Real, baixo. Some com a volta ao primeiro plano.
27. **Janela de corrida entre o 2º plano e o trap.** Plausível. Some com a volta ao primeiro plano.

### 5ª passada: REPROVA a espera, APROVA o carimbo

28. **O trap da fase de espera fazia o laço do chamador sobreviver ao Ctrl-C** (`exit 130` em vez de morrer pelo
    sinal). Real, médio. Curado: o trap saiu; o bilhete de quem morre é podado pelo pid (caso p4).
29. **O trap adiava o TERM até o fim do `sleep` da espera** (14 s contra 87 ms da origin/main). Real. Curado pelo mesmo
    movimento.
30. **O comentário do (s10) contradizia o caso.** Real, baixo. Curado.
31. **Riscos aceitos e declarados do carimbo:** qualquer pulso desta sessão no turno conta (restart, subagente, injeção
    `!`); estado diferente só com `BATON_STATE_DIR` inline ou `sudo`. Plausível, baixo.

### Achado do CI

32. **`shard-plan: (m)` reprovou no CI** (run 46308800462, job 5). O aviso do plano de fatias trunca a lista de famílias
    sem tempo em 12 nomes (`_sem[:12]`). Com a família nova `baton_stop_guard`, a `selftest_selection` caiu para a 14ª
    posição e sumiu do aviso. Real, bloqueava; a bomba era anterior a este PR (o corte em 12 cala qualquer família
    da 13ª em diante). Curado em `ops/testing/selftest-shard-plan.sh`: o aviso nomeia todas.

33. **6ª passada (APROVA): o caso (m) só pega a volta do corte por acaso**, porque hoje 12 famílias sem tempo vêm antes
    de `selftest_selection` na ordem alfabética. Real, baixo, não bloqueia. Não curado. Limite declarado: o caso poderia
    conferir o número do aviso contra a quantidade de nomes.

## Bancada

Cada caso roda contra a cópia limpa e contra um mutante que tem de reprovar.

- `load_lease`: (p1), (p1b), (p1c), (p2) a (p7), mais os casos antigos com as âncoras ajustadas.
- `baton_pulse`: (dp1) a (dp7), (cg2) e (cg2b).
- `baton_stop_guard`: (s1) a (s12), (s6b), (s7b), (s5b) e o registro (s9).

## Medido ao vivo

Antes da cura, a sessão líder com 5 colegas de time vivos saía «5 de 5 livres». Depois da cura, sai «0 de 5 … 5 por
colega(s) de time vivo(s)».

## Catraca

O PR toca caminhos de `_guard_paths` (`ops/pr-merge-verified.sh`): `ops/load-lease.sh`,
`.claude/validation/lint-selftest.sh` (linhas `fecho` do `moat-targets.tsv`), `.claude/hooks/` e
`.claude/settings.json`. O merge é do maestro.
