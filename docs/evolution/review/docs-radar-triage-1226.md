---
branch: docs/radar-triage-1226
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: 1ade09fa3987cf169c7f6b5255af39ad29adedfae09cc600784d5ad0e6b974b5
reviewed_code_sha256: 780eafbdac0af709f1182cceea522de1b29325d8eaa14b4155e7ec9e8dfb52fc
reviewed_head: c03762233301a636469e44eaaf049aa6cc6eefcc
findings_total: 24
findings_real: 24
findings_blocking: 7
tokens: 777197
duration_min: 29
findings_fixed: 18
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, quatro leituras: as duas primeiras reprovaram, as duas últimas aprovaram"
nota: "leituras no 3d99d463, no be5f62d6, no 2bbbca21 e no c0376223"
---

# Passada adversarial: `docs/radar-triage-1226`

## O que muda

Seis rodadas do radar de mundo (E1, E2, E4, E5, E6 e E7) com data de 2026-12-26, oito perguntas antigas fechadas com a razão, seis itens emergentes no
registro do Arquiteto, datas de revisão novas e as etapas 4 e 5 do mapa dos mundos. Só documento e grafo.

## Achados

1ª leitura, no `3d99d463`, **REPROVADO**: 13 achados, 6 bloqueantes. Os que mudavam a conclusão:
- duas perguntas fechadas com resposta de outra pergunta. Curado: reabertas.
- E2 dizia que a pesquisa não mexe em pesos; dois dos trabalhos mexem. E7 chamava o Fable de degrau barato. E2 dava por não lido um post já lido.
- E4 dizia que a compra da Zenity pela F5 valida o gate determinístico; o comunicado opõe a empresa a regras fixas.

2ª leitura, no `be5f62d6`, **REPROVADO**: a conclusão antiga do E4 sobrava em três pontos, e quatro ajustes de texto. Curado, com a aresta removida.

3ª leitura, no `2bbbca21`, **APROVADO**: os cinco caíram, e três sobras de redação no E4 ficaram nos limites.

4ª leitura, no `c0376223`, **APROVADO**: a reescrita de forma (códigos por extenso, rótulos no tamanho do contrato) não perdeu fato nem ressalva.

## Mutantes

Não se aplica: nenhuma linha de código. Os grafos tocados passam no contrato e no radar (rc 0).

## Limites declarados

- A carta do Duolingo na SEC deu erro 403 ao leitor; os números batem só pelo resumo de busca que cita o documento.
- As leituras web passaram por um modelo que resume, e os trabalhos acadêmicos foram lidos só pelo resumo.
- Rodadas de capital por trackers, preços secundários do E7 e as contagens do mapa dos mundos não foram reconferidas pelo leitor.
- Cinco revisões seguem vencidas no registro: cedar, conductor, anarlog, chatgpt-intelligent-ui e taco.
- O id `C_CAPITAL_REFORCA_GATE_DETERMINISTICO_20261226` guarda a redação antiga; a conclusão atual é a do rótulo: o bloqueio antes da ação, não a regra fixa.
- No texto do E4, a fonte ainda diz «frase do gate determinístico», e «supera a baseline» vale só para a Zenity.
- Em `C_DISTINCAO_GOVERNANCA_VS_MEMORIA_SOBREVIVE_20261226`, o trecho entre aspas diz «neste eixo» onde a baseline diz «no E1»: sentido igual, letra diferente.
- A empresa F5 aparece como «f5.com», porque o código curto colide com as fases da casa; o nome está em `verified_against` e na fonte.
- O nó da auto-melhoria governada diz duas vezes que não há mecanismo a absorver.
