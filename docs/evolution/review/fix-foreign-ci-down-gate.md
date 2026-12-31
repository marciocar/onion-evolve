---
branch: fix/foreign-ci-down-gate
pr: pendente
date: 2026-12-31
reviewed_diff_sha256: f7c51f0fe41e0bcf0c32600484b66f72955d3003ec0e31cf85cbeb5d695573cf
reviewed_code_sha256: d66b2fc8b121fd14bd7fa2b45133ccf1c4d889b186c1f86782b231331af84636
reviewed_head: 46c24b4363067b6ca307f48eb530a6dde8a8db45
findings_total: 12
findings_real: 12
findings_blocking: 3
tokens: 1920898
duration_min: 5
findings_fixed: 8
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: leitor isolado (subagente), só leitura
nota: "duas leituras do mesmo leitor: d4e83bb0 reprovada com três bloqueantes; 46c24b43 aprovada. tokens soma o transcrito dele, com leitura de cache"
---

# Passada adversarial: `fix/foreign-ci-down-gate`

## O que muda

- Com `--ci-inoperante`, o repo derivado julga pelo `ops/local-gate.sh` dele, versionado, e sem esse arquivo é recusado na hora.
- Nesse modo, a árvore tem de ser a do PR: o repo, o head e nenhuma mudança fora de commit, antes e depois do gate.
- O core, a porta e o repo sem carimbo seguem pelo gate do Onion.
- O registro no PR diz qual gate rodou, e se o PR altera esse gate.
- A doutrina da batuta ganha a cláusula 15, com a palavra do maestro de 2026-12-31.

## Achados

Oito na primeira leitura, três deles bloqueantes, todos curados com caso e mutante quando eram de código: a escolha do gate
no core, a frase do registro, o gate fora do git, o registro do PR que altera o gate, a árvore conferida só antes, os arquivos
fora do git e duas frases da doutrina. Quatro na segunda, nenhum bloqueante, que ficam para o próximo PR do script.

## Mutantes

Onze mutantes novos (ncm12 a ncm22), todos mortos, e doze casos novos (nc18 a nc28, com o controle ncm13-0). A família
`pr_merge_verified` rodou inteira na versão lida: 551 passaram, nenhuma falhou.

## Limites declarados

- O fluxo contra um PR de verdade não foi medido: o primeiro merge de uma casa por este caminho é a prova.
- O conteúdo do gate de cada casa não é conferido pelo script, só o código de saída.
- Submódulo não foi medido.
