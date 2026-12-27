#!/usr/bin/env bash
# baton-pulse-timer.sh — liga, mostra e desliga o RELÓGIO do retrato do pulso da batuta (SAC-615): um timer DE USUÁRIO
# (systemctl --user; a conta tem linger) que a cada 10 min roda `baton-pulse.sh <core> --snapshot --pr-census` e regrava
# ~/.local/state/onion/baton/pulse-latest.{tsv,meta}, que o painel da vps-ops (tools/panel/gen-panel.py) lê sem rodar o
# pulso, e o censo de PRs que a mesa do maestro no 3D lê (KG-vps-572: ~/.local/state/onion/calls/decide-latest.tsv, com os
# repos de fora em foreign-repos.txt na mesma pasta). O uninstall não apaga o censo. Nível 0: só mede e grava o retrato (D_AUTOMATION_LEVELS_0_TO_2_SCHEDULED_1111). Agendar por relógio é do
# maestro (MOAT, linha `ato` em ops/moat-targets.tsv): a sessão prepara e ele autoriza com «pode rodar», ou roda pelo `!`.
# Molde: tools/acts/panel-timer.sh do onion-vps-ops.
#
# Uso (o maestro, pelo `!`). SEM --apply é sempre dry-run:
#   ! bash ops/baton-pulse-timer.sh status
#   ! bash ops/baton-pulse-timer.sh install [--apply]
#   ! bash ops/baton-pulse-timer.sh uninstall [--apply]     (o desfazer; o último retrato fica na pasta de estado)
#
# Uso pela sessão, com o «pode rodar» do maestro (2026-12-27; motor em .claude/utils/approval/, ato baton-pulse-timer):
#   bash ops/baton-pulse-timer.sh install|uninstall --one-touch-request   ensaia, confere as precondições e grava o pedido
#   (o maestro digita: pode rodar)
#   bash ops/baton-pulse-timer.sh install|uninstall --one-touch           confere a palavra, gasta-a no livro, executa e prova
#   A palavra amarra a sessão, o verbo, o repo, este script e o conteúdo: as units, os caminhos, o medidor e as units
#   que estavam instaladas na hora do pedido. Vale 10 min e um uso. O uso vai ao livro ANTES do efeito: se a sessão cair
#   no meio, a palavra já foi gasta e nada se repete sozinho. A prova é um `status` à parte, lido pelas linhas `state=`,
#   `snapshot_epoch=` e `snapshot_rc=`: PROVADO (rc 0; «com medição degradada» se o retrato saiu com rc diferente de 0), FALHOU (rc 1) ou DESCONHECIDO (rc 3: meça com o status antes de pedir de novo).
#   A 1ª medição leva até 300 s: rode o install com prazo maior que isso.
#   Aqui o checkout fora da main, ou com mudança não commitada no que a rodada executa, RECUSA (no --apply só avisa).
#   Este script e o motor têm de ser os de origin/main, byte a byte, no pedido e no uso. BPT_* recusa, salvo com a marca de
#   bancada ONION_BATON_TIMER_TEST=1, que sai escrita no pedido.
#   É conformidade, não fronteira de segurança (README do motor).
#
# Desenho:
#   · o CHECKOUT é o principal deste repo (o pai do git-common-dir: vale rodar de uma worktree); a unit roda o
#     baton-pulse.sh DELE, na branch em que ele estiver. Por isso a unit passa BATON_SNAPSHOT_REQUIRE_BRANCH=main: com
#     o checkout fora da main (ou com mudança não commitada no medidor) a rodada sai rc 4 sem medir e grava o motivo
#     no pulse-last-fail.meta; código não revisado nunca roda pelo relógio (refutador externo do #1860);
#   · o python3 da unit é o do PATH dela (/usr/bin/python3 nesta máquina); o install recusa se ele não importa yaml;
#   · units em ${XDG_CONFIG_HOME:-~/.config}/systemd/user: onion-baton-pulse.service (oneshot, Nice=10, CPUWeight=20,
#     MemoryMax=512M, TimeoutStartSec=300) e onion-baton-pulse.timer (3 min depois do boot e a cada 10 min).
#     Medido em 2026-12-07: uma rodada do --snapshot leva de 40 a 81 s, e a vps-ops mediu 139 MB no --tsv;
#   · o install termina com uma 1ª rodada na hora e confere que o pulse-latest.meta foi regravado agora.
# BPT_* existem só para a bancada (run_baton_pulse_selftests, casos tm1/tm2, e run_baton_timer_one_touch_selftests): BPT_REPO (o checkout), BPT_STATE (a pasta
# de estado), BPT_CALLS (a pasta do censo de PRs), BPT_UNIT_PATH (o PATH em que se confere o python3 da unit) e o systemctl falso no PATH. Limite: uma rodada manual em curso durante o install --apply segura a trava, o
# start sai sem regravar e o ato acusa «não regravou»; rode o status de novo depois dela.
set -uo pipefail
CMD="${1:-}"; shift || true
APPLY=0; MODE=""   # MODE: vazio | request | use
for a in "$@"; do case "$a" in --apply) APPLY=1 ;;
  --one-touch-request|--one-touch) [ -z "$MODE" ] || { echo "✗ --one-touch-request pede e --one-touch usa: uma de cada vez"; exit 2; }
    MODE=use; [ "$a" = --one-touch ] || MODE=request ;;
  *) echo "✗ opção desconhecida: $a"; exit 2 ;; esac; done
case "$CMD" in install|uninstall|status) ;; *) echo "uso: $0 status | install [--apply] | uninstall [--apply] (ou --one-touch-request / --one-touch)"; exit 2 ;; esac
[ -z "$MODE" ] || { [ "$APPLY" = 0 ] && [ "$CMD" != status ]; } || { echo "✗ o «pode rodar» vale só para install e uninstall, sem --apply; nada mudou"; exit 2; }

# «pode rodar» de verdade não aceita desvio: BPT_* só com a marca de bancada, que aparece no texto do pedido
BENCH="${ONION_BATON_TIMER_TEST:-}"
[ -z "$MODE" ] || [ "$BENCH" = 1 ] || [ -z "$(compgen -v BPT_)" ] || { echo "✗ RESULTADO: BPT_* é só da bancada (ONION_BATON_TIMER_TEST=1): o «pode rodar» não aceita; nada mudou"; exit 2; }
SELF="$(cd "$(dirname "$0")" && pwd -P)/$(basename "$0")"
ENGINE="$(dirname "$(dirname "$SELF")")/.claude/utils/approval/one_touch.py"
if [ -n "${BPT_REPO:-}" ]; then REPO="$BPT_REPO"
else
  cd_="$(cd "$(dirname "$0")" && git rev-parse --path-format=absolute --git-common-dir)" || { echo "✗ RESULTADO: não achei o git deste repo"; exit 2; }
  REPO="$(dirname "$cd_")"
fi
UNITDIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
STATE="${BPT_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/onion/baton}"
CALLS="${BPT_CALLS:-${XDG_STATE_HOME:-$HOME/.local/state}/onion/calls}"
SUT="$REPO/.claude/validation/baton-pulse.sh"
SVC=onion-baton-pulse.service; TMR=onion-baton-pulse.timer
[ -f "$SUT" ] || { echo "✗ RESULTADO: $SUT ausente"; exit 2; }
case "$REPO" in *[[:space:]]*) echo "✗ RESULTADO: caminho do checkout com espaço: a unit não aceita; nada mudou"; exit 2 ;; esac
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT

svc_text() {
  cat <<EOF
# Gerado por ops/baton-pulse-timer.sh (onion-evolve). Não editar: rode o ato de novo.
[Unit]
Description=Retrato do pulso da batuta para o painel (onion-evolve, nível 0: só mede)

[Service]
Type=oneshot
Nice=10
CPUWeight=20
MemoryMax=512M
TimeoutStartSec=300
WorkingDirectory=$REPO
# o PATH do systemd --user não tem ~/.local/bin, onde mora o «claude»: sem ele o pulso não lê a lista de peers
# (achado do refutador do SAC-615, medido: o retrato saía com «lista de peers NÃO MEDIDA» e rc=0)
Environment=PATH=%h/.local/bin:/usr/local/bin:/usr/bin:/bin
Environment=BATON_SNAPSHOT_REQUIRE_BRANCH=main
ExecStart=/usr/bin/bash $SUT $REPO --snapshot --pr-census
EOF
}
tmr_text() {
  cat <<'EOF'
# Gerado por ops/baton-pulse-timer.sh (onion-evolve). Não editar: rode o ato de novo.
[Unit]
Description=Retrato do pulso da batuta, a cada 10 min

[Timer]
OnBootSec=3min
OnUnitActiveSec=10min
AccuracySec=30s

[Install]
WantedBy=timers.target
EOF
}
# o medidor do checkout conhece a flag que a unit passa? O velho sairia rc 2 em toda rodada, e o retrato pararia
knows_census() { grep -qE '^[[:space:]]*--pr-census\)' "$SUT"; }
show_state() {
  local u
  knows_census || echo "   ✗ o medidor do checkout não conhece --pr-census: atualize o checkout antes do install"
  grep -qsE '^[[:space:]]*[^#[:space:]]' "$CALLS/foreign-repos.txt" || echo "   ⚠️ sem repo de fora em $CALLS/foreign-repos.txt (um dono/nome por linha): o censo sai parcial e a mesa, degradada"
  for u in "$SVC" "$TMR"; do
    if [ ! -f "$UNITDIR/$u" ]; then echo "   · $u: ausente"
    elif cmp -s "$UNITDIR/$u" "$W/$u"; then echo "   ✓ $u: igual ao que o ato grava"
    else echo "   ✗ $u: DIFERENTE do que o ato grava (rode o install)"; fi
  done
  if [ -s "$STATE/pulse-latest.meta" ]; then
    echo "   · retrato: $(tr '\n' ' ' < "$STATE/pulse-latest.meta")(arquivo há $(( ($(date +%s) - $(stat -c %Y "$STATE/pulse-latest.meta")) / 60 )) min)"
  else echo "   · retrato: nenhum ainda"; fi
  [ -s "$STATE/pulse-last-fail.meta" ] && echo "   · última falha: $(tr '\n' ' ' < "$STATE/pulse-last-fail.meta")"
  echo "   · timer: $(systemctl --user is-enabled "$TMR" 2>/dev/null || true) / $(systemctl --user is-active "$TMR" 2>/dev/null || true)"
  if [ -f "$UNITDIR/$SVC" ]; then echo "   · última rodada: rc $(systemctl --user show -p ExecMainStatus --value "$SVC" 2>/dev/null || echo '?')"
  else echo "   · última rodada: — (unit ausente)"; fi
  echo "   state=$(measure_state)"
  echo "   snapshot_epoch=$(stat -c %Y "$STATE/pulse-latest.meta" 2>/dev/null || echo 0)"
  echo "   snapshot_rc=$(awk -F= '$1 == "rc" { print $2; exit }' "$STATE/pulse-latest.meta" 2>/dev/null)"
}
# o estado inteiro numa palavra: on (as 2 units iguais às do ato, timer ligado e ativo) · off (nenhuma unit, timer inativo)
# · partial (o resto) · unknown (o systemctl não respondeu: não sei, e não digo que falhou)
measure_state() {
  local a e same=0 gone=0 u
  a="$(systemctl --user is-active "$TMR" 2>/dev/null)"; e="$(systemctl --user is-enabled "$TMR" 2>/dev/null)"
  for u in "$SVC" "$TMR"; do
    if [ ! -e "$UNITDIR/$u" ]; then gone=$((gone+1)); elif cmp -s "$UNITDIR/$u" "$W/$u"; then same=$((same+1)); fi
  done
  case "$a" in ""|unknown) echo unknown; return ;; esac
  if [ "$same" = 2 ] && [ "$a" = active ] && [ "$e" = enabled ]; then echo on
  elif [ "$gone" = 2 ] && [ "$a" = inactive ]; then echo off
  elif [ "$same" = 2 ] && [ -z "$e" ]; then echo unknown
  else echo partial; fi
}

# ── «PODE RODAR» (2026-12-27) ──
no() { echo "✗ RESULTADO: $1; nada mudou"; exit 2; }
# o que a palavra autoriza, em um hash: os caminhos, as units que o ato grava, o medidor que elas rodam e as units de agora
content_sha() {
  { printf '%s\n' "$REPO" "$UNITDIR" "$STATE" "$CALLS" "bench=$BENCH"
    sha256sum < "$W/$SVC"; sha256sum < "$W/$TMR"; sha256sum < "$SUT"
    for u in "$SVC" "$TMR"; do if [ -e "$UNITDIR/$u" ]; then sha256sum < "$UNITDIR/$u" || echo ilegível; else echo ausente; fi; done
  } | sha256sum | cut -d' ' -f1
}
engine() {   # $1 = request | verify; o resto = argumentos a mais
  local sub="$1"; shift
  python3 -I "$ENGINE" "$sub" --act baton-pulse-timer --verb "$CMD" --repo "$(git -C "$REPO" remote get-url origin 2>/dev/null)" \
    --content "$(content_sha)" --session "${CLAUDE_CODE_SESSION_ID:-}" --script "$SELF" "$@"
}
# o arquivo que roda é o de origin/main, byte a byte (a mesma régua do merge alheio delegado): a cópia editada na árvore não é
# a revisada. $1 = arquivo; $2 = caminho no repo
is_main() {
  local mine main d; d="$(dirname "$SELF")"
  mine="$(git -C "$d" hash-object -- "$1" 2>/dev/null)"; main="$(git -C "$d" rev-parse -q --verify "origin/main:$2" 2>/dev/null)"
  [ -n "$mine" ] && [ "$mine" = "$main" ]
}
one_touch_ready() {   # as precondições a mais do «pode rodar»; valem no pedido e de novo no uso
  [ -f "$ENGINE" ] || no "sem o motor da autorização (.claude/utils/approval/one_touch.py)"
  [ -n "${CLAUDE_CODE_SESSION_ID:-}" ] || no "sem CLAUDE_CODE_SESSION_ID não sei qual sessão pede (no seu terminal, use --apply)"
  is_main "$SELF" ops/baton-pulse-timer.sh || no "este ops/baton-pulse-timer.sh difere do de origin/main: rode de um checkout em dia com origin/main (git fetch e git pull)"
  is_main "$ENGINE" .claude/utils/approval/one_touch.py || no "o motor da autorização (one_touch.py) difere do de origin/main: rode de um checkout em dia com origin/main (git fetch e git pull)"
  if [ "$CMD" = install ]; then
    [ "$(git -C "$REPO" symbolic-ref -q --short HEAD 2>/dev/null)" = main ] || no "o checkout não está na main: a 1ª medição sairia rc 4"
    git -C "$REPO" diff --quiet HEAD -- .claude/validation .claude/utils ops/load-lease.sh 2>/dev/null \
      || no "o checkout tem mudança não commitada no que a rodada executa: a 1ª medição sairia rc 4"
  else
    [ -e "$UNITDIR/$SVC" ] || [ -e "$UNITDIR/$TMR" ] || no "não há relógio instalado para desligar"
  fi
}
one_touch_request() {
  one_touch_ready; local o co="$REPO" old=false
  # o maestro lê qual checkout o relógio vai rodar; no uninstall, qual a unit gravada roda hoje
  if [ "$CMD" = uninstall ]; then co="$(sed -n 's/^WorkingDirectory=//p' "$UNITDIR/$SVC" 2>/dev/null | head -n1)"
  elif [ -e "$UNITDIR/$SVC" ] || [ -e "$UNITDIR/$TMR" ]; then old=true; fi
  o="$(engine request --checkout "$co" --replaces "$old" --bench "$BENCH" --run "bash $(printf '%q' "$SELF") $CMD --one-touch")" || no "não gravei o pedido: ${o#✗ }"
  printf '%s\n' "$o"; exit 0
}
one_touch_run() {
  one_touch_ready; local o rc t0 seen st at mrc
  o="$(engine verify)"; rc=$?
  [ "$rc" != 3 ] || python3 -I "$ENGINE" consume --session "$CLAUDE_CODE_SESSION_ID" --outcome "refused: content changed" >/dev/null
  [ "$rc" = 0 ] || no "«pode rodar» recusado: ${o#✗ } Antes de pedir de novo, meça com o status"
  echo "$o"
  # o livro ANTES do efeito: queda daqui em diante deixa a palavra gasta, nunca um segundo uso
  o="$(python3 -I "$ENGINE" consume --session "$CLAUDE_CODE_SESSION_ID" --outcome used)" || no "«pode rodar»: ${o#✗ }"
  echo "$o"; t0="$(date +%s)"
  "do_$CMD"; rc=$?
  echo "· prova: status à parte"
  seen="$(bash "$SELF" status)"
  st="$(awk -F= '$1 ~ /^ *state$/ { print $2 }' <<< "$seen")"; at="$(awk -F= '$1 ~ /^ *snapshot_epoch$/ { print $2 }' <<< "$seen")"
  mrc="$(awk -F= '$1 ~ /^ *snapshot_rc$/ { print $2 }' <<< "$seen")"
  case "$CMD:$st" in
    install:on) [ "${at:-0}" -ge "$t0" ] || { echo "✗ RESULTADO: FALHOU: o timer está ligado, mas a 1ª medição não gravou o retrato"; exit 1; } ;;
    uninstall:off) ;;
    *:on|*:off|*:partial) echo "✗ RESULTADO: FALHOU: a leitura à parte viu state=$st"; exit 1 ;;
    *) echo "✗ RESULTADO: DESCONHECIDO: a leitura à parte não respondeu; não repita, meça com o status"; exit 3 ;;
  esac
  [ "$rc" = 0 ] || { echo "✗ RESULTADO: DESCONHECIDO: o ato saiu rc $rc, mas a leitura à parte viu state=$st; não repita, meça com o status"; exit 3; }
  [ "$CMD" != install ] || [ "$mrc" = 0 ] || { echo "✓ RESULTADO: PROVADO com medição degradada (rc ${mrc:-ausente}): o relógio está ligado; o motivo está no retrato, acima"; exit 0; }
  echo "✓ RESULTADO: PROVADO: state=$st pela leitura à parte"; exit 0
}

# ── O EFEITO: um caminho só, do --apply e do --one-touch ──
do_install() {
  local t0 rc1 mrc
  mkdir -p "$UNITDIR" || { echo "✗ RESULTADO: não criei $UNITDIR"; return 1; }
  install -m 0644 "$W/$SVC" "$UNITDIR/$SVC" && install -m 0644 "$W/$TMR" "$UNITDIR/$TMR" \
    || { echo "✗ RESULTADO: a gravação falhou"; return 1; }
  systemctl --user daemon-reload || { echo "✗ RESULTADO: daemon-reload falhou"; return 1; }
  systemctl --user enable --now "$TMR" || { echo "✗ RESULTADO: o enable do timer falhou"; return 1; }
  t0="$(date +%s)"; echo "· 1ª rodada…"
  systemctl --user start "$SVC"; rc1=$?
  show_state
  [ "$(systemctl --user is-active "$TMR" 2>/dev/null)" = active ] || { echo "✗ RESULTADO: o timer não ficou ativo"; return 1; }
  [ -s "$STATE/pulse-latest.meta" ] && [ "$(stat -c %Y "$STATE/pulse-latest.meta")" -ge "$t0" ] \
    || { echo "✗ RESULTADO: a 1ª rodada não regravou o retrato (start rc $rc1)"; return 1; }
  mrc="$(awk -F= '$1 == "rc" { print $2; exit }' "$STATE/pulse-latest.meta")"
  [ "$mrc" = 0 ] || echo "   ⚠️ o retrato saiu com rc=$mrc ($(awk -F= '$1 == "degraded" { print $2; exit }' "$STATE/pulse-latest.meta")): o painel o pinta de vermelho"
  echo "✓ RESULTADO: timer ativo e retrato gravado agora em $STATE (rc=$mrc no meta); desfazer: uninstall --apply"
}
do_uninstall() {
  systemctl --user disable --now "$TMR" 2>/dev/null || true
  rm -f "$UNITDIR/$SVC" "$UNITDIR/$TMR"
  systemctl --user daemon-reload || true
  systemctl --user reset-failed "$SVC" "$TMR" 2>/dev/null || true
  [ ! -e "$UNITDIR/$TMR" ] && [ ! -e "$UNITDIR/$SVC" ] && [ "$(systemctl --user is-active "$TMR" 2>/dev/null)" != active ] \
    || { echo "✗ RESULTADO: sobrou peça"; show_state; return 1; }
  echo "✓ RESULTADO: timer e units removidos; o retrato ficou"
}

svc_text >"$W/$SVC"; tmr_text >"$W/$TMR"
echo "· checkout: $REPO · pasta de estado: $STATE"
case "$CMD" in
status)
  show_state
  echo "✓ RESULTADO: status medido" ;;
install)
  if ! knows_census; then echo "✗ RESULTADO: $SUT não conhece --pr-census (checkout desatualizado); nada mudou, a unit atual fica"; exit 2; fi
  echo "· vai gravar: $UNITDIR/$SVC e $UNITDIR/$TMR (0644)"
  echo "· vai rodar: systemctl --user daemon-reload; enable --now $TMR; start $SVC (a 1ª rodada, na hora, até 300 s)"
  if PATH="${BPT_UNIT_PATH:-$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin}" python3 -I -c 'import yaml' 2>/dev/null; then echo "· python3 -I da unit importa yaml"
  else echo "✗ RESULTADO: o python3 do PATH da unit não importa yaml (o pulso sairia rc 2); nada mudou"; exit 2; fi
  br="$(git -C "$REPO" symbolic-ref -q --short HEAD 2>/dev/null || echo '(HEAD destacado)')"
  [ "$br" = main ] || echo "   ⚠️ o checkout está em $br: até voltar à main, cada rodada sai rc 4 sem medir"
  [ "$MODE" != use ] || one_touch_run
  if [ "$APPLY" != 1 ]; then echo "--- $SVC"; cat "$W/$SVC"; echo "--- $TMR"; cat "$W/$TMR"; show_state
    [ "$MODE" != request ] || one_touch_request
    echo "✓ RESULTADO: dry-run; para valer: install --apply"; exit 0; fi
  do_install; exit $? ;;
uninstall)
  echo "· vai rodar: systemctl --user disable --now $TMR; apagar $UNITDIR/$SVC e $UNITDIR/$TMR; daemon-reload e reset-failed"
  echo "· o último retrato fica em $STATE (o painel o acusa parado depois de 25 min)"
  [ "$MODE" != use ] || one_touch_run
  if [ "$APPLY" != 1 ]; then show_state; [ "$MODE" != request ] || one_touch_request; echo "✓ RESULTADO: dry-run; para valer: uninstall --apply"; exit 0; fi
  do_uninstall; exit $? ;;
esac
