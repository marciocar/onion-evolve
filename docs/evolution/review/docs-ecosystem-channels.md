---
branch: docs/ecosystem-channels
pr: pendente
date: 2026-12-02
reviewed_diff_sha256: pendente
reviewed_head: e7d8451cdece2f471fd04bbf9afc1ff5b3987ae2
findings_total: 8
findings_real: 8
findings_blocking: 2
tokens: 118028
duration_min: 3
findings_fixed: 8
verdict: REJECTED_AND_FIXED
elenxo: false
reviewer: "subagente Explore isolado (sonnet), só leitura e git -C, sem o contexto da conversa, com mandato de refutar"
nota: "PR só de documentação (KB + 1 nó de grafo). A 1ª passada leu a árvore antes do commit e reprovou; as curas entraram no commit revisado, e a 2ª passada do mesmo refutador conferiu esse commit e aprovou."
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

A 2ª passada, sobre o commit revisado, deu os 8 como curados e as 4 frases novas como sustentadas. Radar `--integrity --schema` rc 0 com 73 nós.

## Mutantes

Não se aplica: o PR não muda código nem guarda.

## Limites declarados

- O comportamento do brain da empresa (o que responde e o que não faz) não está no código destes repos. Ficou fora da KB pública; vai, marcado como relato dele, no manual local do dev.
- O passo 5 da subida (a fila na cópia fixa do gate) é relatado pela messaging. A KB o declara assim.
- O modelo do refutador (sonnet) é metadado da sessão, sem fonte no repo.
