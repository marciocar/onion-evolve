---
branch: docs/cross-repo-nodes-fresh-1222
pr: pendente
date: 2026-12-22
reviewed_diff_sha256: 6c25a5cf3f8e24d0a5d427529249503b7e8d1188519d42ac937fb8ceee474280
reviewed_code_sha256: 0e1e546b596c387cdcd5d3bca086d41bf626844112af58de3565aa8d67566b3e
reviewed_head: 80b586251
findings_total: 3
findings_real: 3
findings_blocking: 0
tokens: 103186
duration_min: 2
findings_fixed: 1
verdict: APPROVED
elenxo: true
reviewer: "opus: passada isolada só de leitura (67d43e44e); a cura do achado 3 (80b586251, só um comentário de YAML) foi conferida pelo executor"
nota: "tokens e duração são do uso do agente refutador medido pelo harness (103186 tokens, 134 s)"
---

# Passada adversarial: `docs/cross-repo-nodes-fresh-1222`

## O que muda

Atualiza o frescor de dois nós abertos e parqueados do core, Q_MA_CROSS_REPO e
Q_COORD_KGSSOT_ARESTA_ENTRE_REPOS_URL_FIXADA. O verified_at passa a 2026-12-13, o x_review_after a 2027-01-12, e o
verified_against aponta para E_CROSS_REPO_TRIGGER_CHECK_1213 no onion-kg-ssot @ c4b9845d. A data do próximo
review_after no x_wait e na narrativa acompanha, e o verified_against anterior fica guardado na narrativa. Status,
rótulos e arestas não mudam.

## Achados

1. **Não bloqueante (limite):** a main do onion-kg-ssot já reescreveu o nó de evidência depois do c4b9845d: 22
   candidatos viraram 20, e os sinais de inbox passaram de 11 para 9. A conclusão (o gatilho não disparou) é a mesma,
   e o verified_against do core não cita essas contagens. O pin no c4b9845d é proposital.
2. **Não bloqueante (limite):** o verified_at 2026-12-13 é a data da evidência, não a da leitura do core (2026-12-22).
   A gramática do `/meta:kg` pede a data de quem verificou, e os vizinhos estão divididos. A data mais antiga é a
   escolha conservadora, porque o core leu a medida do kg-ssot e não re-mediu o gatilho. O texto declara «medido pelo
   core em 2026-12-22».
3. **Não bloqueante, curado em 80b586251:** o comentário da l.60 de `coordenacao-sessoes-2026-10.kg.yaml` ainda datava
   o carimbo do parque em 2026-11-21. Agora diz 2026-12-13. O radar e o contrato deram rc 0 depois da cura.

## Mutantes

Não se aplica: o diff é dado de grafo, sem código de guarda.

## Limites declarados

- Achados 1 e 2 acima.
- O pre-commit rodou pelo checkpoint declarado (ONION_PRECOMMIT_CHECKPOINT=1). A bancada local estava vermelha em
  plugin_bundle (a, b2) e selector_per_file (a) já na origin/main @ 7743ab124, fora deste diff. O gate final é o CI.
