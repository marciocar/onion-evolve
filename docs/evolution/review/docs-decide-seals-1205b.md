---
branch: docs/decide-seals-1205b
pr: 1850
date: 2026-12-06
reviewed_diff_sha256: d4002ac52ce0150378d79d6563fd4601ff133eeae682384ff3453b26bb1022bd
reviewed_code_sha256: b2fead46850d34c742c21041a9af13e45cc4de331bcae8a61de7d4939452eb1a
reviewed_head: 9ea87ac5a2511ee41be7fc5074d901fa41787cc6
findings_total: 3
findings_real: 3
findings_blocking: 0
tokens: 90788
duration_min: 12
findings_fixed: 1
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: subagente refutador isolado (só leitura, sem o contexto da conversa), 1 passada sobre 4c84130cb
nota: "O refutador aprovou sobre 4c84130cb. Depois disso entrou só a cura do limite 2 (uma frase do meta da batuta), conferida pelo radar com exit 0. tokens é o total que o harness reportou para o subagente."
---

# Passada adversarial: `docs/decide-seals-1205b`

## O que muda

Três selos do maestro de 05/12, feitos pelo `/meta:decide` e gravados pelo `kg-decide-seal.sh`:
- `D_FROZEN_REPOS_ZED_DEVIN_LEGACY_1205`: os três repos da família vão para o regime congelado (SAC-838);
- `D_BATON_PULSE_NUDGES_OWN_AGENTS_1205`: o pulso da batuta sobe ao nível 1 restrito, avisando só a própria sessão (SAC-816); o teto do grafo sobe de 16 para 17, com o motivo no `meta:`;
- o selo do `Q_SUBIR_SDK_DO_BRIDGE_0_3_337_E_PIN_DO_REVISOR_V1_0_295_1205`.

O `docs/backlog.md` foi regenerado.

## Achados

1. Menor: a escolha do SDK foi gravada com texto mais longo («Oferecer à onion-messaging depois da rule.retention») que o rótulo da opção («Oferecer depois da retenção»). O sentido é o mesmo. **Limite.**
2. Menor: o meta da batuta ainda dizia «16 de 16» depois do teto 17. **Curado.**
3. Menor: a aresta CONSTRAINS do selo do pulso aponta para uma pergunta mais larga (sessões ociosas). Lida como «restringe ao próprio escopo», não promete aviso entre sessões. **Limite.**

## Mutantes

Não se aplica: o diff não traz maquinaria. Os três grafos passam no radar `--integrity --schema` com exit 0, e o backlog está em dia.

## Limites declarados

- O achado 1, que fica como está para não reescrever o selo do maestro.
- O achado 3, aceito por o tipo da aresta ser CONSTRAINS.
