#!/usr/bin/env bash
# =============================================================================
# write-stamp.sh — escrita DETERMINÍSTICA do .claude/.onion-version (adoção E update).
#
# Origem: sinal de um adotante regulado (2026-07-10, multi-linhagem) — a regra "adopted_at NUNCA re-carimba;
# a data de update vive em updated_at" existia como PROSA no adopt.md (l.506-510) e uma sessão
# a violou no --update (re-rodou o heredoc da Fase 5 verbatim). Prosa não segura deslize de LLM;
# este helper determiniza ("conserta o propagador").
#
# Semântica:
#   - Stamp AUSENTE (adoção)  → escreve tudo dos args; adopted_at=hoje; SEM updated_at.
#   - Stamp EXISTE (update)   → PRESERVA adopted_from/mode/integration_branch/adopted_at do stamp
#     antigo (args só preenchem lacunas); atualiza source_commit/source_commit_date; updated_at=hoje.
#   - adopted_at perdido no stamp antigo (re-carimbo pré-fix) → restaura do members.yaml do core
#     (--members + --member-id); sem como restaurar → NÃO inventa (omite + warning; fail-safe).
#   - integration_branch ausente no antigo e sem arg → PRESERVA a ausência (resolução por PR).
#   - Update com pin NOVO ≠ antigo → DETECTA (não conserta) artefatos que ainda citam o pin antigo:
#     `grep -rl <8 hex do pin antigo>` no repo, EXCLUINDO história (docs/evolution/inbox|inbound,
#     .claude/diary, .git, node_modules). Medido 2026-09-02 em 10 adotantes locais (Q_PIN_GREP_WORTH_IT):
#     22 arquivos citavam pin anterior, 19 eram história legítima — sem a exclusão o aviso é ruído;
#     com ela, os 3 restantes eram SSOT viva (technical-context/index.md, project.kg.yaml) — o alvo.
#
# Uso : write-stamp.sh <target_root> --framework <n> --commit <sha> --commit-date <AAAA-MM-DD>
#         [--adopted-from <url>] [--mode <m>] [--role <adopted|hub|standalone|source*|plugins*|mini*>] [--integration-branch <b>]   (* só com --kind door)
#         [--members <members.yaml>] [--member-id <id>] [--kind door] [--release <X.Y.Z>]   (--release só com --kind door)
#         [--derive-version <SOURCE_ROOT> | --version <onion-vX.Y.Z-N-g<hex>>]   (as duas só SEM --kind door)
#   --derive-version: chama o derivador da FONTE (`ops/onion-describe.sh` (core-only)) para o pin e grava o que ele
#           devolver, pela mesma conferência do --version. Imprime `versão do Onion → <rc e motivo>`, a linha que o
#           emit-inbound-report.sh recebe em --version-line: lacuna (rc 1) e NÃO MEDIDO (rc 3) não carimbam nada e
#           não param a adoção, mas o motivo chega ao alvo. Fonte sem `ops/` (hub adotando) = lacuna declarada.
#   --version: a VERSÃO LEGÍVEL do pin do ADOTANTE (SAC-1285, pedido do maestro de 2026-12-15: «precisamos
#           versionar o Onion para saber a versao que o adotante esta usando»), no estilo `git describe`:
#           `onion-vX.Y.Z-N-g<hex>` (N commits depois da release; N=0 = o pin É a release), sempre na forma
#           do `git describe --long`: sem o <hex> não há como conferir que a versão nomeia ESTE pin. Quem a
#           CALCULA é o core (`ops/onion-describe.sh` (core-only), que lê as releases nas portas); este script
#           só valida a forma e grava `version:`. O adotante nunca calcula: ele não tem `ops/` nem as portas.
#           É RÓTULO de um pin, como o `release:` da porta: nenhuma guarda lê `version:` (C_VERSAO_NUNCA_E_GUARDA).
#           Coerência com o pin: o pin e o `<hex>` têm de ter 12+ hex e um ser prefixo do outro — uma versão de
#           OUTRO pin gravada ao lado deste seria a mentira que o carimbo existe para não contar.
#           Sem `--version` num update: o `version:` antigo só sobrevive se nomeia o pin final (a mesma
#           conferência); senão sai OMITIDO, com AVISO (lacuna declarada): o rótulo nomearia outro commit.
#           Presente e vazio = erro (a mesma razão do F2 abaixo). Ausente na adoção = lacuna: o campo não sai.
#   --kind door: carimbo de PORTA (ops/materialize-door.sh). A porta é PROJEÇÃO regenerada inteira a
#           cada materialização, então: --role é OBRIGATÓRIO (a porta nunca herda papel — a REGRA 92
#           compara este campo com o registro); os args VENCEM o stamp antigo; não há adopted_at nem
#           updated_at, e sim `materialized_at`; e sai `kind: door`. Antes (até 2026-10-09) a porta
#           tinha um heredoc PRÓPRIO com outra gramática (`onion_version` em vez de `source_commit`) —
#           dois escritores do mesmo arquivo, e o `pin-integrity-check` lia `pin-untrusted unknown`
#           em toda porta, porque procurava o campo que só este script escreve.
#   --release: o RÓTULO DE RELEASE da família (decisão do maestro de 2026-10-11,
#           D_VERSIONAR_AS_PORTAS_POR_RELEASE). Só com --kind door, só semver X.Y.Z, e sai como `release:`.
#           É APELIDO do pin, nunca a verdade: nenhuma guarda lê este campo (a REGRA 85 (Porta pública
#           espelha o core, com catraca), a REGRA 92 (Papel da porta no registro concorda com o CARIMBO
#           dela) e o `--status` do motor de publicação medem `source_commit`). Ausente = a materialização não é release (ensaio): o campo
#           não sai, e a versão daquele pin se DERIVA (estilo `git describe`), nunca se guarda.
#   --role: papel de adoção. Default 'adopted' (consumidor). 'hub' = empresa que adota os próprios
#           projetos (Camada 2 — pode rodar /meta:adopt local; ver adopter-onboarding.md). Sem --role
#           num update, PRESERVA o role do stamp (não rebaixa hub→adopted). 'source' é o core, que
#           NÃO carrega stamp (lido ao vivo por onion-version.sh).
# Exit: 0 = escrito · 2 = uso incorreto/campo obrigatório ausente
# Exercitado por lint-selftest.sh (run_write_stamp_selftests).
# =============================================================================
set -euo pipefail

TARGET=""; FRAMEWORK=""; COMMIT=""; COMMIT_DATE=""; ADOPTED_FROM=""; MODE=""; IBRANCH=""
FRAMEWORK_SET=""; COMMIT_SET=""; COMMIT_DATE_SET=""   # flag AUSENTE herda; PRESENTE E VAZIA e erro (F2)
MEMBERS=""; MEMBER_ID=""; ROLE=""; KIND=""; RELEASE=""; RELEASE_SET=""; VERSION=""; VERSION_SET=""; DERIVE=""; DERIVE_SET=""
while [ "$#" -gt 0 ]; do case "$1" in
  # ⚠️ `*_SET` existe por um FAIL-OPEN que o Elenxo mediu (F2, 2026-10-02): o fallback da 1a versao
  #    olhava so `[ -z "${COMMIT}" ]`, entao `--commit ""` — que e o que um `awk` de extracao
  #    produz quando o nome do campo muda, e esta casa JA quebrou 2x nessa vizinhanca — deixava de
  #    ser ERRO (rc=2 em origin/main) e passava a HERDAR em silencio: o stamp saia dizendo
  #    `updated_at` de HOJE com o pin VELHO. Isto e exatamente "o carimbo que MENTIRIA sobre a
  #    versao do framework", que esta leva diz curar — trocar ruido por silencio e a pior regressao.
  #    Flag AUSENTE herda; flag PRESENTE E VAZIA e erro.
  --framework)          FRAMEWORK="${2:-}"; FRAMEWORK_SET=1; shift 2 ;;
  --commit)             COMMIT="${2:-}"; COMMIT_SET=1; shift 2 ;;
  --commit-date)        COMMIT_DATE="${2:-}"; COMMIT_DATE_SET=1; shift 2 ;;
  --adopted-from)       ADOPTED_FROM="${2:-}"; shift 2 ;;
  --mode)               MODE="${2:-}"; shift 2 ;;
  --role)               ROLE="${2:-}"; shift 2 ;;
  --integration-branch) IBRANCH="${2:-}"; shift 2 ;;
  --members)            MEMBERS="${2:-}"; shift 2 ;;
  --member-id)          MEMBER_ID="${2:-}"; shift 2 ;;
  --kind)               KIND="${2:-}"; shift 2 ;;
  --release)            RELEASE="${2:-}"; RELEASE_SET=1; shift 2 ;;
  --version)            VERSION="${2:-}"; VERSION_SET=1; shift 2 ;;
  --derive-version)     [ "$#" -ge 2 ] || { echo "ERRO: --derive-version exige o SOURCE_ROOT" >&2; exit 2; }
                        DERIVE="$2"; DERIVE_SET=1; shift 2 ;;
  -*) echo "uso: write-stamp.sh <target_root> --framework <n> --commit <sha> --commit-date <d> [...]" >&2; exit 2 ;;
  *)  [ -z "${TARGET}" ] && TARGET="$1"; shift ;;
esac; done
[ -n "${TARGET}" ] && [ -d "${TARGET}" ] || { echo "ERRO: target_root inválido: '${TARGET}'" >&2; exit 2; }

STAMP="${TARGET}/.claude/.onion-version"
case "${KIND}" in
  "") : ;;
  door) [ -n "${ROLE}" ] || { echo "ERRO: --kind door exige --role explícito — a porta nunca herda papel do stamp antigo." >&2; exit 2; }
        [ -n "${FRAMEWORK}" ] && [ -n "${COMMIT}" ] && [ -n "${COMMIT_DATE}" ] \
          || { echo "ERRO: --kind door exige --framework/--commit/--commit-date (a porta é projeção: nada se herda)." >&2; exit 2; } ;;
  *) echo "ERRO: --kind aceita só 'door' (veio '${KIND}')" >&2; exit 2 ;;
esac
# --release PRESENTE E VAZIO é erro (a mesma razão do F2 abaixo: extração falha a montante não vira "sem release")
if [ -n "${RELEASE_SET}" ]; then
  [ "${KIND}" = door ] || { echo "ERRO: --release é rótulo de release de PORTA — só com --kind door (adotante recebe pin, não release)." >&2; exit 2; }
  _semver_re='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
  [[ "${RELEASE}" =~ ${_semver_re} ]] \
    || { echo "ERRO: --release '${RELEASE}' não é X.Y.Z (semver sem prefixo nem sufixo; presente e vazio também recusa)." >&2; exit 2; }
fi
# --version: a versão derivada do pin do ADOTANTE (a porta usa --release). Forma checada aqui; a coerência
# com o pin, depois que o pin final é conhecido (o --commit pode vir herdado do stamp).
if [ -n "${DERIVE_SET}" ]; then
  [ "${KIND}" != door ] && [ -z "${VERSION_SET}" ] && [ -n "${DERIVE}" ] && [ -d "${DERIVE}" ] \
    || { echo "ERRO: --derive-version pede um SOURCE_ROOT que exista, sem --version e sem --kind door (veio '${DERIVE}')." >&2; exit 2; }
fi
_ver_re='^onion-v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)-(0|[1-9][0-9]*)-g([0-9a-f]{12,40})$'
_version_form() {
  [[ "${VERSION}" =~ ${_ver_re} ]] \
    || { echo "ERRO: --version '${VERSION}' não é onion-vX.Y.Z-N-g<12+ hex> (forma do git describe --long; presente e vazio também recusa)." >&2; exit 2; }
}
_names_pin() {  # $1 = versão: tem a forma longa E nomeia ${COMMIT} (12+ hex nos dois, um prefixo do outro)
  local h
  [[ "$1" =~ ${_ver_re} ]] || return 1
  h="${BASH_REMATCH[5]}"
  if [ "${#COMMIT}" -ge 12 ]; then   # comparar só os 12 primeiros aceitaria dois commits que divergem depois deles
    case "${COMMIT}" in "${h}"*) return 0 ;; esac
    case "${h}" in "${COMMIT}"*) return 0 ;; esac
  fi
  return 1
}
if [ -n "${VERSION_SET}" ]; then
  [ "${KIND}" != door ] || { echo "ERRO: --version é a versão derivada do ADOTANTE — a porta carrega o rótulo de release em --release." >&2; exit 2; }
  _version_form
fi
# ⚠️ NORMALIZA comentario inline e espaco final (F9 do Elenxo): o fallback abaixo e o 1o consumidor
# que ESCREVE DE VOLTA o que `field()` le, e carimbo no mundo real tem `source_commit: abc # pin da
# adocao`. Sem isto o pin voltava ao stamp COM o comentario dentro e o `pin-integrity-check` recusava.
# Precedente da casa: `door-role-parity-check.sh` tem `_norm_role` existindo pela MESMA razao.
field() { grep -m1 "^$1:" "${STAMP}" 2>/dev/null | sed "s/^$1:[[:space:]]*//; s/[[:space:]]*#.*\$//; s/[[:space:]]*\$//" || true; }

# ⚠️ FALLBACK DE PIN, E ELE PRECISA RODAR **ANTES** DA COBRANÇA — sinal de campo de um adotante hub
#    em 2026-10-02, e a 1ª tentativa de cura falhou por ORDEM: eu pus o fallback dentro do bloco do
#    stamp, que roda DEPOIS desta validação, então `--role hub` sem `--commit` continuava saindo
#    `rc=2` sem escrever nada. Medido: `rc=2` antes e depois, stamp intacto — o dogfood pegou.
#    O DEFEITO DE ORIGEM: o snippet do `--promote-hub` em `adopt.md` carimbava
#    `--commit "$(git -C "$REPO" rev-parse --short=12 HEAD)"`, isto é, o HEAD DO PRÓPRIO ADOTANTE,
#    que NÃO EXISTE na história do core. O `pin-integrity-check` do `--update` seguinte acusaria pin
#    inválido (delta e early-exit desligados) e o carimbo MENTIRIA sobre a versão do framework.
#    POR QUE A CURA MORA AQUI e não no chamador: promover papel NÃO é mudar de versão. Quando não vem
#    `--commit` e já existe stamp, o pin VIGENTE é a resposta certa para QUALQUER chamador — curar só
#    o snippet deixaria a próxima chamada livre para repetir o erro.
#    `--framework` entra no mesmo fallback QUANDO A FLAG E OMITIDA — e a 1a redacao desta nota
#    afirmava que ele "entra no mesmo fallback" sem essa condicao, o que era FALSO: o snippet do
#    `--promote-hub` passava `--framework` derivado do remote do PROPRIO ADOTANTE, o arg vencia o
#    fallback, e o stamp virava `framework: <nome-do-repo-do-alvo>`. Medido por Elenxo (F1).
# FLAG PRESENTE E VAZIA = ERRO, antes de qualquer heranca (F2). Um `awk` que falhou na extracao
# produz string vazia, e herdar dali e carimbar "atualizado hoje" com o pin velho.
for _pair in "FRAMEWORK_SET:FRAMEWORK:--framework" "COMMIT_SET:COMMIT:--commit" "COMMIT_DATE_SET:COMMIT_DATE:--commit-date"; do
  _setv="${_pair%%:*}"; _rest="${_pair#*:}"; _valv="${_rest%%:*}"; _flag="${_rest##*:}"
  if [ -n "${!_setv}" ] && [ -z "${!_valv}" ]; then
    echo "ERRO: ${_flag} veio PRESENTE e VAZIO — extração falhou a montante. Omita a flag para herdar do stamp, ou passe o valor." >&2
    exit 2
  fi
done
if [ -f "${STAMP}" ]; then
  [ -z "${FRAMEWORK_SET}" ]   && FRAMEWORK="$(field framework)"
  [ -z "${COMMIT_SET}" ]      && COMMIT="$(field source_commit)"
  [ -z "${COMMIT_DATE_SET}" ] && COMMIT_DATE="$(field source_commit_date)"
fi
# F8: a mensagem nomeia as DUAS causas. A 1a redacao dizia so "sem stamp existente para herdar", e
# mandava o operador procurar um stamp que ESTAVA la (campo vazio ou campo ausente no stamp).
[ -n "${FRAMEWORK}" ] && [ -n "${COMMIT}" ] && [ -n "${COMMIT_DATE}" ] \
  || { echo "ERRO: framework/source_commit/source_commit_date indefinidos — stamp AUSENTE, ou PRESENTE sem o(s) campo(s). Passe --framework/--commit/--commit-date." >&2; exit 2; }

OLD_EXISTS=""
if [ "${KIND}" = door ]; then
  ADOPTED_AT=""   # porta: projeção, não adoção — o carimbo de tempo é materialized_at, abaixo
elif [ -f "${STAMP}" ]; then
  OLD_EXISTS=1
  # PRESERVE: o stamp antigo vence os args nestes campos (semântica única do audit 2026-07-01 #5)
  old_from="$(field adopted_from)";        [ -n "${old_from}" ]  && ADOPTED_FROM="${old_from}"
  old_mode="$(field mode)";                [ -n "${old_mode}" ]  && MODE="${old_mode}"
  old_ib="$(field integration_branch)";    [ -n "${old_ib}" ]    && IBRANCH="${old_ib}"
  # ROLE: --role explícito VENCE (é como um --update vira hub, ou um --promote-hub); sem arg,
  # PRESERVA o role do stamp antigo (um update não rebaixa um hub p/ adopted).
  old_role="$(field role)";  [ -z "${ROLE}" ] && [ -n "${old_role}" ] && ROLE="${old_role}"
  ADOPTED_AT="$(field adopted_at)"
  OLD_COMMIT="$(field source_commit)"
  OLD_VERSION="$(field version)"
else
  ADOPTED_AT="$(date +%F)"
fi
# Default + validação do papel de ADOÇÃO (source não carrega stamp — é lido ao vivo por onion-version.sh).
[ -n "${ROLE}" ] || ROLE="adopted"
# ⚠️ `standalone` entrou em 2026-09-15, e a ausência dele era um MECANISMO SEM PORTA DE ENTRADA: o
# transporte aprendeu a cortar por papel, o `--update` aprendeu a LER o papel do stamp — e o stamp
# recusava justamente o papel que corta. Medido pela passada adversarial: o único standalone do mundo
# (o repo PÚBLICO onion-standalone) carrega `role: adopted`, então um `--update` nele republicaria a
# meta-fábrica exatamente como antes. Corte que não pode ser carimbado é corte que não acontece.
# ⚠️ E O CARIMBO SÓ DIZ O CORTE, NÃO "SOU PORTA" (2026-10-13). Até então o lint lia `role: standalone`
# como porta e a REGRA 92 recusava o par registro standalone × carimbo standalone num adotante — o
# carimbo que esta linha grava saía reprovado pelo próprio core (adoção greenfield de um adotante, pin bd769f168411).
# Desde então a porta é `kind: door` (só o materializador o escreve) e `standalone` sem ele é adotado.
# ⚠️ OS PAPÉIS DE PORTA (source, plugins, mini) entraram em 2026-10-10 (F2 das portas, matriz
# D_MATRIZ_DE_PORTAS_2026_10) e SÓ com `--kind door`: são o que uma PORTA distribui, não o papel de um
# projeto adotado. Um adotado `source` se declararia o core (o PASSO 0 do adopt passaria); um adotado
# `mini` ou `plugins` não tem transporte que o produza. Recusar fora da porta é o mesmo critério do
# members-validate.sh (mini/plugins só com kind door).
# (a 1a alternação fica na MESMA linha do `case`: a bancada role_vocabulary deriva dela os papéis de
# ADOÇÃO que todo predicado de "repo derivado" tem de conhecer; os de porta são cobertos por `kind: door`)
case "${ROLE}" in adopted|hub|standalone) : ;;
  source|plugins|mini)
    [ "${KIND}" = door ] || { echo "ERRO: --role '${ROLE}' é papel de PORTA — só com --kind door (projeto adotado usa adopted, hub ou standalone)" >&2; exit 2; } ;;
  *) echo "ERRO: --role deve ser 'adopted', 'hub' ou 'standalone' (ou, com --kind door, 'source', 'plugins' ou 'mini'; veio '${ROLE}')" >&2; exit 2 ;;
esac

# restauração do adopted_at perdido (re-carimbo pré-fix) — do members.yaml do core, nunca inventado
if [ -n "${OLD_EXISTS}" ] && [ -z "${ADOPTED_AT}" ] && [ -n "${MEMBERS}" ] && [ -n "${MEMBER_ID}" ] \
   && command -v python3 >/dev/null 2>&1 && python3 -c 'import yaml' >/dev/null 2>&1; then
  ADOPTED_AT="$(python3 - "${MEMBERS}" "${MEMBER_ID}" <<'PY'
import sys, yaml
try: ms=(yaml.safe_load(open(sys.argv[1])) or {}).get('members') or []
except Exception: sys.exit(0)
for m in ms:
    if m.get('id')==sys.argv[2] and m.get('adopted_at'): print(m['adopted_at']); break
PY
)"
fi
[ -n "${OLD_EXISTS}" ] && [ -z "${ADOPTED_AT}" ] \
  && echo "AVISO: adopted_at irrecuperável (stamp antigo sem o campo; members.yaml não resolveu) — omitido, NÃO inventado." >&2

if [ -n "${DERIVE_SET}" ]; then
  if [ -f "${DERIVE}/ops/onion-describe.sh" ]; then   # (core-only)
    _dv_err="$(mktemp)"; _dv_rc=0
    _dv="$(bash "${DERIVE}/ops/onion-describe.sh" --core "${DERIVE}" "${COMMIT}" 2>"${_dv_err}")" || _dv_rc=$?   # (core-only)
    echo "versão do Onion → derivador rc ${_dv_rc}: ${_dv:-$(tail -n1 "${_dv_err}")}"; rm -f "${_dv_err}"
    if [ "${_dv_rc}" -eq 0 ]; then VERSION="${_dv}"; VERSION_SET=1; _version_form; fi
  else echo "versão do Onion → fonte sem o derivador (core-only): lacuna declarada"; fi
fi
# A versão nomeia ESTE pin, ou não sai. Com --version: o hex do sufixo e o pin têm de ser o mesmo commit
# (_names_pin). Sem --version num update, a antiga passa pela MESMA conferência: fica só se nomeia o pin final.
if [ -n "${VERSION_SET}" ]; then
  if ! _names_pin "${VERSION}"; then
    echo "ERRO: --version '${VERSION}' nomeia o commit ${VERSION##*-g}, e o pin é ${COMMIT} (a conferência pede 12+ hex nos dois, um prefixo do outro) — versão de outro pin não vai para este carimbo." >&2; exit 2
  fi
fi
if [ -z "${VERSION_SET}" ] && [ -n "${OLD_EXISTS}" ] && [ -n "${OLD_VERSION:-}" ]; then
  if _names_pin "${OLD_VERSION}"; then VERSION="${OLD_VERSION}"
  elif [ "${OLD_COMMIT:-}" = "${COMMIT}" ]; then
    echo "AVISO: o version: antigo (${OLD_VERSION}) não nomeia o pin do carimbo (${COMMIT}) e saiu OMITIDO (lacuna declarada)." >&2
  else echo "AVISO: o pin mudou (${OLD_COMMIT:-?} → ${COMMIT}) e não veio --version: o version: antigo (${OLD_VERSION}) nomeava o pin velho e saiu OMITIDO (lacuna declarada; quem deriva é ops/onion-describe.sh (core-only) no core)." >&2
  fi
fi

mkdir -p "${TARGET}/.claude"
{
  printf 'framework: %s\n'          "${FRAMEWORK}"
  printf 'source_commit: %s\n'      "${COMMIT}"
  printf 'source_commit_date: %s\n' "${COMMIT_DATE}"
  printf 'role: %s\n'               "${ROLE}"
  [ -n "${ADOPTED_FROM}" ] && printf 'adopted_from: %s\n' "${ADOPTED_FROM}"
  [ -n "${ADOPTED_AT}" ]   && printf 'adopted_at: %s\n'   "${ADOPTED_AT}"
  [ -n "${OLD_EXISTS}" ]   && printf 'updated_at: %s\n'   "$(date +%F)"
  [ -n "${MODE}" ]         && printf 'mode: %s\n'         "${MODE}"
  [ -n "${IBRANCH}" ]      && printf 'integration_branch: %s\n' "${IBRANCH}"
  [ "${KIND}" = door ]     && printf 'kind: door\nmaterialized_at: %s\n' "$(date -u +%F)"
  [ -n "${RELEASE}" ]      && printf 'release: %s\n' "${RELEASE}"
  [ -n "${VERSION}" ]      && printf 'version: %s\n' "${VERSION}"
} > "${STAMP}"
# D_GREP_OLD_PIN — detecta, não conserta: corrigir cada artefato exige a semântica de cada um.
OLD_COMMIT="${OLD_COMMIT:-}"
if [ -n "${OLD_EXISTS}" ] && [ -n "${OLD_COMMIT}" ] && [ "${OLD_COMMIT:0:8}" != "${COMMIT:0:8}" ]; then
  stale="$(grep -rl --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=inbox --exclude-dir=inbound \
    --exclude-dir=diary --exclude=.onion-version -- "${OLD_COMMIT:0:8}" "${TARGET}" 2>/dev/null || true)"
  if [ -n "${stale}" ]; then
    n="$(printf '%s\n' "${stale}" | grep -c .)"
    echo "AVISO: ${n} referência(s) ao pin anterior (${OLD_COMMIT:0:8}) neste repo, fora da história — revise:" >&2
    printf '%s\n' "${stale}" | sed "s#^${TARGET}/##; s#^#  · #" >&2
  fi
fi
if [ "${KIND}" = door ]; then echo "stamp escrito: ${STAMP} (porta — role: ${ROLE}, source_commit: ${COMMIT}${RELEASE:+, release: ${RELEASE}})"; exit 0; fi
echo "stamp escrito: ${STAMP} ($([ -n "${OLD_EXISTS}" ] && echo "update — adopted_at preservado: ${ADOPTED_AT:-<ausente>}" || echo "adoção — adopted_at: ${ADOPTED_AT}"); version: ${VERSION:-<ausente>})"
# O PIN DO GRAFO DE ADOÇÃO tem o MESMO escritor do carimbo (SAC-149, 2026-10-15): o --update re-carimbava aqui e
# o nó ONION_INSTALLED seguia dizendo o pin antigo até alguém editá-lo à mão. Sem a semente, o helper diz e sai 0.
# (cópia do write-stamp FORA da árvore — a bancada roda mutantes assim — não tem ../kg: o cd falho não pode matar o carimbo)
_pin_helper="$(cd "$(dirname "${BASH_SOURCE[0]}")/../kg" 2>/dev/null && pwd || true)/stamp-adoption-graph-pin.sh"
if [ -f "${_pin_helper}" ]; then bash "${_pin_helper}" "${TARGET}" || echo "AVISO: o carimbo do pin no grafo de adoção saiu rc=$? (3 = só o x_pin: o label editado pelo dono não cita o pin antigo como token; 4 = recusado, nada escrito no grafo: o label ou a narrative têm dado do update que o motor não sabe refazer, veja a mensagem acima; outro = não carimbado e a REGRA 108 (Pin do grafo de adoção concorda com o carimbo) vai cobrar)." >&2; fi