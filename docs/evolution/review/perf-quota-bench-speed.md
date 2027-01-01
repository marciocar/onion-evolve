---
branch: perf/quota-bench-speed
pr: pendente
date: 2027-01-01
reviewed_diff_sha256: a8cf6a0281eff6a24bd466f26c64a2c4f3944c754e84fd6af23b6e157613583f
reviewed_code_sha256: 43fb115ec9a713898d71014415ab8a1d05979256f3bbace003873d6b6312f03e
reviewed_head: c9c15f7eaa75e9578c9d49523c1b32f96e24333e
findings_total: 5
findings_real: 5
findings_blocking: 0
tokens: 0
duration_min: 0
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "leitor isolado (subagente não-fork) que não escreveu o código"
nota: "tokens e duration_min = 0: não medidos. Um primeiro leitor parou no meio, sem veredito; o segundo leu do zero."
---

# Passada adversarial: `perf/quota-bench-speed`

## O que muda

Só a bancada da queda por cota do task manager. Os mutantes e o controle deles rodam num python3 aquecido, que não recompila
os mesmos fontes a cada chamada; os casos seguem no python3 real. Medido na VPS: 363 s, com 72 casos e 190 mutantes verdes.
Antes ela estourava os 1200 s da família e reprovou a bateria completa de outro PR por isso.

## Achados

Nenhum bloqueia. O leitor comparou as listas de casos e de mutantes com as da main (iguais, em ordem e conteúdo) e rodou 49
mutantes distintos no python3 real e no aquecido: nenhum veredito diferente.

## Mutantes

Os 190 da bancada reprovam. Morta por `timeout` no meio, ela devolve rc 124 na hora e não deixa processo.

## Limites declarados

- Uma falha passageira do servidor aquecido na fase dos mutantes pode não entrar no registro `fell` e contar como mutante
  morto. O controle pega a falha que já exista quando ele roda.
- O compilado é guardado pelo conteúdo, então o traceback pode citar o caminho de outra cópia do mesmo arquivo.
- O comentário dos casos diz 71; são 72. O piso da família no `lint-selftest.sh` é 71 e 189, abaixo da lista de hoje.
- A conferência da cópia limpa não vê citação de arquivo montada com variável no caminho.
- A comparação real e aquecido cobriu 49 dos 190 mutantes.
- Sem `pidfd_open`, tudo cai no python3 real; o tempo total nesse caminho não foi medido.
