---
title: 'Resíduo — caminho rápido do merge verificado: a bancada disjunta e a worktree com o mesmo conteúdo (SAC-625, cura A)'
date: 2026-11-30
branch: feat/merge-accel-fastpath
reviewed_diff_sha256: a2afed6898711d1437fa3306d1885fb3069b7722013d331bdd1711131f236bfb
reviewed_code_sha256: 8d376a4ab1dab7e3743984f147b8e17659df4549b8dffabf6eb0ee2e5aaac073
findings_total: 8
findings_real: 4
findings_fixed: 4
tokens: 81026
duration_min: 240
verdict: FIXED
elenxo: true
elenxo_isolado: true
nota: >-
  SAC-625, pedido do maestro em 2026-11-30: acelerar o merge ao CI sem perder cobertura. A medição de antes
  (60 merges, 21 rebaseados) mostrou que 8 das 18 esperas pelo CI do head novo eram só a bancada mudada dos
  dois lados, e 3 eram a worktree fora do head julgado. Esta cura afrouxa as duas condições do caminho
  rápido do ops/pr-merge-verified.sh, sempre falhando para o lado de esperar. Grafo:
  docs/evolution/research/merge-accel-2026-11/merge-accel-2026-11.kg.yaml.
---

# Resíduo — REGRA 56 (PR aberto carrega RESÍDUO da passada adversarial)

## O que mudou

`ops/pr-merge-verified.sh`, no `_skip_ci_decide` (o caminho rápido depois do auto-rebase):

1. **A worktree fora do head julgado.** Antes, o PR sempre esperava. Agora a condição é o conteúdo EXATO:
   para cada arquivo que o PR muda (sem as projeções geradas da lib), o modo e o blob no head julgado e no
   head novo; no resíduo de revisão, o conteúdo sem as linhas `reviewed_*_sha256` (que o pr-finalize
   recarimba). Commit local que o PR não mostrava muda a assinatura, e o PR espera (casos `g`, `w2`, `w3`).
2. **A bancada mudada dos dois lados.** Quando o único arquivo cruzado é `.claude/validation/lint-selftest.sh`,
   o verificado pergunta ao juiz de blocos da bancada irmã (`--blocks-pair`) quais famílias cada lado mudou:
   - a main: do head julgado para o head novo;
   - o PR: da base nova para o head novo.

   O fecho de acoplamento é lido no arquivo combinado. Famílias disjuntas, sem motor e sem citação cruzada
   passam. Esperam: família em comum, motor (`ALL`), juiz que falha, ou família de um lado que cita arquivo
   que o outro lado mudou (`--blocks-cites`).

`.claude/validation/lint-selftest.sh`: o modo `--blocks-pair <A>..<B>` (com `--blocks-root <dir>`) roda só a
regra do BLOCO entre dois commits exatos, sem merge-base, e sai sem rodar família nenhuma (fica fora do lease
de carga, como o `--list`). Com `--blocks-cites <arquivo>`, a 2ª linha da saída é `cita=família:caminho,…`.

## Bancada (família `merge_skip_ci`)

| Caso | Prova |
|---|---|
| w1 | worktree já rebaseada, sem push, com o mesmo conteúdo ⇒ caminho rápido, e o rastro nomeia a worktree |
| g (já existia) | worktree com commit local a mais ⇒ espera |
| w2 | commit local só de espaço em branco ⇒ espera |
| w3 | commit local muda outra linha do resíduo ⇒ espera |
| w4 | commit local só recarimba o sha do resíduo ⇒ caminho rápido |
| bj1 | a main muda a família beta e o PR a alpha ⇒ caminho rápido, com «main: beta; PR: alpha» |
| bj2 | a main e o PR mudam a família alpha (linhas distantes, rebase limpo) ⇒ espera, nomeando alpha |
| bj3 | a main muda o motor da bancada ⇒ espera |
| bj4 | o PR muda o motor da bancada ⇒ espera |
| bj5 | famílias disjuntas, mas a da main cita arquivo do PR ⇒ espera, nomeando família e arquivo |
| bj6 | a bancada e outro arquivo do PR cruzados ⇒ espera, sem consultar o juiz |

## Passada adversarial (revisor independente, sem a minha conclusão)

| # | Achado | Veredito | Cura |
|---|---|---|---|
| 1 | `patch-id --stable` ignora espaço em branco e posição do hunk: commit local que só reindenta passaria | real | assinatura por modo+blob (w2) |
| 2 | excluir `docs/evolution/review/` inteiro esconde mudança de resíduo que o lint julga | real | só as linhas `reviewed_*_sha256` saem (w3, w4) |
| 3 | família disjunta que testa arquivo do outro lado não roda contra ele | real | `--blocks-cites` nos dois sentidos (bj5) |
| 4 | o fecho de acoplamento só segue função aninhada (variável global, fixture compartilhada não) | provável | declarado abaixo; a rede é a bancada completa no push ao main |
| 5 | faltavam casos: PR no motor, bancada + outro arquivo | real | bj4, bj6 |
| 6 | `ONION_SELFTEST_REPLAY_SYNTH_BOUNDS` herdado sintetizaria a fronteira | nit | `env -u` na chamada do juiz |
| 7 | mensagem do juiz velho (bancada irmã sem `--blocks-pair`) | nit | a mensagem diz o caso provável |
| 8 | bj3 não distingue o lado | nit | aceito: só a main toca o motor no caso |

## Mutantes (`ops/mutate-and-restore.sh`, família `merge_skip_ci`)

| Mutante | Resultado |
|---|---|
| M1 tirar a interseção das famílias | morreu (bj2) |
| M2 tirar o ALL do lado da main | morreu (bj3) |
| M3 a comparação do conteúdo sempre igual | morreu (g) |
| M4 a worktree fora do head sempre espera (o código antigo) | morreu (w1) |
| M5 o par exato vira merge-base | morreu (bj1) |
| M6 nunca perguntar ao juiz da bancada | morreu (bj1) |
| M7 o patch-id sem excluir as projeções | SOBREVIVEU, e explica a troca: a condição (8) já exige as projeções idênticas; a 1ª versão foi substituída pela assinatura por blob |
| M8 tirar a citação cruzada do lado da main | morreu (bj5) |
| M9 o resíduo sem normalizar o sha | morreu (w4) |
| M10 a assinatura só pelo nome do arquivo, sem blob | morreu (w2) |
| M11 tirar o ALL do lado do PR | morreu (bj4) |

10 de 11 mutantes morreram; o sobrevivente (M7) é da versão substituída.

## Replay nos casos reais (o que a cura rende)

- Worktree: 2 de 3 casos teriam o conteúdo idêntico (conferido com a assinatura por blob). O 3º head nunca foi empurrado, então não dá para medir.
- Bancada: 1 de 9. O lado da main soma várias levas de merge, e qualquer ambiguidade de leitura em qualquer
  uma delas vira «tudo». Por exemplo, 8 famílias são lidas como ambíguas inteiras por uma string multilinha
  na coluna 0. A cura estrutural (famílias em arquivos próprios) fica proposta no grafo.

## Depois da passada

Só documentação mudou depois da passada adversarial (commit 4ce312366): a ordem selada pelo maestro no nó
`D_MERGE_ACCEL_ORDEM_2026_11`, a KB e o passo a passo apontando a branch local da fila, e `elenxo_isolado: true`.
Nenhuma linha de `ops/` nem da bancada mudou; o recarimbo cobre isso.

## NÃO-VERIFICADO

- Acoplamento entre famílias por variável global, caminho fixo de sandbox ou fixture compartilhada: o juiz
  segue só função aninhada e citação de caminho. A rede é a bancada completa no push ao main, com alarme e revert.

- Nenhum merge real passou pelo caminho novo: a prova é o sandbox da bancada mais o replay do juiz sobre
  commits reais.
