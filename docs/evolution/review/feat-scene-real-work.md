---
branch: feat/scene-real-work
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: 5442ff95f9476700cd664529d3e5c1ba2f1efc89be6068604e7af487ffe6d4a2
reviewed_code_sha256: 649bcc2c0b885337c823cf5ece0608eafe0f02a0550d9ebb4063d344616b5cac
reviewed_head: ad00bef798459da947ec5c77c4a0587240c86cab
findings_total: 30
findings_real: 30
findings_blocking: 13
tokens: 1333531
duration_min: 118
findings_fixed: 25
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "dois leitores isolados, cinco leituras: o trabalho por posto em duas, o estado das sessões em três"
nota: "As curas da última leitura (commit defe388e4) foram lidas pelo core, sem leitor isolado; a sequência aleatória com semente fixa cobre as três propriedades que a leitura achou quebradas."
---

# Passada adversarial: `feat/scene-real-work`

## O que muda

- **Trabalho real por posto (KG-vps-744):** o `/api/state` do operador ganha o bloco `work`, com cards, PRs abertos e merges das últimas 24 h, de fontes locais já gravadas, com fonte e idade. Fonte que falha deixa o total nulo.
- **Estado das sessões em segundos (KG-vps-746):** o retrato, refeito a cada 10 minutos, é cruzado com a lista viva de sessões, lida a cada 10 s. Cada ator diz de onde veio o estado e há quanto tempo.
- **Posto de outra máquina:** mostra o próprio trabalho, ou aponta o posto onde ele já conta. Um repo conta num posto só.
- Tudo isso só com `--operator`. Sem ele, a saída tem os mesmos campos de antes, conferidos um a um.

## Achados

Bloqueantes, todos curados:

1. Posto com fetch velho mostrava zero merges.
2. `FETCH_HEAD` de outra branch ou de fetch falho provava atualização.
3. Card com rótulo sem posto sumia, e o posto afirmava zero.
4. O mesmo rótulo em dois atores contava em dobro.
5. Lista vazia por falha de leitura virava «ausente».
6. Sessão listada sem estado claro deixava o posto ausente.
7. O texto do retrato («ociosa há 40 min») ficava ao lado do estado novo.
8. Registro de posse ilegível dava total de PRs menor, como medido.
9. Estado com mais de 20 s voltava depois de duas falhas.
10. Uma falha isolada fazia o posto piscar.
11. «Ociosa há N min» falso quando ninguém olhava a página.
12. Sessão já encerrada voltava a «Trabalhando agora» ao reabrir a página.
13. Rótulo do posto de outra máquina repetia o card num segundo posto.

A sequência aleatória achou mais um, curado: pasta vazia fazia um posto sem linha no retrato sair ausente com a sessão viva.

## Mutantes

Cada regra tem caso e mutante que morre pela regra. Os leitores conferiram por amostra: 6, 9 e 10 mutantes, todos mortos por falha da asserção, com o controle limpo verde.

## Limites declarados

- Arquivo de sessão quebrado de forma persistente acaba como ausente.
- Um posto pode dizer «Não medido» por cerca de 1 s antes de «Ausente».
- Fonte velha mantém o último número, com o estado e a idade ao lado; mostrar isso é do visor.
- Repo cuja branch padrão não é `main`, mas que tem uma `main`, é lido pela `main`.
- Posto novo de outra máquina com o nome de um rótulo declarado aqui passa a ficar com o card; a fonte sai degradada e diz qual.
- A cena só mede PR de repo que está na lista do censo; fora dela, o total é nulo.
