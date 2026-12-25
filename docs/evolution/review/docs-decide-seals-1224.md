---
branch: docs/decide-seals-1224
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 00c7dd76570043e613225c130c1556699a68805424038b34938f7797e6b0cf1b
reviewed_code_sha256: 7e3a26eb0b2a5c0e1a3b39f4569b3d9f2fb403dc4c3b70bced5f1d2dbb95a49e
reviewed_head: ad8b8b5219ae4dd6deab08e70243ae33731ca87e
findings_total: 8
findings_real: 8
findings_blocking: 3
tokens: 319501
duration_min: 12
findings_fixed: 8
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em três leituras: os selos (REPROVADO, 2 bloqueantes), as curas (REPROVADO, 1 bloqueante) e a cura final (APROVADO)"
nota: "as leituras foram no a64f96b1, no 7c4e9109 e no ad8b8b52, todos sobre a 3f88cce7"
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
  `D_CHAT_HUB_ONE_CLICK_OUTSIDE_ISOLATION_1224`, ligado ao antigo.

Os quatro que não bloqueiam, todos curados:
- o nome do salão foi decidido na sessão da fábrica, e o nó dizia que foi no comando de decisão do core;
- o limite do recado do 3D depois de recarregar era de 24/12, e o KG-645 já o mudou;
- os nós do Nango citavam caminhos internos de um repositório privado;
- o nó do endereço público não separava a autorização do maestro do desenho da rota e do filtro.

2ª leitura, no `7c4e9109`, **REPROVADO** por uma relação invertida: o nó novo dizia que o antigo valia com o isolamento desligado, e o rótulo
do antigo só fala de quando ele entrar. Curado: `SUPERSEDES`, com o antigo em `superseded`. Saiu também do grafo o estado atual do
isolamento, que não precisa ser público.

3ª leitura, dessa cura: APROVADO.

`confirmed` de maior impacto relidos, e o PR não contradiz nenhum: `Q_STORY_THEME` (a história segue «Oficina das Camadas»), `E_WORLD_HUB`
(um mundo só, uma área por máquina) e `E_SRC_MONITOR_MAP` (este PR não trata do monitor central).

## Mutantes

Não se aplica: a mudança não tem código. O que julga os grafos é o radar, o contrato e o `kg-gate-ci`.

## Limites declarados

- O retorno do Google pelo endereço público não foi provado (`Q_NANGO_GOOGLE_RETURN_UNPROVEN_1225`, aberta).
- O vhost instalado no Caddy não foi lido, por falta de permissão. Leu-se o versionado, e mediram-se de fora os códigos HTTP.
- O destino do ajudante de acesso mínimo não foi perguntado ao maestro.
