---
branch: feat/sac-1692-declared-card
pr: pendente
date: 2026-12-27
reviewed_diff_sha256: f97480c67ecda4adcf3a231f689d81e3bd1fa5734e025065cf35e0fb8b4ae9ac
reviewed_code_sha256: c9917e63f3d8d88359213a8f34e24b5774f6b66e88007868e4b5664e3ec00c9d
reviewed_head: 9cbebcd1eafca4909753ca803ff7711902f39000
findings_total: 10
findings_real: 10
findings_blocking: 3
tokens: 0
duration_min: 12
findings_fixed: 9
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada, que reprovou a 1ª versão e aprovou as curas; o último commit, com as duas curas finais, foi lido só pela sessão core"
nota: "tokens: 0 = não medido. O rebase sobre a main só tocou o README da cena; o range-diff mostra o código igual."
---

# Passada adversarial: `feat/sac-1692-declared-card`

## O que muda

Cada sessão declara o card que faz agora, sozinha, quando muda o estado do card ou avança no ciclo. A cena do operador mostra
o card no posto da sessão viva que o declarou; sem declaração, o posto diz isso. «A depende de B» se grava por
`link.create` e se lê nos dois sentidos no `item.read`.

## Achados

1. **Bloqueante, curado:** declaração velha aparecia como trabalho em curso. Agora vence em 24 h, o card volta ao dono e o
   posto diz `expired`.
2. **Bloqueante, curado:** um registro com data impossível derrubava cards, PRs e merges de todos os postos. Agora só o
   posto dele fica sem medida.
3. **Bloqueante, curado:** um FIFO no lugar do registro prendia a transição do card. A leitura não espera mais, e a saída
   sai antes da declaração.
4. Registro torto de outra sessão parava a troca do id local pelo remoto. Curado.
5. A trava atrasava cerca de 3 s. O caminho automático espera no máximo 1 s, somando as escritas.
6. `recorded: false` saía com leitura incompleta. Agora sai `null`.
7. Dois mutantes sobreviviam. Ganharam caso.
8. A aresta `DEPENDS_ON` fica no nó depois que a relação sai do provider. Limite declarado.
9. Com o pipe fechado, a declaração se perdia. Curado.
10. Armazém local sem permissão saía como «não registrada». Curado.

## Mutantes

Um ou mais por cura, todos mortos, nas bancadas da cena, do card-node, da cota, do ciclo e do kg.

## Limites declarados

- O id nativo do ClickUp não se declara.
- Relação removida no provider não tira a aresta do nó: quem quer saber a dependência lê a relação.
- O card que um subagente move aparece no posto da sessão dona.
- Sessão que troca de id volta a «sem card declarado» até a próxima transição.
