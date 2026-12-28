---
branch: feat/one-touch-act
pr: pendente
date: 2026-12-28
reviewed_diff_sha256: 610e18fc263e5b9641ddbf46a2762e75ce5266e06cec3372f753af863667d868
reviewed_code_sha256: bec43aed500cbc10df3911a703688237b80e4f98b3a10237f1b5f0d1798d23b0
reviewed_head: 2ae27875872330aa3491b825a933688e1664e1a4
findings_total: 12
findings_real: 12
findings_blocking: 2
tokens: 0
duration_min: 11
findings_fixed: 8
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada, com mandato de refutar, em duas rodadas"
nota: "tokens: 0 = não medido. duration_min é da 2ª rodada, que APROVOU o head lido. Os casos do script do relógio foram conferidos por leitura; a prova executada deles é a bancada estrita."
---

# Passada adversarial: `feat/one-touch-act`

## O que muda

O «pode rodar» do maestro, que só valia para o merge, passa a valer também para ligar e desligar o relógio do pulso da batuta.

## Achados

1. **(blocking)** O ato aceitava script que não era o revisado. Curado: script e motor têm de ser os de `origin/main`, no pedido e no uso.
2. **(blocking)** O texto do pedido não dizia que checkout o relógio rodaria, e variável de bancada era aceita. Curado: o texto diz o checkout, o que substitui e o desfazer; a variável é recusada.
3. Os outros seis da 1ª rodada (resultado com medição degradada, texto do README, palavra no ato errado, um mutante que morria por exceção, lacunas da bancada, doutrina defasada). Curados.
4. Quatro da 2ª rodada, sem bloqueio. Estão em Limites e têm card próprio.

## O merge

As conferências do merge ficam com o texto original. O revisor comparou o motor da main com o novo em sete pedidos, e a saída foi idêntica.

## Mutantes

São 42, um por conferência. Nenhum é vazio, nenhum quebra a sintaxe, e a cópia limpa tem de passar antes.

## Limites declarados

- O pedido de merge substitui o do relógio na fila, como o README diz.
- Um pedido de merge perto de vencer pode perder a palavra para um pedido do relógio. Falha fechada: nada roda.
- O desfazer do `uninstall` liga o checkout principal, mesmo que a unit anterior rodasse outro.
- «Os de `origin/main`» quer dizer a última versão buscada.
- O systemd de verdade não foi exercitado pela leitura; a prova real é o primeiro uso.
