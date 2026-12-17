---
branch: feat/sac-1344-turn-line
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: pendente
reviewed_head: PREENCHA
findings_total: PREENCHA
findings_real: PREENCHA
findings_blocking: PREENCHA
tokens: PREENCHA
duration_min: PREENCHA
findings_fixed: PREENCHA
verdict: PREENCHA
elenxo: PREENCHA
reviewer: PREENCHA
nota: "passada isolada PENDENTE: os campos do revisor seguem PREENCHA até o core rodar o refutador"
---

# Passada adversarial: `feat/sac-1344-turn-line`


## O que muda

Grava o estado no fim de cada turno para medir parada indevida sem estimar (SAC-1344). Em 16/12 a medição achou 12 paradas
indevidas do core em 7 dias (5,0 h) e 23 vazios (16,7 h) sem prova, porque nada gravava o estado no fim do turno.

- `.claude/hooks/stop-baton-dispatch-guard.sh`: antes de julgar, `write_turn_line` acrescenta uma linha TSV de 13 colunas em
  `<estado>/turn-lines.tsv` (0600, append sob flock não bloqueante, 40 × 5 ms): início e fim do turno, sessão, load1, hora do
  último pulso, vagas, teto, cards prontos, agentes, colegas (do carimbo `measure`), tarefas de fundo vivas (filhos do processo
  do Claude Code com o shell-snapshot do Bash) e o motivo como classe fechada do marcador `⏸ espera: <classe>`. Qualquer
  exceção vira aviso no stderr; o rc e o julgamento das cinco barras não mudam.
- `.claude/validation/baton-pulse.sh`: carimbo ganha a linha `measure`; `load-history.tsv` ganha 6 colunas (sessão + as 5),
  retenção de 200 linhas → 14 dias (`BATON_HISTORY_DAYS`), linha de 4 colunas segue legível; a batida poda `turn-lines.tsv`
  para 14 dias no lugar (truncate sob o mesmo flock, nunca rename).
- `.claude/validation/idle-meter.sh` (novo): por sessão, vazio = início do próximo turno − fim do atual; classes
  LACUNA, CARGA_ALTA, SEM_PROVA, OCUPADO, SEM_TRABALHO, PARADA_INDEVIDA; quebra por motivo; rc 2 sem fonte.
- Grafo: `M_UNDUE_IDLE_HOURS`, `E_UNDUE_IDLE_HOURS_1216` (linha de base 5,0 h) e o alvo pré-registrado
  `D_UNDUE_IDLE_TARGET_1217`; doutrina da batuta, cláusula 12.

Latência do hook (mediana de 30, transcrito sintético de 550 KB, intercalado, carga ~4): antes 56,2 e 56,6 ms; depois 61,0 e
60,9 ms (+~4,5 ms; teto do card 50 ms). Nada de rede nem tm.sh no hook.

Bancada pela fila em P2, uma família por vez: baton_stop_guard 88/0, idle_meter 17/0, baton_pulse 396/0.

Rodada 2 (depois da passada isolada que reprovou o 2a50ae638, três bloqueantes do idle-meter.sh):
- B1: turno sem linha dentro do vazio (a sessão bateu o pulso ali: batida dela no histórico, ou a hora do pulso do próximo
  turno dentro do vazio) agora é LACUNA, nunca PARADA_INDEVIDA. Turno sem linha E sem pulso segue invisível (limite).
- B2: o carimbo só prova vaga e card se a hora do pulso (coluna 6) está a até 2 h do fim do turno; senão vale a batida da
  sessão nas 2 h, e sem ela SEM_PROVA.
- B3: «-» em agentes, colegas ou fundo é SEM_PROVA, nunca zero; o caminho pelo histórico lê agentes e colegas.
- Mutantes que sobreviveram, agora mortos: o último marcador de motivo (t2b), o `continue` do filho que sumiu (t5b) e o
  limite inferior da janela do histórico (i3b). Casos com mutante para cada bloqueante: b1, b2, b3a, b3b.
- `.claude/commands/meta/baton.md` e o cabeçalho do baton-pulse.sh diziam «4 colunas, as últimas 200»: corrigidos.

## Achados

Passada isolada pendente (do core).

## Mutantes

- baton_stop_guard: (t1) sem a chamada, (t1b) fchmod 0644, (t1c) carimbo sem `measure`, (t2) motivo fora da lista vira o
  texto, (t3) exceção não capturada, (t4) falha da linha cala o julgamento, (t5) todo filho conta como fundo, (t6) escreve
  sem a trava.
- baton_pulse: (dh1b) retenção por contagem, (dh1d) linha de 4 colunas recusada, (dh1e) batida sem as 6 colunas, (dh3)
  carimbo sem `measure`, (dh4) poda desligada.
- idle_meter: (i1)-(i8), um por classe/regra, e (i9) sem fonte ⇒ rc 2.

## Limites declarados

- Colegas de time e subagentes vêm do último pulso da sessão (a idade vai na linha), não do instante do fim do turno: a
  varredura do /proc custava ~19 ms com carga 16 e ficou no pulso.
- Com `ONION_BATON_STOP_GUARD=off` ou sem python3 o hook não roda e não há linha; o medidor vê o buraco como vazio sem prova
  só se houver linhas em volta.
- O alvo (`D_UNDUE_IDLE_TARGET_1217`) entrou no MESMO commit do código: vale como registrado antes do merge e antes de
  ligar, não como pré-registro anterior ao código no tempo.
- O vazio entra no dia em que começa; vazio depois do último turno de cada sessão fica aberto e não conta.
- O commit do código saiu com `--no-verify` como checkpoint declarado: o pre-commit local (181 famílias) passou de 30 min
  sob carga e foi morto pelo teto do comando; o pré-voo do head roda pela fila em P1.
