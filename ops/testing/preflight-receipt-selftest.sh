#!/usr/bin/env bash
# =============================================================================
# preflight-receipt-selftest.sh — a bancada do recibo do pré-voo (KG-36)
#
# O preflight-run.sh e o preflight-receipt.sh são os REAIS, num repo de mentira com uma bancada de mentira (3 famílias),
# que responde --list, --report e --dry-run. Cada caso parte de um recibo BOM, emitido de verdade, e muda uma coisa só.
# Os casos que alteram o JSON refazem o hash dele (reseal): sem isso, toda recusa viria do hash, e nenhuma outra
# guarda seria exercida.
#
# USO  : preflight-receipt-selftest.sh [--only <caso,caso>] [--receipt <arquivo>] [--runner <arquivo>]
#        preflight-receipt-selftest.sh --mutants     reverte uma guarda por vez e exige que o caso dela reprove
# SAÍDA: «  ✓ …» / «  ✗ …» por caso; última linha «selftest: N ok · M falha(s)»; rc 0 ou 1.
# =============================================================================
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; ROOT="$(cd "${HERE}/../.." && pwd)"
RECEIPT="${HERE}/preflight-receipt.sh"; RUNNER="${HERE}/preflight-run.sh"; ONLY=""; MUTANTS=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --only) ONLY="$2"; shift 2 ;;
    --receipt) RECEIPT="$2"; shift 2 ;;
    --runner) RUNNER="$2"; shift 2 ;;
    --mutants) MUTANTS=1; shift ;;
    *) echo "uso: ver o cabeçalho" >&2; exit 2 ;;
  esac
done
N_OK=0; N_BAD=0
ok()  { N_OK=$((N_OK + 1)); printf '  ✓ %s\n' "$1"; }
bad() { N_BAD=$((N_BAD + 1)); printf '  ✗ %s: %s\n' "$1" "$(tr '\n' '|' <<< "${2:-}" | cut -c1-400)"; }
finish() { printf 'selftest: %s ok · %s falha(s)\n' "${N_OK}" "${N_BAD}"; [ "${N_BAD}" = 0 ]; exit $?; }
W="$(mktemp -d)"; trap 'rm -rf "${W}"' EXIT
unset ONION_IN_PREFLIGHT ONION_SELFTEST_FULL ONION_LOAD_LEASE_HELD GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 XDG_STATE_HOME="${W}/state" LC_ALL=C.UTF-8

# ── mutantes ────────────────────────────────────────────────────────────────────────────────────────────────────
# arquivo<TAB>trecho (tem de aparecer 1 vez)<TAB>troca<TAB>caso que tem de reprovar
if [ "${MUTANTS}" = 1 ]; then
  while IFS=$'\t' read -r file from to want; do
    [ -n "${file}" ] || continue
    src="${RECEIPT}"; [ "${file}" = run ] && src="${RUNNER}"
    mkdir -p "${W}/m"; cp "${HERE}/preflight-receipt-skips.tsv" "${W}/m/"
    if ! FROM="${from}" TO="${to}" python3 -I - "${src}" "${W}/m/mut.sh" <<'PY'
import os, sys
s = open(sys.argv[1], encoding="utf-8").read()
a, b = os.environ["FROM"], os.environ["TO"].replace(":\\n", ":\n").replace(")\\n", ")\n")
if s.count(a) != 1 or a == b:
    sys.exit(f"âncora aparece {s.count(a)}×")
open(sys.argv[2], "w", encoding="utf-8").write(s.replace(a, b))
PY
    then bad "mutante (${want})" "não apliquei: ${from:0:80}"; continue; fi
    if [ "${file}" = run ]; then o="$(bash "${BASH_SOURCE[0]}" --only "${want}" --runner "${W}/m/mut.sh" --receipt "${RECEIPT}" 2>&1)"; rc=$?
    else o="$(bash "${BASH_SOURCE[0]}" --only "${want}" --receipt "${W}/m/mut.sh" --runner "${RUNNER}" 2>&1)"; rc=$?; fi
    if [ "${rc}" = 1 ] && grep -q "^  ✗ (${want})" <<< "${o}"; then ok "mutante reprova (${want}): ${from:0:70}"
    else bad "mutante (${want}) SOBREVIVEU (rc ${rc})" "${from:0:80} => ${o}"; fi
  done <<'MUT'
rec	    if rec.get("receipt_sha256") != seal(rec):	    if False:	byte
rec	    if rec["tree"] != tree_of(rec["commit"]):	    if tree_of(rec["commit"]) and False:	arvore
rec	    if rec["rc"] != 0:	    if False:	rc
rec	    if rec["reds"] or rec["total"][1:2] != [0]:	    if False:	vermelho
rec	    if diff or not rec["complete"]:	    if not rec["complete"]:	familia-falta
rec	    if diff or not rec["complete"]:	    if diff:	parcial
rec	    if not summed == rec["total"] == rec["log_total"]:	    if not summed == rec["total"]:	conta-log
rec	    if not summed == rec["total"] == rec["log_total"]:	    if not rec["total"] == rec["log_total"]:	conta-familia
rec	    if len(rec["skips"]) != rec["total"][2]:	    if False:	pulado-sem-nome
rec	    if extra:	    if False:	pulado-fora
rec	    if any(not p.strip() for p in allow):	    if False:	lista-prefixo-vazio
rec	    if not HEX40.fullmatch(rec["commit"]):	    if False:	commit-curto
rec	    return [("recibo aceito", k[1], k[2]) for k in sorted(front, key=lambda k: k[1])]	    return [("recibo aceito", k[1], k[2]) for k in sorted(front, key=lambda k: k[0])[-1:]]	referencia-merge
rec	        if key[1] == commit or git("merge-base", "--is-ancestor", key[1], commit).returncode != 0:	        if key[1] == commit or git("cat-file", "-e", key[1]).returncode != 0:	referencia-irma
rec	        if rec["scripts"].get(p) != blob_sha(rec["commit"], p):	        if False:	script
rec	    if now - end > dt.timedelta(hours=MAX_AGE_H):	    if False:	velho
rec	    if start > end or end > now + dt.timedelta(minutes=FUTURE_MIN):	    if False:	futuro
rec	    if not rec["requested_by"] or not rec["read_by"]:	    if False:	sem-quem-leu
rec	    if rec["state"] != "limpo":	    if False:	sujo-import
rec	        raise Unmeasured(f"não tenho o commit {commit[:12]} aqui: rode git fetch origin {commit}")	        return "0" * 40	commit-ausente
rec	        if cold:	        if False:	queda-intocada
rec	        hit = touched(ref[1], rec["commit"], drops) if drops else set()	        hit = set()	queda-tocada
rec	    if r.returncode != 0 or not m or m[1] == "ALL":	    if m and m[1] == "ALL":\n        return set(fams)\n    if r.returncode != 0 or not m:	queda-mapa-total
rec	    if not refs and a.reference_tsv:	    if False:	referencia-ci
rec	    os.chmod(d, 0o700)	    os.chmod(d, 0o755)	aceito
rec	not rec["complete"] else "1"	not rec["complete"] else "0"	aceito
rec	    if new:	    if False:	novo-recusado
rec	    if b["end"][:10] < rec["end"][:10]:	    if False:	base-velha
rec	    if unmeasured:	    if False:	familia-nao-medida
rec	    if not bases:	    if False:	base-ausente
rec	    if len(rec["reds"]) != rec["total"][1]:	    if False:	vermelho-sem-nome
rec	    if rec["rc"] != (1 if rec["reds"] else 0):	    if (rec["rc"] != 0) != bool(rec["reds"]):	rc-2-vermelho
rec	    fit = [x for x in bases if git("merge-base", "--is-ancestor", mb, x["commit"]).returncode == 0]	    fit = list(bases)	base-anterior-ao-pr
rec	    in_main(b["commit"])	    pass	base-saiu-da-main
rec	    new = list((collections.Counter(rec["reds"]) - collections.Counter(b["reds"])).elements())	    new = [x for x in rec["reds"] if x not in set(b["reds"])]	duplicado
rec	    if more:	    if False:	familia-trocada
rec	r = git("merge-base", "--is-ancestor", commit, "origin/main")	r = git("merge-base", "--is-ancestor", commit, commit)	base-fora-da-main
rec	ok = b["receipt_sha256"] == seal(b) and	ok = True and	base-hash
rec	    elif not fams or set(fams) != set(rec["selected"].split(",")) or set(fams) - want:	    elif False:	pr-familias
rec	    level = "0" if mode == "pr" and not rec["complete"] else "1"	    level = "1"	herdado-aceito
rec	    if not HEX40.fullmatch(a.commit):	    if False:	emit-branch
rec	    if meta.get("head") != a.commit or meta.get("tree") != tree:	    if False:	emit-outro-commit
rec	    if (meta.get("state_start"), meta.get("state_end")) != ("limpo", "limpo"):	    if False:	emit-sujo
rec	        if h != blob_sha(a.commit, p):	        if False:	emit-script
rec	        if not v.strip():	        if False:	emit-sem-quem
rec	    text = re.sub(r"/(home|Users)/[^/\s]+", "~", text)	    text = str(text)	emit-privacidade
run	mark_out="${mark}"; [ -z "${ART}" ] || mark=""	mark_out="${mark}"; true	artefatos-sem-cache
run	  _art_load() { local l m;	  _art_load() { return 0; local l m;	artefatos
run	  sel+=(--report "${ART}/report.tsv");	  sel+=(--timing);	preparo
run	    flock -w 30 9 || exit 1	    true	dois-escritores
run	  [ -z "$(ls -A "${ART}")" ] || {	  true || {	artefatos-recusas
run	  case "${ART}/" in "$(git rev-parse --show-toplevel 2>/dev/null)"/*)	  case "${ART}/" in /nunca/*)	artefatos-recusas
run	  [ -z "$(git ls-files -o --exclude-standard -- . ':(exclude).claude/sessions' 2>/dev/null)" ] || {	  true || {	emit-nao-rastreado
rec	"over": over,	"over": "",	cortadas
rec	*([over] if over else []))	*[])	cortadas
rec	famílias{'; PARCIAL, fora do teto: ' + over if over else ''}, pedido	famílias, pedido	cortadas
rec	cut_list(rec.get("over", ""), "recibo")	cut_list(rec["over"], "recibo")	cortadas-antigo
rec	cut_list(meta.get("over", ""), "meta.tsv")	cut_list(meta["over"], "meta.tsv")	cortadas-antigo
rec	cut_list(rec.get("over", ""), "recibo")	str(rec.get("over", ""))	cortadas-recibo-torto
rec	cut_list(meta.get("over", ""), "meta.tsv")	meta.get("over", "")	cortadas-meta-torto
run	    printf 'over\t%s\n' "${over}"	    true	cortadas
run	"$2 $3 $4${5:+ $5}"	"$2 $3 $4"	cortadas
run	 && "${5-x}" =~ ^[a-z0-9_,]+$ ]]	 ]]	record-green
MUT
  finish
fi

# ── o repo de mentira ───────────────────────────────────────────────────────────────────────────────────────────
R="${W}/repo"; CFG="${W}/cfg"; mkdir -p "${R}/ops/testing" "${R}/.claude/validation" "${CFG}"
cp "${RECEIPT}" "${R}/ops/testing/preflight-receipt.sh"; cp "${RUNNER}" "${R}/ops/testing/preflight-run.sh"
cp "${HERE}/preflight-receipt-skips.tsv" "${R}/ops/testing/"; cp "${ROOT}/.claude/validation/onion-regen-lib.sh" "${R}/.claude/validation/"
printf '#!/bin/bash\n[ ! -f "%s/cut" ] || echo "preflight-families: fora do teto: lenta,cara (2 família(s), 900 s na tabela)" >&2\necho alfa,beta\n' "${CFG}" > "${R}/ops/testing/preflight-families.sh"
# a bancada de mentira: FAMS sai do commit; o arquivo ${CFG}/red a deixa vermelha, e ${CFG}/touched é o mapa do diff
cat > "${R}/.claude/validation/lint-selftest.sh" <<EOF
#!/bin/bash
FAMS="alfa beta fixtures"
CFG="${CFG}"
EOF
cat >> "${R}/.claude/validation/lint-selftest.sh" <<'EOF'
rep=""; sel=""
while [ $# -gt 0 ]; do case "$1" in
  --list) printf '%s\n' ${FAMS}; exit 0 ;;
  --dry-run) echo "faixa: alfa citada na prosa"; echo "#ONION_SELFTEST_SELECTION covered=$(cat "${CFG}/touched" 2>/dev/null)"; exit 0 ;;
  --report) rep="$2"; shift ;; --families) sel="${2//,/ }"; shift ;; esac; shift; done
echo rodou >> "${CFG}/ran"; bad=0; [ -f "${CFG}/red" ] && bad=1
p=0; { printf 'familia\tpass\tfail\tskip\tsegundos\n'
for f in ${sel:-${FAMS}}; do
  if [ "$f" = fixtures ]; then printf 'fixtures\t3\t0\t0\t1\nfixtures\t2\t0\t0\t1\n'; p=$((p+5))
  elif [ "$f" = beta ]; then printf 'beta\t%s\t%s\t1\t1\n' "$((4-bad))" "$bad"; p=$((p+4-bad))
  else printf '%s\t4\t0\t0\t1\n' "$f"; p=$((p+4)); fi; done
[ "$bad" = 0 ] || printf 'FAIL\tbeta: (x) caso vermelho em /home/fulano/x\n'
printf 'SKIP\timage-bridge: pwsh ausente, em /home/fulano/repo\nTOTAL\t%s\t%s\t1\t2\n' "$p" "$bad"; } > "${W_TSV:-${rep:-/dev/null}}"
printf '  Passaram : %s\n  Pularam  : 1   (x)\n  Falharam : %s\n' "$p" "$bad"; exit "$bad"
EOF
g() { git -C "${R}" -c user.name=t -c user.email=t@t "$@"; }
g init -q -b main && g add -A && g commit -qm base && g update-ref refs/remotes/origin/main HEAD
C1="$(g rev-parse HEAD)"; MARK="${R}/.git/onion-preflight-ok"
pf()   { ( cd "${R}" && ONION_SELFTEST_FULL="${FULL:-1}" bash ops/testing/preflight-run.sh "$@" 2>&1 ); }
rcpt() { ( cd "${R}" && bash ops/testing/preflight-receipt.sh "$@" 2>&1 ); }
em()   { rcpt emit "$1" --artifacts "$2" --requested-by core --read-by core --machine notebook --out "$3"; }
fresh() { rm -rf "${XDG_STATE_HOME}" "${MARK}"; }
pf --artifacts "${W}/a1" > "${W}/a1.txt" || { bad "(preparo)" "o pré-voo de mentira falhou: $(cat "${W}/a1.txt")"; finish; }
em "${C1}" "${W}/a1" "${W}/good.json" > "${W}/e1.txt" || { bad "(preparo)" "não emiti o recibo bom: $(cat "${W}/e1.txt")"; finish; }

# reseal <destino> <expressão python sobre r> — muda o recibo bom e refaz o hash, com a função do próprio script
reseal() {
  python3 -I - "${SRC:-${W}/good.json}" "$1" "$2" <<'PY'
import datetime as dt, hashlib, json, sys
r = json.load(open(sys.argv[1], encoding="utf-8"))
now = dt.datetime.now(dt.timezone.utc); at = lambda h: (now + dt.timedelta(hours=h)).strftime("%Y-%m-%dT%H:%M:%SZ")
exec(sys.argv[3])
r.pop("receipt_sha256")
r["receipt_sha256"] = hashlib.sha256(json.dumps(r, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
json.dump(r, open(sys.argv[2], "w", encoding="utf-8"), ensure_ascii=False)
PY
}
on() { [ -z "${ONLY}" ] || [[ ",${ONLY}," == *",$1,"* ]]; }
# refuse <caso> <rc> <trecho da causa> <descrição> [args do import] — recusa com a causa E sem carimbo nem recibo guardado
refuse() {
  local o rc; fresh; o="$(rcpt import "${W}/x.json" "${@:5}")"; rc=$?
  if [ "${rc}" = "$2" ] && grep -qF -- "$3" <<< "${o}" && [ ! -e "${MARK}" ] && [ -z "$(ls -A "${XDG_STATE_HOME}/onion/preflight-receipts" 2>/dev/null)" ]; then ok "($1) $4"
  else bad "($1) $4" "rc=${rc} (quero $2) carimbo=$([ -e "${MARK}" ] && echo sim || echo não): ${o}"; fi
}
edit() { on "$1" || return 0; reseal "${W}/x.json" "$5"; refuse "$1" "$2" "$3" "$4" "${@:6}"; }

# ── o caminho bom ──
if on aceito; then
  fresh; o="$(rcpt import "${W}/good.json")"; rc=$?; s="$(ls "${XDG_STATE_HOME}/onion/preflight-receipts"/*.json 2>/dev/null)"
  if [ "${rc}" = 0 ] && [ "$(cat "${MARK}" 2>/dev/null)" = "$(g rev-parse 'HEAD^{tree}') 1 alfa,beta" ] && [ "$(stat -c %a "${s}")" = 600 ] \
     && [ "$(stat -c %a "$(dirname "${s}")")" = 700 ] && grep -q 'sem referência' <<< "${o}" && ( cd "${R}" && bash ops/testing/preflight-run.sh --stamped HEAD ) >/dev/null 2>&1; then
    ok "(aceito) recibo bom: carimba a árvore como completa, guarda 600 em pasta 700, diz a referência, e o --stamped o lê"
  else bad "(aceito)" "rc=${rc} mark=$(cat "${MARK}" 2>&1) ${o}"; fi
fi
# ── o import recusa ──
if on byte; then sed 's/"machine": "notebook"/"machine": "notebooK"/' "${W}/good.json" > "${W}/x.json"; refuse byte 1 "o hash dele não bate" "um byte trocado"; fi
if on cortado; then head -c 400 "${W}/good.json" > "${W}/x.json"; refuse cortado 1 "não é JSON" "recibo cortado"; fi
edit arvore 1 "a árvore do recibo não é a do commit" "árvore de outro commit" 'r["tree"] = "1" * 40'
edit commit-curto 1 "não é um sha inteiro" "commit que não é o sha inteiro (HEAD)" 'r["commit"] = "HEAD"'
if on lista-prefixo-vazio; then
  cp "${R}/ops/testing/preflight-receipt-skips.tsv" "${W}/skips.bak"; printf '\tqualquer pulado\n' >> "${R}/ops/testing/preflight-receipt-skips.tsv"
  cp "${W}/good.json" "${W}/x.json"; refuse lista-prefixo-vazio 2 "prefixo vazio" "linha da lista de pulados com prefixo vazio ⇒ não medi"
  cp "${W}/skips.bak" "${R}/ops/testing/preflight-receipt-skips.tsv"
fi
edit commit-ausente 2 "não tenho o commit" "commit que não existe aqui" 'r["commit"] = "2" * 40'
edit rc 1 "a bancada saiu rc 1" "rc diferente de 0" 'r["rc"] = 1'
edit vermelho 1 "há vermelho" "vermelho com 3 repetições verdes registradas não salva" 'r["reds"] = ["beta: (x)"]; r["red_repeats"] = [{"families": ["beta"], "total": [4, 0, 0]}] * 3'
edit familia-falta 1 "não é a completa do commit: 3 famílias esperadas, 2 no recibo; diferença: fixtures" "família do commit que o recibo não tem" 'n = r["families"].pop("fixtures"); r["total"][0] -= n[0]; r["log_total"][0] -= n[0]'
edit familia-sobra 1 "diferença: gama" "família que o commit não tem" 'r["families"]["gama"] = [0, 0, 0]'
edit parcial 1 "não é a completa do commit" "rodada que não pediu a completa" 'r["complete"] = False'
edit conta-log 1 "a conta não fecha" "o sumário do log difere do TOTAL" 'r["log_total"][0] += 1'
edit conta-familia 1 "a conta não fecha" "a soma das famílias difere do TOTAL" 'r["families"]["alfa"][0] += 1'
edit pulado-sem-nome 1 "nomeados" "pulado na conta sem nome" 'r["skips"] = []'
edit pulado-fora 1 "pulado fora da lista aceita" "pulado que a lista não aceita" 'r["skips"] = ["node ausente: nada medido"]'
edit script 1 "não é o do commit" "bancada da rodada diferente da do commit" 'r["scripts"][".claude/validation/lint-selftest.sh"] = "0" * 64'
edit velho 1 "recibo velho" "recibo com mais de 24 h" 'r["start"], r["end"] = at(-26), at(-25)'
edit futuro 1 "datas impossíveis" "recibo do futuro" 'r["end"] = at(2)'
edit sem-quem-leu 1 "quem pediu ou quem leu" "sem quem leu o commit" 'r["read_by"] = ""'
edit sujo-import 1 "o disco não era o commit" "disco sujo declarado" 'r["state"] = "sujo"'
edit tipo 1 "campo ausente ou do tipo errado: families" "campo do tipo errado" 'r["families"] = []'
edit esquema 1 "esquema desconhecido" "esquema de outra versão" 'r["schema"] = "onion-preflight-receipt/2"'
# ── a referência ──
printf 'familia\tpass\tfail\tskip\tsegundos\nalfa\t9\t0\t0\t1\nbeta\t4\t0\t1\t1\nTOTAL\t13\t0\t1\t2\n' > "${W}/ci.tsv"
if on referencia-ci; then
  rm -f "${CFG}/touched"; cp "${W}/good.json" "${W}/x.json"
  refuse referencia-ci 2 "CI da main" "sem recibo anterior, a queda contra o CI da main é «não medi»" --reference-tsv "${W}/ci.tsv" --reference-commit "${C1}"
fi
if on queda-intocada || on queda-tocada || on queda-mapa-total || on referencia-recibo || on referencia-irma || on referencia-merge; then
  # a referência é o recibo aceito do ANCESTRAL: o de C1 (o bom), com alfa trocado, julga o recibo de C2. C2 é um MERGE de
  # C1 com P2, uma raiz paralela: os dois pais são ancestrais, e nenhum é ancestral do outro
  P2="$(g commit-tree "${C1}^{tree}" -m p2)"; C2="$(g commit-tree "${C1}^{tree}" -p "${C1}" -p "${P2}" -m dois)"; g reset -q --hard "${C2}"; pf --artifacts "${W}/a2" >/dev/null; em "${C2}" "${W}/a2" "${W}/r2.json" >/dev/null 2>&1
  prev() { fresh; rcpt import "${W}/good.json" >/dev/null; python3 -I - "${XDG_STATE_HOME}/onion/preflight-receipts" "$1" <<'PY'
import glob, json, sys
p = glob.glob(sys.argv[1] + "/*.json")[0]; d = json.load(open(p)); d["receipt"]["families"]["alfa"][0] = int(sys.argv[2]); json.dump(d, open(p, "w"))
PY
    rm -f "${MARK}"; }
  if on referencia-recibo; then prev 4; o="$(rcpt import "${W}/r2.json")"; rc=$?
    if [ "${rc}" = 0 ] && grep -q "referência: recibo aceito ${C1:0:12}" <<< "${o}"; then ok "(referencia-recibo) o recibo aceito do ancestral vale como referência"; else bad "(referencia-recibo)" "rc=${rc} ${o}"; fi; fi
  if on referencia-irma; then rm -f "${CFG}/touched"; prev 6
    # uma IRMÃ (C3, filha de C1 como C2) com recibo guardado mais novo e alfa 4 não pode virar a régua e esconder a queda 6→4
    C3="$(g commit-tree "${C1}^{tree}" -p "${C1}" -m tres)"
    python3 -I - "${XDG_STATE_HOME}/onion/preflight-receipts" "${C3}" <<'PY'
import glob, json, sys
d = json.load(open(glob.glob(sys.argv[1] + "/*.json")[0])); d["receipt"]["commit"] = sys.argv[2]
d["receipt"]["families"]["alfa"][0] = 4; d["receipt"]["end"] = "2999-01-01T00:00:00Z"
json.dump(d, open(sys.argv[1] + "/" + sys.argv[2] + "-irma.json", "w"))
PY
    o="$(rcpt import "${W}/r2.json")"; rc=$?
    if [ "${rc}" = 2 ] && grep -q 'perdeu casos.*alfa 6→4' <<< "${o}" && [ ! -e "${MARK}" ]; then ok "(referencia-irma) recibo de irmã mais novo não vira referência: a queda contra o ancestral segue rc 2"; else bad "(referencia-irma)" "rc=${rc} ${o}"; fi; fi
  if on referencia-merge; then rm -f "${CFG}/touched"; prev 6
    # o outro pai (P2) com recibo guardado mais novo e alfa 4 não pode virar a régua sozinho: a queda contra C1 segue valendo
    python3 -I - "${XDG_STATE_HOME}/onion/preflight-receipts" "${P2}" <<'PY'
import glob, json, sys
d = json.load(open(glob.glob(sys.argv[1] + "/*.json")[0])); d["receipt"]["commit"] = sys.argv[2]
d["receipt"]["families"]["alfa"][0] = 4; d["receipt"]["end"] = "2999-01-01T00:00:00Z"
json.dump(d, open(sys.argv[1] + "/" + sys.argv[2] + "-pai.json", "w"))
PY
    o="$(rcpt import "${W}/r2.json")"; rc=$?
    if [ "${rc}" = 2 ] && grep -q "perdeu casos.*desde recibo aceito ${C1:0:12}.*alfa 6→4" <<< "${o}" && [ ! -e "${MARK}" ]; then ok "(referencia-merge) os dois pais de um merge valem: o pai mais novo não esconde a queda contra o outro"; else bad "(referencia-merge)" "rc=${rc} ${o}"; fi; fi
  if on queda-intocada; then rm -f "${CFG}/touched"; prev 6; o="$(rcpt import "${W}/r2.json")"; rc=$?
    if [ "${rc}" = 2 ] && grep -q 'perdeu casos.*alfa 6→4' <<< "${o}" && [ ! -e "${MARK}" ]; then ok "(queda-intocada) família intocada que perde casos ⇒ rc 2, sem carimbo"; else bad "(queda-intocada)" "rc=${rc} ${o}"; fi; fi
  if on queda-tocada; then echo "alfa,outra" > "${CFG}/touched"; prev 6; o="$(rcpt import "${W}/r2.json")"; rc=$?; rm -f "${CFG}/touched"
    if [ "${rc}" = 0 ] && grep -q 'aviso: família tocada pelo diff perdeu casos: alfa 6→4' <<< "${o}"; then ok "(queda-tocada) família tocada que perde casos ⇒ aceita com aviso"; else bad "(queda-tocada)" "rc=${rc} ${o}"; fi; fi
  if on queda-mapa-total; then echo ALL > "${CFG}/touched"; prev 6; o="$(rcpt import "${W}/r2.json")"; rc=$?; rm -f "${CFG}/touched"
    if [ "${rc}" = 2 ] && grep -q 'perdeu casos.*alfa 6→4' <<< "${o}" && [ ! -e "${MARK}" ]; then ok "(queda-mapa-total) o mapa que não decide (ALL) não rebaixa a queda a aviso"; else bad "(queda-mapa-total)" "rc=${rc} ${o}"; fi; fi
  g reset -q --hard "${C1}"
fi
# ── só o defeito novo (KG-245): a base da main e o recibo do PR julgado por ela ──
# base.json: a completa VERMELHA de C1 (a origin/main), com o ✗ de beta; pr.json: o recibo parcial (alfa,beta) do mesmo ✗
if on base-gravada || on base-fora-da-main || on herdado-aceito || on novo-recusado || on base-ausente || on base-velha \
   || on familia-nao-medida || on base-hash || on vermelho-sem-nome || on pr-familias || on pr-sem-flag || on base-anterior-ao-pr \
   || on base-saiu-da-main || on duplicado || on familia-trocada || on rc-2-vermelho; then
  fresh; touch "${CFG}/red"; pf --artifacts "${W}/ab" >/dev/null; FULL=0 pf --artifacts "${W}/ap2" >/dev/null; rm -f "${CFG}/red"
  em "${C1}" "${W}/ab" "${W}/base.json" >/dev/null 2>&1; em "${C1}" "${W}/ap2" "${W}/pr.json" >/dev/null 2>&1
  B="${XDG_STATE_HOME}/onion/preflight-receipts/bases"
  base() { fresh; rcpt import "${W}/base.json" --as-base >/dev/null; }
  # sbase <python sobre r> [0 = sem refazer o hash] — muda a base GUARDADA
  sbase() { python3 -I - "${B}" "$1" "${2:-1}" <<'PY'
import glob, hashlib, json, sys
p = glob.glob(sys.argv[1] + "/*.json")[0]; d = json.load(open(p)); r = d["receipt"]
exec(sys.argv[2])
if sys.argv[3] == "1":
    r["receipt_sha256"] = hashlib.sha256(json.dumps({k: v for k, v in r.items() if k != "receipt_sha256"}, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
json.dump(d, open(p, "w"))
PY
  }
  # bref <caso> <trecho> <descrição> <recibo> [args] — recusa rc 1 com a causa, sem carimbo
  bref() { local o rc; o="$(rcpt import "$4" "${@:5}")"; rc=$?
    if [ "${rc}" = 1 ] && grep -qF -- "$2" <<< "${o}" && [ ! -e "${MARK}" ]; then ok "($1) $3"; else bad "($1) $3" "rc=${rc} carimbo=$([ -e "${MARK}" ] && echo sim || echo não): ${o}"; fi; }
  if on base-gravada; then fresh; o="$(rcpt import "${W}/base.json" --as-base)"; rc=$?
    if [ "${rc}" = 0 ] && grep -q 'BASE DA MAIN guardada' <<< "${o}" && grep -q 'caso vermelho' <<< "${o}" && [ ! -e "${MARK}" ] && [ "$(ls "${B}"/*.json 2>/dev/null | grep -c .)" = 1 ]; then
      ok "(base-gravada) a completa vermelha da main vira a base, com o ✗ pelo nome, e não carimba o cache"; else bad "(base-gravada)" "rc=${rc} ${o}"; fi; fi
  if on base-fora-da-main; then fresh; g update-ref refs/remotes/origin/main "$(g commit-tree "${C1}^{tree}" -m solta)"
    bref base-fora-da-main "não está na origin/main" "base de commit fora da origin/main ⇒ recusa" "${W}/base.json" --as-base; g update-ref refs/remotes/origin/main "${C1}"; fi
  if on herdado-aceito; then base; o="$(rcpt import "${W}/pr.json" --baseline-main)"; rc=$?
    if [ "${rc}" = 0 ] && grep -q '0 ✗ novo, 1 ✗ herdado' <<< "${o}" && [ "$(cat "${MARK}" 2>/dev/null)" = "$(g rev-parse 'HEAD^{tree}') 0 alfa,beta" ] && ( cd "${R}" && bash ops/testing/preflight-run.sh --stamped HEAD ) >/dev/null 2>&1; then
      ok "(herdado-aceito) recibo parcial do PR com o ✗ que a base tem: aceito, carimba nível 0 com as famílias dele, e o --stamped o lê"; else bad "(herdado-aceito)" "rc=${rc} mark=$(cat "${MARK}" 2>&1) ${o}"; fi; fi
  if on novo-recusado; then base; SRC="${W}/pr.json" reseal "${W}/x.json" 'r["reds"].append("alfa: (y) caso novo do PR"); r["total"][1] += 1; r["log_total"][1] += 1; r["families"]["alfa"][1] += 1'
    bref novo-recusado "1 ✗ novo(s), ausente(s) da base da main ${C1:0:12}" "✗ novo entre os herdados ⇒ recusa nomeando-o" "${W}/x.json" --baseline-main
    grep -q 'alfa: (y) caso novo do PR' <<< "$(rcpt import "${W}/x.json" --baseline-main)" || bad "(novo-recusado) nomeia" "a recusa não nomeia o ✗ novo"; fi
  if on base-ausente; then fresh; bref base-ausente "sem base da main" "sem base guardada ⇒ recusa" "${W}/pr.json" --baseline-main; fi
  if on base-velha; then base; sbase 'r["start"], r["end"] = "2026-01-01T00:00:00Z", "2026-01-01T01:00:00Z"'
    bref base-velha "base da main velha: a mais nova é de 2026-01-01" "base de data anterior à do recibo ⇒ recusa" "${W}/pr.json" --baseline-main; fi
  if on familia-nao-medida; then base; sbase 'r["families"].pop("alfa")'
    bref familia-nao-medida "não mediu: alfa" "família do recibo que a base não mediu ⇒ recusa" "${W}/pr.json" --baseline-main; fi
  if on base-hash; then base; sbase 'r["reds"] = r["reds"] + ["alfa: (y) caso novo do PR"]' 0
    bref base-hash "hash quebrado" "base guardada alterada sem o hash ⇒ recusa" "${W}/pr.json" --baseline-main; fi
  if on vermelho-sem-nome; then base; SRC="${W}/pr.json" reseal "${W}/x.json" 'r["reds"] = []'
    bref vermelho-sem-nome "✗ sem nome" "✗ na conta sem nome ⇒ recusa (passaria como herdado)" "${W}/x.json" --baseline-main; fi
  if on pr-familias; then base; SRC="${W}/pr.json" reseal "${W}/x.json" 'r["selected"] = "alfa"'
    bref pr-familias "não são as selecionadas" "famílias do recibo diferentes das selecionadas ⇒ recusa" "${W}/x.json" --baseline-main; fi
  # o refutador do KG-245: a base da manhã (C1, com o ✗) não julga o PR C3 que sai de C2, um commit da main depois dela
  if on base-anterior-ao-pr; then base; C2="$(g commit-tree "${C1}^{tree}" -p "${C1}" -m tarde)"; C3="$(g commit-tree "${C1}^{tree}" -p "${C2}" -m pr)"
    g update-ref refs/remotes/origin/main "${C2}"; SRC="${W}/pr.json" reseal "${W}/x.json" "r['commit'] = '${C3}'"
    bref base-anterior-ao-pr "nenhuma base contém o ponto de partida do PR (${C2:0:12})" "base anterior ao ponto de partida do PR ⇒ recusa, mesmo com o ✗ igual" "${W}/x.json" --baseline-main
    g update-ref refs/remotes/origin/main "${C1}"; fi
  # a base guardada cujo commit saiu da origin/main (a main foi reescrita) e ainda contém o ponto de partida do PR
  if on base-saiu-da-main; then base; X="$(g commit-tree "${C1}^{tree}" -p "${C1}" -m reescrito)"; sbase "r['commit'] = '${X}'"
    bref base-saiu-da-main "o commit ${X:0:12} não está na origin/main" "base cujo commit saiu da origin/main na hora do import do PR ⇒ recusa" "${W}/pr.json" --baseline-main; fi
  if on duplicado; then base; SRC="${W}/pr.json" reseal "${W}/x.json" 'r["reds"].append(r["reds"][0]); r["total"][1] += 1; r["log_total"][1] += 1; r["families"]["beta"][1] += 1'
    bref duplicado "1 ✗ novo(s), ausente(s) da base da main" "o mesmo ✗ duas vezes no PR contra uma na base ⇒ recusa (conta, não conjunto)" "${W}/x.json" --baseline-main; fi
  if on familia-trocada; then base; SRC="${W}/pr.json" reseal "${W}/x.json" 'f = r["families"]; f["beta"][1] -= 1; f["beta"][0] += 1; f["alfa"][1] += 1; f["alfa"][0] -= 1'
    bref familia-trocada "família com mais ✗ que na base da main ${C1:0:12}: alfa 1 contra 0" "o ✗ de mesmo nome em outra família ⇒ recusa" "${W}/x.json" --baseline-main; fi
  if on rc-2-vermelho; then base; SRC="${W}/pr.json" reseal "${W}/x.json" 'r["rc"] = 2'
    bref rc-2-vermelho "rc 2 com 1 ✗" "recibo vermelho com rc 2 ⇒ recusa (vermelho é rc 1)" "${W}/x.json" --baseline-main; fi
  if on pr-sem-flag; then base; bref pr-sem-flag "a bancada saiu rc 1" "sem --baseline-main o recibo vermelho segue recusado" "${W}/pr.json"; fi
fi
# ── as cortadas pelo teto (SAC-1642): do pré-voo ao --stamped da outra máquina, por emit e import de verdade ──
if on cortadas || on cortadas-antigo || on cortadas-recibo-torto || on cortadas-meta-torto; then
  touch "${CFG}/cut"; FULL=0 pf --artifacts "${W}/ak" >/dev/null; rm -f "${CFG}/cut"; ck="$(em "${C1}" "${W}/ak" "${W}/cut.json")"
  T1="$(g rev-parse 'HEAD^{tree}')"; cbase() { fresh; rcpt import "${W}/good.json" --as-base >/dev/null; }
  if on cortadas; then cbase; o="$(rcpt import "${W}/cut.json" --baseline-main)"; rc=$?; st="$( cd "${R}" && bash ops/testing/preflight-run.sh --stamped HEAD 2>&1 )"
    if [ "${rc}" = 0 ] && grep -q 'fora do teto: lenta,cara' <<< "${ck}" && grep -q 'recibo ACEITO: .*fora do teto: lenta,cara' <<< "${o}" \
       && [ "$(cat "${MARK}" 2>/dev/null)" = "${T1} 0 alfa,beta lenta,cara" ] && grep -q 'tem carimbo verde.*PARCIAL, fora do teto: lenta,cara$' <<< "${st}"; then
      ok "(cortadas) o que o teto cortou vai do meta ao recibo, à mensagem do import, ao carimbo e ao --stamped"; else bad "(cortadas)" "rc=${rc} mark=$(cat "${MARK}" 2>&1) stamped=${st} emit=${ck} ${o}"; fi; fi
  if on cortadas-antigo; then e=""
    # meta sem o campo, e recibo sem o campo: os dois de antes dele
    cp -r "${W}/ak" "${W}/ako"; sed -i '/^over\t/d' "${W}/ako/meta.tsv"; em "${C1}" "${W}/ako" "${W}/x.json" >/dev/null || e+=" emit"
    cbase; rcpt import "${W}/x.json" --baseline-main >/dev/null || e+=" import-meta"; [ "$(cat "${MARK}" 2>/dev/null)" = "${T1} 0 alfa,beta" ] || e+=" marca-meta"
    SRC="${W}/cut.json" reseal "${W}/x.json" 'del r["over"]'; cbase; o="$(rcpt import "${W}/x.json" --baseline-main)" || e+=" import-recibo"
    [ "$(cat "${MARK}" 2>/dev/null)" = "${T1} 0 alfa,beta" ] && ! grep -q PARCIAL <<< "${o}" || e+=" marca-recibo"
    if [ -z "${e}" ]; then ok "(cortadas-antigo) meta e recibo sem o campo seguem aceitos: nenhuma cortada"; else bad "(cortadas-antigo)" "falhou:${e} ${o}"; fi; fi
  if on cortadas-recibo-torto; then e=""
    for v in '"a;b"' '["a"]' 'None'; do SRC="${W}/cut.json" reseal "${W}/x.json" "r['over'] = ${v}"; cbase; o="$(rcpt import "${W}/x.json" --baseline-main)"; rc=$?
      [ "${rc}" = 1 ] && grep -q 'cortadas fora do formato no recibo' <<< "${o}" && [ ! -e "${MARK}" ] || e+=" ${v}(rc=${rc})"; done
    if [ -z "${e}" ]; then ok "(cortadas-recibo-torto) campo presente e fora do formato ⇒ recusa, sem carimbo"; else bad "(cortadas-recibo-torto)" "aceitou:${e} ${o}"; fi; fi
  if on cortadas-meta-torto; then cp -r "${W}/ak" "${W}/akt"; sed -i 's/^over\t.*/over\ta;b/' "${W}/akt/meta.tsv"; rm -f "${W}/no.json"; o="$(em "${C1}" "${W}/akt" "${W}/no.json")"; rc=$?
    if [ "${rc}" = 1 ] && grep -q 'cortadas fora do formato no meta.tsv' <<< "${o}" && [ ! -e "${W}/no.json" ]; then ok "(cortadas-meta-torto) meta com o campo fora do formato ⇒ o emit recusa"; else bad "(cortadas-meta-torto)" "rc=${rc} ${o}"; fi; rm -f "${W}/no.json"; fi
fi
# ── o emit ──
emit_no() { # caso, trecho, descrição, args do emit
  local o rc; o="$(rcpt emit "${@:4}" --out "${W}/no.json")"; rc=$?
  if [ "${rc}" = 1 ] && grep -qF -- "$2" <<< "${o}" && [ ! -e "${W}/no.json" ]; then ok "($1) $3"; else bad "($1) $3" "rc=${rc} ${o}"; rm -f "${W}/no.json"; fi
}
WHO=(--requested-by core --read-by core --machine notebook)
if on emit-branch; then emit_no emit-branch "40 caracteres" "branch no lugar do sha" main --artifacts "${W}/a1" "${WHO[@]}"; fi
if on emit-sem-quem; then emit_no emit-sem-quem "--read-by vazio" "sem quem leu" "${C1}" --artifacts "${W}/a1" --requested-by core --read-by " " --machine notebook; fi
if on emit-outro-commit; then g commit -q --allow-empty -m outro; emit_no emit-outro-commit "a rodada foi no head" "rodada de outro commit" "$(g rev-parse HEAD)" --artifacts "${W}/a1" "${WHO[@]}"; g reset -q --hard "${C1}"; fi
if on emit-script; then echo '# depois' >> "${R}/.claude/validation/lint-selftest.sh"; emit_no emit-script "no disco não é o do commit" "bancada mexida depois da rodada" "${C1}" --artifacts "${W}/a1" "${WHO[@]}"; g checkout -q -- .; fi
if on emit-sujo; then echo '# x' >> "${R}/ops/testing/preflight-families.sh"; pf --artifacts "${W}/as" >/dev/null; g checkout -q -- .; emit_no emit-sujo "o disco não era o commit: sujo" "rodada com arquivo rastreado mexido" "${C1}" --artifacts "${W}/as" "${WHO[@]}"; fi
if on emit-nao-rastreado; then touch "${R}/novo.sh"; pf --artifacts "${W}/an" >/dev/null; rm -f "${R}/novo.sh"; emit_no emit-nao-rastreado "não-rastreado" "rodada com arquivo não rastreado" "${C1}" --artifacts "${W}/an" "${WHO[@]}"; fi
if on emit-privacidade; then
  if ! grep -q fulano "${W}/good.json" && grep -q 'pwsh ausente, em ~/repo' "${W}/good.json"; then ok "(emit-privacidade) o recibo sai sem caminho de casa"; else bad "(emit-privacidade)" "$(grep -n fulano "${W}/good.json")"; fi; fi
if on emit-vermelho; then
  touch "${CFG}/red"; pf --artifacts "${W}/ar" >/dev/null; rc1=$?; rm -f "${CFG}/red"; o="$(rcpt emit "${C1}" --artifacts "${W}/ar" "${WHO[@]}" --repeat "${W}/a1/report.tsv" --out "${W}/x.json")"; rc=$?
  if [ "${rc1}" = 1 ] && [ "${rc}" = 0 ] && grep -q 'o import vai recusá-lo' <<< "${o}" && python3 -I -c 'import json,sys; r=json.load(open(sys.argv[1])); sys.exit(not (r["rc"]==1 and len(r["reds"])==1 and len(r["red_repeats"])==1))' "${W}/x.json"; then
    refuse emit-vermelho 1 "a bancada saiu rc 1" "rodada vermelha de verdade: o emit registra com a repetição, e o import recusa"
  else bad "(emit-vermelho)" "pf=${rc1} emit=${rc} ${o}"; fi
fi
if on emit-parcial; then
  FULL=0 pf --artifacts "${W}/ap" >/dev/null; o="$(em "${C1}" "${W}/ap" "${W}/x.json")"; rc=$?
  if [ "${rc}" = 0 ] && grep -q 'NÃO completa' <<< "${o}"; then refuse emit-parcial 1 "não é a completa do commit" "rodada parcial de verdade: o import recusa"; else bad "(emit-parcial)" "rc=${rc} ${o}"; fi
fi
# ── o preflight-run.sh ──
if on artefatos; then
  if [ "$(awk -F'\t' '$1=="TOTAL"{print $2}' "${W}/a1/report.tsv" 2>/dev/null)" = 13 ] && grep -q 'Passaram : 13' "${W}/a1/bench.log" && grep -q "^head	${C1}$" "${W}/a1/meta.tsv" \
     && grep -qE '^load_max	[0-9.]+$' "${W}/a1/meta.tsv" && grep -qE '^version.python	Python 3' "${W}/a1/meta.tsv"; then ok "(artefatos) --artifacts grava o log, o TSV e o meta.tsv"; else bad "(artefatos)" "$(cat "${W}/a1/meta.tsv" 2>&1)"; fi; fi
if on artefatos-sem-cache; then
  fresh; : > "${CFG}/ran"; pf >/dev/null; pf > "${W}/o2"; pf --artifacts "${W}/ac" >/dev/null; n="$(grep -c . "${CFG}/ran")"
  if [ "${n}" = 2 ] && grep -q 'PULADO pelo cache' "${W}/o2"; then ok "(artefatos-sem-cache) sem a opção o cache pula como antes; com ela a bancada roda"; else bad "(artefatos-sem-cache)" "rodou ${n}× (quero 2): $(cat "${W}/o2")"; fi; fi
if on artefatos-recusas; then
  mkdir -p "${W}/cheio"; touch "${W}/cheio/x"; e=""
  pf --artifacts relativo >/dev/null; [ "$?" = 2 ] || e+=" relativo"
  pf --artifacts "${W}/cheio" >/dev/null; [ "$?" = 2 ] || e+=" cheio"
  pf --artifacts "${R}/dentro" >/dev/null; [ "$?" = 2 ] || e+=" dentro-do-repo"
  ONION_IN_PREFLIGHT=1 pf --artifacts "${W}/nin" >/dev/null; [ "$?" = 2 ] || e+=" aninhado"
  rm -rf "${R}/dentro"
  if [ -z "${e}" ]; then ok "(artefatos-recusas) relativo, cheio, dentro do repo e aninhado ⇒ rc 2"; else bad "(artefatos-recusas)" "aceitou:${e}"; fi; fi
if on dois-escritores; then
  # 2 laços de 20 escritas ao mesmo tempo, 3 vezes: sem a trava, o mv de um apaga a linha do outro
  lost=0
  for r in 1 2 3; do
    fresh
    for w in a b; do ( cd "${R}" && for i in $(seq 10 29); do bash ops/testing/preflight-run.sh --record-green "$(printf '%s%s%037d' "${w}" "${r}" "${i}" | cut -c1-40 | sed 's/ /0/g; s/$/0/' | cut -c1-40)" 1 alfa; done ) & done; wait
    n="$(sort -u "${MARK}" 2>/dev/null | grep -c .)"; [ "${n}" = 40 ] || lost=$((lost + 40 - n))
  done
  if [ "${lost}" = 0 ] && [ -z "$(ls "${MARK}".tmp* 2>/dev/null)" ]; then ok "(dois-escritores) 120 escritas de dois processos ao mesmo tempo: nenhuma linha perdida"; else bad "(dois-escritores)" "${lost} linha(s) perdida(s)"; fi; fi
if on record-green; then
  fresh; e=""; for a in "main 1 alfa" "$(printf '1%.0s' $(seq 40)) 2 alfa" "$(printf '1%.0s' $(seq 40)) 1 a;b" "$(printf '1%.0s' $(seq 40)) 1 alfa a;b" "$(printf '1%.0s' $(seq 40)) 1 alfa beta gama"; do ( cd "${R}" && bash ops/testing/preflight-run.sh --record-green ${a} ) >/dev/null 2>&1; [ "$?" = 2 ] || e+=" [${a:0:20}]"; done
  if [ -z "${e}" ] && [ ! -e "${MARK}" ]; then ok "(record-green) árvore, nível, famílias ou cortadas fora do formato ⇒ rc 2, nada gravado"; else bad "(record-green)" "aceitou:${e}"; fi; fi
finish
