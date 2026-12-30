#!/usr/bin/env bash
# kg-radar-integrity.sh — REGRA 52: todo .kg.yaml do repo passa no radar de INTEGRIDADE.
#
# A PERGUNTA: os grafos do repo estão estruturalmente SÃOS **hoje** — todos eles, não só
# os que alguém tocou?
#
# ═══ POR QUE EXISTE (a lacuna medida em 2026-08-03) ═══
# O `kg-radar.sh` é o motor soberano dos grafos e o ÚNICO mecanismo que reprova CONTRADIÇÃO
# ESTRUTURAL (`--integrity`, exit 1): nó que recebe `REFUTES` e segue `status: confirmed`.
# E **nada o executava por cadência** — nem lint, nem CI, nem pre-commit.
#
# Ele chegava ao CI apenas de duas formas INDIRETAS e parciais:
#   · REGRA 43 (kg-born-marker) — só para os grafos que ALGUM doc cita em `kg:` no frontmatter;
#   · REGRA 31 (kg-view) — só para os grafos que têm lente gerada.
# Logo: um grafo que ninguém cita em migalha e que não tem lente NUNCA era verificado.
#
# ═══ A RULE JÁ CONVOCAVA — E POR QUE ISSO NÃO BASTA ═══
# `.claude/rules/kg-grammar.md:41` já manda `bash kg-radar.sh <arquivo> # exit 0 obrigatório`.
# Essa regra path-scoped é CERTA no propósito dela (ensinar a gramática ANTES de escrever, para
# a guarda não nascer verde-vazia), mas estruturalmente não pode dar três coisas:
#   (a) só carrega quando alguém TOCA um `.kg.yaml` — grafo não-tocado fica fora;
#   (b) depende do ator OBEDECER — o eixo que o corpus desta casa mediu falhando
#       (`posttooluse-exit-2-is-the-only-channel`, `shell-guard-paid-four-times-same-axis`);
#   (c) não pega DEGRADAÇÃO PASSIVA: um `REFUTES` que chega depois deixa o nó alvo em
#       contradição SEM QUE NINGUÉM EDITE o arquivo — nenhuma rule dispara aí.
# Este gate é a mesma convocação, promovida de cognitiva a MECÂNICA e desacoplada do ator.
#
# ═══ SEM CATRACA, E ISSO É UMA MEDIÇÃO, NÃO UM DESCUIDO ═══
# Medido em 2026-08-03: 51 grafos no escopo, **0 reprovam** `--integrity`. Não há passivo a
# tolerar, então a regra nasce LIMPA — qualquer regressão futura reprova na hora.
# A medição foi provada NÃO-VAZIA (o erro que a kg-grammar.md existe para prevenir): um grafo
# de teste com `REFUTES` sobre nó `confirmed` sai 1 com "✗ CONTRADIÇÃO"; fixture sã sai 0.
# Se um dia o passivo aparecer, o padrão da casa é baseline versionado (REGRAS 29/42/45/49).
#
# ═══ O QUE FAZ, E O QUE NÃO FAZ (limite honesto) ═══
# FAZ: reprova contradição ESTRUTURAL — a única classe que um script decide sozinho.
# NÃO FAZ: não julga se um `label` é VERDADE, nem se um `verified_at` é honesto. Isso é da
#          REGRA 49 (cadência de carimbo) e do `/meta:kg-freshness` (mede contra o vivo).
#          Mesma divisão declarada lá: o GATE cria a cadência, o WORKER testa a verdade.
#
# Descoberta dos grafos: `git ls-files '*.kg.yaml'` filtrado pelo predicado ÚNICO
# `kg-fixture-paths.sh --filter` — a forma canônica (`.claude/rules/kg-grammar.md`); o glob
# hardcoded que existia antes era 36% cego.
# FIXTURE fica FORA por desenho: lá vivem grafos propositalmente inválidos que alimentam o teste
# — gateá-los reprovaria o repo por TER testes. E a isenção deixou de ser um `grep -v '/fixtures/'`
# copiado em seis lugares: um adotante que portou o radar para JS pôs as fixtures em
# `packages/kg/src/__fixtures__/` (convenção Vitest), o grep não casou, e os 5 grafos inválidos
# viraram 5 HARD no dia 1 da adoção dele (medido 2026-09-05). O predicado cobre a CLASSE de
# convenções e é auditável por `--list-exempt` — isenção em massa não passa calada.
#
# ⚠ PONTO CEGO DECLARADO (achado na revisão de 2026-08-03): `git ls-files` só vê o RASTREADO.
# Um `.kg.yaml` recém-criado e ainda não commitado — o estado exato de uma investigação nova —
# é invisível a este gate. A irmã REGRA 29 usa `find` e por isso pega untracked (foi assim que
# ela flagrou um documento de análise minutos após ele nascer). Não trocamos aqui de propósito:
# o alvo desta regra é o ACERVO do repo, e o pre-commit roda depois do `git add`. Se o gap
# doer, a cura é `find` + filtro de `.git/`, não um segundo gate.
#
# ═══ A PONTA EXTERNA E O MODO --staged (2026-12-11, SAC-1094) ═══
# Até aqui a chamada única ia SEM `--corpus`, e sem ele o leitor nem emite `integrity.dangling-external`:
# renomear um nó citado por `external_edges` de OUTRO grafo passava verde (medido: rc 0 e 0 linhas; com
# `--corpus`, o código MUST). Agora o modo completo (CI e lint) passa `--corpus <repo>` e o código está no
# HARD_MUST. O custo medido no corpus de 299 grafos: ~17 s sem, ~20 s com.
# O pre-commit (ONION_KG_INTEGRITY_STAGED=1, exportado ao lint pelo .githooks/pre-commit) chama `--staged`:
#   1. `kg_gate.py --staged` (kg-ssot 4.70) com os --exclude do CI (fonte única: .claude/utils/kg/kg-gate-excludes.sh)
#      é o FILTRO RÁPIDO: lê o ÍNDICE e confere o MUST dos grafos staged contra o corpus do índice e a ponta externa
#      nos dependentes reversos (quem cita um staged), a aresta que CHEGA e que validar só os alterados não via.
#      rc 0 = o commit está limpo nesse eixo. rc 1 NÃO reprova sozinho: o gate cobra o MUST INTEIRO do contrato e
#      passaria por cima das isenções da casa (`on:` legado e valid_from inteiro são SOFT aqui, o modo proposta
#      relaxa, o predicado de fixture isenta, e a dívida MUST herdada fora do HARD_MUST não reprova). Com rc 1, a
#      régua da casa julga o CORPUS INTEIRO com `--corpus` e decide pelos códigos; nunca pela prosa do gate.
#   2. a régua da casa (HARD_MUST, escalada do REFUTES, SOFT, modo proposta, radar de quem não parseia) roda só nos
#      grafos staged, sem `--corpus` (a ponta externa já passou pelo filtro do passo 1).
#   Sem o kg_gate.py, sem o modo (vendor anterior à 4.70) ou rc fora de 0/1, o modo completo roda inteiro, com um
#   SOFT que diz por quê: nunca verde por ausência. LIMITES declarados: um REFUTES vindo de grafo staged sobre nó de
#   grafo NÃO staged fica para o CI (modo completo); a régua da casa lê o DISCO, e o filtro lê o índice, então
#   `git add -p` seguido de edição julga conteúdos diferentes nos dois passos; o endurecimento foi medido no corpus
#   do core (0 pontas quebradas em 299 grafos), não nos adotantes, que o recebem no próximo update. O `--corpus` também faz
#   o leitor contar o REFUTES que CHEGA por external_edges (de outro grafo sobre nó local), e a escalada da casa o torna
#   HARD; no pre-commit, o grafo staged que declara esse REFUTES mantém o `--corpus`. Com rc 1 do filtro e grafo com o
#   disco diferente do índice NUM GRAFO QUE PESA (staged, que cita um staged ou que um staged cita), sai HARD
#   STAGED-DISCO-DIVERGE: no rc 1 o verde do disco não vale pelo índice. No rc 0 a divergência fica no limite do
#   `git add -p` acima.
#
# Uso : bash .claude/validation/kg-radar-integrity.sh [<repo_root>] [--format tsv] [--staged]
# TSV : sev<TAB>tag<TAB>path<TAB>msg   (mesmo contrato dos irmãos: 29, 42, 45, 49)
# Exit: 0 = sem HARD · 1 = HARD presente · 2 = erro de uso
set -uo pipefail

# Predicado de FIXTURE — caminho ABSOLUTO resolvido ANTES de qualquer `cd`, e ausência é FAIL-CLOSED.
# (A 1ª ligação usava `$(dirname "${BASH_SOURCE[0]}")` no ponto de uso e morria depois de um `cd`:
#  o erro era engolido por `|| true` e o script dizia "nenhum grafo" — verde por vacuidade. 2026-09-05.)
_KFP="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/kg-fixture-paths.sh"
[ -f "${_KFP}" ] || { echo "ERRO: predicado de fixture ausente (${_KFP}) — sem ele a varredura de grafos ficaria VAZIA e verde por vacuidade." >&2; exit 2; }

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FMT=human
STAGED=0
while [ $# -gt 0 ]; do
  case "$1" in
    --format) FMT="${2:-human}"; shift ;;
    --staged) STAGED=1 ;;
    -*)       printf 'uso: %s [<repo_root>] [--format tsv] [--staged]\n' "$0" >&2; exit 2 ;;
    *)        [ -d "$1" ] && REPO_ROOT="$(cd "$1" && pwd)" ;;
  esac
  shift
done

RADAR="${REPO_ROOT}/.claude/validation/kg-radar.sh"

emit() { # $1=sev $2=tag $3=path $4=msg
  if [ "${FMT}" = "tsv" ]; then printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4"
  elif [ "$1" = "HARD" ]; then  printf 'VIOLATION: %s: [kg-integridade/%s] %s\n' "$3" "$2" "$4"
  else                          printf 'SOFT: %s: [kg-integridade/%s] %s\n' "$3" "$2" "$4"; fi
}

cd "${REPO_ROOT}" || exit 2

# Sem o radar não há o que delegar — no-op gracioso (contrato dos irmãos: helper ausente não
# inventa veredito). Declarar que não sabe é o comportamento correto.
[ -f "${RADAR}" ] || exit 0

hard=0; total=0; proposta=0; fora=0

# ══ INTEGRIDADE CONSUMIDA DO CONTRATO (D_RADAR_CONSOME_INTEGRIDADE_DO_CONTRATO_1023) ══════════════
# A forma e a integridade do grafo são do contrato KG-SSOT; este gate não as reimplementa quando o
# leitor de referência está vendorizado. UMA chamada do `kg_validate.py --format json` sobre o corpus
# inteiro (medido em 2026-10-23: 187 grafos em ~9 s, contra ~75 s do laço de um radar por grafo) e o
# veredito sai dos CÓDIGOS, nunca da prosa. Mapa medido, defeito a defeito, contra o radar:
#   · DUPLICADAS (vêm do contrato, MUST): id repetido, chave repetida, aresta solta (from/to/trigger),
#     ponta local de external_edges, ponta EXTERNA (com --corpus, desde 2026-12-11), nó órfão, edge_type, node_type, plane, layer, status, impact,
#     confidence, alfabeto do id;
#   · MAIS RÍGIDA NA CASA (catraca: nada afrouxa): REFUTES sobre alvo pendente é SHOULD no contrato
#     (integrity.refutes-unreconciled) e HARD aqui — escalada;
#   · MAIS FROUXA NA CASA, de propósito: `on:` legado e `valid_from` inteiro são MUST no contrato e só
#     AVISO aqui (os adotantes carregam o passivo) — viram SOFT, nunca HARD;
#   · DA CASA, sem par no contrato: o MODO PROPOSTA (grau 0 e referência para fora relaxados num
#     fragmento) — aplicado aqui por cima dos códigos.
# Arquivo que o contrato não PARSEIA (parse.*) não foi julgado no resto: vai para o radar próprio.
# Sem o leitor (plugin sem vendor, python3 ausente, rc fora de 0/1 ou JSON ilegível), o laço antigo
# de um radar por grafo segue inteiro — a mesma régua de antes, declarada, nunca verde por ausência.
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../utils/kg/kgssot-tools.sh" 2>/dev/null || kgssot_tools_dir() { return 1; }  # resolver único (sem ele: o caminho de hoje)
_KGT="$(kgssot_tools_dir "${REPO_ROOT}")" || _KGT="${REPO_ROOT}/vendor/kg-ssot/tools"
VAL="${ONION_KG_INTEGRITY_VALIDATOR:-${_KGT}/kg_validate.py}"
GRAPHS="$(git ls-files '*.kg.yaml' | bash "${_KFP}" --filter)"
CORPUS_ARGS=(--corpus "${REPO_ROOT}")

# ══ MODO --staged (pre-commit): kg_gate --staged para a ponta externa, a régua da casa só nos staged ══════════════
if [ "${STAGED}" = 1 ]; then
  _sfail=""; _sfull=""; _sdisk=""
  _kge="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../utils/kg/kg-gate-excludes.sh"
  if [ ! -f "${_KGT}/kg_gate.py" ]; then _sfail="kg_gate.py ausente em ${_KGT}"
  elif [ ! -f "${_kge}" ]; then _sfail="lista de --exclude ausente (${_kge})"
  elif ! command -v python3 >/dev/null 2>&1; then _sfail="python3 ausente"
  else
    # shellcheck source=/dev/null
    . "${_kge}"
    _sx=(); for _e in "${KG_GATE_EXCLUDES[@]}"; do _sx+=(--exclude "${_e}"); done
    _sout="$(mktemp)"
    _grc=0
    python3 -I "${_KGT}/kg_gate.py" --staged "${_sx[@]}" >"${_sout}" 2>"${_sout}.err" || _grc=$?
    case "${_grc}" in
      0) : ;;
      1) _sfull="o filtro kg_gate.py --staged acusou o índice (rc 1: ponta externa, MUST do contrato ou carimbo do vendor); a régua da casa julgou o corpus inteiro, com a ponta externa (detalhe do filtro: python3 -I ${_KGT#"${REPO_ROOT}"/}/kg_gate.py --staged ${_sx[*]})"
         # O DISCO NÃO DESMENTE O ÍNDICE (passada adversarial do SAC-1094): a régua da casa lê o disco; se o filtro acusou
         # o índice e há grafo com o disco diferente do índice, o verde dela seria do disco, não do que entra no commit.
         # Só pesa o grafo que entra no veredito: um staged, um que cita (no índice) um staged, ou um que um staged
         # cita. WIP alheio em outro grafo não trava o commit (2ª passada adversarial: falso vermelho medido).
         _sdirty=""
         # --no-renames: o rename conta o caminho antigo como removido (o dependente cita o antigo), como no kg_gate.
         _sst="$(git diff --cached --name-only --no-renames -- '*.kg.yaml' 2>/dev/null)"
         _sblob="$(for _p in ${_sst}; do git show ":${_p}" 2>/dev/null; done)"
         for _f in $(git diff --name-only -- '*.kg.yaml' 2>/dev/null | bash "${_KFP}" --filter); do
           if grep -qxF -- "${_f}" <<< "${_sst}" || grep -qF -- "${_f}" <<< "${_sblob}" \
              || ( for _p in ${_sst}; do git grep --cached -q -F -e "${_p}" -- "${_f}" 2>/dev/null && exit 0; done; exit 1 ); then
             _sdirty+="${_f} "
           fi
         done
         [ -n "${_sdirty}" ] && _sdisk="o filtro kg_gate.py --staged acusou o índice (rc 1) e estes grafos têm o disco diferente do índice: ${_sdirty}— a régua da casa leria o disco, não o que entra no commit; faça o stage (git add) ou reverta o índice e commite de novo" ;;
      *) _sfail="kg_gate.py --staged saiu rc ${_grc} (vendor anterior à 4.70 ou entrada quebrada): $(cat "${_sout}" "${_sout}.err" | tr '\t\n' '  ' | cut -c1-200)" ;;
    esac
    rm -f "${_sout}" "${_sout}.err"
  fi
  if [ -n "${_sfull}" ]; then
    emit SOFT STAGED-RECONFERIDO "." "${_sfull}"
    [ -n "${_sdisk}" ] && { emit HARD STAGED-DISCO-DIVERGE "." "${_sdisk}"; hard=$(( hard + 1 )); }
  elif [ -z "${_sfail}" ]; then
    GRAPHS="$(git diff --cached --name-only --diff-filter=ACMR -- '*.kg.yaml' | bash "${_KFP}" --filter)"
    # O REFUTES QUE CHEGA por external_edges (de outro grafo sobre nó local) só se conta com --corpus, e a casa o escala a
    # HARD: um grafo staged que o declara mantém o --corpus (custo medido: ~6 s); os demais julgam sem ele (~0,3 s).
    _keep_corpus=0
    # Aproximação POR CIMA (2ª passada: o awk por bloco perdia a forma inline, a chave entre aspas e o espaço antes dos
    # dois-pontos): qualquer REFUTES no blob staged mantém o --corpus. Custa os ~6 s só a quem tem REFUTES.
    for _g in ${GRAPHS}; do
      # git grep no índice, NUNCA `git show | grep -q`: sob pipefail o grep -q fecha o pipe cedo, o git show morre de
      # SIGPIPE (141) e o pipeline vale «não casou» em blob grande (3ª passada: verde falso medido a 292 KB).
      if git grep --cached -q -F -e 'REFUTES' -- "${_g}" 2>/dev/null; then _keep_corpus=1; break; fi
    done
    [ "${_keep_corpus}" = 1 ] || CORPUS_ARGS=()
  else
    emit SOFT STAGED-INDISPONIVEL "." "o modo --staged não pôde julgar (${_sfail}); a REGRA 52 (Todo .kg.yaml do repo passa no radar de INTEGRIDADE) rodou no corpus inteiro, com a ponta externa"
  fi
fi
CONTRACT_TSV=""
if [ -n "${GRAPHS}" ] && [ -f "${VAL}" ] && command -v python3 >/dev/null 2>&1; then
  _ct="$(mktemp -d)"; trap 'rm -rf "${_ct}"' EXIT
  _vrc=0
  # shellcheck disable=SC2086
  python3 -I -B "${VAL}" --format json "${CORPUS_ARGS[@]}" -- ${GRAPHS} >"${_ct}/v.json" 2>"${_ct}/v.err" || _vrc=$?
  if [ "${_vrc}" -eq 0 ] || [ "${_vrc}" -eq 1 ]; then
    _trc=0
    python3 -I -B - "${_ct}/v.json" "${_ct}/out.tsv" <<'PY' || _trc=$?
import json, re, sys
src, out = sys.argv[1], sys.argv[2]
HARD_MUST = {
    "integrity.duplicate-id", "parse.duplicate-key", "integrity.dangling-from", "integrity.dangling-to",
    "integrity.dangling-trigger", "integrity.dangling-external-local", "integrity.orphan-node",
    "form.enum.edge.edge_type", "form.enum.top.external_edges.edge_type", "form.enum.node.node_type",
    "form.enum.node.plane", "form.enum.node.layer", "form.enum.node.status", "form.range.node.impact",
    "form.range.node.confidence", "form.pattern.node.id", "form.pattern.edge.from", "form.pattern.edge.to",
    "integrity.dangling-external",
}
RELAXABLE = {"integrity.orphan-node", "integrity.dangling-from", "integrity.dangling-to",
             "integrity.dangling-trigger", "integrity.dangling-external-local", "integrity.dangling-external"}
ESCALATE = {"integrity.refutes-unreconciled"}
SOFT_MAP = {"yaml.forbidden-key-on": "ON-LEGADO", "form.type.node.valid_from": "VALID-FROM-INTEIRO"}
rep = json.load(open(src, encoding="utf-8"))
if not isinstance(rep, dict) or rep.get("schema_version") != "kg-ssot.verdict/1":
    sys.exit(3)
clean = lambda v: str(v).replace("\t", " ").replace("\n", " ")
rows = []
for r in rep["results"]:
    path = r["source"]
    occ = r.get("occurrences", [])
    if r.get("truncated"):
        rows.append(("RADAR", path, "veredito truncado"))
        continue
    if any(str(o.get("code", "")).startswith("parse.") and o.get("code") != "parse.duplicate-key" for o in occ):
        rows.append(("RADAR", path, "o contrato não parseou o arquivo"))
        continue
    text = open(path, encoding="utf-8").read()
    proposal = path.endswith(".proposal.kg.yaml") or re.search(r"(?m)^  target:[ \t]*\S", text) is not None
    hard, relaxed, soft = [], 0, {}
    for o in occ:
        code, lvl = str(o.get("code", "")), o.get("level")
        if code in SOFT_MAP:
            soft[SOFT_MAP[code]] = soft.get(SOFT_MAP[code], 0) + 1
        elif (lvl == "MUST" and code in HARD_MUST) or code in ESCALATE:
            if proposal and code in RELAXABLE:
                relaxed += 1
            else:
                hard.append("%s (%s)" % (code, clean(o.get("place", o.get("path", "")))))
    if hard:
        rows.append(("HARD", path, "; ".join(hard[:2]) + (" …+%d" % (len(hard) - 2) if len(hard) > 2 else "")))
    elif proposal:
        rows.append(("PROPOSTA", path, "%d referência(s) de grafo fechado relaxada(s) pelo contrato" % relaxed))
    else:
        rows.append(("OK", path, ""))
    for tag, n in soft.items():
        rows.append((tag, path, str(n)))
with open(out, "w", encoding="utf-8") as fh:
    fh.write("".join("\t".join(x) + "\n" for x in rows))
PY
    [ "${_trc}" -eq 0 ] && [ -f "${_ct}/out.tsv" ] && CONTRACT_TSV="${_ct}/out.tsv"
  fi
fi

if [ -n "${CONTRACT_TSV}" ]; then
  RADAR_LIST=""
  while IFS=$'\t' read -r kind g msg; do
    [ -n "${kind}" ] || continue
    case "${kind}" in
      OK) total=$(( total + 1 )) ;;
      HARD)
        total=$(( total + 1 ))
        emit HARD CONTRADICAO "${g}" "grafo REPROVA na integridade do contrato KG-SSOT — reconcilie antes de seguir: ${msg} (detalhe: python3 -I -B ${VAL#"${REPO_ROOT}"/} ${g})"
        hard=$(( hard + 1 )) ;;
      PROPOSTA)
        total=$(( total + 1 )); proposta=$(( proposta + 1 ))
        case "${g}" in *docs/evolution/kg-inbox/*) continue ;; esac
        fora=$(( fora + 1 ))
        emit SOFT MODO-PROPOSTA "${g}" "grafo passou em MODO PROPOSTA — grau 0 e referência para fora do arquivo NÃO foram cobrados aqui (${msg}). Isto é legítimo num fragmento da fila de propostas e SUSPEITO em qualquer outro lugar: o gate do grafo fechado é a SELAGEM" ;;
      VALID-FROM-INTEIRO)
        emit SOFT VALID-FROM-INTEIRO "${g}" "${msg} nó(s) com valid_from inteiro sem aspas (ex.: valid_from: 2026) — leitor YAML tipado lê NÚMERO, não data parcial; escreva \"2026\"" ;;
      ON-LEGADO)
        emit SOFT ON-LEGADO "${g}" "${msg} aresta(s) TRANSITIONS com a chave on: (legado) — YAML 1.1 lê on como booleano e o evento parece órfão para leitor tipado; renomeie para trigger:" ;;
      RADAR) RADAR_LIST="${RADAR_LIST}${g}"$'\n' ;;
    esac
  done < "${CONTRACT_TSV}"
  GRAPHS="${RADAR_LIST}"
  [ "${FMT}" != "tsv" ] && printf '  [kg-integridade] integridade lida do contrato KG-SSOT (%s)\n' "$(basename "$(dirname "$(dirname "${VAL}")")")"
else
  [ "${FMT}" != "tsv" ] && [ -n "${GRAPHS}" ] && printf '  [kg-integridade] leitor do contrato indisponível (%s): integridade pelo radar próprio, grafo a grafo\n' "${VAL}"
fi

_rerr="$(mktemp)"
while IFS= read -r g; do
  [ -n "${g}" ] || continue
  total=$(( total + 1 ))
  # A saída do radar é para o humano; aqui só o EXIT decide. Capturamos a linha da contradição
  # para a mensagem ser acionável (num grafo grande, "o arquivo tem problema" é inacionável).
  # stderr à parte: o motivo do rc 2 sai por ali, e um aviso não toma o lugar dele nem o da contradição
  out="$(bash "${RADAR}" "${g}" --integrity 2>"${_rerr}")"
  rc=$?
  if [ "${rc}" -ne 0 ]; then
    detalhe="$(printf '%s\n' "${out}" | grep -E '✗|CONTRADI' | head -2 | tr '\n' ' ' | sed 's/  */ /g')"
    [ -n "${detalhe}" ] || detalhe="$(tail -n 2 "${_rerr}" | tr '\t\n' '  ' | cut -c1-300)"
    emit HARD CONTRADICAO "${g}" \
      "grafo REPROVA no radar de integridade (exit ${rc}) — reconcilie antes de seguir: ${detalhe:-<sem detalhe; rode: bash .claude/validation/kg-radar.sh ${g} --integrity>}"
    hard=$(( hard + 1 ))
  elif grep -q 'MODO PROPOSTA' <<< "${out}"; then
    # ⚠️ RELAXAMENTO NÃO PODE DESAPARECER AQUI. Achado adversarial 2026-09-11: o `kg-radar.sh`
    #    declara no código que o MODO PROPOSTA "nunca é silencioso" — e era, exatamente neste
    #    gate, que é o único que roda por CADÊNCIA. Como o modo sai rc=0, o `out` era descartado
    #    e este laço imprimia "sem contradicao estrutural em nenhum grafo do repo" sobre um
    #    grafo com duas cobranças DESLIGADAS por auto-declaração do próprio arquivo.
    #    É o ✅ inventado que esta onda persegue, uma camada acima — e num gate de cadência ele
    #    dura até alguém desconfiar, que é a definição de invisível.
    proposta=$(( proposta + 1 ))
    # ESCOPO: dentro da fila de propostas o relaxamento É o contrato documentado, e avisar a cada
    # rodada é ruído que treina a pessoa a ignorar o aviso — o oposto do que esta cura quer. Lá o
    # grafo é CONTADO (o resumo abaixo o mostra) mas não gera linha. FORA da fila, cada um é
    # nomeado: é ali que o relaxamento não deveria estar acontecendo.
    case "${g}" in
      *docs/evolution/kg-inbox/*) continue ;;
    esac
    fora=$(( fora + 1 ))
    emit SOFT MODO-PROPOSTA "${g}" \
      "grafo passou em MODO PROPOSTA — grau 0 e referência para fora do arquivo NÃO foram cobrados aqui ($(sed -n 's/^[[:space:]]*ℹ[[:space:]]*\(relaxado pelo MODO PROPOSTA.*\)/\1/p' <<< "${out}" | head -1 || true)). Isto é legítimo num fragmento da fila de propostas e SUSPEITO em qualquer outro lugar: o gate do grafo fechado é a SELAGEM"
  fi
  # `valid_from` inteiro nu: o radar só AVISA (os adotantes carregam passivo); aqui o aviso vira
  # SOFT para não morrer na saída humana de um modo que o lint descarta. Um SOFT por grafo, contado.
  vfi="$(grep -c 'VALID-FROM-INTEIRO' <<< "${out}" || true)"
  if [ "${vfi:-0}" -gt 0 ]; then
    emit SOFT VALID-FROM-INTEIRO "${g}" \
      "${vfi} nó(s) com valid_from inteiro sem aspas (ex.: valid_from: 2026) — leitor YAML tipado lê NÚMERO, não data parcial; escreva \"2026\""
  fi
  # `on:` legado como gatilho de TRANSITIONS: o radar lê e avisa; aqui vira SOFT nomeando o arquivo.
  onl="$(grep -c 'ON-LEGADO' <<< "${out}" || true)"
  if [ "${onl:-0}" -gt 0 ]; then
    emit SOFT ON-LEGADO "${g}" \
      "${onl} aresta(s) TRANSITIONS com a chave on: (legado) — YAML 1.1 lê on como booleano e o evento parece órfão para leitor tipado; renomeie para trigger:"
  fi
# ⚠️ A isenção de FIXTURE vem do predicado ÚNICO kg-fixture-paths.sh (2026-09-05): antes cada
#    consumidor repetia `grep -v '/fixtures/'` e o `__fixtures__/` do Vitest ESCAPAVA — 5 grafos
#    deliberadamente inválidos de um adotante viraram 5 HARD no dia 1 da adoção dele.
done <<< "${GRAPHS}"
rm -f "${_rerr}"

if [ "${FMT}" != "tsv" ]; then
  printf '  [kg-integridade] grafos verificados: %s · reprovando: %s\n' "${total}" "${hard}"
  if [ "${proposta}" -gt 0 ]; then
    printf '  [kg-integridade] %s grafo(s) em MODO PROPOSTA (%s fora da fila kg-inbox) — cobranças de grafo FECHADO relaxadas ali.\n' "${proposta}" "${fora}"
  fi
  if [ "${hard}" -eq 0 ]; then
    if [ "${proposta}" -gt 0 ]; then
      # O resumo NAO pode dizer "nenhum" quando houve relaxamento: seria a mesma frase para dois
      # fatos diferentes, e quem le o gate por cadencia so ve a frase.
      printf '  [kg-integridade] sem contradicao estrutural nos grafos COBRADOS (ver os em MODO PROPOSTA acima).\n'
    else
      printf '  [kg-integridade] sem contradicao estrutural em nenhum grafo do repo.\n'
    fi
  fi
fi

[ "${hard}" -eq 0 ]
