---
branch: docs/door-core-readme
pr: 1906
date: 2026-12-15
reviewed_diff_sha256: 141c2a605923a381d7e865f5cfbdaa788bfae3163b75f25e4d24222e3cc8985c
reviewed_code_sha256: 1dad3e5a0a4951fc236a65abd152194685b336b84449fa6213f5975fd22287d5
reviewed_head: fb940527608280094e5b344dca9dc26ab2d85ad6
findings_total: 13
findings_real: 13
findings_blocking: 3
tokens: 257088
duration_min: 14
findings_fixed: 11
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "agente isolado (general-purpose), cópia descartável, só leitura, 3 passadas: inteira, delta, conferência final"
nota: "tokens = o acumulado que o harness declarou na última passada do mesmo agente; duração = soma das três. Lint e bancada completos rodaram no GitHub: 27e199180 (runs 49660340825 e 49660333077) e 6acaae669 (runs 49666404569 e 49666395953), verdes; de 6acaae669 a fb9405276 só mudaram uma linha do README e um comentário."
---

# Passada adversarial: `docs/door-core-readme`

## O que muda

O README do onion-core (a porta pública) deixa de ser o genérico e passa a ter modelo próprio em
`ops/door-templates/core/`, com quatro imagens SVG. O `ops/render-door-readme.sh` o escreve na porta montada, com os
números medidos nela, e recusa (rc 3, README anterior preservado) marcador sem valor, contagem zero, link relativo
morto e âncora morta. O `ops/materialize-door.sh` o chama nos papéis `source` e `hub`.

## Achados

Bloqueantes, os três curados:

1. **128 regras no lugar de 118.** O contador somava a 2ª tabela do `lint-rules.md`, que repete 10 regras. Agora conta
   número único com severidade, e a fixture do caso d2 tem as duas tabelas e um nome com `\|` escapado.
2. **`/engineer:cycle` prometido a quem usa Jira, Asana ou Zoho**, onde ele sai NÃO MEDI (rc 2), e descrito como se
   impedisse pular etapa. O texto agora traz a tabela por gerenciador e diz «conduz, não tranca».
3. **«Funciona» no ClickUp**, que a doutrina do ciclo ainda não mediu ao vivo. Virou linha própria, «suportado, ainda
   sem uso real medido».

Limites curados: resposta sobre uso na empresa conforme o `LICENSE-DOCS`; `--dry-run` fora do README (a cura do comando
é o SAC-1311); passo 3 da instalação; terminais marcados como resumidos; formas de link que o verificador não via;
dois mutantes que sobreviviam; ordem do ciclo no diagrama.

## Mutantes

9 mutantes do renderizador, todos derrubados pelos casos d2, d3 e d4: contagem zero, `src`, `href`, `srcset`, aspas
simples, âncora, caminho absoluto ou para fora, severidade da tabela e `\|` escapado.

## Limites declarados

- O renderizador erra para o lado de recusar: link em código inline, caminho com espaço, âncora de título repetido,
  título que contém link, âncora para `<a id>` e `src="data:…"` saem rc 3 embora legítimos. Está no cabeçalho dele.
- No ClickUp, o status precisa se chamar `in review`; com `review` ou `qa` a etapa `pr` é recusada, salvo
  `CYCLE_STATUS_REVIEW`. O defeito é do `clickup.py`, anterior a este PR, e tem card próprio.
- Não medido: o desenho do mermaid no GitHub, o `/meta:adopt` conduzido pelo modelo e o ClickUp ao vivo.
