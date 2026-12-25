---
branch: fix/sac-1592-kg-progress-points
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: d8a7d5229ea415aae663112b0cd7f78f0a6691ddc5edc186643de7eac34765bf
reviewed_code_sha256: 0524b5212f7cdf51117a0de14151dad09832f1fd60349cb7e7f90719de58351d
reviewed_head: 19cd81dc1f934cf66a08b089046f2ee1486c3bde
findings_total: 7
findings_real: 7
findings_blocking: 1
tokens: 458590
duration_min: 8
findings_fixed: 5
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, em três leituras: o progresso e os pontos (REPROVADO, 1 bloqueante), as curas (APROVADO) e o juiz da família (APROVADO)"
nota: "as leituras foram no 2c2c5e90, no 7188b90c e no 19cd81dc, sobre a 0de46861"
---

# Passada adversarial: `fix/sac-1592-kg-progress-points`

## O que muda

O `progress.sh` aceita os nomes de status que os adapters devolvem, e o adapter kg grava e lê `estimate.points`. A lista de subtarefas do
Linear passa a trazer os pontos e todas as páginas. O card local que ainda não subiu recusa pontos e diz o que fazer.

Muda também um juiz de teste: a família `task_manager_kg` reprovava sempre na main desde o `bd541f60e`, porque não lia «N não medido(s)»
na última linha da bancada. Agora lê o N, o diz no PASS, exige zero na fonte e aceita até 3 no adotante, com a soma de 22 casos.

## Achados

1ª leitura, no `2c2c5e90`, **REPROVADO**. O que bloqueia:
- a receita nova da derivação usava uma lista que, no Linear, não trazia os pontos: 33% por contagem onde o certo era 62%. Curado na
  consulta do verbo, com caso e mutante.

Curados sem bloquear: a receita escondia a falha de card inexistente; a recusa da cota só apontava o `sync`; faltava caso para o conflito
de `estimate.points`; e o juiz da família, na 1ª cura, descartava o N e aceitava 19 de 22 casos.

2ª leitura, no `7188b90c`, e 3ª, no `19cd81dc`, **APROVADO**. Sobraram dois achados que não bloqueiam, nos limites.

## Mutantes

O revisor rodou à mão os mutantes novos do progresso, do kg, da cota e do Linear, e todos morreram. As famílias inteiras rodam no fechamento.

## Limites declarados

- Carimbo presente sem `role:` é fonte para o juiz e adotante para a bancada: os casos pulados dariam vermelho falso, nunca verde falso.
- Cursor repetido do Linear gasta 40 chamadas antes de parar, e o corte sai declarado.
- O juiz confere quantos casos faltaram, não quais.
- NÃO MEDIDO: a API real do Linear com mais de uma página de subtarefas, e a queda durante a gravação em disco.
