---
branch: fix/sac-1537-plugin-bundle-main
pr: pendente
date: 2026-12-21
reviewed_diff_sha256: 138c04be7fe4861c2f7bbea858bfa3fb66e06c35cb1afa0dfef84a58a9359f0c
reviewed_code_sha256: 26010e16b3125c3300760a72e47ec5e2756459ea0796d58b784598e04bb68a89
reviewed_head: 6c86ab2bd0df39522542f7701198e3d144ad552c
findings_total: 4
findings_real: 3
findings_blocking: 0
tokens: 106640
duration_min: 16
findings_fixed: 1
verdict: APPROVED
elenxo: true
reviewer: claude-opus-5-5 (refutador isolado, worktree destacada, só leitura)
nota: "O refutador leu o 1badbbd8b. O delta até o 6c86ab2bd é só a cura do F2: uma linha de comentário no cabeçalho de ops/testing/selftest-family-times.tsv, conferida pela sessão."
---

# Passada adversarial: `fix/sac-1537-plugin-bundle-main`

## O que muda

- `.claude/utils/orchestration/golden-baton.sh`: o comentário deixa de citar o caminho nu do motor. A guarda do plugin (REGRA 74) reprovava a main por isso.
- `ops/testing/selftest-family-times.tsv`: 19 famílias com tempo local medido no notebook. A `task_manager_quota_fallback` fica de fora de propósito, e o cabeçalho diz por quê.
- `docs/onion/cycle-map.html` regenerado, mais o carimbo do ciclo.

## Achados

- **F1 (real, non-blocking):** o shard-plan (h) só fica verde porque a `task_manager_quota_fallback` (~1370 s) entra pela mediana (5 s). A main também não tem essa linha, então o PR não piora nada. O defeito está declarado no KG-244.
- **F2 (real, curado neste PR, 6c86ab2bd):** o cabeçalho dizia 20 linhas locais, mas são 19.
- **F3 (real, anterior ao PR, non-blocking):** o `golden-baton.sh` viaja no plugin sem o motor `approval/baton_grant.py`. O script falha fechado e não concede nada. Saiu para o card KG-271.
- **F4 (não é defeito):** a cura da guarda está confirmada. A regex do `plugin-bare-path-check.sh` casa na main e não casa no head, e a família `plugin_bundle` deu 7/0, rc 0.

## Mutantes

- A forma antiga do comentário, aplicada ao head, volta a casar na regex da guarda (medido pelo refutador na main).

## Limites declarados

- A família `shard_plan` estrita não foi medida na passada, porque a carga ficou acima de 12. No lugar dela rodou o `selftest-shard-plan.sh --project 8`, que é o modelo que o caso (h) lê. Antes, no notebook, ela deu 15/0 no 207af95b6.
- A completa no head final não rodou, por decisão da fila: o resultado é sabido (os ✗ da base) e o fechamento segue a regra «só o defeito novo».
