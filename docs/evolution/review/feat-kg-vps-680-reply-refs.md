---
branch: feat/kg-vps-680-reply-refs
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 1ad6333793e6f8bcfbb568786ace2fdbcb1444719a5cfda96cf9c174b0d13a3e
reviewed_code_sha256: de13f08aabcf9a653f6f801469b84ca7c92ded8901eda291fd28a249219a0e1b
reviewed_head: 5670f05fcd920324b7e2c391eb8c8ef267b7dc2d
findings_total: 4
findings_real: 4
findings_blocking: 1
tokens: 127789
duration_min: 6
findings_fixed: 2
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em duas passadas: a peça inteira (REPROVADO, 1 bloqueante) e o delta da cura (APROVADO)"
nota: "as passadas foram no 89df7cec e no 5670f05f"
---

# Passada adversarial: `feat/kg-vps-680-reply-refs`

## O que muda

A resposta de uma sessão ao recado escrito na página da fábrica 3D passa a levar até 5 referências do trabalho feito, pelo `--ref` do `reply` do
`session_signal.py`: card, pr, doc e result. O `status` as devolve em `reply.refs`. O recado ensina a sessão a mandá-las. Sem referência, o
registro, a resposta e o status são byte a byte os de antes.

## Achados

1. **(bloqueia, curado)** O recado dizia que a página mostra as referências, o que ainda não é verdade na página publicada. A frase agora diz só que
   elas voltam junto da resposta.
2. **(não bloqueia, declarado)** Host enganoso e rótulo que imita outro endereço passam na forma. É da página mostrar o host real.
3. **(não bloqueia, declarado)** URL com porta acima do limite ou IP malformado passa na forma e falha no navegador. É da página tratar.
4. **(não bloqueia, curado)** O README da pasta descrevia o `reply` sem o `--ref`.

## Mutantes

20 mutantes novos na família `session_signal`. A família inteira rodou verde antes do último texto (130 passaram, 128 mutantes mortos); o
`--selftest` da peça, depois dele, 126 de 126. A família roda de novo no pré-voo deste PR.

## Limites declarados

- Só a forma é conferida: ninguém busca a URL nem confere que o card, o PR ou o documento existe.
- A URL aceita só ASCII: acento vai codificado, e host IPv6 recusa.
- A página da fábrica ainda descarta as referências; mostrá-las é o KG-682, da onion-factory, que recebeu os achados 2 e 3.
- Duas respostas simultâneas com referência não foram medidas; a trava é a mesma de antes.
