---
branch: chore/kgssot-4.75.0
pr: pendente
date: 2026-12-13
reviewed_diff_sha256: e66aa5139c7673d5d550b2b5319f33c56145ae61948b56f0bbf4e6649165d0cd
reviewed_code_sha256: f3a93f9bbe25fc35d5a85b6e3c6dba8802b0ae23f3366e6d0843d268368e73c9
reviewed_head: 2822f7e94
findings_total: 6
findings_real: 6
findings_blocking: 0
tokens: 60000
duration_min: 12
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: refuter-1198 (code-reviewer, cópia mktemp só leitura)
nota: "tokens e duração estimados pelo core: o relatório do refutador veio cortado antes da contagem"
---

# Passada adversarial: `chore/kgssot-4.75.0`


## O que muda

`vendor/kg-ssot` sobe de 4.74.0 para 4.75.0 pela tag oficial `kg-ssot-v4.75.0` (efde3fa912ae), com
`kg_vendor.py update` e `check` intacto (1342 arquivos). O `change` do `spec/release.json` diz class feature,
contract_changed false, verdicts_changed false, scope «docs spec/release.json change». Medido no head
48188b72c: radar de integridade rc 0 nos 312 grafos rastreados (REGRA 52); pré-voo P1 da subida de vendor
(116 famílias, 3775 passaram, rc 0). Card SAC-1198.

A passada isolada (refutador-1198, cópia mktemp só leitura) rodou sobre 2822f7e94: APPROVED, sem achado bloqueante.

## Achados

1. (non-blocking) O vendor bate byte a byte com a tag kg-ssot-v4.75.0 (efde3fa912aec4d0): 1342 esperados pelo release.json.files menos mirror_only, nenhum faltando, nenhum divergente, nenhum hash do carimbo divergente. Sobram só .gitattributes e .kg-ssot-version, do lado do adotante.
2. (non-blocking) Nada fora do escopo: o diff fora de vendor/kg-ssot é só o carimbo do ciclo e este resíduo.
3. (non-blocking) `kg_vendor.py check --dest vendor/kg-ssot` sai rc 0, «vendor intact».
4. (non-blocking) Sem mudança de contrato: nenhum arquivo em tools/ nem schema muda. Em spec/ mudam só release.json (versão, tag e o objeto change) e kg-contract-identities.json (a tag 4.75.0 no contract_version 4.36). Os quatro leitores do release.json no core leem tag e version e não validam o conjunto de chaves.
5. (non-blocking, LIMITE) O «312 grafos» do commit não se reproduz. O refutador mediu 345 .kg.yaml versionados fora do vendor: 338 dão rc 0, e os 7 com rc 1 são fixtures negativas de propósito, que já falham igual na base fb9dba139. Sem regressão, mas o número precisa vir com o comando que o gera.
6. (non-blocking, LIMITE) No PR, o seletor do CI dá `nivel=completo` pela regra 2b (diff em vendor/kg-ssot leva à bancada completa no CI); não é o failsafe. O pré-voo local rodou 116 famílias (as 115 de `preflight-families.sh --kgssot` mais a da catraca).

## Mutantes

Não se aplica: a subida de vendor não muda código do core. A conferência é o hash contra a tag.

## Limites declarados

- Achado 5: o universo do radar fica declarado como 345 versionados (300 sem fixtures), não 312.
- Achado 6: a bancada completa da subida de vendor roda no CI por desenho (SAC-1130).
