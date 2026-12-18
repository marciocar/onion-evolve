#!/usr/bin/env bash
# rerank-service.sh — o reordenador residente do kg_ask na VPS: as units onion-vps-rerank.{socket,service} (core-only).
#
# POR QUE EXISTE (2026-12-18, KG-93; decisão do maestro D_KG_ASK_RERANK_SERVICE_1217 no grafo do kg-ssot; desenho
# ~/.local/share/onion-kg-ssot/rerank-design-1217/DESIGN.md §2, §4, §5): o kg_ask (kg-ssot #666) manda a pergunta e os
# 100 primeiros do BM25F a um socket Unix e cai no BM25F em toda falha. Este wrapper monta e opera o servidor
# (ops/rerank/server.py): só socket Unix, PrivateNetwork, usuário próprio, modelos por revisão e sha256 fixados,
# baixados na INSTALAÇÃO e conferidos de novo pelo servidor antes do READY=1. Molde: ops/stt-service.sh (trava, recusa
# root, ensaio por padrão, backup, rollback impresso, prova depois).
#
# USO
#   ops/rerank-service.sh show                 imprime o .socket e a .service que seriam instalados (nada é medido)
#   ops/rerank-service.sh install [--apply]    ensaio (padrão) ou instalação
#   ops/rerank-service.sh verify               prova o serviço VIVO (só leitura, sem trava)
#   ops/rerank-service.sh revert [--apply]     imprime (padrão) ou executa a reversão das units
#
#   install sem --apply é ENSAIO: premissas da máquina (python 3.12 com ensurepip, systemd, avx512_vnni, disco), os pins
#   contra as FONTES OFICIAIS (cada hash dos locks no PyPI; cada arquivo dos modelos na revisão fixada do Hugging Face,
#   com sha256 e tamanho; os pins do embedder iguais aos MODELS do kg_vector do vendor), as units renderizadas e a
#   diferença para as instaladas. Nada persistente é escrito.
#   verify é só leitura: as duas units ativas, geradas por este wrapper e idênticas às renderizadas, sem drop-in; os
#   limites efetivos (usuário, memória, CPU, rede, famílias); o socket 0660 onion-rerank:onion-rerank-cli; o ping
#   servindo o server.py deste commit; e o log do dia sem nenhuma chave além das seis do contrato (a pergunta nunca).
#
# O QUE O install --apply FAZ (ATO DO MAESTRO, registrado em ops/moat-targets.tsv): trava → pré-voo → grupos
# onion-rerank e onion-rerank-cli e o usuário onion-rerank (sistema, nologin) se faltarem → montagem ADITIVA em
# /opt/onion-rerank (models/<nome>@<rev12>, venv-<hash dos locks>, code-<hash do código>) → /var/log/onion-vps-rerank
# (2750, onion-rerank:onion-rerank-cli) e /var/lib/onion-rerank-index (2750, o operador:onion-rerank) → backup das
# units anteriores → instala, daemon-reload, enable --now do .socket e restart do .service (Type=notify: o restart só
# volta depois do READY=1, que o servidor só manda com os hashes conferidos e o aquecimento feito) → verify. Falha
# depois da troca imprime o rollback; nunca o executa. NÃO põe ninguém no grupo dos clientes: isso é ato do maestro
# (`sudo usermod -aG onion-rerank-cli <usuário do roteador>` e um novo login dele).
#
# EXIT: 0 ok · 1 problema medido ou recusado · 2 não pude medir (trava, sudo, rede, unit) · 3 uso inválido
#
# MODO DE TESTE (bancada): ONION_RERANK_SERVICE_TEST=1 com ONION_RERANK_SERVICE_ROOT, _UNIT_DIR, _BACKUP_DIR, _LOG_DIR,
#   _INDEX_DIR e _LOCK. Nele nada passa por sudo, e nenhum caminho pode cair em /opt, /etc, /var ou /run reais.
#   Qualquer ONION_RERANK_SERVICE_* sem o modo de teste é uso inválido (rc 3).
set -uo pipefail

UNIT=onion-vps-rerank
SVC_USER=onion-rerank
SVC_GROUP=onion-rerank
CLI_GROUP=onion-rerank-cli
SOCK_PATH=/run/onion-vps-rerank/rerank.sock
PROD_ROOT=/opt/onion-rerank
PROD_UNIT_DIR=/etc/systemd/system
PROD_BACKUP_DIR=/var/backups/onion-rerank
PROD_LOG_DIR=/var/log/onion-vps-rerank
PROD_INDEX_DIR=/var/lib/onion-rerank-index
PROD_LOCK="/run/user/$(id -u)/onion-rerank-service.lock"
MARKER="# onion-rerank-service: v1"
COMPLETE=.onion-rerank-complete
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="${SELF_DIR}/rerank"
KG_VECTOR="${SELF_DIR}/../vendor/kg-ssot/tools/kg_vector.py"
NAME=rerank-service

# ── pins (conferidos em 2026-12-18 contra o Hugging Face; o ensaio os reconfere a cada rodada) ────────────────────
CE_REPO=cross-encoder/mmarco-mMiniLMv2-L12-H384-v1
CE_REV=1427fd652930e4ba29e8149678df786c240d8825
CE_NAME="mmarco-mMiniLMv2-L12-H384-v1@${CE_REV:0:12}"
CE_SHA=1825907d6c1a9001ff78124780bbde20a614a8c3df3b63409cf3c72c6fe5c8b4
CE_TOK_SHA=62c24cdc13d4c9952d63718d6c9fa4c287974249e16b7ade6d5a85e7bbb75626
CE_FILES=( "onnx/model_qint8_avx512_vnni.onnx ${CE_SHA} 118620017" "tokenizer.json ${CE_TOK_SHA} 17082660" )
# o embedder: os sha256 são os do MODELS do kg_vector do vendor (o wrapper recusa se divergirem); o tamanho vem da API
EMB_NAME=paraphrase-multilingual-minilm-l12-v2
EMB_REPO=Qdrant/paraphrase-multilingual-MiniLM-L12-v2-onnx-Q
EMB_REV=faf4aa4225822f3bc6376869cb1164e8e3feedd0
EMB_FILES=( "model_optimized.onnx 634d0f66c29dc934c8fa72b8a4fe91dd4d420a22f1d82a241058d4316e659a99 235052644"
            "tokenizer.json fa685fc160bbdbab64058d4fc91b60e62d207e8dc60b9af5c002c5ab946ded00 17083009" )
CODE_FILES=( server.py )

# ── a configuração (desenho §4; intra_op 2 medido em 2026-12-17: p95 1,379 s no pico, ask_window_threads2_1322) ────
INTRA_OP=2
MEMORY_MAX=2G
MEMORY_MAX_BYTES=2147483648
MIN_FREE_KB=$(( 2 * 1024 * 1024 ))

say()  { printf '[%s] %s\n' "${NAME}" "$*"; }
die()  { local rc="$1"; shift; printf '[%s] ERRO: %s\n' "${NAME}" "$*" >&2; exit "${rc}"; }
usage() { sed -n '/^# USO/,/^# O QUE O install/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2; exit 3; }

case "${1:-}" in -h|--help) sed -n '/^# USO/,/^# MODO DE TESTE/p' "$0" | sed '$d; s/^# \{0,1\}//' >&2; exit 0 ;; '') usage ;; esac

# ── modo: produção ou teste declarado ──────────────────────────────────────────────────────────────────────
TEST=0
if [ "${ONION_RERANK_SERVICE_TEST:-}" = 1 ]; then
  TEST=1
  ROOT="${ONION_RERANK_SERVICE_ROOT:?modo de teste exige ONION_RERANK_SERVICE_ROOT}"
  UNIT_DIR="${ONION_RERANK_SERVICE_UNIT_DIR:?modo de teste exige ONION_RERANK_SERVICE_UNIT_DIR}"
  BACKUP_DIR="${ONION_RERANK_SERVICE_BACKUP_DIR:?modo de teste exige ONION_RERANK_SERVICE_BACKUP_DIR}"
  LOG_DIR="${ONION_RERANK_SERVICE_LOG_DIR:?modo de teste exige ONION_RERANK_SERVICE_LOG_DIR}"
  INDEX_DIR="${ONION_RERANK_SERVICE_INDEX_DIR:?modo de teste exige ONION_RERANK_SERVICE_INDEX_DIR}"
  LOCK="${ONION_RERANK_SERVICE_LOCK:?modo de teste exige ONION_RERANK_SERVICE_LOCK}"
  for _p in "${ROOT}" "${UNIT_DIR}" "${BACKUP_DIR}" "${LOG_DIR}" "${INDEX_DIR}"; do
    _r="$(realpath -m -- "${_p}")"
    case "${_r}/" in /opt/*|/etc/*|/var/*|/run/*|/usr/*) die 3 "modo de teste com caminho de produção: recusado (${_r})" ;; esac
  done
else
  [ -n "${ONION_RERANK_SERVICE_TEST:-}" ] && die 3 "ONION_RERANK_SERVICE_TEST só aceita 1"
  if compgen -e | grep -E '^ONION_RERANK_SERVICE_' >/dev/null; then
    die 3 "variável ONION_RERANK_SERVICE_* sem ONION_RERANK_SERVICE_TEST=1: produção não se redireciona por ambiente"
  fi
  ROOT="${PROD_ROOT}"; UNIT_DIR="${PROD_UNIT_DIR}"; BACKUP_DIR="${PROD_BACKUP_DIR}"; LOG_DIR="${PROD_LOG_DIR}"
  INDEX_DIR="${PROD_INDEX_DIR}"; LOCK="${PROD_LOCK}"
  # o wrapper instala como root o que ele mesmo renderiza e copia: tem de ser o RASTREADO e limpo de um checkout
  for _f in "${SELF_DIR}/$(basename "${BASH_SOURCE[0]}")" "${SRC}/requirements.lock" "${SRC}/pip.lock" \
            "${CODE_FILES[@]/#/${SRC}/}" "${KG_VECTOR}"; do
    git -C "${SELF_DIR}" ls-files --error-unmatch -- "${_f}" >/dev/null 2>&1 \
      || die 3 "${_f} não é arquivo rastreado de um checkout: rode o wrapper do repositório, não uma cópia"
    git -C "${SELF_DIR}" diff --quiet HEAD -- "${_f}" 2>/dev/null \
      || die 3 "${_f} tem mudança não commitada: rode o wrapper como está no commit"
  done
fi

[ "$(id -u)" -eq 0 ] && die 3 "rodando como root: rode como o operador (o wrapper chama sudo onde precisa)"
OPERATOR="$(id -un)"

priv() { if [ "${TEST}" = 1 ]; then "$@"; else sudo -n "$@"; fi; }

# ── argumentos: lista FECHADA ─────────────────────────────────────────────────────────────────────────────────
SUB="$1"; shift
APPLY=0
case "${SUB}" in install|verify|show|revert) : ;; *) usage ;; esac
while [ $# -gt 0 ]; do
  case "$1" in
    --apply) case "${SUB}" in install|revert) APPLY=1 ;; *) die 3 "--apply só no install e no revert" ;; esac; shift ;;
    *) die 3 "opção não aceita: $1 (o socket, os pins, os caminhos e os limites são fixos)" ;;
  esac
done

for _f in requirements.lock pip.lock "${CODE_FILES[@]}"; do [ -f "${SRC}/${_f}" ] || die 2 "fonte ausente: ${SRC}/${_f}"; done
[ -f "${KG_VECTOR}" ] || die 2 "fonte ausente: ${KG_VECTOR} (o vendor do kg-ssot)"

# os pins do embedder têm de ser os do kg_vector do vendor (pin mútuo): divergiu, o wrapper para até alguém atualizar
_vendor_pins="$(python3 -I -B -c '
import sys; sys.path.insert(0, sys.argv[1]); import server
s = server.embedder_pins(sys.argv[2], sys.argv[3])
print(s["repo"], s["revision"], *[f"{k}={v}" for k, v in sorted(s["files"].items())])' "${SRC}" "${KG_VECTOR}" "${EMB_NAME}")" \
  || die 2 "não li os pins do embedder em ${KG_VECTOR}"
_mine="${EMB_REPO} ${EMB_REV} $(for l in "${EMB_FILES[@]}"; do read -r n d _ <<<"${l}"; printf '%s=%s\n' "${n}" "${d}"; done | sort | tr '\n' ' ')"
[ "${_vendor_pins} " = "${_mine}" ] || die 1 "os pins do embedder divergem do kg_vector do vendor: ${_vendor_pins} != ${_mine}"

# ── endereços derivados do conteúdo ─────────────────────────────────────────────────────────────────────────
h12() { sha256sum | cut -c1-12; }
CODE_ID="$( { for f in "${CODE_FILES[@]}"; do printf '%s %s\n' "${f}" "$(sha256sum < "${SRC}/${f}" | cut -d' ' -f1)"; done
              printf 'kg_vector.py %s\n' "$(sha256sum < "${KG_VECTOR}" | cut -d' ' -f1)"; } | h12)"
LOCK_ID="$( { cat "${SRC}/pip.lock" "${SRC}/requirements.lock"; /usr/bin/python3 -c 'import sys; print(sys.version.split()[0])' 2>/dev/null; } | h12)"
MODELS_DIR="${ROOT}/models"
CE_DIR="${MODELS_DIR}/${CE_NAME}"
EMB_DIR="${MODELS_DIR}/${EMB_NAME}/${EMB_REV}"
VENV_DIR="${ROOT}/venv-${LOCK_ID}"
CODE_DIR="${ROOT}/code-${CODE_ID}"
SVC_FILE="${UNIT_DIR}/${UNIT}.service"
SOCK_FILE="${UNIT_DIR}/${UNIT}.socket"
SERVER_SHA="$(sha256sum < "${SRC}/server.py" | cut -d' ' -f1)"
SERVER_ARGS=( --models "${MODELS_DIR}" --ce "${CE_NAME}" --ce-sha256 "${CE_SHA}" --ce-tokenizer-sha256 "${CE_TOK_SHA}"
              --embedder "${EMB_NAME}" --kg-vector "${CODE_DIR}/kg_vector.py"
              --index-dir "${INDEX_DIR}" --log-dir "${LOG_DIR}"
              --intra-op "${INTRA_OP}" --workers 1 --queue-max 2 --ce-depth 10 --rrf-depth 100
              --max-request-kib 256 --max-response-kib 64 --max-rss-mb 1740 )

SANDBOX=(
  "User=${SVC_USER}" "Group=${SVC_GROUP}" "WorkingDirectory=/"
  "Environment=HF_HUB_OFFLINE=1 OMP_NUM_THREADS=${INTRA_OP} PYTHONDONTWRITEBYTECODE=1"
  "CPUQuota=200%" "MemoryHigh=1800M" "MemoryMax=${MEMORY_MAX}" "MemorySwapMax=0" "OOMPolicy=stop" "TasksMax=32"
  "LimitNOFILE=256" "UMask=0027" "ReadOnlyPaths=${INDEX_DIR}" "ReadWritePaths=${LOG_DIR}"
  "NoNewPrivileges=yes" "ProtectSystem=strict" "ProtectHome=yes" "PrivateTmp=yes" "PrivateDevices=yes"
  "PrivateNetwork=yes" "ProtectKernelTunables=yes" "ProtectKernelModules=yes" "ProtectKernelLogs=yes"
  "ProtectControlGroups=yes" "ProtectClock=yes" "ProtectHostname=yes" "ProtectProc=invisible" "RestrictNamespaces=yes"
  "RestrictRealtime=yes" "RestrictSUIDSGID=yes" "LockPersonality=yes" "SystemCallArchitectures=native"
  "SystemCallFilter=@system-service" "SystemCallErrorNumber=EPERM" "CapabilityBoundingSet=" "AmbientCapabilities="
  "RestrictAddressFamilies=AF_UNIX" "IPAddressDeny=any"
)

render_socket() {
  cat <<EOF
# ${SOCK_FILE}
${MARKER}
# GERADO por ops/rerank-service.sh (core-only). Não edite à mão: rode o wrapper (install, depois verify).
[Unit]
Description=onion-vps-rerank — soquete local do reordenador do kg_ask

[Socket]
ListenStream=${SOCK_PATH}
SocketUser=${SVC_USER}
SocketGroup=${CLI_GROUP}
SocketMode=0660
DirectoryMode=0755
Accept=no
Backlog=8
RemoveOnStop=yes

[Install]
WantedBy=sockets.target
EOF
}

render_service() {
  local p
  cat <<EOF
# ${SVC_FILE}
${MARKER}
# GERADO por ops/rerank-service.sh (core-only). Não edite à mão: rode o wrapper (install, depois verify).
# Reordenador do kg_ask: só pelo socket Unix, sem rede nenhuma. Código ${CODE_ID}, ambiente ${LOCK_ID},
# cross-encoder ${CE_NAME}, embedder ${EMB_NAME}@${EMB_REV:0:12}.
# REVERSÃO: bash ops/rerank-service.sh revert (imprime) · revert --apply (executa; ato do maestro)
[Unit]
Description=onion-vps-rerank — reordenador do kg_ask (cross-encoder int8), só por socket Unix
Requires=${UNIT}.socket
After=${UNIT}.socket
StartLimitIntervalSec=300
StartLimitBurst=5

[Service]
Type=notify
NotifyAccess=main
ExecStart=${VENV_DIR}/bin/python -I -B ${CODE_DIR}/server.py ${SERVER_ARGS[*]}
Restart=on-failure
RestartSec=10
TimeoutStartSec=120
EOF
  for p in "${SANDBOX[@]}"; do printf '%s\n' "${p}"; done
  printf '\n[Install]\nWantedBy=multi-user.target\n'
}

TMPD="$(mktemp -d)"; trap 'rm -rf -- "${TMPD}"' EXIT
render_socket > "${TMPD}/${UNIT}.socket"
render_service > "${TMPD}/${UNIT}.service"
if [ "${SUB}" = show ]; then cat "${TMPD}/${UNIT}.socket"; echo; cat "${TMPD}/${UNIT}.service"; exit 0; fi

# ── revert: as units saem; a área em /opt, o log, o índice, o usuário e os grupos ficam (a montagem é aditiva) ──
if [ "${SUB}" = revert ]; then
  cmds=( "systemctl disable --now ${UNIT}.socket ${UNIT}.service" "rm -f ${SOCK_FILE} ${SVC_FILE}" "systemctl daemon-reload" )
  if [ "${APPLY}" = 0 ]; then
    say "ENSAIO da reversão (nada executado); com --apply, depois de guardar as units em ${BACKUP_DIR}:"
    for c in "${cmds[@]}"; do echo "  sudo ${c}"; done
    exit 0
  fi
  exec 9>"${LOCK}" || die 2 "não abri a trava ${LOCK}"
  flock -n 9 || die 2 "outra execução deste wrapper segura ${LOCK}"
  TS="$(date +%Y%m%d-%H%M%S)"
  priv install -d -m 0700 "${BACKUP_DIR}" || die 2 "não criei ${BACKUP_DIR}"
  for f in "${SOCK_FILE}" "${SVC_FILE}"; do
    if priv test -e "${f}"; then priv install -m 0600 "${f}" "${BACKUP_DIR}/$(basename "${f}").${TS}" || die 2 "backup de ${f} falhou"; fi
  done
  priv systemctl disable --now "${UNIT}.socket" "${UNIT}.service" || say "AVISO: disable --now devolveu erro (seguindo)"
  priv rm -f -- "${SOCK_FILE}" "${SVC_FILE}" || die 1 "não removi as units"
  priv systemctl daemon-reload || die 1 "daemon-reload falhou"
  say "revertido: units fora (backup em ${BACKUP_DIR}/*.${TS}); /opt, log, índice, usuário e grupos ficam"
  exit 0
fi

# ── verify: o serviço VIVO ─────────────────────────────────────────────────────────────────────────────────
prop() { sed -n "s/^$1=//p" <<<"$2"; }
verify_live() {
  local show sshow st pid f p ping stat today bad
  show="$(systemctl show "${UNIT}.service" -p ActiveState -p MainPID -p FragmentPath -p DropInPaths -p NeedDaemonReload \
          -p Type -p User -p MemoryMax -p MemorySwapMax -p CPUQuotaPerSecUSec -p PrivateNetwork -p RestrictAddressFamilies \
          -p IPAddressDeny -p ProtectHome -p NoNewPrivileges 2>/dev/null)" || { say "NÃO MEDI: systemctl show ${UNIT}.service"; return 2; }
  sshow="$(systemctl show "${UNIT}.socket" -p ActiveState -p FragmentPath -p DropInPaths -p NeedDaemonReload 2>/dev/null)" \
    || { say "NÃO MEDI: systemctl show ${UNIT}.socket"; return 2; }
  st="$(prop ActiveState "${show}")"; pid="$(prop MainPID "${show}")"
  [ "${st}" = active ] && [[ "${pid}" =~ ^[1-9][0-9]*$ ]] || { say "${UNIT}.service não está ativa (ActiveState=${st:-?})"; return 1; }
  [ "$(prop ActiveState "${sshow}")" = active ] || { say "${UNIT}.socket não está ativo"; return 1; }
  for p in "${show}" "${sshow}"; do
    [ "$(prop NeedDaemonReload "${p}")" = no ] || { say "unit em disco difere da carregada (NeedDaemonReload≠no): rode install"; return 1; }
    [ -z "$(prop DropInPaths "${p}")" ] || { say "drop-in que este wrapper não gera: $(prop DropInPaths "${p}")"; return 1; }
  done
  [ "$(prop FragmentPath "${show}")" = "${SVC_FILE}" ] && [ "$(prop FragmentPath "${sshow}")" = "${SOCK_FILE}" ] \
    || { say "as units carregadas não vêm de ${UNIT_DIR}"; return 1; }
  for f in socket service; do
    priv cmp -s "${UNIT_DIR}/${UNIT}.${f}" "${TMPD}/${UNIT}.${f}" || { say "${UNIT}.${f} instalada DIFERE da renderizada deste commit"; return 1; }
  done
  say "OK as duas units instaladas são as renderizadas deste commit"
  [ "$(prop Type "${show}")" = notify ] || { say "Type efetivo ≠ notify"; return 1; }
  [ "$(prop User "${show}")" = "${SVC_USER}" ] || { say "User efetivo ≠ ${SVC_USER} ($(prop User "${show}"))"; return 1; }
  [ "$(prop MemoryMax "${show}")" = "${MEMORY_MAX_BYTES}" ] && [ "$(prop MemorySwapMax "${show}")" = 0 ] \
    || { say "MemoryMax/MemorySwapMax efetivos fora (esperado ${MEMORY_MAX_BYTES}/0)"; return 1; }
  [ "$(prop CPUQuotaPerSecUSec "${show}")" = 2s ] || { say "CPUQuota efetivo ≠ 200%"; return 1; }
  [ "$(prop PrivateNetwork "${show}")" = yes ] || { say "PrivateNetwork efetivo ≠ yes"; return 1; }
  [ "$(prop RestrictAddressFamilies "${show}")" = AF_UNIX ] || { say "RestrictAddressFamilies efetivo ≠ AF_UNIX"; return 1; }
  [ "$(prop ProtectHome "${show}")" = yes ] && [ "$(prop NoNewPrivileges "${show}")" = yes ] || { say "ProtectHome/NoNewPrivileges ≠ yes"; return 1; }
  say "OK sandbox efetivo: User=${SVC_USER}, notify, MemoryMax 2G sem swap, CPUQuota 200%, PrivateNetwork, só AF_UNIX"
  # o processo: o MainPID não pode ser de root (a unit diz User=, mas o que vale é o que roda)
  local puid suid
  puid="$(ps -o uid= -p "${pid}" 2>/dev/null | tr -d ' ')"; suid="$(id -u "${SVC_USER}" 2>/dev/null)"
  [ -n "${puid}" ] && [ "${puid}" = "${suid}" ] && [ "${puid}" != 0 ] || { say "o MainPID ${pid} não roda como ${SVC_USER} (uid ${puid:-?})"; return 1; }
  stat="$(priv stat -c '%F %a %U %G' "${SOCK_PATH}" 2>/dev/null)" || { say "NÃO MEDI: stat ${SOCK_PATH}"; return 2; }
  [ "${stat}" = "socket 660 ${SVC_USER} ${CLI_GROUP}" ] || { say "${SOCK_PATH} fora do esperado: ${stat}"; return 1; }
  say "OK ${SOCK_PATH}: ${stat}"
  ping="$(priv python3 -I -B -c '
import json, socket, sys, uuid
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.settimeout(5); s.connect(sys.argv[1])
rid = uuid.uuid4().hex; s.sendall(json.dumps({"v": 1, "op": "ping", "id": rid}).encode() + b"\n")
buf = b""
while not buf.endswith(b"\n"):
    c = s.recv(65536)
    if not c: break
    buf += c
m = json.loads(buf)
assert m.get("id") == rid and m.get("ok") is True and m.get("ready") is True, m
print(m["server"], m["model"], m.get("index"))' "${SOCK_PATH}" 2>&1)" || { say "o ping falhou: ${ping}"; return 1; }
  read -r p f _ <<<"${ping}"
  [ "${p}" = "${SERVER_SHA:0:12}" ] && [ "${f}" = "${CE_NAME}" ] || { say "o processo serve outro código ou modelo (${ping})"; return 1; }
  say "OK ping: server ${p} (este commit), modelo ${f}, índice $(awk '{print $3}' <<<"${ping}")"
  today="${LOG_DIR}/requests-$(date -u +%Y-%m-%d).jsonl"
  if priv test -e "${today}"; then
    bad="$(priv python3 -I -B -c '
import json, sys
keys = {"ts", "id", "outcome", "n_cand", "queue_ms", "total_ms"}
print(sum(1 for l in open(sys.argv[1], encoding="utf-8") if set(json.loads(l)) != keys))' "${today}" 2>&1)" \
      || { say "NÃO MEDI o formato do log (${bad})"; return 2; }
    [ "${bad}" = 0 ] || { say "o log do dia tem ${bad} linha(s) com chave fora do contrato (privacidade)"; return 1; }
    say "OK o log do dia só tem as seis chaves do contrato"
  else
    say "OK sem log hoje (nenhum pedido ainda)"
  fi
  say "verify OK — ${UNIT} vivo (MainPID ${pid}), só socket Unix, hashes conferidos pelo READY=1"
}
if [ "${SUB}" = verify ]; then verify_live; exit $?; fi

# ── install: trava e pré-voo ───────────────────────────────────────────────────────────────────────────────
exec 9>"${LOCK}" || die 2 "não abri a trava ${LOCK}"
flock -n 9 || die 2 "outra execução deste wrapper segura ${LOCK}; tente de novo"
PY=/usr/bin/python3
"${PY}" -c 'import sys; sys.exit(0 if sys.version_info[:2] == (3, 12) else 1)' \
  || die 1 "${PY} não é 3.12: o requirements.lock fixa rodas cp312 (refaça o lock para a versão nova)"
"${PY}" -c 'import ensurepip' 2>/dev/null || die 1 "${PY} sem ensurepip (pacote python3-venv): o venv não nasce"
grep -qw avx512_vnni /proc/cpuinfo || die 1 "a CPU não tem avx512_vnni: o arquivo int8 fixado perde a velocidade medida (desenho §7.5)"
sdv="$(systemctl --version 2>/dev/null | awk 'NR==1{print $2}')"
[[ "${sdv}" =~ ^[0-9]+$ ]] && [ "${sdv}" -ge 250 ] || die 1 "systemd ${sdv:-?} < 250"
say "OK máquina: python $("${PY}" -c 'import sys; print(sys.version.split()[0])'), systemd ${sdv}, avx512_vnni"
staged() { priv test -f "$1/${COMPLETE}"; }
need_stage=0
for d in "${CE_DIR}" "${EMB_DIR}" "${VENV_DIR}" "${CODE_DIR}"; do staged "${d}" || need_stage=1; done
if [ "${need_stage}" = 1 ]; then
  pd="${ROOT}"; while [ ! -d "${pd}" ]; do pd="$(dirname "${pd}")"; done
  free_kb="$(df -Pk "${pd}" 2>/dev/null | awk 'NR==2{print $4}')"
  [[ "${free_kb}" =~ ^[0-9]+$ ]] || die 2 "não medi o disco livre em ${pd}"
  [ "${free_kb}" -ge "${MIN_FREE_KB}" ] || die 1 "disco livre em ${pd}: ${free_kb} KB < ${MIN_FREE_KB} KB"
fi

check_hf() {  # <repo> <rev> <"arquivo sha256 tamanho">…: a revisão fixada publica cada arquivo (LFS) com o pin
  local repo="$1" rev="$2"; shift 2
  local api
  api="$(curl -fsS -m 30 --proto '=https' "https://huggingface.co/api/models/${repo}/revision/${rev}?blobs=true" 2>/dev/null)" \
    || { say "NÃO MEDI: a API do Hugging Face não respondeu para ${repo}@${rev:0:12}"; return 2; }
  printf '%s\n' "$@" | python3 -I -c '
import json, sys
api = json.loads(sys.argv[1]); rev = sys.argv[2]
got_rev = api.get("sha")
if got_rev != rev:
    print(f"FALHA a revisão respondida ({got_rev}) não é a fixada"); sys.exit(1)
sib = {s["rfilename"]: s for s in api.get("siblings", [])}
bad = 0
for line in sys.stdin:
    name, digest, size = line.split()
    s = sib.get(name) or {}
    got, got_size = (s.get("lfs") or {}).get("sha256"), s.get("size")
    if got != digest or int(got_size or -1) != int(size):
        print(f"FALHA {name}: publicado {got} ({got_size} B) != fixado {digest[:12]} ({size} B)"); bad += 1
    else:
        print(f"OK {name} {digest[:12]} ({size} B)")
sys.exit(1 if bad else 0)' "${api}" "${rev}" | sed 's/^/    /'
  return "${PIPESTATUS[1]}"
}
check_pypi() {
  local f="$1" line name ver hash js bad=0
  while IFS= read -r line; do
    case "${line}" in ''|'#'*) continue ;; esac
    name="${line%%==*}"; ver="${line#*==}"; ver="${ver%% *}"; hash="${line##*sha256:}"
    js="$(curl -fsS -m 30 --proto '=https' "https://pypi.org/pypi/${name}/${ver}/json" 2>/dev/null)" \
      || { say "NÃO MEDI: o PyPI não respondeu para ${name} ${ver}"; return 2; }
    if python3 -I -c 'import json,sys; d=json.loads(sys.argv[1]); sys.exit(0 if any(u.get("digests",{}).get("sha256")==sys.argv[2] for u in d.get("urls",[])) else 1)' "${js}" "${hash}"; then
      printf '    OK %s %s %s\n' "${name}" "${ver}" "${hash:0:12}"
    else
      printf '    FALHA %s %s: o hash %s não está entre os arquivos publicados\n' "${name}" "${ver}" "${hash:0:12}"; bad=1
    fi
  done < "${f}"
  return "${bad}"
}
say "pins do cross-encoder (${CE_REPO}@${CE_REV:0:12}) e do embedder (${EMB_REPO}@${EMB_REV:0:12}) contra o Hugging Face:"
check_hf "${CE_REPO}" "${CE_REV}" "${CE_FILES[@]}"; r=$?; [ "${r}" = 0 ] || die "${r}" "pin do cross-encoder não confere com a fonte oficial"
check_hf "${EMB_REPO}" "${EMB_REV}" "${EMB_FILES[@]}"; r=$?; [ "${r}" = 0 ] || die "${r}" "pin do embedder não confere com a fonte oficial"
say "locks contra o PyPI:"
check_pypi "${SRC}/pip.lock"; r=$?; [ "${r}" = 0 ] || die "${r}" "pip.lock não confere com o PyPI"
check_pypi "${SRC}/requirements.lock"; r=$?; [ "${r}" = 0 ] || die "${r}" "requirements.lock não confere com o PyPI"

installed=0
for f in socket service; do
  if priv test -e "${UNIT_DIR}/${UNIT}.${f}"; then
    installed=1
    priv cat "${UNIT_DIR}/${UNIT}.${f}" > "${TMPD}/atual.${f}" || die 2 "não li ${UNIT_DIR}/${UNIT}.${f}"
    say "diferença para a ${UNIT}.${f} instalada:"; diff -u "${TMPD}/atual.${f}" "${TMPD}/${UNIT}.${f}" | sed 's/^/    /'
  else
    say "${UNIT}.${f} NOVA:"; sed 's/^/    /' "${TMPD}/${UNIT}.${f}"
  fi
done
if [ "${APPLY}" = 0 ]; then
  say "ENSAIO OK: nada foi escrito. Instalar é ATO DO MAESTRO: bash ops/rerank-service.sh install --apply (pelo \`!\`)."
  exit 0
fi

# ── --apply: usuário, grupos, montagem aditiva ────────────────────────────────────────────────────────────────
if [ "${TEST}" = 0 ]; then
  getent group "${SVC_GROUP}" >/dev/null || priv groupadd --system "${SVC_GROUP}" || die 2 "não criei o grupo ${SVC_GROUP}"
  getent group "${CLI_GROUP}" >/dev/null || priv groupadd --system "${CLI_GROUP}" || die 2 "não criei o grupo ${CLI_GROUP}"
  getent passwd "${SVC_USER}" >/dev/null || priv useradd --system --no-create-home --home-dir /nonexistent \
    --shell /usr/sbin/nologin --gid "${SVC_GROUP}" "${SVC_USER}" || die 2 "não criei o usuário ${SVC_USER}"
  [ "$(id -u "${SVC_USER}")" != 0 ] || die 1 "${SVC_USER} tem uid 0: recusado"
fi
digest_ok() { priv python3 -I -c 'import hashlib,sys; h=hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest(); sys.exit(h!=sys.argv[2])' "$1" "$2"; }
fresh_dir() { if priv test -e "$1"; then priv rm -rf --one-file-system -- "$1" || return 1; fi; priv install -d -m 0755 "$1"; }
stage_hf() {  # <dir> <repo> <rev> <"arquivo sha256 tamanho">…
  local dir="$1" repo="$2" rev="$3"; shift 3
  local line name digest size
  staged "${dir}" && { say "reusa ${dir}"; return 0; }
  fresh_dir "${dir}" || return 1
  for line in "$@"; do
    read -r name digest size <<<"${line}"
    priv install -d -m 0755 "$(dirname "${dir}/${name}")" || return 1
    priv curl -fsSL --proto '=https' --retry 3 -o "${dir}/${name}" "https://huggingface.co/${repo}/resolve/${rev}/${name}" \
      || { say "download falhou: ${repo}/${name}"; return 1; }
    digest_ok "${dir}/${name}" "${digest}" || { say "hash NÃO confere: ${dir}/${name}"; return 1; }
    priv chmod 0644 "${dir}/${name}"
  done
  printf '%s@%s\n' "${repo}" "${rev}" | priv tee "${dir}/${COMPLETE}" >/dev/null
  say "montado ${dir} ($# arquivo(s), hashes conferidos)"
}
stage_venv() {
  staged "${VENV_DIR}" && { say "reusa ${VENV_DIR}"; return 0; }
  fresh_dir "${VENV_DIR}" || return 1
  priv "${PY}" -m venv "${VENV_DIR}" || return 1
  local pa=(-I -m pip install --quiet --disable-pip-version-check --no-cache-dir --require-hashes --only-binary :all: --no-deps)
  priv "${VENV_DIR}/bin/python" "${pa[@]}" -r "${SRC}/pip.lock" || return 1
  priv "${VENV_DIR}/bin/python" "${pa[@]}" -r "${SRC}/requirements.lock" || return 1
  priv "${VENV_DIR}/bin/python" -I -c 'import onnxruntime, tokenizers, numpy' || return 1
  priv chmod -R go-w "${VENV_DIR}"
  printf '%s\n' "${LOCK_ID}" | priv tee "${VENV_DIR}/${COMPLETE}" >/dev/null
  say "montado ${VENV_DIR} (lock por hash; import dos três provado)"
}
stage_code() {
  if staged "${CODE_DIR}" && priv cmp -s "${SRC}/server.py" "${CODE_DIR}/server.py" && priv cmp -s "${KG_VECTOR}" "${CODE_DIR}/kg_vector.py"; then
    say "reusa ${CODE_DIR} (conteúdo conferido)"; return 0
  fi
  fresh_dir "${CODE_DIR}" || return 1
  priv install -m 0644 "${SRC}/server.py" "${CODE_DIR}/server.py" || return 1
  priv install -m 0644 "${KG_VECTOR}" "${CODE_DIR}/kg_vector.py" || return 1
  printf '%s\n' "${CODE_ID}" | priv tee "${CODE_DIR}/${COMPLETE}" >/dev/null
  say "montado ${CODE_DIR}"
}
priv install -d -m 0755 "${ROOT}" "${MODELS_DIR}" "${MODELS_DIR}/${EMB_NAME}" || die 2 "não criei ${ROOT}"
stage_hf "${CE_DIR}" "${CE_REPO}" "${CE_REV}" "${CE_FILES[@]}" || die 1 "montagem do cross-encoder falhou (units não tocadas)"
stage_hf "${EMB_DIR}" "${EMB_REPO}" "${EMB_REV}" "${EMB_FILES[@]}" || die 1 "montagem do embedder falhou (units não tocadas)"
stage_venv || die 1 "montagem do venv falhou (units não tocadas)"
stage_code || die 1 "montagem do código falhou (units não tocadas)"
own_log=(-o "${SVC_USER}" -g "${CLI_GROUP}"); own_idx=(-o "${OPERATOR}" -g "${SVC_GROUP}"); own_unit=(-o root -g root)
[ "${TEST}" = 1 ] && { own_log=(); own_idx=(); own_unit=(); }
priv install -d -m 2750 "${own_log[@]}" "${LOG_DIR}" || die 2 "não criei ${LOG_DIR}"
priv install -d -m 2750 "${own_idx[@]}" "${INDEX_DIR}" || die 2 "não criei ${INDEX_DIR}"

TS="$(date +%Y%m%d-%H%M%S)"
BK=()
if [ "${installed}" = 1 ]; then
  priv install -d -m 0700 "${BACKUP_DIR}" || die 2 "não criei ${BACKUP_DIR}"
  for f in socket service; do
    if priv test -e "${UNIT_DIR}/${UNIT}.${f}"; then
      priv install -m 0600 "${UNIT_DIR}/${UNIT}.${f}" "${BACKUP_DIR}/${UNIT}.${f}.${TS}" || die 2 "backup falhou: sem rede de segurança não se troca"
      BK+=("${BACKUP_DIR}/${UNIT}.${f}.${TS}")
    fi
  done
  say "backup das anteriores: ${BK[*]}"
fi
rollback() {
  echo "[${NAME}] ─── ROLLBACK MANUAL (do maestro, fora da sessão: \`!\` no prompt) ───" >&2
  if [ "${#BK[@]}" -gt 0 ]; then
    for b in "${BK[@]}"; do echo "  sudo install -m 0644 ${b} ${UNIT_DIR}/$(basename "${b%.*}")" >&2; done
    echo "  sudo systemctl daemon-reload && sudo systemctl restart ${UNIT}.socket ${UNIT}.service" >&2
  else
    echo "  bash ops/rerank-service.sh revert --apply" >&2
  fi
}
fail_after() { printf '[%s] ERRO: %s\n' "${NAME}" "$1" >&2; rollback; exit 1; }
priv install "${own_unit[@]}" -m 0644 "${TMPD}/${UNIT}.socket" "${SOCK_FILE}" || fail_after "não instalei ${SOCK_FILE}"
priv install "${own_unit[@]}" -m 0644 "${TMPD}/${UNIT}.service" "${SVC_FILE}" || fail_after "não instalei ${SVC_FILE}"
priv systemctl daemon-reload || fail_after "daemon-reload falhou"
priv systemctl enable "${UNIT}.socket" "${UNIT}.service" >/dev/null 2>&1 || fail_after "systemctl enable falhou"
priv systemctl restart "${UNIT}.socket" || fail_after "restart do .socket recusou"
# Type=notify: o restart só devolve depois do READY=1 (hashes, carga, aquecimento, RSS) ou do TimeoutStartSec
priv systemctl restart "${UNIT}.service" || fail_after "o serviço não chegou ao READY=1 (journalctl -u ${UNIT})"
_vrc=0; verify_live || _vrc=$?
[ "${_vrc}" = 0 ] || fail_after "o verify do serviço vivo $([ "${_vrc}" = 2 ] && echo 'NÃO MEDIU' || echo reprovou) depois do restart"
say "OK — ${UNIT} instalado e provado; código ${CODE_ID}, ambiente ${LOCK_ID}, ${CE_NAME}"
say "falta (ato do maestro): sudo usermod -aG ${CLI_GROUP} <usuário do roteador> e um novo login dele"
exit 0
