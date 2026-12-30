---
branch: docs/architect-cure-rule
pr: pendente
date: 2026-12-30
reviewed_diff_sha256: 917682062ef22ffe219b620ad60f9ba3481965c1c2849432c2afc6f0ab69aa62
reviewed_code_sha256: f9dc304389c8a90af4beeddf751f94cb13061bce208c1b1be974f7032fd34a7a
reviewed_head: 95e0b2ec570a2abe4887789af22233b26b8ecb67
findings_total: 15
findings_real: 15
findings_blocking: 6
tokens: 0
duration_min: 8
findings_fixed: 14
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "cinco passadas da mesma leitora isolada, com mandato de refutar"
nota: "tokens: 0 = não medido. duration_min é a soma aproximada das cinco passadas."
---

# Passada adversarial: `docs/architect-cure-rule`

## O que muda

Parecer do Arquiteto que reprova ou pede ajuste traz a cura exata, e quem pediu o parecer a faz executar. Se necessário, o Arquiteto avalia de novo, com a correção e o argumento. A regra está no comando, na doutrina do Arquiteto e no gateway.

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

## Rodada 4 (80d0d704d): REPROVADO, 4 achados

O maestro completou a ordem em 2026-12-30, e o texto ganhou a reavaliação.

1. (blocking) O limite de voltas só contava desacordo; uma cura que falha sempre não chegaria ao maestro. Curado.
2. (blocking) A cura que é só medir daria a peça como pronta sem conserto. Curado: o resultado sempre volta ao Arquiteto.
3. «Siga o caso acima» apontava para o item errado. Curado.
4. Quem executa conferia o próprio trabalho. Curado: outro agente confere.

## Rodada 5 (95e0b2ec5): APROVADO, 1 achado não bloqueante

1. Linhas longas ou quebradas no meio em dois arquivos. Fica como está: é só forma.

## Mutantes

Não se aplica: a mudança é só de texto, sem código.

## Limites declarados

- Nenhum programa confere os cinco campos da cura. O texto diz isso.
- O limite de duas curas e a recusa da dona ficam só na doutrina; o comando aponta para ela.
- A leitora não mediu lint, bancada nem a materialização das portas; o gate do fechamento mede os dois primeiros.
