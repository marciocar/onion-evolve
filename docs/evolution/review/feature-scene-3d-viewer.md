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
de estado do adaptador), a guarda `scene_viewer_check.py` (external-url, 3d-own-state, 3d-no-fallback) e 20 casos novos
na família `run_scene_selftests`. KB `scene-projection.md` 1.1.0; nós `E_2D_SEEN_IN_BROWSER` e `D_SCENE_3D_PRIMITIVES`.

Cura da reprovação do refutador isolado: o `host_of` lê o host pelo parse WHATWG (`\` vale `/` em http(s) e ws(s)),
e `http://evil.example\@localhost/x.js` passou de rc 0 a rc 1; a guarda fecha `srcset` com «//host», `wss?://` e
WebSocket/EventSource no 2D; o shader ou link falho cai em `/?3d=shader` com texto próprio no 2D, não mais em
«não tem WebGL»; a KB conta os casos e mutantes da bancada.

## Achados

## Mutantes

Da bancada (cada um com guarda de mutação aplicada): (p2) script de CDN, (p3) `src="//host"`, (p6) `@import "//host"` e
userinfo, (q) pose de `scene.states`, (q2) pose fixa, (r) sem a queda, (r3) o 2D com outro parâmetro, (r4) queda vazia,
(r2) queda medida no navegador, (s) bind em 127.0.0.2 visto no socket, (t) sem a rota `/3d`; da cura do refutador:
(p7) `evil.example\@localhost` e `\@127.0.0.1` (dois mutantes), (p8) `srcset` com «//host» no 2º candidato, (p9)
`wss://evil.example`, (p10) WebSocket no 2D, (p11) EventSource no 2D, (r5) shader sem motivo próprio no 3D e 2D sem
ler `shader` (dois mutantes). Total contado da bancada: 20 mutantes em 20 casos do 3D (56 casos na família, 0 skip).

## Limites declarados

Da sessão de execução, para o refutador conferir: o estado «late» (servidor calado por mais de 1 min) no canvas, a
restauração do contexto WebGL e a nova tentativa da carga da cena foram lidos no código, não medidos no navegador; o
fallback no navegador vira skip em máquina sem Chromium; o 3D não foi visto em GPU real nem em navegador que não seja
Chromium.

Da cura do refutador: a guarda `external-url` pega o descuido textual; a barreira contra serviço externo é o CSP do
scene_server. Ficam como limite as formas montadas por concatenação, o escape `\2f` em CSS, `https:\/\/` em JS e
`href="https:host"`. A queda por shader (`/?3d=shader`) foi lida no código e na guarda estática, não provocada num
navegador. O `3d-own-state` não vê pose derivada de `a.class` (hoje o código está correto; fica como limite, sem cura).
