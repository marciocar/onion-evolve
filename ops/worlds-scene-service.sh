#!/usr/bin/env bash
# worlds-scene-service.sh — instala, mostra, volta e desliga a CENA do mundo 3D público (KG-vps-605): um serviço DE
# USUÁRIO (systemctl --user; a conta tem linger) que roda o scene_server.py em 127.0.0.1:4182, só leitura e SEM
# --operator (a visão pública do bloco `calls`, sem `label`). A página (onion-vps-ops) o lê pelo loopback; quem fala com
# a internet é o Caddy (ops/caddy/conf.d/worlds.caddy). Passo a passo: docs/onion/worlds-door-card.md.
# «Visão pública» aqui é só o `calls`: a cena ainda traz id de sessão, de nó e de card, e títulos. Quem os tira é o modo
# público da página, por lista de campos permitidos. Nunca aponte o Caddy direto para esta porta.
# Pôr serviço no ar é ato do maestro (MOAT, linha `ato` em ops/moat-targets.tsv): a sessão ensaia, o maestro aplica.
#
# Uso (o maestro, pelo `!`). SEM --apply é sempre ensaio:
#   ! bash ops/worlds-scene-service.sh status
#   ! bash ops/worlds-scene-service.sh install [--sha <ref>] [--scene <cena.yaml>] [--apply]
#   ! bash ops/worlds-scene-service.sh rollback [--apply]      (volta à cópia anterior; rodar de novo desfaz a volta)
#   ! bash ops/worlds-scene-service.sh uninstall [--apply]     (as cópias ficam na pasta de estado)
#
# Desenho:
#   · CÓPIA FIXA: git archive do commit (padrão origin/main, e só commit que esteja na origin/main) mais a cena, em
#     ${XDG_STATE_HOME:-~/.local/state}/onion/worlds-scene/releases/<sha12>-<hash8 da cena>. O serviço nunca lê o
#     checkout vivo. Mudou o commit ou a cena, nasce outra cópia; a existente só se reusa se for igual byte a byte.
#   · a cena padrão é ~/.local/share/onion/scene/vps.scene.yaml: é dado da máquina e não mora no repo.
#   · prova depois de ligar: / e /api/scene 200, /api/state 200 sem `label` no `calls`, POST 405. Falhou, volta sozinho
#     à unit de antes (ou remove, na 1ª instalação).
#   · endurecimento: só o que o systemd de usuário CUMPRE nesta máquina. Medido em 2026-12-24 numa unit transitória:
#     ProtectSystem, ProtectHome e PrivateTmp são aceitos e NÃO valem (a unit gravou na home com rc 0). Ficam de fora
#     para a unit não prometer o que não faz.
#   · os limites cobrem também o `claude agents --json`, que a cena roda no máximo a cada 10 s.
# WSS_REPO, WSS_PORT e WSS_WAIT existem só para a bancada (run_worlds_scene_service_selftests, com systemctl falso).
set -uo pipefail
export LC_ALL=C
UNIT=onion-worlds-scene.service
PORT="${WSS_PORT:-4182}"
usage() {
  echo "uso: $0 status | install [--sha <ref>] [--scene <arquivo>] [--apply]"
  echo "     $0 rollback [--apply] | uninstall [--apply]"
}
no() { echo "✗ RESULTADO: $1"; exit "${2:-2}"; }

CMD="${1:-}"; shift || true
APPLY=0; REF=origin/main; SCENE="$HOME/.local/share/onion/scene/vps.scene.yaml"
while [ $# -gt 0 ]; do
  case "$1" in
    --apply) APPLY=1 ;;
    --sha|--scene)
      if [ "$CMD" != install ] || [ -z "${2:-}" ] || [ "${2#-}" != "$2" ]; then usage; exit 2; fi
      if [ "$1" = --sha ]; then REF="$2"; else SCENE="$2"; fi
      shift ;;
    *) echo "✗ opção desconhecida: $1"; usage; exit 2 ;;
  esac
  shift
done
case "$CMD" in install|uninstall|status|rollback) ;; *) usage; exit 2 ;; esac

if [ -n "${WSS_REPO:-}" ]; then REPO="$WSS_REPO"
else
  cd_="$(cd "$(dirname "$0")" && git rev-parse --path-format=absolute --git-common-dir)" \
    || no "não achei o git deste repo"
  REPO="$(dirname "$cd_")"
fi
UNITDIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/onion/worlds-scene"
case "$STATE" in *[[:space:]%]*) no "a pasta de estado tem espaço ou %: a unit não aceita; nada mudou" ;; esac
umask 077
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT

unit_text() {  # $1 = nome da cópia
  local rel="$STATE/releases/$1"
  cat <<UNIT_EOF
# Gerado por ops/worlds-scene-service.sh (onion-evolve). Não editar: rode o ato de novo.
# release: $1
[Unit]
Description=Cena do mundo 3D, só leitura e só no loopback (onion-evolve)
StartLimitIntervalSec=0

[Service]
Type=exec
WorkingDirectory=$rel
Environment=PATH=%h/.local/bin:/usr/local/bin:/usr/bin:/bin
ExecStart=/usr/bin/python3 -I $rel/.claude/utils/scene/scene_server.py --scene $rel/scene.yaml --port $PORT
Restart=always
RestartSec=10
Nice=10
CPUWeight=20
CPUQuota=50%
MemoryMax=512M
TasksMax=64
UMask=0077
NoNewPrivileges=yes
LockPersonality=yes
RestrictRealtime=yes
RestrictSUIDSGID=yes
SystemCallArchitectures=native
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6 AF_NETLINK

[Install]
WantedBy=default.target
UNIT_EOF
}
current_release() {
  sed -n 's/^# release: \([0-9a-f]\{12\}-[0-9a-f]\{8\}\)$/\1/p' "$UNITDIR/$UNIT" 2>/dev/null | sed -n 1p
}
previous_release() { sed -n '1{/^[0-9a-f]\{12\}-[0-9a-f]\{8\}$/p;}' "$STATE/previous" 2>/dev/null; }
same_release() {  # $1 = cópia · $2 = árvore esperada
  diff -r "$2" "$STATE/releases/$1" >/dev/null
}
verify_release() {  # a cópia guardada ainda é o commit e a cena que o nome dela diz?
  local d="$W/check" src="$STATE/releases/$1"
  mkdir "$d" && git -C "$REPO" archive "${1%%-*}" .claude/utils/scene .claude/utils/orchestration/maestro-ask.sh \
    | tar -x -C "$d" && cp "$src/scene.yaml" "$d/scene.yaml" \
    && [ "$(sha256sum "$d/scene.yaml" | cut -c1-8)" = "${1#*-}" ] && same_release "$1" "$d"
}
own_unit() { [ ! -e "$UNITDIR/$UNIT" ] || [ -n "$(current_release)" ]; }
active() { [ "$(systemctl --user is-active "$UNIT" 2>/dev/null)" = active ]; }

health() {  # uma medida; imprime o primeiro defeito
  python3 -I - "$PORT" <<'PY_EOF'
import http.client, json, sys
port = int(sys.argv[1])
def ask(method, path):
    c = http.client.HTTPConnection("127.0.0.1", port, timeout=15)
    try:
        c.request(method, path)
        r = c.getresponse()
        return r.status, r.read()
    finally:
        c.close()
try:
    for method, path, want in (("GET", "/", 200), ("GET", "/api/scene", 200), ("POST", "/api/state", 405)):
        got = ask(method, path)[0]
        if got != want:
            sys.exit(f"{method} {path} = {got}, esperado {want}")
    code, body = ask("GET", "/api/state")
    if code != 200:
        sys.exit(f"GET /api/state = {code}")
    if any("label" in i for i in json.loads(body)["calls"]["items"]):
        sys.exit("o /api/state traz label: esta é a visão do operador")
except (OSError, ValueError, KeyError, TypeError, http.client.HTTPException) as exc:
    sys.exit(f"sem resposta válida ({type(exc).__name__})")
PY_EOF
}
wait_health() {
  local end=$(( $(date +%s) + ${WSS_WAIT:-40} )) why=""
  while :; do
    if ! active; then why="a unit não está ativa"
    elif why="$(health 2>&1)"; then return 0; fi
    [ "$(date +%s)" -lt "$end" ] || { echo "   ✗ $why"; return 1; }
    sleep 1
  done
}
port_busy() {
  python3 -I -c 'import socket, sys
s = socket.socket(); s.settimeout(3); sys.exit(s.connect_ex(("127.0.0.1", int(sys.argv[1]))) != 0)' "$PORT"
}

show_state() {
  local cur prev why; cur="$(current_release)"; prev="$(previous_release)"
  if [ ! -f "$UNITDIR/$UNIT" ]; then echo "   · $UNIT: ausente"
  elif [ -z "$cur" ]; then echo "   ✗ $UNIT: não foi gerada por este ato"
  else
    unit_text "$cur" > "$W/now"
    if cmp -s "$W/now" "$UNITDIR/$UNIT"; then echo "   ✓ $UNIT: igual ao que o ato grava"
    else echo "   ✗ $UNIT: DIFERENTE do que o ato grava (rode o install)"; fi
    [ -d "$STATE/releases/$cur" ] || echo "   ✗ a cópia $cur sumiu de $STATE/releases"
  fi
  echo "   · cópia no ar: ${cur:-nenhuma} · anterior: ${prev:-nenhuma}"
  echo "   · serviço: $(systemctl --user is-enabled "$UNIT" 2>/dev/null || true) /" \
    "$(systemctl --user is-active "$UNIT" 2>/dev/null || true)"
  if active; then
    if why="$(health 2>&1)"; then echo "   ✓ 127.0.0.1:$PORT responde como visão pública"
    else echo "   ✗ 127.0.0.1:$PORT: $why"; fi
  fi
}

remove_unit() {  # rc 1 = o serviço não parou; o arquivo da unit fica, para se poder tentar de novo
  systemctl --user disable --now "$UNIT" 2>/dev/null || true
  # Sem resposta do systemd, ou ainda parando, não é «parou».
  case "$(systemctl --user is-active "$UNIT" 2>/dev/null)" in inactive|failed|unknown) ;; *) return 1 ;; esac
  rm -f "$UNITDIR/$UNIT"
  systemctl --user daemon-reload || true
  systemctl --user reset-failed "$UNIT" 2>/dev/null || true
}
switch_to() {  # $1 = cópia; grava a unit, liga, prova; na falha volta ao que havia
  local rel="$1" had=0 cur; cur="$(current_release)"
  own_unit || no "$UNITDIR/$UNIT existe e não foi gerada por este ato; nada mudou" 1
  if port_busy && ! active; then no "a porta $PORT já é de outro processo; nada mudou" 1; fi
  mkdir -p "$UNITDIR" || no "não criei $UNITDIR" 1
  if [ -f "$UNITDIR/$UNIT" ]; then
    had=1; cp -p "$UNITDIR/$UNIT" "$W/before" || no "não guardei a unit atual; nada mudou" 1
  fi
  unit_text "$rel" > "$W/$UNIT"
  if install -m 0644 "$W/$UNIT" "$UNITDIR/$UNIT" && systemctl --user daemon-reload \
     && systemctl --user enable "$UNIT" && systemctl --user restart "$UNIT" && wait_health; then
    if [ -n "$cur" ] && [ "$cur" != "$rel" ]; then
      printf '%s\n' "$cur" > "$STATE/previous" || echo "   ⚠️ não gravei a cópia anterior: o rollback não vai achá-la"
    fi
    return 0
  fi
  echo "   · a cópia $rel não passou; desfazendo"
  if [ "$had" = 1 ]; then
    install -m 0644 "$W/before" "$UNITDIR/$UNIT"; systemctl --user daemon-reload; systemctl --user restart "$UNIT"
    wait_health || no "a cópia nova falhou E a anterior não voltou: rode status" 1
    no "a cópia nova falhou; a anterior ($cur) voltou e responde" 1
  fi
  remove_unit || no "a cópia nova falhou e o serviço não parou; a unit ficou no lugar" 1
  no "a cópia nova falhou; a unit foi removida (não havia anterior)" 1
}

echo "· pasta de estado: $STATE · porta: 127.0.0.1:$PORT"
case "$CMD" in
status)
  show_state; echo "✓ RESULTADO: status medido" ;;
install)
  sha="$(git -C "$REPO" rev-parse --verify --quiet "$REF^{commit}")" || no "commit não encontrado: $REF"
  git -C "$REPO" merge-base --is-ancestor "$sha" origin/main 2>/dev/null \
    || no "o commit ${sha:0:12} não está na origin/main: código não revisado não vai ao ar"
  [ -f "$SCENE" ] || no "cena ausente: $SCENE (use --scene)"
  mkdir "$W/rel" || no "sem pasta temporária" 1
  git -C "$REPO" archive "$sha" .claude/utils/scene .claude/utils/orchestration/maestro-ask.sh | tar -x -C "$W/rel" \
    || no "o git archive de ${sha:0:12} falhou"
  { cp "$SCENE" "$W/rel/scene.yaml" && chmod 0600 "$W/rel/scene.yaml"; } || no "não copiei a cena"
  /usr/bin/python3 -I -B "$W/rel/.claude/utils/scene/scene_lint.py" "$W/rel/scene.yaml" \
    || no "a cena não passou no lint; nada mudou"
  rel="${sha:0:12}-$(sha256sum "$W/rel/scene.yaml" | cut -c1-8)"; dest="$STATE/releases/$rel"
  echo "· commit: $(git -C "$REPO" log -1 --format='%h %cs %s' "$sha")"
  echo "· cena: $SCENE"
  echo "· cópia: $dest"
  if [ -e "$dest" ] && ! same_release "$rel" "$W/rel"; then
    no "a cópia $rel existe e foi alterada: apague-a e rode de novo" 1
  fi
  if [ "$APPLY" != 1 ]; then
    echo "--- $UNIT"; unit_text "$rel"; echo "---"; show_state
    echo "✓ RESULTADO: ensaio; para valer: install --apply (com as mesmas opções)"; exit 0
  fi
  if [ ! -e "$dest" ]; then
    { mkdir -p "$STATE/releases" && cp -R "$W/rel" "$dest.new.$$" && mv -T "$dest.new.$$" "$dest"; } \
      || no "não gravei a cópia" 1
  fi
  switch_to "$rel"; show_state
  echo "✓ RESULTADO: a cena está no ar em 127.0.0.1:$PORT com a cópia $rel"
  echo "  desfazer: rollback --apply ou uninstall --apply" ;;
rollback)
  prev="$(previous_release)"
  [ -n "$prev" ] || no "não há cópia anterior registrada" 1
  [ -d "$STATE/releases/$prev" ] || no "a cópia anterior $prev sumiu" 1
  verify_release "$prev" || no "a cópia anterior $prev foi alterada ou não se confere; nada mudou" 1
  cur="$(current_release)"; echo "· vai voltar de ${cur:-nenhuma} para $prev"
  if [ "$APPLY" != 1 ]; then show_state; echo "✓ RESULTADO: ensaio; para valer: rollback --apply"; exit 0; fi
  switch_to "$prev"; show_state
  echo "✓ RESULTADO: a cena voltou para a cópia $prev" ;;
uninstall)
  echo "· vai rodar: systemctl --user disable --now $UNIT; apagar $UNITDIR/$UNIT; daemon-reload"
  if [ "$APPLY" != 1 ]; then show_state; echo "✓ RESULTADO: ensaio; para valer: uninstall --apply"; exit 0; fi
  own_unit || no "$UNITDIR/$UNIT não foi gerada por este ato; nada mudou" 1
  remove_unit || no "o serviço não parou; a unit ficou no lugar: rode de novo" 1
  if [ -e "$UNITDIR/$UNIT" ] || active; then show_state; no "sobrou peça" 1; fi
  echo "✓ RESULTADO: serviço removido; as cópias ficaram em $STATE/releases" ;;
esac
