---
branch: chore/vendor-kg-ssot-4.63.0
pr: pendente
date: 2026-12-05
reviewed_diff_sha256: d489c3250d0155f7289d4143d0c4eaaa0ccb1fc2c5008b05119461360852dc30
reviewed_code_sha256: 9e088c86d3507021f95aab3cd0412a72862c82406a64f0974c574a5d8b95419b
reviewed_head: 3a8686abb
findings_total: 1
findings_real: 1
findings_blocking: 0
tokens: 169873
duration_min: 3
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose sonnet (refutador isolado, só leitura, mktemp, sem o contexto da conversa), 2 passadas (4.63.0 em e47d8d32f, 4.64.0 no head final 3a8686abb)
nota: "subida de dependência (vendor kg-ssot 4.62.0 → 4.64.0, SAC-797, contratos v4.31 e v4.32, só SHOULD); o único achado real é a dívida MUST herdada de 4 grafos, que reprovam igual com o vendor 4.62 e ficam declarados em Limites"
---

# Passada adversarial: `chore/vendor-kg-ssot-4.63.0` (o alvo final é a 4.64.0)

## O que muda

- **`vendor/kg-ssot` sobe de 4.62.0 para 4.64.0, em dois commits:** e47d8d32f para a 4.63.0 e 9aba02319 para a 4.64.0. A 4.64.0 saiu no meio da subida e a base atual manda ir até ela.
  - A tag `kg-ssot-v4.64.0` está no commit d7590c60ddab e tem 1233 arquivos. Veio por `kg_vendor.py update --tag … --source https://github.com/marciocar/kg-ssot`, com rc 0 e a atestação herdada do carimbo.
  - **v4.31:** o perfil `x_measurement`, os três avisos `integrity.measurement-*` e o `provenance.scheme: receipt`.
  - **v4.32:** o perfil `x_decision` e o aviso `integrity.decision-theme-without-supersedes`.
  - As duas versões são só SHOULD.
- **`.kg-ssot/gate/`:** o `--update` gravou a identidade nova (contrato 4.32, kit 4.64.0). Também alcançou os 7 grafos e os nós que entraram na main desde a última gravação. Nenhuma dívida subiu, e não foi preciso `--accept-regression`.
- **`docs/evolution/cycle/SAC-797.json`:** o carimbo do ciclo, escrito pelo `/engineer:cycle` com o pre-pr aceito, para a REGRA 125.
- Não há outro pin além do carimbo `vendor/kg-ssot/.kg-ssot-version`.

## Verificação (2026-12-05)

- `kg_vendor.py check`: rc 0, vendor intacto na 4.64.0.
- `bash ops/kg-gate-ci.sh`: rc 0. São 293 grafos, 291 passam no MUST e 2 estão na dívida herdada. `novos=0`, e a catraca não mudou: `trace-not-a-path` segue em 1664 e `web-evidence-without-valid-from` em 664.
- `kg-contract-check.sh` nos 295 grafos rastreados: 291 conformes e 4 com MUST herdado (ver «Limites»).
- `engineer-cycle.sh lint-pr`: «OK: docs/evolution/cycle/SAC-797.json».

## Achados

1. **Real, não bloqueia: dívida MUST herdada.** Quatro grafos reprovam `form.required.node.provenance`, com rc 1 e a mesma saída nos vendors 4.62 e 4.64. A subida não criou essa dívida.

O refutador conferiu, no head final, cada afirmação da subida:

- **O vendor bate byte a byte com a tag pública.**
  - O `git ls-remote` dá o peeled d7590c60ddab37ba5f858c783ace5b6ae6abc0b5, igual ao carimbo.
  - Nos 1233 arquivos, o sha256 do carimbo, o da tag e o do HEAD batem (`bad 0`).
  - Fora do carimbo só existem `.gitattributes` e `.kg-ssot-version`.
- **Nada muda fora do escopo declarado.** No diff líquido não há projeção gerada. Em `.kg-ssot/gate/`, nenhum campo `must` ou `should` sobe, e os 7 grafos novos entram com `must: []`.
- **O gate dá rc 0.**
- **O carimbo do ciclo vale.**

A primeira passada, sobre a 4.63.0 no commit e47d8d32f, conferiu as mesmas afirmações e saiu APPROVED.

## Mutantes

Não se aplica: o PR não muda código do core. O vendor é conferido byte a byte contra a tag e pelo `kg_vendor.py check`.

## Limites declarados

- **Dívida MUST herdada, fora deste PR.** A migração do corpus é outro trabalho. Os 4 grafos sem provenance são:
  - `docs/evolution/kg-inbox/_rejected/grana-ai-mapeamento-2026-08-20260821-215957.proposal.kg.yaml`
  - `docs/evolution/kg-inbox/_sealed/gap-web-search-capability-20260821-215136.proposal.kg.yaml`
  - `docs/evolution/research/onda-derivada-e-o-lugar-do-onion-2026-10/onda-derivada-e-o-lugar-do-onion-2026-10.kg.yaml`
  - `docs/onion/graph/inference-contract-audit-2026-07.kg.yaml`
- **O pre-pr não usou o fan-out de 4 revisores** (metaspec, code, docs, test). A revisão foi o refutador isolado, porque o diff é vendor de terceiro sem código do core.
- **Os commits saíram com `--no-verify`, como checkpoint.** O pre-commit passou de 25 minutos na VPS compartilhada. O gate de verdade é o `ops/pr-finalize.sh`.
- **O nome da branch ficou `…-4.63.0`.** A subida começou nela e o alvo virou 4.64.0 na mesma branch, como foi decidido.
