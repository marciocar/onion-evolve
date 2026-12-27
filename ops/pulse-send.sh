#!/usr/bin/env bash
# pulse-send.sh — mede o pulso desta máquina e manda o retrato mínimo (ops/pulse-share.py) à outra, por SSH. Core-only.
#
#   pulse-send.sh            uma rodada: mede, empacota e envia (o relógio de 10 min)
#   pulse-send.sh --event    a mesma rodada, só se o estado de alguma sessão mudou desde a última
#
# Só envia: não cria chave, não lê chave e não agenda. Quem liga é o maestro, por ops/pulse-share-timer.sh.
# O DESTINO é um apelido do ~/.ssh/config desta máquina (PULSE_SEND_TO, padrão onion-pulse): endereço, usuário e chave
# moram lá, nunca aqui. Do outro lado, a linha da chave fixa o comando do recebedor; o que este script pede não conta.
#
# --event: o Claude Code grava ~/.claude/sessions/<pid>.json a cada mudança de estado. A assinatura é só id e estado de
# cada sessão, sem conteúdo. Ela existe porque medir também toca aquela pasta: sem comparar, uma rodada chamaria a outra.
# Entre duas medidas passam ao menos PULSE_SEND_GAP segundos (180): a rodada ESPERA o que falta e mede no fim, então a
# última mudança nunca se perde. Um pulso leva perto de um minuto.
#
# O RECADO DA ESPERA (SAC-1688): quem espera o maestro, sim ou não por sessão, e o número de perguntas. A medida leva menos de
# um segundo, então ele não espera o pulso: sai no começo da rodada e, a cada WAITS_EVERY segundos, durante a espera e durante
# o pulso, sempre que a resposta mudou; sem mudança, é renovado depois de WAITS_RENEW. Falha dele não derruba a rodada: o de lá
# envelhece e vira «não medida». O recebedor antigo o recusa, e aí ele só é tentado de novo na rodada do relógio.
#
# rc  0 enviado, ou nada a fazer (o motivo sai no stdout) · 2 uso · 3 o destino recusou · 4 falhou aqui ou na rede
# Falha não apaga nada do outro lado: o último retrato fica lá e envelhece à vista. A última falha fica em last-fail.
set -uo pipefail
EVENT=0
case "${1:-}" in "") ;; --event) EVENT=1 ;; *) echo "uso: $0 [--event]"; exit 2 ;; esac
[ $# -le 1 ] || { echo "uso: $0 [--event]"; exit 2; }

REPO="$(cd "$(dirname "$0")/.." && pwd)" || exit 4
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}/onion"
DIR="$STATE_HOME/pulse-share"
TO="${PULSE_SEND_TO:-onion-pulse}"
GAP="${PULSE_SEND_GAP:-180}"
WAITS_EVERY="${PULSE_SEND_WAITS_EVERY:-5}" WAITS_RENEW=300
SESSIONS="${PULSE_SEND_SESSIONS:-$HOME/.claude/sessions}"
case "$TO" in ""|-*|*[!A-Za-z0-9._-]*) echo "✗ apelido de destino inválido"; exit 2 ;; esac
case "$WAITS_EVERY" in ""|0|*[!0-9]*) echo "✗ PULSE_SEND_WAITS_EVERY inválido"; exit 2 ;; esac
case "$GAP" in ""|*[!0-9]*) echo "✗ PULSE_SEND_GAP inválido"; exit 2 ;; esac

umask 077
mkdir -p "$DIR" || { echo "✗ não criei $DIR"; exit 4; }

fail() { # <rc> <motivo>
  printf 'at=%s\nrc=%s\nreason=%s\n' "$(date +%s)" "$1" "$2" > "$DIR/last-fail"
  echo "✗ $2"; exit "$1"
}

signature() {
  python3 -I - "$SESSIONS" <<'PY'
import glob, hashlib, json, os, sys
rows = []
for path in glob.glob(os.path.join(sys.argv[1], "*.json")):
    try:
        with open(path, encoding="utf-8") as fh:
            d = json.load(fh)
        os.kill(int(d["pid"]), 0)
    except PermissionError:
        pass
    except (OSError, ValueError, KeyError, TypeError):
        continue
    rows.append(f'{d.get("sessionId")} {d.get("status")}')
print(hashlib.sha256("\n".join(sorted(rows)).encode()).hexdigest())
PY
}

send_to() { # <arquivo> <segundos>
  timeout "$2" ssh -T -o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=yes -o ClearAllForwardings=yes -- "$TO" < "$1"
}

waits_now() { # manda o recado se a resposta mudou, se é hora de renovar ou se não se sabe o que foi mandado
  local said prev at=0 ans rc
  [ ! -e "$DIR/waits-old" ] || return 0
  python3 -I "$REPO/ops/pulse-share.py" waits > "$note" 2>/dev/null || return 0      # não mediu: não manda, e o de lá envelhece
  said="$(sed -E 's/"measured_at":[0-9]+,//' "$note")"
  prev="$(cat "$DIR/waits-said" 2>/dev/null)"
  [ ! -e "$DIR/waits-said" ] || at="$(stat -c %Y "$DIR/waits-said")"
  [ "$said" != "$prev" ] || [ $(( $(date +%s) - at )) -ge "$WAITS_RENEW" ] || return 0
  ans="$(send_to "$note" 20)"; rc=$?
  case "$rc:$ans" in
    0:ok) printf '%s\n' "$said" > "$DIR/waits-said"; echo "✓ recado da espera enviado" ;;
    "3:refused schema") : > "$DIR/waits-old"; echo "· o recebedor de lá não conhece o recado da espera" ;;
    *) rm -f -- "$DIR/waits-said" ;;      # não se sabe se chegou: a próxima volta manda de novo
  esac
}

waits_until() { # <hora>: espera até ela, atenta ao recado
  local left
  while left=$(( $1 - $(date +%s) )); [ "$left" -gt 0 ]; do
    sleep "$(( left < WAITS_EVERY ? left : WAITS_EVERY ))"; waits_now
  done
}

exec 9>>"$DIR/.lock" || fail 4 "não abri a trava"
if [ "$EVENT" = 1 ]; then flock 9; else flock -n 9 || { echo "· já há uma rodada em curso"; exit 0; }; fi

# O relógio só roda código revisado. O pulso confere a branch e as peças dele; as do envio são conferidas aqui: sem mudança
# por commitar, e nenhum commit que a origin/main não tenha.
if [ -n "${BATON_SNAPSHOT_REQUIRE_BRANCH:-}" ]; then
  git -C "$REPO" diff --quiet HEAD -- ops/pulse-share.py ops/pulse-send.sh .claude/utils/scene \
    .claude/utils/orchestration/maestro-ask.sh .claude/utils/orchestration/session-liveness.sh \
    || fail 4 "peça do envio com mudança por commitar"
  git -C "$REPO" merge-base --is-ancestor HEAD "origin/$BATON_SNAPSHOT_REQUIRE_BRANCH" || fail 4 "há commit fora da origin/$BATON_SNAPSHOT_REQUIRE_BRANCH"
fi

out="$(mktemp "$DIR/.payload.XXXXXX")" && note="$(mktemp "$DIR/.payload.XXXXXX")" || fail 4 "mktemp falhou"
pulse=""
finish() { # o pulso roda em grupo próprio: sem isto, a rodada interrompida o deixaria órfão
  rm -f -- "$out" "$note"
  [ -z "$pulse" ] || kill -- "-$pulse" 2>/dev/null || kill "$pulse" 2>/dev/null
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
[ "$EVENT" = 1 ] || rm -f -- "$DIR/waits-old"      # a cada rodada do relógio, o recebedor de lá pode já ser o novo
waits_now

if [ "$EVENT" = 1 ]; then
  last="$(cat "$DIR/last-try" 2>/dev/null)"; case "$last" in ""|*[!0-9]*) last=0 ;; esac
  wait_s=$(( last + GAP - $(date +%s) ))
  [ "$wait_s" -le "$GAP" ] || wait_s="$GAP"      # relógio que andou para trás não prende a rodada
  [ "$wait_s" -le 0 ] || waits_until "$(( $(date +%s) + wait_s ))"
  sig="$(signature)" || fail 4 "não li o estado das sessões"
  if [ "$sig" = "$(cat "$DIR/signature" 2>/dev/null)" ]; then echo "· nenhuma sessão mudou de estado"; exit 0; fi
else
  sig="$(signature)" || sig=""
fi
date +%s > "$DIR/last-try"

setsid bash "$REPO/.claude/validation/baton-pulse.sh" "$REPO" --snapshot >/dev/null 9>&- & pulse=$!      # sem a trava: ela é da rodada
while kill -0 "$pulse" 2>/dev/null; do
  for (( i = 0; i < WAITS_EVERY; i++ )); do kill -0 "$pulse" 2>/dev/null || break; sleep 1; done
  waits_now
done
wait "$pulse"; rc=$?; pulse=""
[ "$rc" -eq 0 ] || fail 4 "o pulso não gravou o retrato (rc $rc)"
# o campo «ocupada» vai junto (liberado pelo maestro em 2026-12-26, SAC-1628); o recebedor antigo o recusa com «schema»,
# e aí o retrato vai uma vez sem ele: a cena fica na dúvida, em vez de parada
for with_busy in --busy ""; do
  python3 -I "$REPO/ops/pulse-share.py" pack $with_busy > "$out"; rc=$?
  [ "$rc" -eq 0 ] || fail 4 "o retrato não foi empacotado (rc $rc)"

  ans="$(send_to "$out" 40)"; rc=$?
  [ "$rc:$ans" = "3:refused schema" ] || break
done
[[ "$ans" =~ ^(ok|refused\ [a-z-]{1,30})$ ]] || ans="resposta estranha"   # o texto do outro lado não vai cru à tela nem ao last-fail
case "$rc:$ans" in
  0:ok) ;;
  3:"refused "*) fail 3 "o destino recusou o retrato (${ans#refused })" ;;
  *) fail 4 "o envio falhou (rc $rc)" ;;
esac
# a assinatura é a de ANTES da medida, e só fica depois do envio: mudança no meio, ou envio que falhou, dispara de novo
printf '%s\n' "$sig" > "$DIR/signature"
date +%s > "$DIR/last-ok"
waits_now      # o que mudou enquanto o retrato ia
echo "✓ enviado ($(wc -c < "$out") bytes$([ -n "$with_busy" ] || echo ", sem o campo ocupada: o recebedor de lá é antigo"))"
