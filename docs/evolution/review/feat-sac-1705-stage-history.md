---
branch: feat/sac-1705-stage-history
pr: pendente
date: 2026-12-28
reviewed_diff_sha256: 5a5f931558518f25402759d7188684e49789f8584de5a8ef551129b28c6c98de
reviewed_code_sha256: c345e8854badc47d042bdbf08dff4e2dfd307a12598aea32642e4203c7638fde
reviewed_head: f43e0e5e0c8f93458cc04803b40e2f26d9ffe6a7
findings_total: 12
findings_real: 12
findings_blocking: 1
tokens: 243331
duration_min: 12
findings_fixed: 9
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada, com mandato de refutar, em três rodadas"
nota: "tokens somam entrada nova, escrita de cache e saída das três rodadas. A 3ª rodada APROVOU o código; uma conferência curta leu depois a frase da KB, que era o 12º achado, e aprovou o head."
---

# Passada adversarial: `feat/sac-1705-stage-history`

## O que muda

A cena do operador passa a contar por onde cada card passou nos últimos 14 dias, por casa, e a faixa de cards em andamento por dono.

## Achados

1. **(blocking)** Uma casa com ciclo gravado sumia da resposta, e ela dizia conhecer todas. Curado: a casa sai sem medida, com o motivo, e a resposta diz que falta casa.
2. Defeito mais velho que a janela escondia o total da casa. Curado.
3. O caso da faixa por dono quebrava em vez de reprovar. Curado.
4. Cinco da 2ª rodada (pasta de outro usuário, motivo errado com registro que não se leu, casa repetida com pasta ilegível, dúvida antiga com cópia ilegível, dois mutantes vivos). Curados.
5. Quatro da 3ª rodada, sem bloqueio: a frase da KB, curada, e três formas anormais de caminho, em Limites.

## Mutantes

São 35 nos casos do histórico, todos mortos por reprovação, com a cópia limpa passando antes.

## Limites declarados

- Com `HOME` vazio ou `/`, a casa fora do registro pode não ser achada; com ele vazio, o próprio registro também não resolve a pasta. Com `HOME` dentro de outra pasta de usuário (`/home/x/sub`), o caminho que já começa por ele é traduzido de novo (visto por leitura).
- Caminho com barra dupla, ou só `/home/x/` com barra final, não é normalizado como no `ownership.sh`. Nenhum caminho atual tem essa forma.
- O motor guarda só o último aceite de cada etapa: a volta de etapa não aparece.
