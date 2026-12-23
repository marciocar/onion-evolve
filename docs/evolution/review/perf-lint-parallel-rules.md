---
branch: perf/lint-parallel-rules
pr: 1978
date: 2026-12-23
reviewed_diff_sha256: 4971800187929722df700958b2c4373d21ecc3c5d510d69f154bbb24f0983df5
reviewed_code_sha256: a1c60f5f86548d1adb25b60a9bbe657aa8973747e54f169624e0f195d72a0ce2
reviewed_head: ad87d7e1a0b21a2f3797cb19c0540e00077aab7b
findings_total: 7
findings_real: 7
findings_blocking: 0
tokens: 356820
duration_min: 30
findings_fixed: 3
verdict: APPROVED
elenxo: true
reviewer: "refutador isolado (opus), só leitura, em clone temporário; mais as medidas do notebook"
nota: "duração aproximada, sem os 35 min em que um comando dele ficou preso; tokens somados do transcrito, sem cache lido"
---

# Passada adversarial: `perf/lint-parallel-rules`

## O que muda

- 18 regras lentas do lint rodam em até 3 trabalhadores mais o pai. No ponto em que cada uma era chamada, o pai
  espera, imprime a saída e soma as contagens. `ONION_LINT_JOBS=1` é a série de antes.
- Pré-requisito: a cópia limpa da família `session_signal` (113a7e0dd), que faltava na main desde o #1970.
- Pré-requisito: as duas citações do núcleo de princípios (federation-a2a-doctrine.md:129 e baton-doctrine.md:184), que entraram no #1974, deixam de trazer o caminho do arquivo e dizem que ele fica só no core. Com o caminho, a família `adopter_shape` reprova na main da4cb962b, porque o arquivo não viaja ao adotante. São duas linhas de texto, lidas na 2ª passada isolada.

Tempo do lint completo: 456 → 158 s na VPS (8 núcleos) e 240 → 93 s no notebook (16 núcleos), com stdout idêntico
byte a byte. Bancada das 161 famílias afetadas no notebook: 4236 certas e 1 falha, a do pré-requisito, que também falha
na main e fica verde com ele.

## Achados

1. `ONION_LINT_JOB_TIMEOUT_S` não é validado: com texto no lugar do número, a espera fica sem teto.
2. KILL no pai deixa a pasta temporária, e os processos vivos por até 4 s.
3. Três pastas temporárias sobraram de rodadas cortadas por `timeout`; uma era em série.
4. Juiz morto atrás de `|| true` some sem aviso, igual em série e em paralelo. Anterior ao PR: card KG-vps-438.

Nenhum dá verde sem medição que a série não desse, nem perde violação.

## Mutantes

Quatro, todos pegos: ignorar o rc do trabalhador, perder a contagem, trocar a ordem e perder o estado.

## Limites declarados

- Os quatro achados acima.
- `--fix` e o modo staged não tiveram comparação completa entre série e paralelo.
- A leitura do estado compartilhado não cobriu por inteiro as REGRAS 16, 22, 43, 52 e 99.
- Regra nova que grave variável global não pode entrar em `_PAR_RULES`; isso está documentado, sem guarda.

## 2ª passada, só do delta (ad87d7e1a)

APROVADO, 0 bloqueantes, 3 não bloqueantes, todos curados. O `git patch-id` do `lint-artifacts.sh` e do `lint-selftest.sh` é o mesmo da 1ª passada (b402efd49), e o da `session_signal` é o de 113a7e0dd. As duas citações são verdadeiras: o arquivo não viaja em papel nenhum. A família `adopter_shape` passou inteira na VPS e no notebook (37 certas). Os 3 achados eram deste resíduo e do carimbo do ciclo, que apontavam para o código anterior.
