---
branch: feat/kg-vps-504-station-function
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: ea9500d63d3c173ffcb5d42bc5f94845f29360433b956b0d33450ecbc3bb87cd
reviewed_code_sha256: 3113591b4f4b839a9b4d1467143a3d2c3b9bb67d244e88f3305b0bb048ec7f10
reviewed_head: a4360740f90a90bd0be425d5fdeeb6650714a746
findings_total: 7
findings_real: 7
findings_blocking: 1
tokens: 0
duration_min: 5
findings_fixed: 3
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "dois refutadores isolados, agentes novos, só leitura, em cópias próprias; o segundo leu a mudança inteira até o head e releu a correção"
nota: "tokens não medidos; a bancada oficial rodou no notebook sobre o mesmo código: scene 324, scene_tour 13, scene_sources 39, 0 falhas, 0 pulados; depois dela só mudaram textos"
---

# Passada adversarial: `feat/kg-vps-504-station-function`

## O que muda

- A cena declara a função da estação (`function`, um slug opcional), e a descoberta a recebe do mapa
  `discover.functions`, do repo para o slug. Fora do mapa, a estação sai sem o campo.
- O servidor a entrega no `/api/scene` e no `/api/state`. Cena sem função sai idêntica: 600 saídas comparadas.

## Achados

- **Primeira leitura (17c4f1ac):** 4 achados, nenhum bloqueante. Curado: o guia de autoria não listava o campo. Os outros
  três estão nos limites.
- **Segunda leitura (5627693d):** REPROVOU. Bloqueante, curado: o guia dizia que o visor escolhe o objeto pela função, e
  nenhum visor daqui lê o campo. Curado também: o limite da chave não citava a data. O terceiro está nos limites.
- **Releitura da correção (a4360740):** aprovada para a mudança inteira.

## Mutantes

10, em 7 casos, todos reprovados pela bancada.

## Limites declarados

- O lint confere o slug, não a chave do mapa: chave que o YAML não lê como texto (número, booleano, nulo ou
  data), ou repo digitado errado, sai sem função e sem aviso.
- O descarte do campo no tour vem da lista de permissão genérica; não há mutante próprio dele.
- A cena oficial de cada máquina só declara as funções depois deste merge, porque o contrato anterior recusa o campo.
- O guia ainda omite `discover` na lista de campos do topo; a omissão é anterior, e agora há um link para a seção.
