---
branch: chore/kgssot-vendor-480
pr: pendente
date: 2026-12-20
reviewed_diff_sha256: aa815d9bb95bcf8506cff58177bb1d17c6c91e59eca083845c33d9dcd32fb650
reviewed_code_sha256: f9691379867ca11d949e1e5dd0cdd6da4c654c13afd7270271d508e333367e35
reviewed_head: 0f3c6610e
findings_total: 1
findings_real: 1
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 0
verdict: APPROVED
elenxo: false
reviewer: core (verificação mecânica, sem refutador isolado)
nota: "Subida de vendor pelo kg_vendor.py, sem edição à mão: o diff é só vendor/kg-ssot/ (26 arquivos), conteúdo da release kg-ssot-v4.80.0, revisada no repo dela. A verificação aqui é mecânica: kg_vendor.py check rc 0 (procedência e 1360 arquivos), pré-voo da subida de vendor com 115 famílias e 3828 casos verdes, e o contrato nos 303 grafos rastreados. Sem refutador isolado, porque não há código do core no diff. tokens e duração 0 = não medidos."
---

# Passada adversarial: `chore/kgssot-vendor-480`

## O que muda

Vendor kg-ssot 4.79.0 → 4.80.0 (KG-112). Entra o `tools/kg_index.py` (índice SQLite derivado, só leitura), fora do perfil
gate. O contrato segue na v4.37.

## Achados

1. (non-blocking, pré-existente) Duas propostas arquivadas da kg-inbox (`_rejected` e `_sealed`) reprovam no contrato por
   nó confirmed sem provenance. Reprovam igual na 4.79.0, e o lint não as cobra. Foi aberto o card KG-149.

## Mutantes

Nenhum mutante novo: o diff não traz guarda do core. Os mutantes das 115 famílias da bancada que exercitam a kg-ssot rodaram no pré-voo.

## Limites declarados

- A revisão desta subida é mecânica (procedência, contrato e bancada), não uma passada isolada; o conteúdo do vendor é
  revisado no repo do kg-ssot.
