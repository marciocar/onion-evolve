---
branch: fix/bench-model-guard-contract
pr: pendente
date: 2026-12-23
reviewed_diff_sha256: 7c15dff0d738cd87f016b3fa9e91ae387814fe497e45f5a4e480cb349ef4bd72
reviewed_code_sha256: ee73e63b77c90d28c5865bd17b21c1066c63a7a6a0330bbf6b24172c7a03cd4b
reviewed_head: f4f5d8ecbe0daec5efc5105b5f5988b0f0f51275
findings_total: 2
findings_real: 2
findings_blocking: 0
tokens: 0
duration_min: 30
findings_fixed: 0
verdict: APPROVED
elenxo: true
reviewer: subagente isolado (model-guard-refuter), só leitura sobre cópias
nota: "tokens 0 = não medido"
---

# Passada adversarial: `fix/bench-model-guard-contract`

## O que muda

A guarda de modelo passou a liberar, registrar e avisar (KG-365), e três famílias da bancada seguiam esperando o veto.

- `hooks_python_isolated` mede «rc:registro», a linha que a guarda grava.
- `model_ladder` cobra a linha inteira do registro e o motivo do aviso.
- `veto_onfailure` compara os 14 vetos pelo nome. O caso novo (c2) prova que uma cópia que volte a vetar sem `block` é
  acusada pela REGRA 101 (veto por exit 2 declara onFailure: block).
- Os casos deixam de gravar na pasta de estado real de quem roda.

## Achados

| Família | main | branch |
|---|---|---|
| `model_ladder` | 5 ✓, 2 ✗ | 7 ✓ |
| `hooks_python_isolated` | 154 ✓, 6 ✗ | 160 ✓ |
| `veto_onfailure` | 13 ✓, 1 ✗ | 15 ✓ |
| `premodelswitch_guard` | não rodada | 29 ✓ |

- Nenhum caso passa vazio: registro ausente é diferente do esperado, e hook ausente reprova os 9 casos.
- A lista dos 14 bate com o `settings.json`, e a guarda não tem `exit 2` em código.
- Com a pasta pessoal vazia, a branch não deixa arquivo; a main deixava três.
- Nenhuma asserção foi afrouxada sem equivalente. Nenhum defeito na guarda.
- Guarda do commit no notebook: 3063 ✓, 0 ✗, em 1076 s.

## Mutantes

18 feitos à mão, 18 mortos: 14 no hook, por sonda que executa os trechos literais da bancada, e 4 na lista de vetos,
pelo lint real. Os do hook não rodaram pela família inteira, porque a fila de carga estourou o tempo.

## Limites declarados

1. O `-I` da guarda de modelo é provado por 2 casos com módulo sombra e 1 mutante; os outros 3 casos cobrem outros
   modos de falha.
2. Rodadas da bancada desde o KG-365 podem ter deixado pendência falsa de modelo na pasta de estado de quem as rodou.
   Conferidas as duas máquinas: a VPS está limpa, e o notebook foi limpo. Nenhum card falso foi aberto.
