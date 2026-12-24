---
branch: fix/remeasure-named-failure
pr: pendente
date: 2026-12-24
reviewed_diff_sha256: 6e5bed572f943839483eaff7067d9ca9493ad9200c56fb2cd538766ec2e80121
reviewed_code_sha256: 901a86c39b3cdcce23c7b5c0ab22250edd79e418ad1100dffecb1a137f8ebb88
reviewed_head: 686b7290c2af57defaa88206b05ae150f96ba571
findings_total: 10
findings_real: 10
findings_blocking: 4
tokens: 156256
duration_min: 8
findings_fixed: 8
verdict: REJECTED_AND_FIXED
elenxo: true
reviewer: "agente isolado (opus), três leituras do mesmo ramo: a5c3d4e2 reprovado, 21af358f reprovado, 686b7290 aprovado"
nota: "duas famílias (remeasure_contract e selftest_lanes) deram 41/0/0 na 1ª versão, com o vendor 4.82.0 e com o da candidata cbd1d7b2 da kg-ssot; na versão final, as famílias rodam na bancada completa do lote"
---

# Passada adversarial: `fix/remeasure-named-failure`

## O que muda

- O aviso de aborto da bancada (`_bench_abort_guard`) diz a família e o último comando visto pelo shell.
- O alvo de brinquedo da família `remeasure_contract` sai carimbado como lançado, para que um vendor de bancada da
  kg-ssot (carimbo «unreleased») possa ser medido. O caso `(l-bancada)` prova a recusa e a cura.
- A recusa do `kg_gate.py --update` reprova o caso `(l)` com nome, em vez de abortar a bancada.

## Achados

| # | Achado | Classe | Desfecho |
|---|---|---|---|
| 1 | o aviso culpava um comando inocente quando quem falhava era um subshell | bloqueia | curado: o texto diz «último comando visto» e avisa do subshell |
| 2 | a causa escrita no comentário e no commit era falsa | bloqueia | curado: quem aborta é o rc do `--update` |
| 3 | o caso `(i)` prometia provar o comando e só provava a família | bloqueia | curado: exige `exit 3` na linha inteira |
| 4 | o `(l-bancada)` seguia verde sem a cura | não bloqueia | curado: usa o mesmo `_rc_target` dos outros casos |
| 5 | qualquer rc 1 servia de recusa | não bloqueia | atenuado e declarado abaixo |
| 6 | o corte na 1ª linha perdia o comando de várias linhas | não bloqueia | curado: a quebra vira espaço |
| 7 | a mensagem do commit dizia curar os seis, e não curava | bloqueia | curado: frase retirada |
| 8 | o `(l-bancada)` não provava que o carimbo entrou no alvo | não bloqueia | curado: marca própria no carimbo |
| 9 | o aviso não ressalvava o pipe | não bloqueia | curado |
| 10 | comando com mais de 200 caracteres sai cortado sem marca | não bloqueia | declarado abaixo |

## Mutantes

- Sem o `_rc_released` dentro do `_rc_target`: morre no `(l-bancada)`, com vendor lançado e com «unreleased».
- Sem a linha que recebe o carimbo (`_rc_stamp`): morre no `(l-bancada)`, nos dois vendors.
- Aviso com o comando vazio, com `lixo` ou sem família: morre no `(i)`.

## Limites declarados

- O `(l-bancada)` reconhece a recusa pelo rc 1 e por nada ter sido escrito. A frase do `kg_gate.py` muda com a língua do
  ambiente, e o caso não a confere.
- O bash não guarda o comando de um subshell que falhou: o aviso mostra o anterior e diz isso.
- Comando com mais de 200 caracteres sai cortado, sem marca de corte.
- Não medido: bash anterior ao 5.2.
