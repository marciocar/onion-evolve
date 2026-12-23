---
branch: docs/worlds-map-1222
pr: 1975
date: 2026-12-23
reviewed_diff_sha256: 5d96964d0595b8082a128309a858d61275482eee764c1d4a2c97ee81a714267f
reviewed_code_sha256: 95af1d7f9e1a4b47b23ff4e61ee035e4c01353fc3519f53011073e923b2e37cc
reviewed_head: 4f544e61377830e9700656120f12df3342f56e45
findings_total: 15
findings_real: 15
findings_blocking: 6
tokens: 252958
duration_min: 16
findings_fixed: 8
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "refutador isolado (opus), só leitura, quatro leituras: o diff inteiro e três deltas"
nota: "tokens somados do transcrito sem cache lido, medidos antes da 4ª leitura; 15 achados são 14 defeitos distintos, porque um da 2ª passada era resto do 1º"
---

# Passada adversarial: `docs/worlds-map-1222`

## O que muda

- Grafo novo `docs/onion/graph/onion-worlds-map-2026-12.kg.yaml`: o mapa dos mundos 3D, com o plano S0 a S10.
- Selos do maestro de 22 e 23/12, inclusive os da branch `docs/decide-seals-1222`, no grafo do contrato do chat e no
  da dissecação do kit.
- Projeções regeneradas: `docs/backlog.md` e `docs/onion/kg-read-index.tsv`.

## Achados

Bloqueantes, todos curados:

1. Nove nós citavam endereço, commit e caminho de repositório privado. Viraram `private-cite`.
2. O veredito antigo do kit seguia vigente ao lado do novo. A aresta virou `SUPERSEDES`.
3. `D_STORY_POSTS_ARE_SESSIONS` dava por decidida uma expansão que o maestro só disse ser possível.
4. O status `superseded` no veredito reprovava o `dissect-object-check`. Voltou a `done`, com a superação no rótulo.
5. Sete rótulos ainda citavam id, caminho ou commit de repositório privado. Saíram.
6. O rótulo novo do veredito passava do teto de 280 caracteres e reprovava o `kg-gate-ci`. Ficou com 229.

Não bloqueantes curados: as decisões da história não orientavam a fatia S3 (entraram quatro arestas), e a
`SYNTHESIS.md` da dissecação dava o veredito antigo como vigente.

## Mutantes

Não se aplica: nenhum código muda.

## Limites declarados

- O commit antigo com os endereços privados segue acessível no histórico do PR. A main recebe o PR por squash, para
  não o carregar; pedir a remoção ao GitHub é decisão do maestro.
- O mapa ainda nomeia uma rota, dois contratos e dois números de PR de repositórios privados, sem commit nem caminho.
- Alguns `locator` resumem a pergunta feita ao maestro em vez de citá-la literalmente.
- `Q_KIT_LICENSE` segue aberta: a licença não declarada é um fato, mesmo com a decisão de uso tomada.
- `S8_CONTROL_ROOM` não depende de `S1_VPS_PULSE`; o critério dela cobre a falta com «não medido».
- Três nós de cards já concluídos seguem `open`, e `Q_PUBLIC_PRIVACY` está sem dona.
- O id e o título do documento privado do maestro aparecem no mapa; o id sozinho não dá acesso.
- A guarda da REGRA 121 (grafo novo ou tocado não cita repositório não conferível por terceiro) não vê id, caminho
  nem commit em prosa, e o checador da dissecação recusa veredito superado: card KG-vps-427.
