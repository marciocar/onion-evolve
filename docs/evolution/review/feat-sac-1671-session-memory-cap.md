---
branch: feat/sac-1671-session-memory-cap
pr: pendente
date: 2026-12-27
reviewed_diff_sha256: 3728a4c92290b26e622567ae2e806c180a6a65ef51f51e35674d79ac1772bf67
reviewed_code_sha256: d3b8191d4ef26440560b4b30b0e2b981fdd3f87f58f1a3a5fba3e150e15bc6f9
reviewed_head: d91759f53d91e683c41e9b0ecdee9e335dba0a7b
findings_total: 19
findings_real: 19
findings_blocking: 4
tokens: 790266
duration_min: 31
findings_fixed: 18
verdict: REJECTED_AND_FIXED
elenxo: true
elenxo_isolado: true
reviewer: "três leituras isoladas, uma por versão; a terceira aprovou"
nota: "Os ajustes pedidos na 3ª leitura foram lidos pelo core. A abertura de uma sessão real com o teto não foi medida."
---

# Passada adversarial: `feat/sac-1671-session-memory-cap`

## O que muda

A sessão aberta por `ops/session-open.sh` nasce num escopo do systemd de usuário com teto de 10 GB e
`OOMPolicy=continue`: o comando que cresce sozinho morre, e a sessão segue. O abridor só diz o teto depois de o ler no
próprio escopo. Sem systemd de usuário, abre como antes e avisa. A sessão que morre ao nascer sai com rc 4.

## Achados

1. **1ª versão, bloqueante:** na soma de muitos processos pequenos morre o maior, que pode ser o claude, e o texto
   prometia o contrário. O texto agora diz isso.
2. **2ª versão, 3 bloqueantes:** marcar os comandos para morrerem antes alcançava também os hooks; a prova real
   reprovava de dentro de uma sessão com teto; o caso pulado reprovaria o CI. A marca saiu, e com ela os três.
3. **3ª versão, nenhum bloqueante:** o teto podia ser dito sem valer, o limite da soma não estava escrito, e a
   documentação estava defasada. Curados.

## Mutantes

Família `session_open`: cada regra do teto tem um mutante, inclusive a prova real (com `OOMPolicy=stop` a sessão cai).

## Limites declarados

- O teto é por sessão: a soma dos tetos passa da RAM, e nada limita a soma.
- A soma de muitos processos pequenos pode matar o próprio claude; a sessão se reabre pelo `--resume`.
- O cache conta no teto: a sessão com muito disco lido pode ficar mais lenta perto dos 10 GB. Fica sem cura.
- Só vale para sessão aberta depois da mudança. O terminal real dentro do escopo não foi medido.
