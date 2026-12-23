---
branch: fix/sac-1528-scene-stale-cache
pr: pendente
date: 2026-12-21
reviewed_diff_sha256: pendente
reviewed_head: 55befd079
findings_total: 9
findings_real: 9
findings_blocking: 1
tokens: 0
duration_min: 85
findings_fixed: 4
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: refute1528 (1ª passada, ef922bb96) + refute1528b (delta, 55befd079), opus, cópias destacadas
nota: "tokens não medidos pelo refutador (estimativa dele ~60 mil na passada do delta); duração é a da passada do delta, a maior parte esperando carga 16-21"
---

# Passada adversarial: `fix/sac-1528-scene-stale-cache`

## O que muda

O retrato da cena ganha um teto padrão de 25 min (`stale_after` 1500 s) e um cache da leitura do retrato. A cura
da 1ª passada faz a fonte sem `stale_after` entrar no mínimo como o padrão, e o cache passa a ser chaveado por
inode e ctime, com uma janela por `max(mtime, ctime)` e uma cópia na devolução.

## Achados

- **B1 (blocking, curado em 55befd079):** fonte sem valor ao lado de uma fonte com valor maior deixava o retrato
  medido além do padrão. Agora a fonte sem valor entra como 1500. O delta sondou o `resolve()`: `[3600, sem valor]`
  dá 1500 e fica stale aos 2400 s; `[3600]` sozinha dá 3600.
- **N1 (curado):** o cache não via um rename sobre o arquivo. Agora a chave leva inode e ctime.
- **N2 (curado):** a janela usava só o mtime. Agora usa `max(mtime, ctime)`.
- **N4 (curado):** o cache devolvia o objeto compartilhado. Agora devolve uma cópia (`_copy_loaded`).
- **N3 e N5:** declarados na KB, como limite.
- **L1, L2 e L3 (delta):** em Limites.

Bancada `scene,scene_tour` em 55befd079: 330 ✓ e 0 ✗. Os 10 mutantes de `sw` reprovam o caso deles.

## Mutantes

`descarta-sem-valor`, `sem-inode-e-ctime`, `sem-janela`, `devolve-compartilhado` e os 6 anteriores: todos
reprovam. O refutador do delta provou à mão os mutantes da âncora (L1) e os parciais (L2 e L3) abaixo.

## Limites declarados

- **L1:** o bloco `if stale_after is None` (l.252-254) ficou sem mutante. Ele só é alcançado com `sources: {}`.
- **L2:** o `cache-rename` prova "inode OU ctime", não cada um. Falta o caso de regravar no lugar com o mtime
  restaurado.
- **L3:** o `cache-fresh` não isola o ctime. Falta o caso com o mtime recuado e o ctime fresco.
- **NaN e inf:** o `resolve` confia no lint (`shape` exige um inteiro ≥ 1), e o servidor e o tour recusam
  servir antes do `resolve`. Isso já era assim antes da cura.
- **plugin-bundle (a) e (b2) e selector-per-file (a):** falham também na origin/main 678f9e0f1. Não são deste
  diff. O selector-per-file vai no SAC-1525 (teto do seletor). O plugin-bundle (golden-baton.sh cita um caminho
  só do core) vai num card próprio.
