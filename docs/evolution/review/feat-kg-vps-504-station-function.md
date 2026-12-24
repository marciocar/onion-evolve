---
branch: feat/kg-vps-504-station-function
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: pendente
reviewed_head: 17c4f1acbd6ad857b35f08e18cc18f2a8ed19961
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 0
duration_min: 2
findings_fixed: 1
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado, agente novo, só leitura, numa cópia própria"
nota: "tokens não medidos; o commit depois do head lido só toca duas KBs, com as curas pedidas por esta leitura; a bancada oficial rodou no notebook: scene 324, scene_tour 13, scene_sources 39, 0 falhas, 0 pulados"
---

# Passada adversarial: `feat/kg-vps-504-station-function`

## O que muda

- A cena declara a função da estação (`function`, um slug opcional), e a descoberta a recebe do mapa
  `discover.functions`, do repo para o slug. Fora do mapa, a estação sai sem o campo.
- O servidor a entrega no `/api/scene` e no `/api/state`. Cena sem função sai idêntica: 600 saídas comparadas.

## Achados

Nenhum bloqueia. Curado: o guia de autoria não listava o campo. Os outros três estão abaixo.

## Mutantes

10, em 7 casos, todos reprovados pela bancada.

## Limites declarados

- O lint confere o slug, não a chave do mapa: chave que o YAML lê como número, booleano ou nulo, ou repo digitado
  errado, sai sem função e sem aviso.
- O descarte do campo no tour vem da lista de permissão genérica; não há mutante próprio dele.
- A cena oficial de cada máquina só declara as funções depois deste merge, porque o contrato anterior recusa o campo.
