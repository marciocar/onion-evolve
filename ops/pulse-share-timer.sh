#!/usr/bin/env bash
# pulse-share-timer.sh — liga, mostra e desliga o ENVIO do retrato desta máquina à outra (KG-vps-450): um timer DE USUÁRIO
# de 10 min e um aviso de mudança de estado, os dois rodando ops/pulse-send.sh. Core-only.
# Agendar é do maestro (MOAT, linha `ato` em ops/moat-targets.tsv): a sessão prepara, o maestro roda pelo `!`.
# Molde: ops/baton-pulse-timer.sh.
#
# Uso (o maestro, pelo `!`). SEM --apply é sempre dry-run:
#   ! bash ops/pulse-share-timer.sh status
#   ! bash ops/pulse-share-timer.sh install [--apply]
#   ! bash ops/pulse-share-timer.sh uninstall [--apply]     (o desfazer; o outro lado fica com o último retrato)
#
# ANTES DO INSTALL: a chave, o usuário e o recebedor na VPS são atos do maestro, um a um, em ops/pulse-share-setup.md, que
# também traz as provas de que a chave só grava o retrato e como desfazer tudo. O uninstall daqui não tira o acesso.
#
# Desenho:
#   · o CHECKOUT é o principal deste repo; com BATON_SNAPSHOT_REQUIRE_BRANCH=main, o pulso recusa rodar fora da main, e o
#     pulse-send.sh recusa peça do envio com mudança por commitar ou commit que a origin/main não tenha;
#   · onion-pulse-share.{service,timer}: 3 min depois do boot e a cada 10 min;
#   · onion-pulse-share-event.{service,path}: o .path vê a pasta ~/.claude/sessions; o service espera o intervalo mínimo
#     e só mede se algum estado mudou. StartLimitIntervalSec=0: sem isso, 5 avisos em 10 s derrubariam o .path;
#   · o install termina com um envio na hora e confere que o destino respondeu ok.
# PST_* existem só para a bancada: PST_REPO (o checkout) e PST_STATE (a pasta de estado), com systemctl falso no PATH.
set -uo pipefail
CMD="${1:-}"; shift || true
APPLY=0
for a in "$@"; do case "$a" in --apply) APPLY=1 ;; *) echo "✗ opção desconhecida: $a"; exit 2 ;; esac; done
case "$CMD" in install|uninstall|status) ;; *) echo "uso: $0 status | install [--apply] | uninstall [--apply]"; exit 2 ;; esac

if [ -n "${PST_REPO:-}" ]; then REPO="$PST_REPO"
else
  cd_="$(cd "$(dirname "$0")" && git rev-parse --path-format=absolute --git-common-dir)" || { echo "✗ RESULTADO: não achei o git deste repo"; exit 2; }
  REPO="$(dirname "$cd_")"
fi
UNITDIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
STATE="${PST_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/onion/pulse-share}"
SUT="$REPO/ops/pulse-send.sh"
N=onion-pulse-share
UNITS=("$N.service" "$N.timer" "$N-event.service" "$N-event.path")
[ -f "$SUT" ] || { echo "✗ RESULTADO: $SUT ausente (o checkout principal está na main atual?)"; exit 2; }
case "$REPO" in *[[:space:]%]*) echo "✗ RESULTADO: caminho do checkout com espaço ou %: a unit não aceita; nada mudou"; exit 2 ;; esac
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT

svc_text() { # <descrição> <argumento> <teto>
  cat <<EOF
# Gerado por ops/pulse-share-timer.sh (onion-evolve). Não editar: rode o ato de novo.
[Unit]
Description=$1
StartLimitIntervalSec=0

[Service]
Type=oneshot
Nice=10
CPUWeight=20
MemoryMax=512M
TimeoutStartSec=$3
WorkingDirectory=$REPO
Environment=PATH=%h/.local/bin:/usr/local/bin:/usr/bin:/bin
Environment=BATON_SNAPSHOT_REQUIRE_BRANCH=main
ExecStart=/usr/bin/bash $SUT$2
EOF
}
svc_text "Envio do retrato desta máquina (onion-evolve)" "" 400 > "$W/$N.service"
svc_text "Envio do retrato quando uma sessão muda de estado (onion-evolve)" " --event" 900 > "$W/$N-event.service"
cat > "$W/$N.timer" <<'EOF'
# Gerado por ops/pulse-share-timer.sh (onion-evolve). Não editar: rode o ato de novo.
[Unit]
Description=Envio do retrato desta máquina, a cada 10 min

[Timer]
OnBootSec=3min
OnUnitActiveSec=10min
AccuracySec=30s

[Install]
WantedBy=timers.target
EOF
cat > "$W/$N-event.path" <<'EOF'
# Gerado por ops/pulse-share-timer.sh (onion-evolve). Não editar: rode o ato de novo.
[Unit]
Description=Mudança de estado das sessões do Claude Code

[Path]
PathChanged=%h/.claude/sessions

[Install]
WantedBy=paths.target
EOF

show_state() {
  local u f
  for u in "${UNITS[@]}"; do
    if [ ! -f "$UNITDIR/$u" ]; then echo "   · $u: ausente"
    elif cmp -s "$UNITDIR/$u" "$W/$u"; then echo "   ✓ $u: igual ao que o ato grava"
    else echo "   ✗ $u: DIFERENTE do que o ato grava (rode o install)"; fi
  done
  for u in "$N.timer" "$N-event.path"; do
    echo "   · $u: $(systemctl --user is-enabled "$u" 2>/dev/null || true) / $(systemctl --user is-active "$u" 2>/dev/null || true)"
  done
  f="$STATE/last-ok"
  if [ -s "$f" ]; then echo "   · último envio aceito: há $(( ($(date +%s) - $(cat "$f")) / 60 )) min"
  else echo "   · último envio aceito: nenhum ainda"; fi
  [ -s "$STATE/last-fail" ] && echo "   · última falha: $(tr '\n' ' ' < "$STATE/last-fail")"
  return 0
}

echo "· checkout: $REPO · pasta de estado: $STATE"
case "$CMD" in
status)
  show_state
  echo "✓ RESULTADO: status medido" ;;
install)
  echo "· vai gravar em $UNITDIR (0644): ${UNITS[*]}"
  echo "· vai rodar: systemctl --user daemon-reload; um envio na hora; e, se ele for aceito, enable --now do timer e do .path"
  if [ "$APPLY" != 1 ]; then
    for u in "${UNITS[@]}"; do echo "--- $u"; cat "$W/$u"; done
    show_state
    echo "✓ RESULTADO: dry-run; para valer: install --apply"; exit 0; fi
  mkdir -p "$UNITDIR" || { echo "✗ RESULTADO: não criei $UNITDIR"; exit 1; }
  for u in "${UNITS[@]}"; do
    install -m 0644 "$W/$u" "$UNITDIR/$u" || { echo "✗ RESULTADO: a gravação de $u falhou"; exit 1; }
  done
  systemctl --user daemon-reload || { echo "✗ RESULTADO: daemon-reload falhou"; exit 1; }
  t0="$(date +%s)"; echo "· 1º envio (perto de um minuto)…"
  systemctl --user start "$N.service"; rc1=$?
  if [ "$rc1" -ne 0 ] || [ ! -s "$STATE/last-ok" ] || [ "$(cat "$STATE/last-ok")" -lt "$t0" ]; then
    show_state
    echo "✗ RESULTADO: o 1º envio não foi aceito (start rc $rc1); este ato não ligou nada, e o estado atual está acima. Confira os três blocos do ops/pulse-share-setup.md"
    exit 1
  fi
  systemctl --user enable --now "$N.timer" "$N-event.path" || { echo "✗ RESULTADO: o enable falhou"; exit 1; }
  show_state
  for u in "$N.timer" "$N-event.path"; do
    [ "$(systemctl --user is-active "$u" 2>/dev/null)" = active ] || { echo "✗ RESULTADO: $u não ficou ativo"; exit 1; }
  done
  echo "✓ RESULTADO: envio aceito, timer e aviso ligados; desfazer: uninstall --apply" ;;
uninstall)
  echo "· vai rodar: systemctl --user disable --now do timer e do .path; apagar as quatro units; daemon-reload e reset-failed"
  echo "· a chave e a linha dela na VPS NÃO saem daqui: siga o «Desfazer» do ops/pulse-share-setup.md"
  if [ "$APPLY" != 1 ]; then show_state; echo "✓ RESULTADO: dry-run; para valer: uninstall --apply"; exit 0; fi
  systemctl --user disable --now "$N.timer" "$N-event.path" 2>/dev/null || true
  systemctl --user stop "$N.service" "$N-event.service" 2>/dev/null || true
  for u in "${UNITS[@]}"; do rm -f "$UNITDIR/$u"; done
  systemctl --user daemon-reload || true
  systemctl --user reset-failed "${UNITS[@]}" 2>/dev/null || true
  for u in "${UNITS[@]}"; do
    [ ! -e "$UNITDIR/$u" ] || { echo "✗ RESULTADO: sobrou $u"; exit 1; }
    # sem resposta do systemd não se sabe: só o «desligado» dito por ele conta
    case "$(systemctl --user is-active "$u" 2>/dev/null)" in
      inactive|failed|unknown) ;;
      *) echo "✗ RESULTADO: não confirmei que $u parou; confira com systemctl --user status $u"; exit 1 ;;
    esac
  done
  echo "✓ RESULTADO: envio desligado; a linha da chave na VPS ainda dá acesso até você apagá-la" ;;
esac
