---
branch: docs/decide-seals-1224
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: pendente
reviewed_head: a64f96b19b7acf21b9ad5186975aa59308fa9471
findings_total: 6
findings_real: 6
findings_blocking: 2
tokens: pendente
duration_min: pendente
findings_fixed: 6
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "um refutador isolado, em uma leitura: REPROVADO, 2 bloqueantes"
nota: "a leitura foi no a64f96b1; as curas vieram depois e ainda não foram relidas. tokens e duration_min esperam o número do core"
---

# Passada adversarial: `docs/decide-seals-1224`

## O que muda

Entram no grafo decisões do maestro de 24/12, a medida da volta do recado pelo 3D e o endereço público do Nango. A KB de identidade larga
contagens velhas, e a KB dos canais deixa de dizer que a volta do recado não foi medida. Só documentos e grafos; nenhum código.

## Achados

1ª leitura, no `a64f96b1`, **REPROVADO**. Os dois que bloqueiam:
- `D_MESSAGE_SAVE_BY_AI_CODE_WRITES_1224` punha na voz do maestro o que era desenho do core. Curado: o rótulo traz só o que ele escolheu,
  com as falas literais e a hora, e o desenho foi para a narrativa, dito como do core;
- faltava a escolha das 13:24 UTC, «Pedir um clique só neles», que muda o envio de código com o isolamento ligado. Curado: nó
  `D_CHAT_HUB_ONE_CLICK_OUTSIDE_ISOLATION_1224`, com `CONSTRAINS` para o antigo, que segue `done`.

Os quatro que não bloqueiam, todos curados:
- o nome do salão foi decidido na sessão da fábrica, e o nó dizia que foi no comando de decisão do core;
- o limite do recado do 3D depois de recarregar era de 24/12, e o KG-645 já o mudou;
- os nós do Nango citavam caminhos internos de um repositório privado;
- o nó do endereço público não separava a autorização do maestro do desenho da rota e do filtro.

## Mutantes

Não se aplica: a mudança não tem código. O que julga os grafos é o radar, o contrato e o `kg-gate-ci`.

## Limites declarados

- O retorno do Google pelo endereço público não foi provado (`Q_NANGO_GOOGLE_RETURN_UNPROVEN_1225`, aberta).
- O vhost instalado no Caddy não foi lido, por falta de permissão. Leu-se o versionado, e mediram-se de fora os códigos HTTP.
- Que o isolamento do chat está desligado é informação do core, não medida nesta passada.
- O destino do ajudante de acesso mínimo não foi perguntado ao maestro.
