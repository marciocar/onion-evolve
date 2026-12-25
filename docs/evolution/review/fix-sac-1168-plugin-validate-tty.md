---
branch: fix/sac-1168-plugin-validate-tty
pr: pendente
date: 2026-12-25
reviewed_diff_sha256: 7de1120ecc29fde78cd4c4d5d9316eb5eb3696cd536fae60ced5c9368b41e71b
reviewed_code_sha256: d3b1d1ad18d2ffd1ff8f6782105d2d1b18009e01c5c29b40200c8d3c4fac5f80
reviewed_head: 0eaf239e37b8d259ba3b811eee9f0b491978e657
findings_total: 5
findings_real: 5
findings_blocking: 0
tokens: 405465
duration_min: 20
findings_fixed: 2
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: "dois refutadores isolados: um leu a cura (APROVADO), o outro só o delta com o caso do worker (APROVADO)"
nota: "as leituras foram no 6cb717e1 e no 9823f419; o rebase sobre a main nova manteve o código idêntico, conferido por hash"
---

# Passada adversarial: `fix/sac-1168-plugin-validate-tty`

## O que muda

Com terminal anexado e num grupo de fundo, o `claude plugin validate --strict` do ensaio de publicação lia a entrada e parava por SIGTTIN
até o teto de tempo. Reproduzido com o claude real nas versões 2.1.332, 2.1.351 e 2.1.358 (rc 124); com a entrada em `/dev/null`, rc 0 em 1
a 2 segundos. O `ops/publish-door.sh` passa a redirecionar a entrada, e cada worker de `--jobs` da bancada também.

## Achados

1. (curado) O redirecionamento do worker não tinha caso. Entrou o (h3), com terminal falso e mutante.
2. (curado) Com um `script` que não aceita `-qec`, o (q5) daria falso vermelho. A sondagem agora testa a forma usada.
3. (limite) Sem `--jobs`, as famílias ainda herdam o terminal. O validate está protegido nos dois modos.
4. (limite) `ops/session-open.sh`, `ops/onion-attach.sh` e `restart-drain.sh` chamam `claude agents --json` com a entrada herdada. Hoje
   terminam com rc 0 em 0,17 s sob terminal.
5. (limite) A sondagem também falha sem pty ou com `$SHELL` inválido, e o texto do pulo culpa o `script`.

## Mutantes

(q5-m) tira o redirecionamento do validate; (h3) traz o seu, que tira o do worker. Os dois foram pegos.

## Limites declarados

- A causa de o worker herdar o terminal não foi achada: laços mínimos em bash recebem `/dev/null`. A cura vale pelo efeito medido.
- O (q5) prova que o terminal não chega ao claude; ele não reproduz a parada, para a bancada não travar.
- Não medidos: um `script` de BSD real e o `act-trace` de ponta a ponta com terminal.
