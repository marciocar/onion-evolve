---
branch: feat/kg-115-scene-navigation
pr: pendente
date: 2026-12-19
reviewed_diff_sha256: 9fe1148cb9782aebec202fadfed62ad41ef0f532989fdba1b089daf83ea5cd85
reviewed_code_sha256: 3b63163406be43c7de0e13eff4470abf3e4f6bf8a360a645ddadceaf318d6fd5
reviewed_head: df44c7df6aac1045bbe7e110a063d49b0c0b478e
findings_total: 13
findings_real: 13
findings_blocking: 3
tokens: 141272
duration_min: 2
findings_fixed: 5
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente sonnet novo, sem o contexto do autor, só leitura numa cópia em mktemp, default REPROVADO, triagem da review-triage.md): R1 sobre o diff inteiro da fatia, R2 e R3 de delta sobre as curas"
nota: "Fatia 5 da fábrica 3D do Onion (KG-115), empilhada sobre o KG-114 (#1941). R1 reprovou com 2 bloqueantes e 7 limites; a R2 de delta curou os 2 e achou 1 bloqueante novo (unmeasured na entrada) e 2 limites; a R3 de delta aprovou com 0 bloqueantes e 1 limite (contagem da KB), curado (a correção de uma linha, o 13 no lugar do 12, foi a prescrita pelo refutador e não foi relida por ele: o reviewed_head é o commit que a contém). tokens e duration_min são só da R1 (as rodadas de delta não mediram)."
---

# Passada adversarial: `feat/kg-115-scene-navigation`

## O que muda

KG-115, fatia 5 da cena scene.v1: `viewer/scene-core.js` ganha `keyAction`, `trackMoved`, `miniMap` e `renderMiniMap`, usados pelo 2D e pelo 3D;
o 3D voa a câmera entre estações (1–9), mostra o chão (0) e anda (WASD), com minimapa 2D `role=img`; o item que mudou ganha `moved` e a
estação pisca na cor dela, sem pisca em reduced-motion; guarda `shared-nav` no `scene_viewer_check.py`; casos (x1) a (x5) na bancada
com 11 mutantes; KB `scene-projection.md` com a seção «Navegação e leitura».

## Achados

R1 (diff inteiro, cabeça db75086a2):
1. (blocking) `trackMoved` marcava `moved` na perda e na volta da fonte (`unmeasured`); cenário: o retrato do baton-pulse some e volta com o mundo parado e todo ator pisca. Curado: o estado `unmeasured` é ignorado.
2. (blocking) a KB afirmava que as teclas só valem sem painel; o código não consulta o painel (W anda com o painel aberto). Curado: a frase saiu e o fato entrou como fora de escopo.
3. (non-blocking) a bancada não guarda a aplicação da classe `moved` nem o ramo reduced-motion em JS. Limite declarado.
4. (non-blocking) a guarda `NAV_OWN` só casa `/^[0-9]$/`. Limite declarado.
5. (non-blocking) o diff do `flash` por transição do 2D não é visto pela guarda. Limite declarado.
6. (non-blocking) a guarda de reduced-motion não confere que `.station.pulse` e `animation: none` são a mesma regra. Limite declarado.
7. (non-blocking) o foco por tecla podia rolar o palco. Curado com `preventScroll`.
8. (non-blocking) o comentário do (x5) e uma frase da KB sobre «o mesmo que no 2D» excediam o medido. Curados.
9. (non-blocking) reduced-motion ligado no meio de um voo, e dois retratos em menos de 1,3 s no 2D. Limite declarado.

R2 (delta, cabeça ec1ac19f7):
10. (blocking) o primeiro retrato `unmeasured` gravava a referência e o primeiro medido movia todos; o mesmo para ator novo. Curado: `unmeasured` nunca entra no mapa de referência; casos de entrada e de ator novo no (x1) e o mutante x1c.
11. (non-blocking) o foco da cápsula «Sua vez» no 3D rolava o palco. Curado com `preventScroll`.
12. (non-blocking) o x1b não cobria a lacuna na entrada. Curado junto com o 10.

R3 (delta, cabeça 089fd730a):
13. (non-blocking) a KB dizia 12 registros da fatia 5; são 13. Curado.

## Mutantes

Da bancada: x1 (sem o teto da contagem), x1b e x1c (sem a guarda do `unmeasured`), x2 (sem a comparação com o retrato anterior), x3 (precedência
you > live > idle), x4a a x4f na guarda `shared-nav` reprovam a cura revertida. Do refutador, na cópia: a lacuna na entrada sobrevivia ao x1b (achado 10).
Família scene na cabeça revisada: verde; pré-voo verde (148 passam, com a família shell_pipefail_robustness).

## Limites declarados

- A bancada mede `trackMoved` no node e a presença das chamadas; a classe `moved` e o pisca desligado em reduced-motion no JS foram vistos no navegador (script CDP avulso) e não têm caso no repo.
- A guarda `shared-nav` barra a tabela de dígitos escrita como `/^[0-9]$/` e o diff `prevState.get(...) !== …state`; o `flash` por transição do 2D compara estado por conta própria.
- A guarda de reduced-motion confere que o bloco cita `.station.pulse` e algum `animation: none`, não que são a mesma regra.
- Reduced-motion ligado no meio de um voo o faz parar até o próximo redesenho; no 2D, dois retratos em menos de 1,3 s deixam o `pulse` do segundo sair cedo.
- Com o painel aberto o W anda a câmera (as teclas não consultam o painel).
