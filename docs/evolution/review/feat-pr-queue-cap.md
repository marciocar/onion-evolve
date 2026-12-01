---
title: 'Resíduo — a fila de PRs do core vira maquinaria: teto 3, congelamento no pr-finalize e ordem de drenagem (SAC-626)'
date: 2026-12-01
branch: feat/pr-queue-cap
reviewed_diff_sha256: b5604ec0f9546aa8cb30424d71695787c0b1b5b5bbb1c8e37041eb0085f9a847
reviewed_code_sha256: ef3e0436984202e3de59d5cf013b798b7993e704afb9a65a5912499725995a07
findings_total: 23
findings_real: 8
findings_fixed: 15
tokens: 66304
duration_min: 120
verdict: FIXED
elenxo: true
elenxo_isolado: true
nota: >-
  Decisão do maestro em 2026-11-30 (card SAC-626): «seguir assim, vamos organizar a maquinaria para nos livrar deste
  problema». Eram 10 PRs abertos, 2 esquecidos pela batuta e 1 de autor externo sem triagem. Nó D_PR_QUEUE_CAP_2026_11
  em docs/evolution/research/merge-accel-2026-11/merge-accel-2026-11.kg.yaml.
---

# Resíduo — REGRA 56 (PR aberto carrega RESÍDUO da passada adversarial)

## O que mudou

1. **`ops/pr-queue.sh`** (novo) mede a fila de PRs abertos do core. Para cada PR, mostra a ociosidade, o estado, o
   `behind_by`, o resíduo e a prioridade do card no Linear. Marca três bandeiras:
   - `PR_QUEUE_OVER_CAP`: a fila passou do teto, que é 3 por padrão;
   - `PR_STALE`: o PR está há mais de 24 h sem movimento;
   - `PR_EXTERNAL_UNTRIAGED`: o autor não é o dono do repo nem um bot.

   A ordem de drenagem segue um critério único:
   1. a prioridade do card;
   2. o PR CLEAN e na ponta da main;
   3. o mais ocioso.

   O `--check-new <branch>` devolve um destes códigos:

   | rc | Significado |
   |---|---|
   | 0 | pode abrir PR |
   | 1 | congelado |
   | 2 | a fila não foi medida |
   | 3 | uso ou configuração inválidos |
2. **`ops/pr-finalize.sh`** consulta a fila só com `--push`, ANTES do commit do índice, do rebase, do pré-voo e da
   carga:
   - rc 1 e rc 3 morrem;
   - rc 2 avisa e o finalize segue.

   O assunto do `-m` entra na isenção. Escape declarado: `ONION_PR_QUEUE=off`.
3. **`ops/pr-queue-exempt.tsv`** lista os cards isentos: SAC-625 e SAC-626, os que atacam a causa.
4. **`baton-pulse.sh`** ganha a seção «Fila de PRs do core». Ela usa um cache de 10 min no estado da batuta e não
   aparece com `--no-gh` nem fora do core.
5. **`ops/moat-targets.tsv`**: linha `fecho` do `ops/pr-queue.sh` (REGRA 117), porque o pr-finalize o executa.

## Escopo acrescentado pelo core (2026-12-01, depois da passada adversarial)

O core pediu quatro coisas no card e uma no PR. Todas entraram com bancada e mutante:

1. **«Verde» nunca sai sozinho.** Toda linha do pulso e do relatório leva o CI (do `statusCheckRollup`) E o
   `behind_by`, mais se o PR toca guarda (pelo `ops/review/guard-paths.sh`).
2. **`PR_GREEN_IDLE`**: o PR verde, sem guarda, do dono e parado há mais de 30 min é oferta de merge imediato.
3. **`PR_STALE_BEHIND`**: avisa quando o `behind_by` passa de `ONION_PR_QUEUE_BEHIND_MAX` (padrão 20).
4. **A ordem de drenagem passa a ser pelo custo de entrar**:
   1. o PR verde e na ponta;
   2. o verde sem conflito, que custa só o rebase automático;
   3. o resto.

   Dentro de cada degrau, vale a prioridade do card e depois a ociosidade. Na fila real, a regra antiga punha
   o #1806 e o #1808 por último, embora estivessem verdes.
5. **Escopo só no core.** Com `.claude/.onion-version` de papel diferente de `source`, o script sai 0 sem medir nem
   travar (caso h). O pr-finalize não viaja aos adotantes hoje (medido: ausente na curadoria e na messaging). A
   trava existe para o dia em que ele viajar, ou para a porta pública que o carrega.

O caso (i) da bancada confere a chamada da seção no pulso. Depois da 1ª abertura do PR, o CI pegou a família
`memory_mechanism` (p), que exige `_rc=$?; if …` numa linha só. A seção virou a função `_pr_queue_section`,
chamada naquela mesma linha antes do `exit`.

## Bancada (família `pr_queue`, 9 casos)

| Caso | Prova |
|---|---|
| a | 7 abertos com teto 3: PR_QUEUE_OVER_CAP e a ordem pelo custo de entrar; o aviso do gh no stderr não quebra a leitura |
| b | PR_STALE: 25 h sim, 23 h não. PR_EXTERNAL_UNTRIAGED: o bot e o dono não. PR_GREEN_IDLE: só o verde sem guarda. PR_STALE_BEHIND: 4 sobre teto 3 sim, 3 não. Todo CI sai com o behind_by |
| c | relatório: resíduo pelo nome da branch, behind_by medido; a chamada que estoura o prazo vira «?» |
| d | PR novo acima do teto: CONGELADO, com a fila e a ordem. Citar SAC-6250 não isenta pelo SAC-625 |
| e | passam: a branch com PR, o card isento no commit ou no assunto ainda por commitar, e a fila no teto |
| f | gh que falha dá rc 2 «NÃO MEDI», nunca fila vazia; teto inválido dá rc 3 |
| g | o pr-finalize consulta antes do commit e do rebase; rc 1 e rc 3 morrem |
| h | repo com `role: consumer` não trava nem mede; `role: source` trava como o core |
| i | o pulso chama a seção (`--summary`, fora do `--no-gh`) antes do `exit` com o rc do pulso |

## Passada adversarial (revisor independente, sem a minha conclusão)

| # | Achado | Veredito | Cura |
|---|---|---|---|
| 1 | a trava vinha depois do commit do índice e do rebase, e a mensagem dizia «nada rodou» | real | bloco antes do `_PRECOMMIT` (g) |
| 2 | a isenção dependia do caminho: o `-m` vira commit antes ou depois do check | real | `ONION_PR_QUEUE_SUBJECT` com o assunto pendente (e); cabeçalho alinhado |
| 3 | `TimeoutExpired` fora do `try` derrubava a medição e abria o gate | real | `try` no `run()`, prazo configurável (c) |
| 4 | stderr do gh misturado no JSON | real | stderr em arquivo à parte (a) |
| 5 | todo push pagava 2N chamadas de API | real | o `--check-new` decide pelo JSON da lista antes da medição por PR |
| 6 | `gh pr create` direto fura o teto | real | declarado no cabeçalho e na KB; o pulso mostra a fila |
| 7 | `updatedAt` sobe com comentário de bot | provável | declarado no cabeçalho |
| 8 | `mergeStateStatus` UNKNOWN | provável | conta como não pronto; declarado |
| 9 | o pulso paga a medição a cada batida | provável | cache de 10 min |
| 10 | erro de configuração com o mesmo rc da rede | provável | rc 3, que morre no pr-finalize (f) |
| 11 | controle no título quebra o TSV | nit | caracteres de controle viram espaço |
| 12 | `--head` por nome casa fork; slug vazio; `grep -F` | nit | a lista vem do JSON por `headRefName` (fork de mesmo nome segue casando: declarado); guarda de slug; `-wF` |
| 13 | prioridade só no Linear | nit | declarado (sem card ou ilegível = 5) |

## 2ª passada adversarial (refutador isolado, sonnet, só sobre o delta desde a 1ª revisão)

O escopo acrescentado e a cura do pipefail vieram DEPOIS da 1ª revisão; o core pediu um refutador sem o meu contexto
sobre esse delta. Veredito dele: PRECISA CURAR (itens 1 e 2 bloqueavam). Todos os curáveis foram curados:

| # | Achado | Veredito | Cura |
|---|---|---|---|
| 1 | a guarda pela lista de `filename` perdia o `previous_filename`: rename de guarda para fora dela virava «não toca» e ganhava PR_GREEN_IDLE | real | a guarda pelo próprio `guard-paths.sh --pr N --repo slug` (paginado, com o nome antigo); rc 2 é «?» |
| 2 | PR_GREEN_IDLE disparava em PR verde COM conflito | real | só no degrau 0 ou 1 e fora do UNKNOWN (b: #18 não recebe) |
| 3 | o cache do pulso não tinha chave por repo | provável | chave pelo `cksum` do caminho do repo |
| 4 | check STALE contava como verde | provável | STALE é pendente (b: #19) |
| 5 | lista vazia mandava «não» ao guard | provável | some com a cura 1 (o guard lê o PR sozinho) |
| 6 | bancada sem rascunho, sem externo verde, sem PR recém-mexido, sem StatusContext | provável | #19 rascunho, #20 externo verde, #21 de 10 min por StatusContext |
| 7 | regex do role com aspas simples ou maiúscula falhava aberto | nit | aceita `'`/`"`, coluna 0, minúsculas (h usa `'Consumer'`) |
| 8 | nome com `\n` partia a linha | nit | coberto pela cura 1 no guard; o resíduo segue por nome (declarado) |
| 9 | orçamento de tempo do pulso | nit | declarado: estourar dá «NÃO MEDIDA», honesto |
| 10 | o caso (i) é texto, não comportamento | nit | aceito |

A cura do pipefail (o CI pegou 5 sítios `| grep -q` novos no caso b) trocou o pipe por here-string, com a mesma
semântica; entrou nesta passada.

## 3ª passada (refutador isolado, sonnet, só sobre o diff da cura)

O core pediu um olho isolado sobre a CURA dos dois bloqueantes, porque a 2ª passada julgou o código anterior a ela.
A pergunta foi «a cura fecha os 2 defeitos sem abrir outro?». O veredito foi **FECHA**, com estes pontos conferidos:

- **Interface do guard-paths:** o `guard-paths.sh --pr` pagina, emite o `previous_filename` como linha `P` (D1
  fechado) e sai com rc 0, 1 ou 2.
- **Falha sem dados:** com rc 2, timeout ou slug vazio, a guarda vira «?», e o PR_GREEN_IDLE exige «não»: falha
  fechado.
- **Ordem do cálculo:** o degrau é calculado antes da oferta. DIRTY e rascunho caem no degrau 2, e UNKNOWN é
  excluído à parte (D2 fechado).

Achados não bloqueantes, declarados:

| # | Achado | Severidade | Destino |
|---|---|---|---|
| 1 | `BLOCKED` com CI verde, por exemplo com revisão obrigatória pendente, cai no degrau 1 e recebe PR_GREEN_IDLE | baixa a média | declarado. No core, o BLOCKED vem do ruleset, que o merge verificado contorna com `--admin`; então ele ainda é candidato. A lista de estados aceitos fica para medir no uso |
| 2 | 5 chamadas ao `gh` por PR, contra 2 antes; perto de 30 PRs o `timeout 120` do pulso estoura | média | declarado. Com o teto de 3 a fila fica pequena; estourar dá «NÃO MEDIDA», que é honesto. Unir a leitura do resíduo com o `--all` do guard é a próxima otimização |
| 3 | colisão do cksum e caminho com espaço | nenhum risco | — |
| 4 | o `role:` vazio é tratado como core e trava | baixa | é a postura segura e intencional |

## Mutantes (`ops/mutate-and-restore.sh`, família `pr_queue`)

| Mutante | Morreu em |
|---|---|
| P1 teto +9 | a, d, e |
| P2 ordem sem a prioridade | a, d |
| P3 PR_STALE em 30 h | b |
| P4 bot conta como externo | b |
| P5 sem isenção | e |
| P6 sem «já tem PR» | e |
| P7 gh que falha vira fila vazia | f |
| P8 o pr-finalize não morre no congelado | g |
| P9 ordem sem o behind_by | a, d |
| P10 resíduo pelo nome errado | c |
| P11 isenção sem palavra inteira | e |
| P12 `except` que não pega o prazo | a, b, c, d |
| P13 sem o assunto pendente | e |
| P14 stderr no JSON | a a e |
| P15 teto inválido com rc 2 | f |
| P16 a trava vale fora do core | h |
| P17 PR_GREEN_IDLE ignora a guarda | b |
| P18 PR_STALE_BEHIND com `>=` | b |
| P19 o degrau ignora o conflito (DIRTY) | a, d (sobreviveu na 1ª rodada; o #18, verde e DIRTY, entrou no fixture) |
| P20 a ordem volta à prioridade antes do custo | a, d |
| P21 falha de check conta como verde | b |
| P22 o pulso não chama a seção | i |
| P23 o resumo sem o behind_by | b |
| R1 a guarda volta à lista de arquivos | b |
| R2 PR_GREEN_IDLE sem o degrau | b |
| R3 STALE vira verde | b |
| R4 o role sem minúsculas | h |

27 de 27 (P16 a P23 cobrem o escopo acrescentado; R1 a R4, as curas da 2ª passada). Na 1ª rodada, seis mutantes não valiam: cinco quebravam a sintaxe, porque o comentário do marcador
engolia o resto da linha, e um não tinha o marcador. Foram refeitos com o marcador num lugar inerte, e os seis
morreram pelo caso certo, sem erro de sintaxe.

## Dogfood

Contra a fila real (10 PRs), o `--summary` levou 17 s e apontou PR_EXTERNAL_UNTRIAGED no #1804 e PR_STALE no #1791,
no #1792 e no #1796. O `--check-new feat/pr-queue-cap` sem commit congelou (rc 1). O
`--check-new feat/merge-accel-pr-ready` passou, porque a branch já tem PR.

## Achado do CI (depois da 3ª passada)

A faixa 3 reprovou no caso (a) do `selector_per_file`. O resíduo seleciona no máximo 40 famílias, e agora
selecionava 41. Medi: a nova é a `pr_queue`, porque o `pr-queue.sh` diz se o PR tem resíduo. Ela é leitora
legítima, como a `pr_ready` do #1812. O teto subiu para 42, com a justificativa medida no próprio caso. A cura teve um refutador isolado (sonnet, só sobre esse delta), que deu APROVADO:
a `pr_queue` lê o resíduo (`ops/pr-queue.sh:140`), a folga de 1 sobre o medido (42 contra 41) não enfraquece o que
o caso protege, e nenhuma outra asserção mudou. A ressalva dele, não bloqueante: o comentário não diz que o 42 é uma
folga deliberada de 1 sobre os 41 medidos. Fica declarado aqui. O que o caso
protege (não voltar às ~100 do prefixo de diretório) segue intacto. Família `selector_per_file`: 12/12. Só a bancada
mudou; o código das peças não.

## NÃO-VERIFICADO

- O PR_STALE usa o `updatedAt` do forge, então comentário de bot conta como movimento.
- Um fork com branch de mesmo nome passa como «já tem PR».
- A prioridade só é lida do Linear.
- Nenhum PR novo foi recusado de verdade pelo pr-finalize: a prova é a bancada (g) mais o `--check-new` real.
