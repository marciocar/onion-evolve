---
branch: fix/sac-1713-count-first
pr: pendente
date: 2026-12-28
reviewed_diff_sha256: pendente
reviewed_head: 3d1b7290931cce39829875c2e4552b5c2cef0914
findings_total: 7
findings_real: 7
findings_blocking: 1
tokens: 536919
duration_min: 28
findings_fixed: 3
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada, com mandato de refutar, em duas rodadas"
nota: "tokens somam entrada nova, escrita de cache e saída das duas rodadas"
---

# Passada adversarial: `fix/sac-1713-count-first`

## O que muda

O `bridge-a2a-inbox.sh` conta as pastas da caixa antes de o check começar, numa chamada privilegiada só. Leitura que falha sai «NÃO MEDI», rc 2, e nunca vira zero.

## Achados

1. **(blocking)** Se o sudo falhasse no teste da pasta, a contagem virava 0 e casava com o 0 da conta cega: OK falso. Curado: a chamada responde por texto, e resposta vazia vale falha.
2. O texto afirmava uma corrida que a produção não tem. Curado.
3. O check aceitava contagem vazia como 0. Curado: sem ela, ele recusa rodar.
4. Quatro sem bloqueio, em Limites.

## Mutantes

São novos os dos casos (a63) a (a70). A 2ª rodada rodou esses casos e o (a43): 9 passaram na cópia limpa e 9 mutantes morreram.

## Limites declarados

- Link quebrado em `inbound/`: reprova, mas a mensagem sugere a causa errada. Já existia.
- O mutante do (a63) sai rc 2, e não o OK falso que o nome do caso descreve.
- Quando o root não vê uma pasta que a conta vê, a mensagem diz «o root vê ausente».
- «Não existe» e erro de leitura do disco saem iguais, como ausente: reprova, nunca dá OK.
- O laço do pré-voo do install ainda engole erro do `find`: card próprio.
