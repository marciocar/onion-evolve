---
branch: fix/alarm-rerun-before-revert
pr: pendente
date: 2026-12-11
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: 22
findings_real: 22
findings_blocking: 3
tokens: 398246
duration_min: 11
findings_fixed: 14
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: subagente refutador read-only isolado (material em mktemp -d, default REPROVADO)
nota: "SAC-1129. Duas passadas isoladas, cada uma com material novo em mktemp -d. 1ª: 9 achados, REPROVADO (1 blocking). 2ª, sobre o 6d1b27446: 7 achados, REPROVADO (1 blocking novo). 3ª, sobre o 719bf7eea: 6 achados, REPROVADO (o blocking da 2ª curado só no pedido, e aberto no vermelho da tentativa 2). Os três blocking foram curados, com caso e mutante cada. Os tokens e a duração somam as três passadas."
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

### 2ª passada (sobre o commit 6d1b27446)

1. **BLOCKING, curado.** Um vermelho atrasado reabria o alarme com o main já verde. Sequência: A adiado; B,
   descendente de A, passa e fecha a issue; o pedido de A acha o `rerun` na issue fechada e pede o re-run; a
   tentativa 2 vermelha de A abre alarme novo e reverte com o main verde. Cura: o `--request-rerun` não pede
   quando a issue traz o verde (`mode=green sha=`) de um DESCENDENTE do sha; nesse caso só comenta «superado».
   O workflow de re-run faz checkout com `fetch-depth: 0` para medir a ancestralidade. Caso (k7): superado ⇒
   não pede; verde de ancestral ⇒ pede.
2. **Non-blocking, curado.** Com a issue ilegível, o caminho verde fechava sem provar nada. Agora ilegível
   conta como não provado e a issue fica aberta. Caso (k6b).
3. **Non-blocking, curado.** A falha ao listar as issues fechadas calava o pedido. Agora entra no `_unread` e
   sai com rc 1. Caso (k7).
4. **Non-blocking, limite declarado.** Se o post da tentativa 1 falha (forge fora do ar), não sobra nem
   marcador nem revert, só o job `alarme-main` vermelho no run.
5. **Non-blocking, limite declarado.** Pai e filho reprovam juntos com as mesmas famílias: os dois adiam, e o
   modo `older` corrige o culpado depois. Nada é mergeado.
6. **Non-blocking, curado.** O caso (h) agora lê as cláusulas do `&&` do `if:` do job que chama
   `--request-rerun` (sem `||`) e exige `actions: write` nesse mesmo job.
7. **Non-blocking, limite declarado (anterior à mudança).** `revert/<sha12>` citado no assunto de um commit
   entra na lista dos reverts citados. O fecho ainda exige o autor bot e a branch exata.

### 3ª passada (sobre o commit 719bf7eea)

1. **BLOCKING, curado.** A cura da 2ª passada valia só no pedido. Na janela comum, o verde do descendente B
   chega DURANTE a tentativa 2 de A, que roda cerca de 25 min. A tentativa 2 vermelha não achava issue aberta,
   caía em `first` e revertia com o main verde. Cura: a função `_superseded` (o `mode=rerun` do sha mais o
   verde de um descendente), usada no pedido e também no vermelho com `--attempt ≥2`, sobre a aberta e as 3
   últimas fechadas. Superado ⇒ só comenta «sem revert». Caso (k8): superado ⇒ sem revert e sem issue nova;
   verde de ancestral ⇒ o revert sai.
2. **Non-blocking, curado.** O cabeçalho dizia «sem `--attempt` é o legado», mas o caminho verde mudou para
   todos (a ancestralidade e o ilegível). O cabeçalho agora diz isso.
3. **Non-blocking, curado.** A issue ilegível saía como «`(issue ilegível)` não é ancestral». Agora tem
   mensagem própria.
4. **Non-blocking, limite declarado.** A lista das fechadas ilegível, sem o `rerun` na aberta, dá rc 1
   (vermelho conservador do workflow).
5. **Non-blocking, limite declarado.** Quando o verde não está na história do checkout, a superação não é
   provada: o script avisa no log e segue (pede o re-run ou reverte, como antes).
6. **Non-blocking, curado.** O pedido olhava só a última fechada. Agora olha as 3 últimas.
7. **Non-blocking, limite declarado.** O caso (h) não tira o `${{ }}` de um `if:` embrulhado (falso
   negativo do lint, não do mecanismo).

## Mutantes

Por `ops/mutate-and-restore.sh`, na família `two_tier_bench` com STRICT:

- M1: tirar o adiamento (`if false && …`) ⇒ morto em (k1) e (k3).
- M2: pedir o re-run sem o marcador do sha ⇒ morto em (k2).
- M3: contar o `rerun` como família conhecida ⇒ **sobreviveu** ao 1º (k4), que foi reforçado com o caso
  «família nova sobre o main vermelho»; depois do reforço, morto em (k4).
- M4 (a cura do blocking): tirar a guarda de ancestralidade do caminho verde ⇒ morto em (k6).
- M5 (a cura do 2º blocking): tirar o «superado pelo verde de um descendente» ⇒ morto em (k7).
- M6 (a cura do 3º blocking): tirar a superação do caminho vermelho ⇒ morto em (k8).
- A linha de base: `two_tier_bench` em STRICT, verde (k1 a k8, k6b e o (h)).

## Limites declarados

- **Não medível localmente:** o disparo real do `workflow_run` e o `gh run rerun` no GitHub. A semântica do
  `rerun --failed` (só a faixa reprovada, mais o gate e o alarme como dependentes) foi medida no run
  48835223475. A estrutura YAML é conferida pelo caso (h). O CI mede o fluxo inteiro no próximo vermelho real
  da main.
- Achados 3, 4 e 8 da 1ª passada; 4, 5 e 7 da 2ª; 4, 5 e 7 da 3ª.
