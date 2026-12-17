---
branch: fix/kg-57-backup-hup-race
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: 6751d500fc89c6d6b07ad1720cd316275f16d9f4198fba6b06cbcf55a4778d55
reviewed_code_sha256: ec8e4f773cf5434f7aa2239fabb4d25e7934d39032c6abb28f667a967fc86713
reviewed_head: e4f6d3d9784671978147fc9468596c2f222228ed
findings_total: 4
findings_real: 4
findings_blocking: 0
tokens: 95583
duration_min: 2
findings_fixed: 0
verdict: APPROVED
elenxo: true
elenxo_isolado: true
reviewer: refutador isolado (general-purpose, cópia mktemp só leitura, padrão REPROVADO)
nota: "passada isolada sobre e4f6d3d97 (pré-voo verde na mesma árvore): 0 bloqueios, 4 limites declarados"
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

Passada isolada em 17/12 sobre e4f6d3d97, cópia mktemp só leitura, veredito padrão REPROVADO: **APROVADO**,
blocking=0 non_blocking=4. O refutador rodou a família num diretório próprio: com a cura, 21 OK em primeiro plano e
21 OK sob nohup; com o mutante sem `--default-signal=HUP`, o v2 reprova em primeiro plano (`rc=0 sobrou-no-destino`) e
v e v2 reprovam sob nohup. Conferiu também: rc.v2 ausente reprova (`[ "" -eq 129 ]` vira `why`), a ordem das flags do
`env` não muda o efeito, a lista `cases` tem 21 nomes e os mutantes (m) seguem com caso que os mata.
Os 4 achados reais são LIMITE e estão abaixo.

## Mutantes

- Re-medido na passada isolada (VPS, 17/12): o mutante sem `--default-signal=HUP` reprova o v2 em primeiro plano e v e v2
  sob nohup.

- Medido no notebook (fonte: brief do core, não re-medido na VPS): o mutante sem `--default-signal=HUP` morre nos dois
  modos, 11 ✗ em primeiro plano (pelo v2) e 12 ✗ sob nohup.
- Medido na VPS em 17/12, fila P2, no head e3cef274e: a família kg_writer_backup saiu 37/37 em primeiro plano e 37/37
  sob `nohup` (21 casos + a contagem, os 10 mutantes da família reprovando, 5 casos u/r), 0 falhas nas duas.

## Limites declarados

- `env --default-signal` exige GNU coreutils 8.31+; a VPS tem 9.4. Sistema sem ele faz o `_kwb_run` falhar alto
  (rc ≠ 0 em todos os casos), não passar calado.
- O v2 cobre o HUP ignorado; INT ignorado não é exercido nesta família (a varredura do notebook nas outras 5 famílias que
  mandam sinal sob `trap "" HUP INT` não achou a mesma dependência).
- (non-blocking) o cabeçalho da família ainda não cita o caso (v2), hup-herdado-ignorado-ainda-sai-129.
- (non-blocking) o (v2) confere rc 129, destino vazio e temporário vazio; a trituração do claro fica provada só pelo (v).
- (non-blocking) o rc 129 sai tanto do trap de HUP quanto da morte por sinal; nenhum caso distingue os dois (mutante
  equivalente sem o `trap 'exit 129' HUP`, anterior a esta mudança).
- (non-blocking) HUP bloqueado na máscara (em vez de ignorado) não é tratado pelo `--default-signal`.
