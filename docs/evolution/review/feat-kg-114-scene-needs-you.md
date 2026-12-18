---
branch: feat/kg-114-scene-needs-you
pr: pendente
date: 2026-12-18
reviewed_diff_sha256: 2f6246db0867a2af5f8d17f7dce134fb1f5d8cf260606ca8c6aab02f43d242ad
reviewed_code_sha256: 96dfd3ca5ac42c7f5a30bd20b72ef0eeb8b0fbbd3439fcf671bdacff86d3ab18
reviewed_head: 8f30e77ec1be5bf6ec5da7d26d2da27f6fa820b5
findings_total: 5
findings_real: 5
findings_blocking: 0
tokens: 224654
duration_min: 3
findings_fixed: 4
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado (subagente sonnet novo, sem o contexto do autor, só leitura numa cópia em mktemp, default REPROVADO, triagem da review-triage.md), R1 sobre o diff inteiro e R2 de delta sobre o texto dos limites da KB"
nota: "Fatia 4 da fábrica 3D do Onion (KG-114). Uma rodada, APROVADO com 0 bloqueantes e 4 limites; os 4 viraram frase declarada na KB (seção «O que espera você»), código intacto depois da R1; a R2 (delta só de KB, head acima) APROVOU com 0 bloqueantes e 1 limite novo (omissão, achado 5)."
---

# Passada adversarial: `feat/kg-114-scene-needs-you`

## O que muda

KG-114, fatia 4 da cena scene.v1: `states[].next` {who, kind, label} no contrato e no lint (`attention-without-next` e
`needs-you-without-attention`); o adaptador deriva `needs_you` de `next.who == you`; `viewer/scene-core.js` é a função única
(describe, yourMove, factsOf, renderYourMove) do 2D e do 3D, com o botão «Seu próximo passo»; guarda `shared-describe`;
servidor serve `/scene-core.js`; casos (k1) a (k7) na bancada com 5 mutantes; KB 1.4.0; nó E_NEEDS_YOU_IN_BROWSER.

## Achados

R1 (PR inteiro, cabeça 91a34c11b):
1. (non-blocking) a guarda `shared-describe` só lê filtros de seta simples; `.filter(function(a){return a.attention})` passa (medido pelo refutador, rc 0). Limite declarado na KB.
2. (non-blocking) o painel (`factsOf`, linha «Próxima ação») e a ocultação do botão com contagem 0 não têm mutante dedicado. Limite declarado na KB.
3. (non-blocking) `describe().c` é testado no (k4) e ainda não pinta nada no visor. Limite declarado na KB.
4. (non-blocking) com retrato velho o botão segue visível em âmbar, como a cápsula. Limite declarado na KB.

R2 (delta da KB, cabeça 8f30e77ec):
5. (non-blocking) o texto da KB não diz que a regex SHARED_OWN também barra qualquer `needs_you` solto nos dois visores (omissão, não afirmação falsa). Limite declarado abaixo.

## Mutantes

Da bancada: k3 (needs_you tirado de attention), k4 (filtro por frase em vez de needs_you), k5 (filtro próprio no 3D; HTML sem o
scene-core.js), k7 (contagem fixa em 0) reprovam a cura revertida. Do refutador, na cópia: filtro de função/bloco no scene.js
sobrevive (achado 1). Família scene na cabeça revisada: 124 passam, 0 falham, 0 pulam (medido pelo refutador e pelo pré-voo: 135 com a
família shell_pipefail_robustness).

## Limites declarados

- A guarda `shared-describe` lê só filtros de seta com expressão simples; filtro com função, bloco ou outro formato passa.
- O painel (linha «Próxima ação») e a ocultação do botão com contagem 0 não têm mutante dedicado; o (k7) é pulado sem navegador headless.
- `describe().c` (you, live, idle) é contrato testado no (k4) e ainda não pinta nada no visor.
- Com retrato velho o botão «Seu próximo passo» segue visível em âmbar, como a cápsula.
- A guarda `shared-describe` também barra qualquer ocorrência de `needs_you` em scene.js e scene3d.js (inclusive em comentário de código), e não só um filtro.
