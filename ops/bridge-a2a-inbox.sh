#!/usr/bin/env bash
# bridge-a2a-inbox.sh — o drop-in da CAIXA POR MEMBRO do onion-vps-bridge: a pasta de troca do canal dev↔brain e a
# lista de revogação que a ponte lê a cada operação (core-only).
#
# POR QUE EXISTE (2026-11-30, SAC-613, divisão de escopo do SAC-611 pedida pela vps-ops): o onion-bridge#114 entrega o
# envelope verificado em <A2A_EXCHANGE_DIR>/inbound/<membro>/<id do CloudEvent>.json e consulta a revogação a cada
# operação, mas só com quatro variáveis no ambiente da unit e com a pasta gravável dentro do ProtectSystem=strict. O
# deploy do #114 trazia o drop-in como bloco para colar à mão, e com outro caminho de troca (/srv/onion-a2a/exchange)
# que o repassador da vps-ops (tools/acts/dev-brain-relay.sh) não usa: ele monta /srv/onion-dev-brain/inbound/<membro>
# (root:onion-xchg 2770, ACL da conta da brain). O core unificou em /srv/onion-dev-brain. A ponte é do core, então o
# drop-in sai daqui, no molde do ops/bridge-hardening.sh (trava, recusa root, ensaio por padrão, unit transitória,
# backup, rollback impresso, verify), e o ato tools/acts/dev-brain-channel.sh da vps-ops o chama.
#
# USO
#   ops/bridge-a2a-inbox.sh install [--apply]   ensaio (padrão) ou instalação do 50-a2a-member-inbox.conf
#   ops/bridge-a2a-inbox.sh verify              prova, no processo VIVO, que o ambiente e a escrita na caixa valem
#   ops/bridge-a2a-inbox.sh show                imprime o drop-in que seria instalado (nada é medido)
#   ops/bridge-a2a-inbox.sh undo [--apply]      ensaio (padrão) ou volta ao estado de antes do último install
#
#   install sem --apply é ENSAIO: roda o pré-voo, mostra a diferença para o instalado e roda as checagens numa unit
#   TRANSITÓRIA (systemd-run --collect) com as propriedades da unit de hoje MAIS a escrita na caixa, como a conta do
#   serviço. Nada persistente é escrito. Pré-voo que falha sai rc 1 também no ensaio: é o que o --apply recusaria.
#   verify é só leitura (sem trava): o drop-in carregado, as quatro variáveis no environ do MainPID e, no namespace de
#   montagem dele, como a conta do serviço com os grupos dela, a caixa gravável e a lista de revogação legível.
#   undo sem --apply diz o que faria. Com --apply: guarda o drop-in atual, restaura o anterior do último install (ou
#   remove o drop-in, se o install o criou), daemon-reload, restart, /health. Não exige /health são antes: é o remédio.
#
# O QUE O install --apply FAZ: trava (a do update-bridge, que reinicia a mesma unit) → pré-voo (a unit existe; a pasta
# <troca>/inbound existe e não é link; a conta do serviço está no grupo da troca; a lista de revogação existe, é
# arquivo de verdade, legível pela conta do serviço e tem o dono declarado; /health ok) → ensaio na unit transitória →
# backup do drop-in anterior → instala → daemon-reload → restart → /health, invocação nova, 'auth: enforce' e a linha
# da caixa no boot desta invocação → verify. Falha depois do restart imprime o rollback; nunca o executa.
#
# O '-' no ReadWritePaths (decisão do core, diverge do bloco do #114): sem a pasta, a unit inteira não sobe
# (226/NAMESPACE) e o /chat cai junto de uma função opcional. Com o '-', a ponte sobe e a entrega recusa 503 pela
# falta da pasta do membro; o verify acusa a ausência.
#
# EXIT: 0 ok · 1 problema medido ou recusado · 2 não pude medir (trava, sudo, unit, health) · 3 uso inválido
#
# MODO DE TESTE (bancada): ONION_BRIDGE_A2A_INBOX_TEST=1 com ONION_BRIDGE_A2A_INBOX_DROPIN_DIR,
#   ONION_BRIDGE_A2A_INBOX_BACKUP_DIR, ONION_BRIDGE_A2A_INBOX_LOCK, ONION_BRIDGE_A2A_INBOX_EXCHANGE_DIR,
#   ONION_BRIDGE_A2A_INBOX_REVOCATIONS_FILE, ONION_BRIDGE_A2A_INBOX_PROC (o /proc de sandbox) e
#   ONION_BRIDGE_A2A_INBOX_READER (o leitor de revogação; a bancada usa o real do repo); opcional
#   ONION_BRIDGE_A2A_INBOX_XGRP (o grupo da troca; padrão, o grupo primário de quem roda). Nele nada passa por sudo:
#   systemctl, systemd-run, nsenter, setpriv, journalctl, findmnt e curl vêm do PATH (a bancada põe falsos), quem roda
#   faz o papel da conta do serviço e do dono da lista, e nenhum caminho pode cair sob a pasta de produção.
#   Qualquer ONION_BRIDGE_A2A_INBOX_* sem o modo de teste é uso inválido (rc 3): produção não se redireciona por env.
set -uo pipefail

UNIT=onion-vps-bridge
SVC_USER=onion
XGRP=onion-xchg
PROD_DROPIN_DIR=/etc/systemd/system/onion-vps-bridge.service.d
PROD_BACKUP_DIR=/var/backups/onion-bridge-a2a-inbox
PROD_LOCK=/tmp/onion-update-bridge.lock
PROD_EXCHANGE_DIR=/srv/onion-dev-brain
PROD_REVOCATIONS_FILE=/srv/onion-a2a/revocations.json
PROD_REVOCATIONS_OWNER_UID=1000
PROD_PROC=/proc
# o leitor de referência da revogação no clone que a ponte SERVE (o #114 o chama como REVOCATION_READER, em
# config.onionCwd): o ensaio e o verify rodam o MESMO leitor, com a mesma régua de dono, modo e forma da lista
PROD_READER=/home/onion/onion-evolve/.claude/utils/federation-transport/a2a-revocation.py
RECEIVERS=brain-granaai   # UM só: a pasta não tem o receptor no caminho, e o #114 recusa a lista inteira com dois
HEALTH_LOCAL="http://127.0.0.1:8787/health"
DROPIN_NAME=50-a2a-member-inbox.conf
MARKER="# onion-bridge-a2a-inbox: v1"
# a linha que o #114 (src/server.ts) escreve no boot quando a caixa está ligada: a prova de que o processo novo a leu
BOOT_LINE="a2a: caixa por membro pela pasta de troca para"
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NAME=bridge-a2a-inbox

say()  { printf '[%s] %s\n' "${NAME}" "$*"; }
die()  { local rc="$1"; shift; printf '[%s] ERRO: %s\n' "${NAME}" "$*" >&2; exit "${rc}"; }
usage() { sed -n '/^# USO/,/^# O QUE O install/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2; exit 3; }

case "${1:-}" in -h|--help) sed -n '/^# USO/,/^# MODO DE TESTE/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2; exit 0 ;; '') usage ;; esac

# ── modo: produção ou teste declarado ──────────────────────────────────────────────────────────────────
TEST=0
if [ "${ONION_BRIDGE_A2A_INBOX_TEST:-}" = 1 ]; then
  TEST=1
  DROPIN_DIR="${ONION_BRIDGE_A2A_INBOX_DROPIN_DIR:?modo de teste exige ONION_BRIDGE_A2A_INBOX_DROPIN_DIR}"
  BACKUP_DIR="${ONION_BRIDGE_A2A_INBOX_BACKUP_DIR:?modo de teste exige ONION_BRIDGE_A2A_INBOX_BACKUP_DIR}"
  LOCK="${ONION_BRIDGE_A2A_INBOX_LOCK:?modo de teste exige ONION_BRIDGE_A2A_INBOX_LOCK}"
  EXCHANGE_DIR="${ONION_BRIDGE_A2A_INBOX_EXCHANGE_DIR:?modo de teste exige ONION_BRIDGE_A2A_INBOX_EXCHANGE_DIR}"
  REVOCATIONS_FILE="${ONION_BRIDGE_A2A_INBOX_REVOCATIONS_FILE:?modo de teste exige ONION_BRIDGE_A2A_INBOX_REVOCATIONS_FILE}"
  PROC="${ONION_BRIDGE_A2A_INBOX_PROC:?modo de teste exige ONION_BRIDGE_A2A_INBOX_PROC}"
  READER="${ONION_BRIDGE_A2A_INBOX_READER:?modo de teste exige ONION_BRIDGE_A2A_INBOX_READER}"
  UNIT=onion-bench-a2a-inbox   # nunca o nome da unit viva: um systemctl real fora dos falsos não a alcança
  SVC_USER="$(id -un)"; REVOCATIONS_OWNER_UID="$(id -u)"   # na bancada (CI) quem roda faz os dois papéis
  XGRP="${ONION_BRIDGE_A2A_INBOX_XGRP:-$(id -gn)}"
  for _p in "${DROPIN_DIR}" "${BACKUP_DIR}" "${EXCHANGE_DIR}" "${REVOCATIONS_FILE}" "${PROC}"; do
    _r="$(realpath -m -- "${_p}")"
    case "${_r}/" in "${PROD_EXCHANGE_DIR}/"*|"$(dirname "${PROD_REVOCATIONS_FILE}")/"*|/etc/systemd/*|/proc/*|"${PROD_BACKUP_DIR}/"*)
      die 3 "modo de teste com caminho de produção: recusado (${_r})" ;; esac
  done
  [ "$(realpath -m -- "${LOCK}")" = "$(realpath -m -- "${PROD_LOCK}")" ] && die 3 "modo de teste com a trava de produção: recusado (${LOCK})"
else
  [ -n "${ONION_BRIDGE_A2A_INBOX_TEST:-}" ] && die 3 "ONION_BRIDGE_A2A_INBOX_TEST só aceita 1"
  if compgen -e | grep -E '^ONION_BRIDGE_A2A_INBOX_' >/dev/null; then
    die 3 "variável ONION_BRIDGE_A2A_INBOX_* sem ONION_BRIDGE_A2A_INBOX_TEST=1: produção não se redireciona por ambiente"
  fi
  DROPIN_DIR="${PROD_DROPIN_DIR}"; BACKUP_DIR="${PROD_BACKUP_DIR}"; LOCK="${PROD_LOCK}"; EXCHANGE_DIR="${PROD_EXCHANGE_DIR}"
  REVOCATIONS_FILE="${PROD_REVOCATIONS_FILE}"; REVOCATIONS_OWNER_UID="${PROD_REVOCATIONS_OWNER_UID}"; PROC="${PROD_PROC}"
  READER="${PROD_READER}"
  # o wrapper roda como root por sudo o que ele mesmo renderiza: tem de ser o RASTREADO e limpo de um checkout
  _f="${SELF_DIR}/$(basename "${BASH_SOURCE[0]}")"
  git -C "${SELF_DIR}" ls-files --error-unmatch -- "${_f}" >/dev/null 2>&1 \
    || die 3 "${_f} não é arquivo rastreado de um checkout: rode o wrapper do repositório, não uma cópia"
  git -C "${SELF_DIR}" diff --quiet HEAD -- "${_f}" 2>/dev/null \
    || die 3 "${_f} tem mudança não commitada: rode o wrapper como está no commit"
fi
INBOUND="${EXCHANGE_DIR}/inbound"

[ "$(id -u)" -eq 0 ] && die 3 "rodando como root: rode como o operador (o wrapper chama sudo onde precisa)"

# priv <cmd…>: como root (produção) ou como quem roda (teste) · as_svc <cmd…>: como a conta do serviço
priv()   { if [ "${TEST}" = 1 ]; then "$@"; else sudo -n "$@"; fi; }
as_svc() { if [ "${TEST}" = 1 ]; then (cd / && "$@"); else (cd / && sudo -n -u "${SVC_USER}" "$@"); fi; }

# ── argumentos: lista FECHADA ─────────────────────────────────────────────────────────────────────────
SUB="$1"; shift
APPLY=0
case "${SUB}" in install|verify|show|undo) : ;; *) usage ;; esac
while [ $# -gt 0 ]; do
  case "$1" in
    --apply) case "${SUB}" in install|undo) APPLY=1; shift ;; *) die 3 "--apply só no install e no undo" ;; esac ;;
    *) die 3 "opção não aceita: $1 (a unit, os caminhos e o drop-in são fixos)" ;;
  esac
done

# as quatro variáveis, na ordem do bloco de deploy do #114 (o verify as procura literalmente no environ)
env_lines() {
  printf 'A2A_REVOCATIONS_FILE=%s\n' "${REVOCATIONS_FILE}"
  printf 'A2A_REVOCATIONS_OWNER_UID=%s\n' "${REVOCATIONS_OWNER_UID}"
  printf 'A2A_EXCHANGE_DIR=%s\n' "${EXCHANGE_DIR}"
  printf 'A2A_EXCHANGE_RECEIVERS=%s\n' "${RECEIVERS}"
}

render_dropin() {
  local l
  cat <<EOF
# ${DROPIN_DIR}/${DROPIN_NAME}
${MARKER}
# GERADO por ops/bridge-a2a-inbox.sh (core-only). Não edite à mão: rode o wrapper (install, depois verify).
# Caixa por membro do onion-bridge#114: o envelope verificado vai para A2A_EXCHANGE_DIR/inbound/<membro>/<id>.json
# (o repassador da vps-ops o leva à fila da brain) e a revogação é lida a cada operação. Só ${INBOUND}
# fica gravável dentro do ProtectSystem=strict; o '-' deixa a ponte subir sem a pasta (a entrega recusa 503).
# REVERSÃO: ops/bridge-a2a-inbox.sh undo --apply
[Service]
EOF
  while IFS= read -r l; do printf 'Environment=%s\n' "${l}"; done < <(env_lines)
  printf 'ReadWritePaths=-%s\n' "${INBOUND}"
}

# check_script → o sh que roda DENTRO do namespace (ensaio ou processo vivo), como a conta do serviço com os grupos
# dela. Só lê e usa access(2): `test -w` responde EROFS de montagem só-leitura sem escrever nada.
check_script() {
  echo 'n_fail=0; ok() { echo "OK $*"; }; bad() { echo "FALHA $*"; n_fail=$((n_fail+1)); }'
  printf 'p=%q; g=%q; r=%q; u=%q; x=%q\n' "${INBOUND}" "${XGRP}" "${REVOCATIONS_FILE}" "${REVOCATIONS_OWNER_UID}" "${EXCHANGE_DIR}"
  printf 'rd=%q\n' "${READER}"
  # a caixa: a pasta inbound/ é root 0755 (o dev não grava nos ancestrais), então a prova da MONTAGEM é o findmnt
  echo 'if [ ! -d "$p" ]; then bad "caixa AUSENTE $p"; else'
  echo '  o="$(findmnt -no OPTIONS -T "$p" 2>/dev/null | cut -d, -f1)"; m="$(findmnt -no TARGET -T "$p" 2>/dev/null)"'
  echo '  if [ "$o" != rw ] || [ "$m" != "$p" ]; then bad "caixa SEM montagem gravável própria (montagem: ${o:-?} em ${m:-?}) $p"; else ok "caixa montada gravável $p"; fi'
  echo '  case " $(id -Gn) " in *" $g "*) ok "conta do serviço no grupo $g" ;; *) bad "conta do serviço FORA do grupo $g (grupos: $(id -Gn))" ;; esac'
  echo '  n=0; for md in "$p"/*/; do [ -d "$md" ] || continue; md="${md%/}"; n=$((n+1))'
  echo '    if [ -L "$md" ]; then bad "pasta do membro é LINK (a ponte dá 502) $md"'
  echo '    elif [ $(( 0$(stat -c %a "$md") & 2 )) != 0 ]; then bad "pasta do membro gravável por OUTROS (a ponte recusa 503) $md"'
  echo '    elif test -w "$md" && test -x "$md"; then ok "pasta do membro gravável $md"; else bad "pasta do membro SEM escrita $md"; fi'
  echo '  done; [ "$n" -gt 0 ] || echo "AVISO nenhuma pasta de membro em $p (o ato da vps-ops cria inbound/<membro>; até lá a entrega recusa 503)"'
  echo 'fi'
  # as caixas de LEITURA do tasks/get (#114, readTask): a ponte faz lstat de <troca>/<caixa>/<membro> e qualquer erro que
  # não seja ENOENT vira 502. Caixa que existe e a conta do serviço não atravessa quebra TODA leitura (achado do SAC-613:
  # done/ e rejected/ nasciam da conta da brain em 0750)
  echo 'for b in outbound rejected done; do bd="$x/$b"; [ -e "$bd" ] || [ -L "$bd" ] || continue'
  echo '  if [ -L "$bd" ] || [ ! -d "$bd" ] || ! test -x "$bd"; then bad "caixa de leitura $bd NÃO atravessável pela conta do serviço (o tasks/get dá 502)"; continue; fi'
  echo '  for md in "$p"/*/; do [ -d "$md" ] || continue; t="$bd/$(basename "$md")"; [ -e "$t" ] || [ -L "$t" ] || continue'
  echo '    if [ -L "$t" ] || [ ! -d "$t" ]; then bad "caixa de leitura do membro não é diretório de verdade (o tasks/get dá 502) $t"'
  echo '    elif ! test -r "$t" || ! test -x "$t"; then bad "caixa de leitura do membro ILEGÍVEL pela conta do serviço (o tasks/get dá 502) $t"'
  echo '    else ok "caixa de leitura $t"; fi'
  echo '  done'
  echo 'done'
  echo 'if [ -L "$r" ] || [ ! -f "$r" ]; then bad "lista de revogação AUSENTE ou não é arquivo $r"'
  echo 'elif ! test -r "$r"; then bad "lista de revogação ILEGÍVEL pela conta do serviço $r"'
  echo 'elif [ "$(stat -c %u "$r")" != "$u" ]; then bad "lista de revogação com dono uid $(stat -c %u "$r"), esperado $u: $r"'
  echo 'else ok "lista de revogação legível, dono uid $u: $r"; fi'
  # a régua do leitor é mais que existir e ter dono (modo da pasta e do arquivo, dono igual ao da pasta, forma, validade):
  # roda-se o MESMO leitor que a ponte chama, com o mesmo ambiente; 0 (allowed) ou 1 (revoked) = a lista serve
  echo 'if [ ! -f "$rd" ]; then bad "leitor de revogação AUSENTE no clone servido (a ponte dá 503 em tudo) $rd"; else'
  echo '  v="$(env -i PATH=/usr/bin:/bin A2A_REVOCATIONS_FILE="$r" A2A_REVOCATIONS_OWNER_UID="$u" python3 -I "$rd" check --member=onion-bridge-a2a-inbox-probe 2>/dev/null)"; vrc=$?'
  echo '  if [ "$vrc" = 0 ] || [ "$vrc" = 1 ]; then ok "o leitor da ponte aceita a lista (rc $vrc)"; else bad "o leitor da ponte RECUSA a lista (rc $vrc: $(printf %s "$v" | tr -cd "[:alnum:]{}\":,_ -" | cut -c1-120)): a ponte dá 503"; fi'
  echo 'fi'
  echo 'echo "n_fail=$n_fail"; [ "$n_fail" = 0 ]'
}

# ── trava (install e undo: verify e show só leem) ──────────────────────────────────────────────────────
if [ "${SUB}" = install ] || [ "${SUB}" = undo ]; then
  exec 9>"${LOCK}" || die 2 "não abri a trava ${LOCK}"
  flock -n 9 || die 2 "outra execução (este wrapper, o update-bridge ou outro wrapper da ponte) segura ${LOCK}; tente de novo"
fi

TMPD="$(mktemp -d)"; trap 'rm -rf -- "${TMPD}"' EXIT
render_dropin > "${TMPD}/${DROPIN_NAME}"
if [ "${SUB}" = show ]; then cat "${TMPD}/${DROPIN_NAME}"; exit 0; fi

# in_ns <pid>: o sh de checagem no namespace de montagem do pid, como a conta do serviço COM os grupos suplementares
# (o nsenter -S/-G sozinho os zera, e a escrita na caixa vem do grupo da troca)
in_ns() {
  local g=(--clear-groups); [ -n "$4" ] && g=(--groups="$(tr ' ' ',' <<<"$4")")
  priv nsenter -t "$1" -m --wdns=/ -- setpriv --reuid="$2" --regid="$3" "${g[@]}" -- sh -s
}

# ── verify: o processo VIVO ──────────────────────────────────────────────────────────────────────────
verify_live() {
  local pid out rc dp envs l miss=()
  pid="$(systemctl show -p MainPID --value "${UNIT}" 2>/dev/null)" || return 2
  [[ "${pid}" =~ ^[1-9][0-9]*$ ]] || { say "a unit ${UNIT} não tem processo vivo (MainPID=${pid:-?})"; return 2; }
  dp="$(systemctl show -p DropInPaths --value "${UNIT}" 2>/dev/null)" || { say "NÃO MEDI: o systemctl show de ${UNIT} falhou (DropInPaths)"; return 2; }
  case " ${dp} " in *"/${DROPIN_NAME} "*) : ;; *) say "o ${DROPIN_NAME} NÃO está carregado na unit (DropInPaths: ${dp:-vazio})"; return 1 ;; esac
  # o ambiente do PROCESSO, não o da unit: um daemon-reload sem restart mostraria a unit certa com o processo antigo
  envs="$(priv cat "${PROC}/${pid}/environ" 2>/dev/null | tr '\0' '\n')"
  [ -n "${envs}" ] || { say "NÃO MEDI: não li o environ do MainPID ${pid} (sudo -n ou processo que acabou de morrer)"; return 2; }
  while IFS= read -r l; do grep -qxF -- "${l}" <<<"${envs}" || miss+=("${l}"); done < <(env_lines)
  [ "${#miss[@]}" = 0 ] || { say "o processo vivo (MainPID ${pid}) NÃO tem: ${miss[*]} (o restart depois do install não aconteceu?)"; return 1; }
  # as credenciais do PROCESSO, não as do /etc/group: um grupo recriado com outro gid, ou um onion posto no grupo sem
  # restart, deixaria o processo sem a escrita e o --init-groups diria que tem (refutador, achado 4)
  local st puid pgid pgroups xgid
  st="$(priv cat "${PROC}/${pid}/status" 2>/dev/null)"
  puid="$(awk '/^Uid:/{print $2; exit}' <<<"${st}")"; pgid="$(awk '/^Gid:/{print $2; exit}' <<<"${st}")"
  pgroups="$(awk '/^Groups:/{$1=""; print; exit}' <<<"${st}" | xargs)"
  [[ "${puid}" =~ ^[0-9]+$ ]] && [[ "${pgid}" =~ ^[0-9]+$ ]] || { say "NÃO MEDI: não li as credenciais do MainPID ${pid} (${PROC}/${pid}/status)"; return 2; }
  xgid="$(getent group "${XGRP}" 2>/dev/null | cut -d: -f3)"
  [ -n "${xgid}" ] || { say "o grupo da troca ${XGRP} não existe"; return 1; }
  case " ${pgroups} ${pgid} " in *" ${xgid} "*) : ;; *) say "o processo vivo (MainPID ${pid}) NÃO está no grupo ${XGRP} (gid ${xgid}; grupos do processo: ${pgroups:-nenhum}): reinicie depois de pôr a conta no grupo"; return 1 ;; esac
  out="$(check_script | in_ns "${pid}" "${puid}" "${pgid}" "${pgroups}" 2>&1)"; rc=$?
  printf '%s\n' "${out}"
  # NÃO MEDIU ≠ REPROVOU (o molde do bridge-hardening): sem a linha n_fail=<N> o sh nem chegou ao fim — mas FALHA já
  # medida antes de ele morrer é reprovação, nunca escondida atrás do "não medi"
  if ! grep -qE '^n_fail=[0-9]+$' <<<"${out}"; then
    grep -q '^FALHA ' <<<"${out}" && { say "o check morreu antes do fim (rc ${rc}), mas já tinha medido FALHA: reprovado"; return 1; }
    say "NÃO MEDI: o check no namespace do MainPID ${pid} não rodou até o fim (rc ${rc}; sudo -n, nsenter, setpriv ou alvo ilegível): $(tail -1 <<<"${out}" | cut -c1-200)"; return 2
  fi
  [ "${rc}" = 0 ] && grep -qx 'n_fail=0' <<<"${out}" || return 1
  say "verify OK — MainPID ${pid}: as 4 variáveis no environ, o grupo ${XGRP} no processo e $(grep -c '^OK ' <<<"${out}") checagem(ns) no namespace, 0 falha$(grep -q '^AVISO nenhuma pasta de membro' <<<"${out}" && echo ' — a ESCRITA na pasta do membro NÃO foi medida (nenhuma pasta de membro ainda)')"
}
if [ "${SUB}" = verify ]; then verify_live; exit $?; fi

# ── comum a install e undo ─────────────────────────────────────────────────────────────────────────────
priv true || die 2 "o sudo -n não respondeu: nada foi medido (um pré-voo sem sudo diria reprovado o que não mediu)"
[ "$(systemctl show -p LoadState --value "${UNIT}" 2>/dev/null)" = loaded ] || die 2 "a unit ${UNIT} não está carregada (systemctl show LoadState)"
priv test -d "${DROPIN_DIR}" || die 2 "não medi o diretório de drop-ins ${DROPIN_DIR}"
installed=0
if priv test -e "${DROPIN_DIR}/${DROPIN_NAME}"; then
  installed=1
  priv cat "${DROPIN_DIR}/${DROPIN_NAME}" > "${TMPD}/atual.conf" || die 2 "não li o ${DROPIN_NAME} instalado"
fi
RECORD="${BACKUP_DIR}/last-install"   # o que o último install --apply encontrou: o caminho do backup ou "none"

# restart_and_prove <modo>: daemon-reload → restart → /health → invocação nova (→ boot e verify, no install)
restart_and_prove() {
  local mode="$1" old_inv inv boot up=0
  priv systemctl daemon-reload || fail_after "daemon-reload falhou"
  old_inv="$(systemctl show -p InvocationID --value "${UNIT}" 2>/dev/null)"
  priv systemctl restart "${UNIT}" || fail_after "systemctl restart recusou (226/NAMESPACE? journalctl -u ${UNIT})"
  for _ in $(seq 1 15); do
    if grep -q '"ok":true' <<<"$(curl -fsS -m 3 "${HEALTH_LOCAL}" 2>/dev/null)"; then up=1; break; fi
    sleep 2
  done
  [ "${up}" = 1 ] || fail_after "/health não voltou em ~30s depois do restart"
  inv="$(systemctl show -p InvocationID --value "${UNIT}" 2>/dev/null)"
  [ -n "${inv}" ] && [ "${inv}" != "${old_inv}" ] || fail_after "a invocação não mudou (${inv:-?}): o restart não aconteceu e a prova seria do boot antigo"
  INV="${inv}"
  if [ "${mode}" = undo ]; then
    # undo: a prova é o drop-in FORA da unit carregada (ou o anterior de volta) e o boot são
    return 0
  fi
  boot=""
  for _ in $(seq 1 10); do
    boot="$(priv journalctl "_SYSTEMD_INVOCATION_ID=${inv}" --no-pager 2>/dev/null || true)"
    grep -q "auth: enforce" <<<"${boot}" && grep -qF "${BOOT_LINE} ${RECEIVERS} em ${EXCHANGE_DIR}" <<<"${boot}" && break
    sleep 2
  done
  grep -q "auth: enforce" <<<"${boot}" || fail_after "boot desta invocação sem 'auth: enforce'"
  grep -qF "${BOOT_LINE} ${RECEIVERS} em ${EXCHANGE_DIR}" <<<"${boot}" \
    || fail_after "boot desta invocação sem a linha da caixa ('${BOOT_LINE} ${RECEIVERS} em ${EXCHANGE_DIR}'): a ponte servida tem o #114?"
}

ROLLBACK_LINES=()
rollback() {
  local l
  printf '[%s] ─── ROLLBACK MANUAL (do maestro, fora da sessão: `!` no prompt) ───\n' "${NAME}" >&2
  for l in "${ROLLBACK_LINES[@]}"; do echo "  ${l}" >&2; done
  cat >&2 <<EOF
  sudo systemctl daemon-reload
  sudo systemctl reset-failed ${UNIT}   # crashloop consome StartLimitBurst
  sudo systemctl restart ${UNIT}
  curl -fsS ${HEALTH_LOCAL}
EOF
}
fail_after() { printf '[%s] ERRO: %s\n' "${NAME}" "$1" >&2; rollback; exit 1; }

# ── undo ───────────────────────────────────────────────────────────────────────────────────────────────
if [ "${SUB}" = undo ]; then
  rec=""; priv test -f "${RECORD}" && rec="$(priv cat "${RECORD}")"
  if [ -n "${rec}" ] && [ "${rec}" != none ]; then
    priv test -f "${rec}" || die 1 "o registro do último install aponta ${rec}, que não existe: nada foi tocado"
    plan="restaurar o anterior ${rec} em ${DROPIN_DIR}/${DROPIN_NAME}"
  elif [ "${installed}" = 1 ]; then
    grep -qxF "${MARKER}" "${TMPD}/atual.conf" || die 1 "o ${DROPIN_NAME} instalado NÃO foi gerado por este wrapper (sem o marcador) e não há registro de install: nada foi tocado"
    plan="remover ${DROPIN_DIR}/${DROPIN_NAME} (o install o criou)"
  else
    say "NOOP — não há ${DROPIN_NAME} instalado nem install a desfazer. Serviço intocado."; exit 0
  fi
  say "undo vai ${plan}, daemon-reload e restart de ${UNIT}"
  if [ "${APPLY}" = 0 ]; then say "ENSAIO: nada foi escrito. Para desfazer, repita com --apply (reinicia ${UNIT})."; exit 0; fi
  TS="$(date +%Y%m%d-%H%M%S-%N)"; BK=""
  if [ "${installed}" = 1 ]; then
    BK="${BACKUP_DIR}/${DROPIN_NAME}.${TS}.undo"
    priv install -d -m 0700 "${BACKUP_DIR}" && priv install -m 0600 "${DROPIN_DIR}/${DROPIN_NAME}" "${BK}" \
      || die 2 "backup do ${DROPIN_NAME} atual falhou: sem rede de segurança não se desfaz"
    say "backup do atual: ${BK}"
    ROLLBACK_LINES=("sudo install -m 0644 ${BK} ${DROPIN_DIR}/${DROPIN_NAME}   # volta o que o undo tirou")
  else
    ROLLBACK_LINES=("sudo rm -f ${DROPIN_DIR}/${DROPIN_NAME}   # o undo instalou o anterior onde não havia nenhum")
  fi
  own=(-o root -g root); [ "${TEST}" = 1 ] && own=()
  if [ -n "${rec}" ] && [ "${rec}" != none ]; then
    priv install "${own[@]}" -m 0644 "${rec}" "${DROPIN_DIR}/${DROPIN_NAME}" || fail_after "não restaurei ${rec}"
  else
    priv rm -f -- "${DROPIN_DIR}/${DROPIN_NAME}" || fail_after "não removi ${DROPIN_DIR}/${DROPIN_NAME}"
  fi
  priv rm -f -- "${RECORD}" || fail_after "não apaguei o registro ${RECORD} (o próximo undo o repetiria)"
  restart_and_prove undo
  dp="$(systemctl show -p DropInPaths --value "${UNIT}" 2>/dev/null)"
  if [ -z "${rec}" ] || [ "${rec}" = none ]; then
    case " ${dp} " in *"/${DROPIN_NAME} "*) fail_after "o ${DROPIN_NAME} segue carregado na unit depois do undo" ;; esac
  fi
  say "OK — undo feito (invocação ${INV:0:8}): ${plan}"
  rollback 2>&1 | sed 's/^/  (se precisar) /'
  exit 0
fi

# ── install: pré-voo ─────────────────────────────────────────────────────────────────────────────────
pre=()
if ! priv test -d "${INBOUND}"; then pre+=("a caixa ${INBOUND} não existe (o ato da vps-ops a cria antes)")
elif [ "$(priv realpath -m -- "${INBOUND}")" != "${INBOUND}" ]; then pre+=("a caixa ${INBOUND} tem SYMLINK no caminho (o bind seguiria o link)")
fi
case " $(id -nG "${SVC_USER}" 2>/dev/null) " in *" ${XGRP} "*) : ;; *) pre+=("a conta ${SVC_USER} não está no grupo ${XGRP} (id -nG: $(id -nG "${SVC_USER}" 2>/dev/null || echo '?'))") ;; esac
if priv test -L "${REVOCATIONS_FILE}" || ! priv test -f "${REVOCATIONS_FILE}"; then pre+=("a lista de revogação ${REVOCATIONS_FILE} não existe ou não é arquivo (inicialize-a antes)")
else
  as_svc test -r "${REVOCATIONS_FILE}" || pre+=("a lista de revogação ${REVOCATIONS_FILE} não é legível pela conta ${SVC_USER}")
  _u="$(priv stat -c %u -- "${REVOCATIONS_FILE}" 2>/dev/null)"
  [ "${_u}" = "${REVOCATIONS_OWNER_UID}" ] || pre+=("a lista de revogação ${REVOCATIONS_FILE} tem dono uid ${_u:-?}, esperado ${REVOCATIONS_OWNER_UID}")
fi
if [ "${#pre[@]}" != 0 ]; then
  for _m in "${pre[@]}"; do say "PRÉ-VOO: ${_m}"; done
  die 1 "pré-voo reprovou (${#pre[@]} item(ns)): nada foi escrito$([ "${APPLY}" = 0 ] && echo ' (é o que o --apply recusaria)')"
fi
say "pré-voo OK: unit carregada, caixa ${INBOUND}, ${SVC_USER} no grupo ${XGRP}, lista de revogação legível com dono uid ${REVOCATIONS_OWNER_UID}"

# ── diferença para o instalado ───────────────────────────────────────────────────────────────────────
if [ "${installed}" = 1 ]; then
  grep -qxF "${MARKER}" "${TMPD}/atual.conf" || say "AVISO: o ${DROPIN_NAME} instalado NÃO foi gerado por este wrapper (sem o marcador): vai para o backup antes da troca"
  if cmp -s "${TMPD}/atual.conf" "${TMPD}/${DROPIN_NAME}"; then
    # idêntico no disco NÃO é carregado no processo: o NOOP só vale com o verify do processo vivo
    local_vrc=0; verify_live >/dev/null 2>&1 || local_vrc=$?
    [ "${local_vrc}" = 2 ] && die 2 "NÃO MEDI o processo vivo (sudo -n, nsenter ou systemctl): nada foi tocado"
    if [ "${local_vrc}" = 0 ]; then
      say "NOOP — o ${DROPIN_NAME} instalado é idêntico ao renderizado e o verify do processo vivo passa. Serviço intocado."
      exit 0
    fi
    say "o ${DROPIN_NAME} instalado é idêntico, mas o processo vivo NÃO o prova (verify reprovou): segue para o restart"
  else
    say "diferença para o instalado:"; diff -u "${TMPD}/atual.conf" "${TMPD}/${DROPIN_NAME}" | sed 's/^/    /'
  fi
else
  say "drop-in NOVO (não há ${DROPIN_NAME} instalado):"; sed 's/^/    /' "${TMPD}/${DROPIN_NAME}"
fi

# ── ensaio: unit TRANSITÓRIA = a unit de hoje + a escrita na caixa, como a conta do serviço ──────────
props=(); RW_TODAY=""
while IFS='=' read -r k v; do
  case "${k}" in
    User|ProtectSystem|ProtectHome|PrivateTmp|NoNewPrivileges|UMask) [ -n "${v}" ] && props+=(-p "${k}=${v}") ;;
    ReadOnlyPaths|InaccessiblePaths) [ -n "${v}" ] && props+=(-p "${k}=${v}") ;;
    ReadWritePaths) RW_TODAY="${v}" ;;
  esac
done < <(systemctl show "${UNIT}" -p User -p ProtectSystem -p ProtectHome -p PrivateTmp -p NoNewPrivileges -p UMask \
  -p ReadWritePaths -p ReadOnlyPaths -p InaccessiblePaths 2>/dev/null)
grep -q '^User=' <<<"$(printf '%s\n' "${props[@]}")" || die 2 "não medi as propriedades da unit ${UNIT} (systemctl show)"
props+=(-p "ReadWritePaths=${RW_TODAY:+${RW_TODAY} }-${INBOUND}")
say "ensaio numa unit transitória (systemd-run --collect, nada persistente) com $(( ${#props[@]} / 2 )) propriedade(s):"
ens="$(check_script | priv systemd-run --quiet --pipe --wait --collect "${props[@]}" /bin/sh -s 2>&1)"; erc=$?
printf '%s\n' "${ens}" | sed 's/^/    /'
if [ "${erc}" != 0 ] || ! grep -qx 'n_fail=0' <<<"${ens}"; then
  say "o ENSAIO reprovou (rc ${erc}): nada foi escrito. Leia as linhas FALHA acima."; exit 1
fi
if [ "${APPLY}" = 0 ]; then
  say "ENSAIO OK: nada foi escrito. Para instalar, repita com --apply (reinicia ${UNIT})."
  exit 0
fi

# ── --apply ──────────────────────────────────────────────────────────────────────────────────────────
grep -q '"ok":true' <<<"$(curl -fsS -m 5 "${HEALTH_LOCAL}" 2>/dev/null)" \
  || die 2 "/health já está doente ANTES da instalação — triagem primeiro (não se reinicia serviço doente)"
TS="$(date +%Y%m%d-%H%M%S-%N)"
BK=""
priv install -d -m 0700 "${BACKUP_DIR}" || die 2 "não criei ${BACKUP_DIR}: sem rede de segurança não se troca"
if [ "${installed}" = 1 ]; then
  BK="${BACKUP_DIR}/${DROPIN_NAME}.${TS}"
  priv install -m 0600 "${DROPIN_DIR}/${DROPIN_NAME}" "${BK}" || die 2 "backup do ${DROPIN_NAME} anterior falhou: sem rede de segurança não se troca"
  say "backup do anterior: ${BK}"
  ROLLBACK_LINES=("sudo install -m 0644 ${BK} ${DROPIN_DIR}/${DROPIN_NAME}   # volta o anterior (ou: ops/bridge-a2a-inbox.sh undo --apply)")
else
  ROLLBACK_LINES=("sudo rm -f ${DROPIN_DIR}/${DROPIN_NAME}   # (ou: ops/bridge-a2a-inbox.sh undo --apply)")
fi
# o registro do undo: gravado ANTES de trocar, para um install que morra no meio ainda ser desfeito pelo undo. Só o
# PRIMEIRO install desde o último undo o grava: um 2º install (o mesmo drop-in, o processo sem a prova) apontaria o
# backup da cópia do próprio wrapper, e o anterior de verdade se perderia (refutador, achado 3). O undo volta ao estado
# de antes do primeiro install ainda não desfeito.
if priv test -e "${RECORD}"; then
  say "registro do undo mantido (${RECORD} = $(priv cat "${RECORD}")): o undo volta ao estado de antes do primeiro install"
else
  printf '%s\n' "${BK:-none}" > "${TMPD}/record"
  priv install -m 0600 "${TMPD}/record" "${RECORD}" || die 2 "não gravei o registro ${RECORD}: o undo não saberia o que restaurar"
fi
own=(-o root -g root); [ "${TEST}" = 1 ] && own=()   # na bancada quem roda não é root
priv install "${own[@]}" -m 0644 "${TMPD}/${DROPIN_NAME}" "${DROPIN_DIR}/${DROPIN_NAME}" || fail_after "não instalei o ${DROPIN_NAME}"
INV=""
restart_and_prove install
_vrc=0; verify_live || _vrc=$?
[ "${_vrc}" = 0 ] || fail_after "o verify no processo vivo $([ "${_vrc}" = 2 ] && echo 'NÃO MEDIU (rc 2)' || echo reprovou) depois do restart"
say "OK — ${DROPIN_NAME} instalado e provado no processo vivo (invocação ${INV:0:8})"
rollback 2>&1 | sed 's/^/  (se precisar) /'
exit 0
