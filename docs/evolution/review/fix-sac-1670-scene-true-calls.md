---
branch: fix/sac-1670-scene-true-calls
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: 139be6ac1c512cd1634f017474e4f9cce9602b5516d072afc9d6ab2a46a2df32
reviewed_code_sha256: c5c00d1ad9a3647c38f099ac8daaa6e54db142d8531dfd7c4607a5197b1814ff
reviewed_head: bda4dc6618b3baebf8881ccbee4aab0eeba48b5a
findings_total: 13
findings_real: 13
findings_blocking: 3
tokens: 396134
duration_min: 12
findings_fixed: 11
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "dois leitores isolados: o código inteiro e o delta das curas"
nota: "As curas da segunda leitura, as âncoras de dois mutantes e a documentação foram lidas pelo core, sem leitor isolado."
---

# Passada adversarial: `fix/sac-1670-scene-true-calls`

## O que muda

- **Pedido ao maestro:** com o `maestro-merge-repos.txt` ao lado do censo, só o PR de repo listado vira pedido. Os outros seguem no trabalho do posto. No uso real, os 6 pedidos na tela eram falsos.
- **Posto novo:** a sessão viva de um repo que a cena nomeia aparece sem esperar o retrato de 10 min. Medido: 8,1 s, contra «não em 30 s» antes.
- **Parada por ordem:** vale na hora, lida do `parked.tsv`, para a sessão que não trabalha.
- Na dúvida, o pedido aparece e a fonte sai `degraded`.
- **Manual, mapa e grafo da cena** (KG-vps-761) mostram o trabalho dos postos, a origem de cada dado e a regra dos pedidos.

## Achados

Bloqueantes, todos curados:

1. Nome terminado em `.git` na lista escondia o pedido, com a fonte dada como boa.
2. Repo parado por ordem reabria como «Ociosa, sem trabalho» até o retrato seguinte.
3. A sessão sem estado que já estava no retrato ignorava a parada.

A regra de parada foi comparada com a do pulso em 1.287 combinações. As divergências são prazos que não existem, em que o pulso quebra; ficaram anotadas no SAC-1633.

## Mutantes

54 mutantes novos ou reescritos pelo autor, todos mortos. Os leitores plantaram 15; os que sobreviveram e importavam ganharam caso.

## Limites declarados

- Sessão ocupada de repo parado aparece trabalhando até o retrato seguinte.
- O motivo da fonte diz «PR(s) verde(s)», e o censo conta também rascunho.
- Sem o `foreign-repos.txt`, nome digitado errado na lista não é detectado.
- Sessão de fundo que falhou sai «Ausente», não como falha.
- Na visão pública, o bloco dos pedidos muda junto; o estado das sessões, não.
