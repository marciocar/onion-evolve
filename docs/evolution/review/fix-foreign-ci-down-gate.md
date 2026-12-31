---
branch: fix/foreign-ci-down-gate
pr: 2082
date: 2026-12-31
reviewed_diff_sha256: 8916d1410700bbc396dfd72d4c7ee35579f546c8561ad9c91274d975520fcaf0
reviewed_code_sha256: ec0ec93a0fe1e1846377bbc0614ad97ff7fda26d999690ad85cfd87932299014
reviewed_head: 45e8c1a5b5d4e49049f01666b4e6dfa9574328b4
findings_total: 15
findings_real: 15
findings_blocking: 4
tokens: 1920898
duration_min: 5
findings_fixed: 11
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: leitor isolado (subagente), só leitura
nota: "quatro leituras do mesmo leitor: d4e83bb0 reprovada com três bloqueantes; 46c24b43 aprovada; d9881471 reprovada com um; 45e8c1a5 aprovada. tokens e duration_min cobrem só as duas primeiras, com leitura de cache"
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

Dois na terceira, um bloqueante: a primeira cura da guarda de âncora procurava também em `ops/`, e reprovaria no repo
adotado, que não tem essa pasta. Desfeita: a guarda voltou ao que era e o caso nc26 extrai com `awk`. Um na quarta, sobre
este registro, curado aqui.

## Mutantes

Onze mutantes novos (ncm12 a ncm22), todos mortos, e doze casos novos (nc18 a nc28, com o controle ncm13-0). A família
`pr_merge_verified` rodou com a `selftest_lanes` na versão lida: 566 passaram, nenhuma falhou.

## Limites declarados

- O fluxo contra um PR de verdade não foi medido: o primeiro merge de uma casa por este caminho é a prova.
- O conteúdo do gate de cada casa não é conferido pelo script, só o código de saída.
- Submódulo não foi medido.
