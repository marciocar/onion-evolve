---
branch: chore/vendor-push-consent
pr: pendente
date: 2026-12-14
reviewed_diff_sha256: bcd18d453ea45e9220984b3297de32e0b57d3161b862b0f702e0b642ca1ada12
reviewed_code_sha256: 6a774baa9727e9b6d5112b59afb7a1b59c43dd11762837b17cbc7169f9d65601
reviewed_head: 65617607e
findings_total: 7
findings_real: 2
findings_blocking: 2
tokens: 72000
duration_min: 13
findings_fixed: 2
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: refuter-1218
nota: "Passadas isoladas (cópias mktemp, só leitura): sobre 6abc62c47 REPROVADO (texto do método do nó E, curado em 80e0adbfa; re-passada APPROVED); o contrato do commit no pr-finalize barrou rótulo acima de 280 e método fora da forma canônica, curado em ba4dacf33; passada do delta REPROVOU (a ressalva «depois do merge» caiu do rótulo D), curado em 65617607e; re-passada APPROVED. Limite: o contract-check por arquivo passava já em 80e0adbfa, a cura do método foi medida pelo passo de contrato do pr-finalize (debt.form.pattern.node.provenance.method 2 → 0)."
---

# Passada adversarial: `chore/vendor-push-consent`

## O que muda

O registro `docs/evolution/federation/members.yaml` ganha `vendor_push: true` em ticket-ai, onion-slm,
onion-messaging e onion-central, por decisão do maestro de 14/12 (SAC-1218). Com isso, o `--update` do core
passa a empurrar a `onion/vendor` desses quatro só em fast-forward, pelas portas de `_vendor_push_consent`.
A decisão e a medição viram os nós `D_VENDOR_PUSH_CONSENT_FOUR_MEMBERS_1214` e
`E_VENDOR_PUSH_CONSENT_GATE_MEASURED_1214` em `docs/onion/graph/federation-health-2026-07.kg.yaml`.

## Achados

1. (blocking, curado) O nó de evidência descrevia o método como «a função real com o SOURCE_ROOT na branch»,
   mas a `_core_registry` faz fetch e lê o `members.yaml` da origin/main, onde os 4 ainda recusam (rc 1). O rc 0
   só sai com essa leitura trocada pela da branch. Curado em 80e0adbfa: `verified_against` e `method` dizem isso.
2. (confirmação) Só os 4 ganharam a linha, com a indentação que o parser lê; 8 membros saem com `true`;
   `members-validate.sh` rc 0 (47 membros).
3. (confirmação) A guarda aceita os 4 com o registro da branch e recusa os outros com `ONION_MEMBER_ID`; cada
   clone tem um remote só, em https, sem pushurl nem `insteadOf`; nenhum divide remote com outro membro.
4. (confirmação) Grafo: contrato e radar rc 0.
5. (confirmação) Nenhum doc lista quem consente; nada ficou defasado.

## Mutantes

Nenhum: o PR não muda código nem guarda, só dado de registro e grafo. A guarda que lê o consentimento tem a
bancada dela (`run_vendor_push_trailer_selftests`), intocada.

## Limites declarados

- Os ataques de pushurl de outro dono, dois pushurls, upstream da vendor noutro remote, URL local e
  `pushInsteadOf` não foram medidos (o hook barrou o `git remote add` até no rascunho); pelo código
  (vendor-branch.sh, ~335-343 e 364-368) todos recusam. É leitura, não medição.
- O push de fato e o fetch real da guarda só se medem no primeiro `--update` depois do merge.
