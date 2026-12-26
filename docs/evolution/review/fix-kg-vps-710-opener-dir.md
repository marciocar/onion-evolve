---
branch: fix/kg-vps-710-opener-dir
pr: pendente
date: 2026-12-26
reviewed_diff_sha256: 0494f676291fbe73bc50777901b1267b215ecfc712f180ccc7799ebf6e14615d
reviewed_code_sha256: ced42766d6eb36b67399cbda87c75e564180482a519196708d588ce905795604
reviewed_head: 92e87243298c25334b219361d87a28166aa1a443
findings_total: 15
findings_real: 15
findings_blocking: 2
tokens: 987537
duration_min: 33
findings_fixed: 7
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "quatro refutadores isolados: a 1ª e a 2ª leitura reprovaram (1 bloqueante cada), a 3ª e a 4ª aprovaram"
nota: "as leituras foram no 3e272f7a, no 05a51fa1, no 6837dfff e no 92e87243; a 2ª foi só por leitura do código"
---

# Passada adversarial: `fix/kg-vps-710-opener-dir`

## O que muda

Quando o `ops/session-open.sh` recusa porque a sessão vive em outro lugar, a receita impressa passa a funcionar de qualquer pasta: `cd` até a
raiz do abridor, `claude stop` e a reabertura com o `--dir` da pasta certa. Antes de encadear o stop, o abridor mede as recusas que viriam
depois dele. Se houver uma, ou se a raiz não foi medida, diz o que fazer e não para a sessão. O `restart-drain.sh` segue a mesma regra para a
raiz não medida.

## Achados

1ª leitura, no `3e272f7a`, **REPROVADO**. O que bloqueia:
- com o `--dir` de outro checkout, a receita reabria a conversa na pasta errada, e um caso fixava isso como certo. Curado: o `--dir` recebido só
  vale se for a pasta da sessão viva. O caso foi invertido e tem mutante.

2ª leitura, no `05a51fa1`, **REPROVADO**. O que bloqueia:
- com outra sessão de fundo na pasta de reabertura, a receita parava a sessão e não a reabria. Curado com a medição prévia, que pegou também a
  cópia viva noutra pasta e a mesma conversa viva fora do fundo.

Curados sem bloquear: a janela aberta que fazia a reabertura recusar, os textos que não diziam a mesma forma, a premissa antiga sobre o
`--resume`, e as aspas da raiz do abridor sem caso próprio.

3ª leitura, no `6837dfff`, **APROVADO**. Os cinco achados dela não bloqueiam e estão nos limites.

4ª leitura, no `92e87243`, **APROVADO**: só uma linha de teste, o regex do caso z13, que usava um conjunto com caractere multibyte. Um achado
que não bloqueia, nos limites.

## Mutantes

Cada caso novo tem o seu, e todos morrem. Famílias `session_open`, `onion_attach` e `restart_drain`: 494 verdes, 0 falhas.

## Limites declarados

- Conversa sem transcript: a receita sai mesmo assim, e só o `claude --resume` falharia. Nenhuma das sessões registradas está nesse estado.
- O bilhete do `restart-drain.sh` e o aviso do pulso da batuta ainda não medem as recusas antes do stop: seguem no SAC-1650.
- Com a pasta de nascimento ocupada, a mensagem não cita a saída de abrir com `--dir` onde a sessão vive.
- A receita não repete o `--mode`.
- O caso rc24 só exige que a receita não saia.
- O regex do z13 só vê id sem aspas; quem segura o caso é a igualdade exata do comando no bilhete de máquina.
- NÃO MEDIDO: o `claude` e o `tmux` reais. A bancada usa falsos, em que o stop sempre funciona na hora.
