---
branch: feat/kg-124-scene-props-tour
pr: pendente
date: 2026-12-20
reviewed_diff_sha256: e73613a919fbe680ef07590712e349d34293c26f7490397ea5cb750993e9f8e5
reviewed_code_sha256: 9247b26383353514380a13ce5abc8b69575e4f3468e88eb345c19416081d2f1e
reviewed_head: d04d29a54
findings_total: 8
findings_real: 8
findings_blocking: 1
tokens: 0
duration_min: 0
findings_fixed: 7
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: refutador isolado (agente geral, worktree só leitura), 2 passadas
nota: "tokens e duração não medidos (0): os agentes não devolveram o uso total. Passada 1 em 543632982 (REPROVADO, 7 achados, 1 bloqueante). Passada 2 (b) cortada pelo teto de 5 h; passada 2 (c) só no delta 543632982..0e451922a: os 7 curados, 1 LIMITE novo, sem bloqueante. Depois do rebase sobre o #1945 o código é o mesmo (881e5a4b7 e 9416f838d são os rebaseados); família scene verde no head rebaseado (176 casos ✓). O head do resíduo é d04d29a54: depois do 9416f838d que o refutador leu, entrou só o teto do grafo (meta x_ceiling_why_3 e a linha TETO, 45 para 55) e a linha de LIMITE na KB, lidos pelo core e sem código."
---

# Passada adversarial: `feat/kg-124-scene-props-tour`

## O que muda

Fatia 8 do 3D: objeto de cena por estação (`prop` e `about` no scene.v1), tour guiado nos visores `/` e `/3d`
(`SceneCore.tourPlan` e `makeTour`) e painel de fatos em pt-BR.

## Achados

1. (blocking) `factsOf` dizia «sem linha no retrato» com o retrato não medido. Curado: lê `state.status` e diz «Não medido».
2. (non-blocking) `scene3d.js`: o `else` do ramo `same` preso ao `if (autoTour)`. Curado.
3. (non-blocking) ACTIVE mostrava «Ociosa há». Curado.
4. (non-blocking) classe sem tradução mostrava texto interno. Curado.
5. a 7. (non-blocking) curados na mesma leva e conferidos pela passada 2 na leitura do diff e em node.
8. (non-blocking, LIMITE) o tour fica abaixo de 3 min só até 21 estações. Declarado na KB.

## Mutantes

Os casos (y1) a (y4) da família scene, com os mutantes da bancada; a família rodou verde no head rebaseado.

## Limites declarados

- O tour guiado só fica abaixo de 3 min até 21 estações: o piso de 8 s por parada vence a divisão de 180 s
  (22 estações dão 190 s; 30 dão 254 s). A demo tem 4 estações (156 s).
