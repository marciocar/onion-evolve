---
branch: fix/sac-1732-refusal-needs-comment
pr: pendente
date: 2026-12-29
reviewed_diff_sha256: 568552f0d839880e5fb4884a91f5a110c046a44c485a29fd5d742a8e1decf493
reviewed_code_sha256: bd4cbb8f4b2615d52e014d27f373dc9c82230edcb7966fc59b6d39578d4e5cb3
reviewed_head: 7d7b6bbf7bc72afb2ca468ecad4929fb8ac90081
findings_total: 15
findings_real: 15
findings_blocking: 2
tokens: 0
duration_min: 70
findings_fixed: 9
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "quatro leituras isoladas, com mandato de refutar"
nota: "tokens: 0 = não medido."
---

# Passada adversarial: `fix/sac-1732-refusal-needs-comment`

## O que muda

No fim do turno, toda recusa com prazo que a sessão gravou pede o motivo escrito no card recusado. Antes, a recusa sozinha bastava.

## Rodada 1 (ac735f0ff): REPROVADO, 7 achados

1. (blocking) Com um agente aberto no turno, a recusa sem comentário de outro card passava. Curado: a cobrança virou uma barra própria, que não depende do agente nem do carimbo do pulso.
2. O comentário de um card pode cumprir por outro citado no mesmo comando. Limite declarado.
3. Texto que só imita o comando ainda conta. Limite declarado; já existia.
4. Falsos bloqueios com id em minúsculas e com `\n` colado no id. Curados. O laço que monta o id e os ids lidos de arquivo são limite declarado.
5. O pulso repetido apagava a cobrança. Curado pela barra própria.
6. Nó do grafo não aceita comentário de card. Curado: para ele a recusa basta.
7. A entrada `[]` gerava exceção. Curado.

## Rodada 2 (8b85b1f41): APROVADO, 6 achados não bloqueantes

1. A mensagem podia sugerir o id com a origem em maiúsculas. Curado.
2. O card do OFFLOAD recusado gera duas mensagens, e um comentário cumpre as duas. Limite declarado.
3. Id errado na recusa não se desfaz; o teto de três barras solta o turno. Limite declarado.
4. Nó do grafo sem `_` no id é tratado como card. Limite declarado.
5. Com a forma do id ilegível, a barra se desligava calada. Curado: diz no stderr.
6. A página não citava a barra nova na lista. Curado.

## Rodada 3 (7ae823958): REPROVADO, 1 achado

1. (blocking) A mensagem procurava a grafia do id nos comandos do turno e podia pedir um id que o task manager recusa, tirado do nome de uma pasta. Curado: a grafia sai só pela forma do id.

## Rodada 4 (7d7b6bbf7): APROVADO, 1 achado não bloqueante

1. Id de outra forma, fora do carimbo, sai em maiúsculas. Limite declarado: comentar com o id original cumpre a barra.

## Mutantes

A família `baton_stop_guard` passou inteira na 8b85b1f41: 88 casos e 88 mutantes mortos. Os casos novos dos retoques também têm mutante morto.

## Limites declarados

- Comentário feito por subagente fica no transcrito dele; a sessão pode ser barrada até o teto de três vezes.
- Comentário feito num comando que termina com rc 1, ou por script próprio, não conta.
- Os itens 2 e 3 da rodada 1, os itens 2, 3 e 4 da rodada 2 e o item da rodada 4.
