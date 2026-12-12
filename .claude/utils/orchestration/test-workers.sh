#!/usr/bin/env bash
# ===========================================================================
# test-workers.sh — quantos workers o runner de teste pode abrir AGORA numa máquina compartilhada (SAC-1139).
#
# ── POR QUE EXISTE (medido em 2026-12-11/12) ────────────────────────────────────────────────────
# Carga 42 numa VPS de 8 núcleos, sem nada perdido: quatro sessões rodavam teste pesado ao mesmo tempo, cada runner com
# o padrão dele (jest com ~14 workers, nx, o bench de CI de um adotante de campo, a bancada do core). O load-lease do core
# (ops/load-lease.sh) só disciplina a maquinaria do core; o runner de teste de outra sessão abre workers ≈ nproc sem
# olhar a carga. No messaging, mutantes caíram por falta de vaga (1800 s) e bateram o teto de 180 min sem defeito no
# código. Este helper dá a qualquer sessão ou adotante o número de workers, derivado da MESMA régua do lease.
#
# ── A CONTA (fonte única: a régua do lease, sem limiar novo) ─────────────────────────────────────
# O helper SOURÇA o ops/load-lease.sh e usa as funções dele: a régua (load-lease.conf + ambiente: HIGH, RESUME,
# PSI_HIGH, SLOT_CPUS, SLOTS_MAX), a leitura da carga (_ll_load1, ONION_LOAD_SOURCE) e do psi (_ll_psi_busy).
#   · ocupada (load1 ≥ HIGH, ou psi ≥ PSI_HIGH com o 2º sinal ligado)  → 1 worker, e diz para esperar o lease
#   · na borda (RESUME ≤ load1 < HIGH)                                  → 1 worker
#   · livre (load1 < RESUME)  → N = piso(RESUME − load1), a folga em CPUs até a retomada, entre 1 e
#                               min(SLOTS_MAX × SLOT_CPUS, nproc): o orçamento de passo pesado do lease e a máquina
# SEM LEASE (o ops/load-lease.sh não foi achado, ONION_LOAD_LEASE=off ou a plataforma sem fonte de carga): o PADRÃO
# CONSERVADOR DECLARADO = 2 workers, que é uma vaga de passo pesado no default do lease (ONION_LOAD_SLOT_CPUS=2), dito
# na saída. O 2 é FIXO (espelha o default do lease, que sem lease não se lê), declarado e não derivado.
# CI: só o runner HOSPEDADO pelo GitHub (GITHUB_ACTIONS=true e RUNNER_ENVIRONMENT=github-hosted) tem a máquina só para
# um job, e aí o número é nproc. O runner AUTO-HOSPEDADO (self-hosted, ou sem RUNNER_ENVIRONMENT) divide a máquina com
# as sessões e com os outros runners (medido em 2026-12-12: três runners na VPS de 8 núcleos, um deles o bench do
# adotante de campo do incidente), e cai na régua como qualquer sessão (achado B1 do refutador).
#
# NX: o --parallel do nx é o número de TAREFAS simultâneas, e cada tarefa jest abre os workers do jest. Limitar só o nx
# multiplicaria (N tarefas × ~nproc workers, achado B2 do refutador). A receita é uma tarefa por vez e os N workers
# repassados ao runner: `nx affected -t test --parallel=1 -- --maxWorkers=N`. NX_PARALLEL sai 1 no --env pelo mesmo motivo.
#
# Onde acho o lease, nesta ordem: ONION_LOAD_LEASE_SCRIPT → <raiz git do diretório atual>/ops/load-lease.sh →
# <raiz git deste script>/ops/load-lease.sh. O ops/ é do core e não viaja: no adotante da mesma máquina, aponte
# ONION_LOAD_LEASE_SCRIPT para o lease do core; sem isso vale o padrão conservador.
#
# Uso:
#   test-workers.sh                 o número, de onde veio, e as linhas prontas para jest, nx e pytest
#   test-workers.sh --n             só o número (ex.: npx jest --maxWorkers="$(test-workers.sh --n)")
#   test-workers.sh --env           linhas `export …` para `eval "$(test-workers.sh --env)"`: ONION_TEST_WORKERS=N,
#                                   NX_PARALLEL=1 (o nx lê; uma tarefa por vez, ver NX acima), PYTEST_XDIST_WORKERS=N e
#                                   PYTEST_XDIST_AUTO_NUM_WORKERS=N (o pytest-xdist lê no `-n auto`). O jest não lê
#                                   variável de ambiente para isso: use --maxWorkers.
#   test-workers.sh --flags <jest|nx|pytest>   a flag do runner: --maxWorkers=N · --parallel=1 -- --maxWorkers=N · -n N
# Fontes trocáveis (bancada): as do lease (ONION_LOAD_SOURCE, ONION_LOAD_PSI_DIR, ONION_LOAD_LEASE_CONF) e
# ONION_TEST_WORKERS_NPROC (o nproc).
# Saída: 0 número dado (medido, CI ou padrão conservador) · 2 uso, régua inválida ou fonte de carga que existe e não se lê
# (falha fechada, como o lease: ali a régua devia valer e não pôde).
# Limite declarado: é RECOMENDAÇÃO, não teto duro. O teto duro (cgroup, systemd-run com CPUQuota) é ato de infraestrutura
# do maestro e da vps-ops; o medidor de CPU por sessão é o SAC-1137. Sob roubo de CPU (st alto na VPS) load e psi sobem
# juntos sem trabalho a mais e o st não é lido (medido em 12/12: st 67-70%, load 20-40, psi 75-90): o número sai 1 até a
# régua mudar pelo ambiente, como o piso temporário do maestro (SAC-1156). Ler o st fica com o SAC-1156 ou o SAC-1137.
# ===========================================================================

TW_DEFAULT=2   # uma vaga de passo pesado no default do lease (ONION_LOAD_SLOT_CPUS=2); usado só SEM lease

tw_usage() { sed -n '/^# Uso:/,/^# Saída:/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2; }

tw_find_lease() {
  local top here
  if [ -n "${ONION_LOAD_LEASE_SCRIPT:-}" ]; then
    [ -r "${ONION_LOAD_LEASE_SCRIPT}" ] && { printf '%s' "${ONION_LOAD_LEASE_SCRIPT}"; return 0; }
    return 1
  fi
  top="$(git rev-parse --show-toplevel 2>/dev/null)" || top=""
  if [ -n "${top}" ] && [ -r "${top}/ops/load-lease.sh" ]; then printf '%s' "${top}/ops/load-lease.sh"; return 0; fi
  here="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && git rev-parse --show-toplevel 2>/dev/null)" || here=""
  if [ -n "${here}" ] && [ -r "${here}/ops/load-lease.sh" ]; then printf '%s' "${here}/ops/load-lease.sh"; return 0; fi
  return 1
}

tw_nproc() {
  local n="${ONION_TEST_WORKERS_NPROC:-}"
  [ -n "${n}" ] || n="$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)"
  case "${n}" in ''|*[!0-9]*|0) n=1 ;; esac
  printf '%s' "${n}"
}

# → TW_N (workers) e TW_WHY (de onde veio, uma linha) · rc 2 não mediu
tw_compute() {
  local lease np l cap
  np="$(tw_nproc)"
  if [ "${GITHUB_ACTIONS:-}" = "true" ] && [ "${RUNNER_ENVIRONMENT:-}" = "github-hosted" ]; then
    TW_N="${np}"; TW_WHY="runner HOSPEDADO do CI (RUNNER_ENVIRONMENT=github-hosted): a máquina é só deste job; N = nproc ${np}"; return 0
  fi
  if [ "${ONION_LOAD_LEASE:-on}" = "off" ]; then
    TW_N="${TW_DEFAULT}"; TW_WHY="SEM LEASE (ONION_LOAD_LEASE=off): padrão conservador declarado, ${TW_DEFAULT} workers (uma vaga de passo pesado do lease)"; return 0
  fi
  if ! lease="$(tw_find_lease)"; then
    TW_N="${TW_DEFAULT}"; TW_WHY="SEM LEASE (ops/load-lease.sh não achado${ONION_LOAD_LEASE_SCRIPT:+ em ${ONION_LOAD_LEASE_SCRIPT}}): padrão conservador declarado, ${TW_DEFAULT} workers (uma vaga de passo pesado do lease)"; return 0
  fi
  # shellcheck source=/dev/null
  . "${lease}" || { echo "test-workers: não consegui carregar o lease ${lease}" >&2; return 2; }
  _ll_load_settings || return 2
  if [ ! -e "${ONION_LOAD_SOURCE:-/proc/loadavg}" ]; then
    TW_N="${TW_DEFAULT}"; TW_WHY="SEM LEASE (sem fonte de carga ${ONION_LOAD_SOURCE:-/proc/loadavg} nesta plataforma): padrão conservador declarado, ${TW_DEFAULT} workers"; return 0
  fi
  l="$(_ll_load1)" || return 2
  local hint="; o certo é esperar o lease antes (bash ${lease} wait)"
  # no runner auto-hospedado o próprio lease passa direto com GITHUB_ACTIONS=true: mandar esperar não serviria
  [ "${GITHUB_ACTIONS:-}" = "true" ] && hint="; no runner auto-hospedado o lease passa direto, então só o número limita"
  cap="$(LC_ALL=C awk -v m="${LL_SLOTS_MAX}" -v c="${LL_SLOT_CPUS}" 'BEGIN { k = int(m * c); if (k < 1) k = 1; print k }')"
  [ "${cap}" -le "${np}" ] || cap="${np}"
  if _ll_ge "${l}" "${LL_HIGH}"; then
    TW_N=1; TW_WHY="máquina OCUPADA: load ${l} ≥ HIGH ${LL_HIGH} (psi cpu $(_ll_psi)%); 1 worker${hint}"; return 0
  fi
  if _ll_psi_busy; then
    TW_N=1; TW_WHY="máquina OCUPADA: psi cpu $(_ll_psi)% ≥ ${LL_PSI_HIGH} (load ${l}); 1 worker${hint}"; return 0
  fi
  if _ll_ge "${l}" "${LL_RESUME}"; then
    TW_N=1; TW_WHY="na borda: RESUME ${LL_RESUME} ≤ load ${l} < HIGH ${LL_HIGH}; 1 worker"; return 0
  fi
  TW_N="$(LC_ALL=C awk -v r="${LL_RESUME}" -v l="${l}" -v c="${cap}" 'BEGIN { k = int(r - l); if (k < 1) k = 1; if (k > c) k = c; print k }')"
  TW_WHY="livre: load ${l} < RESUME ${LL_RESUME} (psi cpu $(_ll_psi)%); N = piso(${LL_RESUME} − ${l}) entre 1 e ${cap} (min de SLOTS_MAX ${LL_SLOTS_MAX} × SLOT_CPUS ${LL_SLOT_CPUS} e nproc ${np})"
  return 0
}

tw_main() {
  local mode="human" runner=""
  case "${1:-}" in
    '') ;;
    --n) mode="n" ;;
    --env) mode="env" ;;
    --flags) mode="flags"; runner="${2:-}"
      case "${runner}" in jest|nx|pytest) ;; *) echo "test-workers: --flags pede jest, nx ou pytest (leu '${runner}')" >&2; return 2 ;; esac ;;
    -h|--help) tw_usage; return 0 ;;
    *) echo "test-workers: opção desconhecida '${1}'" >&2; tw_usage; return 2 ;;
  esac
  TW_N=""; TW_WHY=""
  tw_compute || { echo "test-workers: NÃO MEDI (régua ou fonte de carga ilegível); não dou número" >&2; return 2; }
  # o número dado é sempre inteiro ≥ 1: regressão que o esvazie sai rc 2, nunca vazio com rc 0 (N6 da 2ª passada)
  case "${TW_N}" in ''|*[!0-9]*|0) echo "test-workers: NÃO MEDI (conta deu '${TW_N}', não um inteiro ≥ 1)" >&2; return 2 ;; esac
  TW_WHY="${TW_WHY//[$'\n\r']/ }"   # uma linha só, venha o caminho do ambiente como vier
  case "${mode}" in
    n) printf '%s\n' "${TW_N}" ;;
    env)
      # a explicação vai ao stderr: no stdout só o que o eval executa, sem texto de ambiente (achado N2 do refutador)
      printf 'test-workers: %s\n' "${TW_WHY}" >&2
      printf 'export ONION_TEST_WORKERS=%s NX_PARALLEL=1 PYTEST_XDIST_WORKERS=%s PYTEST_XDIST_AUTO_NUM_WORKERS=%s\n' \
        "${TW_N}" "${TW_N}" "${TW_N}" ;;
    flags)
      case "${runner}" in
        jest) printf -- '--maxWorkers=%s\n' "${TW_N}" ;;
        nx) printf -- '--parallel=1 -- --maxWorkers=%s\n' "${TW_N}" ;;
        pytest) printf -- '-n %s\n' "${TW_N}" ;;
      esac ;;
    human)
      printf 'test-workers: %s worker(s)\n  de onde: %s\n' "${TW_N}" "${TW_WHY}"
      printf '  jest   : npx jest --maxWorkers=%s\n  nx     : npx nx affected -t test --parallel=1 -- --maxWorkers=%s   (uma tarefa por vez; --parallel sozinho multiplica)\n  pytest : pytest -n %s\n' \
        "${TW_N}" "${TW_N}" "${TW_N}"
      printf '  ambiente: eval "$(bash %s --env)"\n' "${BASH_SOURCE[0]}" ;;
  esac
  return 0
}

if [ "${BASH_SOURCE[0]}" = "${0}" ]; then
  set -u   # só na execução direta: sourçado, não muda as opções de quem chama (achado N3 do refutador)
  tw_main "$@"; exit $?
fi
