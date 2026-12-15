---
branch: docs/decide-seals-1215
pr: pendente
date: 2026-12-15
reviewed_diff_sha256: 3dd1d8e59875612ca3a7cd055768478f717d3b99f96ec13683698e3f3ddba61d
reviewed_code_sha256: ebbedd7d13c5c561e654510c8a03477291f9aba65c17b48b4954ccc22ac69b43
reviewed_head: 1cba7e45c
findings_total: 4
findings_real: 4
findings_blocking: 1
tokens: 88749
duration_min: 8
findings_fixed: 4
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "agente revisor separado (branch-code-reviewer), que não escreveu a mudança, em duas passadas num clone mktemp próprio: a 1ª no diff inteiro, a 2ª só no delta das curas"
nota: "1ª passada REJECTED no head ee24ffc22 (antes do squash, nunca enviado); 2ª passada APPROVED no 1cba7e45c, 0 achados. Tokens do agente somados."
---

# Passada adversarial: `docs/decide-seals-1215`

## O que muda

Três grafos: os selos do maestro de 2026-12-15 (fatia 1 do diário de hora em hora, busca antes de abrir card, cura
da varredura de vazamento) e o ponteiro para a recomendação da fatia 2 do diário, que mora no grafo da curadoria.

## Achados

1. (blocking) O selo da busca antes de abrir card cobrava uma guarda que já está na main desde 2026-12-14, e o
   censo do `/meta:decide` mandaria a próxima sessão construí-la de novo. Curado com `x_guard_done`.
2. (non-blocking) Um locator descrevia o estado atual da varredura de vazamento. Curado: enunciado resumido.
3. (non-blocking) O ponteiro copiava conteúdo de um repo privado. Curado: ficam só o id, o commit e o estado.
4. (non-blocking) A aresta SUPPORTS do ponteiro dizia mais do que a evidência. Curado: TRACES_TO.

## Mutantes

Não se aplica: só grafos, sem código.

## Limites declarados

- O nome do repo da curadoria segue no ponteiro (já aparece em outros arquivos da main).
- A escolha do maestro é testemunho gravado no nó; o revisor não a mediu na fonte.
