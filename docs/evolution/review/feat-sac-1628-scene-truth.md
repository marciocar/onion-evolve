---
branch: feat/sac-1628-scene-truth
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: cbcf658aa49a3a95e24431824d6bcd5e959769511f3a90c04051312879f5094f
reviewed_code_sha256: 0ed0ef3e74d1b462d13e670426f220732c9dfd399ca5558eaf42f5f922c3499e
reviewed_head: eb75d747b4c71d1de61fbd9018dbf91a5c2d01b2
findings_total: 9
findings_real: 9
findings_blocking: 1
tokens: 397663
duration_min: 20
findings_fixed: 7
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "um refutador isolado, três leituras: a primeira reprovou com 1 bloqueante, a segunda e a terceira aprovaram"
nota: "Leituras no cb16c1ac, no 22cdc6e5 e no eb75d747. Tokens são o maior contexto medido no transcrito, não a soma."
---

# Passada adversarial: `feat/sac-1628-scene-truth`

## O que muda

Na fábrica 3D, um posto só diz «Trabalhando agora» quando o pulso prova que a sessão está ocupada; com atividade recente e sem prova,
diz «Ativa há pouco». O ator pode ter uma frase própria para quando não há sessão. O retrato que vem de outra máquina leva um campo a
mais por sessão, `busy`, só sim ou não, liberado pelo maestro em 26/12.

## Achados

1ª leitura, no `cb16c1ac`, **REPROVADO**:

1. **(blocking)** Numa cena de fonte única, a frase própria («Sem sessão aberta agora») saía com as sessões não medidas: afirmava uma
   ausência que ninguém mediu. Curado: ela pede sessões medidas e nenhuma linha casada. O caso novo reprova no código anterior.
2. **(non-blocking)** A mesma frase cobria linha casada, se a cena mapeasse a classe para `absent`. Curado, com caso.
3. **(non-blocking)** A transição de `working` para `idle` passa por `recent` e pode não piscar no 2D. Virou limite, dito no guia.
4. **(non-blocking)** Posto escrito à mão com duas sessões podia esconder a ocupada. Curado, com caso e mutante.
5. **(non-blocking)** Nome de sessão com ` · ` empurra o campo, e a ocupada sai «Ativa há pouco». Limite declarado no código.
6. **(non-blocking)** O envio de produção não ligava o campo. Curado: envia com ele e, se o recebedor é antigo, reenvia uma vez sem ele.
7. **(non-blocking)** Uma cena que usa outra pose com a frase de trabalho segue dizendo que trabalha. Limite: é escolha da cena.

2ª leitura, no `22cdc6e5`, **APROVADO**, com dois achados novos, ambos curados no `eb75d747`:

8. **(non-blocking)** O roteiro de ligação não dizia que o campo viaja.
9. **(non-blocking)** Faltava caso para o posto escrito à mão com duas sessões.

## Mutantes

O refutador plantou 9 erros no `pulse-share.py` e os 9 morreram; as 4 trocas de condição da frase própria também. As 14 trocas dos casos
«Ativa há pouco» e «mesmo posto» foram conferidas uma a uma depois da última cura.

## Limites declarados

- Nome de sessão com ` · harness: busy` dentro passa por prova, e nome com outro ` · ` esconde a prova.
- O piscar do 2D pode não aparecer quando a sessão passa de ocupada a ociosa.
- Com o recebedor antigo, cada envio são dois, e a tela fica na dúvida até a VPS ser atualizada.
- NÃO MEDIDO na leitura isolada: a família `scene` inteira, `ssh` e systemd reais, o instalador e os visores num navegador.
