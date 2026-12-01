---
branch: docs/i3-orchestrated-writers
pr: pendente
date: 2026-11-29
reviewed_diff_sha256: 0c1cf2ec6d46ecaacdf624b9740542a90a8194412ae8828bfbd0247e865267fb
reviewed_code_sha256: fe26a133389fb1ff530063dc04d52368bce827f545863ab4799665826b35cd26
findings_total: 9
findings_real: 9
findings_blocking: 2
findings_fixed: 7
tokens: 224708
duration_min: 3
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (agente general-purpose novo, opus, só leitura, sem o contexto da conversa), sobre o diff inteiro contra origin/main, com as guardas citadas conferidas contra o código"
nota: "2 bloqueantes curados: links relativos das doutrinas com um nível a menos e o IN_I3 do grafo ainda afirmando a regra velha (recarimbado com label e narrative). Menores curados: narrativa do nó D alinhada à KB sobre o MOAT, teto do MOAT no §7 da KB, glossário e comandos irmãos. Ficam para o PR das guardas: as mensagens dos hooks moat-gate, adopter-guard e house-code-gloss. ADRs datados não mudam."
---

# Passada adversarial: `docs/i3-orchestrated-writers`

## O que muda

A superação do I3 (o invariante de um escritor por repo) para «um dono por repo, com escritores
orquestrados», decisão do maestro de 2026-11-29 (card SAC-575):

- o selo `D_I3_ONE_OWNER_ORCHESTRATED_WRITERS_1129` no grafo de colaboração, ligado ao `IN_I3` e com ele
  recarimbado;
- a KB `one-owner-orchestrated-writers.md`, ligada do índice, com as cinco condições, a exceção
  confirmada pelo maestro, a regra do grafo no nível 1 e a medição das guardas;
- as doutrinas, KBs, comandos e o glossário que afirmavam a regra velha.

As guardas não mudam aqui: elas ficam para o PR seguinte, com a concessão do dono.

## Achados e curas

| # | Achado | Gravidade | Cura |
|---|---|---|---|
| 1 | Links `../../../docs/...` a partir de `.claude/commands/common/prompts/` caíam em `.claude/docs/` | bloqueante | `../../../../` |
| 2 | `IN_I3` ainda dizia «um escritor por recurso; sem commit cross-repo» | bloqueante | label e narrative novos, apontando a decisão |
| 3 | A narrativa do nó D dizia que o MOAT barra hoje; a KB dizia que não muda | menor | narrativa alinhada: o MOAT só barra o push na main, com força ou que apaga |
| 4 | Teto não declarado: o MOAT do core não cobra as condições 2 a 5 | menor | declarado no §7 |
| 5 | Comandos e glossário irmãos ainda diziam «um escritor por repo» | menor | glossário, co-deliver, co-relay, co-announce, co-evolve, publish, kg-inbox, a skill de publicação e o README do transporte |
| 6 | Mensagens dos hooks com a regra velha | menor | adiado ao PR das guardas, que toca esses hooks |
| 7 | ADRs e KBs datados citam a regra velha | menor | aceito: são datados |
| 8 | Nenhum nome de cliente nem hex privado | — | conferido |
| 9 | `IN_I3` com o carimbo velho depois do label novo (2ª passada) | menor | `verified_at` 2026-11-29, `verified_against` e `locator` novos |

## Re-revisão

O mesmo refutador, sobre as curas: **APPROVED**, 0 bloqueantes; o menor 9 foi curado depois.

## Pre-pr (/engineer:pre-pr, quatro revisores em paralelo)

- **metaspec:** sem bloqueante. Menores: os carteiros co-relay e co-deliver (a regra deles, entrega sem commit, segue valendo) e a contagem de KBs (o inventário foi regenerado).
- **code review:** sem bloqueante. Menores curados: o parágrafo do business-logic deixou de ser absoluto, e as mensagens do `aside-router.sh` e do `mcp-onion-exec/server.py` foram atualizadas. O `status: done` com `x_destination: mechanism` é a convenção do selador: a guarda é cobrada pelo `x_guard`.
- **doc sync:** documentação viva atualizada em evolution/README, co-evolution-reference, outbox/README, kg-inbox/README e adoption-lifecycle. Ficam como estão os comentários de script (session-beacon, dedicated-branch, starter-kg-inbox, materialize-door, update-persona-hub) e os grafos datados.
- **test plan:** o selftest do house-code-gloss passa. O caso que lê a linha real do `house-codes.tsv` fica opcional (o selftest viaja sem o corpus).

## Recarimbo do selo por migração da fórmula (2026-12-01, core)

O #1812 trocou a fórmula do `onion_codehash` (`.claude/validation/onion-regen-lib.sh`): o hash passou de `patch-id` para as linhas ± sem o contexto. Com isso o selo gravado em 29/11 deixou de bater, sem que o código tivesse mudado. A prova é mecânica:

- **Fórmula antiga** (`git show ab9c8ec3e^:.claude/validation/onion-regen-lib.sh`) sobre o head revisado `b8512c221`: `26e436ee3b0181fe49c7ecfb6c1420369a02c504ae944ea7897f9622f21d9165`. É idêntico ao `reviewed_code_sha256` gravado, então o código é o revisado.
- **Fórmula nova** sobre o mesmo head `b8512c221`: `fe26a133389fb1ff530063dc04d52368bce827f545863ab4799665826b35cd26`.
- **Fórmula nova** sobre o head rebaseado na main `da68a1591`: `fe26a133…`, igual. O rebase também não mudou o código.

O selo passa a ser o da fórmula nova. Não houve re-revisão porque não houve código novo.
