---
branch: docs/poc-central-orchestration
pr: pendente
date: 2026-12-08
reviewed_diff_sha256: pendente
reviewed_head: abbfe368e
findings_total: 7
findings_real: 1
findings_blocking: 1
tokens: 40000
duration_min: 8
findings_fixed: 1
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose sonnet (refutador isolado, só leitura, mktemp, sem troca de HEAD, sem o contexto da conversa), 1 passada no head abbfe368e
nota: "docs da orquestração da POC onion-central: o selo do enquadramento second-brain, uma KB e um mapa HTML; o único achado real (nome comercial de cliente fora do registro, inédito na main, numa superfície que viaja) foi curado no commit seguinte"
---

# Passada adversarial: `docs/poc-central-orchestration`

## O que muda

- `docs/evolution/research/second-brain-company-brain-2026-11/second-brain-company-brain-2026-11.kg.yaml`: o nó D_SECOND_BRAIN_CENTRAL_FRAME_1208, selado pelo kg-decide-seal.sh, com radar, contrato e nomes verdes, e o teto 72 → 73 justificado no meta.
- `docs/knowledge-base/concepts/second-brain-central.md`: KB curta do arranjo produto → uso.
- `docs/onion/poc-central-map.html`: mapa local, sem dado pessoal.

## Achados

1. (blocking, curado) A KB citava um nome comercial de cliente que não está no members.yaml e não aparece em nenhum lugar da origin/main (REGRA 36, a superfície vendorizada sem nome comercial de cliente). Cura: trocado por «os de outras empresas», com o grep vazio depois.
2. (non-blocking) Os nomes granaai e Grana.ai já são públicos: granaai está no members.yaml, e grana.ai aparece em 67 arquivos da main.
3. (non-blocking) A KB afirma que o hub-app separa o pessoal da organização, e isso confere em onion-brain-hub-app/src/context.ts (l.2, 20 e 41). O prefixo literal na chave é outro, mas a separação existe.
4. (non-blocking) A vertical de 25/11 confere: D_SECOND_BRAIN_VERTICAL_2026_11 tem verified_at 2026-11-25.
5. (non-blocking) radar=0 (73 nós, 92 arestas) e contract=0 no grafo.
6. (non-blocking) Os links da KB resolvem.
7. (non-blocking) O lint-artifacts.sh não concluiu na passada (timeout de 120 s sob carga); quem julga é o gate do pre-pr e o CI.

## Os `confirmed` do grafo editado (REGRA 87)

Conferência do escritor, fora da passada do refutador. Os três `confirmed` de maior impacto do grafo:

- E_OBJECAO_37_OPTION_A_PREMISE_CONTRADICTS_CODE: o app pessoal manda mídia crua à nuvem por exceção ao ADR-003. O selo D_SECOND_BRAIN_CENTRAL_FRAME_1208 não contraria isso, porque decide o enquadramento (produto, versão pessoal, uso), não a privacidade. Mas a objeção vale para a POC: a onion-central no WhatsApp recebe áudio e foto, e a promessa de privacidade do second-brain não se cumpre se a mídia for crua ao modelo. Isso fica como condição da POC, e não como decisão deste PR.
- E_OBJECAO_36_SNYK_TOXICSKILLS_UNREAD: trata do marketplace de skills entre pessoas e empresas. O selo não propõe marketplace, então não há contradição.
- E_OBJECAO_23_GPT_STORE_COUNTEREXAMPLE_CUT: trata de monetização de criador. O selo não trata de monetização, então não há contradição.

## Limites declarados

- A cura do achado 1 não teve segunda passada do refutador: é a troca que ele prescreveu, e o grep do nome sai vazio.
