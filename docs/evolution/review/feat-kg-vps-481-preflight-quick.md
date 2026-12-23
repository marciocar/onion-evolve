---
branch: feat/kg-vps-481-preflight-quick
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: 9155e28a33cebb4de3df017d0c2ea5508c0633ebd064f5f9e368dc94410269d1
reviewed_code_sha256: 35ac4c68cb679afd7f8f79a53773497ad24c4ab841d5e7dca94e9b204215c4cc
reviewed_head: b0cddb28b387cff527182de8891af1c85364eb3a
findings_total: 19
findings_real: 18
findings_blocking: 3
tokens: 185821
duration_min: 11
findings_fixed: 12
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado no notebook, só leitura, cinco leituras; a última, sobre o b0cddb28, aprovou"
nota: "11,4 minutos medidos, arredondados; o commit deste PR é o b0cddb28 rebaseado: mesmo código, e só a projeção testing-inventory.md foi regenerada"
---

# Passada adversarial: `feat/kg-vps-481-preflight-quick`

## O que muda

- `bash ops/testing/preflight-run.sh --quick`: contrato (só com grafo no diff), lint e as famílias baratas que vigiam a
  bancada, parando no primeiro vermelho. Tem marcador próprio e nunca vale como pré-voo.
- Nada passa a exigir este verde aqui; a recusa é o KG-vps-487.

## Achados

Bloqueantes, os três curados com caso e mutante:

| Achado | Cura |
|---|---|
| Consertar durante a rodada gravava o verde na árvore ruim | O verde só vale para a árvore do início |
| Nenhum teste pegava cache valendo para outra árvore | Caso e mutante próprios |
| O «PARCIAL» sumia na segunda rodada, pelo cache | O cache guarda e repete o aviso |

Dos 15 reais que não bloqueiam, 9 foram curados, 4 estão declarados no cabeçalho do script e 2 seguem abertos, abaixo.

## Mutantes

25, todos reprovados pela bancada.

## Limites declarados

- Duas rodadas simultâneas na mesma worktree podem sair rc 2 com a causa errada. Erra para o lado seguro.
- O comentário do teto 52 da `selector_per_file` diz «leitora legítima», e não é: o `preflight-run.sh` só nomeia o caminho
  do resíduo, e a família entra pelo fecho derivado. O revisor confirmou que subir o teto não afrouxa a guarda, porque a
  seleção dá 52, sem folga. O comentário se corrige no KG-vps-485, para não mudar o código que ele leu.
- Família sem tempo na tabela não roda e sai nomeada em «VERDE PARCIAL»; família cara fica fora e sai nomeada.
- Arquivo não rastreado não entra na conta, e edição feita e desfeita no meio da rodada não é vista.
