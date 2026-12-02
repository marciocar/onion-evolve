---
branch: docs/ecosystem-channels
pr: pendente
date: 2026-12-02
reviewed_diff_sha256: pendente
reviewed_head: 679785f0a11e7b5a4868bb6718fd3b017344a434
findings_total: 10
findings_real: 10
findings_blocking: 2
tokens: 133443
duration_min: 5
findings_fixed: 9
verdict: REJECTED_AND_FIXED
elenxo: false
reviewer: "subagente Explore isolado (sonnet), só leitura e git -C, sem o contexto da conversa, com mandato de refutar"
nota: "PR só de documentação (KB + 1 nó de grafo). A 1ª passada leu a árvore antes do commit e reprovou; as curas entraram no commit revisado, e a 2ª passada do mesmo refutador conferiu esse commit e aprovou. O lint acusou depois 8 HARD de viagem (nomes de repo, ops/, contagem do índice); a cura entrou em 6c483eb0c, e a 3ª passada conferiu esse diff e aprovou. O último HARD (o marcador no source:) e os parênteses duplos entraram em 9dfd81cfb, que a 4ª passada aprovou. Depois da revisão da brain do hub, entraram em 679785f0a dois parágrafos genéricos e conferidos (as duas listas do Slack e o corpo CloudEvent), que a 5ª passada aprovou."
---

# Passada adversarial: `docs/ecosystem-channels`

## O que muda

- Entra a KB `docs/knowledge-base/concepts/ecosystem-channels.md`: o mapa das quatro famílias de canal e o canal dev↔brain passo a passo (card SAC-689).
- Entra o nó `E_ECOSYSTEM_CHANNELS_MAP_1202` no grafo `a2a-backbone-product-2026-11`, com 4 arestas TRACES_TO para as decisões `D_DEV_BRAIN_*`. O teto sobe de 72 para 73 nós (REGRA 58).
- O índice das KBs e o `inventory.md` (127 → 128 KBs) acompanham.

## Achados

O refutador conferiu cada afirmação da KB contra o código do onion-vps-ops (92e9d31), do onion-bridge e do onion-messaging (origin/main) e do core.

Bloqueavam (2):

1. A KB dizia que o repassador e a ponte usam o mesmo leitor da lista de revogação. O `relay.sh` não lê a lista. Curado: a ponte confere a cada entrega e leitura; a fila confere pelo gate no `relay-submit`; o repassador não lê.
2. A KB dizia que a lista é escrita só pelo core. O ato da VPS roda o `init` no `up` e o `refresh` no timer. Curado: o escritor é programa do core, e quem o roda hoje é o ato da VPS.

Baixos (6), todos curados: SAC-611 é o ato de subida (não «o MVP»); a linha do post pode ser «rotina de»; a rota recusa `change`/`security` em vez de virar rascunho; o audit grava uma linha por tentativa; o papel do brain é testemunho dele; o `method` do nó prometia uma revisão ainda não feita.

A 2ª passada, sobre o commit e7d8451cd, deu os 8 como curados e as 4 frases novas como sustentadas. Radar `--integrity --schema` rc 0 com 73 nós.

A cura do lint (6c483eb0c) trocou os nomes de dois repos por «o repo da operação da VPS» e «o repo da mensageria», pôs o marcador `(core-only)` nas citações de `ops/` e acertou o índice (65 conceitos, 122 documentos). A 3ª passada conferiu o diff: nenhuma frase mudou de sentido, e o disco tem 65 em `concepts/`. Ela deixou 2 achados baixos: os parênteses duplos na linha do drop-in, curados em 9dfd81cfb (4ª passada aprovou), e o nome dos repos neste resíduo, que fica como limite (abaixo).

**Os `confirmed` de maior impacto do grafo editado (REGRA 87)**, conferidos: `E_OBJECAO_16_BAND_CLOSED_SAAS_NO_EVIDENCE`, `E_OBJECAO_15_BAND_AGENT_NEUTRAL_SERVES_CLAUDE_CODEX` e `E_OBJECAO_09_ARCHESTRA_FUNDED_DEPLOYED_CONTRADICTS_MOAT` falam do mercado (BAND e Archestra) e do fosso do backbone. O nó novo mapeia o canal que já existe e não afirma fosso, exclusividade nem produto: nenhum deles o responde nem o refuta.

**A 5ª passada (679785f0a)** conferiu os dois parágrafos que vieram da revisão da brain do hub, só no que é genérico e está no código: as listas do portão e de envio são separadas (`gate.ts`, `sendChannels` no README da persona); a `read-dm` só lê a DM que a rota abriu (`read.ts`); e a ponte só aceita corpo CloudEvent 1.0 com id (`a2a-member-inbox.ts`). Os números do adotante ficaram fora da KB.

## Mutantes

Não se aplica: o PR não muda código nem guarda.

## Limites declarados

- O comportamento do brain da empresa (o que responde e o que não faz) não está no código destes repos. Ficou fora da KB pública; vai, marcado como relato dele, no manual local do dev.
- O passo 5 da subida (a fila na cópia fixa do gate) é relatado pela messaging. A KB o declara assim.
- O modelo do refutador (sonnet) é metadado da sessão, sem fonte no repo.
- Achado baixo da 3ª passada, não curado: este resíduo e o nó do grafo citam os repos pelo nome. Os dois ficam em `docs/evolution/`, que não viaja para porta nem adotante.
