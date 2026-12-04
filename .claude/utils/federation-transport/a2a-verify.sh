#!/usr/bin/env bash
# =============================================================================
# a2a-verify.sh — a "verificação-antes-de-agir" que o receptor A2A DEVE fazer antes de um sinal virar ação.
#
# F2.2 do roadmap de federação (RFC-0004), FUNDAÇÃO SEGURA no core. É o gate que de-risca o endpoint a2a-live
# (que vive no repo privado da VPS): dado um envelope de sinal A2A, verifica-o EM CAMADAS e emite um veredito
# tipado. Irmão conceitual de pin-integrity-check.sh (verify-before-acting p/ pins).
#
# ⚠️ FAIL-SAFE = VETO, NUNCA SKIP (divergência de idioma declarada, espelha factory.md): geradores de artefato
#    degradam gracioso (skip); um GATE DE SEGURANÇA degrada para VETO (RFC-0004 §4: "sem output válido = veto;
#    ausência nunca é aprovação"). Toda camada não-avaliável (ferramenta ausente) → VETO, não skip.
# ⚠️ OFFLINE: NÃO faz rede. O JWKS é FIXTURE LOCAL PINADA (A2A_JWKS_DIR); o fetch de JWKS-por-kid ao vivo e o
#    socket SSE/webhook são do endpoint na VPS — FORA deste helper (impede "abrir canal vivo por acidente").
#
# Camadas (fail-fast, barato→caro; toda camada não-avaliável → VETO):
#   0. parse       — jq presente + envelope JSON válido? (senão veto tooling-absent:jq / malformed-envelope)
#   0b. receiver   — (F3 do configurador A2A, 2026-10-15) o --receiver tem forma fechada (1º caractere letra
#                    ou dígito, depois [A-Za-z0-9._-], até 128) e é RECEPTOR no registro: existe, role source
#                    ou hub, e kind NÃO door (a porta onion-core publica role source). Senão veto
#                    receiver-malformed / receiver-unknown / receiver-not-a-receiver:<motivo> / receiver-
#                    registry-unreadable. O bridge serve vários receptores (/a2a/<receptor>) e o id vira
#                    nome do arquivo de jti. Um id inventado já morria no trust-check (rc 2, sem estado); o
#                    ganho é o membro que EXISTE e não recebe (standalone, porta), que sem esta camada passava
#                    a ter fila e estado de jti próprios. Receber ao vivo é só da fonte e dos hubs.
#                    FILA LOCAL (2026-11-06, D_GATE_STANDALONE_FILA_LOCAL_1106): com --channel local-queue o gate
#                    aceita TAMBÉM o receptor role standalone (kind não door), e só se o local_path dele no
#                    registro for um diretório que EXISTE nesta máquina e PERTENCE ao uid que roda o gate. É a
#                    fila local de mensageria (socket Unix 0600, par de mesmo uid) que passa a flag; o remetente
#                    não a controla (ela não está no envelope), e o bridge (outro uid, rota de rede) nunca a
#                    satisfaz. Senão veto receiver-not-local:<motivo>. Pela rede (default --channel network)
#                    nada muda: standalone segue receiver-not-a-receiver:role-standalone.
#   0c. from       — (SAC-150 N4) o signal.from tem a MESMA forma fechada do receptor ANTES da camada 1: ele
#                    era repassado cru ao trust-check, que o gravava no trust-log. Senão veto from-malformed
#   1. trust       — COMPÕE trust-topology-check.sh (--from signal.from --to receiver --action relay): policy-as-data.
#                    A decisão roda em --dry-run (nada gravado); o trust-log só recebe a linha DEPOIS da assinatura,
#                    com o from já provado (SAC-150 N4: antes o from declarado entrava no log como fato)
#   2. replay      — jti já visto? (state file por-receptor) → veto replay  (jti só é GRAVADO no fim, após tudo passar)
#   3. timestamp   — RELÓGIO CONFIÁVEL primeiro (janela de tempo só vale com fonte verificada: NTP sincronizado
#                    via timedatectl|chronyc|ntpstat; sem prova → veto clock-untrusted; A2A_CLOCK_TRUST=attested
#                    é o atestado explícito do operador p/ hosts sem essas ferramentas) · exp e iat OBRIGATÓRIOS
#                    e inteiros (desde 2026-10-14) · exp<now → expired · iat>now+skew → future · exp<=iat →
#                    exp-not-after-iat · vida exp−iat > teto OU exp > now+teto → exp-beyond-ceiling
#                    (teto = A2A_EXP_MAX_TTL, default e TETO DURO 3600 s; skew = A2A_CLOCK_SKEW, default e teto 300 s:
#                    desde a SAC-150 N8 o ambiente só APERTA — valor acima do teto veta bad-config). O atestado
#                    A2A_CLOCK_TRUST=attested vale só onde NENHUMA ferramenta mede dessincronia: timedatectl dizendo
#                    NTPSynchronized=no ou chronyc "Not synchronised" vence o atestado (env não afrouxa medição)
#   4. ssrf        — a2a-ssrf-check.sh na URL do PushNotificationConfig (se houver)
#   5. jws         — assinatura RS256 verificada com a pubkey do kid (JWKS fixture) + claims iss==from, aud==receiver
#                    (aud OBRIGATÓRIO desde a F3: com vários receptores no mesmo bridge e o jti guardado por
#                    receptor, um envelope sem aud aceito num receptor era reenviável no outro → jws-missing-aud)
#   5b. body       — o CORPO entra na assinatura (desde 2026-10-14): teto de 8192 bytes (SAC-150 N7, o mesmo do
#                    remetente canônico; antes só existia nele) → body-too-large; claim body_sha256 OBRIGATÓRIO e igual a
#                    sha256(bytes UTF-8 do valor decodificado de signal.body; ausente = corpo vazio) → senão
#                    body-mismatch; signal.body_path/thread, quando presentes, têm de ser claims iguais;
#                    chave JSON duplicada no envelope ou no payload → duplicate-key; id/direction/kind/
#                    classification (NÃO assinados) com forma fechada e chave desconhecida no signal → veto
#   5c. revocation — (2026-11-29) a lista de revogação (a2a-revocation.py check --member from --kid kid), quando o
#                    receptor declara a2a.revocation: required ou o operador aponta A2A_REVOCATIONS_FILE: revogado →
#                    revoked:member|kid; lista que não serve (ausente, ilegível, insegura, vencida) →
#                    revocation-list-unavailable:<motivo> (falha fechada). Contrato: docs/evolution/federation/a2a-revocation-list.md
#   6. never-live-pull — receptor mode:regulated → apply_mode:propose-only (aceita p/ o gate, nunca pull ao vivo)
#
# Invariantes hardcoded no veredito: gated SEMPRE true (sinal verificado ainda pende gate humano);
#   committed SEMPRE false (I3, entrega-sem-commit). O consumidor NUNCA auto-aplica. O veredito verificado
#   ecoa o "receiver" julgado (F3): o bridge e o aceite conferem que é o receptor da rota e da fila.
#
# Uso : a2a-verify.sh --receiver <member-id> [--envelope <file>|-] [--repo <path>] [--dry-run] [--reverify-at <epoch>]
#                     [--channel network|local-queue]
#   --channel (default network): local-queue = entrega pela fila local da MESMA máquina (camada 0b). O veredito
#     verificado ecoa "channel":"local-queue" só nesse modo, para o chamador conferir que o gate entendeu a flag
#     (gate antigo recusa a flag com rc 2: fail-closed).
#   envelope (stdin se '-' ou omitido). --dry-run: repassa ao trust-check (não grava trust-log).
#   --reverify-at <epoch> (SAC-150 N1): a REVERIFICAÇÃO do aceite. O a2a-accept.sh reverifica o envelope
#     preservado no registro da fila em vez de confiar no `.verdict.verified` do JSON. Todas as camadas rodam
#     iguais, com três diferenças declaradas: (a) a janela de tempo é julgada no instante do RECEBIMENTO
#     (<epoch>, o receivedAt do registro), que não pode estar à frente de agora + skew (reverify-at-future), e
#     por isso o relógio local não precisa de prova de NTP; (b) o estado de jti NÃO é lido nem gravado (o jti
#     já foi consumido no recebimento; o aceite deduplica pelo jti no inbox); (c) nada vai ao trust-log. O
#     veredito ecoa reverified_at, from e jti (todos já provados ou de forma fechada) para o aceite.
# Envelope: { "jws":"<h.p.s>", "signal":{id,direction,from,to,kind,classification,body?,body_path?,thread?},
#             "pushNotificationConfig":{"url":"..."} }
#   claims do JWS: iss(=from)/aud(=to)/iat/exp/jti/body_sha256 (obrigatórios) + body_path/thread (se o signal os
#   tiver); header.kid. O QUE É ASSINADO: os claims e, via body_sha256, o corpo. id/direction/kind/
#   classification do signal NÃO são assinados (metadado de roteamento, declarado em a2a-live.md).
# CANONICALIZAÇÃO DO CORPO: o corpo é uma STRING JSON; o canônico são os bytes UTF-8 do valor JÁ DECODIFICADO
#   (sem aspas, sem normalização Unicode). A forma de escape no transporte (é vs é) não entra no hash —
#   o mesmo efeito que a JCS (RFC 8785) busca, e o bridge re-serializa o envelope (JSON.parse/stringify) antes
#   do gate, então hash sobre os bytes crus quebraria. Corpo não-string → body-not-string.
# DESTINO DO TRUST-LOG (2026-10-22): A2A_TRUST_LOG=<arquivo absoluto> grava a trilha de auditoria (as linhas de
#   sucesso, via trust-check, e as de veto rotulado) FORA do --repo. Sem ela, segue em
#   <repo>/docs/evolution/trust-log.md. Motivo medido: o onion-bridge roda este gate com o REPO = o CLONE SERVIDO
#   do core, e a trilha caía num arquivo RASTREADO desse clone; cada update-bridge a guardava num stash (7 stashes,
#   16 eventos que nunca chegaram ao repo). O destino é julgado pelo trust-topology-check.sh --check-log-dest (um
#   juiz só, o dono do log) ANTES de qualquer camada, inclusive em --dry-run e na reverificação: destino inseguro
#   (relativo, diretório ausente, symlink, de outro dono, gravável/legível por outros) → veto
#   trust-log-unsafe:<motivo>, layer trust-log. Nunca cai em silêncio no caminho antigo.
# Exit: 0 = verified · 1 = vetoed · 2 = uso incorreto
# Exercitado por lint-selftest.sh (run_a2a_verify_selftests).
# =============================================================================
set -uo pipefail

RECEIVER=""; ENVFILE="-"; REPO=""; DRY=""; REVERIFY_AT=""; CHANNEL="network"
while [ "$#" -gt 0 ]; do case "$1" in
  --receiver) RECEIVER="${2:-}"; shift 2 ;;
  --envelope) ENVFILE="${2:-}"; shift 2 ;;
  --repo)     REPO="${2:-}"; shift 2 ;;
  --dry-run)  DRY=1; shift ;;
  --channel)  CHANNEL="${2:-}"; case "${CHANNEL}" in network|local-queue) ;; *) echo "uso: --channel network|local-queue" >&2; exit 2 ;; esac; shift 2 ;;
  --reverify-at) REVERIFY_AT="${2:-}"; case "${REVERIFY_AT}" in ''|*[!0-9]*) echo "uso: --reverify-at exige epoch inteiro" >&2; exit 2 ;; esac
              [ "${#REVERIFY_AT}" -le 12 ] || { echo "uso: --reverify-at fora de faixa" >&2; exit 2; }; shift 2 ;;
  *) echo "uso: a2a-verify.sh --receiver <id> [--envelope <file>|-] [--repo <path>] [--dry-run] [--reverify-at <epoch>] [--channel network|local-queue]" >&2; exit 2 ;;
esac; done
[ -n "${RECEIVER}" ] || { echo "uso: a2a-verify.sh --receiver <id> [--envelope <file>|-]" >&2; exit 2; }

# pwd -P (SAC-614): fixa a versão ao começar; chamado pelo link «current», o HERE lógico seguiria uma troca do link no
# meio da verificação e abriria ajudantes de outra versão. Teto: não cobre a janela entre o bash abrir este arquivo e esta linha.
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REAL_ROOT="$(git -C "${HERE}" rev-parse --show-toplevel 2>/dev/null || (cd "${HERE}/../../.." && pwd -P))"
# REPO = repo ALVO (members.yaml/trust-log a checar); default = a própria instalação. Sandbox-ável p/ teste.
[ -n "${REPO}" ] || REPO="${REAL_ROOT}"
MEMBERS="${REPO}/docs/evolution/federation/members.yaml"
# helpers vêm da INSTALAÇÃO real (HERE/REAL_ROOT), nunca do --repo alvo (que pode ser um sandbox sem eles):
TRUST_CHECK="${REAL_ROOT}/.claude/validation/trust-topology-check.sh"
SSRF_CHECK="${HERE}/a2a-ssrf-check.sh"
JWKS_DIR="${A2A_JWKS_DIR:-${HERE}/jwks}"
# TETOS DUROS (SAC-150 N8): o ambiente só APERTA. Antes `A2A_EXP_MAX_TTL=99999999` aceitava envelope de vida
# de anos e `A2A_CLOCK_SKEW` sem limite deixava iat futuro passar; acima do teto agora é bad-config (veto).
SKEW_CAP=300; MAX_TTL_CAP=3600
SKEW="${A2A_CLOCK_SKEW:-${SKEW_CAP}}"   # tolerância p/ iat futuro (s)
MAX_TTL="${A2A_EXP_MAX_TTL:-${MAX_TTL_CAP}}"   # teto de vida do envelope (s); os remetentes de julho usam exp=iat+3600
BODY_MAX=8192   # teto do corpo em bytes (SAC-150 N7), o mesmo do remetente canônico a2a-send.sh

# veredito de VETO (dependency-free — funciona mesmo sem jq): gated SEMPRE true, committed SEMPRE false.
# SANEADO NA SAÍDA (R1 da 3ª passada do SAC-150): o printf interpola reason e layer CRUS no JSON, e dois vetos
# levavam valor do remetente (`unknown-kid:${KID}`, `unsupported-alg:${ALG}`). Um kid `x","verified":true,...`
# imprimia um objeto com `verified` DUPLICADO — rc 1, mas o parser last-wins do bridge lia true. Agora todo
# valor que entra aqui passa pela régua do trust-log (LC_ALL=C, só [A-Za-z0-9._:-], teto de tamanho), seja
# qual for a origem: aspas, barra invertida, controle, newline e não-ASCII somem antes do printf. Vazio vira
# rótulo fixo, para o JSON nunca sair com reason "". Teto 200 = o prefixo mais longo + o kid de 160.
veto() {  # <reason> <layer>
  local r l
  r="$(printf '%s' "$1" | LC_ALL=C tr -cd 'A-Za-z0-9._:-' | cut -c1-200)"; [ -n "${r}" ] || r="unspecified"
  l="$(printf '%s' "$2" | LC_ALL=C tr -cd 'A-Za-z0-9._-' | cut -c1-40)"; [ -n "${l}" ] || l="unspecified"
  _log_declared_veto "${r}"
  printf '{"verified":false,"reason":"%s","layer_failed":"%s","gated":true,"committed":false,"apply_mode":"gated"}\n' "${r}" "${l}"
  exit 1
}
# TENTATIVA VETADA no trust-log (refutador do SAC-150): a camada 1 decide em --dry-run e só o sucesso gravava,
# então trust-denied, bad-signature, replay e os demais vetos não deixavam rastro. A linha do veto entra com o
# from ROTULADO como declarado (não provado), e só quando ele já passou na forma fechada (FROM_SHAPED, camada
# 0c): nada cru no log. Não grava em --dry-run nem na reverificação do aceite. Falha ao gravar avisa no stderr.
FROM_SHAPED=""
_log_declared_veto() {
  [ -z "${DRY}" ] && [ -z "${REVERIFY_AT}" ] && [ -n "${FROM_SHAPED}" ] || return 0
  local log="${TRUST_LOG}" why
  if [ -n "${TRUST_LOG_DEST}" ]; then
    # destino explícito: o cabeçalho continua do trust-topology-check.sh, que o cria 0600 se faltar
    bash "${TRUST_CHECK}" --ensure-log >/dev/null 2>&1 \
      || { echo "a2a-verify: AVISO: não preparei o destino do trust-log (${log})" >&2; return 0; }
  else
    [ -f "${log}" ] || return 0   # o cabeçalho é do trust-topology-check.sh; sem o arquivo, não o invento
  fi
  why="$(printf '%s' "$1" | tr -cd 'A-Za-z0-9._:-' | cut -c1-80)"
  printf '| %s | %s (declarado, não provado) | %s | relay | BLOQUEADO | veto do gate a2a-verify: %s |\n' \
    "$(date '+%F %H:%M')" "${FROM_SHAPED}" "${RECEIVER}" "${why}" >> "${log}" 2>/dev/null \
    || echo "a2a-verify: AVISO: não gravei o veto no trust-log (${log})" >&2
}

# --- Destino do trust-log (A2A_TRUST_LOG, 2026-10-22): julgado ANTES de toda camada ---------------------
# FROM_SHAPED ainda vazio: o veto daqui nunca tenta gravar no destino recusado.
TRUST_LOG_DEST="${A2A_TRUST_LOG:-}"
TRUST_LOG="${REPO}/docs/evolution/trust-log.md"
if [ -n "${TRUST_LOG_DEST}" ]; then
  [ -f "${TRUST_CHECK}" ] || veto "trust-check-absent" "trust-log"
  TL_WHY="$(bash "${TRUST_CHECK}" --check-log-dest 2>/dev/null)" || veto "trust-log-unsafe:${TL_WHY:-unjudged}" "trust-log"
  TRUST_LOG="${TRUST_LOG_DEST}"
fi

# --- Camada 0b (forma): o receptor vira nome de arquivo (estado de jti) e é ecoado no veredito ---------
# Forma fechada ANTES de qualquer uso, casada em LC_ALL=C (faixa de caractere em outro locale casaria letra
# acentuada). Sem "/" nem "..", o id nunca sai de .claude/sessions/.
_rcv_ok() { local LC_ALL=C; case "$1" in ''|[!A-Za-z0-9]*|*[!A-Za-z0-9._-]*) return 1 ;; esac; [ "${#1}" -le 128 ]; }
_rcv_ok "${RECEIVER}" || veto "receiver-malformed" "receiver"

# --- Camada 0: parse (jq + openssl são necessários p/ TODO o gate → ausência = VETO, não skip) ---
command -v jq >/dev/null 2>&1 || veto "tooling-absent:jq" "parse"
command -v openssl >/dev/null 2>&1 || veto "tooling-absent:openssl" "parse"   # b64url decode + assinatura
if [ "${ENVFILE}" = "-" ]; then ENV="$(cat)"; else [ -f "${ENVFILE}" ] || veto "envelope-absent" "parse"; ENV="$(cat "${ENVFILE}")"; fi
# UM documento só (refutador 2026-10-14): `jq -e` sem -s aceitava `{..} {..}` e as camadas rodavam sobre envelope ambíguo
printf '%s' "${ENV}" | jq -es 'length==1 and (.[0]|type=="object")' >/dev/null 2>&1 || veto "malformed-envelope" "parse"

FROM="$(printf '%s' "${ENV}" | jq -r '.signal.from // empty')"
TO="$(printf '%s' "${ENV}" | jq -r '.signal.to // empty')"
JWS="$(printf '%s' "${ENV}" | jq -r '.jws // empty')"
HOOK="$(printf '%s' "${ENV}" | jq -r '.pushNotificationConfig.url // empty')"
[ -n "${FROM}" ] && [ -n "${JWS}" ] || veto "envelope-missing-fields" "parse"
# --- Camada 0c (forma do from, SAC-150 N4): antes do trust-check, que o usa como argv e o grava no log -----
# A forma do id de membro (um from objeto/lista sai do `jq -r` como JSON, com chave e colchete, e cai aqui também).
_rcv_ok "${FROM}" || veto "from-malformed" "parse"
FROM_SHAPED="${FROM}"

# decode base64url (pad + tradução) — usado p/ ler claims e verificar assinatura
b64url_decode() {  # <b64url> → bytes em stdout
  local d="$1"; d="${d//-/+}"; d="${d//_//}"
  case $(( ${#d} % 4 )) in 2) d="${d}==";; 3) d="${d}=";; esac
  printf '%s' "${d}" | openssl base64 -d -A 2>/dev/null
}

HDR_B64="${JWS%%.*}"; REST="${JWS#*.}"; PL_B64="${REST%%.*}"; SIG_B64="${REST#*.}"
[ -n "${HDR_B64}" ] && [ -n "${PL_B64}" ] && [ -n "${SIG_B64}" ] && [ "${SIG_B64}" != "${JWS}" ] \
  || veto "malformed-jws" "parse"

# --- Camada 0b (registro): o receptor RECEBE? -----------------------------------
# Mesmo leitor do kid e do mode (python3 + yaml.safe_load): o spike mediu que o awk e o yaml divergem com
# comentário na linha do id (C_RECEPTOR_PELO_PAPEL_INCLUI_A_PORTA). Registro ilegível = VETO.
command -v python3 >/dev/null 2>&1 && python3 -c 'import yaml' >/dev/null 2>&1 || veto "tooling-absent:python-yaml" "receiver"
RCV_STATE="$(python3 - "${MEMBERS}" "${RECEIVER}" "${CHANNEL}" <<'PY'
import os, sys, yaml
try:
    doc = yaml.safe_load(open(sys.argv[1], encoding="utf-8")) or {}
except Exception:
    print("unreadable"); sys.exit(0)
ms = doc.get("members") if isinstance(doc, dict) else None
if not isinstance(ms, list):
    print("unreadable"); sys.exit(0)
for m in ms:
    if isinstance(m, dict) and m.get("id") == sys.argv[2]:
        role, kind = m.get("role"), m.get("kind")
        if role == "standalone" and kind != "door" and sys.argv[3] == "local-queue":
            # fila local: o receptor tem de VIVER nesta máquina, sob o uid que roda o gate (medido, não declarado)
            lp = m.get("local_path")
            if not isinstance(lp, str) or not lp.startswith("/"):
                print("local-no-path")
            else:
                try:
                    st = os.stat(lp)
                except OSError:
                    print("local-path-absent")
                else:
                    import stat as _st
                    if not _st.S_ISDIR(st.st_mode):
                        print("local-path-absent")
                    elif st.st_uid != os.geteuid():
                        print("local-path-foreign-owner")
                    else:
                        print("ok")
        elif role not in ("source", "hub"):
            print("role-" + (role if isinstance(role, str) and role.isascii() and role.isalpha() and len(role) <= 32 else "invalid"))
        elif kind == "door":
            print("door")
        else:
            print("ok")
        break
else:
    print("unknown")
PY
)"
case "${RCV_STATE}" in
  ok) ;;
  unknown) veto "receiver-unknown" "receiver" ;;
  door) veto "receiver-not-a-receiver:kind-door" "receiver" ;;
  local-no-path|local-path-absent|local-path-foreign-owner) veto "receiver-not-local:${RCV_STATE#local-}" "receiver" ;;
  role-*) veto "receiver-not-a-receiver:${RCV_STATE}" "receiver" ;;
  *) veto "receiver-registry-unreadable" "receiver" ;;
esac

# --- Camada 1: trust policy (compõe trust-topology-check.sh) ------------------
# Só a DECISÃO, em --dry-run: o from aqui ainda é DECLARADO (a assinatura é a camada 5). O trust-log recebe a
# linha no fim, depois da assinatura (SAC-150 N4); veto antes dela não vira fato no log de ninguém.
[ -f "${TRUST_CHECK}" ] || veto "trust-check-absent" "trust"
tc_args=(--from "${FROM}" --to "${RECEIVER}" --action relay --repo "${REPO}")
bash "${TRUST_CHECK}" "${tc_args[@]}" --dry-run >/dev/null 2>&1 || veto "trust-denied" "trust"

# --- ler claims do JWS (precisa jq; já garantido) ----------------------------
PL_JSON="$(b64url_decode "${PL_B64}")"
printf '%s' "${PL_JSON}" | jq -e 'type=="object"' >/dev/null 2>&1 || veto "malformed-jws-payload" "parse"
ISS="$(printf '%s' "${PL_JSON}" | jq -r '.iss // empty')"
AUD="$(printf '%s' "${PL_JSON}" | jq -r '.aud // empty')"
# iat/exp TIPADOS (2026-10-14): a leitura antiga (`.exp // empty` + `-lt ... 2>/dev/null`) deixava exp ausente
# OU não-numérico pular a janela EM SILÊNCIO — o envelope valia para sempre e só o jti o segurava. Agora:
# ausente → "", presente-mas-não-inteiro-não-negativo → "BAD"; os dois vetam na camada 3.
_int_claim() { printf '%s' "${PL_JSON}" | jq -r --arg k "$1" \
  'if has($k)|not then "" elif (.[$k]|type)=="number" and .[$k]==(.[$k]|floor) and .[$k]>=0 then (.[$k]|tostring) else "BAD" end' 2>/dev/null; }
IAT="$(_int_claim iat)"
EXP="$(_int_claim exp)"
JTI="$(printf '%s' "${PL_JSON}" | jq -r '.jti // empty')"
[ -n "${JTI}" ] || veto "jws-missing-jti" "parse"
# TIPO dos claims de identidade (2ª passada do refutador, 2026-10-14): jti objeto/array saía do `jq -r` em
# várias linhas, cada uma virava padrão no grep e ia para o jti.state antes do veto
printf '%s' "${PL_JSON}" | jq -e '(.jti|type=="string") and (.iss|type=="string") and ((has("aud")|not) or (.aud|type=="string"))' >/dev/null 2>&1 \
  || veto "jws-bad-claim-type" "parse"

# --- Camada 2: anti-replay jti (CHECK agora; grava só no fim, após tudo passar) ---
# Na reverificação (--reverify-at) o estado não é lido nem gravado: o jti já foi consumido no recebimento.
STATE="${REPO}/.claude/sessions/.a2a-verify.${RECEIVER}.jti.state"
if [ -z "${REVERIFY_AT}" ] && [ -f "${STATE}" ] && grep -qxF "${JTI}" "${STATE}" 2>/dev/null; then veto "replay" "replay"; fi

# --- Camada 3: janela de timestamp -------------------------------------------
# Pré-condição: o relógio local é confiável? Uma janela de tempo computada sobre relógio dessincronizado
# aceita sinal expirado ou veta sinal válido — o carimbo só vale com fonte verificada (NTP). Fail-safe: VETO.
clock_trusted() {
  # MEDIÇÃO primeiro; o atestado do operador só vale onde nada MEDIU dessincronia (SAC-150 N8: antes o atestado
  # vinha antes de tudo e calava um timedatectl dizendo NTPSynchronized=no — o env afrouxava a medição).
  local measured_unsynced=""
  if command -v timedatectl >/dev/null 2>&1; then
    case "$(timedatectl show -p NTPSynchronized --value 2>/dev/null)" in yes) return 0 ;; no) measured_unsynced=1 ;; esac
  fi
  if command -v chronyc >/dev/null 2>&1; then   # mesma régua do doctor: Normal ou leap pendente = sincronizado
    local tr; tr="$(chronyc tracking 2>/dev/null)"
    grep -qE '^Leap status.*(Normal|Insert second|Delete second)' <<<"${tr}" && return 0
    grep -q '^Leap status.*Not synchronised' <<<"${tr}" && measured_unsynced=1
  fi
  if command -v ntpstat >/dev/null 2>&1; then
    local nr=0; ntpstat >/dev/null 2>&1 || nr=$?
    [ "${nr}" -eq 0 ] && return 0
    [ "${nr}" -eq 1 ] && measured_unsynced=1
  fi
  [ -z "${measured_unsynced}" ] && [ "${A2A_CLOCK_TRUST:-}" = "attested" ] && return 0   # host sem medição: atestado
  return 1
}
NOW="$(date +%s)"
_is_small_uint() { case "$1" in ''|*[!0-9]*) return 1 ;; esac; [ "${#1}" -le 12 ]; }
_is_small_uint "${SKEW}" && [ "${SKEW}" -le "${SKEW_CAP}" ] || veto "bad-config:A2A_CLOCK_SKEW" "timestamp"
if [ -n "${REVERIFY_AT}" ]; then
  # reverificação: a janela é a do RECEBIMENTO; o instante declarado não pode estar no futuro
  [ "${REVERIFY_AT}" -le "$(( NOW + SKEW ))" ] || veto "reverify-at-future" "timestamp"
  NOW="${REVERIFY_AT}"
else
  clock_trusted || veto "clock-untrusted" "timestamp"
fi
# exp e iat OBRIGATÓRIOS (2026-10-14, achado F2 do spike a2a cross-user): sem exp o envelope não expira.
_is_small_uint "${MAX_TTL}" && [ "${MAX_TTL}" -gt 0 ] && [ "${MAX_TTL}" -le "${MAX_TTL_CAP}" ] || veto "bad-config:A2A_EXP_MAX_TTL" "timestamp"
[ -n "${EXP}" ] || veto "jws-missing-exp" "timestamp"
_is_small_uint "${EXP}" || veto "jws-bad-exp" "timestamp"
[ -n "${IAT}" ] || veto "jws-missing-iat" "timestamp"
_is_small_uint "${IAT}" || veto "jws-bad-iat" "timestamp"
[ "${EXP}" -lt "${NOW}" ] && veto "expired" "timestamp"
[ "${IAT}" -gt "$(( NOW + SKEW ))" ] && veto "future" "timestamp"
[ "${EXP}" -gt "${IAT}" ] || veto "exp-not-after-iat" "timestamp"
# TETO DE VIDA: as duas formas — vida declarada (exp−iat) e vida restante (exp−now). Só a 1ª deixaria um
# iat futuro (dentro do skew) esticar o exp; só a 2ª aceitaria um envelope de vida longa já envelhecido.
{ [ "$(( EXP - IAT ))" -le "${MAX_TTL}" ] && [ "${EXP}" -le "$(( NOW + MAX_TTL ))" ]; } || veto "exp-beyond-ceiling" "timestamp"

# --- Camada 4: anti-SSRF (só se há webhook) ----------------------------------
if [ -n "${HOOK}" ]; then
  [ -f "${SSRF_CHECK}" ] || veto "ssrf-check-absent" "ssrf"
  A2A_MEMBERS_FILE="${MEMBERS}" bash "${SSRF_CHECK}" "${HOOK}" >/dev/null 2>&1 || veto "ssrf" "ssrf"
fi

# --- Camada 5: assinatura JWS (RS256, pubkey do kid no JWKS fixture) ----------
HDR_JSON="$(b64url_decode "${HDR_B64}")"
# header: UM objeto só (a mesma régua do envelope); ambíguo não chega a ser lido
printf '%s' "${HDR_JSON}" | jq -es 'length==1 and (.[0]|type=="object")' >/dev/null 2>&1 || veto "malformed-jws-header" "parse"
# alg e kid são do REMETENTE e entram no veredito e no nome de arquivo: a forma é julgada DENTRO do jq,
# caractere a caractere (explode; `$(jq -r)` comeria o \n final e regex com ^/$ casa por linha), ANTES de
# qualquer uso, e a recusa leva reason FIXO, sem eco do valor (R1 da 3ª passada do SAC-150).
# alg: exatamente a string "RS256" (fundação; ES256 é evolução).
printf '%s' "${HDR_JSON}" | jq -e '.alg == "RS256"' >/dev/null 2>&1 || veto "unsupported-alg" "jws"
# crit/b64 (RFC 7515 §4.1.11): o gate não implementa extensão crítica nenhuma, então header que as declara é vetado
printf '%s' "${HDR_JSON}" | jq -e '(has("crit") or has("b64")) | not' >/dev/null 2>&1 || veto "unsupported-jws-crit" "jws"
ALG="RS256"
# kid: string de 1–160 de [A-Za-z0-9._-], sem "." no início (sem "/", sem "..", sem aspas). É a população que o
# keygen (<membro>-<N>, membro até 128), o members-validate e o a2a-send já aceitam: o teto não veta kid legítimo.
KSHAPE="$(printf '%s' "${HDR_JSON}" | jq -r 'if (has("kid")|not) or .kid == null or .kid == "" then "missing"
  elif (.kid|type) == "string" and (.kid|length) <= 160
       and (.kid|explode|(.[0] != 46)
            and all(.[]; (. >= 48 and . <= 57) or (. >= 65 and . <= 90) or (. >= 97 and . <= 122) or . == 46 or . == 95 or . == 45))
  then "ok" else "bad" end' 2>/dev/null)"
case "${KSHAPE}" in
  ok) ;;
  missing) veto "jws-missing-kid" "jws" ;;
  *) veto "bad-kid" "jws" ;;   # inclui jq que morre sem imprimir: fail-closed
esac
KID="$(printf '%s' "${HDR_JSON}" | jq -r '.kid')"   # já julgado: a forma fechada não tem \n para o $() comer
PUB="${JWKS_DIR}/${KID}.pem"
[ -f "${PUB}" ] || veto "unknown-kid:${KID}" "jws"
# kid DEVE pertencer ao `from` (members.yaml a2a.keys) — fecha impersonação: sem isso, o dono de QUALQUER
# kid pinado poderia assinar reivindicando from=outro. (Só assinatura+iss==from não basta com 2+ chaves.)
command -v python3 >/dev/null 2>&1 && python3 -c 'import yaml' >/dev/null 2>&1 || veto "tooling-absent:python-yaml" "jws"
OWNED="$(python3 - "${MEMBERS}" "${FROM}" <<'PY'
import sys, yaml
try: ms=(yaml.safe_load(open(sys.argv[1])) or {}).get('members') or []
except Exception: sys.exit(0)
for m in ms:
    if m.get('id')==sys.argv[2]:
        for k in ((m.get('a2a') or {}).get('keys') or []): print(k)
        break
PY
)"
grep -qxF "${KID}" <<< "${OWNED}" || veto "kid-not-owned-by-from:${KID}" "jws"

TMP="$(mktemp -d)"; trap 'rm -rf "${TMP}"' EXIT
b64url_decode "${SIG_B64}" > "${TMP}/sig.bin"
if ! printf '%s' "${HDR_B64}.${PL_B64}" | openssl dgst -sha256 -verify "${PUB}" -signature "${TMP}/sig.bin" >/dev/null 2>&1; then
  veto "bad-signature" "jws"
fi
# claims coerentes com o envelope (defesa contra confusão): iss==from, aud==receiver
[ "${ISS}" = "${FROM}" ] || veto "claim-iss-mismatch" "jws"
# aud OBRIGATÓRIO (F3): o jti é guardado POR receptor, então um envelope sem aud aceito no core seria
# reenviável, com o mesmo jti, em /a2a/<hub>. O remetente canônico (a2a-send.sh) sempre assinou aud.
[ -n "${AUD}" ] || veto "jws-missing-aud" "jws"
[ "${AUD}" = "${RECEIVER}" ] || veto "claim-aud-mismatch" "jws"
[ -z "${TO}" ] || [ "${TO}" = "${RECEIVER}" ] || veto "signal-to-mismatch" "jws"

# --- Camada 5c: lista de revogação (2026-11-29, D_DEV_BRAIN_REVOCATION_LIST_FORMAT_1129) -------------------
# Depois da assinatura: o from e o kid já são PROVADOS, e é deles que a lista fala. A lista é de negação por cima
# do pino (jwks + a2a.keys): o pino entra por PR, a revogação sai na hora, e a ponte e o repassador leem a MESMA
# lista pelo MESMO leitor (a2a-revocation.py). Vale quando o RECEPTOR declara `a2a: { revocation: required }` no
# registro (entra por PR, não some por env) ou quando o operador aponta A2A_REVOCATIONS_FILE. Valendo, lista que
# não serve (ausente, ilegível, insegura, vencida) é VETO: falha fechada. Contrato:
# docs/evolution/federation/a2a-revocation-list.md.
REVO_REQ="$(python3 - "${MEMBERS}" "${RECEIVER}" <<'PY'
import sys, yaml
try: ms=(yaml.safe_load(open(sys.argv[1], encoding="utf-8")) or {}).get('members') or []
except Exception: print("unreadable"); sys.exit(0)
for m in ms:
    if isinstance(m, dict) and m.get('id')==sys.argv[2]:
        a = m.get('a2a') if isinstance(m.get('a2a'), dict) else {}
        r = a.get('revocation')
        print("required" if r == "required" else ("absent" if r is None else "invalid")); break
else: print("absent")
PY
)"
case "${REVO_REQ}" in
  required|absent) ;;
  *) veto "revocation-policy-unreadable" "revocation" ;;   # valor desconhecido não é «não exigido»
esac
if [ "${REVO_REQ}" = "required" ] || [ -n "${A2A_REVOCATIONS_FILE:-}" ]; then
  REVO_OUT="$(python3 -I "${HERE}/a2a-revocation.py" check --member="${FROM}" --kid="${KID}" 2>/dev/null)"; REVO_RC=$?
  REVO_WHY="$(printf '%s' "${REVO_OUT}" | jq -r 'if type=="object" and (.reason|type)=="string" then .reason else "" end' 2>/dev/null)"
  case "${REVO_RC}:${REVO_WHY}" in
    0:ok) ;;
    1:member-revoked|1:kid-revoked) veto "revoked:${REVO_WHY%-revoked}" "revocation" ;;
    3:revocation-list-*) veto "${REVO_WHY/revocation-list-/revocation-list-unavailable:}" "revocation" ;;
    *) veto "revocation-list-unavailable:no-verdict" "revocation" ;;   # leitor que morre sem veredito: fecha
  esac
fi

# --- Camada 5b: o CORPO entra na assinatura (2026-10-14, achado F1 do spike a2a cross-user) ---------
# Antes: a assinatura cobria só os claims; trocar signal.body depois de assinar devolvia verified:true.
# Agora o claim body_sha256 (dentro do payload ASSINADO) amarra o corpo. Remetente sem o claim é RECUSADO
# (nunca aceito em silêncio): não há modo legado.
# (i) chave duplicada: o envelope chega re-serializado pelo bridge (JSON.parse colapsa duplicatas), mas o
#     payload do JWS viaja em bytes assinados — e um `{"body_sha256":A,"body_sha256":B}` é lido como B pelo
#     jq e como A por parser first-wins. Ambiguidade de parser não se arbitra: veta.
printf '%s' "${ENV}" > "${TMP}/env.json"; printf '%s' "${PL_JSON}" > "${TMP}/pl.json"; printf '%s' "${HDR_JSON}" > "${TMP}/hdr.json"
DUP="$(python3 - "${TMP}/env.json" "${TMP}/pl.json" "${TMP}/hdr.json" <<'PY'
import sys, json
class Dup(Exception): pass
def hook(pairs):
    seen = set()
    for k, _ in pairs:
        if k in seen: raise Dup(k)
        seen.add(k)
    return dict(pairs)
for path, name in ((sys.argv[1], "envelope"), (sys.argv[2], "jws-payload"), (sys.argv[3], "jws-header")):
    try: json.load(open(path, encoding="utf-8"), object_pairs_hook=hook)
    except Dup: print(name); break
    except Exception: print("unparseable-" + name); break   # jq aceitou e o python não: diverge → veta
else: print("ok")
PY
)"
# fail-closed: python que morre sem imprimir NÃO é "sem duplicata" — só "ok" passa
case "${DUP}" in
  ok) ;;
  unparseable-*) veto "unparseable:${DUP#unparseable-}" "body" ;;
  *) veto "duplicate-key:${DUP:-check-failed}" "body" ;;
esac
# claims de identidade sem caractere de controle: `$(jq -r)` come o \n final, e "acme\n" passava como "acme"
# controle = C0, DEL, C1 e os separadores U+2028/U+2029 (2ª passada: só `< 32` deixava U+0085 e U+2028)
printf '%s' "${PL_JSON}" | jq -e '[.iss,.aud,.jti] | all(.[]; type!="string" or (explode|all(.[]; . >= 32 and . != 127 and (. < 128 or . > 159) and . != 8232 and . != 8233)))' >/dev/null 2>&1 \
  || veto "jws-claim-control-char" "body"
# (ii) o claim: string de 64 hex minúsculos (a saída do sha256sum/openssl dgst)
#      A forma é julgada DENTRO do jq, caractere a caractere: `$(...)` + `grep -x` aceitava "<hex>\n", e regex
#      com ^/$ no jq (Oniguruma) casa por LINHA. Por isso explode, e não test().
CL_SHA="$(printf '%s' "${PL_JSON}" | jq -r 'if (.body_sha256|type)=="string" then
    (if (.body_sha256|length)==64 and (.body_sha256|explode|all(.[]; (. >= 48 and . <= 57) or (. >= 97 and . <= 102)))
     then .body_sha256 else "BAD" end)
  elif has("body_sha256") then "BAD" else "" end')"
[ -n "${CL_SHA}" ] || veto "jws-missing-body-sha256" "body"
[ "${CL_SHA}" != "BAD" ] || veto "jws-bad-body-sha256" "body"
# (iii) o corpo: string JSON ou ausente (ausente = corpo vazio, e o remetente assina sha256 do vazio)
BTYPE="$(printf '%s' "${ENV}" | jq -r '.signal | if has("body") then (.body|type) else "absent" end' 2>/dev/null)"
case "${BTYPE}" in string|absent) ;; *) veto "body-not-string" "body" ;; esac
# teto do corpo (SAC-150 N7), em bytes UTF-8 do valor decodificado, contados por pipe (wc -c em LC_ALL=C)
BODY_BYTES="$(printf '%s' "${ENV}" | jq -j '.signal.body // ""' | LC_ALL=C wc -c | tr -d ' ')"
_is_small_uint "${BODY_BYTES}" && [ "${BODY_BYTES}" -le "${BODY_MAX}" ] || veto "body-too-large" "body"
# canônico = bytes UTF-8 do valor decodificado; vai por pipe (jq -j) e não por $(...), que comeria o \n final
BODY_SHA="$(printf '%s' "${ENV}" | jq -j '.signal.body // ""' | openssl dgst -sha256 | awk '{print $NF}')"
[ "${BODY_SHA}" = "${CL_SHA}" ] || veto "body-mismatch" "body"
# (iv) cópia não-assinada do hash no envelope (o remetente do spike a manda): se existe, tem de bater
SIG_SHA="$(printf '%s' "${ENV}" | jq -c '.signal.body_sha256')"
[ "${SIG_SHA}" = "null" ] || [ "${SIG_SHA}" = "\"${CL_SHA}\"" ] || veto "signal-body-sha256-mismatch" "body"
# (v) o ponteiro e a conversa: body_path (o a2a-accept o materializa no inbox) e thread (o receptor do spike
#     roteia por ela) — presentes no signal OU no claim, têm de ser iguais nos dois
for f in body_path thread; do
  [ "$(printf '%s' "${ENV}" | jq -c --arg k "$f" '.signal[$k]')" = "$(printf '%s' "${PL_JSON}" | jq -c --arg k "$f" '.[$k]')" ] \
    || veto "claim-${f}-mismatch" "body"
done
# (vi) forma fechada dos rótulos (refutador 2026-10-14): id/direction/kind/classification NÃO entram no JWS,
#      e o a2a-accept os escreve no frontmatter e no título do doc de inbox. Sem isto, quem não tem a chave
#      injetava linhas de YAML e prosa num sinal verificado. from/to/thread (comparados com claims, mas por
#      `$()`, que come o \n final) e body_path (assinado, mas interpolado no inbox) entram na mesma régua (2ª
#      passada). Chave desconhecida no signal veta (campo novo entra por aqui, de propósito). Rótulos: 1–128 de
#      [A-Za-z0-9._:-]; body_path: 1–256 de [A-Za-z0-9._/-] sem "..". Checados por explode (regex com ^/$ no
#      jq casaria só uma linha).
SIGF="$(printf '%s' "${ENV}" | jq -r '.signal
  | (keys - ["id","direction","from","to","kind","classification","body","body_path","body_sha256","thread"]) as $x
  | if ($x|length) > 0 then "signal-unknown-key:" + ($x[0] | explode | map(select((. >= 48 and . <= 57) or (. >= 65 and . <= 90) or (. >= 97 and . <= 122) or . == 95 or . == 45)) | implode | .[0:40])
    else ([ ("id","direction","kind","classification","from","to","thread") as $k | select(has($k))
            | select( (.[$k]|type) != "string" or (.[$k]|length) < 1 or (.[$k]|length) > 128
                      or ((.[$k]|explode|all(.[]; (. >= 48 and . <= 57) or (. >= 65 and . <= 90) or (. >= 97 and . <= 122)
                                                  or . == 46 or . == 95 or . == 58 or . == 45)) | not) )
            | $k ]
          + [ select(has("body_path")) | select( (.body_path|type) != "string" or (.body_path|length) < 1
                or (.body_path|length) > 256 or (.body_path|contains(".."))
                or ((.body_path|explode|all(.[]; (. >= 48 and . <= 57) or (. >= 65 and . <= 90) or (. >= 97 and . <= 122)
                                            or . == 46 or . == 95 or . == 45 or . == 47)) | not) ) | "body_path" ]
          | if length > 0 then "signal-field-unsafe:" + .[0] else "ok" end)
    end' 2>/dev/null)"
[ "${SIGF}" = "ok" ] || veto "${SIGF:-signal-shape-unreadable}" "body"

# --- Camada 6: never-live-pull (receptor regulado) ---------------------------
command -v python3 >/dev/null 2>&1 && python3 -c 'import yaml' >/dev/null 2>&1 || veto "tooling-absent:python-yaml" "never-live-pull"
MODE="$(python3 - "${MEMBERS}" "${RECEIVER}" <<'PY'
import sys, yaml
try: ms=(yaml.safe_load(open(sys.argv[1])) or {}).get('members') or []
except Exception: sys.exit(0)
for m in ms:
    if m.get('id')==sys.argv[2]: print(m.get('mode','') or ''); break
PY
)"
if [ "${MODE}" = "regulated" ]; then REG="true"; APPLY="propose-only"; else REG="false"; APPLY="gated"; fi

# --- Reverificação (--reverify-at): sem estado de jti e sem trust-log; ecoa o que o aceite precisa ---------
if [ -n "${REVERIFY_AT}" ]; then
  jq -cn --argjson reg "${REG}" --arg apply "${APPLY}" --arg rcv "${RECEIVER}" --argjson at "${REVERIFY_AT}" \
    --arg from "${FROM}" --arg jti "${JTI}" --argjson iat "${IAT}" \
    --arg ch "${CHANNEL}" \
    '{verified:true,reason:"ok",layer_failed:null,gated:true,committed:false,regulated:$reg,apply_mode:$apply,receiver:$rcv,reverified_at:$at,from:$from,jti:$jti,iat:$iat}
     + (if $ch == "local-queue" then {channel:$ch} else {} end)' \
    || veto "verdict-emit-failed" "reverify"
  exit 0
fi

# --- Sucesso: grava o jti (single-use) e emite o veredito --------------------
# FAIL-CLOSED (2026-10-14, achado da sessão principal no preparo do spike a2a cross-user): a linha antiga
# terminava em `|| true` — estado não-gravável fazia o anti-replay sumir EM SILÊNCIO e o veredito saía
# `verified:true` mesmo assim, então o mesmo envelope passaria de novo. Se o jti não fica GRAVADO e
# RELIDO, o sinal não é verificado: gravar é parte da verificação, não efeito colateral dela.
if ! { mkdir -p "$(dirname "${STATE}")" 2>/dev/null \
       && printf '%s\n' "${JTI}" >> "${STATE}" 2>/dev/null \
       && grep -qxF "${JTI}" "${STATE}" 2>/dev/null; }; then
  veto "replay-state-unwritable" "replay"
fi
# CORRIDA (pré-existente, apontada pelo refutador do spike em 2026-10-14): o CHECK da camada 2 e esta
# GRAVAÇÃO são separados por python/openssl/trust-check, então dois POST simultâneos com o mesmo jti
# passavam ambos pelo check. Append pequeno é atômico: depois de gravar, o jti tem de aparecer UMA vez.
# Duas linhas = outro processo gravou o mesmo jti → replay. (Na corrida exata os dois podem ver 2 e
# vetar: fail-closed, o remetente reenvia com jti novo.)
[ "$(grep -cxF "${JTI}" "${STATE}" 2>/dev/null)" = "1" ] || veto "replay" "replay"
# trust-log DEPOIS da assinatura (SAC-150 N4): a linha leva o from já provado (iss==from, kid do from).
# Sem --dry-run do chamador, grava; a decisão já foi tomada na camada 1, e falha ao gravar o log não é veto
# (o log é auditoria, não a verificação).
if [ -z "${DRY}" ] && ! bash "${TRUST_CHECK}" "${tc_args[@]}" >/dev/null 2>&1; then
  echo "a2a-verify: AVISO: o trust-check não gravou a linha do sucesso no trust-log" >&2
fi
CH_ECHO=""; [ "${CHANNEL}" = "local-queue" ] && CH_ECHO=',"channel":"local-queue"'
printf '{"verified":true,"reason":"ok","layer_failed":null,"gated":true,"committed":false,"regulated":%s,"apply_mode":"%s","receiver":"%s"%s}\n' "${REG}" "${APPLY}" "${RECEIVER}" "${CH_ECHO}"
exit 0
