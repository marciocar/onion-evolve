---
branch: feat/kg-116-scene-revision-poll
pr: pendente
date: 2026-12-19
reviewed_diff_sha256: 03f91ac438c2c410d497996f943e2b516ab8561f2c033cb7a67a96d0e5b5ce87
reviewed_code_sha256: cd61f5f0f8e4c25a3fc67c28aa014fe892de816ae10652ebba540568016f05c5
reviewed_head: 7575d1059ea8f196a87011756699463a306e4b5d
findings_total: 4
findings_real: 2
findings_blocking: 0
tokens: 60000
duration_min: 4
findings_fixed: 1
verdict: APPROVED
elenxo: true
reviewer: "refutador isolado do líder (agente novo, sem o contexto do autor, só leitura numa cópia, default REPROVADO, triagem da review-triage.md), sobre o head 829def40"
nota: "Fatia 6 da fábrica 3D do Onion (KG-116). O refutador aprovou 829def40 com 0 bloqueantes e mediu a luz âmbar no Chromium (servidor derrubado: o 2D virou late em +55 s, o 3D em +70 s). O achado 2 (a KB não dizia que a revisão não cobre o reason) foi curado no 7575d105, com a redação prescrita pelo refutador e não relida por ele: o reviewed_head é o commit que a contém. tokens: ~60000, estimativa do core; o refutador não devolveu o número."
---

# Passada adversarial: `feat/kg-116-scene-revision-poll`

## O que muda

O visor 2D e o 3D pedem `/api/state?sig=<revisão>`; com a revisão igual o servidor responde `{same:true, age_s}`
sem corpo de estado; sig diferente ou ausente recebe o estado inteiro. A bancada da família scene cobre os três casos,
com mutantes do servidor e a conferência dos dois visores.

## Achados

1. (real, limite) O caso (m3) confere só a presença de três trechos no fonte; dois mutantes o sobrevivem (tirar
   `lastOk = Date.now()` do poll; trocar `if (!d.same)` por `if (true)`).
2. (real, curado no 7575d105) A KB dizia que o same nunca esconde um status, sem dizer que a revisão,
   `sha256(rev|status|at)`, não cobre o texto do `reason`: no refused e no unmeasured ela fica constante e um motivo
   novo com o mesmo status não chega ao visor; no stale a frase da idade fica congelada. Já valia com o `?rev=`.
3. e 4. (não reais) Triados como não reais pelo refutador; o relato que chegou ao autor só trouxe a contagem, não o
   texto deles.

## Mutantes

- (m2a) servidor que ignora o sig, (m2b) que lê `?rev`, (m2c) que devolve o corpo no same: os três mudam a sonda (m).
- (m3) o 3D que volta ao `?rev` reprova.
- Sobreviventes medidos pelo refutador: os dois do achado 1.

## Limites declarados

- O (m3) é presença no fonte. A cura é um caso que rode no navegador; fica para fatia futura, com gatilho: a próxima
  fatia que tocar o `poll` de `scene.js` ou de `scene3d.js`.
- A sonda não cobre sig vazio, repetido nem muito longo. Pelo código, vazio e repetido são seguros (o vazio é falso no
  `if sig`; o `parse_qs` pega o primeiro); o muito longo dá 414 da biblioteca, não medido.
- Não medido: o servidor no ar por mais de 60 s sem `late` indevido, e o intervalo de 30 s com a aba oculta.
