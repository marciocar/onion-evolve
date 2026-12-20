---
branch: feat/kg-130-scene-verb
pr: pendente
date: 2026-12-20
reviewed_diff_sha256: 9048135b4457b6550fb78479d09337f98f3dd374d8e78b1a6c69081f4fcdb954
reviewed_code_sha256: 35695d7015540677f7ae1bdc8b82266a6f0a8c08731a17970e137df187d4e810
reviewed_head: 2745607fd
rounds: 3
findings_total: 9
findings_real: 9
findings_blocking: 3
tokens: 0
duration_min: 0
findings_fixed: 9
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: core (duas passadas isoladas e a conferência do delta da cura, na VPS); curas no notebook
nota: "1ª passada no 31af33a60: REPROVADO, 6 reais, 2 bloqueantes, curados no 49b270e39. 2ª passada no delta até o dfb89f861: REPROVADO, 3 reais, 1 bloqueante, curados no 1015f3557. Conferência do core no delta da r3: sem bloqueante. Rebaseado em 20/12 sobre a fatia 11 (KG-129, que está sobre a 8); o 1015f3557 virou 006773931. tokens e duration_min não foram medidos por passada (0 = não medido)."
---

# Passada adversarial: `feat/kg-130-scene-verb`

## O que muda

A fatia 12 do 3D (KG-130), o verbo, em resposta à objeção `C_OBJ_3D_IS_AESTHETIC`:
- a luz da sala segue a idade do retrato (`lightOf`, `roomLights`); retrato sem medida fica escuro;
- a oferta de card do pulso viaja do hub até a sala que a atende (`cardTrips`, `cardsView`), casada pelo sid8 do stag real;
- o hub diz «ofertas não medidas neste retrato» quando o retrato não traz dispatch;
- a tecla G leva a câmera ao que espera o maestro (o foco guiado).

## Achados e curas

1ª passada (31af33a60), REPROVADO:
- B1 (bloqueante): o `to` não casava no stag real `nome·sid8`. Curado: a oferta casa pela linha session do mesmo sid8; a fixture do z2 usa a forma real.
- B2 (bloqueante): o retrato agendado não traz dispatch e o hub dizia zero. Curado: «ofertas não medidas»; o limite do timer sem --self está na KB.
- N1: o detail da linha dispatch saía no /api/state. Curado: só o id sai.
- N3: a oferta casava ator de outro kind. Curado.
- N4: o excedente acima do teto sumia. Curado: vai para o «+N».
- N2: a guarda do verbo compartilhado era frouxa. Endurecida; o resto ficou como limite na KB.

2ª passada (delta até dfb89f861), REPROVADO:
- A1 (bloqueante): a oferta exigia o nome «baton-pulse» na fonte. Curado: acha a fonte pelo adapter, como o resolve; caso da fonte renomeada e mutante z2i.
- A2: sid8 repetido entre sessões. Curado: sai None; mutante z2h.
- A3: a guarda do smooth não via a crase. Curado: mutante z3l.

## Rebase de 20/12

Sobre a fatia 8 (tour e objetos de cena) e a 11: a tecla G convive com a T; o Esc para o tour e solta o foco; a seta do
próximo passo da 8 fica ao lado do hub da 12. O polling do 3D passou a chamar `redraw()` no ramo «same» (a luz acompanha
a idade), e o caso (y5) da bancada foi reancorado nessa linha, com o mesmo contrato e o mesmo mutante (92674092f).

## Limites declarados

- O critério 4 foi reescrito pelo código: sem ação pendente o G não move a câmera e o contador «Sua vez» fica em 0.
- O teste no navegador (Chrome do notebook) roda depois deste resíduo.

## Rebase sobre a main depois do #1951

Rebaseado sobre a main com a fatia 9 (som, KG-125) e a fatia 11 (KG-129). Conflitos resolvidos mantendo as duas: as teclas M e G juntas no `keyAction` e nas instruções, e o export do `SceneCore` com o som e o verbo. Família scene: 248 passaram, 0 falharam. O notebook mediu o head 92674092f no Chrome (oferta, G, T, minimapa, luz pela idade, zero erro de JS).
