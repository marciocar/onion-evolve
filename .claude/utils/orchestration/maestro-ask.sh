#!/usr/bin/env bash
# maestro-ask.sh — DONO ÚNICO por pergunta ao maestro: chave, uma sessão dona, prazo e assunção do vencido.
#
# ── POR QUE EXISTE (medido em 2026-11-08) ─────────────────────────────────────────────────────────────
# Duas sessões peer perguntaram ao maestro, cada uma, o escopo da mesma integração. As respostas vieram diferentes, e o
# selo esperou uma 3ª rodada para juntar as duas (memória one-owner-session-per-maestro-question). A regra
# "combine antes quem pergunta" vivia na conversa; aqui ela é uma reserva que o censo do /meta:decide lê.
#
# ── A FORMA É A DO MERCADO (colheita de 2026-11-10, no estudo da orquestração de sessões, core-only:
#    docs/evolution/research/session-orchestration-2026-11/) ─────────────────────────────────────────────
#   · CHAVE ESCOLHIDA PELO PRODUTOR, NO MÁXIMO UMA ABERTA: o `dedup_key` do PagerDuty, o `alias` do Opsgenie, o
#     Workflow Id do Temporal. Aqui a chave é `<repo>#<ID do nó>` (o nó que a pergunta vai selar).
#   · UM ALVO POR VEZ E PRAZO DE ACK QUE ESCALA (escalation policy do PagerDuty, padrão de 30 min): aqui o alvo
#     é uma SESSÃO, o prazo default é 24 h (o maestro responde em horas, não em minutos) e o vencido NÃO troca de
#     dono sozinho — quem lê o censo assume com --takeover, dito na saída. Ack não é resolução: só o release
#     fecha, e a pergunta que volta se reserva de novo.
#
# Uso:
#   bash .claude/utils/orchestration/maestro-ask.sh claim <chave> --owner <nome> [--session <id>] [--ttl-hours H] [--question "texto" [--options "A|B" | --options-file <json>]] [--takeover]
#       rc 0 RESERVADA (nova), RENOVADA (mesma dona) ou ASSUMIDA (vencida, com --takeover)
#       rc 3 JÁ TEM DONA (viva, ou vencida sem --takeover): a saída diz quem e desde quando — leve só o id
#       --options: de 2 a 9 opções, que entram no fim da pergunta como « [opções: A | B]». É o que a tela 3D mostra e o que o
#       `session_signal.py answer` aceita como escolha (KG-vps-612); a pergunta inteira cabe em 300, o corte da tela
#       --options-file: {"card": "SAC-1"?, "recommended": "<key>"?, "options": [{"key"?, "label", "effect"}]}, de 2 a 4; sem key, ela sai do rótulo;
#       rótulo até 40, efeito até 200, pergunta até 300 (SAC-1691). Vão na 2ª linha da reserva, e a 1ª não muda: quem só lê a 1ª segue valendo
#   bash .claude/utils/orchestration/maestro-ask.sh release <chave> --owner <nome> [--session <id>] [--resolution "texto"] [--if-question "texto"] [--if-options <json>]
#       rc 0 fechada (vai para o resolved.log) · rc 3 de outra dona · rc 4 não reservada · rc 5 a pergunta, ou as opções, não são mais as do --if-question e --if-options
#       rc 2 se o resolved.log não grava: a reserva fica aberta
#   bash .claude/utils/orchestration/maestro-ask.sh list [--tsv [--options]]   as reservas abertas: chave, dona, desde, prazo, viva|vencida, pergunta
#       --options põe a coluna options antes da pergunta: o JSON da 2ª linha, vazio, ou `invalid` se ela não é o que o claim grava
#   rc 2 = entrada quebrada (chave fora do alfabeto, dona vazia, sem id de sessão, diretório inseguro, flock ausente).
#
# IDENTIDADE = o ID DA SESSÃO, não o nome (achado da revisão independente de 2026-11-10): com o nome livre, duas sessões
# chamadas `core` davam RENOVADA uma à outra — justamente o caso que a peça resolve. A dona é o --session <id> ou, por
# padrão, o CLAUDE_CODE_SESSION_ID do Claude Code; o --owner é só o rótulo legível. Medido: um subagente HERDA o id da
# sessão-mãe, então a identidade separa SESSÕES (core, peers), não os agentes de uma mesma sessão. Por isso RENOVAR e
# FECHAR exigem o MESMO nome E a MESMA sessão: dentro de uma sessão, o nome é o que separa a mãe dos agentes dela.
#
# Contrato:
#   · O REGISTRO é por usuário, FORA do repo, comum a toda sessão e repo desta máquina (o core e as peers
#     que vivem na mesma VPS): ${ONION_ASK_DIR:-${XDG_STATE_HOME:-~/.local/state}/onion/maestro-asks}, um
#     arquivo por chave. Sobrevive a reinício (não é /run). Escrita sob flock do diretório: duas sessões que
#     reservam a mesma chave no mesmo instante dão uma dona e uma recusa, nunca duas donas.
#   · O CENSO LÊ: `.claude/validation/decide-census.sh` imprime cada reserva como linha `ask` e marca a linha
#     `seal` cujo nó tem dona em outra sessão.
#   · Relógio trocável só para a bancada: ONION_ASK_NOW (epoch), dito na saída quando ativo.
#
# O que NÃO faz (fronteira): não pergunta ao maestro, não escolhe a dona (quem reserva primeiro é a dona; o
# combinado entre as sessões continua sendo delas) e não vê outra máquina: a reserva é desta VPS. Duas
# perguntas iguais com chaves diferentes (nós diferentes) não se juntam: a identidade é a chave.
set -uo pipefail

die2() { echo "maestro-ask: $*" >&2; exit 2; }
ASK_DIR="${ONION_ASK_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/onion/maestro-asks}"
NOW="${ONION_ASK_NOW:-$(date +%s)}"
case "${NOW}" in ''|*[!0-9]*) die2 "ONION_ASK_NOW inválido (${NOW})" ;; esac
[ -n "${ONION_ASK_NOW:-}" ] && echo "maestro-ask: ⚠️ relógio trocado (ONION_ASK_NOW=${NOW}): NÃO é a medição de produção" >&2
iso() { date -u -d "@$1" +%FT%TZ 2>/dev/null || echo "@$1"; }
NL=$'\n' TAB=$'\t'
one() { printf '%s' "$*" | tr '\t\n\r' '   '; }

_dir() {
  command -v flock >/dev/null 2>&1 || die2 "flock ausente (util-linux) — sem trava, duas donas seriam possíveis"
  if [ ! -d "${ASK_DIR}" ]; then ( umask 077; mkdir -p "${ASK_DIR}" ) 2>/dev/null || die2 "não criei ${ASK_DIR}"; chmod 700 "${ASK_DIR}" 2>/dev/null; fi
  if [ -L "${ASK_DIR}" ] || [ ! -O "${ASK_DIR}" ] || [ -n "$(find "${ASK_DIR}" -maxdepth 0 -perm /022 2>/dev/null)" ]; then
    die2 "${ASK_DIR} é link, não é meu ou aceita escrita de outros — recuso usar como registro"
  fi
}
_key() {
  printf '%s' "$1" | LC_ALL=C grep -qE '^[A-Za-z0-9][A-Za-z0-9._:#-]{0,200}$' || die2 "chave fora do alfabeto [A-Za-z0-9._:#-] (${1}); use <repo>#<ID do nó>"
}
# lê a reserva: OWNER SESSION SINCE DEADLINE QUESTION, e EXTRA da 2ª linha (vazios se não existe). A pergunta vem por último: o read com IFS
# de tab colapsa campos vazios, e só o último pode ser vazio sem deslocar os outros.
_read() {
  local f="${ASK_DIR}/$1.ask"; OWNER=""; SESSION=""; SINCE=""; DEADLINE=""; QUESTION=""; EXTRA=""
  [ -f "${f}" ] || return 1
  { IFS=$'\t' read -r _k OWNER SESSION SINCE DEADLINE QUESTION; IFS= read -r EXTRA; } < "${f}" || true
  return 0
}

# grava a reserva por arquivo temporário + mv; falha de E/S é rc 2, nunca "RESERVADA" sem arquivo
_write() {  # chave dona sessão desde prazo opções pergunta
  local f="${ASK_DIR}/$1.ask"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n%s' "$1" "$2" "$3" "$4" "$5" "$(one "$7")" "${6:+$6${NL}}" > "${f}.tmp" 2>/dev/null && mv -f "${f}.tmp" "${f}" 2>/dev/null \
    || { rm -f "${f}.tmp" 2>/dev/null; die2 "não gravei a reserva ${f} (E/S) — nada reservado"; }
}

# as opções que a tela mostra e o maestro consegue devolver tal e qual; o lower do bash não cobre acento em LC_ALL=C
OPTIONS_PY='
import json, re, sys, unicodedata
question, options, path, card, effects = sys.argv[1], sys.argv[2].split("|"), sys.argv[3], None, []
hidden = re.compile("[\u034f\u115f\u1160\u17b4\u17b5\u180b-\u180f\u2800\u3164\ufe00-\ufe0f\uffa0\U000e0100-\U000e01ef]")
if path:
    try:
        with open(path, "rb") as fh: data = fh.read(16385)
        doc = json.loads(data.decode("utf-8")) if len(data) < 16385 else None
    except (OSError, ValueError, RecursionError): sys.exit("o arquivo não se lê como JSON em UTF-8")
    rows = doc.get("options") if isinstance(doc, dict) and set(doc) <= {"card", "options", "recommended"} else None
    if not isinstance(rows, list) or not 2 <= len(rows) <= 4: sys.exit("o arquivo tem de ter options, de 2 a 4, e só card e recommended além dela")
    if any(not isinstance(r, dict) or not {"label", "effect"} <= set(r) <= {"key", "label", "effect"}
           or any(type(v) is not str for v in r.values()) for r in rows): sys.exit("cada opção tem label e effect, e key se quiser, em texto")
    card, options, effects = doc.get("card"), [r["label"] for r in rows], [r["effect"] for r in rows]
    if "card" in doc and not (type(card) is str and len(card) <= 128 and re.fullmatch("(?:[A-Za-z0-9][A-Za-z0-9._-]{0,63}/(?=KG-))?[A-Za-z][A-Za-z0-9]*(-[A-Za-z0-9]+)*-[0-9]+", card)): sys.exit("o card tem a forma SAC-1, KG-1 ou <repo>/KG-1")
    if any(not e or len(e) > 200 or e != " ".join(e.split()) for e in effects): sys.exit("cada efeito tem de 1 a 200 caracteres, sem espaço nas pontas ou duplo")
    if not "".join(effects).isprintable() or hidden.search(question + "".join(effects)): sys.exit("há caractere de controle ou invisível; o emoji com seletor de variação, como ⚠️, também conta: tire-o")
    if any(re.search("[«»|]|\\(recomendad[oa]\\)", o.casefold()) for o in options): sys.exit("rótulo sem «», sem | e sem (Recomendado), que a tela acrescenta")
    bare = lambda t: "".join(c for c in unicodedata.normalize("NFKD", t).lower() if not unicodedata.combining(c))
    keys = [r["key"] if "key" in r else re.sub("[^a-z0-9]+", "-", bare(r["label"])).strip("-") for r in rows]
    if any(len(k) > 64 or not re.fullmatch("[a-z0-9]+(-[a-z0-9]+)*", k) for k in keys): sys.exit("cada key tem até 64 caracteres: minúsculas, dígitos e hífen; se o rótulo não dá uma, escreva a key")
    if len(set(keys)) != len(keys): sys.exit("há key repetida; escreva a key de cada opção")
    if any(k == o.casefold() for i, k in enumerate(keys) for j, o in enumerate(options) if i != j): sys.exit("a key de uma opção é o rótulo de outra")
    if "recommended" in doc and doc["recommended"] not in keys: sys.exit("recommended tem de ser a key de uma opção")
    if len(question) > 300 or re.search(r"\[opções: [^\[\]]+\]$", question): sys.exit("a pergunta passa de 300, ou já traz opções no texto")
if not 2 <= len(options) <= 9: sys.exit("são de 2 a 9, separadas por |")
if any(not o or len(o) > 40 or o != o.strip() or "  " in o or "[" in o or "]" in o for o in options): sys.exit("cada uma tem de 1 a 40 caracteres, sem colchete, espaço nas pontas ou espaço duplo")
if not (question + "".join(options)).isprintable() or hidden.search("".join(options)): sys.exit("há caractere de controle ou invisível; o emoji com seletor de variação, como ⚠️, também conta: tire-o")
if len({unicodedata.normalize("NFKC", o).casefold() for o in options}) != len(options): sys.exit("há opção repetida")
if not path and len(question + " [opções: " + " | ".join(options) + "]") > 300: sys.exit("a pergunta com elas passa de 300, e a tela as cortaria")
if path:
    out = {"options": [{"key": k, "label": r["label"], "effect": r["effect"]} for k, r in zip(keys, rows)], **{f: doc[f] for f in ("recommended", "card") if f in doc}}
    sys.stdout.buffer.write(json.dumps(out, ensure_ascii=False, separators=(",", ":")).encode("utf-8"))
'

cmd="${1:-}"; shift || true
case "${cmd}" in
  claim|release)
    key="${1:-}"; shift || true; [ -n "${key}" ] || die2 "${cmd} sem chave"; _key "${key}"
    owner=""; session="${CLAUDE_CODE_SESSION_ID:-}"; ttl=24; question=""; options=""; file=""; extra=""; resolution=""; only=""; only_extra=-; takeover=0
    while [ $# -gt 0 ]; do
      case "$1" in
        --owner) owner="${2:-}"; shift ;;
        --session) session="${2:-}"; shift ;;
        --ttl-hours) ttl="${2:-}"; shift ;;
        --question) question="${2:-}"; shift ;;
        --options) options="${2:-}"; [ -n "${options}" ] || die2 "--options vazio"; shift ;;
        --options-file) file="${2:-}"; [ -n "${file}" ] || die2 "--options-file vazio"; shift ;;
        --resolution) resolution="${2:-}"; shift ;;
        --if-question) only="${2:-}"; shift ;;
        --if-options) only_extra="${2:-}"; shift ;;
        --takeover) takeover=1 ;;
        *) die2 "opção desconhecida: $1" ;;
      esac
      shift
    done
    [ -n "${owner}" ] || die2 "${cmd} exige --owner <sessão>"
    owner="$(one "${owner}")"
    [ -n "${session}" ] || die2 "${cmd} sem id de sessão: passe --session <id> (fora do Claude Code não há CLAUDE_CODE_SESSION_ID) — o nome sozinho não distingue duas sessões"
    printf '%s' "${session}" | LC_ALL=C grep -qE '^[A-Za-z0-9._:-]{1,128}$' || die2 "id de sessão fora do alfabeto [A-Za-z0-9._:-] (${session})"
    case "${ttl}" in ''|*[!0-9]*|0) die2 "--ttl-hours inválido (${ttl}) — inteiro ≥ 1" ;; esac
    if [ -n "${options}${file}" ]; then
      [ -z "${options}" ] || [ -z "${file}" ] || die2 "--options e --options-file não vão juntos"
      [ -n "${question}" ] || die2 "--options exige --question: as opções entram no texto dela"
      command -v python3 >/dev/null 2>&1 || die2 "--options exige python3 para conferir as opções"
      question="$(one "${question}")"
      why="$(python3 -I -c "${OPTIONS_PY}" "${question}" "${options}" "${file}" 2>&1)" || die2 "--options inválido: ${why}"
      if [ -n "${file}" ]; then extra="${why}"; else question="${question} [opções: ${options//|/ | }]"; fi
    fi
    question="$(one "${question}")"
    [[ "${question}" != *[[:cntrl:]]* ]] || die2 "pergunta com caractere de controle"
    _dir
    exec 9>>"${ASK_DIR}/.lock" || die2 "não abri ${ASK_DIR}/.lock"
    flock -w 10 9 || die2 "o registro está travado há 10 s por outra sessão — tente de novo"
    f="${ASK_DIR}/${key}.ask"
    if [ "${cmd}" = claim ]; then
      dl=$(( NOW + ttl * 3600 ))
      if _read "${key}"; then
        [ -n "${question}" ] || extra="${EXTRA}"   # sem pergunta nova, as opções seguem com a antiga; com ela, valem só as novas
        # RENOVA só a MESMA dona na MESMA sessão (achado do revisor de 2026-11-10): o subagente herda o id da sessão-mãe,
        # e com o id só um agente de outro nome renovava a reserva e reescrevia o nome da dona
        if [ "${SESSION}" = "${session}" ] && [ "${OWNER}" != "${owner}" ]; then
          echo "maestro-ask: JÁ TEM DONA — ${key} é de ${OWNER} nesta sessão (${SESSION}); você se apresentou como ${owner}. Não pergunte: leve o id a ela." >&2; exit 3
        fi
        if [ "${SESSION}" = "${session}" ] && [ "${OWNER}" = "${owner}" ]; then
          _write "${key}" "${owner}" "${session}" "${SINCE}" "${dl}" "${extra}" "${question:-${QUESTION}}"
          echo "maestro-ask: RENOVADA — ${key} segue com ${owner}, prazo $(iso "${dl}")"; exit 0
        fi
        if [ "${DEADLINE:-0}" -gt "${NOW}" ] 2>/dev/null; then
          echo "maestro-ask: JÁ TEM DONA — ${key} é de ${OWNER} (sessão ${SESSION}) desde $(iso "${SINCE}"), prazo $(iso "${DEADLINE}"). Não pergunte: leve só o id a ela." >&2; exit 3
        fi
        if [ "${takeover}" != 1 ]; then
          echo "maestro-ask: VENCIDA — ${key} é de ${OWNER} desde $(iso "${SINCE}") e o prazo passou em $(iso "${DEADLINE}"). Confira com a dona; para assumir: --takeover" >&2; exit 3
        fi
        printf '%s\tescalada\t%s\t%s (%s)\t%s\tassumida por %s (%s)\n' "$(iso "${NOW}")" "${key}" "${OWNER}" "${SESSION}" "$(one "${QUESTION}")" "${owner}" "${session}" >> "${ASK_DIR}/resolved.log" \
          || die2 "não gravei no resolved.log (E/S) — a reserva segue com ${OWNER}"
        _write "${key}" "${owner}" "${session}" "${NOW}" "${dl}" "${extra}" "${question:-${QUESTION}}"
        echo "maestro-ask: ASSUMIDA — ${key} era de ${OWNER} (vencida em $(iso "${DEADLINE}")); agora ${owner}, prazo $(iso "${dl}")"; exit 0
      fi
      _write "${key}" "${owner}" "${session}" "${NOW}" "${dl}" "${extra}" "${question}"
      echo "maestro-ask: RESERVADA — ${key} é de ${owner}, prazo $(iso "${dl}")"; exit 0
    fi
    # release
    if ! _read "${key}"; then echo "maestro-ask: ${key} não está reservada — nada a fechar" >&2; exit 4; fi
    if [ "${SESSION}" != "${session}" ] || [ "${OWNER}" != "${owner}" ]; then echo "maestro-ask: ${key} é de ${OWNER} (sessão ${SESSION}), não de ${owner} (sessão ${session}) — só a dona fecha, com o mesmo nome e a mesma sessão" >&2; exit 3; fi
    if [ -n "${only}" ] && [ "${QUESTION}" != "${only}" ]; then echo "maestro-ask: a pergunta de ${key} mudou — nada fechado" >&2; exit 5; fi
    if [ "${only_extra}" != - ] && [ "${EXTRA}" != "${only_extra}" ]; then echo "maestro-ask: as opções de ${key} mudaram — ela segue aberta" >&2; exit 5; fi
    # as opções vão na 7ª coluna: sem elas o # da pergunta fechada não se recalcula
    printf '%s\tfechada\t%s\t%s\t%s\t%s%s\n' "$(iso "${NOW}")" "${key}" "${OWNER}" "$(one "${QUESTION}")" "$(one "${resolution}")" "${EXTRA:+${TAB}${EXTRA}}" >> "${ASK_DIR}/resolved.log" \
      || die2 "não gravei no resolved.log (E/S) — ${key} segue reservada"
    rm -f -- "${f}" || die2 "não removi ${f} (E/S)"
    echo "maestro-ask: FECHADA — ${key} (${OWNER})"; exit 0 ;;
  list)
    tsv=0; col=""; [ "${1:-}" = "--tsv" ] && tsv=1
    [ "${tsv}" = 1 ] && [ "${2:-}" = "--options" ] && col="options${TAB}"
    [ -d "${ASK_DIR}" ] || { [ "${tsv}" = 1 ] && printf 'key\towner\tsession\tsince\tdeadline\tstate\t%squestion\n' "${col}"; echo "maestro-ask: registro vazio (${ASK_DIR} não existe)" >&2; exit 0; }
    _dir
    [ "${tsv}" = 1 ] && printf 'key\towner\tsession\tsince\tdeadline\tstate\t%squestion\n' "${col}"
    n=0; opts=""
    for f in "${ASK_DIR}"/*.ask; do
      [ -f "${f}" ] || continue
      k="$(basename "${f}" .ask)"; _read "${k}" || continue
      st=viva; [ "${DEADLINE:-0}" -gt "${NOW}" ] 2>/dev/null || st=vencida
      n=$((n + 1))
      if [ -n "${col}" ]; then
        # a régua do claim julga de novo o que está gravado: quem lê não repete a regra, e um TAB à mão não desloca a pergunta (SAC-1691)
        opts="${EXTRA}"; [ -z "${EXTRA}" ] || [ "$(python3 -I -c "${OPTIONS_PY}" "${QUESTION}" "" /dev/stdin <<< "${EXTRA}" 2>/dev/null)" = "${EXTRA}" ] || opts=invalid
      fi
      if [ "${tsv}" = 1 ]; then printf '%s\t%s\t%s\t%s\t%s\t%s\t%s%s\n' "${k}" "${OWNER}" "${SESSION}" "$(iso "${SINCE}")" "$(iso "${DEADLINE}")" "${st}" "${col:+${opts}${TAB}}" "${QUESTION}"
      else echo "- ${k} — ${OWNER} (sessão ${SESSION}) desde $(iso "${SINCE}") · prazo $(iso "${DEADLINE}") · ${st}${QUESTION:+ · ${QUESTION}}${EXTRA:+ · ${EXTRA}}"; fi
    done
    [ "${tsv}" = 1 ] || echo "maestro-ask: ${n} reserva(s) aberta(s) em ${ASK_DIR}"
    exit 0 ;;
  *) sed -n '18,32p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2 ;;
esac
