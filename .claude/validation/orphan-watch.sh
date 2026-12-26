#!/usr/bin/env bash
# =============================================================================
# orphan-watch.sh — o vigia de órfão: o passo pesado morre com o dono (KG-232)
#
# POR QUE EXISTE: em 21/12 um `git commit` foi encerrado e o .githooks/pre-commit seguiu sozinho por mais de 1 h, a 308%
# de CPU. Matar o pai não mata o filho, e o gate de um commit que não existe mais não serve a ninguém.
#
# USO (sourçado, no topo do script pesado):
#   . .claude/validation/orphan-watch.sh
#   onion_orphan_watch_start   liga o vigia deste processo ($$); volta sempre 0
#   onion_orphan_watch_stop    parada DECLARADA, só no fim normal; não muda o rc. ⚠️ Nunca num trap EXIT sem condição: o
#                              bash o roda também quando morre por sinal, e o vigia sairia deixando os filhos
# O próprio arquivo, executado com --watch, é o vigia: um processo à parte, em sessão própria, sem os descritores de quem
# o ligou. O sinal ao grupo e o terminal que cai não o alcançam.
#
# QUEM É O DONO: o pai medido na partida ($PPID). O dono sumiu quando o pai de agora é OUTRO; nunca «quando é 1»: aqui o
#   órfão vai para o systemd do usuário, e quem nasce com pai 1 (contêiner) está certo. No merge, entre o git e o
#   pre-commit há o pre-merge-commit, que sobrevive ao git: o vigia confere também o pai dele, pelo valor que ele exporta
#   (ONION_PRE_MERGE_OWNER="<pid dele>:<pai dele>"), porque o git pode morrer antes de o vigia ligar. O valor só vale se o
#   pid for o do nosso pai; senão se mede. Ele só decide se a NOSSA árvore cai: nunca aponta quem morre, e o elo direto
#   é vigiado com ou sem ele.
# QUANDO AGE: o dono morreu, ou este processo sumiu sem parada declarada (kill -9, sinal ao grupo, terminal perdido).
# QUEM NÃO SE VIGIA: o líder da própria sessão (`setsid`, serviço do systemd). Foi desligado do pai de propósito, e é a
#   ÚNICA forma suportada de rodar solto. `nohup … &` não basta: quando o shell acaba, o passo perde o dono e cai (só
#   escapa se o shell acabou antes de ele começar, o que é corrida e não garantia).
# O QUE MORRE: este processo e os descendentes dele, pela árvore de pais do /proc, mais os que o vigia já tinha visto
#   abaixo dele (lista guardada a cada volta), cada pid conferido pelo início (o número do pid se repete). NUNCA o grupo:
#   o hook divide o grupo com o git e com a sessão que o chamou.
# COMO MORRE: congela a árvore (STOP) até não aparecer filho novo, manda TERM, solta dos filhos para a raiz, dá 1,5 s para
#   a limpeza e manda KILL a quem sobrou. A raiz sai por sinal: rc 143 ou 137, nunca 0. ⚠️ A ORDEM de soltar importa: se
#   a raiz saísse com filho ainda congelado no mesmo grupo, o kernel poderia mandar HUP ao grupo inteiro, vizinho incluso.
#
# LIMITES:
#   · só o elo direto é vigiado: se morre quem chamou o git, e o git segue, o hook segue com ele;
#   · quem nasceu E se soltou da árvore entre duas voltas (1 s) não é achado; sem /proc/<pid>/task/<tid>/children não há
#     lista, e só a morte do dono é coberta; sem /proc não há vigia, e isso é dito;
#   · kill -9 no próprio vigia o desliga; sem o comando `setsid`, ele fica no grupo do hook, e o sinal ao grupo o mata
#     também: aí só a morte do dono é coberta;
#   · o pre-commit do ADOTANTE (utils/adopt/githook-pre-commit-onion.tpl) ainda não liga o vigia: lá o defeito continua.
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
  local root_start="${OW_START}" links=("$$:${OW_START}:${PPID}") owner detach=()
  if [ "${ONION_PRE_MERGE_COMMIT:-}" = 1 ] && _ow_stat "${PPID}"; then
    owner="${ONION_PRE_MERGE_OWNER:-}"
    if [[ "${owner}" =~ ^${PPID}:([0-9]+)$ ]]; then owner="${BASH_REMATCH[1]}"; else owner="${OW_PPID}"; fi
    links+=("${PPID}:${OW_START}:${owner}")
  fi
  if command -v setsid >/dev/null 2>&1; then detach=(setsid); fi
  BASH_ENV='' ${detach[@]+"${detach[@]}"} bash "${BASH_SOURCE[0]}" --watch "$$" "${root_start}" "${links[@]}" </dev/null >/dev/null 2>&1 &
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

_ow_walk() {  # [STOP] — uma volta: junta os descendentes de quem já se conhece e esquece os mortos → OW_KNOWN, OW_ORDER,
              # OW_GREW=1 se apareceu gente nova. Com STOP, congela cada um ANTES de ler os filhos dele. Sem fork.
  local p q f line i keep=()
  local -A kids=()
  OW_GREW=0
  if [ "${OW_CHILDREN}" = 0 ]; then            # kernel sem a lista de filhos: uma varredura do /proc por volta
    for p in /proc/[0-9]*; do _ow_stat "${p#/proc/}" && kids["${OW_PPID}"]+=" ${p#/proc/}"; done
  fi
  for (( i=0; i<${#OW_ORDER[@]}; i++ )); do     # a lista cresce durante o laço, e os novos também são visitados
    p="${OW_ORDER[i]}"
    if ! _ow_stat "${p}" || [ "${OW_START}" != "${OW_KNOWN["${p}"]:-}" ]; then   # morreu, ou o número já é de outro processo
      unset "OW_KNOWN[${p}]"; continue
    fi
    keep+=("${p}")
    [ -z "${1:-}" ] || _ow_signal STOP "${p}"
    line="${kids["${p}"]:-}"
    if [ "${OW_CHILDREN}" = 1 ]; then
      for f in "/proc/${p}/task/"*/children; do { IFS= read -r q; } 2>/dev/null < "${f}" || true; line+=" ${q}"; q=""; done
    fi
    for q in ${line}; do
      [ "${q}" != "$$" ] && [ -z "${OW_KNOWN["${q}"]:-}" ] && _ow_stat "${q}" || continue
      OW_KNOWN["${q}"]="${OW_START}"; OW_ORDER+=("${q}"); OW_GREW=1
    done
  done
  OW_ORDER=("${keep[@]}")
}

_ow_freeze() { OW_GREW=1; while [ "${OW_GREW}" = 1 ]; do _ow_walk STOP; done; }   # até uma volta sem filho novo

_ow_alive() {
  local p
  for p in "${OW_ORDER[@]}"; do
    _ow_stat "${p}" && [ "${OW_START}" = "${OW_KNOWN[${p}]}" ] && [ "${OW_STATE}" != Z ] && return 0
  done
  return 1
}

_ow_reap() {
  local root="$1" i p log="" t0
  trap '' TERM HUP                    # a raiz, ao sair, desliga o vigia: agora ele fica até o fim
  # a frase vai ao stderr do hook, só se for arquivo ou terminal: escrever num pipe sem leitor travaria o vigia
  if [ -f "/proc/${root}/fd/2" ] || [ -c "/proc/${root}/fd/2" ]; then exec {log}>>"/proc/${root}/fd/2" || log=""; fi
  _ow_freeze
  for p in "${OW_ORDER[@]}"; do _ow_signal TERM "${p}"; done
  for (( i=${#OW_ORDER[@]}-1; i>=0; i-- )); do _ow_signal CONT "${OW_ORDER[i]}"; done
  t0="${EPOCHREALTIME/[.,]/}"
  while _ow_alive && [ "$(( ${EPOCHREALTIME/[.,]/} - t0 ))" -lt 1500000 ]; do _ow_nap 0.1; done
  if _ow_alive; then
    _ow_freeze                        # quem ignorou o TERM pode ter criado filho
    for (( i=${#OW_ORDER[@]}-1; i>=0; i-- )); do _ow_signal KILL "${OW_ORDER[i]}"; done
  fi
  [ -z "${log}" ] || echo "🛑 vigia de órfão: o dono do pid ${root} morreu; encerrei ele e os descendentes (${#OW_ORDER[@]} processos). Nada foi validado. Para rodar solto de propósito, use setsid (nohup não basta)." >&"${log}"
}

_ow_nap() { read -r -t "$1" -u "${OW_NAP_FD}" _ || true; }   # espera sem fork: leitura de um pipe que nunca recebe nada

_ow_watch() {
  local root="$1" start="$2" link pid pstart owner; shift 2
  declare -gA OW_KNOWN=(["${root}"]="${start}"); OW_ORDER=("${root}")
  OW_CHILDREN=0; [ ! -r "/proc/$$/task/$$/children" ] || OW_CHILDREN=1
  while :; do
    _ow_stat "${root}" && [ "${OW_START}" = "${start}" ] && [ "${OW_STATE}" != Z ] || break
    for link in "$@"; do
      IFS=: read -r pid pstart owner <<< "${link}"
      if ! _ow_stat "${pid}" || [ "${OW_START}" != "${pstart}" ] || [ "${OW_PPID}" != "${owner}" ]; then
        _ow_reap "${root}"; return 0
      fi
    done
    [ "${OW_CHILDREN}" = 0 ] || _ow_walk   # a varredura inteira do /proc a cada segundo custaria CPU visível
    _ow_nap 1
  done
  # a raiz sumiu e ninguém me parou: ela morreu por fora, e o que eu vi abaixo dela ficou sem dono
  _ow_walk
  [ "${#OW_ORDER[@]}" = 0 ] || _ow_reap "${root}"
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
