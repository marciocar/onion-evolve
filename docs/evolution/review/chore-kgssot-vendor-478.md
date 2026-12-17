---
branch: chore/kgssot-vendor-478
pr: pendente
date: 2026-12-17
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

# Passada adversarial: `chore/kgssot-vendor-478`

> Os campos `PREENCHA` do frontmatter e a seção «Achados» são da passada isolada, que o core conduz.
> `reviewed_diff_sha256: pendente` fica: o pr-finalize carimba.

## O que muda

`vendor/kg-ssot` sobe de 4.77.0 para 4.79.0 pela tag oficial `kg-ssot-v4.79.0` (commit público `71746cbab227`), com
`kg_vendor.py update` rc 0 (a verificação da atestação herdada do carimbo) e `check` rc 0 (1357 arquivos, todos
conferidos por sha256). O card SAC-1379 nasceu para a 4.78.0, que não chegou à main: a subida foi direto para a 4.79.0.
O histórico da branch guarda os dois passos (4.77.0 → 4.78.0 → 4.79.0).

- **Contrato v4.37, sem mudança nas duas releases.** O `change` do `spec/release.json` da 4.79.0 diz class feature,
  contract_changed false, verdicts_changed false, advisories vazio; o da 4.78.0 dizia o mesmo.
- **4.78.0.** Em `tools/` entra o `kg_change.py` (plano de mudança por id de nó: `check`, `apply` e `revert`), de uso
  opcional. Nada no core o chama. Quem o usar deve pôr `.kg-change/` (os recibos) no `.gitignore`.
- **4.79.0, o servidor MCP de referência (`tools/kg_mcp.py`).** Passa a deixar de fora os mesmos caminhos que o
  `kg_query.py --root` (`vendor/*`, `fixtures/*`, `*/fixtures/*`, `docs/materials/*` e pasta com `.kg-ssot-version`),
  com `--exclude` e `--no-default-excludes`; `kg_write`/`kg_delete` num caminho excluído são recusados; o `kg_validate`
  segue julgando com o armazém inteiro. O `--read-only` deixa de criar a trava `.kg-store.lock` e a linha dela no
  `.git/info/exclude`. O MCP Bundle ganha a opção «Include vendor and fixtures».
- **4.79.0, `tools/kg_store.py`.** Os três armazéns aceitam `read_only=True` (padrão False). O core usa o `kg_store`
  pelo adapter `kg` do task manager, pelo `card-node.py` e pelo `onion-kg-writer`, e nenhum passa `read_only`: o
  comportamento deles não muda. O core não roda o `kg_mcp.py`.
- **Base do gate (`.kg-ssot/gate`) intocada.** As notas não pedem regravação e o `ops/kg-gate-ci.sh` passa com a base
  atual. O `contract.json` segue dizendo kit 4.77.0, que é o kit que gravou a base.
- **Ação pedida pelas notas ao core: nenhuma.**

## Prova prévia

O teste nos consumidores rodou antes, no notebook, para a 4.78.0, contra o core 0682e887f: rc 0, 70 famílias, bancada e
gate rc 0 no candidato e no controle, sem regressão. Recibo
`~/.local/state/onion/measurements/kg-consumer-check-9006c12046263d898a7014aa40e9828121cb76bb.json`
(sha256 00a413a5538e), candidato `9006c1204626`. Não houve prova prévia equivalente para a 4.79.0.

## Medido nesta branch

Sobre a 4.79.0, base `96d3a7ecc`, head `8b388e42a`, um lote pelo lease (P2), uma família por vez:

| passo | rc |
|---|---|
| `ops/kg-gate-ci.sh` | 0 |
| kg_gate_ci, kgssot_tools, kg_contract_check, kg_ssot_require_hashes, kg_radar_contract, kg_radar_integrity | 0 |
| kg_trace_resolve, kg_trace_root_file, kg_vocab_ci, kg_criterion_ci, kg_migrate_v3, kg_read_leg | 0 |
| kg_census_parity, kg_freshness, kg_projection | 0 |
| task_manager_kg, task_manager_card_node, mcp_onion_kg_writer (as que usam o `kg_store`) | 0 |
| `lint-artifacts.sh` completo | 0 (0 HARD; 23 SOFT, nenhum desta branch) |

Sobre a 4.78.0 (base `6ac709c14`) já tinha rodado um lote de 31 famílias e o lint, todos rc 0; as famílias sem
relação com a kg-ssot (design_setup, decide, adopter_shape e outras) não foram repetidas na 4.79.0.

Card SAC-1379.

## Achados

A preencher pela passada isolada.

## Mutantes

Não se aplica: a subida não muda código do core. A conferência é o hash contra a release atestada.

## Limites declarados

- A prova prévia é da 4.78.0 e do core 0682e887f; a branch parte da 96d3a7ecc e traz a 4.79.0.
- A suíte de conformidade do vendor não foi rodada aqui.
- O efeito nos adotantes e nas portas não foi medido.
- A bancada completa não rodou aqui; o pré-voo roda sobre o head do pre-pr.
