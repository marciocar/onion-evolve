---
branch: fix/kg-306-alarm-sources
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: a9847dbfcee4ec7adcb2d7d0914055c6fd4a0c127ed8f2b4fad1558a5d4ac22d
reviewed_code_sha256: 9153128dea7478402c6278b99663e6e4e71a7beeb0365d9cdf6dcb2a75c9dd9f
reviewed_head: 1c6c0a1263b0ceb4221c53acdb0d4001e48a2edc
findings_total: 2
findings_real: 2
findings_blocking: 1
tokens: 121669
duration_min: 1
findings_fixed: 2
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado, uma leitura"
nota: "a cura muda só duas frases, conferidas pela sessão principal; a lista lida pelo refutador é a mesma"
---

# Passada adversarial: `fix/kg-306-alarm-sources`

## O que muda

A lista de alarmes que a batida espera perde o `rerank-p95`, que acusava em toda batida sem tráfego para medir (decisão do maestro de
2026-12-22), e ganha `hub-dm-watch`, `second-brain-capture` e `whatsapp-intake`.

## Achados

1. (bloqueante, curado) O cabeçalho dizia que a lista é a mesma do painel da vps-ops. Lá só há `offsite-vaultwarden`. A frase agora diz que
   o painel tem a lista dele, e o PR foi pedido à vps-ops.
2. (curado) O texto dava 22/12 como a data em que o rerank saiu; essa é a data da decisão, e a lista muda neste PR.

O refutador extraiu a função do leitor: devolve exatamente as quatro fontes e ignora os comentários.

## Mutantes

Nenhum: muda dado e prosa, não código. A família `baton_pulse` cobre o leitor.

## Limites declarados

- O `whatsapp-intake` sai «sem sucesso registrado» até a onion-messaging instalar o alarme (SAC-1438).
- A captura do Second Brain roda uma vez por dia: um atraso de mais de 2 h já a faz passar das 26 h do homem-morto.
- Não medido: a cadência do `hub-dm-watch` e do `offsite-vaultwarden`.
