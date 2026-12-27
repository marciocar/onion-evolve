#!/usr/bin/env bash
# kg-corpus-grep.sh — "o que os grafos JÁ sabem sobre este tema" (passo 0 de toda pesquisa Onion).
#
# Uso: bash .claude/validation/kg-corpus-grep.sh <termo> [termo...] [--json] [--all-status]
#   Casa cada termo (case-insensitive) no id OU no label de todo nó de todo .kg.yaml versionado
#   (git ls-files '*.kg.yaml', fixtures excluídas — o glob hardcoded era 36% cego). Imprime, por nó:
#   grafo · id · status · verified_at · source_tier · label (recortado). Default: esconde refuted/superseded
#   (use --all-status para ver a Aufhebung). Fail-loud: nenhum grafo no corpus = exit 2, nunca "0 achados".
#
# Consultas prontas (SAC-1542): bash .claude/validation/kg-corpus-grep.sh --recipe list [--json]
#                               bash .claude/validation/kg-corpus-grep.sh --recipe <nome> [CHAVE=valor ...] [--json]
#   Quem responde é o motor do kg-ssot (kg_index sobre um retrato do corpus); --json devolve o JSON dele, com
#   dois campos deste script: `missing` (rastreado que não é arquivo no disco) e `index.commit` (o HEAD, ou null sem
#   git, sem commit ou se algum grafo lido não é, byte a byte, o do HEAD). O retrato fica em ${XDG_CACHE_HOME:-~/.cache}/onion/kg-corpus
#   e se refaz quando um grafo ou o motor muda; ficam os 4 mais novos e os usados há menos de 10 min, até 12.
#   O corpus é o do motor: lê também .kg.json, e das convenções de fixture só deixa de fora fixtures/, vendor e
#   docs/materials/. Grafo que não se lê é nomeado (a saída curta para em 20; o --json traz todos).
#   rc 2 = pedido ou corpus que não serve; rc 3 = não deu para consultar: falta o motor (vendor/kg-ssot), o PyYAML ou o git, ou o cache não se usa.
#
# Por que existe (medido 2026-09-02, meta-research-lens): 27 grafos de pesquisa guardados e NENHUMA
# pesquisa os lia antes de buscar fora — o único reuso era por eixo do radar. Custo: 0 tokens.
set -uo pipefail

# Predicado de FIXTURE — caminho ABSOLUTO resolvido ANTES de qualquer `cd`, e ausência é FAIL-CLOSED.
# (A 1ª ligação usava `$(dirname "${BASH_SOURCE[0]}")` no ponto de uso e morria depois de um `cd`:
#  o erro era engolido por `|| true` e o script dizia "nenhum grafo" — verde por vacuidade. 2026-09-05.)
_KFP="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/kg-fixture-paths.sh"
[ -f "${_KFP}" ] || { echo "ERRO: predicado de fixture ausente (${_KFP}) — sem ele a varredura de grafos ficaria VAZIA e verde por vacuidade." >&2; exit 2; }
ROOT="${ONION_KG_CORPUS_ROOT:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
JSON=0; ALL=0; TERMS=()
# `--query "<frase inteira>"` existe porque o CHAMADOR não consegue passar uma pergunta livre em
# segurança: a skill onion-research injeta `$ARGUMENTS` por `!`backtick`` e precisa dele SEM quotes,
# para que cada palavra vire um termo. Medido em 2026-10-01: uma pergunta com PARÊNTESES
# ("JEV (jevtypesafeai.com): ...") produziu `syntax error near unexpected token '('` e **abortou a
# invocação da skill inteira** — não degradou, matou. Com `--query` o chamador quota a frase e QUEM
# separa em termos é este script, onde o texto já é dado e não código.
# TETO DECLARADO: `"`, `` ` `` e `$` no texto do chamador ainda podem quebrar a injeção, porque um erro
# de SINTAXE no eval não é capturável por `|| true`. Resolver isso exige o substrato passar argumento
# fora da linha de comando; até lá, está escrito na skill.
# `while`+`shift`, NÃO `for a in "$@"`: num `for` a lista é expandida ANTES da 1ª volta, então o
# `shift` do `--query` não move a iteração e a frase entrava DUAS vezes — como termos e como termo
# inteiro (medido na própria cura, em 2026-10-01).
PHRASE=0; _WARN=""; TOP=""; _QUERY_SEEN=0; RECIPE=""; PARAMS=()
while [ "$#" -gt 0 ]; do
# depois do --recipe só entram --json e parâmetros; o parâmetro vai inteiro, que o valor pode ter espaços (MARK="a pagar")
if [ -n "${RECIPE}" ]; then case "$1" in
  --json|-h|--help) ;;
  -*) printf 'kg-corpus-grep: «%s» não vale depois de --recipe — uma receita por vez, seguida de CHAVE=valor e --json.\n' "$1" >&2; exit 2;;
  *) PARAMS+=("$1"); shift; continue;;
esac; fi
case "$1" in
  --json) JSON=1;;
  --all-status) ALL=1;;
  --query) _QUERY_SEEN=1; shift
           # `--query` SEM valor (último argumento) é erro de uso, não pergunta vazia: recusa rc 2.
           [ "$#" -gt 0 ] || { echo "kg-corpus-grep: --query sem valor — passe a frase entre aspas (vazia vale: --query \"\")." >&2; exit 2; }
           read -r -a _q <<< "${1}"; [ "${#_q[@]}" -gt 0 ] && TERMS+=("${_q[@]}");;
  -h|--help) sed -n '2,21p' "$0"; exit 0;;
  # ⚠️ TERMO POSICIONAL COM ESPACOS e tratado como `--query`, e DECLARADO (dano medido 2026-10-03):
  #    `kg-corpus-grep.sh "auto-evolucao evolve laco raio-X auditoria"` casava a frase INTEIRA como UM
  #    termo, nenhum label a continha e a saida foi `0 no(s)` sobre 120 grafos — zero que parece
  #    "o corpus nao sabe nada disto" e na verdade era invocacao errada. A forma certa (`--query`)
  #    existia; ninguem e obrigado a adivinhar qual das duas. Separar aqui e seguro porque aqui a
  #    frase JA e dado, nunca codigo (o teto do eval esta documentado acima e nao muda).
  # ⚠️ --phrase e a ESCOTILHA, e ela nasceu de reprovacao (Elenxo do PR #909, 2026-10-03): a 1a cura
  #    separava TODO termo posicional com espacos e MATOU a busca-frase, sem alternativa — `--query`
  #    tambem separa. Medido: `'o maestro'` devolvia 396 nos por casamento de frase no label e passou
  #    a devolver 4114, porque `o` e substring de quase todo id. Trocar consulta precisa por esguicho
  #    nao e cura; e a propria "ampliacao por termo generico" que a mensagem nova ensina a evitar.
  --phrase) shift; [ -n "${1:-}" ] && { TERMS+=("$1"); PHRASE=1; };;
  # ⚠️ --top EXISTE PARA O CORTE DECLARAR-SE, e nasceu de uma ASSIMETRIA reprovada (Elenxo do PR
  #    #909): o `forge-census` foi obrigado a declarar o corte da projecao dele, e os consumidores
  #    DESTE script seguiam cortando com `| head -N` em silencio — `onion-research/SKILL.md` injeta
  #    40 de 298 achados, e 259 caiam sem uma palavra. Pior: a cura da frase AUMENTOU o resultado,
  #    entao um zero falso e BARULHENTO virou um quarenta quieto e igualmente falso. Quem corta
  #    aqui dentro conta o total antes de cortar; `head` nunca sabe o que descartou.
  --top) shift; TOP="${1:-}";;
  --recipe) shift; RECIPE="${1:-}"
            case "${RECIPE}" in -*) printf 'kg-corpus-grep: «%s» não é nome de receita — use --recipe list.\n' "${RECIPE}" >&2; exit 2;; esac
            [ -n "${RECIPE}" ] || { echo "kg-corpus-grep: --recipe sem nome — use --recipe list para ver as consultas prontas." >&2; exit 2; };;
  *) case "$1" in
       *[[:space:]]*) read -r -a _p <<< "$1"
                      [ "${#_p[@]}" -gt 0 ] && TERMS+=("${_p[@]}")
                      # ⚠️ O AVISO E BUFFERIZADO, nunca emitido aqui: decidir no parse amarra o
                      #    comportamento a ORDEM DOS FLAGS — `'frase' --json` tem JSON=0 nesta linha
                      #    e o aviso escapava, que foi exatamente como a 1a cura do R7 falhou no
                      #    proprio dogfood. Quem decide e o emissor, depois de TODOS os flags lidos.
                      _WARN="kg-corpus-grep: termo posicional com espacos separado em ${#_p[@]} termos (igual a --query). Isto AMPLIA o resultado; para casar a frase LITERAL use --phrase \"$1\".";;
       *) TERMS+=("$1");;
     esac;;
esac; shift; done
case "${TOP}" in
  '') : ;;
  *[!0-9]*|0) printf 'kg-corpus-grep: --top invalido (%s) — inteiro >= 1. Recuso.\n' "${TOP}" >&2; exit 2 ;;
esac
# agora sim: todos os flags lidos, o emissor decide. Em --json o aviso viaja no payload (campo mode).
[ -n "${_WARN}" ] && [ "${JSON}" != "1" ] && printf '%s\n' "${_WARN}" >&2
# ── CONSULTAS PRONTAS (--recipe): quem responde é o motor vendorizado; aqui só o cache e o que ele não diz ──
if [ -n "${RECIPE}" ]; then
  if [ "${#TERMS[@]}" -gt 0 ] || [ "${_QUERY_SEEN}" = "1" ] || [ "${ALL}" = "1" ] || [ -n "${TOP}" ]; then
    echo "kg-corpus-grep: --recipe não se mistura com a busca de texto (termo, --query, --phrase, --top, --all-status); os parâmetros vêm depois do nome, como CHAVE=valor." >&2; exit 2
  fi
  for _p in ${PARAMS[@]+"${PARAMS[@]}"}; do
    [[ "${_p}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || { printf 'kg-corpus-grep: «%s» não é parâmetro de receita — use CHAVE=valor.\n' "${_p}" >&2; exit 2; }
  done
  [ -z "${ONION_KG_CORPUS_FILES:-}" ] || { echo "kg-corpus-grep: --recipe lê o corpus inteiro de uma raiz (ONION_KG_CORPUS_ROOT) e não aceita a lista de ONION_KG_CORPUS_FILES." >&2; exit 2; }
  _HOME_ROOT="$(cd "$(dirname "${_KFP}")/../.." && pwd)"
  _RES="${_HOME_ROOT}/.claude/utils/kg/kgssot-tools.sh"
  [ -f "${_RES}" ] || { echo "kg-corpus-grep: --recipe precisa do resolver ${_RES}, que falta nesta instalação; nada foi consultado." >&2; exit 3; }
  # shellcheck source=/dev/null
  . "${_RES}"
  kgssot_tools_resolve "${_HOME_ROOT}" || { echo "kg-corpus-grep: --recipe precisa do motor do kg-ssot, que falta nesta instalação (${KGSSOT_TOOLS_WHY}). Nada foi consultado; a busca de texto (<termo>) segue funcionando sem ele." >&2; exit 3; }
  for _p in kg_index.py kg_query.py; do
    [ -f "${KGSSOT_TOOLS}/${_p}" ] || { echo "kg-corpus-grep: o kg-ssot de ${KGSSOT_TOOLS} não tem ${_p} (versão antiga?); atualize o vendor. Nada foi consultado." >&2; exit 3; }
  done
  python3 -I - "${KGSSOT_TOOLS}" "${ROOT}" "${JSON}" "${RECIPE}" ${PARAMS[@]+"${PARAMS[@]}"} <<'PY'
import glob, hashlib, json, os, pathlib, re, shutil, signal, subprocess, sys, tempfile, time
tools, root, as_json, name, params = sys.argv[1], sys.argv[2], sys.argv[3] == "1", sys.argv[4], sys.argv[5:]
KEEP, FRESH, CEILING = 4, 600, 12   # retratos guardados (~48 MB cada no core); o usado há menos de FRESH s fica, até CEILING
if hasattr(signal, "SIGPIPE"): signal.signal(signal.SIGPIPE, signal.SIG_DFL)   # `| head` corta sem traceback

def die(text, rc): print("kg-corpus-grep: " + text, file=sys.stderr); sys.exit(rc)
def engine(tool, *args): return subprocess.run([sys.executable, "-I", os.path.join(tools, tool), *args], capture_output=True)
def git(*args): return subprocess.run(["git", "-C", root, *args], capture_output=True)
def relay(r):
    sys.stdout.buffer.write(r.stdout); sys.stdout.buffer.flush()
    sys.stderr.buffer.write(r.stderr); sys.stderr.buffer.flush()
    sys.exit(r.returncode)

for var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE"): os.environ.pop(var, None)   # um hook os aponta para o repo dele
os.environ["GIT_OPTIONAL_LOCKS"] = "0"
if not shutil.which("git"): die("--recipe precisa do git, que não está no PATH. Nada foi consultado.", 3)
sys.path.insert(0, tools)
try: import kg_query   # a regra de quem é grafo do corpus é a do motor
except ImportError as exc: die(f"--recipe precisa do módulo python «{exc.name}» (yaml é o PyYAML), que o python3 -I não acha. Nada foi consultado.", 3)

if name == "list":
    if params: die("--recipe list não recebe parâmetro", 2)
    r = engine("kg_query.py", "--recipe", "list", *(["--format", "json"] if as_json else []))
    if r.returncode == 0 and not as_json:
        every = json.loads(engine("kg_query.py", "--recipe", "list", "--format", "json").stdout)["recipes"]
        r.stdout += ("# não rodam aqui, só pelo kg_diff do kg-ssot: " + ", ".join(e["name"] for e in every if e["tool"] != "kg_query") + "\n").encode()
    relay(r)
if not os.path.isdir(root): die(f"a raiz do corpus não é uma pasta: {root}", 2)

def names_of(out): return [n for n in out.stdout.decode("utf-8", "surrogateescape").split("\0") if n]
def corpus_state():
    """(chave, {grafo: bytes}, não lidos, rastreados que não são arquivo, commit). Na chave entra o que muda a resposta: o
    motor (código e spec), os nomes e os bytes dos grafos do corpus. O commit fica fora dela: é o HEAD se os bytes lidos
    são os dos blobs dele."""
    vendors = kg_query.kg_validate.find_vendor_dirs(root)
    def kept(n): return n.endswith(kg_query.GRAPH_SUFFIXES) and kg_query.file_kept(n, kg_query.DEFAULT_EXCLUDE, vendors)
    h = hashlib.sha256(); graphs, unread, missing = {}, [], []
    def put(*parts):
        for p in parts: h.update(str(len(p)).encode() + b":" + p)
    put(b"kg-corpus/3", sys.version.encode())
    base = pathlib.Path(tools)
    for f in sorted([*base.glob("*.py"), *(base.parent / "spec").glob("*.json"), base.parent / ".kg-ssot-version"]):
        if f.is_file(): put(b"engine", f.name.encode(), f.read_bytes())
    out = git("ls-files", "-z", "--", "*.kg.yaml", "*.kg.json")
    names = names_of(out) if out.returncode == 0 else [str(p.relative_to(root)) for p in pathlib.Path(root).rglob("*.kg.*") if ".git" not in p.relative_to(root).parts]
    odd = [n for n in names if any("\ud800" <= c <= "\udfff" for c in n)]
    if odd: die(f"nome de grafo fora do UTF-8, que o motor não lê: {os.fsencode(odd[0])!r}", 2)
    for n in sorted(filter(kept, set(names))):
        f = os.path.join(root, n)
        if not os.path.isfile(f):   # o motor pula em silêncio o que não é arquivo; aqui nem se abre (um FIFO travaria)
            missing.append(n); continue
        try:
            with open(f, "rb") as fh: graphs[n] = fh.read()
            put(b"graph", os.fsencode(n), graphs[n])
        except OSError as exc: unread.append({"file": n, "code": f"io.{type(exc).__name__}"})
    head = git("rev-parse", "--verify", "--quiet", "HEAD^{commit}").stdout.decode().strip()
    tree = dict(reversed(e.split("\t", 1)) for e in names_of(git("ls-tree", "-r", "-z", head))) if head else {}
    blobs = {n: meta.split()[2] for n, meta in tree.items() if kept(n)}
    def is_blob(data, oid):   # como o git o guarda, com ou sem a conversão de fim de linha
        return any(hashlib.new("sha1" if len(oid) == 40 else "sha256", b"blob %d\0" % len(b) + b).hexdigest() == oid for b in (data, data.replace(b"\r\n", b"\n")))
    same = bool(head) and blobs.keys() == graphs.keys() and all(is_blob(graphs[n], o) for n, o in blobs.items())
    return h.hexdigest()[:32], graphs, unread, missing, head if same else None

def file_sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""): h.update(chunk)
    return h.hexdigest()

def cached(key):
    """O retrato desta chave, com os bytes conferidos pelo sha256 que está no nome; o que não confere sai."""
    for f in glob.glob(os.path.join(glob.escape(folder), key + ".*.db")):
        try:
            if file_sha(f) == f.rsplit(".", 2)[1]:
                os.utime(f); return f
            os.unlink(f)
        except OSError: pass
    return None

def prune(own):
    """Só o que este script grava (pela forma do nome), nunca o desta execução, e o recém-usado só pelo teto: outro processo pode estar lendo."""
    def old(shape, seconds):
        found = [(e.stat(follow_symlinks=False).st_mtime, e.path) for e in os.scandir(folder) if re.fullmatch(shape, e.name)]
        return {p for t, p in found if time.time() - t > seconds}, [p for _, p in sorted(found, reverse=True)]
    try:
        stale, newest = old(r"[0-9a-f]{32}\.[0-9a-f]{64}\.db", FRESH)
        for i, p in enumerate([p for p in newest if p != own], 1):
            if i >= CEILING or (i >= KEEP and p in stale): os.unlink(p)
        for p in old(r"build-\w{8}", 3600)[0]: shutil.rmtree(p, ignore_errors=True)   # sobra de montagem interrompida
    except OSError: pass   # outro processo podou primeiro

xdg, home = os.environ.get("XDG_CACHE_HOME", ""), os.environ.get("HOME", "")
if not os.path.isabs(xdg): xdg = os.path.join(home, ".cache")
if not os.path.isabs(xdg): die("sem HOME nem XDG_CACHE_HOME não há onde guardar o índice. Nada foi consultado.", 3)
folder = os.path.join(xdg, "onion", "kg-corpus")
if os.path.islink(folder): die(f"a pasta de cache {folder} é um link; recuso, para não mexer no que é de outro.", 3)
os.umask(0o077)

def build(key, graphs):
    """Monta o retrato sobre uma CÓPIA dos bytes que entraram na chave, e não sobre a raiz viva: o que muda, sai ou é trocado
    lá durante a montagem não entra no retrato. O sha256 que o motor grava não serviria de prova: na árvore limpa ele é o
    do blob do HEAD, e não o do que foi lido."""
    work = tempfile.mkdtemp(prefix="build-", dir=folder)
    try:
        tree, new = os.path.join(work, "tree"), os.path.join(work, "s.db")
        for n, data in graphs.items():
            f = os.path.join(tree, n); os.makedirs(os.path.dirname(f), exist_ok=True)
            with open(f, "wb") as fh: fh.write(data)
        os.makedirs(tree, exist_ok=True)
        os.environ["GIT_CEILING_DIRECTORIES"] = os.path.realpath(work)   # cache dentro de um repo git: a cópia não é dele
        r = engine("kg_index.py", "build", "--root", tree, "--out", new)
        if r.returncode != 0: relay(r)
        os.chmod(new, 0o600)
        snap = os.path.join(folder, f"{key}.{file_sha(new)}.db")
        os.replace(new, snap)
    finally: shutil.rmtree(work, ignore_errors=True)
    prune(snap)
    return snap

def main():
    key, graphs, unread, missing, commit = corpus_state()
    if not graphs and not unread: die(f"FAIL-LOUD — nenhum grafo no corpus ({root}); não devolvo resposta vazia por corpus vazio", 2)
    snap = cached(key); built = snap is None
    if built:
        # o pedido é conferido ANTES de montar: contra um retrato que não existe, o motor só reclama do arquivo se o resto serve
        ghost = os.path.join(folder, "no-snapshot")
        r = engine("kg_index.py", "recipe", ghost, name, *params)
        if os.fsencode(ghost) not in r.stderr: relay(r)
        snap = build(key, graphs)
    r = engine("kg_index.py", "recipe", snap, name, *params, "--format", "json")
    if r.returncode != 0 and not os.path.exists(snap):   # outro processo o podou antes da leitura: remonta uma vez
        snap = build(key, graphs); built = True
        r = engine("kg_index.py", "recipe", snap, name, *params, "--format", "json")
    if r.returncode != 0: relay(r)
    res = json.loads(r.stdout)
    res["index"]["commit"] = commit
    res["unreadable"] += unread
    res["missing"] = missing
    if as_json: text = json.dumps(res, ensure_ascii=False, indent=1)
    else:
        lines = [f"# receita: {name} · {res['graphs']} grafos · total {res['total']} · índice {'montado agora' if built else 'do cache'}"]
        lost = [f"{u['file']} ({u['code']})" for u in res["unreadable"]] + [f"{n} (rastreado, mas não é arquivo no disco)" for n in missing]
        lines += [f"# ⚠️ grafo que NÃO se leu, fora da resposta: {x}" for x in lost[:20]]
        if len(lost) > 20: lines.append(f"# ⚠️ … e mais {len(lost) - 20} que não se leram (veja todos com --json)")
        if res["total"]: lines.append(kg_query.brief(dict(res, query=dict(res["query"], cursor=None))))
        text = "\n".join(lines)
    sys.stdout.buffer.write(text.encode("utf-8", "backslashreplace") + b"\n")

try:
    os.makedirs(folder, exist_ok=True); os.chmod(folder, 0o700)
    main()
except OSError as exc: die(f"a consulta parou: {exc}. Se foi a pasta de cache ({folder}), aponte XDG_CACHE_HOME para uma gravável.", 3)
PY
  exit $?
fi
# `--query` com frase VAZIA (ou só espaços) é o /onion-research invocado SEM argumento: a injeção da skill
# roda `--query "$ARGUMENTS"` com `$ARGUMENTS` vazio, e o rc 2 da recusa abortava a skill inteira
# (Q_COORD_CORE_ONION_RESEARCH_SEM_ARGUMENTO, 2026-10-31). Sai rc 0 com o aviso «sem pergunta» e SEM varrer
# o corpus: a frase vazia continua não sendo licença para varredura total. Sem NENHUM termo e sem `--query`
# segue a recusa rc 2 abaixo (invocação errada de quem chama à mão).
if [ "${#TERMS[@]}" -eq 0 ] && [ "${_QUERY_SEEN}" = "1" ]; then
  if [ "${JSON}" = "1" ]; then printf '{"terms": [], "mode": "sem-pergunta", "hits": []}\n'
  else echo "kg-corpus-grep: sem pergunta — nada buscado no corpus (passe a pergunta em --query \"<frase>\")."; fi
  exit 0
fi
[ "${#TERMS[@]}" -gt 0 ] || { echo "uso: kg-corpus-grep.sh <termo> [termo...] | --query \"<frase>\" | --phrase \"<frase literal>\" [--json] [--all-status]" >&2; exit 2; }
if [ -n "${ONION_KG_CORPUS_FILES:-}" ]; then files="${ONION_KG_CORPUS_FILES}"
# ⚠️ A isenção de FIXTURE vem do predicado ÚNICO kg-fixture-paths.sh (2026-09-05): antes cada
#    consumidor repetia `grep -v '/fixtures/'` e o `__fixtures__/` do Vitest ESCAPAVA — 5 grafos
#    deliberadamente inválidos de um adotante viraram 5 HARD no dia 1 da adoção dele.
# ⚠️ E o material DIDÁTICO (docs/materials/) também sai (2026-10-06): dado fictício não é conhecimento.
else files="$(cd "${ROOT}" && git ls-files '*.kg.yaml' 2>/dev/null | bash "${_KFP}" --filter-knowledge | sed "s|^|${ROOT}/|")"; fi
[ -n "${files}" ] || { echo "kg-corpus-grep: FAIL-LOUD — nenhum .kg.yaml no corpus (${ROOT}); não devolvo '0 achados' por corpus vazio" >&2; exit 2; }
LIST="$(mktemp)"; trap 'rm -f "${LIST}"' EXIT; printf '%s\n' "${files}" > "${LIST}"
# a lista vai por ARQUIVO, não por pipe: o heredoc do python abaixo É o stdin (bug medido no 1º dogfood: "0 grafos")
python3 - "${JSON}" "${ALL}" "${LIST}" "${PHRASE}" "${TOP:-0}" "${TERMS[@]}" <<'PY'
import sys,re,json,os
json_out=sys.argv[1]=="1"; all_status=sys.argv[2]=="1"
# ⚠️ argv[4] e o flag PHRASE; os termos comecam em argv[5]. Em modo frase os termos NAO sao
#    separados pelo chamador, entao a lista tem UM elemento e o casamento por substring ja e
#    o casamento de frase que se quer — o flag existe para o RELATORIO nao mentir sobre o modo.
phrase=sys.argv[4]=="1"; top=int(sys.argv[5] or 0); terms=[t.lower() for t in sys.argv[6:]]
files=[l.strip() for l in open(sys.argv[3],encoding="utf-8") if l.strip()]
hits=[]; graphs=0
for f in files:
    try: txt=open(f,encoding="utf-8",errors="replace").read()
    except Exception: continue
    graphs+=1
    g=os.path.basename(f)[:-8]
    node=None
    for line in txt.split("\n"):
        m=re.match(r'^\s*-\s+id:\s*(\S+)',line)
        if m:
            if node: hits.append(node) if node.get("_hit") else None
            node={"grafo":g,"id":m.group(1),"status":"","verified_at":"","source_tier":"","label":"","_hit":False}
            if any(t in node["id"].lower() for t in terms): node["_hit"]=True
            continue
        # ── CHAVE DE TOPO ENCERRA O NÓ (bug reportado pelo adotante `sge`, 2026-09-24) ──────
        # O loop abria um nó em `- id:` e engolia todo `label:` seguinte — inclusive os da seção
        # `edges:`, que também tem `- from:`/`label:`. Consequência medida: o ÚLTIMO nó de `nodes:`
        # herdava o label de CADA aresta e terminava com o da última, e qualquer termo presente no
        # label de qualquer aresta marcava `_hit` nele. Isso não é cosmético: o corpus é o PASSO 1
        # da skill `onion-research` ("corpus primeiro"), então um label trocado ali entra no Scope,
        # no Elenxo e no write(KG). A REGRA 82 (Os dois leitores do corpus CONCORDAM sobre quem é
        # nó) não pegou porque ela compara IDS — quem é nó — e não os CAMPOS de cada nó.
        # Qualquer chave sem indentação (`edges:`, `meta:`) fecha o nó corrente.
        # A 1ª cura fechava o nó em QUALQUER chave sem indentação. Funciona no schema real (todo
        # `.kg.yaml` desta casa tem `nodes:`/`edges:` no topo), mas trata INDENTAÇÃO e não SEÇÃO — com
        # `graph: / nodes: / edges:` aninhados o bug sobrevive idêntico. Achado por passada
        # adversarial, e o reparo é fechar em qualquer chave `edges:`/`meta:` QUALQUER QUE SEJA a
        # indentação dela, mais a regra antiga para as chaves de topo. Assim a guarda cobre o que ela
        # diz cobrir em vez de depender de o corpus nunca aninhar.
        if re.match(r'^\s*(edges|meta):\s*$',line) or re.match(r'^\S',line):
            if node and node.get("_hit"): hits.append(node)
            node=None
            continue
        if node is None: continue
        # ⚠️ `impact` e `confidence` ENTRAM por defeito medido (juiz do radar E3, rodada 6,
        # 2026-10-03): a saída imprimia `tier=` e NÃO imprimia os dois, e eu tratei três nós tier 9
        # — DOIS com impact 2 e um com confidence 0,4 e auto-rótulo "informação próxima de zero" —
        # como COBERTURA SELADA de seis versões do Claude Code, isentando-me de medi-las. O juiz
        # provou a falha colhendo um item de dentro da janela que eu declarei coberta.
        # A LIÇÃO QUE A COLUNA CARREGA: tier alto é qualidade da FONTE, nunca extensão da COBERTURA.
        # Quem usa o corpus para decidir o que NÃO medir precisa ler o quanto ele mediu — e esta cura
        # faz essa leitura acontecer por DEFAULT, em vez de depender de eu abrir o grafo.
        km=re.match(r'^\s*(status|verified_at|source_tier|impact|confidence|label):\s*(.*)$',line)
        if km:
            k,v=km.group(1),km.group(2).strip().strip("'\"")
            node[k]=v
            if k=="label" and any(t in v.lower() for t in terms): node["_hit"]=True
    if node and node.get("_hit"): hits.append(node)
if not all_status: hits=[h for h in hits if h["status"] not in ("refuted","superseded")]
for h in hits: h.pop("_hit",None)
if json_out:
    # ⚠️ `--json` com aviso em stderr QUEBRA quem captura `2>&1` (achado do Elenxo do PR #909): a
    #    linha de aviso precede o `{` e o payload deixa de ser JSON valido. `2>&1` e a convencao da
    #    casa nas diretivas injetadas, logo era armadilha armada. O aviso vai DENTRO do payload.
    print(json.dumps({"graphs":graphs,"terms":terms,"mode":("phrase" if phrase else "terms"),"hits":hits},ensure_ascii=False,indent=1)); sys.exit(0)
print(f"# corpus: {graphs} grafos · {'FRASE' if phrase else 'termos'}: {', '.join(terms)} · {len(hits)} nó(s)")
# ⚠️ ZERO NAO E RESULTADO (a mesma clausula que o forge-census declara, 2026-10-03): um `0 no(s)`
#    sobre corpus POPULADO quase nunca significa "o corpus nao sabe"; significa termo que nenhum
#    `id` nem `label` contem. Deixar o zero nu convida a conclusao de que o tema e inedito — e foi
#    exatamente o que aconteceu, com 120 grafos na mao.
if not hits and graphs:
    print(f"# ⚠️ ZERO sobre {graphs} grafos POPULADOS — zero NAO e resultado. O que checar, nesta ordem:")
    print("#    1. termo casa `id` ou `label` por SUBSTRING (sem stemming): 'laco' casa 'relacoes'; 'raio-X' nao casa nada")
    print("#    2. a busca e OR entre termos: um termo generico a mais AMPLIA, nunca restringe")
    print("#    3. status `refuted`/`superseded` sao ocultos por default — repita com --all-status")
    if phrase:
        print("#    3b. MODO FRASE: o casamento e LITERAL — pontuacao, acento e ordem contam. Tente os termos soltos")
    print("#    4. so entao conclua ausencia, e registre a LACUNA como no (nunca como silencio)")
# o corte acontece AQUI, onde o total ainda e conhecido — e ele se declara ao final
_shown = hits[:top] if top else hits
for h in _shown:
    print(f"{h['grafo']}\t{h['id']}\t{h['status'] or '-'}\t{h['verified_at'] or '-'}"
          f"\ttier={h.get('source_tier') or '-'}\timp={h.get('impact') or '-'}"
          f"\tconf={h.get('confidence') or '-'}\t{h['label'][:160]}")
if top and len(hits) > top:
    print(f"# ⚠️ LISTA CORTADA: {len(_shown)} de {len(hits)} nós acima (ordem do corpus, NAO por atenção).")
    print(f"#    Os {len(hits) - len(_shown)} restantes NAO estão aqui e NAO são zero. Para o conjunto,")
    print("#    repita sem --top; para estreitar de verdade, use termos mais específicos ou --phrase.")
PY
