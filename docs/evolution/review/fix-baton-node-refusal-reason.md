---
branch: fix/baton-node-refusal-reason
pr: pendente
date: 2026-12-30
reviewed_diff_sha256: 73a3026b12cba6c3b51aeb095cee57b84d090b5328f21af5fdde20853bf20b3d
reviewed_code_sha256: f1a45c336f2d24972c4466fa67872d61bdfdf77256a95b4fd836e5d96e1d0683
reviewed_head: bf8601979e356e7cdf63b527e093a90855356b7a
findings_total: 7
findings_real: 7
findings_blocking: 0
tokens: 0
duration_min: 5
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "leitora isolada, com mandato de refutar"
nota: "tokens: 0 = não medido. duration_min é aproximado."
---

# Passada adversarial: `fix/baton-node-refusal-reason`

## O que muda

Toda recusa com prazo pede o motivo escrito, seja card ou nó do grafo. A cobrança não olha mais a forma do id nem depende do ID_OK; a forma só escolhe a frase que orienta.

## Rodada 1 (bf8601979): APROVADO, 7 achados não bloqueantes

A leitora testou 23 ids com o `--refuse` real: os 17 que ele grava barram sem comentário e passam com o id citado. Em 252 combinações contra a main, nenhuma ficou mais frouxa e 37 ficaram mais rígidas, todas com nó recusado. Os sete achados estão nos limites.

## Mutantes

A família `baton_stop_guard` rodou inteira na bf8601979: 188 passaram, 0 falharam. A bancada independente da casa que achou o caso também rodou: nenhum caso mais frouxo que a versão em uso lá.

## Limites declarados

- Recusa com o prazo já vencido no mesmo turno não se cobra. Já era assim.
- Prompt novo no meio do turno zera a conta do que foi recusado antes dele. Já era assim.
- O `--refuse` ainda sugere comentar no próprio id quando ele é nó; a mensagem do fim do turno dá a forma certa.
- Nó sem «_», ou terminado em -<número>, recebe a frase de card. Citar o id em outro card resolve.
- O id tem de estar escrito no próprio comando do comentário.
- O id citado só no `--reason` conta, se o mesmo comando comenta outro card. Já era assim.
- O teste do ID_OK em `_is_node` só age em registro editado à mão, porque o `--refuse` já nega o que ele pega.
