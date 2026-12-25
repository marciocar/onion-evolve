---
branch: feat/kg-vps-572-pulse-writes-pr-census
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 8db25e05c756c7bb985722520f1e5198c1aa4ff0dffd2de0a6e50cf5f185707c
reviewed_code_sha256: a17201e2359fb0e36f298dfbeb886265557cb7fc61982a57272f903e273fbf2f
reviewed_head: f661dc5ff0e7c44fa06ddb953aff01a16263adf4
findings_total: 10
findings_real: 10
findings_blocking: 1
tokens: 421325
duration_min: 14
findings_fixed: 8
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em três leituras: o censo na batida (REPROVADO, 1 bloqueante), as curas (APROVADO) e o rebase com a linha de cabeçalho (APROVADO)"
nota: "as leituras foram no 00ff3a96, no c172b12e e no f661dc5f, este já sobre a 453360b3"
---

# Passada adversarial: `feat/kg-vps-572-pulse-writes-pr-census`

## O que muda

O relógio de 10 min da batuta passa a gravar também o censo de PRs que a mesa do maestro no 3D lê, com `--pr-census` junto do
`--snapshot`. Os repositórios de fora vêm de uma lista local, um `dono/nome` por linha. Tetos: 60 s somados de `gh` e 180 s do censo.
Medida parcial sai como parcial, e a falha não troca o censo bom. A unit só muda quando o maestro roda o `install --apply`.

## Achados

1ª leitura, no `00ff3a96`, **REPROVADO**. O que bloqueia:
- o teto de `gh` que o próprio pulso passa saía como «override ativo» em toda batida. Curado: ele saiu da lista de overrides, com caso
  em ambiente limpo, e o cabeçalho diz a exceção.

Curados sem bloquear: lista ausente sem motivo na linha; repositório que falhou sem nome; `install` com medidor que não conhece a flag;
o próprio repositório na lista derrubando o resto; cinco mutantes vivos; e censo velho podendo cobrir um mais novo.

2ª leitura, no `c172b12e`, **APROVADO**: os sete curados e três novos, nenhum bloqueante. O do cabeçalho foi curado; os outros dois
estão nos limites.

## Mutantes

Os casos `pc1` a `pc18`, `tm1`, `tm3` e `tm4` têm mutante, e os cinco que o leitor achou vivos na 1ª leitura morrem na 2ª.

## Limites declarados

- «mantido» sai como `ok` mesmo se o arquivo mais novo que ficou for parcial, por exemplo escrito à mão. Dura até a gravação seguinte.
- O `install` não avisa quando a lista só tem o próprio repositório; a batida avisa.
- Um repositório de fora sempre lento estoura o teto toda vez: o censo bom fica, e a mesa o dá por velho em 25 min.
- NÃO MEDIDO: disco cheio, o tempo real do `gh` contra os 60 s e a unit no systemd, que só o `install --apply` do maestro põe no ar.
