---
branch: docs/architect-cure-rule
pr: pendente
date: 2026-12-30
reviewed_diff_sha256: pendente
reviewed_head: 3e36c8e501b9d3fd3e9116436b9784144969c985
findings_total: 10
findings_real: 10
findings_blocking: 4
tokens: 0
duration_min: 6
findings_fixed: 10
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "três passadas da mesma leitora isolada, com mandato de refutar"
nota: "tokens: 0 = não medido. duration_min é a soma aproximada das três passadas."
---

# Passada adversarial: `docs/architect-cure-rule`

## O que muda

Parecer do Arquiteto que reprova ou pede ajuste traz a cura exata, e quem pediu o parecer a faz executar. A regra está no comando, na doutrina do Arquiteto e no gateway.

## Rodada 1 (84e83fe12): REPROVADO, 8 achados

1. (blocking) O comando não dizia o que fazer com a cura e mandava perguntar ao maestro de novo. Curado: o passo 4 separa «já escolheu» de «ainda não escolheu».
2. (blocking) A cura seria executada mesmo sem escolha do maestro. Curado: sem escolha, ela vai junto da pergunta e espera a resposta.
3. (blocking) Sem evidência ou sem cura, o parecer voltava sem limite, o que empurra a inventar número. Curado: a cura vira a medida que falta, ou o caso vai ao maestro.
4. (blocking) A cura que é escolher outra opção ficava sem saída. Curado: a pergunta vai ao maestro.
5. Faltava a recusa da dona, e o texto contradizia a página que ele cita. Curado.
6. «A peça é liberada» podia ser lido como autorização de merge. Curado.
7. O gateway só citava concorda ou discorda. Curado: entra «ajuste».
8. Versão e data não subiram em dois arquivos. Curado.

## Rodada 2 (26f93a5c0): APROVADO, 2 achados não bloqueantes

1. A cura que só mede esperava a resposta, e o maestro decidiria sem o número. Curado: ela roda antes.
2. Não dizia quem manda a cura depois do sim. Curado.

## Rodada 3 (3e36c8e50): APROVADO, sem achado

## Mutantes

Não se aplica: a mudança é só de texto, sem código.

## Limites declarados

- Nenhum programa confere os cinco campos da cura. O texto diz isso.
- O limite de duas curas e a recusa da dona ficam só na doutrina; o comando aponta para ela.
- A leitora não mediu lint, bancada nem a materialização das portas; o gate do fechamento mede os dois primeiros.
