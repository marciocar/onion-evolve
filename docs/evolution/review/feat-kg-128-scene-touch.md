---
branch: feat/kg-128-scene-touch
pr: pendente
date: 2026-12-20
reviewed_diff_sha256: 03e2d78a21be31d482e7fd927a408d35ff8510a7adf41a375301659d1e5af178
reviewed_code_sha256: d92c3b2048ee9cf5ad97a0c4ef894f7d0bb998489e7d751c742771cc273ba807
reviewed_head: d57b52bc3
rounds: 3
findings_total: 10
findings_real: 10
findings_blocking: 3
tokens: 0
duration_min: 0
findings_fixed: 5
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: core (passada isolada sobre 92674092f..4eb91086a e leitura do delta da cura, na VPS); implementação e rebase no notebook
nota: "1ª passada no 4eb91086a: REPROVADO, 6 reais, 2 bloqueantes (B1 mouse preso, B2 painel cobrindo o 2D) e 1 de artefato (N1), curados no 24b85dab2 (z7n, z7o, z7p). 2ª passada no delta: REPROVADO, C1 bloqueante (a gaveta do 3D no celular) e C2 (guarda frouxa), curados com z7q e z7r. 3ª passada no delta 24b85dab2..cad633b98: APROVADO, medido no Chrome nas 4 combinações (2D/3D a 390 e 1400 px); D1 e D2 ficam como limites declarados (teto de 3 passadas). N2, N3 e N4 ficam como limites declarados. tokens e duration_min não foram medidos (0 = não medido)."
---

# Passada adversarial: `feat/kg-128-scene-touch`

## O que muda

A fatia 10 do 3D (KG-128): arrastar, roda e pinça na câmera; o celular (cabeçalho compacto, enquadrar pela largura,
minimapa visível, texto de 12 px); o painel sobreposto (gaveta no celular); o 1º Tab no 1º ator; a faixa de uma linha.
No rebase sobre a fatia 12 o notebook curou: a faixa reconhece o retrato congelado do tour público (z6k), e o gesto
durante o tour para o tour (z7m).

## Achados e curas

- B1 (bloqueante): botão direito ou do meio arrastava a câmera, e o `pointerup` engolido pelo menu deixava a câmera
  seguindo o cursor. Curado: só o botão esquerdo arrasta, e o movimento sem botão solta o ponteiro (z7n, z7o).
- B2 (bloqueante): o `.panel` absoluto valia também no 2D de desktop e cobria as estações da direita. Curado: o
  painel sobreposto é só do 3D (`body.three .panel`), e a guarda reprova o painel absoluto fora dele (z7p).
- N1: a KB contava 10 e 12 mutantes; são z6a–z6k e z7a–z7r. Curado.
- C1 (bloqueante, 2ª passada): a cura do B2 quebrou a gaveta do 3D no celular, porque `body.three .panel` (0,2,1) vencia o `.panel` do bloco do celular (0,1,0); medido no Chrome a 390 px. Curado: a gaveta nomeia `.panel, body.three .panel`, e a guarda reprova o bloco que não a nomeia (z7r).
- C2 (2ª passada): a guarda do painel sobreposto só via o `.panel` nu; `main .panel`, `.stage, .panel` e comentário antes passavam. Curado: a guarda lê cada seletor da regra, tira comentários e pega também `position: fixed` (z7q).

## Limites declarados

- N2: o gesto chama `renderMini()` e `redraw()` a cada `pointermove` e `wheel`, sem agrupar por quadro.
- N3: o `firstTab` vale para qualquer foco no body (depois de fechar o painel, o Tab volta ao 1º ator).
- N4: a faixa do retrato congelado com `at` em milissegundos ou com `+00:00` sai sem «UTC» (herdado).
- C3: a caneta que sobe fora do palco antes de 6 px e paira segue sem o teste `!e.buttons` (raro).
- D1: a guarda não vê a gaveta perder de novo se a regra do 3D ficar mais específica que `body.three .panel` (ex.: `body.three main .panel`); o CSS de hoje está certo, a catraca é que não pega esse caso.
- D2: a guarda também deixa passar `#panel` absoluto, `.panel:not(.x)` absoluto e `.panel` absoluto dentro de outro bloco `@media`.
- A guarda vê o gesto escutado no `canvas` pelo nome `canvas`, não por `$('gl')`.

## Cura do cabeçalho e rebase sobre a main

O notebook mediu no Chrome a 390×844 o cabeçalho com 183 px (botões da fatia 8 em três linhas); a cura (o `.nextstep` encolhe no bloco ≤ 480 px, mutante z7s) o leva a 128 px. Depois, rebaseado sobre a main com as fatias 9 (som), 11 e 12: as teclas M e G juntas no texto das teclas e o export do `SceneCore` com o som, o verbo e o gesto. Família scene: 280 passaram, 0 falharam.
- O minimapa do 3D saía da tela no desktop (medido pelo notebook no Chrome: 21 px fora a 1400×900; 5 px já na main). Curado com a coluna de 100svh em qualquer largura (z7t). Família scene: 281 passaram.
