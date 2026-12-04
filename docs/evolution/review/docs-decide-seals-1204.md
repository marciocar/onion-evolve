---
branch: docs/decide-seals-1204
pr: pendente
date: 2026-12-04
reviewed_diff_sha256: 55d62d1293f8c7a8ca6c74001b21e00c101fa6c6ae49ec4c31377406e03d2725
reviewed_code_sha256: 649f532d733ab56d56fca2cd670dbb52cbcd6b4d827136ac798613d3554b9f8e
reviewed_head: 74f805752ffcfcf2cf0bc1780b1aaaf90bc87c6d
findings_total: 2
findings_real: 2
findings_blocking: 0
tokens: 95122
duration_min: 6
findings_fixed: 0
verdict: APPROVED
elenxo: true
reviewer: subagente refutador isolado (só leitura): o nó selado contra a resposta do maestro, o grafo antes e depois, radar e contrato
elenxo_isolado: true
nota: "PR só de selo. Refutador isolado: 4 critérios passam (escolhida e rejeitadas fiéis, nada mais mudou no grafo, radar e contrato rc 0, objeções do Elenxo preservadas)."
---

# Passada adversarial: `docs/decide-seals-1204`


## O que muda

Selo de D_CONTEXT_MANAGEMENT_CC_SESSIONS_1204 em docs/evolution/research/context-management-2026-12/: o maestro escolheu, em 04/12, a opção A (medir primeiro o limiar real de compactação e o gasto de contexto por etapa, sem mudar nada nativo); rejeitadas: A com B×C já em piloto, B direto como padrão, pesquisar antes.

## Achados

1. (limite) o label do nó segue «DECISÃO ABERTA: …» com status done: o kg-decide-seal.sh não reescreve o label; vira card do selador.
2. (limite) x_destination: design foi escolha da sessão (o selador exige o campo); a restrição (1) poderia pedir mechanism, e hoje nada cobra que a medição aconteça: fica com a fatia da opção A.

## Mutantes

## Limites declarados

- Os dois achados acima, não bloqueantes.
