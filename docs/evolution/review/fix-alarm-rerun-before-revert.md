---
branch: fix/alarm-rerun-before-revert
pr: pendente
date: 2026-12-11
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: 9
findings_real: 9
findings_blocking: 1
tokens: 138355
duration_min: 5
findings_fixed: 6
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: subagente refutador read-only isolado (material em mktemp -d, default REPROVADO)
nota: "SAC-1129. 1ª passada: REPROVADO (1 blocking). Curados o blocking e os achados 2, 5, 6, 7 (parcial) e 9; os achados 3, 4 e 8 ficam declarados como limites. Os tokens e a duração são os da 1ª passada."
---

# Passada adversarial: `fix/alarm-rerun-before-revert`

## O que muda

O alarme da main (`ops/testing/main-bench-alarm.sh`) passa a receber `--attempt`. Na tentativa 1, o revert que
ia sair é ADIADO (marcador `mode=rerun`). O workflow novo `onion-alarm-rerun.yml` (`workflow_run` da bancada
concluída em failure, na tentativa 1) chama `--request-rerun`, que pede `gh run rerun <id> --failed` só para o
alarme adiado daquele sha. Na tentativa 2: verde registra a intermitência numa issue de título fixo e não
reverte; vermelho reverte como antes. Sem `--attempt`, o comportamento é o legado.

O defeito medido que motivou a mudança: o run 48835223475 (push de c405a571a) reprovou na faixa 5 por
intermitência (`pr-merge-verified (ot23)`). Saiu o revert #1879, e a fila ficou travada por cerca de 1h. O
re-run passou. Medido também pela API dos attempts do mesmo run: o `rerun --failed` re-roda só a faixa
reprovada, e o `selftest-gate` e o `alarme-main` rodam de novo como dependentes. O artefato da faixa sobe sem
conflito de nome.

## Achados

1. **BLOCKING, curado.** O verde atrasado de um commit mais velho (A, intermitente) fechava o alarme e o
   revert de um commit mais novo (B, quebrado de verdade). O adiamento torna essa corrida comum. Cura: o verde
   só fecha a issue quando todo culpado e todo adiado é ancestral do sha verde (`git merge-base
   --is-ancestor`, depois de `git fetch origin main`); ilegível conta como não provado. Caso contrário, só
   comenta «FICA ABERTO» e mantém os reverts. 2ª forma do mesmo achado: o `--request-rerun` passa a procurar
   também na última issue fechada. Caso (k6) e (k7).
2. **Non-blocking, curado.** O `--request-rerun` calava quando a leitura da issue falhava. Agora: nenhum alvo
   e leitura falha ⇒ rc 1, com o comando manual. Caso (k7).
3. **Non-blocking, limite declarado.** O adiado pendente não conta como culpa para o commit filho que herda a
   quebra: o filho também adia e gasta um re-run próprio.
4. **Non-blocking, limite declarado.** O vermelho da tentativa 2 de A, depois do verde de um descendente,
   abre alarme novo contra A.
5. **Non-blocking, curado.** Pedido de re-run em dobro (evento repetido ou job refeito). Agora a tentativa
   viva do run é lida (`gh run view --json attempt`) e, se for maior que 1, não pede. Caso (k7).
6. **Non-blocking, curado.** O caso (h) casava `actions` com `actions/checkout`. Agora ele confere
   `permissions.actions: write` e os valores `'failure'`, `'main'` e `'push'` do `if:`.
7. **Non-blocking, parcial.** Cobertura: entraram (k6) (corrida), (k7) (leitura falha, issue fechada, evento
   repetido) e (k4) com família nova sobre o main vermelho. Ficam sem caso o adiamento nos modos `new` e
   `older` (o caminho é o mesmo `DO_REVERT=1`, já coberto pelo M1).
8. **Non-blocking, limite declarado.** Sem guardião de tempo: se o `workflow_run` não disparar, o revert não
   sai sozinho. A issue diz o comando manual e o prazo (~30 min).
9. **Non-blocking, curado (era anterior à mudança).** O assunto do commit e o rótulo do caso podiam forjar um
   marcador `<!-- onion-alarm … -->` no post do bot. Agora `_defang` neutraliza `<!--` e `-->`.

## Mutantes

Por `ops/mutate-and-restore.sh`, na família `two_tier_bench` com STRICT:

- M1: tirar o adiamento (`if false && …`) ⇒ morto em (k1) e (k3).
- M2: pedir o re-run sem o marcador do sha ⇒ morto em (k2).
- M3: contar o `rerun` como família conhecida ⇒ **sobreviveu** ao 1º (k4), que foi reforçado com o caso
  «família nova sobre o main vermelho»; depois do reforço, morto em (k4).
- M4 (a cura do blocking): tirar a guarda de ancestralidade do caminho verde ⇒ morto em (k6).
- A linha de base: `two_tier_bench` em STRICT, verde (k1 a k7 e o (h)).

## Limites declarados

- **Não medível localmente:** o disparo real do `workflow_run` e o `gh run rerun` no GitHub. A semântica do
  `rerun --failed` (só a faixa reprovada, mais o gate e o alarme como dependentes) foi medida no run
  48835223475. A estrutura YAML é conferida pelo caso (h). O CI mede o fluxo inteiro no próximo vermelho real
  da main.
- Os achados 3, 4 e 8 acima.
