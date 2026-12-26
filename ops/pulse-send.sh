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
SESSIONS="${PULSE_SEND_SESSIONS:-$HOME/.claude/sessions}"
case "$TO" in ""|-*|*[!A-Za-z0-9._-]*) echo "✗ apelido de destino inválido"; exit 2 ;; esac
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

exec 9>>"$DIR/.lock" || fail 4 "não abri a trava"
if [ "$EVENT" = 1 ]; then flock 9; else flock -n 9 || { echo "· já há uma rodada em curso"; exit 0; }; fi

if [ "$EVENT" = 1 ]; then
  last="$(cat "$DIR/last-try" 2>/dev/null)"; case "$last" in ""|*[!0-9]*) last=0 ;; esac
  wait_s=$(( last + GAP - $(date +%s) ))
  [ "$wait_s" -le "$GAP" ] || wait_s="$GAP"      # relógio que andou para trás não prende a rodada
  [ "$wait_s" -le 0 ] || sleep "$wait_s"
  sig="$(signature)" || fail 4 "não li o estado das sessões"
  if [ "$sig" = "$(cat "$DIR/signature" 2>/dev/null)" ]; then echo "· nenhuma sessão mudou de estado"; exit 0; fi
else
  sig="$(signature)" || sig=""
fi
date +%s > "$DIR/last-try"

# O relógio só roda código revisado. O pulso confere a branch e as peças dele; as do envio são conferidas aqui: sem mudança
# por commitar, e nenhum commit que a origin/main não tenha.
if [ -n "${BATON_SNAPSHOT_REQUIRE_BRANCH:-}" ]; then
  git -C "$REPO" diff --quiet HEAD -- ops/pulse-share.py ops/pulse-send.sh || fail 4 "peça do envio com mudança por commitar"
  git -C "$REPO" merge-base --is-ancestor HEAD "origin/$BATON_SNAPSHOT_REQUIRE_BRANCH" || fail 4 "há commit fora da origin/$BATON_SNAPSHOT_REQUIRE_BRANCH"
fi

out="$(mktemp "$DIR/.payload.XXXXXX")" || fail 4 "mktemp falhou"
trap 'rm -f -- "$out"' EXIT
bash "$REPO/.claude/validation/baton-pulse.sh" "$REPO" --snapshot >/dev/null; rc=$?
[ "$rc" -eq 0 ] || fail 4 "o pulso não gravou o retrato (rc $rc)"
# o campo «ocupada» vai junto (liberado pelo maestro em 2026-12-26, SAC-1628); o recebedor antigo o recusa com «schema»,
# e aí o retrato vai uma vez sem ele: a cena fica na dúvida, em vez de parada
for with_busy in --busy ""; do
  python3 -I "$REPO/ops/pulse-share.py" pack $with_busy > "$out"; rc=$?
  [ "$rc" -eq 0 ] || fail 4 "o retrato não foi empacotado (rc $rc)"

  ans="$(timeout 40 ssh -T -o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=yes -o ClearAllForwardings=yes \
    -- "$TO" < "$out")"; rc=$?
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
echo "✓ enviado ($(wc -c < "$out") bytes$([ -n "$with_busy" ] || echo ", sem o campo ocupada: o recebedor de lá é antigo"))"
