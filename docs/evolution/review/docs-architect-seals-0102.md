---
branch: docs/architect-seals-0102
pr: pendente
date: 2027-01-02
reviewed_diff_sha256: fb1f73f0d9f8eaf11cc593dfa2ba3341e394b2e7d31031e93ccedbf4f16f041b
reviewed_code_sha256: f89208f165705a824a364e925189f5b6da3f159b576c04722efb747d708d1ada
reviewed_head: 340aad394a96b6a12c9a6997f3a9918ab031a1c3
findings_total: 8
findings_real: 8
findings_blocking: 3
tokens: 0
duration_min: 0
findings_fixed: 7
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "leitor isolado que não escreveu os textos, em duas leituras"
nota: "tokens e duration_min = 0: não medidos. A 1ª leitura cobriu o ramo inteiro; a 2ª, só as curas."
---

# Passada adversarial: `docs/architect-seals-0102`

## O que muda

Grava nos grafos as decisões do maestro de 2026-12-26 que estavam só num ramo local (Cedar guardado, Taco rejeitado, as
dos vários cérebros e mais quatro), dá data nova a três dissecações vencidas e tira o Cedar do registro do Arquiteto.
Só documento e grafo. Card SAC-1651.

## Achados

Três bloqueantes, todos curados:

1. A revisita da Intelligent UI dizia que o gatilho não disparou. Disparou: a v0.8.9 do LibreChat, de 2026-11-17, traz o
   MCP Apps. Conferido na API do GitHub; o nó diz que falta decidir o piloto.
2. O histórico do ramo guardava uma redação anterior, mais detalhada do que convém a um repo público. O ramo foi refeito
   num commit único sobre a main.
3. Quatro rótulos atribuíam ao maestro mais do que a opção escolhida. Um detalhe estava na descrição da opção e agora é
   citado; os outros três viraram proposta do core na narrativa.

Quatro menores, curados: o rótulo do Cedar ainda dizia «proposto»; a data vencida do Taco não dizia que o estudo encerrou;
uma guarda já construída saía como «a construir»; e a data da síntese da Intelligent UI divergia da do grafo.

## Mutantes

Não se aplica: nenhuma linha de código. Radar e contrato com rc 0 nos oito grafos.

## Limites declarados

- limite: das perguntas antigas do radar, só se fecham as que têm resposta medida. A da cláusula de só leitura do
  kg-freshness vinha como respondida, mas a cláusula é anterior à pergunta; segue aberta.
- limite: a versão do LibreChat que o brain roda hoje não foi medida.
- limite: em `D_SECOND_BRAIN_KEEP_ALL_1226`, «a importância decide onde aparece» vem do plano, não da opção citada (2ª leitura).
- limite: o leitor não viu a conversa de 26/12; a descrição da opção citada em `D_COMPANY_TO_PERSON_COPY_1226` vale pelo autor.
