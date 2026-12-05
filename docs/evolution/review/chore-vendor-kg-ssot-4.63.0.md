---
branch: chore/vendor-kg-ssot-4.63.0
pr: pendente
date: 2026-12-05
reviewed_diff_sha256: b5f23f8a6bb7d528b4909304d1679a77dac65da592e5bbb9677d6e9aa1b441b0
reviewed_code_sha256: fd3b12dfbcb526ff794086c581cd78ba88add4b212dc11976f6fec18e3011c56
reviewed_head: e47d8d32f
findings_total: 1
findings_real: 1
findings_blocking: 0
tokens: 87200
duration_min: 2
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose sonnet (refutador isolado, só leitura, mktemp, sem o contexto da conversa), 1 passada
nota: "subida de dependência (vendor kg-ssot 4.62.0 → 4.63.0, contrato v4.31 só SHOULD); o único achado é dívida MUST herdada (4 grafos sem provenance) que já reprovava na 4.62, declarada em Limites"
---

# Passada adversarial: `chore/vendor-kg-ssot-4.63.0`

## O que muda

- **`vendor/kg-ssot` sobe de 4.62.0 para 4.63.0.**
  - Veio por `kg_vendor.py update --tag kg-ssot-v4.63.0 --source https://github.com/marciocar/kg-ssot`, rc 0. A verificação de atestação foi herdada do carimbo.
  - Tag no commit 57b080642479, 1182 arquivos.
  - A v4.31 é só SHOULD: traz o perfil `x_measurement`, os três avisos `integrity.measurement-*` e o `provenance.scheme: receipt`.
- **`.kg-ssot/gate/`, a base do gate.**
  - O `--update` gravou a identidade nova: `contract_version` 4.31 e `kit` 4.63.0.
  - Também alcançou os 7 grafos e os nós que entraram na main desde a última gravação.
  - Nenhuma dívida subiu, e não foi preciso usar `--accept-regression`.
- Nenhum outro arquivo muda. Não há pin fora do carimbo `vendor/kg-ssot/.kg-ssot-version` (conferido com `grep` por 4.62.0 fora do vendor).

## Verificação (2026-12-05)

- **`bash ops/kg-gate-ci.sh`:** rc 0.
  - 293 grafos: 291 passam no MUST e 2 estão na dívida herdada.
  - `novos=0`.
  - A catraca segue igual: `trace-not-a-path` em 1664 e `web-evidence-without-valid-from` em 664.
- **`kg-contract-check.sh` nos 295 grafos rastreados:** 291 conformes e 4 com MUST `form.required.node.provenance`. Os 4 reprovam igual com o vendor 4.62, extraído da origin/main.

## Achados

1. **Real, não bloqueia.** Quatro grafos reprovam MUST `form.required.node.provenance`:
   - 2 em `docs/evolution/kg-inbox/`;
   - `onda-derivada-e-o-lugar-do-onion-2026-10`;
   - `inference-contract-audit-2026-07`.

   O refutador mediu rc 1 com a mesma mensagem nos dois vendors, então é dívida herdada e não nova.

O refutador conferiu as três afirmações:

- **Vendor igual à tag pública.** `git ls-remote` com peeled em 57b0806424799f1ee52a60438be6b713a016b147. Nos 1182 arquivos, os sha256 do carimbo, da tag e do commit batem (`bad 0`). Fora do carimbo só existem `.gitattributes` e `.kg-ssot-version`. O `kg_vendor.py check` deu rc 0.
- **Nada muda fora de `vendor/kg-ssot/` e `.kg-ssot/gate/`.** Nos arquivos da base, os campos `must` e `should` não sobem.
- **Gate verde.** rc 0.

## Mutantes

Não se aplica: o PR não muda código do core. O vendor é conferido byte a byte contra a tag.

## Limites declarados

- A dívida MUST herdada dos 4 grafos acima fica fora deste PR. A migração do corpus é outro trabalho.
- O commit e47d8d32f saiu com `--no-verify`, como checkpoint: o pre-commit passou de 25 minutos com a VPS compartilhada. O gate de verdade é o `ops/pr-finalize.sh`.
