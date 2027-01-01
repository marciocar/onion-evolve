#!/usr/bin/env bash
# =============================================================================
# preflight-run.sh — o PRÉ-VOO da bancada: roda as famílias que o diff alterou num ambiente que imita o runner
#
# POR QUÊ (SAC-141, decisão do maestro de 2026-10-15, nó D_PRE_VOO_SEMPRE_E_SOMBRA em
#   docs/evolution/research/preflight-gap-2026-10/preflight-gap-2026-10.kg.yaml): o pré-voo nasceu em 2026-10-07
#   dentro do `pr-finalize.sh`, SÓ sob ONION_FINALIZE_CHECKPOINT=1. Medido de 10-07 a 10-14: só 89 de 431 chamadas
#   do `pr-finalize --push` passaram a variável (21%), e 9 de 29 reprovações do CI eram casos que o pré-voo
#   pegaria se tivesse rodado. A condição era prosa (uma variável que a sessão precisa lembrar). Agora o pré-voo
#   roda sempre, e mora aqui para que o `pr-finalize` e o `pre-push` chamem o MESMO corpo.
#
# O QUE FAZ: pergunta ao `preflight-families.sh` as famílias que o diff (contra o merge-base com origin/main)
#   alterou por dentro, mais a catraca `shell_pipefail_robustness`, e as roda com git sem identidade adivinhada
#   (user.useConfigOnly), HOME limpo, LC_ALL=C e sem variáveis ONION_* — o ambiente do runner. Atravessam só três,
#   cada uma com o porquê na chamada: ONION_IN_PREFLIGHT, ONION_LOAD_LEASE_HELD e ONION_SCENE_BROWSER.
#
# CACHE: a chave é a ÁRVORE do índice (`git write-tree`) mais a lista de famílias. Árvore igual com as mesmas
#   famílias já verdes = pula, e diz que pulou. O marcador fica no git-common-dir (fora do índice; as worktrees
#   o compartilham, e a árvore é única por conteúdo).
#   Chave exata que falha → o PULO PELO CARIMBO (SAC-1183): árvore verde que difere desta só por carimbo, com as
#   mesmas famílias ou a completa, pula sem gravar; a completa pedida nunca pula por ali.
#
# USO  : preflight-run.sh [--families-only|--quick|--artifacts <dir ABS>|--stamped [rev|--index]|-h|--help]
#        sem argumento roda as famílias do diff; argumento que não está aqui sai 2 sem rodar nada (SAC-1328)
#        ONION_SELFTEST_FULL=1 → bancada completa (opt-in; o `env -i` a apagaria, por isso é traduzida aqui)
#        diff que toca vendor/kg-ssot/ → as alteradas MAIS as famílias da kg-ssot, em faixas; a completa é do CI
#        (SAC-1130, 2026-12-13, supera o SAC-647); diff do vendor com rc≠0 ou conjunto que não deriva → a completa
#        aqui. Sem merge-base o pré-voo já recusa antes (rc 2, «não descobri as famílias»), nunca roda menos.
#        --artifacts <dir ABS> (KG-36, 2026-12-16) → grava ali o log, o TSV do --report e o meta.tsv da rodada, para o
#        preflight-receipt.sh emitir o recibo. Sempre RODA (nem o cache nem o carimbo pulam: pulo não deixa log). O
#        diretório fica fora do repo e tem de estar vazio. Sem a opção, nada muda.
#        --quick → A CHECAGEM RÁPIDA (KG-vps-481): contrato KG-SSOT, lint e as famílias baratas; para no primeiro vermelho.
#        Só antecipa a queda: o verde dela tem marcador próprio e nunca vale como verde do pré-voo (nem no --stamped).
#        --record-green <árvore> <0|1> <famílias> [cortadas pelo teto] → acrescenta a linha ao cache. Uso do preflight-receipt.sh import:
#        um escritor só, sob trava, para os dois caminhos.
#        Toda rodada, e o --families-only, confere antes as libs do python3 do PATH contra os pinos da árvore (SAC-1326).
# EXIT : 0 verde (ou pulado pelo cache ou pelo carimbo) · 1 reprovou · 2 não medi: libs fora do pino, famílias que não descobri (não chuta) ou argumento desconhecido
# Bancada: run_preflight_families_selftests e run_machine_slots_selftests (g).
# =============================================================================
set -uo pipefail
# OS ARGUMENTOS SÃO CONFERIDOS ANTES DE TUDO (SAC-1328): cada modo abaixo só compara o $1 com o próprio nome, e o que
# ninguém reconhecia caía na rodada. Medido em 2026-12-16: um «--help» lançou 116 famílias por 20 min na VPS.
_bad_arg() { echo "preflight-run: argumento desconhecido: '$1' — nada rodou (o uso está em --help)" >&2; exit 2; }
case "${1:-}" in
  -h|--help) [ "$#" = 1 ] || _bad_arg "$2"; sed -n '/^# USO  :/,/^# EXIT :/s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 0 ;;
  # rev vazio (a variável que não expandiu) virava HEAD, e o verde falava de outro commit
  --stamped) [ "$#" -le 2 ] || _bad_arg "$3"; [ "$#" = 1 ] || [ -n "$2" ] || _bad_arg "" ;;
  --record-green) ;;   # confere a própria forma, abaixo
  --artifacts) case "${3:-}" in --quick|--families-only) [ "$#" = 3 ] || _bad_arg "$4" ;; *) [ "$#" -le 2 ] || _bad_arg "$3" ;; esac ;;
  --quick|--families-only) [ "$#" = 1 ] || _bad_arg "$2" ;;
  *) [ "$#" = 0 ] || _bad_arg "$1" ;;
esac
# _pins_check — AS LIBS DO python3 SÃO AS DO CI? (SAC-1326, 2026-12-25). O CI instala PINS_REQ com --require-hashes antes da
#   bancada; aqui valia o que estivesse no PATH. Medido em 2026-12-16: ~19 min com o PyYAML 6.0.1 do sistema, para reprovar
#   num mutante que passa no CI. A régua é IGUALDADE: versão acima do pino também não é a do CI. O python roda como a bancada
#   o verá (`env -i`, só o PATH; -I tira o site do usuário). Diferente, ausente, ou pino que não sei ler → rc 2 na hora.
#   Árvore sem o arquivo (adotante, porta) → avisa e segue. Não compara a versão do interpretador: só as libs.
#   O leitor aceita `nome[extras]==versão ; marcador --hash=...` com continuação por barra, e o marcador só como comparações
#   simples ligadas por `and`; o resto (outro operador, curinga, -r, `or`, parênteses) é «não sei ler», nunca «igual».
PINS_REQ=vendor/kg-ssot/tools/requirements.txt
_pins_check() {  # $1 = o modo (o --families-only cala o aviso do arquivo ausente: a rodada que vem depois o diz)
  local res prc py venv
  if [ ! -f "${PINS_REQ}" ]; then
    [ "${1:-}" = --families-only ] || echo "pré-voo: AVISO: sem ${PINS_REQ} nesta árvore — não conferi as libs do python3" >&2
    return 0
  fi
  py="$(command -v python3)" || { echo "pré-voo: sem python3 no PATH — NÃO MEDI" >&2; exit 2; }
  res="$(env -i PATH="${PATH}" HOME=/nonexistent LC_ALL=C python3 -I - "${PINS_REQ}" 2>&1 <<'PYV'
import os, platform, re, sys
from importlib import metadata
NAME, VER = r"[A-Za-z0-9](?:[A-Za-z0-9._-]*[A-Za-z0-9])?", r"[A-Za-z0-9][A-Za-z0-9.!+_-]*"
PIN = re.compile(rf"({NAME})\s*(?:\[[A-Za-z0-9._,\s-]*\])?\s*==\s*({VER})\s*(?:;\s*(.+?))?((?:\s+--hash=\S+)*)")
ENV = {"python_version": "%d.%d" % sys.version_info[:2], "python_full_version": platform.python_version(),
       "sys_platform": sys.platform, "os_name": os.name, "platform_system": platform.system(),
       "platform_machine": platform.machine(), "platform_python_implementation": platform.python_implementation()}
OPS = {"==": lambda a, b: a == b, "!=": lambda a, b: a != b, "<": lambda a, b: a < b,
       "<=": lambda a, b: a <= b, ">": lambda a, b: a > b, ">=": lambda a, b: a >= b}
def key(v):  # 6.0 = 6.0.0 e 2025.09.1 = 2025.9.1; o que não é só número compara como texto
    if not re.fullmatch(r"[0-9]+(\.[0-9]+)*", v): return v.lower()
    n = [int(x) for x in v.split(".")]
    while len(n) > 1 and n[-1] == 0: n.pop()
    return tuple(n)
def applies(marker):
    ok = True
    for part in re.split(r"\s+and\s+", marker.strip()):
        m = re.fullmatch(r"""([a-z_]+)\s*(==|!=|<=|>=|<|>)\s*(?:"([^"']*)"|'([^"']*)')""", part)
        if not m or m[1] not in ENV: raise ValueError
        have, want = ENV[m[1]], m[3] if m[3] is not None else m[4]
        if m[1].startswith("python_"):
            have, want = key(have), key(want)
            if not (isinstance(have, tuple) and isinstance(want, tuple)): raise ValueError
        elif m[2] not in ("==", "!="): raise ValueError
        ok = OPS[m[2]](have, want) and ok
    return ok
try: text = open(sys.argv[1], encoding="utf-8").read()
except (OSError, ValueError) as e: print("não li o arquivo:", ascii(e)); sys.exit(4)
lines, buf = [], ""
for raw in text.splitlines():  # como o pip: a barra no fim emenda a linha seguinte, e a linha de comentário encerra a emenda
    note = re.match(r"\s*#", raw)
    if raw.endswith("\\") and not note: buf += raw[:-1] + " "; continue
    lines.append(buf + ("" if note else raw)); buf = ""
lines.append(buf)
pins, bad, diff = 0, [], []
for line in lines:
    line = re.sub(r"(^|\s)#.*$", "", line).strip()
    if not line: continue
    m = PIN.fullmatch(line)
    try:
        if not m: raise ValueError
        use = applies(m[3]) if m[3] else True
    except ValueError: bad.append(ascii(line[:80])); continue
    pins += 1
    if not use: continue
    try: have = metadata.version(m[1])
    except metadata.PackageNotFoundError: have = None
    if have is None or key(have) != key(m[2]): diff.append("%s %s (pino %s)" % (m[1], have or "ausente", m[2]))
if bad or not pins: print("; ".join(bad) or "nenhum pino no arquivo"); sys.exit(4)
if diff: print("; ".join(diff)); sys.exit(3)
PYV
)"; prc=$?
  [ "${prc}" != 0 ] || return 0
  case "${prc}" in
    3) venv="~/.venvs/onion-pins-$(git hash-object "${PINS_REQ}" 2>/dev/null | cut -c1-8)"
       echo "pré-voo: as libs do python3 não são as do CI — NÃO MEDI, nada rodou. python3 usado: ${py}"
       echo "pré-voo: achado × esperado: ${res}"
       echo "pré-voo: a cura: um venv À PARTE com o requirements desta branch (não mexa no venv em uso; de preferência com o Python do CI): python3 -m venv ${venv} && ${venv}/bin/python3 -m pip install --require-hashes -r ${PINS_REQ}"
       echo "pré-voo: e rode com ele na frente do PATH: export PATH=${venv}/bin:\$PATH" ;;
    4) echo "pré-voo: não sei ler pino em ${PINS_REQ}: ${res} — NÃO MEDI, nada rodou" ;;
    *) echo "pré-voo: a conferência das libs caiu em ${py} (rc=${prc}): $(tail -n 2 <<< "${res}") — NÃO MEDI, nada rodou" ;;
  esac >&2
  exit 2
}
# --stamped [rev] — O CARIMBO VERDE DO HEAD (SAC-1073, 2026-12-10). Lê o cache abaixo (o `onion-preflight-ok`, a árvore de
#   cada pré-voo verde) e responde se `rev` (HEAD por omissão) tem pré-voo verde: rc 0 quando uma árvore verde é a de
#   `rev` ou difere dela SÓ por carimbo (onion_is_stamp: projeção gerada, o resíduo desta branch, o carimbo do ciclo);
#   rc 1 quando há código depois do último verde (nomeia os arquivos e a cura) ou não há verde nenhum; rc 2 quando não
#   mediu (`--index` mede a árvore do índice). Não roda bancada nenhuma. Quem pergunta: o pr-finalize antes de aceitar o atalho ONION_FINALIZE_SKIP_PREFLIGHT=1
#   e a passada isolada do pre-pr e do pr antes de soltar o refutador. Vem ANTES da guarda do aninhado: lá dentro um
#   «sai 0» seria aceite falso.
# _stamp_scan <rótulo> <árvore> [famílias] — o laço do carimbo, um só para os dois usos (SAC-1183, 2026-12-15). Percorre o
#   cache do mais novo ao mais velho e sai 0 quando uma árvore verde é <árvore> ou difere dela SÓ por carimbo (a régua
#   onion_is_stamp da lib; nenhuma lista nova aqui). Com [famílias] (o uso do cache, abaixo) a linha verde só vale se
#   rodou a completa (campo 2 = 1) ou um superconjunto dessas famílias: o carimbo que puxa família nova (a lint-rules.md
#   puxa fixtures) não herda o verde de quem não a rodou. Sem [famílias] (o --stamped), o contrato do SAC-1073, que não
#   as compara. Diz o veredito na stdout (0) ou na stderr (1 e 2). rc: 0 carimbo verde · 1 não · 2 não mediu.
_stamp_scan() {
  local label="$1" want="$2" need="${3:-}" slib smark sres cure sbad="" sfrom="" stree sfull sfams sfiles scode f nf
  slib="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/.claude/validation/onion-regen-lib.sh"
  # shellcheck source=/dev/null
  [ -r "${slib}" ] && . "${slib}" || { echo "${label}: lib ausente (${slib}) — NÃO MEDI" >&2; return 2; }
  smark="$(git rev-parse --git-common-dir 2>/dev/null)/onion-preflight-ok"
  sres="docs/evolution/review/$(git branch --show-current 2>/dev/null | tr / -).md"
  cure="a cura: rode o pré-voo (bash ops/testing/preflight-run.sh, ou o pr-finalize SEM ONION_FINALIZE_SKIP_PREFLIGHT=1) neste head"
  [ -s "${smark}" ] || { echo "${label} SEM carimbo verde — nenhum pré-voo verde no cache (${smark}); ${cure}" >&2; return 1; }
  while read -r stree sfull sfams sover; do   # do mais novo para o mais velho · sover: as que o teto deixou de fora (SAC-1642)
    sover="${sover:+; PARCIAL, fora do teto: ${sover}}"
    [ -n "${stree}" ] || continue
    if [ -n "${need}" ] && [ "${sfull}" != 1 ]; then
      nf=""
      for f in ${need//,/ }; do case ",${sfams}," in *",${f},"*) ;; *) nf="${f}"; break ;; esac; done
      [ -z "${nf}" ] || continue
    fi
    if [ "${stree}" = "${want}" ]; then echo "${label} tem carimbo verde (a árvore ${want:0:12} passou no pré-voo)${sover}"; return 0; fi
    # árvore que o gc levou (ou linha torta): o diff falha e a linha não vale. Árvores DIFERENTES com diff vazio são
    # impossíveis, então diff vazio aqui também é leitura que falhou — nunca «só carimbo» (achado do code-reviewer: sem
    # o `|| continue`, a árvore ilegível dava rc 0 com «0 arquivo(s)»)
    sfiles="$(git -c core.quotePath=false diff --name-only --no-renames "${stree}" "${want}" 2>/dev/null)" || continue
    [ -n "${sfiles}" ] || continue
    scode=""
    while IFS= read -r f; do
      [ -n "${f}" ] || continue
      onion_is_stamp "${f}" "${sres}" || scode="${scode}${scode:+, }${f}"
    done <<< "${sfiles}"
    if [ -z "${scode}" ]; then
      echo "${label} tem carimbo verde (a árvore ${stree:0:12} passou e desde ela só mudou carimbo: $(grep -c . <<< "${sfiles}") arquivo(s))${sover}"
      return 0
    fi
    [ -n "${sfrom}" ] || { sfrom="${stree}"; sbad="${scode}"; }
  done < <(tac "${smark}")
  [ -n "${sfrom}" ] || { echo "${label} SEM carimbo verde — nenhuma árvore verde do cache é legível aqui${need:+ com estas famílias}; ${cure}" >&2; return 1; }
  echo "${label} SEM carimbo verde — há código depois do último pré-voo verde (árvore ${sfrom:0:12}): $(cut -c1-300 <<< "${sbad}"); ${cure}" >&2
  return 1
}
if [ "${1:-}" = --stamped ]; then
  rev="${2:-HEAD}"
  # «--index» = a árvore do índice, a mesma chave que o pré-voo grava (o --check do pr-finalize julga o índice, não o HEAD)
  if [ "${rev}" = --index ]; then want="$(git write-tree 2>/dev/null)" || { echo "pré-voo --stamped: não li a árvore do índice — NÃO MEDI" >&2; exit 2; }
  else want="$(git rev-parse --verify -q "${rev}^{tree}" 2>/dev/null)" || { echo "pré-voo --stamped: '${rev}' não é commit — NÃO MEDI" >&2; exit 2; }; fi
  _stamp_scan "pré-voo --stamped: ${rev}" "${want}"; exit $?
fi
# _mark_append <marcador> <chave> — a ÚNICA escrita no cache (KG-36). Sob trava: dois pré-voos que terminam juntos liam o
#   mesmo arquivo e o segundo `mv` apagava a linha do primeiro. O temporário leva o PID; o `mv` é atômico. Guarda as 50
#   últimas (é cache, não histórico). rc 1 = não gravou, e quem chama DIZ.
_mark_append() {
  command -v flock >/dev/null 2>&1 || return 1
  (
    flock -w 30 9 || exit 1
    { if [ -f "$1" ]; then tail -n 49 "$1" || exit 1; fi; printf '%s\n' "$2"; } > "$1.tmp.$$" 2>/dev/null && mv -f "$1.tmp.$$" "$1" && exit 0
    rm -f "$1.tmp.$$"; exit 1
  ) 9>> "$1.lock"
}
if [ "${1:-}" = --record-green ]; then
  if { [ "$#" != 4 ] && [ "$#" != 5 ]; } || ! [[ "$2" =~ ^[0-9a-f]{40}$ && "$3" =~ ^[01]$ && "$4" =~ ^[a-z0-9_,]+$ && "${5-x}" =~ ^[a-z0-9_,]+$ ]]; then
    echo "preflight-run: --record-green quer <árvore de 40 hex> <0|1> <famílias> [cortadas pelo teto]" >&2; exit 2
  fi
  mark="$(git rev-parse --git-common-dir 2>/dev/null)/onion-preflight-ok"
  _mark_append "${mark}" "$2 $3 $4${5:+ $5}" || { echo "preflight-run: não gravei ${mark}" >&2; exit 2; }
  exit 0
fi
ART=""
if [ "${1:-}" = --artifacts ]; then
  ART="${2:-}"
  case "${ART}" in /*) ;; *) echo "preflight-run: --artifacts quer um diretório ABSOLUTO" >&2; exit 2 ;; esac
  [ -z "${ONION_IN_PREFLIGHT:-}" ] || { echo "preflight-run: --artifacts dentro de outro pré-voo: ele seria pulado e não haveria log" >&2; exit 2; }
  mkdir -p "${ART}" && ART="$(cd "${ART}" && pwd -P)" || { echo "preflight-run: não criei ${ART}" >&2; exit 2; }
  case "${ART}/" in "$(git rev-parse --show-toplevel 2>/dev/null)"/*) echo "preflight-run: --artifacts tem de ficar fora do repo (sujaria a árvore julgada)" >&2; exit 2 ;; esac
  [ -z "$(ls -A "${ART}")" ] || { echo "preflight-run: ${ART} não está vazio — não misturo rodadas" >&2; exit 2; }
  shift 2
fi
# PRÉ-VOO ANINHADO NÃO RODA (2026-10-18): a bancada exercita o pre-push e o pr-finalize, e os dois chamam este
# pré-voo; quando o diff do PR muda uma dessas famílias, o pré-voo a rodava, ela chamava o pré-voo de novo, e
# assim SEM FIM (medido: a faixa 2 do CI calada 14 min até o timeout, 24 processos aninhados na VPS). O pré-voo
# de fora já julga o diff; o de dentro só repetiria o mesmo julgamento. Sai 0 dizendo isso.
if [ -n "${ONION_IN_PREFLIGHT:-}" ]; then
  [ "${1:-}" != --quick ] || { echo "checagem rápida: aninhada dentro de outro pré-voo — NÃO MEDI" >&2; exit 2; }
  echo "pré-voo aninhado (dentro de outro pré-voo): pulado — o de fora julga este diff" >&2
  exit 0
fi
export ONION_IN_PREFLIGHT=1   # e o `env -i` abaixo a repassa: sem isso a bancada de dentro não a veria
_pins_check "${1:-}"   # depois dos modos que só leem ou gravam carimbo, antes de escolher família e de pedir vaga

# _pick_families — pergunta ao seletor: a lista vai em fams, e as que o teto dele cortou, em fover (SAC-1642). O stderr
#   dele segue para a tela; a linha «fora do teto:» vai também para o veredito, o carimbo e o recibo. rc = o do seletor.
_pick_families() {
  local _e _rc; _e="$(mktemp)" || return 2
  fams="$(bash ops/testing/preflight-families.sh 2>"${_e}")"; _rc=$?
  cat "${_e}" >&2; fover="$(sed -n 's/^preflight-families: fora do teto: \([a-z0-9_,]*\) .*/\1/p' "${_e}")"
  forphan="$(sed -n 's/^preflight-families: sem família ligada: //p' "${_e}")"; rm -f "${_e}"
  return "${_rc}"
}

# ── --quick: A CHECAGEM RÁPIDA ANTES DO TRABALHO PESADO (KG-vps-481, 2026-12-23) ─────────────────────────────────
# POR QUÊ: num só dia, quatro guardas completas caíram por causa barata: o lint (96 s), a mutant_positive_control (3 s) e a
# shell_pipefail_robustness (1 s, duas vezes). Cada uma gastou de 1 a 25 min para dizer o que estes segundos diriam.
# ORDEM, e a primeira que reprova encerra: (1) o contrato KG-SSOT, só com grafo, .kg-ssot/ ou vendor/kg-ssot/ no diff; (2) o lint; (3) numa rodada só,
# as famílias que tomam a BANCADA como dado e custam até QUICK_BENCH_MAX_S, mais as que o diff alterou e custam até
# QUICK_TOUCHED_MAX_S. A lista de (3) é DERIVADA do mapa da bancada (--map) e da selftest-family-times.tsv, nunca de nomes:
# família nova dessa classe entra sozinha. Cara sai nomeada, nunca calada. SEM TEMPO na tabela (KG-vps-487): roda sozinha, ao
# lado das outras, com teto de QUICK_UNKNOWN_MAX_S; a que estoura o teto é parada e sai como «não medida», nunca como verde.
# NÃO ESPERA a vaga pesada (ONION_LOAD_LEASE_HELD=1 abaixo): é o ato leve que destrava. O teto é QUICK_JOBS workers, mais um
# por família sem tempo, e as vagas da máquina seguem valendo.
# rc: 0 verde (ou pulada pelo cache) · 1 reprovou · 2 não mediu (nunca verde).
# LIMITES declarados: arquivo não rastreado não entra na conta (o lint pode lê-lo, a árvore não o tem), como no pré-voo; e
# a edição feita e desfeita no meio da rodada não é vista. Índice que mudou no meio é: sai rc 2 e nada é gravado.
# Um SIGTERM só neste processo deixa o passo corrente terminar sozinho, sem marca; o Ctrl-C para o grupo, fora um resto do mapa (só lê, segundos); a família
# sem tempo em curso é parada junto, com até 5 s de tolerância.
# Família sem tempo que aborta num «timeout -v» de dentro dela (rc 124 e o mesmo aviso) sai como teto, não como vermelho: nenhuma o usa.
if [ "${1:-}" = --quick ]; then
  QUICK_BENCH_MAX_S=20; QUICK_TOUCHED_MAX_S=60; QUICK_UNKNOWN_MAX_S=60; QUICK_JOBS=4
  _q() { echo "checagem rápida: $*"; }
  [ -z "${ART}" ] || { _q "--artifacts é do pré-voo, não deste modo — NÃO MEDI" >&2; exit 2; }
  _qbase="$(git merge-base origin/main HEAD 2>/dev/null || git merge-base main HEAD 2>/dev/null)" || { _q "sem merge-base com a main — NÃO MEDI" >&2; exit 2; }
  _qtree="$(git write-tree 2>/dev/null)" || { _q "não li a árvore do índice — NÃO MEDI" >&2; exit 2; }
  _qmark="$(git rev-parse --git-common-dir)/onion-preflight-quick-ok"
  if [ -f "${_qmark}" ] && grep -q "^${_qtree} " "${_qmark}"; then _q "PULADA pelo cache — a árvore ${_qtree:0:12} já rodou e disse: $(sed -n "s/^${_qtree} //p" "${_qmark}" | tail -n 1)"; exit 0; fi
  # o contrato julga o grafo contra a base gravada em .kg-ssot/ com as ferramentas de vendor/kg-ssot/: os três o acionam
  git diff --cached --quiet "${_qbase}" -- '*.kg.yaml' .kg-ssot vendor/kg-ssot; _qkg=$?
  [ "${_qkg}" -le 1 ] || { _q "não li o diff — NÃO MEDI" >&2; exit 2; }
  _pick_families || { _q "não descobri as famílias alteradas — NÃO MEDI" >&2; exit 2; }
  _qtouched="${fams}"
  _qd="$(mktemp -d)" || exit 2
  _qmap=""; _qnew=""; trap 'for _qp in ${_qmap} ${_qnew}; do kill "${_qp}" 2>/dev/null; done; [ -z "${_qnew}" ] || wait ${_qnew} 2>/dev/null; for _qp in ${_qnew}; do kill -KILL -- "-${_qp}" 2>/dev/null; done; rm -rf "${_qd}"' EXIT
  _qt0=${SECONDS}
  if [ "${_qkg}" = 1 ]; then
    bash ops/kg-gate-ci.sh > "${_qd}/kg" 2>&1; _qrc=$?
    [ "${_qrc}" -le 1 ] || { tail -n 12 "${_qd}/kg" >&2; _q "o contrato KG-SSOT não julgou (rc=${_qrc}) — NÃO MEDI" >&2; exit 2; }
    [ "${_qrc}" = 0 ] || { tail -n 12 "${_qd}/kg" >&2; _q "REPROVOU no contrato KG-SSOT (rc=${_qrc}); lint e famílias não rodaram" >&2; exit 1; }
    _q "contrato KG-SSOT verde ($((SECONDS - _qt0)) s)"
  else _q "contrato KG-SSOT: nenhum grafo no diff, não se aplica"; fi
  # o mapa leva ~20 s e só lê: deriva enquanto o lint roda
  bash .claude/validation/lint-selftest.sh --map > "${_qd}/map" 2>"${_qd}/map.err" & _qmap=$!
  bash .claude/validation/lint-artifacts.sh > "${_qd}/lint" 2>&1; _qrc=$?
  [ "${_qrc}" -le 1 ] || { tail -n 4 "${_qd}/lint" >&2; _q "o lint não rodou até o fim (rc=${_qrc}) — NÃO MEDI" >&2; exit 2; }
  if [ "${_qrc}" != 0 ]; then
    grep -E '^VIOLATION' "${_qd}/lint" | tail -n 40 | cut -c1-400 >&2; tail -n 4 "${_qd}/lint" >&2
    _q "REPROVOU no lint (rc=${_qrc}); as famílias não rodaram. Lista inteira: bash .claude/validation/lint-artifacts.sh" >&2; exit 1
  fi
  _q "lint verde ($((SECONDS - _qt0)) s)"
  wait "${_qmap}"; _qrc=$?; _qmap=""
  [ "${_qrc}" = 0 ] || { _q "o mapa da bancada caiu (rc=${_qrc}) — NÃO MEDI" >&2; exit 2; }
  python3 -I - "${_qd}/map" ops/testing/selftest-family-times.tsv "${_qtouched}" "${QUICK_BENCH_MAX_S}" "${QUICK_TOUCHED_MAX_S}" > "${_qd}/sel" <<'PYQ' || { _q "não derivei as famílias — NÃO MEDI" >&2; exit 2; }
import math, sys
bench = ".claude/validation/lint-selftest.sh"
watch, times = set(), {}
for l in open(sys.argv[1], encoding="utf-8"):
    c = l.rstrip("\n").split("\t")
    # a mesma regra do «leem a bancada como dado» do --affected: cita o arquivo, ou uma pasta que o contém (fora a fraca)
    if len(c) > 1 and (c[1] == bench or (c[1].endswith("/") and bench.startswith(c[1]) and c[2:3] != ["weak"])):
        watch.add(c[0])
for l in open(sys.argv[2], encoding="utf-8"):
    c = l.split()
    if len(c) == 2 and l[0] != "#" and math.isfinite(float(c[1])): times[c[0]] = float(c[1])
touched = {f for f in sys.argv[3].split(",") if f}
if not watch or not times: sys.exit("mapa ou tabela sem linhas")
limit = {f: float(sys.argv[4]) for f in watch}
limit.update({f: float(sys.argv[5]) for f in touched})
print(",".join(sorted(f for f in limit if f in times and times[f] <= limit[f])))
print(",".join(sorted(f for f in limit if f not in times)))
print(",".join(sorted(f for f in limit if f in times and times[f] > limit[f])))
print(",".join(sorted(f for f in touched if f in times and times[f] > limit[f])))
PYQ
  { read -r _qrun; read -r _qunk; read -r _qexp; read -r _qpart; } < "${_qd}/sel"
  [ -n "${_qrun}" ] || { _q "nenhuma família barata — NÃO MEDI" >&2; exit 2; }
  mkdir "${_qd}/home"; printf '[user]\n\tuseConfigOnly = true\n' > "${_qd}/home/.gitconfig"
  _qbench() {  # chame num subshell: troca o processo pelo da bancada · $1 = famílias · $2 = workers · o resto = prefixo do comando (o teto)
    exec env -i PATH="${PATH}" HOME="${_qd}/home" GIT_CONFIG_NOSYSTEM=1 LC_ALL=C TERM=dumb ONION_IN_PREFLIGHT=1 ONION_LOAD_LEASE_HELD=1 \
      ${ONION_SCENE_BROWSER:+ONION_SCENE_BROWSER="${ONION_SCENE_BROWSER}"} \
      "${@:3}" bash .claude/validation/lint-selftest.sh --families "$1" --jobs "$2"
  }
  # as sem tempo rodam todas juntas, em segundo plano, ao lado das conhecidas; o teto vale para cada uma. O timeout só
  # entra aqui: ele muda de grupo de processos, e na rodada principal o Ctrl-C deixaria de pará-la. TMPDIR: a família morta
  # à força não limpa a própria pasta; dentro da pasta da rodada, ela vai embora no fim
  [ -z "${_qunk}" ] || command -v timeout >/dev/null 2>&1 || { _q "sem o comando timeout não há teto para família nova — NÃO MEDI" >&2; exit 2; }
  for _qf in ${_qunk//,/ }; do
    _qbench "${_qf}" 1 env TMPDIR="${_qd}" timeout -v -k 5 "${QUICK_UNKNOWN_MAX_S}" > "${_qd}/new.${_qf}" 2>&1 & _qnew="${_qnew} $!"
  done
  ( _qbench "${_qrun}" "${QUICK_JOBS}" ) > "${_qd}/bench" 2>&1; _qrc=$?
  _qlate=""; _qran=""; read -r -a _qpids <<< "${_qnew}"; _qi=0
  for _qf in ${_qunk//,/ }; do
    wait "${_qpids[_qi]}" 2>/dev/null; _qfrc=$?
    # o grupo é do timeout: neto que ignorou o TERM não fica solto, escrevendo depois da saída
    kill -KILL -- "-${_qpids[_qi]}" 2>/dev/null; _qi=$((_qi + 1))
    # teto = o rc do timeout (124; 137 se a família é surda ao TERM) E o aviso dele (-v). O rc sozinho não basta: família que
    # aborta num timeout de dentro também sai 124, e a morta por falta de memória, 137. Na dúvida reprova, o lado seguro
    if { [ "${_qfrc}" = 124 ] || [ "${_qfrc}" = 137 ]; } && grep -q 'sending signal' "${_qd}/new.${_qf}"; then
      _qlate="${_qlate:+${_qlate},}${_qf}"
      # reprovou um caso antes de estourar: o veredito existe, e é vermelho. ABORTOU não conta, porque a parada o imprime
      if grep '  ✗ ' "${_qd}/new.${_qf}" >> "${_qd}/bench"; then _qrc=1; fi
    else
      _qran="${_qran:+${_qran},}${_qf}"; cat "${_qd}/new.${_qf}" >> "${_qd}/bench"; [ "${_qfrc}" = 0 ] || _qrc="${_qfrc}"
    fi
  done
  _qnew=""
  # a que o teto do seletor cortou também fica sem veredito, salvo se rodou por ler a bancada
  _qover=""; for _qf in ${fover//,/ }; do case ",${_qrun},${_qran}," in *",${_qf},"*) ;; *) _qover="${_qover},${_qf}" ;; esac; done
  _qpart="$(tr ',' '\n' <<< "${_qpart},${_qlate}${_qover}" | grep . | LC_ALL=C sort -u | paste -sd, - || true)"
  [ -z "${forphan}" ] || _qpart="${_qpart:+${_qpart}; }sem família ligada: ${forphan}"   # ninguém o cita: as que rodaram não falam dele (SAC-1749)
  _q "famílias: ${_qrun}"
  [ -z "${_qran}" ] || _q "sem tempo na tabela, rodaram com teto de ${QUICK_UNKNOWN_MAX_S} s: ${_qran}"
  [ -z "${_qlate}" ] || _q "NÃO MEDIDAS (sem tempo na tabela, passaram de ${QUICK_UNKNOWN_MAX_S} s): ${_qlate}"
  [ -z "${_qexp}" ] || _q "fora por custo (só a guarda completa as roda): ${_qexp}"
  if [ "${_qrc}" != 0 ] || grep -q ABORTOU "${_qd}/bench"; then
    grep -E '  ✗ |ABORTOU|NENHUMA guarda' "${_qd}/bench" | tail -n 12 >&2; _q "REPROVOU nas famílias (rc=${_qrc})" >&2; exit 1
  fi
  # quem conserta e faz `git add` enquanto o lint roda muda a árvore: o que se mediu já não é nem a antiga nem a nova
  [ "$(git write-tree 2>/dev/null)" = "${_qtree}" ] || { _q "o índice mudou durante a rodada — NÃO MEDI; rode de novo" >&2; exit 2; }
  # a última linha é a que se lê: família alterada e cara, ou sem tempo que estourou o teto, faz dela um verde parcial, com nome.
  # A mesma frase vai na marca, e o pulo pelo cache a repete: parcial na 1ª rodada segue parcial na 2ª
  _qsay="VERDE${_qpart:+ PARCIAL} em $((SECONDS - _qt0)) s, árvore ${_qtree:0:12}; não vale como pré-voo nem como guarda${_qpart:+. SEM VEREDITO: ${_qpart}}"
  if [ -n "${_qlate}" ]; then _q "família que passou do teto depende da carga da máquina — este verde NÃO entra no cache"
  elif git diff --quiet -- . ':(exclude,glob).claude/*.jsonl' ':(exclude,glob)docs/onion/metrics/*.jsonl' ':(exclude).claude/sessions' 2>/dev/null; then
    _mark_append "${_qmark}" "${_qtree} ${_qsay}" || _q "não gravei o cache (${_qmark}) — o verde vale só para esta rodada"
  else _q "o disco difere do índice em arquivo rastreado — este verde NÃO entra no cache"; fi
  _q "${_qsay}"
  exit 0
fi

[ -f ops/testing/preflight-families.sh ] || { echo "preflight-run: ops/testing/preflight-families.sh ausente" >&2; exit 2; }
_pick_families || { echo "preflight-run: não descobri as famílias alteradas" >&2; exit 2; }
full="${ONION_SELFTEST_FULL:-0}"
# SUBIDA DE VENDOR: AS FAMÍLIAS DA KG-SSOT, E A COMPLETA É DO CI (SAC-1130, 2026-12-13; supera o SAC-647).
# História: o SAC-647 (2026-12-02) fez a subida de vendor/kg-ssot/ comprar a bancada COMPLETA aqui, porque o seletor
# acima não escolhia família nenhuma pelo vendor (ele não é linha da bancada nem superfície do lint). Medido no #1815
# (kg-ssot 4.61): o pré-voo rodou 6 de 188 famílias e a quebra (família kg_projection) apareceu só no CI.
# Por que mudou: a completa local custou ~40 min, 10.258 casos e levou a carga a 15 no SAC-1176 (4.73→4.74), e rodava
# 2x por PR (VPS e CI), o que dispara o limite de CPU do plano (SAC-1156). Decisão do maestro («Sim», opção b): o
# pré-voo roda as famílias alteradas MAIS as que exercitam a kg-ssot (preflight-families.sh --kgssot, derivadas por grep
# no corpo de cada família; a kg_projection está entre elas), em faixas; a completa da subida de vendor é do CI
# (selftest-pr-selection.sh, regra 2b). Fail-closed mantido: diff que não se lê, ou conjunto que não deriva, compra a
# completa AQUI, com o motivo. ONION_SELFTEST_FULL=1 segue pedindo a completa local.
vendor_why=""; vendor_sel=""
if [ "${full}" != 1 ]; then
  vbase="$(git merge-base origin/main HEAD 2>/dev/null || git merge-base main HEAD 2>/dev/null || true)"
  vrc=0; vtouch="$(git -c core.quotePath=false diff --cached --no-renames --name-only "${vbase:-HEAD}" -- vendor/kg-ssot/ 2>/dev/null)" || vrc=$?
  if [ -z "${vbase}" ] || [ "${vrc}" != 0 ]; then
    full=1; vendor_why="não li o diff do vendor/kg-ssot/ (base='${vbase}', rc=${vrc}) — na dúvida, a completa"
  elif [ -n "${vtouch}" ]; then
    vn="$(printf '%s\n' "${vtouch}" | grep -c .)"
    if kfams="$(bash ops/testing/preflight-families.sh --kgssot)" && [ -n "${kfams}" ]; then
      fams="$(printf '%s,%s\n' "${fams}" "${kfams}" | tr ',' '\n' | awk 'NF && !seen[$0]++' | paste -sd, -)"
      vendor_sel="o diff toca vendor/kg-ssot/ (${vn} arquivo(s)): as alteradas mais as $(printf '%s' "${kfams}" | tr ',' '\n' | grep -c .) famílias que exercitam a kg-ssot"
    else
      full=1; vendor_why="o diff toca vendor/kg-ssot/ (${vn} arquivo(s)) e não derivei as famílias da kg-ssot — na dúvida, a completa"
    fi
  fi
fi
# ARQUIVO SEM FAMÍLIA (SAC-1749): nenhuma família o cita, então as escolhidas não dizem nada sobre ele: a completa decide
stamp_need="${fams}"; [ "${full}" != 1 ] || stamp_need=""
if [ "${full}" != 1 ] && [ -n "${forphan}" ]; then
  stamp_need=sem_familia_ligada   # família que não existe: no pulo pelo carimbo, só a linha da completa (campo 2 = 1) serve
  full=1; vendor_why="nenhuma família da bancada liga a ${forphan}, e o que não se liga não se escolhe"
fi
over=""   # a completa e a subida de vendor podem rodar uma família que o teto cortou: ela sai da lista
[ "${full}" = 1 ] || for _f in ${fover//,/ }; do case ",${fams}," in *",${_f},"*) ;; *) over="${over:+${over},}${_f}" ;; esac; done
[ "${1:-}" = --families-only ] && { printf '%s\n' "${fams}"; exit 0; }
tree="$(git write-tree 2>/dev/null)" || tree=""
mark="$(git rev-parse --git-common-dir 2>/dev/null)/onion-preflight-ok"
key="${tree} ${full} ${fams}${over:+ ${over}}"
mark_out="${mark}"; [ -z "${ART}" ] || mark=""   # --artifacts não lê o cache: pulo não deixa log; o verde dele ainda entra
if [ -n "${tree}" ] && [ -f "${mark}" ] && grep -qxF -- "${key}" "${mark}" 2>/dev/null; then
  echo "pré-voo: PULADO pelo cache — a árvore ${tree:0:12} já passou com estas famílias (${fams})${over:+; PARCIAL, fora do teto: ${over}}"
  exit 0
fi
# PULO PELO CARIMBO (SAC-1183, 2026-12-15): a chave acima é a árvore, e o carimbo (resíduo, projeção, carimbo do ciclo)
# muda a árvore sem mudar o código. Medido no SAC-1176: verde na árvore d01ba1f7fde3 (~40 min), depois só o resíduo e o
# carimbo do ciclo, e o pr-finalize recomeçou a rodada; cada fechamento levou de 16 a 40 min sob carga. O atalho
# ONION_FINALIZE_SKIP_PREFLIGHT=1 resolvia, mas era prosa (precisava ser lembrado). Agora a chave exata que falha pergunta
# ao _stamp_scan, com as famílias de agora: uma árvore verde que difere desta SÓ por carimbo, e que rodou estas famílias
# (ou a completa), pula. FAIL-CLOSED: a completa (ONION_SELFTEST_FULL=1, ou a da dúvida do vendor) nunca pula por aqui;
# lib ausente, árvore ilegível, diff vazio, família nova ou um só arquivo de código no delta → a bancada roda. O pulo não
# grava esta árvore no cache: ela não rodou. Vale para os dois chamadores, com um limite: o pre-push julga numa worktree
# destacada, sem nome de branch, e ali o resíduo da branch conta como código (só projeção e carimbo do ciclo valem). É o
# lado seguro, e o commit que passou pelo pr-finalize o pre-push já pula pelo marcador dele. Famílias vazias nunca pulam
# por aqui: no _stamp_scan, famílias vazias querem dizer «não compare» (o modo do --stamped). A razão da recusa é dita.
if [ -n "${tree}" ] && [ -n "${stamp_need}" ] && [ -f "${mark}" ]; then
  if smsg="$(_stamp_scan "pré-voo: a árvore ${tree:0:12}" "${tree}" "${stamp_need}" 2>&1)"; then
    echo "pré-voo: PULADO pelo carimbo — ${smsg#pré-voo: }; famílias de agora: ${fams}"
    exit 0
  fi
  echo "pré-voo: o carimbo não vale, roda a bancada — $(tail -n 1 <<< "${smsg}" | sed 's/^pré-voo: //; s/; a cura: .*//' | cut -c1-400)"
fi

sel=(--families "${fams}")
# FIXTURES EM FAIXAS (2026-11-22): um diff de REGRA traz a família fixtures (o manifesto inteiro contra o lint, a mais
# cara da bancada) e, serial, ela passou de 50 min no dogfood da cabeça do #1735. Com --jobs a bancada fatia o
# manifesto entre os workers (ONION_SELFTEST_SHARD), e cada worker disputa as VAGAS DA MÁQUINA, o mesmo semáforo do
# pre-commit, que já roda com --jobs auto. LIMITE declarado (passada adversarial): o motor usa min(jobs, famílias)
# workers, então a fatia é de 2 a 6 partes (as famílias do pré-voo), não nproc; o ganho é desse tamanho. Sem fixtures
# segue serial, como sempre foi.
# A COMPLETA TAMBÉM VAI EM FAIXAS (SAC-1126, 2026-12-11): a subida de vendor e o ONION_SELFTEST_FULL=1 zeravam o `sel`
# e a bancada inteira rodava SERIAL. Medido no #1877: 2h20 de manhã e 5h10 à tarde (abortado), contra 1h28 com
# --jobs auto. Agora a completa passa `--jobs auto` (nproc workers). Não estoura a máquina: cada worker pega uma VAGA
# DA MÁQUINA antes de rodar a família, e o diretório das vagas é resolvido pelo uid, não pelo ambiente, então é o
# mesmo sob o `env -i` abaixo e o mesmo do pre-commit e das outras worktrees (a soma segue ≤ nproc). A vaga PESADA
# do lease é outra conta: o ONION_LOAD_LEASE_HELD do pr-finalize atravessa o `env -i` e a bancada não a pede de novo.
case ",${fams}," in *,fixtures,*) sel+=(--jobs auto) ;; *) [ "${ONION_PREFLIGHT_UNCUT:-0}" != 1 ] || sel+=(--jobs auto) ;; esac
if [ -n "${vendor_why}" ]; then
  sel=(--jobs auto); echo "pré-voo COMPLETO: ${vendor_why} — todas as famílias, em faixas (--jobs auto)"
elif [ -n "${vendor_sel}" ]; then
  sel=(--families "${fams}" --jobs auto)
  echo "pré-voo da subida de vendor: ${vendor_sel}, em faixas (--jobs auto) — a completa é do CI (ONION_SELFTEST_FULL=1 a pede aqui). Famílias: ${fams}"
elif [ "${full}" = 1 ]; then
  sel=(--jobs auto); echo "pré-voo COMPLETO pedido (ONION_SELFTEST_FULL=1, opt-in) — todas as famílias, em faixas (--jobs auto)"
else
  echo "pré-voo no ambiente do runner — famílias: ${fams} (a completa é do CI; ONION_SELFTEST_FULL=1 a pede aqui)"
fi
# O disco é o índice? A telemetria que os hooks reescrevem o tempo todo fica fora da conta (ver o fim do arquivo).
_disk_is_index() {
  git diff --quiet -- . ':(exclude,glob).claude/*.jsonl' ':(exclude,glob)docs/onion/metrics/*.jsonl' ':(exclude).claude/sessions' 2>/dev/null
}
_art_state() {  # limpo | sujo | não-rastreado — o que o emit exige «limpo» nas duas pontas
  _disk_is_index || { echo sujo; return; }
  [ -z "$(git ls-files -o --exclude-standard -- . ':(exclude).claude/sessions' 2>/dev/null)" ] || { echo não-rastreado; return; }
  echo limpo
}
_art_version() { local v; v="$("$@" 2>&1 | head -1)"; printf '%s' "${v:-ausente}" | tr '\t' ' ' | cut -c1-120; }
art_sampler=""
if [ -n "${ART}" ]; then
  sel+=(--report "${ART}/report.tsv"); art_start="$(date -u +%FT%TZ)"; art_state="$(_art_state)"; art_head="$(git rev-parse HEAD 2>/dev/null)"
  art_jobs=1; case " ${sel[*]} " in *" --jobs auto "*) art_jobs="$(nproc 2>/dev/null || echo auto)" ;; esac
  # carga máxima: uma amostra JÁ (e outra no fim), depois uma a cada 5 s; o amostrador morre com este processo. Sem a
  # amostra síncrona, a bancada que termina antes da 1ª volta do amostrador deixava load_max vazio (CI do #1932).
  _art_load() { local l m; l="$(cut -d' ' -f1 /proc/loadavg 2>/dev/null)"; m="$(cat "${ART}/load" 2>/dev/null)"
    m="$(awk -v a="${m:-0}" -v b="${l:-0}" 'BEGIN{print (b>a)?b:a}')"; printf '%s\n' "${m}" > "${ART}/load.tmp" && mv -f "${ART}/load.tmp" "${ART}/load"; }
  _art_load
  ( while kill -0 "$$" 2>/dev/null; do sleep 5; _art_load; done ) >/dev/null 2>&1 &
  art_sampler=$!
fi
home="$(mktemp -d)"; printf '[user]\n\tuseConfigOnly = true\n' > "${home}/.gitconfig"
# ONION_LOAD_LEASE_HELD ATRAVESSA o `env -i` (a batuta, 2026-11-10): a bancada chamada sem ele passa pela porta de
# admissão e disputa uma vaga de passo pesado, e o pr-finalize que dispara este pré-voo JÁ segura uma. Apagada aqui, a
# bancada esperaria a vaga do próprio pai até o teto (30 min) e o pré-voo sairia rc 4. Sem pai admitido (o pre-push
# de um push à mão), a variável não existe e a bancada pega a vaga ela mesma.
# ONION_SCENE_BROWSER também atravessa (SAC-1608): o HOME daqui é temporário, então o ms-playwright do usuário some, e
# sem a variável o navegador headless só seria achado no PATH. Apagada, a scene_tour (t6) e a scene (k7, z5, z8)
# pulavam e o recibo da completa era recusado no import. Sem a variável (ou com um caminho que não executa), o
# chrome-headless-shell do ms-playwright do HOME REAL vira o valor dela aqui, antes de o HOME trocar: é o navegador que o
# playwright instala por usuário, e sem isso a máquina que só o tem (sem chromium no PATH) seguia pulando. O glob é o
# mesmo da bancada (_scene3d_browser), e o caso (b2) da preflight_families confere os dois e roda este bloco.
if [ -z "${ONION_SCENE_BROWSER:-}" ] || [ ! -x "${ONION_SCENE_BROWSER}" ]; then
  for _sb in "${HOME:-/nonexistent}"/.cache/ms-playwright/chromium_headless_shell-*/chrome-headless-shell-*/chrome-headless-shell; do
    [ -x "${_sb}" ] && { ONION_SCENE_BROWSER="${_sb}"; break; }
  done
fi
out="$(env -i PATH="${PATH}" HOME="${home}" GIT_CONFIG_NOSYSTEM=1 LC_ALL=C TERM=dumb ONION_IN_PREFLIGHT=1 \
  ${ONION_LOAD_LEASE_HELD:+ONION_LOAD_LEASE_HELD="${ONION_LOAD_LEASE_HELD}"} \
  ${ONION_SCENE_BROWSER:+ONION_SCENE_BROWSER="${ONION_SCENE_BROWSER}"} \
  bash .claude/validation/lint-selftest.sh ${sel[@]+"${sel[@]}"} 2>&1)"; rc=$?
rm -rf "${home}"
if [ -n "${ART}" ]; then
  kill "${art_sampler}" 2>/dev/null; wait "${art_sampler}" 2>/dev/null; _art_load
  printf '%s\n' "${out}" > "${ART}/bench.log"
  {
    printf 'schema\tonion-preflight-run/1\nhead\t%s\ntree\t%s\nfull\t%s\nselected\t%s\nenv\tenv-i\n' "${art_head}" "${tree}" "${full}" "${fams}"
    printf 'over\t%s\n' "${over}"
    printf 'start\t%s\nend\t%s\nrc\t%s\njobs\t%s\nload_max\t%s\n' "${art_start}" "$(date -u +%FT%TZ)" "${rc}" "${art_jobs}" "$(cat "${ART}/load" 2>/dev/null)"
    printf 'state_start\t%s\nstate_end\t%s\n' "${art_state}" "$(_art_state)"
    printf 'version.python\t%s\nversion.pyyaml\t%s\nversion.node\t%s\nversion.git\t%s\nversion.bash\t%s\n' "$(_art_version python3 -V)" \
      "$(_art_version python3 -I -c 'import yaml; print(yaml.__version__)')" "$(_art_version node --version)" "$(_art_version git --version)" "${BASH_VERSION}"
  } > "${ART}/meta.tsv" || { echo "preflight-run: não gravei o meta.tsv em ${ART}" >&2; exit 2; }
  rm -f "${ART}/load"; echo "pré-voo: log, report.tsv e meta.tsv em ${ART}"
fi
if [ "${rc}" != 0 ] || grep -q 'ABORTOU' <<< "${out}"; then
  grep -E '  ✗ |ABORTOU' <<< "${out}" | head -12 >&2
  echo "pré-voo reprovou no ambiente do runner (rc=${rc}) — o CI quebraria igual" >&2
  exit 1
fi
echo "pré-voo verde${over:+ PARCIAL} ($(grep -oE 'Passaram : [0-9]+' <<< "${out}" | tail -1))${over:+ — fora do teto, SEM VEREDITO: ${over}}"
# guarda as últimas chaves verdes (teto pequeno: é cache, não histórico). A CHAVE É A ÁRVORE DO ÍNDICE, mas a bancada leu
# o DISCO: com arquivo rastreado diferente do índice, o verde é do disco e não da árvore — gravá-lo daria ao índice um
# carimbo que ele não ganhou, e desde o SAC-1073 o carimbo libera o atalho do pr-finalize (achado do code-reviewer).
# Nesse caso o verde vale para esta rodada e NÃO entra no cache. LIMITE declarado: arquivo não rastreado não entra na
# conta (o `git diff` não o vê); e o --stamped não compara as famílias da linha verde com as do head — o carimbo que
# puxa família nova (a lint-rules.md puxa fixtures) segue coberto pelo lint do commit, que cobra a projeção fresca.
# A telemetria que os hooks reescrevem o tempo todo (.claude/*.jsonl, docs/onion/metrics/*.jsonl, .claude/sessions/) fica
# fora da conta: é a mesma lista que o pre-pr do engineer-cycle ignora, e sem ela o cache nunca gravaria numa worktree viva.
if [ -n "${tree}" ] && ! git diff --quiet -- . ':(exclude,glob).claude/*.jsonl' ':(exclude,glob)docs/onion/metrics/*.jsonl' \
     ':(exclude).claude/sessions' 2>/dev/null; then
  echo "pré-voo: o disco difere do índice em arquivo rastreado — verde desta rodada NÃO entra no cache (a chave é a árvore do índice)"
elif [ -n "${tree}" ]; then
  _mark_append "${mark_out}" "${key}" || echo "pré-voo: não gravei o cache (${mark_out}) — o verde vale só para esta rodada"
fi
exit 0
