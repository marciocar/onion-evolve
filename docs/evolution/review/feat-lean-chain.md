---
branch: feat/lean-chain
pr: pendente
date: 2026-12-30
reviewed_diff_sha256: 8dc7e66bcac09cbeeba5eee98a79409bd1f7877323e5a867dc7969ad5e513a4d
reviewed_code_sha256: 71ef2f75391b6adcd5079cfae7d2355846e88168fed8b42ce445e6f9c699a361
reviewed_head: 0af2568fb1643ab4b906fbf2f6612d9c0c83360c
findings_total: 15
findings_real: 15
findings_blocking: 5
tokens: 690000
duration_min: 22
findings_fixed: 11
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: leitor isolado, em outra máquina, só leitura
nota: "três leituras: a 4656dd16 reprovou (5 bloqueantes e 4 menores; cerca de 275 mil tokens, 9 min); a f6004cca foi aprovada (2 menores; cerca de 325 mil, 10min37s); o delta até a 0af2568f foi aprovado (4 menores; cerca de 90 mil, 2min25s), informados pelo leitor"
---

# Passada adversarial: `feat/lean-chain`

## O que muda

- **Ciclo de quatro etapas no core:** card com critério, trabalho, leitura independente e PR. O completo fica para os caminhos de `ops/cycle-full-paths.txt`. Sem esse arquivo, como nas casas, nada muda.
- **Merge com a conta do GitHub travada:** o pré-voo local carimbado substitui o CI só quando nenhum check rodou por causa da conta. Check que reprovou de verdade continua barrando.
- **Núcleo:** a frase do maestro no fim do princípio 7.

Decisões do maestro em 30/12/2026: «1A 2A, frase ok» e «Vale a de 29/11».

## Achados

Os cinco bloqueantes da primeira leitura estavam no merge com a conta travada e foram curados:

- Os arquivos que julgam o PR têm de ser os da ponta da `main`, e não os do próprio PR.
- Pré-voo parcial não serve.
- Todo check exigido pela regra da `main` tem de existir no head.
- A worktree do ramo tem de estar limpa, no head, e passar no lint.
- As anotações dos checks são lidas até a última página.

Dos menores, seis foram curados: o pré-voo e o lint usam o Python da casa com as versões fixadas, a telemetria dos ganchos não conta como sujeira, três caminhos entraram no ciclo completo, e as recusas dizem por onde seguir.

## Mutantes

As condições do merge têm caso e mutante, e todos os mutantes morrem. Faltam casos para a lista de versões fixadas ausente ou vazia e para o ambiente Python ausente (KG-vps-973). A bancada completa deu 15429 casos verdes na árvore `c909b60f0`, sem família de fora.

## Limites declarados

- Quatro pontos menores do último delta ficaram para o KG-vps-973: a recusa por versão dizer a cura, casos a mais na bancada, o ambiente herdado do lint e a versão do próprio Python.
- O caminho real, com o GitHub vivo, não foi exercitado pelo leitor.
- Depois de 20 PRs, a medição da cadeia se repete, e o ciclo volta atrás se passar mais defeito.
