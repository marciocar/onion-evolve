---
branch: fix/sac-1579-radar-meta-order
pr: pendente
date: 2026-12-22
reviewed_diff_sha256: 8f1b057529c41a7b9d094fd6b878dab678e5cec5f41ec4fbc365a904f46f16a1
reviewed_code_sha256: 0dd3b29dcca7ac75b2840d34ed6014d027bad7ac8af6414d34dc4ccf9106ea57
reviewed_head: e1f114b152bda64ba4fd07801d446b855dad2adf
findings_total: 2
findings_real: 2
findings_blocking: 0
tokens: 104457
duration_min: 7
findings_fixed: 0
verdict: APPROVED
elenxo: true
reviewer: general-purpose isolado (mktemp -d, só leitura), default REPROVADO na dúvida
nota: "Os 2 achados são limites. O 2º é pré-existente (mesma saída no origin/main) e foi para o SAC-1599 junto com o caso de bancada do target:. As 4 checagens do pre-pr (metaspec, código, docs, testes) foram feitas na sessão, sem fan-out, porque o diff tem 32 linhas em 3 arquivos; o refutador cobriu o código."
---

# Passada adversarial: `fix/sac-1579-radar-meta-order`

## O que muda

O `kg-radar.sh` passa a fechar o bloco `meta:` só ao sair dele. Antes, as trocas `nodes:`, `edges:` e
`external_edges:` fechavam o meta em qualquer caso. Um grafo com `external_edges:` no topo (a ordem do
workflow onion-research) perdia o `review_after` e o `target:`, e a VALIDADE dizia «não declara
meta.review_after» com rc 0. A bancada ganha o caso (h2) e o mutante da forma antiga. O mutante (m) do
kg-radar-contract foi reancorado no padrão da regra.

## Achados

1. (non-blocking) O critério 2 (`target:` com `external_edges:` no topo) não tem caso na bancada. O
   refutador o verificou à mão: a sonda t1 deu `◆ MODO PROPOSTA (meta.target: …)`.
2. (non-blocking, pré-existente) Um 2º `meta:` separado do 1º só por uma chave de topo desconhecida (ex.:
   `title:`) ainda sobrescreve o 1º. O `origin/main` dá a mesma saída. O comentário novo do radar
   («o 2º `meta:` segue ignorado») vale só quando `nodes:`, `edges:` ou `external_edges:` aparece entre os
   dois. A cura está no SAC-1599.

## Mutantes

- Forma antiga (fecha em toda troca), aplicada pelo `sed` do (h2): casou as 3 trocas e a saída virou
  «não declara meta.review_after». O (h2) falha, então o mutante morre.
- Mutante do refutador (o meta nunca fecha): a saída virou «dentro da validade (2099-01-01)». O (h2)
  também falha.
- (m) do kg-radar-contract reancorado: `(m) (MUT) … o teste morde` ✓.

Famílias rodadas pelo refutador: `radar_json_format,kg_radar_contract,radar_validade,kg_radar_integrity`,
com 97 ✓ e 0 ✗. Pré-voo do head e1f114b: 198 ✓ e rc 0.

## Limites declarados

- O `target:` com `external_edges:` no topo foi verificado à mão (sonda t1 deu MODO PROPOSTA). A bancada
  cobre só o `review_after` nessa ordem. O caso entra no SAC-1599.
- O 2º `meta:` só é ignorado quando `nodes:`, `edges:` ou `external_edges:` aparece entre os dois. Uma
  chave de topo desconhecida no meio não fecha o 1º. O defeito é pré-existente e a cura está no SAC-1599.

## Bancada completa: ✗ herdados da base

A bancada completa no notebook, no e1f114b, deu rc 1: 11659 ✓, 5 ✗ e 7 ⊘. O sha256 é
`dc0e9cc4426396f3ad75fb4abb6abe3e9e55f868fa7b2003c2c45cd99d391953`. Os 5 ✗ vêm da base, não deste diff:

- `selector-per-file` (a);
- `plugin-bundle` (a) e (b2);
- `act-trace` (b);
- `task-manager-quota-fallback`, por bancada lenta (o KG-244 cura).

As famílias do diff deram `radar_json_format` 13/0 e `mutant_positive_control` 7/0.
