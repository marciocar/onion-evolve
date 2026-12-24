---
branch: fix/sac-1001-work-hint-phase-form
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: 411163e5525dfb4f6d1793951c1283d0d1c168ea0a842009002b273d580da97b
reviewed_code_sha256: cc290427353e9764ae9fb802dfeecc2f7f1415862efaf4f2328c26ceed8872bf
reviewed_head: e8a7d3f5975494c7061f09825d4ad2810d21fc9e
findings_total: 8
findings_real: 8
findings_blocking: 1
tokens: 103638
duration_min: 2
findings_fixed: 4
verdict: FIXED
elenxo: true
reviewer: refutador isolado, duas rodadas
nota: "o refutador leu a árvore antes do commit, com o mesmo conteúdo. Tokens e minutos são da 1ª rodada; os da 2ª não foram medidos."
---

# Passada adversarial: `fix/sac-1001-work-hint-phase-form`

## O que muda

A dica da etapa `work` no `engineer-cycle.sh` passa a ensinar «/engineer:work <CARD> fase <N>», a forma que o recibo já
aceita. A função `work_cover`, que confere o recibo, não muda. O `cycle-map.html` foi regenerado.

## Achados

Rodada 1, sobre a cura de 08/12, que fazia o recibo aceitar o número logo depois do card:

1. (blocking) Falso verde: um único recibo «SAC-9 2 arquivos alterados, fase 1» fechava também a fase 2, que não foi
   feita. Curado trocando a cura: a conferência volta ao que era, e só a dica muda. O caso (w9) guarda isso.
2. (non-blocking) Faixas e frações do número («1/2», «1 a 2») cobriam a fase 1. Some com a troca.
3. (non-blocking) Formas naturais como «SAC-9 (1)» seguem recusadas. Resta por desenho: a dica já não as sugere.
4. (non-blocking) Partes da expressão regular nova sem caso. Some com a troca.
5. (non-blocking) A doutrina não citava a regra nova. Some com a troca: a doutrina já ensina «fase N».
6. (non-blocking) «fase 1 e 2» cobre só a 1. Resta: erra para o lado seguro.

Rodada 2, sobre a cura atual, APPROVED:

7. (non-blocking) Quem copiar os sinais («fase <1>») é recusado. Resta: erra para o lado seguro, e já era assim.
8. (non-blocking) O comentário do card leva «<N>» cru, como o «<slug>» do `start` já levava.

## Mutantes

- (w8) a dica trocada para «<CARD> <N>»: o recibo tirado dela é recusado nas duas fases, e o caso cai.
- (w9) «fase» opcional na expressão: o falso verde do achado 1 volta, e o caso cai.
- A bancada nova contra o código da main 0f302c83: rc 1, pelo caso (w8). No ramo: 421 ok, 0 pulados, 0 falhas.

## Limites declarados

- Como o Linear exibe «<N>» no comentário do card não foi medido.
- A bancada completa não rodou nessa cabeça.

## Correção do selo

O `reviewed_code_sha256` gravado na entrega não correspondia ao commit lido: a origin/main da cópia de origem estava velha.
Medido com `onion_codehash_at`: o código do `reviewed_head` e o da ponta dão o mesmo hash. O selo volta a `pendente` para o
motor o calcular e conferir.
