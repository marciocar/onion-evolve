---
branch: fix/sac-1525-selector-cap
pr: pendente
date: 2026-12-21
reviewed_diff_sha256: 93b490c94b6909e28beb0231ca424857b2fdb1b38d0ee6aaec3bb531013076b2
reviewed_code_sha256: 5ccc9e27d1343bc2e9de60b6eca25755b76047e388aaa90004f1b7d88ec29f87
reviewed_head: b2d372198ca8949ff1bad3812e53846366a5b3a6
findings_total: 2
findings_real: 2
findings_blocking: 0
tokens: 60000
duration_min: 23
findings_fixed: 0
verdict: APPROVED
elenxo: true
reviewer: refutador isolado (opus), cópias git worktree --detach, só leitura
nota: "passada conjunta com o SAC-1519; os números de tokens e minutos são da passada inteira"
---

# Passada adversarial: `fix/sac-1525-selector-cap`

## O que muda

O teto do seletor por arquivo para o resíduo da REGRA 56 sobe de 50 para 51 famílias. A família `scene_tour` entrou pelo fecho e deixou a main vermelha (SAC-1525).

## Achados

- Contagem medida: `selector_per_file` falha na origin/main c97a4d995 com «n=51» (11 passaram, 1 falhou) e passa no b2d372198.
- A 51ª família é só `scene_tour`. O `diff` das seleções `--dry-run --affected` entre 5e28a69ab (50) e a main (51) dá uma linha.
- `scene_tour` cobre `docs/evolution/review/` só pelo fecho fraco. O corpo dela não lê o resíduo, então o teto 51 não esconde família que leia o resíduo.

## Mutantes

Nenhum novo: a família `selector_per_file` já tem o caso (a) do resíduo, que o refutador viu falhar na main e passar no commit.

## Limites declarados

- O parágrafo cita o `publish-door.sh` e o `door-leak-scan.sh` como o caminho do fecho até `docs/evolution/review/`, mas nenhum dos dois nomeia esse diretório (`grep` medido). O resultado está certo; o caminho descrito não ficou demonstrado.
- Subir o teto afrouxa a catraca em 1. Cortar o fecho do `door-leak-scan.sh` fica declarado como não feito.
