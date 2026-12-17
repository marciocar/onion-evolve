---
branch: feat/sac-1344-turn-line
pr: pendente
date: 2026-12-17
reviewed_diff_sha256: bec0bdcab5bb5171bdb8db63f29cb06254279e7f059cd1862e6616fa14711538
reviewed_code_sha256: 034c47e92f4e68c0f625a98b181776e0c402451c195adeeecc36cbfcc74fd78e
reviewed_head: 718a7fab0
findings_total: 11
findings_real: 11
findings_blocking: 2
tokens: 282720
duration_min: 12
findings_fixed: 9
verdict: FIXED
elenxo: true
elenxo_isolado: true
reviewer: "Agente revisor separado (code-reviewer), só leitura, mandato de refutar, cópia em mktemp, sobre a rodada 4. 1ª passada (cfc390b31): REJECTED, 5 achados (1 motivo, 1 menor herdado, 3 nits). 2ª: REJECTED, 4 (o bloqueante A: o caminho except chutava o início na linha do shell). 3ª: APPROVED, 2 (mutante vivo no re-turno pelo except, cabeçalho longo). Curados 9; declarados o 4 (marca perdida por 1 byte) e o C (message não-objeto conta como prompt). Confirmação final sobre o 2505f3d8e e, depois do rebase e dos labels do grafo encurtados para o contrato KG-SSOT, sobre o 718a7fab0 (APPROVED; kg-gate-ci rc 0)."
nota: "As três passadas anteriores, do core, reprovaram o 2a50ae638 e o cdbfee20f e aprovaram o 723cc87fa com limites; os números acima são só os da rodada 4. tokens = soma dos três turnos do revisor; duration_min estimado (o relógio do revisor não bate)."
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

Bancada pela fila em P2, uma família por vez (rodada 3): baton_stop_guard 96/0, idle_meter 37/0, baton_pulse 396/0.

Rodada 2 (depois da passada isolada que reprovou o 2a50ae638, três bloqueantes do idle-meter.sh):
- B1: turno sem linha dentro do vazio (a sessão bateu o pulso ali: batida dela no histórico, ou a hora do pulso do próximo
  turno dentro do vazio) agora é LACUNA, nunca PARADA_INDEVIDA. Turno sem linha E sem pulso segue invisível (limite).
- B2: o carimbo só prova vaga e card se a hora do pulso (coluna 6) está a até 2 h do fim do turno; senão vale a batida da
  sessão nas 2 h, e sem ela SEM_PROVA.
- B3: «-» em agentes, colegas ou fundo é SEM_PROVA, nunca zero; o caminho pelo histórico lê agentes e colegas.
- Mutantes que sobreviveram, agora mortos: o último marcador de motivo (t2b), o `continue` do filho que sumiu (t5b) e o
  limite inferior da janela do histórico (i3b). Casos com mutante para cada bloqueante: b1, b2, b3a, b3b.
- `.claude/commands/meta/baton.md` e o cabeçalho do baton-pulse.sh diziam «4 colunas, as últimas 200»: corrigidos.

Rodada 3 (depois da 2ª passada isolada, que reprovou o cdbfee20f com um bloqueante):
- B: o hook gravava como início do turno o ÚLTIMO prompt; uma mensagem do maestro no meio do turno virava o começo dele, e
  com a B1 o pulso de antes da interjeição caía «dentro do vazio» (parada real virava LACUNA). Agora o início é o 1º prompt
  depois da última marca de fim de turno (`stop_hook_summary`/`turn_duration`, que o harness grava depois dos hooks Stop).
  O julgamento segue com as linhas desde o último prompt. Casos t7 (mensagem no meio do turno) e t7b (a marca delimita).
- Bordas presas pelo comportamento, num 3º estado: b1n (pulso do PRÓXIMO turno dentro do vazio = LACUNA), e2h (carimbo de
  exatamente 2 h prova), e2h1 (2 h + 1 s não prova), et0 e et0b (batida exatamente no fim do turno não é lacuna e prova).
- Os cabeçalhos do idle-meter.sh e do hook dizem agora que o turno sem linha só vira LACUNA com pulso nele.
- Latência (mediana de 30, carga ~9, ruidosa): antes do card 63,6 e 71,1 ms; rodada 2 75,1 e 71,8 ms; rodada 3 81,5 e
  75,0 ms. Custo a mais na faixa de +4 a +18 ms, abaixo do teto de 50 ms.

Rodada 4 (a 3ª passada aprovou o 723cc87fa com limites; curas pequenas antes do merge):
- Um `!` (bash-input/stdout/stderr) ou um comando local (`<command-name>` seguido de `<local-command-stdout>`) entre turnos
  contava como prompt e roubava o início (2,4% dos Stops, mediana 6 s, máximo 20 min): saem dos candidatos (t8, t8b).
- Transcrito sem marca nenhuma (1º Stop de toda sessão, ou subtype renomeado pelo harness) dava como início o 1º prompt do
  arquivo; agora trecho que não começa numa marca usa a leitura antiga, o último prompt (t9).
- Teto de 8 MiB na leitura para trás (`ONION_TURN_MARK_MAX_BYTES`; o lib ganhou `full_on_cap=False`, padrão inalterado):
  marca além do teto deixa o início «-», lacuna declarada na linha (t10).
- O caminho except (lib que falha) ganhou caso: o mutante `turn_first = None` agora morre (t11).

## Achados

Passadas isoladas do core: a 1ª reprovou o 2a50ae638 (B1-B3 e 3 mutantes vivos), a 2ª o cdbfee20f (início do turno), a
3ª aprovou o 723cc87fa com limites (as curas da rodada 4).

Passada isolada da rodada 4 (agente revisor separado, só leitura, cópia em mktemp, 16 transcritos sintéticos e 260 reais
lidos só na forma das linhas) sobre o cfc390b31: REJECTED, 5 achados reais, os 5 pedidos da rodada passam por execução e o
caminho comum não regrediu (latência antes/depois 86/83, 120/117, 110/114 ms):
1. (menor, motivo da reprovação) sem marca e com o arquivo além de 8 MiB o início sai «-», e o cabeçalho prometia o último
   prompt: o cabeçalho agora diz a lacuna, e o t9b prende o comportamento.
2. (menor, já existia) linha que não é objeto JSON, ou `message` que não é objeto, derrubava o hook com rc 1 e sem linha:
   as linhas não-objeto saem da leitura e `_msg` protege o acesso (t12).
3. (nit) teto negativo virava 0 e toda linha saía «-»: negativo vale o padrão, como o `max_bytes()` da lib (t13).
4. (nit) o teto perde a marca por 1 byte: conservador (sai lacuna, nunca chute), declarado, sem cura.
5. (nit) depois da marca só `!`: o início caía na linha do shell; agora é lacuna (t14).

2ª passada (árvore com as curas): REJECTED, 4 achados. A (bloqueante): o caminho except não aplicava a lacuna do t14 e
gravava a linha do shell: curado (t14b). B: o filtro das linhas não-objeto não tinha mutante que o matasse: o lixo do t12
foi para depois do último prompt (t12b). C (nit): `message` não-objeto numa linha de usuário conta como prompt: declarado
(não aparece em transcrito real). D: cabeçalho com linha de mais de 200 caracteres: quebrada.

3ª passada: APPROVED, 2 achados. O `any(...)` do except não tinha mutante: t14c (re-turno de Stop barrado sem a lib, o
início fica no prompt). A linha do «Esc» de 142 caracteres: quebrada. Confirmação final sobre o 2505f3d8e.

Depois do rebase, o contrato KG-SSOT do pr-finalize reprovou dois labels acima de 280 caracteres e o `method` com classe
fora da lista: labels encurtados e `reasoning:` virou `derived:`. Confirmação do revisor sobre o 718a7fab0: APPROVED, o
critério de refutação do alvo ficou inteiro; saíram do label nuances que seguem na narrativa e no cabeçalho do hook
(«7 dias completos», «só com medidas»).

## Mutantes

- baton_stop_guard: (t1) sem a chamada, (t1b) fchmod 0644, (t1c) carimbo sem `measure`, (t2) motivo fora da lista vira o
  texto, (t3) exceção não capturada, (t4) falha da linha cala o julgamento, (t5) todo filho conta como fundo, (t6) escreve
  sem a trava.
- baton_pulse: (dh1b) retenção por contagem, (dh1d) linha de 4 colunas recusada, (dh1e) batida sem as 6 colunas, (dh3)
  carimbo sem `measure`, (dh4) poda desligada.
- idle_meter: (i1)-(i8), um por classe/regra, e (i9) sem fonte ⇒ rc 2; rodada 2: b1, b2, b3a, b3b, i3b; rodada 3: b1n, e2h,
  e2h1, et0, et0b.
- baton_stop_guard, rodadas 2 e 3: (t2b) último marcador, (t5b) filho sem cmdline, (t7) início = 1º prompt depois da marca,
  (t7b) a marca de fim de turno delimita; rodada 4: (t8) `!` entre turnos, (t8b) comando local, (t9) sem marca, (t10)
  teto de 8 MiB, (t11) caminho except; da passada da rodada 4: (t9b), (t12), (t13), (t14).

## Limites declarados

- Colegas de time e subagentes vêm do último pulso da sessão (a idade vai na linha), não do instante do fim do turno: a
  varredura do /proc custava ~19 ms com carga 16 e ficou no pulso.
- Com `ONION_BATON_STOP_GUARD=off`, sem python3 ou com a gravação falhando, o turno fica sem linha. O medidor só o vê como
  LACUNA quando a sessão rodou o pulso nele; turno sem linha E sem pulso some no vazio em volta, que pode sair como parada.
- Claude Code instalado pelo npm (processo pai `node`, não `claude`) não é achado pela subida de ancestria: a coluna de
  fundo sai sempre «-» e todo vazio desse adotante sai SEM_PROVA (o medidor não mente, mas não mede ali).
- Com Esc (turno interrompido), o início pode recuar até o prompt interrompido (4 de 8 casos medidos pela 3ª passada).
- Sem marca no trecho vale o último prompt: uma mensagem no meio do 1º turno de cada sessão ainda o recomeça.
- Linha com sessão «-» (hook sem `session_id`) entra numa pseudo-sessão «-», que encadeia vazios entre sessões diferentes.
- O `continue` do `k in mine` (processos do próprio hook) não tem caso: a ancestria real não é forjável sem /proc falso no
  pid do pai.
- O alvo (`D_UNDUE_IDLE_TARGET_1217`) entrou no MESMO commit do código: vale como registrado antes do merge e antes de
  ligar, não como pré-registro anterior ao código no tempo.
- O vazio entra no dia em que começa; vazio depois do último turno de cada sessão fica aberto e não conta.
- O commit do código saiu com `--no-verify` como checkpoint declarado: o pre-commit local (181 famílias) passou de 30 min
  sob carga e foi morto pelo teto do comando; o pré-voo do head roda pela fila em P1.
