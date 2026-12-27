---
branch: fix/approval-word-list
pr: pendente
date: 2026-12-27
reviewed_diff_sha256: 96b69522267819d44b3f62d5a2c63e2d70ee6303e140ece043ec1157b3ad284c
reviewed_code_sha256: 0ff4898da6f1319c08b4ef387daa254c9bb94fabbc6dbac04206c0c00ef731b9
reviewed_head: 841aa1e98aadd9c2ff30b8fb7b64a168e1837508
findings_total: 6
findings_real: 6
findings_blocking: 0
tokens: 0
duration_min: 12
findings_fixed: 3
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "uma leitura isolada, com mandato de refutar"
nota: "tokens: 0 = não medido. Depois da leitura só mudaram textos: nome de um caso, a mensagem da recusa e dois documentos vizinhos."
---

# Passada adversarial: `fix/approval-word-list`

## O que muda

PR que toca a maquinaria da aprovação ou da batuta só mescla com a palavra digitada do maestro, e a batuta o recusa.

## Achados

1. Textos do caso, do código e do documento falavam da mudança, e não da regra. Curado: dizem só a regra.
2. O README do motor e a doutrina da batuta não citavam a lista que pede a palavra sempre. Curado.
3. A mensagem da recusa não citava a aprovação. Curado.
4. A palavra com número vale para as entradas novas. Limite.
5. `--maestro` sem `--baton` segue julgado pelo gancho dos atos do maestro, não por este executor. Limite.
6. O gancho que veta o `gh pr merge` direto não entra na lista: é rota, não maquinaria da aprovação. Limite.

## Mutantes

Um por entrada nova, mais o da pasta na batuta e o da linha de fecho, todos mortos na família inteira: 528 casos, 0 falha.

## Limites declarados

- Os achados 4, 5 e 6.
