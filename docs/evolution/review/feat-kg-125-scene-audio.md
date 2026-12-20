---
branch: feat/kg-125-scene-audio
pr: pendente
date: 2026-12-20
reviewed_diff_sha256: 246355a0b2f47d19cacfff3f43d0ded578a29939550d04ab1e4e3783c78e802e
reviewed_code_sha256: 471b392f3d77a786b0c91d9004cdd42a1eef8db40a989189d909800a86a1c193
reviewed_head: b9f81f362
findings_total: 10
findings_real: 10
findings_blocking: 1
tokens: 0
duration_min: 0
findings_fixed: 10
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: refutador isolado (agente geral, worktree só leitura), 2 passadas, e a conferência mecânica do core na 3ª cura
nota: "tokens e duração não medidos (0): os agentes não devolveram o uso total. Passada 1 na fatia inteira: REPROVADO, 6 achados, 1 bloqueante (F1: a guarda do scene_viewer_check.py não olhava o scene-core.js). Passada 2 só no delta e48ab3968..9f56630b5: os 6 curados, e 4 contornos novos da lista do core-own-state (globalThis por colchete, sendBeacon, import() dinâmico, new Image().src), curados em 8700222ab. A 3ª cura não passou por refutador isolado: o core conferiu que os mutantes z3f a z3i são pegos e que a família scene fica verde. Rebaseado sobre o #1948 só com os commits próprios (rebase --onto, sem o merge da fatia 8): o código é o mesmo, 6ef15e567 é o 8700222ab rebaseado; família scene 195 ✓ no head rebaseado."
---

# Passada adversarial: `feat/kg-125-scene-audio`

## O que muda

Fatia 9 do 3D: som sintetizado (Web Audio, sem arquivo) nos visores `/` e `/3d`, com chave de ligar e desligar
guardada só no navegador, e a guarda de estado do `scene_viewer_check.py` estendida ao `scene-core.js`.

## Achados

- Passada 1: 6 achados, 1 bloqueante (F1, a guarda de estado cega para o `scene-core.js`); os 6 curados em
  de12510ca e a85c119b2.
- Passada 2 (delta): 4 contornos da lista de nomes proibidos do core-own-state; curados em 6ef15e567, que barra
  também Worker, eval, Function e o acesso por colchete a window, self, globalThis e navigator.

## Mutantes

- (z3f) a (z3i): um por contorno da passada 2, todos pegos pela guarda; família scene 195/0.

## Limites declarados

- A guarda do core-own-state é por lista de nomes: um contorno fora do vocabulário dela passa. Ela reduz o
  vazamento de estado do visor, não o prova impossível.
- A 3ª cura foi conferida pelo core, sem refutador isolado (créditos curtos, prioridade do 3D).
- O fallback `webkitAudioContext` saiu depois da passada: um termo privado curto da REGRA 36 casa dentro do identificador (falso positivo por substring). O visor exige `AudioContext` sem prefixo, que o Safari tem desde 2021; sem ele, o som fica desligado e o visor segue.
- O d920ae29e devolve 84 barras de `\&` que o commit do som tirou da bancada fora da família scene (achado pelo pré-voo do pr-finalize, 12 famílias alheias reprovadas); conferido pelo core: a diferença para a main nessas linhas zerou e o `bash -n` passa.

## Confirmados do grafo editado

O PR acrescenta nós ao `codetavern-factory-2026-12.kg.yaml`. Os `confirmed` de maior impacto dele seguem de pé: `E_N2_MECHANISM` (um processo Node local, polling condicional, three.js) não muda, porque o som é síntese no navegador, sem dependência nem processo novo; `E_N2_NETWORK_SECURITY` (só 127.0.0.1, sem rede de fora) também não, porque o som não faz pedido de rede e a preferência fica só no navegador.
