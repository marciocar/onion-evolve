#!/usr/bin/env bash
# baton-pulse-timer.sh — liga, mostra e desliga o RELÓGIO do retrato do pulso da batuta (SAC-615): um timer DE USUÁRIO
# (systemctl --user; a conta tem linger) que a cada 10 min roda `baton-pulse.sh <core> --snapshot --pr-census` e regrava
# ~/.local/state/onion/baton/pulse-latest.{tsv,meta}, que o painel da vps-ops (tools/panel/gen-panel.py) lê sem rodar o
# pulso, e o censo de PRs que a mesa do maestro no 3D lê (KG-vps-572: ~/.local/state/onion/calls/decide-latest.tsv, com os
# repos de fora em foreign-repos.txt na mesma pasta). O uninstall não apaga o censo. Nível 0: só mede e grava o retrato (D_AUTOMATION_LEVELS_0_TO_2_SCHEDULED_1111). Agendar por relógio é do
# maestro (MOAT, linha `ato` em ops/moat-targets.tsv): a sessão prepara, o maestro roda pelo `!`.
# Molde: tools/acts/panel-timer.sh do onion-vps-ops.
#
# Uso (o maestro, pelo `!`). SEM --apply é sempre dry-run:
#   ! bash ops/baton-pulse-timer.sh status
#   ! bash ops/baton-pulse-timer.sh install [--apply]
#   ! bash ops/baton-pulse-timer.sh uninstall [--apply]     (o desfazer; o último retrato fica na pasta de estado)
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
# BPT_* existem só para a bancada (run_baton_pulse_selftests, casos tm1/tm2): BPT_REPO (o checkout), BPT_STATE (a pasta
# de estado), BPT_CALLS (a pasta do censo de PRs), BPT_UNIT_PATH (o PATH em que se confere o python3 da unit) e o systemctl falso no PATH. Limite: uma rodada manual em curso durante o install --apply segura a trava, o
# start sai sem regravar e o ato acusa «não regravou»; rode o status de novo depois dela.
set -uo pipefail
CMD="${1:-}"; shift || true
APPLY=0
for a in "$@"; do case "$a" in --apply) APPLY=1 ;; *) echo "✗ opção desconhecida: $a"; exit 2 ;; esac; done
case "$CMD" in install|uninstall|status) ;; *) echo "uso: $0 status | install [--apply] | uninstall [--apply]"; exit 2 ;; esac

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
  if [ "$APPLY" != 1 ]; then echo "--- $SVC"; cat "$W/$SVC"; echo "--- $TMR"; cat "$W/$TMR"; show_state
    echo "✓ RESULTADO: dry-run; para valer: install --apply"; exit 0; fi
  mkdir -p "$UNITDIR" || { echo "✗ RESULTADO: não criei $UNITDIR"; exit 1; }
  install -m 0644 "$W/$SVC" "$UNITDIR/$SVC" && install -m 0644 "$W/$TMR" "$UNITDIR/$TMR" \
    || { echo "✗ RESULTADO: a gravação falhou"; exit 1; }
  systemctl --user daemon-reload || { echo "✗ RESULTADO: daemon-reload falhou"; exit 1; }
  systemctl --user enable --now "$TMR" || { echo "✗ RESULTADO: o enable do timer falhou"; exit 1; }
  t0="$(date +%s)"; echo "· 1ª rodada…"
  systemctl --user start "$SVC"; rc1=$?
  show_state
  [ "$(systemctl --user is-active "$TMR" 2>/dev/null)" = active ] || { echo "✗ RESULTADO: o timer não ficou ativo"; exit 1; }
  [ -s "$STATE/pulse-latest.meta" ] && [ "$(stat -c %Y "$STATE/pulse-latest.meta")" -ge "$t0" ] \
    || { echo "✗ RESULTADO: a 1ª rodada não regravou o retrato (start rc $rc1)"; exit 1; }
  mrc="$(awk -F= '$1 == "rc" { print $2; exit }' "$STATE/pulse-latest.meta")"
  [ "$mrc" = 0 ] || echo "   ⚠️ o retrato saiu com rc=$mrc ($(awk -F= '$1 == "degraded" { print $2; exit }' "$STATE/pulse-latest.meta")): o painel o pinta de vermelho"
  echo "✓ RESULTADO: timer ativo e retrato gravado agora em $STATE (rc=$mrc no meta); desfazer: uninstall --apply" ;;
uninstall)
  echo "· vai rodar: systemctl --user disable --now $TMR; apagar $UNITDIR/$SVC e $UNITDIR/$TMR; daemon-reload e reset-failed"
  echo "· o último retrato fica em $STATE (o painel o acusa parado depois de 25 min)"
  if [ "$APPLY" != 1 ]; then show_state; echo "✓ RESULTADO: dry-run; para valer: uninstall --apply"; exit 0; fi
  systemctl --user disable --now "$TMR" 2>/dev/null || true
  rm -f "$UNITDIR/$SVC" "$UNITDIR/$TMR"
  systemctl --user daemon-reload || true
  systemctl --user reset-failed "$SVC" "$TMR" 2>/dev/null || true
  [ ! -e "$UNITDIR/$TMR" ] && [ ! -e "$UNITDIR/$SVC" ] && [ "$(systemctl --user is-active "$TMR" 2>/dev/null)" != active ] \
    || { echo "✗ RESULTADO: sobrou peça"; show_state; exit 1; }
  echo "✓ RESULTADO: timer e units removidos; o retrato ficou" ;;
esac
