#!/usr/bin/env bash
# Lease de carga da máquina compartilhada: transforma a regra de carga da VPS, que era acordo entre as
# sessões (o "lock social" de C_SO_RODIZIO_DE_CPU_E_LOCK_SOCIAL), em mecanismo que qualquer chamador usa.
#
# ── POR QUE EXISTE (medido na noite de 2026-11-05/06) ──────────────────────────────────────────────
# Cada agente escrevia o seu `until [ load -lt 12 ]`, com tetos diferentes; um script de lab esperava por
# 16, sem dizer quando desistia; e o pre-commit de uma forja rodou 192 famílias por 70 min com o load entre
# 13 e 16, porque nada no caminho perguntava pela carga. Houve também espera por `pgrep -f`, que casa o
# próprio shell e nunca libera. Regra repetida à mão em cada sessão é regra que diverge: vira peça única.
#
# Uso:
#   bash ops/load-lease.sh check              rc 0 livre · rc 3 ocupado (load ≥ HIGH) · rc 2 não mediu
#   bash ops/load-lease.sh wait [--max S] [--priority P1|P2|P3]
#                                             rc 0 liberou · rc 4 teto estourado (diz o load) · rc 2 não mediu
#   bash ops/load-lease.sh run [--max S] [--priority P1|P2|P3] -- <cmd…>
#                                             espera a carga E uma das N vagas de PASSO PESADO (flock; N
#                                             derivado da carga, ver load_lease_acquire) e roda <cmd> segurando a vaga; rc = o do <cmd>, ou 4 se o teto estourou
#                                             (pela carga ou pela vaga), sem rodar o <cmd>
#   bash ops/load-lease.sh status             load, PSI, memória, a régua vigente e a sugestão derivada
#   . ops/load-lease.sh                       (sourçado) define load_lease_check/_wait/_acquire/_release
#                                             e load_lease_reexec (porta de admissão do passo pesado direto)
#
# Contrato:
#   · A RÉGUA vem de configuração: ops/load-lease.conf (chave=valor, LIDO, nunca executado) e a variável
#     de ambiente de mesmo nome por cima. Default = os números de hoje (HIGH 15, RESUME 12, teto 1800 s).
#     Mudar a régua é decisão do maestro; `status` imprime a sugestão derivada de nproc e memória, rotulada
#     como sugestão, para ele selar (nó D_SO_LIMITES_DERIVADOS_DO_LEASE_1106).
#   · HISTERESE, como a regra: `wait` libera NA HORA se o load já está abaixo de HIGH; se precisou esperar,
#     só libera abaixo de RESUME. `check` é o instante: < HIGH livre, ≥ HIGH ocupado.
#   · SAÍDA DISTINGUÍVEL: "liberou" (rc 0) e "teto estourado com load N" (rc 4) nunca se confundem; a espera
#     é dita NA HORA e a cada 5 min. Teto estourado nunca segue calado.
#   · O SINAL é o load de 1 min (a régua de hoje). A pressão de CPU do kernel (/proc/pressure/cpu, some
#     avg10) sai junto em toda linha, para a série que decide a troca de sinal existir.
#   · A VAGA DE BANCADA CHEIA é um arquivo de lock por usuário, no MESMO lugar das vagas da bancada
#     (/run/user/<uid>/ se for meu, senão /tmp/…-<uid>): comum a toda worktree e sessão. O fd da vaga NÃO
#     desce ao <cmd> (neto órfão não segura vaga; dono morto por kill -9 solta a vaga com o próprio fd).
#   · VAGA ÓRFÃ (2026-11-22): quem pega a vaga SOURÇADO (o pr-finalize) passa o fd a todo filho, e o filho que
#     sobrevive ao dono segura o flock. Ao contar, a vaga presa cujo dono registrado morreu (ou cujo pid foi
#     reusado) não conta; a do dono vivo mas órfão (ppid 1) deixa de contar depois de ONION_LOAD_ORPHAN_MAX.
#     Ninguém é morto: a vaga só sai da conta, e a admissão por carga segue valendo. Fonte trocável: ONION_LOAD_PROC.
#   · ANINHADO: quem já foi admitido exporta ONION_LOAD_LEASE_HELD; um chamador de dentro (o pre-commit que
#     o pr-finalize dispara, uma família da bancada que invoca o hook) não espera de novo nem disputa a vaga
#     que o pai segura (deadlock). A bancada exporta ONION_LOAD_LEASE_HELD=bench para as famílias.
#   · DESLIGADO e DITO: ONION_LOAD_LEASE=off (escape declarado), o runner do CI (GITHUB_ACTIONS=true: um
#     job por runner, a fila é do GitHub) e a plataforma sem /proc/loadavg passam direto, com uma linha
#     dizendo por quê. Fonte que existe e não se lê = rc 2 (falha fechada).
#   · CLASSE DO PEDIDO (SAC-584, 2026-11-29): --priority P1|P2|P3 ou ONION_LOAD_PRIORITY (a flag vence); sem classe,
#     P3. Classe inválida = rc 2. P1 = batuta dourada ou frente selada que destrava outra sessão · P2 = PR que destrava
#     outra sessão · P3 = rotina. Ver «FILA POR CLASSE» abaixo.
#   · CPU TOMADA PELO PROVEDOR (KG-vps-588, D_SO_PROVIDER_STEAL_LANE_1224, 2026-12-24): com o steal medido ACIMA de
#     ONION_LOAD_STEAL_HIGH (40%) e a carga abaixo de HIGH, a pressão de CPU não segura o P1 que pega VAGA, e ele só
#     entra sem nenhuma outra vaga pega. Ver «EXCEÇÃO DO STEAL» abaixo.
#   · Fontes trocáveis para a bancada: ONION_LOAD_SOURCE (loadavg), ONION_LOAD_PSI_DIR, ONION_LOAD_MEMINFO,
#     ONION_LOAD_LEASE_DIR (diretório da vaga), ONION_LOAD_PROCSTAT (/proc/stat; a troca sai dita na linha).

# ── FILA POR CLASSE (SAC-584, medido na noite de 2026-11-29) ───────────────────────────────────────────────
# A carga ficou entre 12 e 25 a noite toda e a vaga ia a quem sondava primeiro: o PR P1 que destravava a messaging
# (o da revogação) morreu 3 vezes esperando vaga, igual a um lint P3. Dar «P1» por mensagem não mudava nada, porque o
# lease não repartia a vaga entre quem espera. Agora:
#   · quem espera deixa um BILHETE (queue.<pid>: classe, pid, início do processo, hora) no diretório da vaga. Sob a
#     trava de admissão, quem tem classe mais BAIXA cede enquanto houver bilhete VIVO de classe mais alta. Bilhete de
#     dono morto, de pid reusado ou mais velho que ONION_LOAD_ORPHAN_MAX é apagado (não trava a fila para sempre).
#   · VAGA RESERVADA AO P1: com a carga entre RESUME e HIGH, o P1 entra sem esperar cair abaixo de RESUME e conta
#     uma vaga a mais que as N derivadas da carga (N+1 em toda carga abaixo de HIGH, nunca acima de ONION_LOAD_SLOTS_MAX).
#   · o bilhete entra só DEPOIS de o dono passar a régua da própria classe, e sai enquanto ele volta a esperar a carga:
#     quem ainda não pode entrar não trava quem já pode. Quem morre esperando deixa o bilhete, e a poda o apaga na
#     hora: dono morto, pid reusado ou bilhete mais velho que o teto de espera gravado nele. Com load ≥ HIGH (ou psi na régua) NINGUÉM entra, nem o P1:
#     a régua do maestro segue teto duro.
#   · a mesma classe disputa como antes (quem sonda primeiro): o defeito medido foi ENTRE classes.
LL_PRIO_FLAG=""
_ll_prio() {  # → LL_PRIO (1|2|3) · rc 2 se a classe declarada não é P1, P2 nem P3
  local v="${LL_PRIO_FLAG:-${ONION_LOAD_PRIORITY:-P3}}"
  case "${v}" in P1|p1) LL_PRIO=1 ;; P2|p2) LL_PRIO=2 ;; P3|p3) LL_PRIO=3 ;;
    *) echo "load-lease: classe '${v}' inválida (--priority ou ONION_LOAD_PRIORITY: P1, P2 ou P3)" >&2; return 2 ;; esac
  return 0
}

_ll_root() { local d; d="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd)"; printf '%s' "${d}"; }
_LL_DIR_SELF="$(_ll_root)"

# lê chave=valor do conf (sem executar) e deixa a variável de ambiente vencer
_ll_conf() {
  local key="$1" def="$2" file="${ONION_LOAD_LEASE_CONF:-${_LL_DIR_SELF}/load-lease.conf}" v=""
  if [ -n "${!key:-}" ]; then printf '%s' "${!key}"; return 0; fi
  if [ -r "${file}" ]; then
    v="$(LC_ALL=C awk -F= -v k="${key}" '$0 !~ /^[[:space:]]*#/ && $1 == k { sub(/^[^=]*=/, ""); gsub(/[[:space:]]/, ""); print; exit }' "${file}")"
  fi
  printf '%s' "${v:-${def}}"
}
_ll_num() { case "$1" in ''|*[!0-9.]*|*.*.*|.) return 1 ;; *) return 0 ;; esac; }

_ll_load_settings() {
  LL_HIGH="$(_ll_conf ONION_LOAD_HIGH 15)"
  LL_RESUME="$(_ll_conf ONION_LOAD_RESUME 12)"
  LL_MAX="$(_ll_conf ONION_LOAD_WAIT_MAX 1800)"
  LL_POLL="$(_ll_conf ONION_LOAD_POLL 20)"
  LL_PSI_HIGH="$(_ll_conf ONION_LOAD_PSI_HIGH '')"
  LL_STEAL_HIGH="$(_ll_conf ONION_LOAD_STEAL_HIGH '')"
  LL_SLOTS_MAX="$(_ll_conf ONION_LOAD_SLOTS_MAX 4)"
  LL_SLOT_CPUS="$(_ll_conf ONION_LOAD_SLOT_CPUS 2)"
  LL_ORPHAN_MAX="$(_ll_conf ONION_LOAD_ORPHAN_MAX 7200)"
  local bad=""
  if [ -n "${LL_PSI_HIGH}" ]; then _ll_num "${LL_PSI_HIGH}" || bad="ONION_LOAD_PSI_HIGH='${LL_PSI_HIGH}'"; fi
  if [ -n "${LL_STEAL_HIGH}" ]; then _ll_num "${LL_STEAL_HIGH}" || bad="${bad:+${bad} }ONION_LOAD_STEAL_HIGH='${LL_STEAL_HIGH}'"; fi
  _ll_num "${LL_HIGH}" || bad="${bad:+${bad} }ONION_LOAD_HIGH='${LL_HIGH}'"
  _ll_num "${LL_RESUME}" || bad="${bad:+${bad} }ONION_LOAD_RESUME='${LL_RESUME}'"
  case "${LL_MAX}" in ''|*[!0-9]*) bad="${bad:+${bad} }ONION_LOAD_WAIT_MAX='${LL_MAX}'" ;; esac
  case "${LL_POLL}" in ''|*[!0-9]*|0) bad="${bad:+${bad} }ONION_LOAD_POLL='${LL_POLL}'" ;; esac
  case "${LL_SLOTS_MAX}" in ''|*[!0-9]*|0) bad="${bad:+${bad} }ONION_LOAD_SLOTS_MAX='${LL_SLOTS_MAX}'" ;; esac
  case "${LL_ORPHAN_MAX}" in ''|*[!0-9]*) bad="${bad:+${bad} }ONION_LOAD_ORPHAN_MAX='${LL_ORPHAN_MAX}'" ;; esac
  _ll_num "${LL_SLOT_CPUS}" && LC_ALL=C awk -v c="${LL_SLOT_CPUS}" 'BEGIN { exit !(c > 0) }' || bad="${bad:+${bad} }ONION_LOAD_SLOT_CPUS='${LL_SLOT_CPUS}'"
  if [ -n "${bad}" ]; then echo "load-lease: régua inválida (${bad}) — não julgo carga com número que não é número" >&2; return 2; fi
  if LC_ALL=C awk -v r="${LL_RESUME}" -v h="${LL_HIGH}" 'BEGIN { exit !(r > h) }'; then
    echo "load-lease: régua inválida (RESUME ${LL_RESUME} > HIGH ${LL_HIGH}) — a histerese ficaria ao contrário" >&2; return 2
  fi
  return 0
}

# load de 1 min (texto) ou rc 2
_ll_load1() {
  local src="${ONION_LOAD_SOURCE:-/proc/loadavg}" v
  v="$(LC_ALL=C awk 'NR==1 { print $1 }' "${src}" 2>/dev/null)" || v=""
  _ll_num "${v}" || { echo "load-lease: não li o load de ${src} (leu '${v}')" >&2; return 2; }
  printf '%s' "${v}"
}
_ll_psi() {  # cpu some avg10, ou "?"
  local f="${ONION_LOAD_PSI_DIR:-/proc/pressure}/cpu" v
  v="$(LC_ALL=C sed -n '1s/.*avg10=\([0-9.]*\).*/\1/p' "${f}" 2>/dev/null)"
  printf '%s' "${v:-?}"
}
_ll_ge() { LC_ALL=C awk -v a="$1" -v b="$2" 'BEGIN { exit !(a >= b) }'; }
_ll_lt() { LC_ALL=C awk -v a="$1" -v b="$2" 'BEGIN { exit !(a < b) }'; }
# PSI como 2º sinal é OPCIONAL (ONION_LOAD_PSI_HIGH vazio = desligado, o default de hoje). Ligado, ocupa
# também com psi ≥ PSI_HIGH e só retoma com psi abaixo dele. PSI ILEGÍVEL com o sinal ligado = NÃO MEDIDO, e a
# admissão cai só na carga, dizendo (achado da revisão independente de 2026-11-10): a 1ª forma tratava como
# "ocupado", e num kernel sem /proc/pressure (CONFIG_PSI desligado, psi=0 no boot) todo fechamento morria no teto.
# ── EXCEÇÃO DO STEAL (KG-vps-588, decisão do maestro de 2026-12-24) ────────────────────────────────────────
# Medido em 2026-12-24: com carga entre 10 e 13 o lease segurou um fechamento por 824 s porque o psi passava de 30%, e
# era o provedor que tomava de 58% a 69% da CPU. Esperar não devolve CPU que o vizinho tomou. Por isso o psi deixa de
# segurar quando TUDO vale: o pedido é P1; está no caminho da VAGA (_LL_SLOT_PATH, só o load_lease_acquire liga: `check` e
# `wait` não dão vaga e não teriam como garantir «um por vez»); e o steal medido é MAIOR que ONION_LOAD_STEAL_HIGH. Quem
# passa por aqui entra só com ZERO vagas pegas (k=1 no acquire, sob a trava de admissão). A carga não entra na
# exceção: todo chamador julga load < HIGH ANTES de perguntar pelo psi. O steal é o delta de duas leituras do
# /proc/stat, nunca o load; sem medida (fonte ilegível, contador parado ou andando para trás) vale a régua de sempre.
LL_STEAL_WINDOW=2   # s entre as duas leituras
LL_STEAL_PCT=""     # não vazio = o último julgamento do psi passou pela exceção, com este steal
_LL_STEAL_SAID=0; _LL_STEAL_UNMEASURED_SAID=0
_ll_cpu_ticks() {  # "total steal" da linha `cpu` (user a steal; guest já está dentro de user) · vazio = não leu
  LC_ALL=C awk '$1 == "cpu" { if (NF < 9) exit; for (i = 2; i <= 9; i++) { if ($i !~ /^[0-9]+$/) exit; t += $i }
    printf "%.0f %.0f", t, $9; exit }' "${ONION_LOAD_PROCSTAT:-/proc/stat}" 2>/dev/null
}
_ll_steal_lane() {  # rc 0 = o psi não segura este pedido, e LL_STEAL_PCT diz o steal · rc 1 = vale a régua de sempre
  local a b pct rc=0 src="${ONION_LOAD_PROCSTAT:+ [BANCADA: /proc/stat trocado por ${ONION_LOAD_PROCSTAT}]}"
  [ "${_LL_SLOT_PATH:-0}" = 1 ] || return 1
  [ "${LL_PRIO:-3}" = 1 ] || return 1
  [ -n "${LL_STEAL_HIGH:-}" ] || return 1
  a="$(_ll_cpu_ticks)"; sleep "${LL_STEAL_WINDOW}"; b="$(_ll_cpu_ticks)"
  pct="$(LC_ALL=C awk -v a="${a}" -v b="${b}" -v h="${LL_STEAL_HIGH}" 'BEGIN {
    if (split(a, x, " ") != 2 || split(b, y, " ") != 2) exit 2
    dt = y[1] - x[1]; ds = y[2] - x[2]; if (dt <= 0 || ds < 0 || ds > dt) exit 2
    printf "%.1f", 100 * ds / dt; exit !(100 * ds > h * dt) }')" || rc=$?
  if [ "${rc}" -gt 1 ] && [ "${_LL_STEAL_UNMEASURED_SAID}" = 0 ]; then _LL_STEAL_UNMEASURED_SAID=1
    echo "load-lease: CPU tomada pelo provedor NÃO MEDIDA (${ONION_LOAD_PROCSTAT:-/proc/stat}) — vale a régua de sempre${src}" >&2
  fi
  [ "${rc}" = 0 ] || return 1
  LL_STEAL_PCT="${pct}"
  [ "${_LL_STEAL_SAID}" = 1 ] || { _LL_STEAL_SAID=1
    echo "load-lease: EXCEÇÃO DO STEAL — o provedor toma ${pct}% da CPU (acima de ${LL_STEAL_HIGH}%, medido em ${LL_STEAL_WINDOW} s): o psi não segura este P1, que só entra sem nenhuma outra vaga pega${src}" >&2; }
  return 0
}
_LL_PSI_SAID=0
_ll_psi_busy() {
  LL_STEAL_PCT=""
  [ -n "${LL_PSI_HIGH:-}" ] || return 1
  local v; v="$(_ll_psi)"
  if [ "${v}" = "?" ]; then
    [ "${_LL_PSI_SAID}" = 1 ] || { _LL_PSI_SAID=1; echo "load-lease: psi de CPU ilegível (${ONION_LOAD_PSI_DIR:-/proc/pressure}/cpu) — 2º sinal NÃO MEDIDO, julgo só pela carga" >&2; }
    return 1
  fi
  _ll_ge "${v}" "${LL_PSI_HIGH}" || return 1
  ! _ll_steal_lane
}

# rc 0 = passa direto (desligado, CI, aninhado), dizendo por quê; rc 1 = o lease julga
_ll_bypass() {
  if [ "${ONION_LOAD_LEASE:-on}" = "off" ]; then echo "load-lease: DESLIGADO por ONION_LOAD_LEASE=off (escape declarado; a carga não foi julgada)" >&2; return 0; fi
  if [ "${GITHUB_ACTIONS:-}" = "true" ]; then echo "load-lease: runner do CI (GITHUB_ACTIONS=true) — um job por runner, a carga não é julgada aqui" >&2; return 0; fi
  # Plataforma SEM a fonte (macOS, BSD: não há /proc/loadavg) não tem o que medir: passa e diz. Fonte que
  # EXISTE e não se lê (ou lê lixo) segue rc 2, falha fechada: ali a régua deveria valer e não pôde.
  if [ ! -e "${ONION_LOAD_SOURCE:-/proc/loadavg}" ]; then echo "load-lease: sem fonte de carga (${ONION_LOAD_SOURCE:-/proc/loadavg} não existe nesta plataforma) — a carga não é julgada aqui" >&2; return 0; fi
  if [ -n "${ONION_LOAD_LEASE_HELD:-}" ]; then echo "load-lease: aninhado (admitido por ${ONION_LOAD_LEASE_HELD}) — não espero de novo" >&2; return 0; fi
  return 1
}

load_lease_check() {
  _ll_load_settings || return 2
  _ll_bypass && return 0
  local l; l="$(_ll_load1)" || return 2
  if _ll_ge "${l}" "${LL_HIGH}"; then
    echo "load-lease: OCUPADO — load ${l} ≥ ${LL_HIGH} (psi cpu $(_ll_psi)%); não abra trabalho pesado novo" >&2; return 3
  fi
  if _ll_psi_busy; then
    echo "load-lease: OCUPADO — psi cpu $(_ll_psi)% ≥ ${LL_PSI_HIGH} (load ${l}); não abra trabalho pesado novo" >&2; return 3
  fi
  echo "load-lease: livre — load ${l} < ${LL_HIGH} (psi cpu $(_ll_psi)%)" >&2; return 0
}

# load_lease_wait [teto em s] → rc 0 liberou · 4 teto estourado · 2 não mediu
load_lease_wait() {
  _ll_load_settings || return 2
  local max="${1:-${LL_MAX}}"
  case "${max}" in ''|*[!0-9]*) echo "load-lease: teto '${max}' não é inteiro de segundos" >&2; return 2 ;; esac
  _ll_prio || return 2
  _ll_bypass && return 0
  # a retomada do P1 é HIGH, não RESUME: é a vaga reservada «mesmo com a carga entre 12 e 15» (SAC-584)
  local l t0=${SECONDS} el last=0 res="${LL_RESUME}"
  [ "${LL_PRIO}" = 1 ] && res="${LL_HIGH}"
  l="$(_ll_load1)" || return 2
  if _ll_lt "${l}" "${LL_HIGH}" && ! _ll_psi_busy; then
    echo "load-lease: liberou — load ${l} < ${LL_HIGH} na chegada (psi cpu $(_ll_psi)%)" >&2; return 0
  fi
  echo "load-lease: ⏳ ocupado (load ${l}, régua ${LL_HIGH}${LL_PSI_HIGH:+; psi ${LL_PSI_HIGH}}) — espero cair abaixo de ${res}$([ "${LL_PRIO}" = 1 ] && printf ' (P1: a vaga reservada)') (teto ${max}s, sondagem ${LL_POLL}s; psi cpu $(_ll_psi)%)" >&2
  while :; do
    el=$(( SECONDS - t0 ))
    if [ "${el}" -ge "${max}" ]; then
      echo "load-lease: TETO ESTOURADO com load ${l} após ${el}s (régua: abaixo de ${res}; psi cpu $(_ll_psi)%) — o trabalho pesado NÃO foi liberado" >&2
      return 4
    fi
    sleep "$(( LL_POLL < max - el ? LL_POLL : (max - el > 0 ? max - el : 1) ))"
    l="$(_ll_load1)" || return 2
    if _ll_lt "${l}" "${res}" && ! _ll_psi_busy; then
      echo "load-lease: liberou — load ${l} < ${res} após $(( SECONDS - t0 ))s de espera (psi cpu $(_ll_psi)%)" >&2; return 0
    fi
    el=$(( SECONDS - t0 ))
    if [ $(( el - last )) -ge 300 ]; then last=${el}; echo "load-lease: ⏳ ainda load ${l} após ${el}s (teto ${max}s)" >&2; fi
  done
}

_ll_lockdir() {
  local uid; uid="$(id -u 2>/dev/null || echo x)"
  if [ -n "${ONION_LOAD_LEASE_DIR:-}" ]; then printf '%s' "${ONION_LOAD_LEASE_DIR}"
  elif [ -d "/run/user/${uid}" ] && [ -O "/run/user/${uid}" ] && [ -w "/run/user/${uid}" ]; then printf '%s' "/run/user/${uid}/onion-load-lease"
  else printf '%s' "/tmp/onion-load-lease-${uid}"; fi
}

LL_FD=""; LL_LOCK=""
# ── VAGAS DE PASSO PESADO: semáforo de N, com N DERIVADO DA CARGA (a batuta, 2026-11-10) ───────────────────────
# Medido às 13:35 UTC de 2026-11-10: com UMA vaga, a fila tinha 4 passos pesados (mutantes, pr-finalize, lint,
# revisor) esperando um ao outro com o load em 3,5 numa máquina de 8 CPUs — o mutex serializava o que cabia
# junto. Agora há N vagas (arquivos slot.<i>.lock, um flock cada), e N se mede A CADA tentativa:
#   N = piso((RESUME − load1) / ONION_LOAD_SLOT_CPUS), entre 1 e ONION_LOAD_SLOTS_MAX
# A folga é medida até a RÉGUA SELADA (abaixo de RESUME a máquina está livre, D_SO_LIMITES_DERIVADOS_DO_LEASE_1106),
# não até nproc: a 1ª versão usava nproc, e o dogfood real deu N=1 já com load 5,3 em 8 CPUs, serializando de novo
# o que a régua do maestro chama de livre. Com carga baixa entram vários juntos; perto de RESUME, N cai a 1; com a carga na régua (load ≥ HIGH
# ou psi ≥ PSI_HIGH) NENHUM novo entra, quantas vagas houver livres: a admissão por carga vem antes da vaga, e é
# re-julgada enquanto se espera vaga. É a forma de mercado da admissão por recurso (`parallel --load`, os slots por
# recurso do Temporal). Quem já entrou não sai se N encolher: a vaga é de admissão, não de preempção.
_ll_slots() {  # $1 = load1 → N
  LC_ALL=C awk -v n="${LL_RESUME}" -v l="$1" -v c="${LL_SLOT_CPUS}" -v m="${LL_SLOTS_MAX}" \
    'BEGIN { k = int((n - l) / c); if (k < 1) k = 1; if (k > m) k = m; print k }'
}
_ll_holders() {  # quem segura as vagas, numa linha
  local d="$1" f out=""
  local i why
  for f in "${d}"/slot.*.holder; do
    [ -s "${f}" ] || continue
    i="${f##*/slot.}"; i="${i%.holder}"; why=""
    why="$(_ll_slot_stale "${d}" "${i}")" || why=""
    out="${out:+${out} | }$(basename "${f}" .holder): $(cat "${f}")${why:+ [fora da conta: ${why}]}"
  done
  printf '%s' "${out:-nenhum dono registrado}"
}
# ── VAGA ÓRFÃ (defeito medido em 2026-11-21/22) ──────────────────────────────────────────────────────────────
# Um lint-selftest completo cujo pai já tinha morrido (reparentado ao PID 1) segurou uma vaga por 7h42, e as filas
# das outras sessões pararam atrás dele. Medido como o lease registra o dono: o flock é do fd, e o slot.<i>.holder
# diz `pid <dono> · <quem> · desde <UTC>`. Pego SOURÇADO (o pr-finalize), o fd desce a TODO filho (lsof em
# 2026-11-22: o fd da vaga aberto em bash, subshells e python3 do pré-voo); o dono morre e o filho segue com a
# vaga. Pego pelo `run`, o dono é o próprio `run`, vivo enquanto o comando roda, e órfão se a sessão que o
# chamou acabou. Não dá para soltar o flock de outro processo sem matá-lo, e matar processo alheio está fora:
# a vaga presa sem dono legítimo SÓ SAI DA CONTA. A varredura conta sempre 2×SLOTS_MAX vagas, e o candidato pode
# cair numa vaga além de SLOTS_MAX (uma por órfã), para que a órfã não ocupe o lugar de uma livre. Critérios, com o pid lido de ONION_LOAD_PROC:
#   · dono registrado MORTO (sem /proc/<pid>), ou pid REUSADO (o início do processo difere do gravado) ⇒ na hora;
#   · dono vivo e ÓRFÃO (o pai mudou desde a pegada; no holder antigo, ppid 1 ou pai `systemd`) há
#     ONION_LOAD_ORPHAN_MAX s ou mais ⇒ sai da conta;
#   · holder de outro PID namespace, ou gravado há menos de LL_STALE_GRACE s ⇒ CONTA;
#   · vaga presa SEM dono registrado (holder vazio) há ONION_LOAD_ORPHAN_MAX s pelo mtime do holder ⇒ sai da conta;
#   · holder em formato desconhecido, ou sem /proc nesta plataforma ⇒ CONTA (na dúvida a vaga é do dono).
_ll_proc() { printf '%s' "${ONION_LOAD_PROC:-/proc}"; }
_ll_pstat() {  # $1 = pid → "ppid início" (campos 4 e 22 do stat) · rc 1 se o processo não existe
  local s; s="$(cat "$(_ll_proc)/$1/stat" 2>/dev/null)" || return 1
  [ -n "${s}" ] || return 1
  s="${s##*) }"   # o comm pode ter espaço e parêntese: corta até o ÚLTIMO ") "
  LC_ALL=C awk '{ print $2, $20 }' <<< "${s}"
}
_ll_mystart() { local v; v="$(_ll_pstat "$$")" && printf '%s' "${v#* }"; }
_ll_pidns() { local v; v="$(readlink "$(_ll_proc)/${1:-self}/ns/pid" 2>/dev/null)" && printf '%s' "${v//[^0-9]/}"; }
LL_STALE_GRACE=5   # s: holder mais novo que isto acabou de ser gravado (motor antigo grava FORA da trava de admissão)
# _ll_slot_stale <dir> <i> → rc 0 (e o motivo no stdout) = a vaga está presa sem dono legítimo · rc 1 = conta
_ll_slot_stale() {
  local h="$1/slot.$2.holder" rec pid since st0 pai0 ns0 nsme cur ppid start now t age pcomm orphan
  [ -d "$(_ll_proc)" ] || return 1
  [ -e "${h}" ] || return 1
  now="$(date -u +%s)"
  rec="$(cat "${h}" 2>/dev/null)"
  if [ -z "${rec}" ]; then
    t="$(stat -c %Y "${h}" 2>/dev/null)" || return 1
    age=$(( now - t ))
    [ "${age}" -ge "${LL_ORPHAN_MAX}" ] || return 1
    printf 'presa sem dono registrado há %ss (teto %ss)' "${age}" "${LL_ORPHAN_MAX}"; return 0
  fi
  pid="$(LC_ALL=C sed -n 's/^pid \([0-9][0-9]*\) .*/\1/p' <<< "${rec}")"
  [ -n "${pid}" ] || return 1
  since="$(LC_ALL=C sed -n 's/.* desde \([0-9][0-9T:-]*Z\).*/\1/p' <<< "${rec}")"
  st0="$(LC_ALL=C sed -n 's/.* início \([0-9][0-9]*\).*/\1/p' <<< "${rec}")"
  pai0="$(LC_ALL=C sed -n 's/.* pai \([0-9][0-9]*\).*/\1/p' <<< "${rec}")"
  ns0="$(LC_ALL=C sed -n 's/.* pidns \([0-9][0-9]*\).*/\1/p' <<< "${rec}")"
  # outro PID namespace (sandbox, contêiner): o pid gravado não é o deste /proc — na dúvida, CONTA
  nsme="$(_ll_pidns)"
  [ -n "${ns0}" ] && [ -n "${nsme}" ] && [ "${ns0}" != "${nsme}" ] && return 1
  # holder recém-gravado não se julga como morto: o motor ANTIGO grava o holder depois de soltar a trava de
  # admissão, e nessa janela o arquivo ainda traz o dono anterior (achado da revisão independente de 2026-11-22)
  t="$(stat -c %Y "${h}" 2>/dev/null)" || return 1
  [ $(( now - t )) -ge "${LL_STALE_GRACE}" ] || return 1
  if ! cur="$(_ll_pstat "${pid}")"; then
    printf 'dono pid %s MORTO' "${pid}"; return 0
  fi
  ppid="${cur%% *}"; start="${cur#* }"
  if [ -n "${st0}" ] && [ "${st0}" != "${start}" ]; then
    printf 'dono pid %s MORTO (o pid foi reusado: início %s, gravado %s)' "${pid}" "${start}" "${st0}"; return 0
  fi
  # ÓRFÃO: o pai mudou desde a pegada (reparentado a QUALQUER subreaper: tini, shim, systemd --user), ou, no
  # holder antigo sem o pai gravado, ppid 1 ou pai `systemd`
  pcomm="$(cat "$(_ll_proc)/${ppid}/comm" 2>/dev/null)"; orphan=0
  if [ -n "${pai0}" ] && [ "${ppid}" != "${pai0}" ]; then orphan=1; fi
  if [ "${ppid}" = 1 ] || [ "${pcomm}" = systemd ]; then orphan=1; fi
  if [ "${orphan}" = 1 ]; then
    t="$(date -u -d "${since}" +%s 2>/dev/null)" || return 1
    age=$(( now - t ))
    [ "${age}" -ge "${LL_ORPHAN_MAX}" ] || return 1
    printf 'dono pid %s ÓRFÃO (ppid %s) há %ss, acima do teto de %ss' "${pid}" "${ppid}" "${age}" "${LL_ORPHAN_MAX}"; return 0
  fi
  return 1
}
# ── bilhetes da fila por classe (SAC-584) ──
LL_TICKET=""
_ll_ticket_put() {  # $1 = dir · grava queue.<pid> com a classe
  LL_TICKET="$1/queue.$$"
  printf 'classe P%s · pid %s · início %s · pidns %s · teto %s · desde %s · %s\n' "${LL_PRIO}" "$$" "$(_ll_mystart)" "$(_ll_pidns)" \
    "${2:-${LL_MAX}}" "$(date -u +%FT%TZ)" "${ONION_LOAD_LEASE_WHO:-${0##*/}}" > "${LL_TICKET}" 2>/dev/null || LL_TICKET=""
}
_ll_ticket_drop() { [ -n "${LL_TICKET}" ] && rm -f "${LL_TICKET}" 2>/dev/null; LL_TICKET=""; return 0; }
# _ll_ticket_live <arquivo> → rc 0 = o dono vive (conta na fila) · rc 1 = morto/reusado/velho (e o bilhete é apagado)
_ll_ticket_live() {
  local f="$1" rec pid st0 ns0 nsme cur t wait_max
  rec="$(cat "${f}" 2>/dev/null)" || return 1
  pid="$(LC_ALL=C sed -n 's/.* pid \([0-9][0-9]*\) .*/\1/p' <<< "${rec}")"
  st0="$(LC_ALL=C sed -n 's/.* início \([0-9][0-9]*\) .*/\1/p' <<< "${rec}")"
  ns0="$(LC_ALL=C sed -n 's/.* pidns \([0-9][0-9]*\) .*/\1/p' <<< "${rec}")"
  wait_max="$(LC_ALL=C sed -n 's/.* teto \([0-9][0-9]*\) .*/\1/p' <<< "${rec}")"
  t="$(stat -c %Y "${f}" 2>/dev/null)" || return 1
  # mais velho que o PRÓPRIO teto de espera do dono (gravado no bilhete; sem ele, ONION_LOAD_ORPHAN_MAX): quem esperava já
  # desistiu ou morreu sem limpar (TERM, OOM, outro namespace de PID). Sai da fila (achado do refutador isolado, 29/11)
  if [ $(( $(date -u +%s) - t )) -ge $(( ${wait_max:-${LL_ORPHAN_MAX}} + 60 )) ]; then rm -f "${f}" 2>/dev/null; return 1; fi
  [ -n "${pid}" ] || { rm -f "${f}" 2>/dev/null; return 1; }
  [ -d "$(_ll_proc)" ] || return 0
  nsme="$(_ll_pidns)"
  [ -n "${ns0}" ] && [ -n "${nsme}" ] && [ "${ns0}" != "${nsme}" ] && return 0   # outro namespace: na dúvida, conta
  if ! cur="$(_ll_pstat "${pid}")"; then rm -f "${f}" 2>/dev/null; return 1; fi
  if [ -n "${st0}" ] && [ "${st0}" != "${cur#* }" ]; then rm -f "${f}" 2>/dev/null; return 1; fi
  return 0
}
# _ll_outranked <dir> → rc 0 (e quem, no stdout) = há bilhete vivo de classe MAIS ALTA que a minha
_ll_outranked() {
  local f c
  for f in "$1"/queue.*; do
    [ -e "${f}" ] || continue
    [ "${f}" = "${LL_TICKET}" ] && continue
    c="$(LC_ALL=C sed -n '1s/^classe P\([123]\) .*/\1/p' "${f}" 2>/dev/null)"
    [ -n "${c}" ] || continue
    [ "${c}" -lt "${LL_PRIO}" ] || continue
    _ll_ticket_live "${f}" || continue
    printf 'P%s (%s)' "${c}" "${f##*/}"; return 0
  done
  return 1
}
_ll_queue_line() {  # a fila de espera numa linha (status, mensagens)
  local f out=""
  for f in "$1"/queue.*; do
    [ -e "${f}" ] || continue
    _ll_ticket_live "${f}" || continue
    out="${out:+${out} | }$(cut -d'·' -f1-2 "${f}" 2>/dev/null | tr -s ' ')"
  done
  printf '%s' "${out:-ninguém esperando}"
}

# load_lease_acquire [teto] → rc 0 com a vaga em LL_FD (exporta ONION_LOAD_LEASE_HELD) · 4 teto · 2 erro
# Só serve SOURÇADO: a vaga vive enquanto o shell que a pegou viver (é fd, não arquivo).
load_lease_acquire() {
  local _rc
  _ll_acquire_body "$@"; _rc=$?
  _ll_ticket_drop   # o bilhete é da ESPERA: pegou a vaga, estourou o teto ou falhou, sai da fila
  return "${_rc}"
}
_ll_acquire_body() {
  _ll_load_settings || return 2
  _ll_prio || return 2
  local max="${1:-${LL_MAX}}" t0=${SECONDS} rc d l k i fd afd busy cand ci said=0 left stale why scan stale_said=0 out_by said_prio=0 kp _LL_SLOT_PATH=1
  case "${max}" in ''|*[!0-9]*) echo "load-lease: teto '${max}' não é inteiro de segundos" >&2; return 2 ;; esac
  _ll_bypass && return 0
  command -v flock >/dev/null 2>&1 || { echo "load-lease: flock ausente (util-linux) — não há vaga para dar" >&2; return 2; }
  d="$(_ll_lockdir)"
  if [ ! -d "${d}" ]; then ( umask 077; mkdir -p "${d}" ) 2>/dev/null || { echo "load-lease: não criei ${d}" >&2; return 2; }; fi
  if [ -L "${d}" ] || [ ! -O "${d}" ] || [ -n "$(find "${d}" -maxdepth 0 -perm /022 2>/dev/null)" ]; then
    echo "load-lease: ${d} é link, não é meu ou aceita escrita de outros — recuso usar como vaga" >&2; return 2
  fi
  load_lease_wait "${max}"; rc=$?; [ "${rc}" = 0 ] || return "${rc}"
  # o bilhete entra DEPOIS de passar a régua da própria classe: um P2 que ainda espera a carga abaixo de RESUME não pode
  # travar o P3 que já pode entrar (inversão medida pelo refutador isolado em 29/11: load 13, P2 e P3 rc 4, ninguém rodou)
  _ll_ticket_put "${d}" "${max}"
  while :; do
    l="$(_ll_load1)" || return 2
    # a carga voltou à régua enquanto eu esperava vaga: nenhum novo entra; volto a esperar a CARGA no teto que resta
    if _ll_ge "${l}" "${LL_HIGH}" || _ll_psi_busy; then
      left=$(( max - (SECONDS - t0) )); [ "${left}" -gt 0 ] || left=0
      _ll_ticket_drop   # voltou a esperar a CARGA: sai da fila enquanto espera, pelo mesmo motivo de cima
      load_lease_wait "${left}"; rc=$?; [ "${rc}" = 0 ] || return "${rc}"
      _ll_ticket_put "${d}" "${max}"
      continue
    fi
    k="$(_ll_slots "${l}")"
    # a vaga reservada ao P1 (SAC-584): N+1 em TODA carga abaixo de HIGH, com teto em ONION_LOAD_SLOTS_MAX. Monotônica: a 1ª
    # cura (só com load ≥ RESUME) barrava o P1 em load 11 e o admitia em 13 (2ª passada do refutador isolado, 29/11); e o
    # teto não deixa o P1 furar SLOTS_MAX (com SLOTS_MAX 1, o mutex declarado, não há vaga reservada)
    kp=""; if [ "${LL_PRIO}" = 1 ] && [ "${k}" -lt "${LL_SLOTS_MAX}" ]; then k=$(( k + 1 )); kp=1; fi
    # exceção do steal (KG-vps-588): vaga ÚNICA — nem as N da carga nem a reservada; com qualquer dono, espera
    if [ -n "${LL_STEAL_PCT}" ]; then k=1; kp=""; fi
    # CONTA OS DONOS, não o índice (achado da revisão independente de 2026-11-10, REJECTED no a19e127): a 1ª forma
    # tentava só as vagas 0..N−1, e com as vagas 1 a 3 tomadas e N=1 uma 4ª entrava na vaga 0 — 4 passos juntos.
    # Agora, sob a trava de ADMISSÃO (admit.lock: contar e pegar é um ato só), varro TODAS as SLOTS_MAX vagas, conto
    # as tomadas e só entro se tomadas < N, na 1ª livre.
    exec {afd}>>"${d}/admit.lock" || { echo "load-lease: não abri ${d}/admit.lock" >&2; return 2; }
    flock -w 10 "${afd}" || { exec {afd}>&-; echo "load-lease: a trava de admissão ficou presa 10 s" >&2; return 2; }
    # varre SEMPRE 2×SLOTS_MAX: um dono legítimo numa vaga extra (aberta por uma órfã que depois soltou) tem de
    # seguir na conta; varrer só até SLOTS_MAX o deixava invisível e admitia além de N (achado da revisão
    # independente de 2026-11-22, reproduzido). O candidato é a 1ª livre; ele nunca passa de SLOTS_MAX + órfãs, porque
    # com todas as vagas abaixo disso tomadas os donos legítimos já são SLOTS_MAX ≥ N.
    # classe mais alta esperando: cedo a vez, sem contar vaga (a fila por classe vem antes da vaga)
    if out_by="$(_ll_outranked "${d}")"; then
      exec {afd}>&-
      if [ "$(( SECONDS - t0 ))" -ge "${max}" ]; then
        echo "load-lease: TETO ESTOURADO cedendo a vez a ${out_by} (sou P${LL_PRIO}) após $(( SECONDS - t0 ))s — NÃO rodei" >&2; return 4
      fi
      [ "${said_prio}" = 1 ] || { said_prio=1; echo "load-lease: ⏳ cedo a vez: há pedido de classe mais alta esperando (${out_by}; sou P${LL_PRIO})" >&2; }
      sleep "$(( LL_POLL < 2 ? LL_POLL : 2 ))"; continue
    fi
    busy=0; cand=""; ci=""; stale=0; scan=$(( 2 * LL_SLOTS_MAX ))
    for (( i = 0; i < scan; i++ )); do
      exec {fd}>>"${d}/slot.${i}.lock" || { exec {afd}>&-; echo "load-lease: não abri ${d}/slot.${i}.lock" >&2; return 2; }
      if flock -n "${fd}"; then
        if [ -z "${cand}" ]; then cand="${fd}"; ci="${i}"; else exec {fd}>&-; fi
      elif why="$(_ll_slot_stale "${d}" "${i}")"; then
        # vaga ÓRFÃ: sai da conta (a varredura de 2×SLOTS_MAX acha a livre além dela)
        exec {fd}>&-; stale=$(( stale + 1 ))
        [ "${stale_said}" = 1 ] || echo "load-lease: vaga slot.${i} presa sem dono legítimo NÃO conta — ${why}; ninguém foi morto: a vaga só saiu da conta" >&2
      else busy=$(( busy + 1 )); exec {fd}>&-; fi
    done
    [ "${stale}" -gt 0 ] && stale_said=1
    if [ -n "${cand}" ] && [ "${busy}" -lt "${k}" ]; then
      LL_FD="${cand}"; LL_LOCK="${d}/slot.${ci}.lock"
      # o holder se grava AINDA SOB a trava de admissão: escrito depois, quem contasse no meio leria o dono anterior
      # (morto) e tiraria da conta uma vaga que acabou de ter dono
      printf 'pid %s · %s · desde %s · início %s · pai %s · pidns %s · classe P%s\n' "$$" "${ONION_LOAD_LEASE_WHO:-${0##*/}}" "$(date -u +%FT%TZ)" \
        "$(_ll_mystart)" "${PPID}" "$(_ll_pidns)" "${LL_PRIO}" > "${d}/slot.${ci}.holder" 2>/dev/null || true
      exec {afd}>&-
      export ONION_LOAD_LEASE_HELD="${LL_LOCK}"
      echo "load-lease: vaga de passo pesado PEGA ($(( busy + 1 )) de ${k}: N derivado de load ${l}${kp:+, +1 reservada ao P1}${LL_STEAL_PCT:+, vaga ÚNICA pela exceção do steal: ${LL_STEAL_PCT}% da CPU tomada pelo provedor${ONION_LOAD_PROCSTAT:+ [BANCADA]}}; classe P${LL_PRIO}; ${LL_LOCK})" >&2
      return 0
    fi
    [ -n "${cand}" ] && exec {cand}>&-
    exec {afd}>&-
    if [ "$(( SECONDS - t0 ))" -ge "${max}" ]; then
      echo "load-lease: TETO ESTOURADO esperando vaga de passo pesado (${busy} donos para ${k} vagas de load ${l}: $(_ll_holders "${d}")) após $(( SECONDS - t0 ))s — NÃO rodei" >&2
      return 4
    fi
    if [ "${said}" = 0 ]; then said=1
      echo "load-lease: ⏳ vagas de passo pesado OCUPADAS (${busy} donos para ${k} vagas de load ${l}: $(_ll_holders "${d}")) — espero (teto $(( max - (SECONDS - t0) ))s)" >&2
    fi
    # a vaga se sonda a cada 2 s no máximo: o dogfood real esperou 20 s a mais (a sondagem da CARGA) depois de a vaga soltar
    sleep "$(( LL_POLL < 2 ? LL_POLL : 2 ))"
  done
}
load_lease_release() {
  [ -n "${LL_FD}" ] || return 0
  : > "${LL_LOCK%.lock}.holder" 2>/dev/null || true
  flock -u "${LL_FD}" 2>/dev/null || true
  exec {LL_FD}>&-
  LL_FD=""; unset ONION_LOAD_LEASE_HELD
}

# load_lease_reexec <quem> <script> [args…] — PORTA DE ADMISSÃO do passo pesado chamado DIRETO (a batuta, 2026-11-10).
# Medido em 2026-11-10: três agentes rodaram bancada (`lint-selftest.sh --only …`) e mutantes
# (`ops/mutate-and-restore.sh`) juntos, chamados à mão, e a carga foi a 16–19. Nenhum dos dois passava pelo
# lease: a bancada se marcava "já admitida" (ONION_LOAD_LEASE_HELD=bench) supondo que quem a chama esperou
# antes, e o harness de mutantes não perguntava nada. A cura improvisada foi um `flock` num arquivo do
# scratchpad mais "esperar a carga cair": a mesma regra repetida à mão, que diverge.
# Chamada no topo do script pesado, ela o RE-EXECUTA sob `run` (espera a carga E uma das N vagas de passo
# pesado da máquina) e não volta; já admitido (o pai segura a vaga: pre-commit, pr-finalize, a própria
# bancada), ela volta 0 e o script segue no mesmo processo. ONION_LOAD_LEASE_REEXEC é a GUARDA DO LAÇO:
# quando o lease passa direto (desligado, CI, sem fonte) o `run` não exporta HELD, e sem a guarda o
# script se re-executaria para sempre.
load_lease_reexec() {
  local who="${1:-?}"; shift || true
  [ -n "${ONION_LOAD_LEASE_HELD:-}" ] && return 0
  [ -n "${ONION_LOAD_LEASE_REEXEC:-}" ] && return 0
  [ "$#" -ge 1 ] || { echo "load-lease: reexec sem script" >&2; return 2; }
  export ONION_LOAD_LEASE_REEXEC=1 ONION_LOAD_LEASE_WHO="${who}"
  exec bash "${BASH_SOURCE[0]}" run -- bash "$@"   # o PRÓPRIO arquivo do lease (a cópia da bancada também)
}

load_lease_status() {
  _ll_load_settings || return 2
  local n l psi memav memtot lab_gb="${ONION_LOAD_LAB_GB:-1}" reserve_gb="${ONION_LOAD_MEM_RESERVE_GB:-4}" mi="${ONION_LOAD_MEMINFO:-/proc/meminfo}"
  n="$(nproc 2>/dev/null || echo 1)"
  l="$(_ll_load1 2>/dev/null || echo '?')"; psi="$(_ll_psi)"
  memav="$(LC_ALL=C awk '/^MemAvailable:/ { printf "%d", $2/1024 }' "${mi}" 2>/dev/null)"
  memtot="$(LC_ALL=C awk '/^MemTotal:/ { printf "%d", $2/1024 }' "${mi}" 2>/dev/null)"
  echo "load-lease status"
  echo "  medido agora : load1 ${l} · psi cpu some avg10 ${psi}% · nproc ${n} · memória disponível ${memav:-?} MB de ${memtot:-?} MB"
  echo "  régua VIGENTE: HIGH ${LL_HIGH} · RESUME ${LL_RESUME} · psi ${LL_PSI_HIGH:-desligado} · exceção do steal ${LL_STEAL_HIGH:-desligada}${LL_STEAL_HIGH:+% (P1, vaga única)} · teto ${LL_MAX}s (ops/load-lease.conf; o ambiente vence)"
  # SUGESTÃO, não vigente: load ≥ nproc já é fila; a régua derivada põe a retomada em nproc e o
  # bloqueio em 1,5×nproc, mais o PSI ≥ 30 como 2º sinal. Medida que a sustenta (sysstat, 878 intervalos
  # de 10 min, 2026-10-30 a 11-06): o PSI do instante prevê a espera por CPU dos 10 min seguintes melhor
  # que o load (correlação 0,83 contra 0,68), e o HIGH 15 de hoje pegou só 6 dos 15 intervalos
  # congestionados (≥ 40% do tempo com tarefa esperando CPU) contra 13 do load ≥ 12 e 13 do psi ≥ 30. Manter
  # 15/12 e LIGAR o psi 30 pega os mesmos 13 com menos alarme falso (22 contra 27 do load 12 com psi 30).
  # Série e script: docs/evolution/research/session-orchestration-2026-11/data/psi-vs-load*.
  # A memória dá um teto próprio de labs simultâneos (lab ≈ ${lab_gb} GB, reserva ${reserve_gb} GB).
  # Quem sela a troca é o maestro (D_SO_LIMITES_DERIVADOS_DO_LEASE_1106).
  local sh sr labs
  sr="${n}"; sh=$(( n + n / 2 ))
  labs="?"
  if [ -n "${memav}" ]; then labs=$(( (memav / 1024 - reserve_gb) / lab_gb )); [ "${labs}" -ge 0 ] || labs=0; fi
  echo "  SUGESTÃO (não vigente; decisão do maestro):"
  echo "    · medida: manter HIGH ${LL_HIGH}/RESUME ${LL_RESUME} e ligar ONION_LOAD_PSI_HIGH=30 (2º sinal do kernel)"
  echo "    · derivada de nproc: HIGH ${sh} (1,5×nproc) · RESUME ${sr} (nproc)"
  echo "    · derivada da memória: labs simultâneos ≤ ${labs} (disponível − ${reserve_gb} GB, ${lab_gb} GB cada)"
  local d; d="$(_ll_lockdir)"
  local k; k="$(_ll_slots "${l}" 2>/dev/null || echo '?')"
  echo "  fila por classe (SAC-584): $(_ll_queue_line "${d}") · sem classe declarada vale P3; P1 retoma abaixo de HIGH e conta N+1 vagas"
  echo "  vagas de passo pesado: ${k} agora (piso((RESUME ${LL_RESUME} − load) / ${LL_SLOT_CPUS}), entre 1 e ${LL_SLOTS_MAX}) · donos: $(_ll_holders "${d}")"
  return 0
}

# ── execução direta ──────────────────────────────────────────────────────────────────────────────
if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
  set -u
  cmd="${1:-}"; shift || true
  max=""
  while :; do
    case "${1:-}" in
      --max) max="${2:-}"; shift 2 || { echo "load-lease: --max sem valor" >&2; exit 2; } ;;
      --priority) [ -n "${2:-}" ] || { echo "load-lease: --priority sem valor" >&2; exit 2; }; LL_PRIO_FLAG="$2"; shift 2 ;;
      *) break ;;
    esac
  done
  case "${cmd}" in
    check) load_lease_check; exit $? ;;
    wait)  load_lease_wait ${max:+"${max}"}; exit $? ;;
    status) load_lease_status; exit $? ;;
    run)
      [ "${1:-}" = "--" ] && shift
      [ "$#" -ge 1 ] || { echo "load-lease: run sem comando (uso: run [--max S] -- <cmd…>)" >&2; exit 2; }
      load_lease_acquire ${max:+"${max}"}; rc=$?; [ "${rc}" = 0 ] || exit "${rc}"
      # SEM trap de sinal, como na origin/main: o trap que apagava o bilhete segurava o TERM até o fim do comando ou do
      # sleep da espera e fazia o laço do chamador sobreviver ao Ctrl-C (2ª e 5ª passadas do refutador isolado, 29/11).
      # O bilhete de quem morreu esperando é podado na hora pelo pid (dono morto ou pid reusado). LIMITE HERDADO e
      # DECLARADO: TERM/HUP só ao pid do wrapper deixa o comando órfão com a vaga solta (card filho SAC-608).
      if [ -n "${LL_FD}" ]; then
        "$@" {LL_FD}>&-; rc=$?
      else
        "$@"; rc=$?
      fi
      load_lease_release
      exit "${rc}" ;;
    *) sed -n '12,22p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
  esac
fi
