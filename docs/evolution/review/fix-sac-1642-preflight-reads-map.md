---
branch: fix/sac-1642-preflight-reads-map
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 2008e0a2dc7d06c053bc8004ce9f997434c4c713c9ad01033a211d4328ce032b
reviewed_code_sha256: c6a32acc7ccd44a1ef166e58d2611ecbc1fd690bcf2a4cd463030ed482635533
reviewed_head: 2ed2f4d7ee21f0a32b2f66ba0c2ff2e5d6d2d121
findings_total: 11
findings_real: 11
findings_blocking: 1
tokens: 467043
duration_min: 17
findings_fixed: 5
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "refutador isolado, duas leituras (a inteira e a do delta da cura)"
nota: "a 2ª leitura, só do delta, aprovou sem bloqueante"
---

# Passada adversarial: `fix/sac-1642-preflight-reads-map`

## O que muda

O pré-voo escolhia só as famílias cujo corpo mudou na bancada. Agora soma as que leem, por referência forte no `--map`, um arquivo mudado,
até um teto de 600 s. As que passam do teto saem nomeadas no veredito, no carimbo, no cache, no `--quick` e no recibo entre máquinas.

## Medida em três PRs reais

| PR | Famílias a mais | Soma na tabela |
|---|---|---|
| #2009 | 10, com a `scene` | 265 s |
| #2013 | 3 | 92 s |
| #2014 | 2 | 148 s |

Em 60 merges recentes a mediana é 208 s e 45 cabem inteiros. É a tabela de tempos, não cronômetro nesta máquina.

## Achados

1. (bloqueante, curado) O recibo entre máquinas perdia os nomes cortados, e o verde parcial chegava como completo.
2. (curado) O `--quick` dizia «VERDE» sem citar o corte.
3. (curado) Tempo não numérico na tabela contava 0 s e furava o teto.
4. (curado) Arquivo com aspas no nome sumia calado.
5. (curado) O caso r5 usava um seletor de mentira.

Os outros seis viraram limites.

## Mutantes

Seis na primeira entrega e, na cura, dez no recibo, três no `--quick` e um para cada caso novo; o segundo leitor conferiu três à mão.

## Limites declarados

- O pulo pelo carimbo repete o corte da linha antiga, não o calculado agora. Nenhum caminho real foi achado: as leitoras de carimbo somam 21 s.
- Com o hash refeito à mão, um recibo sem o campo `over` ou com `over` só de vírgula é aceito. É forja, que o recibo já declara não cobrir.
- Máquina com o import antigo aceita o recibo novo sem nomear as cortadas, até se atualizar.
- As últimas linhas do `pr-finalize` dizem «verde» sem os nomes, que saem logo antes.
- O `--quick` ficou mais caro: 22,5 s na mediana e até 532 s de soma serial em 60 PRs.
- Mudar o `lint-artifacts.sh` puxa 58 famílias, cerca de 3 h: quase todas ficam fora do teto, nomeadas.
- Família sem tempo na tabela conta 60 s; a `task_manager_quota_fallback` leva bem mais.
- Os blocos da porta mini e da superfície das regras, no mesmo helper, ainda leem o diff sem `-z`.
- Não medido: recibo entre duas máquinas de verdade.
