---
branch: chore/kgssot-vendor-476
pr: pendente
date: 2026-12-15
reviewed_diff_sha256: a86423cdf17bf3dbbca69053c42f05918132b21b76505e4159be91e47084ef34
reviewed_code_sha256: 5d37eab828bf0ad04f1f99c5ee8ef0f815407dabd568b11686e47d84aff48783
reviewed_head: d98dd3af6829101e9d7b5c7e16c328b02408b78d
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 153255
duration_min: 7
findings_fixed: 2
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: refuter-1280 (code-reviewer, cópia mktemp só leitura)
nota: "os 2 corrigidos são deste texto (achados 2 e 3); os outros 2 viraram os cards SAC-1317 e SAC-1318"
---

# Passada adversarial: `chore/kgssot-vendor-476`


## O que muda

`vendor/kg-ssot` sobe de 4.75.0 para 4.77.0 pela tag oficial `kg-ssot-v4.77.0` (commit público 7c0a33a48ae7), com
`kg_vendor.py update --verify-attestation` e `check` rc 0 (1356 arquivos). A 4.76.0 foi um passo intermediário da
branch e não subiu sozinha. O `change` do `spec/release.json` diz class security, contract_changed true,
verdicts_changed true, advisories CVE-2026-142207.

- **PyYAML 6.0.5** no `requirements.txt` com hash. Nada se reinstala sozinho: depois do merge,
  o core roda à mão, no venv `~/.venvs/onion-core`, `pip install --require-hashes -r vendor/kg-ssot/tools/requirements.txt`.
  Os demais ambientes Python que usam esse pino estão no SAC-1317.
- **Contrato v4.37**, só SHOULD: o perfil `x_event`, julgado só quando presente.
- **Efeito nos vereditos dos grafos do core: zero mudança.** Medido no GitHub: a main 809be9da3 com a 4.75.0 (run
  49661512704) e o head d98dd3af6 com a 4.77.0 (run 49677237434). Os 299 grafos passam no MUST nas duas, e as 11
  contagens SHOULD são idênticas. Essa medição compara o SHOULD pelo total de cada código; a comparação grafo a grafo é
  da passada isolada: 347 grafos versionados fora do vendor, com zero diferença.
- **Linha de base do gate** (`.kg-ssot/gate`), regravada com `kg_gate.py --update` pelos `--exclude` do CI, sem aceitar
  regressão:
  - identidade em `contract.json`: contrato 4.36 para 4.37 e kit 4.73.0 para 4.77.0;
  - 8 registros regravados, só com hashes de nós que outros PRs já puseram na main: `curation-verdicts-core-seal-2026-11`,
    `federation-health-2026-07`, `memory-mechanisms-2026-11`, `merge-accel-2026-11`, `peek-ledger-2026-11`,
    `preflight-gap-2026-10`, `rito-task-manager-2026-09` e `tm-kg-provider-2026-12`;
  - 3 registros novos, com MUST e SHOULD vazios: `codetavern-factory-2026-12`, `hourly-diary-2026-12` e
    `transcript-search-2026-12`.

Bancada completa (run 49681301660) e lint completo (run 49677237434) verdes no head d98dd3af6. Card SAC-1280.

## Achados

1. (LIMITE, SAC-1317) O merge troca o pino, não o que já está instalado em outros ambientes Python. A exposição é
   anterior à branch, que não a piora.
2. (LIMITE, corrigido) O texto dizia que o venv «se reinstala», como se fosse automático. É passo manual, agora com o
   comando.
3. (LIMITE, corrigido) O run citado para os vereditos era do head c682a090d, anterior à regravação da base. Agora cita o
   do head revisado, com as mesmas contagens.
4. (LIMITE, SAC-1318) Três comentários do core ainda descrevem o PyYAML 6.0.3 sem wheel cp315
   (`.github/workflows/onion-validate.yml:109`, `ops/migrate-python-service.sh:9` e `:38`). São anteriores à branch.

Resistiu à refutação: a superfície (61 arquivos, nenhum fora do escopo); a origem (atestação rc 0 e 1356 arquivos iguais
ao manifesto por sha256); os hashes do PyYAML 6.0.5 iguais aos do PyPI; e a base do gate, que regravada a partir da
antiga sem aceitar regressão dá o mesmo resultado.

## Mutantes

Não se aplica: a subida não muda código do core. A conferência é o hash contra a release atestada.

## Limites declarados

- A junção com a main posterior a 809be9da3 não foi testada: o `git merge-tree` contra 773183c28 sai sem conflito, e o
  rebase vem no pr-finalize.
- A suíte de conformidade do vendor (1100 casos) não foi rodada pelo refutador.
- O efeito nos adotantes e nas portas não foi medido.
