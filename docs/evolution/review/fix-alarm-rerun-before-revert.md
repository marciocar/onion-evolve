---
branch: fix/alarm-rerun-before-revert
pr: pendente
date: 2026-12-11
reviewed_diff_sha256: 94e7993ec9a42ae85da1d5ec43afc8de32b2eb6ab5261e97f0bae6d3f8b57d21
reviewed_code_sha256: 962ccc3a95ea1f15eca71dd3047785bf8ed4a4fcf6b6c1b03eaba611bc36d928
reviewed_head: 66a948b7a
findings_total: 35
findings_real: 35
findings_blocking: 3
tokens: 624418
duration_min: 15
findings_fixed: 14
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: subagente refutador read-only isolado (material em mktemp -d, default REPROVADO)
nota: "SAC-1129. Cinco passadas isoladas, cada uma com material novo em mktemp -d. 1ª: 9 achados, REPROVADO (1 blocking). 2ª, sobre o 6d1b27446: 7 achados, REPROVADO (1 blocking novo). 3ª, sobre o 719bf7eea: 6 achados, REPROVADO (o blocking da 2ª curado só no pedido, e aberto no vermelho da tentativa 2). 4ª, sobre o 8d130ba28: 7 achados, 0 blocking, APROVADO com ressalvas (declaradas como limites; A1, A2 e A4 viram card). Os três blocking foram curados, com caso e mutante cada. 5ª, sobre o 66a948b7a (as curas do fan-out do pre-pr): 6 achados, 0 blocking, APROVADO com ressalvas. Os tokens e a duração somam as cinco passadas."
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

### 4ª passada (sobre o commit 8d130ba28): APROVADO, 0 blocking

O refutador confirmou a cura e refutou 7 hipóteses: lista vazia, `sort -rn`, `${_opens}` sem aspas, `set -e`
(o script usa `set -uo pipefail`), bancada parcial de B (o push à main roda sempre a completa), forja de
`mode=green` (os posts são filtrados por `author.login` do bot) e histórico raso (`fetch-depth: 0` nos dois
lados). Os achados, todos non-blocking e declarados como limites:

1. **A1.** Corrida A, B e C: C (descendente de B) reprova antes do verde de B. A issue fica aberta sem `mode=green`,
   e a tentativa 2 vermelha de A prepara o revert. O main está vermelho por C, e o revert não é mergeado. Card: SAC-1144.
2. **A2.** O verde de B termina antes do alarme da tentativa 1 de A (a corrida já existia). Cura proposta: ler o
   último run verde de push na main (`gh run list`), que é independente da issue. Também cobre o A1. Card: SAC-1144.
3. **A3.** Política: um verde de B na tentativa 2 também supera A. Decisão aberta, sem card.
4. **A4.** `_issues_by_state` filtra só pelo título: num repo público, um terceiro pode abrir issue com o título
   exato do alarme. Já existia. Cura proposta: filtrar por `author.login`. Card: SAC-1145.
5. **A5.** A leitura falha na tentativa 2 leva ao revert (o lado conservador), e o merge segue humano.
6. **A6.** `tail -n3`: mais de 3 fechadas durante a janela perdem o par (raro).
7. **A7.** Cosmético: `g = SHA` sai como «superado por ele mesmo» numa tentativa 3 manual.

### Fan-out do pre-pr (revisor, planejador de testes e meta-specs) e as curas no 66a948b7a

- O revisor apontou 6 problemas, todos non-blocking. Curados no 66a948b7a:
  - o cabeçalho e o YAML passam a dizer «aberta ou uma das 3 últimas fechadas, não superado»;
  - o verde olha as 3 últimas fechadas e avisa quando não consegue listar (rc 1);
  - com o alarme já fechado, o desfecho é comentado no adiado;
  - o superado que não comenta sai com rc 1;
  - o `SHA12` duplicado saiu, e o comentário do `onion-selftest.yml` foi quebrado em duas linhas.
- O planejador de testes listou 5 ramos sem caso e 1 nome que afirmava demais. Criei o (k3b), que cobre o sha novo na
  issue de intermitência existente, o adiado em issue fechada, o verde sem o `rerun` deste sha e a falha do registro.
  Criei o (k3c), que cobre o `_defang` com o marcador forjado no assunto do commit. O nome do (k4) foi corrigido.
- As meta-specs pediram a KB `onion-drive-doctrine.md`, que dizia «issue + revert, como antes». A KB agora descreve
  o re-run antes do revert.

### 5ª passada (sobre o commit 66a948b7a): APROVADO, 0 blocking

Os pontos de regressão foram conferidos: o `_flake_rc` é inicializado antes do uso, o `SHA12` global vem da l.136 e o
carimbo da fechada à mão sai antes do desfecho. Os achados, todos declarados como limites:

1. Uma tentativa ≥3 manual verde, depois de uma tentativa 2 vermelha com revert confirmado, registra intermitência
   falsa e comenta «sem revert». É registro falso, nunca um revert ou merge errado. Cura proposta: pular a issue quando
   os culpados contêm o SHA.
2. O carimbo da issue fechada à mão (green=0) sai antes do comentário de desfecho do adiado.
3. O desfecho afirma «o caso foi para a issue de intermitência» mesmo quando o registro falhou. O rc 1 avisa.
4. Quando o run verde é refeito, o comentário de desfecho na issue fechada se repete.
5. A busca nas fechadas usa `--limit 100` e `tail -n3`; quando falha, deixa de registrar sem avisar.
6. O cabeçalho ainda não fala do desfecho na issue fechada.

O card destes 6 achados NÃO foi criado: o Linear recusou com `usage limit exceeded` (medido em 2026-12-12). Eles ficam
aqui e no relatório ao coordenador até haver vaga.

## Mutantes

Por `ops/mutate-and-restore.sh`, na família `two_tier_bench` com STRICT:

- M1: tirar o adiamento (`if false && …`) ⇒ morto em (k1) e (k3).
- M2: pedir o re-run sem o marcador do sha ⇒ morto em (k2).
- M3: contar o `rerun` como família conhecida ⇒ **sobreviveu** ao 1º (k4), que foi reforçado com o caso
  «família nova sobre o main vermelho»; depois do reforço, morto em (k4).
- M4 (a cura do blocking): tirar a guarda de ancestralidade do caminho verde ⇒ morto em (k6).
- M5 (a cura do 2º blocking): tirar o «superado pelo verde de um descendente» ⇒ morto em (k7).
- M6 (a cura do 3º blocking): tirar a superação do caminho vermelho ⇒ morto em (k8).
- M7 (sem o `_defang` no assunto) ⇒ morto em (k3c).
- M8 (sem a busca do adiado nas fechadas) ⇒ morto em (k3b).
- A linha de base: `two_tier_bench` em STRICT, verde (k1 a k8, k3b, k3c, k6b e o (h)).

## Limites declarados

- **Não medível localmente:** o disparo real do `workflow_run` e o `gh run rerun` no GitHub. A semântica do
  `rerun --failed` (só a faixa reprovada, mais o gate e o alarme como dependentes) foi medida no run
  48835223475. A estrutura YAML é conferida pelo caso (h). O CI mede o fluxo inteiro no próximo vermelho real
  da main.
- Achados 3, 4 e 8 da 1ª passada; 4, 5 e 7 da 2ª; 4, 5 e 7 da 3ª; A1 a A7 da 4ª; 1 a 6 da 5ª.
