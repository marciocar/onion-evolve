---
branch: chore/kgssot-vendor-474
pr: pendente
date: 2026-12-13
reviewed_diff_sha256: bbec15195e8a6f6ef4c55f570cf9a3108cec3cfffbe758135db65428bf709d9a
reviewed_code_sha256: 5d8271c80f7edb41d7432663f3a95258968dd49e5cfd7a83ae3f7db64fb1afde
reviewed_head: 227c927d6
findings_total: 4
findings_real: 2
findings_blocking: 0
tokens: 40000
duration_min: 10
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: code-reviewer (passada isolada, só leitura numa cópia git archive do head)
nota: "tokens aproximados; o pré-voo completo deu verde no mesmo head (10258 casos) antes da passada"
---

# Passada adversarial: `chore/kgssot-vendor-474`

## O que muda

- O vendor kg-ssot sobe de 4.73.0 para 4.74.0 pelo instalador oficial (`kg_vendor.py`), sem mudar o contrato (segue v4.36).
- O baseline do gate (`.kg-ssot/gate/`) fica como está.

## Achados

1. (ok) O vendor é idêntico à tag `kg-ssot-v4.74.0` (`1cde3a003529`).
   - Os 1342 hashes do manifest batem com o `git archive` da tag, e não há byte divergente.
   - O `kg_vendor.py check` saiu rc 0.
   - Os 11 arquivos da tag que ficam fora do vendor são os de sempre (pyproject, pre-commit, release.yml, docs/demo).
2. (ok) O CHANGELOG diz a verdade. Fora a doc, o diff da tag 4.73→4.74 toca três coisas:
   - a tag entra na identidade 4.36 que já existia;
   - o `release.json` sobe de versão;
   - o `kg_audit.py`, onde o código novo só se alcança por `profile_sheets` → `to_xlsx`.
   Nenhum consumidor do core chama `kg_audit` nem a visão de perfil em xlsx.
3. (non-blocking) A identidade do contrato é igual na base e no head (`0a95fd2f…`). O baseline segue carimbando `"kit": "4.73.0"`, mas o gate só reclama de kit mais antigo que o da base. O campo se atualiza no próximo `--update` do gate.
4. (non-blocking, do produto) `_xlsx_value` aceita `"-0"`/`"-0.00"`, e a célula perde o sinal escrito. Isso não afeta o core e foi repassado à sessão kg-ssot como sinal.

## Gate e pré-voo

- `ops/kg-gate-ci.sh` saiu rc 0, com os 297 grafos passando no MUST.
- O pré-voo completo deu verde (10258).
- O `lint-artifacts` saiu com 0 HARD.

## Mutantes

Nenhum: o PR não traz guarda nova do core. O vendor carrega a bancada dele, e o pré-voo completo rodou.

## Limites declarados

- Achado 3: o campo `kit` do baseline fica 4.73.0 até o próximo `--update` do gate, sem efeito no veredito.
- Achado 4: é do produto kg-ssot e vai para a sessão dona. Não entra neste PR.
