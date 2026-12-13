---
branch: chore/kgssot-vendor-473
pr: pendente
date: 2026-12-13
reviewed_diff_sha256: 390a705599f3eafc9a452cd2e7de579c3a75831818a8f9f62044325bdc7ee5f1
reviewed_code_sha256: 4f431b4dda2456b4414e4440464694bed1275ac3bb5fd5650c0e08b6dff2fdbe
reviewed_head: 3dd5f8fa1
findings_total: 2
findings_real: 2
findings_blocking: 0
tokens: 45000
duration_min: 12
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: code-reviewer (passada isolada, só leitura numa cópia git archive do head)
nota: "tokens aproximados, declarados pelo refutador"
---

# Passada adversarial: `chore/kgssot-vendor-473`

## O que muda

- vendor kg-ssot 4.70.0 → 4.73.0 pelo instalador oficial (`kg_vendor.py`), contrato 4.33 → 4.36
- baseline do gate (`.kg-ssot/gate/`) reescrito: identidade do contrato, hashes de 8 grafos já na main e 2 grafos novos com `must: []`

## Achados

1. (ok) Vendor idêntico byte a byte à tag `kg-ssot-v4.73.0` (`3c74ae4e87`): 1342 arquivos, 0 divergentes;
   `kg_vendor.py check` rc 0; `gh attestation verify` rc 0; manifest bate com o selo.
2. (ok) O baseline não esconde regressão: `ops/kg-gate-ci.sh` rc 0, 296 grafos passam MUST, dívida SHOULD
   idêntica à base; `kg_gate.py --update` a partir do gate da main reproduz o baseline sem `--accept-regression`.
3. (ok) Nenhum consumidor do core quebra: o CHANGELOG 4.71–4.73 só traz SHOULD; nenhuma flag, rc ou JSON
   novo nas ferramentas que o core chama; os campos removidos/novos não aparecem em `.claude/`, `ops/`, `docs/`.
4. (non-blocking) A mensagem do commit diz «9 grafos e 1 novo»; medido: 8 modificados e 2 novos (total 10 bate).
5. (non-blocking) O refutador não rodou o lint-selftest; o commit foi `--no-verify` declarado, e a completa roda no pr-finalize.

## Mutantes

Nenhum: o PR não traz guarda nova do core; o vendor carrega a bancada dele, e o gate foi reproduzido do zero.

## Limites declarados

- Achado 4: a contagem errada fica na mensagem do commit (não reescrevo o histórico por isso); o certo está aqui.
- Achado 5: coberto pela completa do pr-finalize (subida de vendor roda todas as famílias).
