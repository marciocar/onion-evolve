#!/usr/bin/env bash
# memory-mechanism-check.sh — a memória virou mecanismo? Consulta o grafo dos princípios e responde por achados.
#
# Por que existe (SAC-597, 2026-11-29): o maestro relembrava regras já dadas (2,9 por dia em 14 dias), porque a memória
# carregada corta as descrições e um princípio sem mecanismo depende de alguém lembrar. O grafo
# docs/onion/graph/memory-mechanisms-2026-11.kg.yaml é a fonte única; este checador é a consulta, desenhada pela kg-ssot
# no piloto e trazida para o core. O pulso da batuta (baton-pulse.sh) o chama a cada batida, como AVISO: o laço testa
# «de tempos em tempos» sem bloquear ninguém.
#
# Doze achados, uma linha TSV cada (classe em inglês, para máquina):
#   principle-without-mechanism   rule/policy sem `artifact CONSTRAINS` vindo de artifact confirmed ou done. Um artifact
#                                 open (mecanismo ainda em PR) não conta; ele sai citado como pendente.
#   metric-without-recent-measure nó com reverify_every (duração ISO 8601, o campo do contrato: P7D, P2W, P1M) cuja
#                                 medida mais nova (evidence TRACES_TO ele, não superada por SUPERSEDES, pelo valid_from)
#                                 é mais velha que a cadência, ou que não tem medida; cadência ilegível também é achado.
#   metric-verified-at-mismatch   o `verified_at` da métrica não é a data da evidence mais nova (ou falta). É ele que o
#                                 `kg_validate --due` e o `kg_query --due` nativos leem: a cada medida nova, a evidence
#                                 entra com SUPERSEDES da anterior (a série) e o verified_at da métrica sobe para a data
#                                 dela (o vencimento). Este achado confere que as duas coisas andaram juntas.
#   recurrence-without-cure       claim com 3 ou mais `event SUPPORTS` e sem cura que valha: artifact confirmed ou done,
#                                 CONSTRAINS o claim, com valid_from, e NENHUM evento depois dele. Só a cura que fecha a
#                                 classe inteira é confirmed (a parcial fica open e sai citada como parcial); evento depois
#                                 da cura confirmed diz que ela não pegou (o lembrete voltou com o mecanismo no ar).
#   memory-without-node           memória de feedback (`type: feedback` no frontmatter) da pasta de memória do projeto cujo
#                                 nome de arquivo (sem .md) não está no MAPA LOCAL memória→nó (SAC-1235, 2026-12-14: 147
#                                 de 167 estavam fora, e o checador não as via). O mapa fica FORA do repo, que é público, porque
#                                 o nome da memória pode contar postura de segurança: --memory-map FILE, ou ONION_MEMORY_MAP, ou
#                                 ${XDG_STATE_HOME:-~/.local/state}/onion/memory-graph-map.tsv (nome<TAB>id_do_nó, # comenta,
#                                 permissão 0600). O grafo guarda só `x_memory_count` no nó. Lê SÓ o nome do arquivo e o frontmatter, e
#                                 parte das memórias tem frontmatter que não é YAML válido; o corpo nunca é decodificado nem julgado. A pasta:
#                                 --memory-dir DIR, ou ONION_MEMORY_DIR, ou a do Claude Code para o worktree principal
#                                 (${CLAUDE_CONFIG_DIR:-~/.claude}/projects/<caminho com não-alfanuméricos trocados por ->/memory).
#                                 Pasta padrão ausente (o CI) → o achado não roda e o checador DIZ isso (stderr; no --summary,
#                                 «memórias não lidas» na linha); pasta pedida e ausente, ou sem permissão de leitura → rc 2.
#                                 --no-memory desliga o achado (e recusa junto com --memory-dir). O tipo é o `type`
#                                 da raiz, ou o filho direto de `metadata`, lido como YAML (por linha se não for YAML válido); a caixa não importa; o nome no
#                                 mapa pode trazer .md. O mapa é do grafo canônico: com grafo avulso, use --no-memory. A saída
#                                 detalhada traz nome de memória: é para a máquina local, nunca para log público.
#   memory-map-missing            a pasta de memória foi lida e o mapa não: lacuna DECLARADA (com quantas memórias de feedback
#                                 ficaram sem julgar), nunca zero.
#   memory-map-dangling           linha do mapa que aponta um nó que o grafo não tem. memory-map-bad-line: linha sem 2 campos.
#   memory-map-stale              linha do mapa cuja memória não existe mais na pasta (nem nas subpastas, como archive/).
#   memory-count-drift            o `x_memory_count` do nó difere do número de memórias que o mapa põe nele.
#   memory-name-in-graph          CATRACA: campo `x_memor*` em qualquer nível do grafo, salvo `x_memory_count` inteiro >= 0 (o
#                                 `x_memories` levava o nome ao repo público). Quem REPROVA no CI é a bancada, família
#                                 memory_mechanism, caso (a), sobre o grafo real; no pulso é aviso. Limite: nome escrito em
#                                 texto (label, id, outro campo) não é visto, porque o CI não tem a lista dos nomes.
#   memory-unjudged               arquivo da pasta de memória que o checador NÃO conseguiu julgar: ilegível,
#                                 frontmatter fora de UTF-8 ou sem o 2º --- em 200 linhas, ou `type` sem valor de texto.
#   Classe de cada memória (--memory-classes, uma linha TSV por classe), pelo nó que a hospeda, nesta precedência:
#     superada (nó superseded/refuted) > ja-mecanismo (artifact confirmed/done) > nucleo (rule com x_core_order) >
#     pode-virar-mecanismo (o resto: question, claim, artifact open, rule fora do núcleo) > sem-no.
#
# Uso:  bash .claude/validation/memory-mechanism-check.sh [--today AAAA-MM-DD] [--summary [--if-changed ARQ]]
#            [--memory-dir DIR | --no-memory] [--memory-classes] [grafo ...]
#       sem grafo, lê o grafo canônico do repo do script (não o do diretório atual). --summary imprime UMA linha (a que
#       o pulso mostra); com --if-changed ARQ, só a imprime quando difere da guardada em ARQ, e a guarda (o --quiet do
#       /loop fala quando muda). Evento refutado ou superado não conta como ocorrência.
# TETO declarado: «fechar a classe» é exigido da CURA de recorrência (claim); para o MECANISMO de um princípio (rule),
#       um artifact confirmed que cobre parte basta, e a parte que falta mora numa question aberta (convenção do piloto).
# rc:   0 = sem achado · 1 = com achado · 2 = não pôde julgar (grafo ausente, python3/PyYAML faltando, opção ruim).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DEFAULT_GRAPH="${ROOT}/docs/onion/graph/memory-mechanisms-2026-11.kg.yaml"
TODAY=""; SUMMARY="0"; IFCH=""; GRAPHS=(); MEMDIR=""; MEMMODE="default"; CLASSES="0"; NOMEM="0"; MEMMAP=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --today) [ "$#" -ge 2 ] || { echo "memory-mechanism-check: --today pede AAAA-MM-DD" >&2; exit 2; }; TODAY="$2"; shift ;;
    --summary) SUMMARY="1" ;;
    --if-changed) [ "$#" -ge 2 ] || { echo "memory-mechanism-check: --if-changed pede um arquivo" >&2; exit 2; }; IFCH="$2"; shift ;;
    --memory-dir) [ "$#" -ge 2 ] || { echo "memory-mechanism-check: --memory-dir pede uma pasta" >&2; exit 2; }; MEMDIR="$2"; MEMMODE="asked"; shift ;;
    --no-memory) NOMEM="1" ;;
    --memory-classes) CLASSES="1" ;;
    --memory-map) [ "$#" -ge 2 ] || { echo "memory-mechanism-check: --memory-map pede um arquivo" >&2; exit 2; }; MEMMAP="$2"; shift ;;
    -h|--help) sed -n '2,/^# rc:/p' "${BASH_SOURCE[0]}"; exit 0 ;;
    -*) echo "memory-mechanism-check: opção desconhecida: $1" >&2; exit 2 ;;
    *) GRAPHS+=("$1") ;;
  esac
  shift
done
[ "${#GRAPHS[@]}" -gt 0 ] || GRAPHS=("${DEFAULT_GRAPH}")
for g in "${GRAPHS[@]}"; do
  [ -f "${g}" ] || { echo "memory-mechanism-check: grafo ausente: ${g} — não julguei (não é zero achado)" >&2; exit 2; }
done
command -v python3 >/dev/null 2>&1 || { echo "memory-mechanism-check: python3 ausente — não julguei" >&2; exit 2; }
# a pasta de memória: pedida (flag ou ONION_MEMORY_DIR) tem de existir; a padrão é a do worktree PRINCIPAL (a memória do
# Claude Code é por projeto, e o worktree de feature codificaria outro caminho)
if [ "${NOMEM}" = "1" ] && [ "${MEMMODE}" = "asked" ]; then echo "memory-mechanism-check: --no-memory e --memory-dir se excluem" >&2; exit 2; fi
[ "${NOMEM}" = "1" ] && MEMMODE="off"
if [ "${CLASSES}" = "1" ] && [ "${SUMMARY}" = "1" ]; then echo "memory-mechanism-check: --memory-classes e --summary se excluem" >&2; exit 2; fi
[ -n "${MEMMAP}" ] || MEMMAP="${ONION_MEMORY_MAP:-${XDG_STATE_HOME:-${HOME:-}/.local/state}/onion/memory-graph-map.tsv}"
if [ "${MEMMODE}" = "default" ] && [ -n "${ONION_MEMORY_DIR:-}" ]; then MEMDIR="${ONION_MEMORY_DIR}"; MEMMODE="asked"; fi
if [ "${MEMMODE}" = "default" ]; then
  _main="$(git -C "${ROOT}" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" && _main="$(dirname "${_main}")" || _main="${ROOT}"
  MEMDIR="${CLAUDE_CONFIG_DIR:-${HOME:-}/.claude}/projects/$(printf '%s' "${_main}" | sed 's/[^A-Za-z0-9]/-/g')/memory"
  [ -d "${MEMDIR}" ] || MEMMODE="absent"
elif [ "${MEMMODE}" = "asked" ] && [ ! -d "${MEMDIR}" ]; then
  echo "memory-mechanism-check: pasta de memória pedida e ausente: ${MEMDIR} — não julguei" >&2; exit 2
fi
if [ "${MEMMODE}" = "asked" ] || [ "${MEMMODE}" = "default" ]; then
  { [ -r "${MEMDIR}" ] && [ -x "${MEMDIR}" ]; } || { echo "memory-mechanism-check: pasta de memória sem permissão de leitura: ${MEMDIR} — não julguei" >&2; exit 2; }
fi

PYTHONDONTWRITEBYTECODE=1 python3 -I -B - "${TODAY}" "${SUMMARY}" "${IFCH}" "${ROOT}" "${MEMMODE}" "${MEMDIR}" "${CLASSES}" "${MEMMAP}" "${GRAPHS[@]}" <<'PY'
import datetime, glob, os, re, sys
try:
    import yaml
except ImportError:
    print("memory-mechanism-check: PyYAML ausente — não julguei", file=sys.stderr); sys.exit(2)

today_s, summary, ifch, root = sys.argv[1], sys.argv[2] == "1", sys.argv[3], sys.argv[4]
memmode, memdir, classes, memmap, paths = sys.argv[5], sys.argv[6], sys.argv[7] == "1", sys.argv[8], sys.argv[9:]
try:
    today = datetime.date.fromisoformat(today_s) if today_s else datetime.datetime.now(datetime.timezone.utc).date()
except ValueError:
    print(f"memory-mechanism-check: --today inválido: {today_s}", file=sys.stderr); sys.exit(2)

nodes, edges, docs = {}, [], []
for p in paths:
    try:
        with open(p, encoding="utf-8") as fh:
            d = yaml.safe_load(fh) or {}
    except (OSError, yaml.YAMLError) as exc:
        print(f"memory-mechanism-check: não li {p}: {exc}", file=sys.stderr); sys.exit(2)
    if not isinstance(d, dict) or not isinstance(d.get("nodes"), list):
        print(f"memory-mechanism-check: {p} sem lista nodes: — não julguei", file=sys.stderr); sys.exit(2)
    docs.append(d)
    for n in d["nodes"]:
        if isinstance(n, dict) and n.get("id"): nodes[n["id"]] = n
    edges.extend(e for e in (d.get("edges") or []) if isinstance(e, dict))

DEAD = ("superseded", "refuted")
LIVE = ("confirmed", "done")
def ntype(i): return nodes.get(i, {}).get("node_type")
def day(n):
    s = str(n.get("valid_from") or "")[:10]
    try: return datetime.date.fromisoformat(s)
    except ValueError: return None
def into(nid, et, src_type):
    return [e["from"] for e in edges if e.get("to") == nid and e.get("edge_type") == et and ntype(e.get("from")) == src_type]

found = []
# 1. princípio sem mecanismo
for nid, n in nodes.items():
    if n.get("node_type") not in ("rule", "policy") or n.get("status") in DEAD: continue
    mech = into(nid, "CONSTRAINS", "artifact")
    if not any(nodes[m].get("status") in LIVE for m in mech):
        pend = ("\tpendente: " + ", ".join(mech)) if mech else ""
        found.append(("principle-without-mechanism", f"{nid}{pend}"))
# 2. métrica sem medida recente
DAYS = {"D": 1, "W": 7, "M": 30, "Y": 365}
superseded = {e.get("to") for e in edges if e.get("edge_type") == "SUPERSEDES"}
for nid, n in nodes.items():
    if "reverify_every" not in n or n.get("status") in DEAD: continue
    m = re.fullmatch(r"P(\d+)([DWMY])", str(n.get("reverify_every") or ""))
    if not m:
        found.append(("metric-without-recent-measure", f"{nid}\tcadencia ilegivel: {n.get('reverify_every')!r}")); continue
    cad = int(m.group(1)) * DAYS[m.group(2)]
    ds = [day(nodes[e]) for e in into(nid, "TRACES_TO", "evidence") if e not in superseded and nodes[e].get("status") not in DEAD]
    ds = [x for x in ds if x]
    last = max(ds) if ds else None
    if last is None or last + datetime.timedelta(days=cad) < today:
        found.append(("metric-without-recent-measure", f"{nid}\tultima={last or 'nenhuma'}\tcadencia={cad}d"))
    va = str(n.get("verified_at") or "")[:10]
    if last is not None and va != str(last):
        found.append(("metric-verified-at-mismatch", f"{nid}\tverified_at={va or 'ausente'}\tevidencia_mais_nova={last}"))
# 3. recorrência com 3+ ocorrências sem cura que valha
for nid, n in nodes.items():
    if n.get("node_type") != "claim" or n.get("status") in DEAD: continue
    evs = [e for e in into(nid, "SUPPORTS", "event") if nodes[e].get("status") not in DEAD]
    if len(evs) < 3: continue
    last_ev = max((x for x in (day(nodes[e]) for e in evs) if x), default=None)
    cures, failed, partial = [], [], []
    for a in into(nid, "CONSTRAINS", "artifact"):
        an = nodes[a]
        if an.get("status") not in LIVE:
            partial.append(a); continue
        since = day(an)
        if since is None: failed.append(f"{a}(sem valid_from)")
        elif last_ev is not None and last_ev > since: failed.append(f"{a}(lembrete em {last_ev} depois de {since})")
        else: cures.append(a)
    if not cures:
        note = ("\tcura que não pegou: " + ", ".join(failed)) if failed else ""
        note += ("\tcura parcial (open): " + ", ".join(partial)) if partial else ""
        found.append(("recurrence-without-cure", f"{nid}\tocorrencias={len(evs)}{note}"))

# 4. memória de feedback sem nó: só o nome do arquivo e o frontmatter, lido por linha; o corpo nunca é lido além do 2º ---
# 4a. catraca: o grafo público nunca leva o nome do arquivo de memória (roda sempre, CI incluso)
def is_count(v): return isinstance(v, int) and not isinstance(v, bool) and v >= 0
def name_keys(o, where):
    """Campos x_memor* em qualquer nível; só x_memory_count inteiro >= 0 é aceito. Devolve o lugar, nunca o valor."""
    if isinstance(o, dict):
        here = str(o.get("id") or where)
        for k, v in o.items():
            if str(k).lower().startswith("x_memor") and not (k == "x_memory_count" and is_count(v)): yield f"{here}\t{k}"
            else: yield from name_keys(v, here if o.get("id") else str(k))
    elif isinstance(o, list):
        for v in o: yield from name_keys(v, where)
for d in docs:
    for v in name_keys(d, "raiz"): found.append(("memory-name-in-graph", v))
def mem_type(path):
    """O tipo pelo frontmatter, em bytes e linha a linha até o 2º --- (o corpo nunca é decodificado nem julgado):
    None = não é memória tipada; "?" = não pude julgar (ver memory-unjudged no cabeçalho)."""
    lines = []
    try:
        with open(path, "rb") as fh:
            if fh.readline().removeprefix(b"\xef\xbb\xbf").strip() != b"---": return None
            for _ in range(200):
                raw = fh.readline()
                if not raw: return "?"
                if raw.strip() == b"---": break
                lines.append(raw.decode("utf-8"))
            else: return "?"
    except (OSError, UnicodeDecodeError):
        return "?"
    def word(v): return (v.strip().lower() or "?") if isinstance(v, str) else "?"
    try:
        fm = yaml.load("".join(lines), Loader=yaml.BaseLoader)  # BaseLoader: só texto, lista e mapa
        if isinstance(fm, dict):
            if "type" in fm: return word(fm["type"])
            meta = fm.get("metadata")
            return word(meta["type"]) if isinstance(meta, dict) and "type" in meta else None
    except (yaml.YAMLError, ValueError, TypeError, RecursionError):
        pass
    # frontmatter que não é YAML válido: por linha; dentro de metadata: vale só o primeiro nível de recuo
    top, nested, block, depth = None, None, None, None
    for line in lines:
        m = re.match(r"(\s*)([A-Za-z_][\w-]*):\s*[\"']?([A-Za-z_-]*)", line)
        if not m: continue
        ind, key, val = len(m.group(1)), m.group(2), m.group(3).lower() or "?"
        if ind == 0:
            block, depth = key, None
            if key == "metadata" and "{" in line and nested is None: nested = "?"
        elif depth is None: depth = ind
        if key != "type": continue
        if ind == 0 and top is None: top = val
        elif block == "metadata" and ind == depth and nested is None: nested = val
    return top or nested
mems = []
if memmode in ("default", "asked"):
    for p in sorted(glob.glob(os.path.join(memdir, "*.md"))):
        if os.path.basename(p) == "MEMORY.md": continue
        t = mem_type(p)
        if t == "?": found.append(("memory-unjudged", os.path.basename(p)[:-3]))
        elif t == "feedback": mems.append(os.path.basename(p)[:-3])
# 4b. o mapa local nome→nó: só se lê quando a pasta de memória foi lida
hosted, mapread = {}, False
if memmode in ("default", "asked"):
    try:
        with open(memmap, encoding="utf-8-sig") as fh:
            for ln, line in enumerate(fh, 1):
                if not line.strip() or line.lstrip().startswith("#"): continue
                parts = [x.strip() for x in line.rstrip("\n").split("\t")]
                if len(parts) != 2 or not all(parts): found.append(("memory-map-bad-line", str(ln))); continue
                slug, nid = parts[0].removesuffix(".md"), parts[1]
                if nid not in nodes: found.append(("memory-map-dangling", f"{slug}\t{nid}")); continue
                if nid not in hosted.setdefault(slug, []): hosted[slug].append(nid)
        mapread = True
    except (OSError, UnicodeDecodeError) as exc:
        found.append(("memory-map-missing", f"{memmap}\t{type(exc).__name__}\t{len(mems)} memória(s) de feedback sem julgar"))
    if mapread:
        from collections import Counter
        per = Counter(n for ns in hosted.values() for n in ns)
        for nid, n in nodes.items():
            want = n.get("x_memory_count", 0)
            if not is_count(want): continue  # já acusado pela catraca
            if want != per[nid]: found.append(("memory-count-drift", f"{nid}\tgrafo={want}\tmapa={per[nid]}"))
        files = {os.path.basename(p)[:-3] for p in glob.glob(os.path.join(memdir, "**", "*.md"), recursive=True)}
        for slug in hosted:
            if slug not in files: found.append(("memory-map-stale", slug))
        for slug in mems:
            if slug not in hosted: found.append(("memory-without-node", slug))
elif memmode == "absent" and not summary and not classes:
    print("memory-mechanism-check: pasta de memória do projeto ausente — memory-without-node não julgado (use --memory-dir)", file=sys.stderr)
def mem_class(slug):
    ns = [nodes[i] for i in hosted.get(slug, [])]
    if not ns: return "sem-no"
    if any(n.get("status") in DEAD for n in ns): return "superada"
    if any(n.get("node_type") == "artifact" and n.get("status") in LIVE for n in ns): return "ja-mecanismo"
    if any(n.get("node_type") == "rule" and n.get("x_core_order") is not None for n in ns): return "nucleo"
    return "pode-virar-mecanismo"
if classes:
    if memmode not in ("default", "asked") or not mapread:
        print("memory-mechanism-check: --memory-classes sem pasta de memória ou sem o mapa local — não julguei", file=sys.stderr); sys.exit(2)
    from collections import Counter
    c = Counter(mem_class(s) for s in mems)
    for k in ("ja-mecanismo", "pode-virar-mecanismo", "nucleo", "superada", "sem-no"): print(f"{k}\t{c[k]}")
    sys.exit(1 if c["sem-no"] else 0)

if summary:
    from collections import Counter
    c = Counter(k for k, _ in found)
    parts = ", ".join(f"{c[k]} {k}" for k in ("principle-without-mechanism", "metric-without-recent-measure", "metric-verified-at-mismatch", "recurrence-without-cure", "memory-without-node", "memory-unjudged", "memory-map-missing", "memory-map-dangling", "memory-map-bad-line", "memory-map-stale", "memory-count-drift", "memory-name-in-graph") if c[k])
    if memmode == "absent": parts = (parts + ", " if parts else "") + "memórias não lidas (pasta ausente)"
    src = ", ".join(os.path.relpath(os.path.abspath(p), root) for p in paths)
    line = f"memory-mechanism-check: {len(found)} achado(s)" + (f" ({parts})" if parts else "") + f" · {src} · detalhe: bash .claude/validation/memory-mechanism-check.sh"
    if ifch:
        try:
            with open(ifch, encoding="utf-8") as fh: prev = fh.read().strip()
        except OSError: prev = None
        if prev != line:
            print(line)
            try:
                os.makedirs(os.path.dirname(os.path.abspath(ifch)), exist_ok=True)
                with open(ifch, "w", encoding="utf-8") as fh: fh.write(line + "\n")
            except OSError as exc:
                print(f"memory-mechanism-check: não gravei {ifch}: {exc}", file=sys.stderr)
    else:
        print(line)
else:
    for k, v in found: print(f"{k}\t{v}")
sys.exit(1 if found else 0)
PY
