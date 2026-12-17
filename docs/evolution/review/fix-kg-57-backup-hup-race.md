---
branch: fix/kg-57-backup-hup-race
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: PREENCHA
findings_real: PREENCHA
findings_blocking: PREENCHA
tokens: 0
duration_min: PREENCHA
findings_fixed: PREENCHA
verdict: PREENCHA
elenxo: PREENCHA
reviewer: PREENCHA
nota: "passada isolada PENDENTE: tokens 0 = não medido; os demais campos do revisor ficam PREENCHA até ela rodar sobre o head com pré-voo verde"
---

# Passada adversarial: `fix/kg-57-backup-hup-race`

## O que muda

Só a bancada, `.claude/validation/lint-selftest.sh` (+15 −4), família kg_writer_backup (KG-57). O executor `_kwb_run`
roda o script de backup com `env --default-signal=HUP`: sob `nohup` (ou `setsid nohup`) o HUP nasce ignorado, o bash
não arma trap para sinal ignorado na entrada, e o caso (v) «hup-durante-a-cifra-nao-deixa-claro» testava o ambiente de
quem chamou, não o script. O caso novo (v2) «hup-herdado-ignorado-ainda-sai-129» chama com `trap '' HUP` e exige rc 129
sem sobras no destino nem claro no tmp; a contagem de casos vai de 20 para 21. O script de produção não muda.

Cura escrita no notebook (commit e3cef274e sobre d243bd780) e rebaseada pelo core sobre origin/main 1ab7cc792 (o SAC-1210
entrou no meio e também toca o lint-selftest; rebase sem conflito, diff idêntico).

## Achados

Pendente: a passada isolada ainda não rodou.

## Mutantes

- Medido no notebook (fonte: brief do core, não re-medido na VPS): o mutante sem `--default-signal=HUP` morre nos dois
  modos, 11 ✗ em primeiro plano (pelo v2) e 12 ✗ sob nohup.
- Medido na VPS em 17/12, fila P2, no head e3cef274e: a família kg_writer_backup saiu 37/37 em primeiro plano e 37/37
  sob `nohup` (21 casos + a contagem, os 10 mutantes da família reprovando, 5 casos u/r), 0 falhas nas duas.

## Limites declarados

- `env --default-signal` exige GNU coreutils 8.31+; a VPS tem 9.4. Sistema sem ele faz o `_kwb_run` falhar alto
  (rc ≠ 0 em todos os casos), não passar calado.
- O v2 cobre o HUP ignorado; INT ignorado não é exercido nesta família (a varredura do notebook nas outras 5 famílias que
  mandam sinal sob `trap "" HUP INT` não achou a mesma dependência).
