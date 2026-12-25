---
branch: fix/sac-1527-quota-fallback-anywhere
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: f76b6d105f0ca27176b30b76386514c15313ba68bf2256e401a055393d3f2729
reviewed_code_sha256: 6ba298a9b3b7c199aacc840bf2a504ec6f2bdfd23b2952c7b0e2b6cf5876a169
reviewed_head: 8b82dbbbe83cccfe532a0cf0a2a522a218b4949c
findings_total: 10
findings_real: 10
findings_blocking: 1
tokens: 416023
duration_min: 6
findings_fixed: 6
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado, três leituras: aprovou o código, reprovou a mensagem da cura, aprovou a mensagem nova"
nota: "a última leitura pediu o --source no comando; ele entrou depois, com o texto que o leitor provou num vendor real"
---

# Passada adversarial: `fix/sac-1527-quota-fallback-anywhere`

## O que muda

A procura do armazém local é uma regra só: `vendor/kg-ssot/tools`, depois o `tools/` do repo da própria kg-ssot. Sem nenhum, criar card,
subtarefa ou comentário sai rc 2, com o que falta e a cura, e nada fica no disco.

## Achados

1ª leitura, APROVADO: gravou, releu e sincronizou num clone da kg-ssot, e o caminho do vendor deu o mesmo que a main em seis formas.
Curados: regra antiga com scripts novos dava traceback; textos que citavam só o vendor.

2ª leitura, REPROVADO: a mensagem mandava copiar só o `kg_store.py` para um vendor parcial, e isso não funciona e deixa o vendor
divergente. Curado: refazer com `kg_vendor.py update --profile full`. O `kg.py` passou a conferir o vendor também com a regra antiga.

3ª leitura, APROVADO, com o `--source` que faltava no comando, acrescentado em seguida.

## Mutantes

`task_manager_quota_fallback`: 58 casos e 151 mutantes mortos, 12 deles sobre onde mora o armazém.

## Limites declarados

- Vale no vendor e no repo da própria kg-ssot; nos demais repos a entrega é a recusa clara.
- A prova de que a raiz é a kg-ssot é a tag no texto do `spec/release.json`: evita engano, não é barreira contra repo hostil.
- `KG_SSOT_TOOLS` não vale para gravar card, de propósito.
- Regra com erro de sintaxe dá traceback e rc 1; a falha é visível e nada é dito gravado.
- Sem PyYAML, a queda sai com o rc da recusa.
- `ops/moat-targets.tsv` não lista os três scripts que decidem onde o card é gravado: mexer nessa lista espera a palavra do maestro.
