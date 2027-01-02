---
branch: feat/preflight-uncut
pr: pendente
date: 2027-01-02
reviewed_diff_sha256: 33ef645098f19720232174e7e1ced78fefcac28d494f311f98eaaf0a0d8a016d
reviewed_code_sha256: 8f4e543385eae187c6fbb77fae4ef5b1383ef06e5c34e31bb72a18863a958376
reviewed_head: 44de32c6c7b0cae11178c6791a15249768dae7f6
findings_total: 10
findings_real: 10
findings_blocking: 3
tokens: 0
duration_min: 0
findings_fixed: 10
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "leitor isolado que não escreveu o código, em quatro leituras"
nota: "tokens e duration_min = 0: não medidos. A 1ª leitura cobriu o e61a25c58 inteiro; as outras, só o delta, até o b2b4a968d, aprovado. Depois veio só o rebase: os cinco commits são idênticos no range-diff."
---

# Passada adversarial: `feat/preflight-uncut`

## O que muda

O pré-voo ganha `ONION_PREFLIGHT_UNCUT=1`, que desliga os tetos de tempo: todas as famílias ligadas ao diff rodam e o
verde sai inteiro. E o arquivo de infraestrutura que nenhuma família liga é dito pelo nome e compra a bancada completa.
A trava de merge não muda. Card SAC-1749; o lote com recibo é o SAC-1750.

## Achados

Três bloqueantes, todos curados:

1. A checagem rápida dava verde inteiro com arquivo solto, na rodada e no pulo pelo cache. Cura: sai PARCIAL, com o nome.
2. A cura que liga a pasta citada sem a barra final fazia o resíduo escolher família, e o pulo pelo carimbo se perdia em
   83 de 120 merges simulados. Cura: a pasta sem barra só vale dentro da infraestrutura. Refeita a conta: 0.
3. O caso r13 não cabia no teto, e o mutante dele não mordia. Cura: o mapa do caso traz só as duas famílias.

Sete menores curados: a completa do arquivo solto rodava de novo depois do carimbo; 29 de 120 merges pagariam a completa
por pasta citada sem barra (agora 11); o r11 não cobria o escopo; o r10 não cobria as outras duas classes de teto (duas
curas); a variável exportada vazava para a família; e um número errado num comentário.

## Mutantes

Um por comportamento, todos reprovados pela bancada: r4b, r10, r10b, r8g, r11 (três), r12 (dois), r13 e dois na checagem
rápida. O r10c prova que uma família lenta quebrada reprova sem corte, e que com teto ela não é vista.

## Limites declarados

- limite: ligação é a referência forte do mapa; a fraca não conta, e o arquivo só citado assim compra a completa.
- limite: 2 dos 120 merges simulados passam de inteiro a PARCIAL, porque mais famílias da cena entram na conta do teto.
- limite: o leitor leu os casos, não os rodou; quem os rodou foi o autor: 125 de 125 na preflight_families.
- limite: a régua de «metade do tempo em 10 PRs» se mede depois do merge.
