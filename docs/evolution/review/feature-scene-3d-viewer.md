---
branch: feature/scene-3d-viewer
pr: pendente
date: 2026-12-14
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: PREENCHA
findings_real: PREENCHA
findings_blocking: PREENCHA
tokens: PREENCHA
duration_min: PREENCHA
findings_fixed: PREENCHA
verdict: PREENCHA
elenxo: PREENCHA
reviewer: PREENCHA
nota: ""
---

# Passada adversarial: `feature/scene-3d-viewer`

> Preencha o frontmatter: os campos numéricos são números (0 = não medido, dito em `nota:`); `verdict` é um
> de: APPROVED FIXED REJECTED REJECTED_AND_FIXED NO_FINDINGS; `elenxo` é true ou false. `reviewed_diff_sha256: pendente` fica: o pr-finalize carimba.
> `reviewed_head` é o commit que o refutador LEU: código escrito depois dele faz o carimbo recusar (re-revise e troque o head). Commite o código ANTES de pedir a revisão.
> `findings_blocking` = quantos dos reais BLOQUEIAM (0 ≤ blocking ≤ real); o resto é LIMITE e vai em
> `## Limites declarados`. Aqui 0 quer dizer "nenhum bloqueia": se a passada não triou, APAGUE a linha
> (ausente = não triado). Régua: `.claude/commands/common/prompts/review-triage.md`.
> Confira com `bash .claude/validation/review-artifact-check.sh --schema <este arquivo>`. Apague este bloco.

## O que muda

SAC-1211, fatia 2 da projeção em cena (SAC-1154): o 2D visto num Chromium headless (um defeito curado: a cápsula
«Sua vez» verde com dado velho), o visor 3D em `/3d` (WebGL 1 cru, sem biblioteca e sem URL externa, lendo só a função
de estado do adaptador), a guarda `scene_viewer_check.py` (external-url, 3d-own-state, 3d-no-fallback) e 14 casos novos
na família `run_scene_selftests`. KB `scene-projection.md` 1.1.0; nós `E_2D_SEEN_IN_BROWSER` e `D_SCENE_3D_PRIMITIVES`.

## Achados

## Mutantes

Da bancada (cada um com guarda de mutação aplicada): (p2) script de CDN, (p3) `src="//host"`, (p6) `@import "//host"` e
userinfo, (q) pose de `scene.states`, (q2) pose fixa, (r) sem a queda, (r3) o 2D com outro parâmetro, (r4) queda vazia,
(r2) queda medida no navegador, (s) bind em 127.0.0.2 visto no socket, (t) sem a rota `/3d`.

## Limites declarados

Da sessão de execução, para o refutador conferir: o estado «late» (servidor calado por mais de 1 min) no canvas, a
restauração do contexto WebGL e a nova tentativa da carga da cena foram lidos no código, não medidos no navegador; o
fallback no navegador vira skip em máquina sem Chromium; o 3D não foi visto em GPU real nem em navegador que não seja
Chromium.
