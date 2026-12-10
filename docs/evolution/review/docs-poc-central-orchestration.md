---
branch: docs/poc-central-orchestration
pr: pendente
date: 2026-12-08
reviewed_diff_sha256: 4e90f8998fbe68d41ca3e35dd527cd654178af6f122cadfe15f1cc9c89255151
reviewed_code_sha256: 47ac4427211852939978d1e86310a111fd8a219895916d0320e533728c9820a7
reviewed_head: e9d12c7e0
findings_total: 12
findings_real: 5
findings_blocking: 1
tokens: 206677
duration_min: 10
findings_fixed: 1
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: general-purpose sonnet (refutador isolado, só leitura, mktemp, sem troca de HEAD, sem o contexto da conversa), 3 passadas, a 1ª no head abbfe368e (pré-rebase), a 2ª no head a04371ba5 e a 3ª no head e9d12c7e0
nota: "docs da orquestração da POC da central de WhatsApp: o selo do enquadramento second-brain, uma KB e um mapa HTML; o único achado real (nome comercial de cliente fora do registro, inédito na main, numa superfície que viaja) foi curado no commit seguinte; depois do rebase sobre a origin/main o código mudou além de projeções (a KB generalizou os ids de adotante pela REGRA 36 e trocou o link do mapa pela REGRA 45, e o índice ganhou a entrada nova), por isso a 2ª passada isolada no head a04371ba5, sem achado blocking; o gate do pre-pr acusou depois a REGRA 119 e a REGRA 106, o nome do repo da central e um id de adotante viraram «a central» e «a peça de mensageria», e a 3ª passada leu essa troca no head e9d12c7e0, sem achado real"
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

## 2ª passada (head a04371ba5, depois do rebase e das curas do lint)

1. (non-blocking) A KB não tem nome de cliente, adotante ou pessoa privada: o grep de `brain-granaai`, `grana` e `marcio` sai vazio. O link do mapa ficou em texto, com a ressalva de que é só do core.
2. (non-blocking) O mapa HTML cita `second-brain-marcio` e `brain-granaai`, sem telefone, e-mail ou número. Ele não viaja: o `ops/materialize-door.sh` apaga `docs/onion/` na projeção das portas (l.352), conferido pelo escritor.
3. (sem defeito) As contagens batem com o disco: 122 de conteúdo, 65 em concepts/ e 128 no inventário; o `kb-index-check.sh` sai 0.
4. (non-blocking) A KB escreve `p:<sub>` e `o:<orgId>` como no comentário do `context.ts` (l.2) e no grafo da ponte; na chave, o pessoal é o `sub` puro. A separação que a KB afirma existe.
5. (sem defeito) Os links da KB e do índice resolvem.
6. (non-blocking) O resíduo estava defasado (head pré-rebase e só 3 arquivos descritos); este bloco o atualiza. O diff tem 8 arquivos: os 3 de cima, o próprio resíduo, o índice das KBs, o inventário, o getting-started e o agents-reference.

O radar do grafo, rodado na 2ª passada, sai sem contradição estrutural (73 nós, 92 arestas).

## 3ª passada (head e9d12c7e0, a troca de nomes da REGRA 119 e da REGRA 106)

1. (non-blocking, fora da KB) O mapa HTML ainda cita dois ids registrados no members.yaml, que já são públicos no core. O mapa não viaja, porque a projeção das portas apaga `docs/onion/`.

A troca não quebrou frase nem adulterou a citação do maestro: só o nome virou «[a central]», em colchete editorial. O grep do nome antigo nos 8 arquivos sai vazio, nenhum id do members.yaml aparece na KB nem na linha nova do índice, e o radar do grafo sai rc 0 (73 nós, 92 arestas).

## Os `confirmed` do grafo editado (REGRA 87)

Conferência do escritor, fora da passada do refutador. Os três `confirmed` de maior impacto do grafo:

- E_OBJECAO_37_OPTION_A_PREMISE_CONTRADICTS_CODE: o app pessoal manda mídia crua à nuvem por exceção ao ADR-003. O selo D_SECOND_BRAIN_CENTRAL_FRAME_1208 não contraria isso, porque decide o enquadramento (produto, versão pessoal, uso), não a privacidade. Mas a objeção vale para a POC: a central no WhatsApp recebe áudio e foto, e a promessa de privacidade do second-brain não se cumpre se a mídia for crua ao modelo. Isso fica como condição da POC, e não como decisão deste PR.
- E_OBJECAO_36_SNYK_TOXICSKILLS_UNREAD: trata do marketplace de skills entre pessoas e empresas. O selo não propõe marketplace, então não há contradição.
- E_OBJECAO_23_GPT_STORE_COUNTEREXAMPLE_CUT: trata de monetização de criador. O selo não trata de monetização, então não há contradição.

## Limites declarados

- A 2ª passada leu a cura do achado 1 e as curas do lint; o achado 4 dela fica como redação, sem mudança.
