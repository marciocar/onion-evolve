#!/usr/bin/env bash
# =============================================================================
# orphan-watch.sh — o vigia de órfão: o passo pesado morre com o dono (KG-232)
#
# POR QUE EXISTE: em 21/12 um `git commit` foi encerrado e o .githooks/pre-commit seguiu sozinho por mais de 1 h, a 308%
# de CPU. Matar o pai não mata o filho, e o gate de um commit que não existe mais não serve a ninguém.
#
# USO (sourçado, no topo do script pesado):
#   . .claude/validation/orphan-watch.sh
#   onion_orphan_watch_start            liga o vigia deste processo ($$); volta sempre 0
#   trap onion_orphan_watch_stop EXIT   desliga; não muda o rc
# O próprio arquivo, executado com --watch, é o vigia: um processo à parte, sem os descritores de quem o ligou.
#
# QUEM É O DONO: o pai medido na partida ($PPID). O dono sumiu quando o pai de agora é OUTRO; nunca «quando é 1»: aqui o
#   órfão vai para o systemd do usuário, e quem nasce com pai 1 (contêiner) está certo. No merge, entre o git e o
#   pre-commit há o pre-merge-commit, que sobrevive ao git: o vigia confere também o pai dele.
# QUEM NÃO SE VIGIA: o líder da própria sessão (`setsid`, serviço do systemd). Foi desligado do pai de propósito. É a
#   forma de rodar solto; `nohup … &` num shell que acaba conta como órfão.
# O QUE MORRE: só este processo e os descendentes dele, pela árvore de pais do /proc, cada pid conferido pelo início (o
#   número do pid se repete). NUNCA o grupo: o hook divide o grupo com o git e com a sessão que o chamou.
# COMO MORRE: congela a árvore (STOP) até não aparecer filho novo, manda TERM, solta dos filhos para a raiz, dá 2 s para
#   a limpeza e manda KILL a quem sobrou. A raiz sai por sinal: rc 143 ou 137, nunca 0. ⚠️ A ORDEM de soltar importa: se
#   a raiz saísse com filho ainda congelado no mesmo grupo, o kernel poderia mandar HUP ao grupo inteiro, vizinho incluso.
#
# LIMITES: só o elo direto é vigiado (se morre quem chamou o git, e o git segue, o hook segue com ele); processo que já
#   se soltou da árvore antes (pai intermediário morto) não é achado; sem /proc não há vigia, e isso é dito.
# =============================================================================

# _ow_stat <pid> → OW_STATE OW_PPID OW_SID OW_START · rc 1 se não existe. Sem fork: roda a cada segundo.
_ow_stat() {
  local s="" IFS=$' \t\n'
  { IFS= read -r -d '' s < "/proc/$1/stat"; } 2>/dev/null || true
  [ -n "${s}" ] || return 1
  s="${s##*) }"                       # o nome do processo pode ter espaço, parêntese e quebra de linha
  # shellcheck disable=SC2086
  set -- ${s}
  [ "$#" -ge 20 ] || return 1
  OW_STATE="$1"; OW_PPID="$2"; OW_SID="$4"; OW_START="${20}"
}

onion_orphan_watch_start() {
  ONION_OW_PID=""
  if ! _ow_stat "$$"; then
    echo "ℹ️  vigia de órfão: sem /proc aqui — sigo sem ele (se o dono morrer, este passo continua)" >&2; return 0
  fi
  [ "${OW_SID}" != "$$" ] || return 0
  local self="$$:${OW_START}" root_start="${OW_START}" links=()
  links=("${self}:${PPID}")
  if [ "${ONION_PRE_MERGE_COMMIT:-}" = 1 ] && _ow_stat "${PPID}"; then links+=("${PPID}:${OW_START}:${OW_PPID}"); fi
  BASH_ENV='' bash "${BASH_SOURCE[0]}" --watch "$$" "${root_start}" "${links[@]}" </dev/null >/dev/null 2>&1 &
  ONION_OW_PID=$!
  disown "${ONION_OW_PID}" 2>/dev/null || true     # fora da tabela de jobs: um `wait` do script não espera o vigia
  return 0
}

onion_orphan_watch_stop() {
  local p="${ONION_OW_PID:-}"
  ONION_OW_PID=""
  [ -n "${p}" ] || return 0
  if _ow_stat "${p}" && [ "${OW_PPID}" = "$$" ]; then kill -TERM "${p}" 2>/dev/null || true; fi
  return 0
}

# ── o vigia (processo à parte) ───────────────────────────────────────────────
_ow_signal() {  # <sinal> <pid> — só se o pid ainda é o MESMO processo
  _ow_stat "$2" && [ "${OW_START}" = "${OW_KNOWN[$2]}" ] && kill "-$1" "$2" 2>/dev/null
}

_ow_freeze() {  # congela a raiz e os descendentes, repetindo até uma volta sem filho novo → OW_KNOWN, OW_ORDER
  local p q grew=1 more
  local -A kids
  while [ "${grew}" = 1 ]; do
    grew=0; kids=()
    for p in /proc/[0-9]*; do
      p="${p#/proc/}"
      [ "${p}" != "$$" ] && _ow_stat "${p}" || continue
      kids["${OW_PPID}"]+=" ${p}:${OW_START}"
    done
    more=("${OW_ORDER[@]}")
    while [ "${#more[@]}" -gt 0 ]; do
      p="${more[0]}"; more=("${more[@]:1}")
      for q in ${kids["${p}"]:-}; do
        [ "${OW_KNOWN["${q%%:*}"]:-}" = "${q#*:}" ] && continue
        OW_KNOWN["${q%%:*}"]="${q#*:}"; OW_ORDER+=("${q%%:*}"); more+=("${q%%:*}"); grew=1
        _ow_signal STOP "${q%%:*}"
      done
    done
  done
}

_ow_alive() {
  local p
  for p in "${OW_ORDER[@]}"; do
    _ow_stat "${p}" && [ "${OW_START}" = "${OW_KNOWN[${p}]}" ] && [ "${OW_STATE}" != Z ] && return 0
  done
  return 1
}

_ow_reap() {
  local root="$1" i log="" t0
  trap '' TERM HUP                    # a raiz, ao sair, desliga o vigia: agora ele fica até o fim
  # a frase vai ao stderr do hook, só se for arquivo ou terminal: escrever num pipe sem leitor travaria o vigia
  if [ -f "/proc/${root}/fd/2" ] || [ -c "/proc/${root}/fd/2" ]; then exec {log}>>"/proc/${root}/fd/2" || log=""; fi
  OW_ORDER=("${root}")
  _ow_signal STOP "${root}"
  _ow_freeze
  for p in "${OW_ORDER[@]}"; do _ow_signal TERM "${p}"; done
  for (( i=${#OW_ORDER[@]}-1; i>=0; i-- )); do _ow_signal CONT "${OW_ORDER[i]}"; done
  t0="${SECONDS}"
  while _ow_alive && [ "$(( SECONDS - t0 ))" -lt 2 ]; do _ow_nap 0.1; done
  if _ow_alive; then
    _ow_freeze                        # quem ignorou o TERM pode ter criado filho
    for (( i=${#OW_ORDER[@]}-1; i>=0; i-- )); do _ow_signal KILL "${OW_ORDER[i]}"; done
  fi
  [ -z "${log}" ] || echo "🛑 vigia de órfão: o dono do pid ${root} morreu; encerrei ele e os descendentes (${#OW_ORDER[@]} processos). Nada foi validado." >&"${log}"
}

_ow_nap() { read -r -t "$1" -u "${OW_NAP_FD}" _ || true; }   # espera sem fork: leitura de um pipe que nunca recebe nada

_ow_watch() {
  local root="$1" start="$2" link pid pstart; shift 2
  declare -gA OW_KNOWN=(["${root}"]="${start}")
  while :; do
    _ow_stat "${root}" && [ "${OW_START}" = "${start}" ] && [ "${OW_STATE}" != Z ] || return 0   # o vigiado acabou
    for link in "$@"; do
      IFS=: read -r pid pstart owner <<< "${link}"
      if ! _ow_stat "${pid}" || [ "${OW_START}" != "${pstart}" ] || [ "${OW_PPID}" != "${owner}" ]; then
        _ow_reap "${root}"; return 0
      fi
    done
    _ow_nap 1
  done
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  [ "${1:-}" = --watch ] && [ "$#" -ge 4 ] || { echo "uso: sourçar e chamar onion_orphan_watch_start (veja o cabeçalho)" >&2; exit 2; }
  shift
  LC_ALL=C; cd / || exit 2
  # os descritores herdados (trava de carga, fila, pipe de quem espera a saída) não ficam presos aqui
  for f in "/proc/$$/fd/"*; do
    f="${f##*/}"
    case "${f}" in 0|1|2|255|*[!0-9]*) ;; *) eval "exec ${f}>&-" ;; esac
  done
  exec {OW_NAP_FD}<> <(:) || exit 2
  _ow_watch "$@"
fi
