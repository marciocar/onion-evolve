---
title: 'Resíduo — a carga vira fila: o pr-finalize e a série esperam e retomam sozinhos (SAC-625, PR-2 do plano aprovado)'
date: 2026-11-30
branch: feat/merge-accel-load-queue
reviewed_diff_sha256: e3b0dee3ffa63482698dbe7b507f85d08d292f49b4463a0947b36cac99ea6a9a
reviewed_code_sha256: e49ff30448d92322bc4767807eaba49e9aac1d1645e7812f08e4bae16d46ad2b
findings_total: 10
findings_real: 1
findings_fixed: 6
tokens: 85140
duration_min: 90
verdict: FIXED
elenxo: true
elenxo_isolado: true
nota: >-
  Plano aprovado pelo maestro em 2026-11-30 («Aprovo, com 2º agente»), PR-2: o pr-finalize e o merge adiados pela
  carga (rc 75 / rc 5) esperavam alguém rodar de novo. Agora esperam e retomam sozinhos, com teto declarado.
---

# Resíduo — REGRA 56 (PR aberto carrega RESÍDUO da passada adversarial)

## O que mudou

- **`ops/pr-finalize.sh`**: quando o lease de carga estoura o teto (rc 4), a rodada volta à fila até
  `ONION_LOAD_QUEUE_ROUNDS` esperas (de 1 a 20, padrão 3). Nada é enviado entre uma espera e outra.
  - **Teto declarado no Uso:** N × `ONION_LOAD_WAIT_MAX`, que com os padrões dá até 90 min.
  - **Depois do teto:** o exit 75 de antes.
  - **Valor inválido:** morre ANTES da 1ª espera.
- **`ops/pr-merge-verified.sh`**: o auto-rebase passa `ONION_LOAD_QUEUE_ROUNDS=1`. Quem refaz é a série, fora do lock
  e do teto de 1200 s dela, então o rc 75 → rc 5 do verificado segue igual.
- **`ops/merge-serial.sh`**: o verificado adiado pela carga (rc 5) não para mais a série. Ela espera a carga **e** uma
  vaga fora do lock, com `load-lease.sh run -- true`, sem o fd do lock, e refaz o PR até `ONION_MERGE_LOAD_ROUNDS` vezes
  por PR (padrão 3).
  - **Rodadas:** essas esperas não gastam as rodadas de CI e rebase.
  - **Lease que não mede (rc 2):** a série para, nomeando o lease.
  - **Espera que estoura o teto:** o PR é refeito assim mesmo, e a saída diz isso.

## Bancada (família `merge_serial`)

| Caso | Prova |
|---|---|
| lq | adiado 2× ⇒ 2 esperas por `run` fora do lock (o fd 9 fechado é provado pelo `/proc`) e o PR entra |
| lq2 | adiado além do teto ⇒ para nomeando o teto, depois de 3 tentativas |
| lq3 | o bloco REAL do pr-finalize, extraído do texto. 2 tetos e libera na 3ª ⇒ rc 0. 3 tetos ⇒ rc 4. Com 1 rodada, sai na hora. Valor inválido morre antes de esperar |
| lq4 | o lease que não mede na espera ⇒ para, sem refazer |
| lq5 | os adiamentos não comem o teto de rodadas de CI/rebase |

## Mutantes (`ops/mutate-and-restore.sh`)

| Mutante | Resultado |
|---|---|
| Q1 o rc 5 volta a parar a série | morreu (lq) |
| Q2 sem teto de adiamentos | morreu (lq2) |
| Q3 o pr-finalize sem a fila | morreu (lq3) |
| Q4 a carga come a rodada de CI/rebase | morreu (lq5) |
| Q5 a série espera só a carga (`wait`), não a vaga | morreu (lq) |
| Q6 a validação do teto volta para depois da espera | morreu (lq3) |

## Passada adversarial (revisor independente, sem a minha conclusão)

| # | Achado | Veredito | Cura |
|---|---|---|---|
| 1 | a espera da série (`wait`) só olha a CARGA: o adiamento por VAGA ocupada voltava na hora e esperava de novo dentro do lock | real | `run -- true` (pega e solta uma vaga) |
| 2 | o rc 5 comia o `_rounds_max` e a mensagem culpava CI/rebase | provável | não conta a rodada da carga (lq5) |
| 3 | o rc e a saída da espera eram engolidos | provável | rc 2 para nomeando o lease; o resto diz e refaz (lq4) |
| 4 | o teto inválido só morria depois da 1ª espera | provável | validado antes (lq3) |
| 5 | o teto de quem chama o pr-finalize direto triplicou | provável | declarado no Uso; quem tem teto próprio passa 1 |
| 6–10 | rc inconsistente do parâmetro, `00`, «seguidas», hermeticidade da bancada | nit | «neste PR»; bancada com as variáveis fixadas |

## NÃO-VERIFICADO

- O lease real numa VPS com as vagas tomadas: a série foi provada com um lease de mentira que distingue só o verbo.
- O caminho do verificado chamado direto, fora da série, segue saindo com rc 5. A fila é da série.
