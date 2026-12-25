---
branch: fix/sac-1643-lint-sigterm
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 8eb4aa4023a4cb6863fbd9d66bae3072040a40e119a828fbbe1b7404c7796744
reviewed_code_sha256: 841ec4366fe37536ea101315bb75feba419cd7abb789c4faf3fa74eecd348932
reviewed_head: 7cd93c03ece157ea4d1b8aee4112cef97bf86530
findings_total: 5
findings_real: 5
findings_blocking: 0
tokens: 215005
duration_min: 12
findings_fixed: 2
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "dois refutadores isolados: um leu a cura (APROVADO), o outro só o delta do caso (e2) (APROVADO)"
nota: "as leituras foram no 58db7cd9 e no 9982f3e3; o rebase sobre a main nova manteve o código idêntico, conferido por hash"
---

# Passada adversarial: `fix/sac-1643-lint-sigterm`

## O que muda

A falha original do card («juiz vivo=0, claims na pasta=18») **não foi reproduzida**: 641 SIGTERM no lint real, sem sobra, e a hipótese do card
não explica os 18 claims. Este PR cura um defeito vizinho e prepara o diagnóstico da próxima ocorrência.

- `_par_start` do `lint-artifacts.sh`: INT, TERM e HUP que chegam entre criar o trabalhador e guardar o PID ficam marcados e são atendidos
  depois do registro. Antes, a limpeza não conhecia esse trabalhador (1 sobra em 4, com a janela alargada em 1 s).
- O caso (e) mostra, só quando falha, o código de saída, a linha MORREU e o stderr.
- Casos novos (e2) e (e2-MUT).

## Achados

1. (curado) O (e2-MUT) dependia de uma janela de 0,3 s e daria falso vermelho com a máquina atrasada. A janela agora espera a bancada confirmar
   o envio do sinal; com atrasos de 1 s e 3 s plantados, os dois casos seguem certos.
2. (curado) Numa falha do SIGKILL, o diagnóstico culpava o trap, que o KILL não roda.
3. (limite) INT e TERM juntos na janela saem com 2, e na base saíam com 143. O lint encerra limpo nas duas ordens.
4. (limite) O retorno «a janela não abriu» não limpa a pasta temporária do sandbox; só acontece em rodada já vermelha.
5. (limite) Com a bancada atrasada em cerca de 17 s ou mais, o vigia pode dar falso vermelho no (e2-MUT), nunca falso verde.

## Mutantes

(e2-MUT) desfaz o adiamento do TERM: o trabalhador fica vivo, e o caso o pega.

## Limites declarados

- A causa original segue desconhecida. Se voltar, o diagnóstico do (e) diz se o trap rodou.
- INT e HUP na janela não têm caso na bancada; foram conferidos à mão.
- Com falha forçada de fork, o lint deixa uma pasta temporária, como já deixava.
- Não medidos: o notebook (WSL), a família sob carga alta e outra versão do bash (5.2.21 usada).
