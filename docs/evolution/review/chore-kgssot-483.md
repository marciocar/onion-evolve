---
branch: chore/kgssot-483
pr: pendente
date: 2026-12-30
reviewed_diff_sha256: 035031ce44f76c166da1eba038ffd598d8e30720f0b161753036748d2c301bf4
reviewed_code_sha256: a9d181067447e3ed761bb56b8d85ebda4dd516548b34892d92f72bdb367cd435
reviewed_head: 5650752ec45599aff1e9708b276c0bc2f7c758e1
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 363000
duration_min: 19
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: leitor isolado, em outra máquina, só leitura
nota: "duas leituras: a 2a8ddbd1 (cerca de 208 mil tokens, 16min43s) e o delta até a 5650752e (cerca de 155 mil, 2min18s), informados pelo leitor"
---

# Passada adversarial: `chore/kgssot-483`

## O que muda

O vendor do kg-ssot vai da 4.82.0 à 4.83.0: 27 arquivos, todos em `vendor/kg-ssot`. Nenhuma regra do core muda.

Uma linha da bancada muda junto: o fixture do caso da cópia do wrapper do drop-in, que já falhava na main. Desde a SAC-1709 a cópia inteira é barrada antes, por outra regra; a trava segue barrando, mas o caso não provava mais a regra da cópia.

## Achados

- **Vendor igual à tag.** Os 1363 arquivos assinados batem em conteúdo e modo com a tag `kg-ssot-v4.83.0`, commit `5ba5568bf23a755fd2f45c8489ab28cbf97fc1a8`. A mais, só o carimbo e o `.gitattributes`, que o kit grava.
- **Assinatura.** Confere pela chave e pelo verificador da base `50b2366d6`, que este diff não toca. Manifesto, assinatura, chave e tag adulterados foram recusados com rc 2.
- **Dependência.** Os 358 grafos dão resultado idêntico no leitor velho e no novo. O `kg_ask` passa a sair rc 2, antes 1, quando nenhum nó pôde ser lido; no core só o `ops/rerank/smoke.py` o usa, e decide pelo JSON.
- **Fixture da bancada, lido no delta.** O caso reduzido prova a regra da cópia (rc 2 com o texto dela) e o mutante morre por ela (rc 0). A trava não perdeu cobertura.
- Os 2 achados da primeira leitura já existiam na 4.82.0, não bloqueiam e ficam fora deste PR, no card de conferência da assinatura. Os 2 do delta pedem casos a mais na bancada e foram para card próprio.

## Mutantes

O do caso da cópia do wrapper volta a morrer pela regra certa. O vendor não traz código do core.

## Limites declarados

- Consumidor do `kg_ask` fora deste repo não foi medido pelo leitor.
- O sha256 do manifesto é o do anexo da release, não o do carimbo.
- Pré-voo da 5650752e: 4831 casos verdes; seis famílias que testam a própria bancada ficaram sem veredito, por tempo: `orphan_watch`, `selftest_map_once`, `selector_per_file`, `selftest_selection`, `selftest_selection_failsafe` e `selftest_lanes_hermetic`.
