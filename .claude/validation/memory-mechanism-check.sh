#!/usr/bin/env bash
# memory-mechanism-check.sh — a memória virou mecanismo? Consulta o grafo dos princípios e responde por achados.
#
# Por que existe (SAC-597, 2026-11-29): o maestro relembrava regras já dadas (2,9 por dia em 14 dias), porque a memória
# carregada corta as descrições e um princípio sem mecanismo depende de alguém lembrar. O grafo
# docs/onion/graph/memory-mechanisms-2026-11.kg.yaml é a fonte única; este checador é a consulta, desenhada pela kg-ssot
# no piloto e trazida para o core. O pulso da batuta (baton-pulse.sh) o chama a cada batida, como AVISO: o laço testa
# «de tempos em tempos» sem bloquear ninguém.
#
# Três achados, uma linha TSV cada (classe em inglês, para máquina):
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
#
# Uso:  bash .claude/validation/memory-mechanism-check.sh [--today AAAA-MM-DD] [--summary [--if-changed ARQ]] [grafo ...]
#       sem grafo, lê o grafo canônico do repo do script (não o do diretório atual). --summary imprime UMA linha (a que
#       o pulso mostra); com --if-changed ARQ, só a imprime quando difere da guardada em ARQ, e a guarda (o --quiet do
#       /loop fala quando muda). Evento refutado ou superado não conta como ocorrência.
# TETO declarado: «fechar a classe» é exigido da CURA de recorrência (claim); para o MECANISMO de um princípio (rule),
#       um artifact confirmed que cobre parte basta, e a parte que falta mora numa question aberta (convenção do piloto).
# rc:   0 = sem achado · 1 = com achado · 2 = não pôde julgar (grafo ausente, python3/PyYAML faltando, opção ruim).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DEFAULT_GRAPH="${ROOT}/docs/onion/graph/memory-mechanisms-2026-11.kg.yaml"
TODAY=""; SUMMARY="0"; IFCH=""; GRAPHS=()
while [ "$#" -gt 0 ]; do
  case "$1" in
    --today) [ "$#" -ge 2 ] || { echo "memory-mechanism-check: --today pede AAAA-MM-DD" >&2; exit 2; }; TODAY="$2"; shift ;;
    --summary) SUMMARY="1" ;;
    --if-changed) [ "$#" -ge 2 ] || { echo "memory-mechanism-check: --if-changed pede um arquivo" >&2; exit 2; }; IFCH="$2"; shift ;;
    -h|--help) sed -n '2,28p' "${BASH_SOURCE[0]}"; exit 0 ;;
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

PYTHONDONTWRITEBYTECODE=1 python3 -I -B - "${TODAY}" "${SUMMARY}" "${IFCH}" "${ROOT}" "${GRAPHS[@]}" <<'PY'
import datetime, os, re, sys
try:
    import yaml
except ImportError:
    print("memory-mechanism-check: PyYAML ausente — não julguei", file=sys.stderr); sys.exit(2)

today_s, summary, ifch, root, paths = sys.argv[1], sys.argv[2] == "1", sys.argv[3], sys.argv[4], sys.argv[5:]
try:
    today = datetime.date.fromisoformat(today_s) if today_s else datetime.datetime.now(datetime.timezone.utc).date()
except ValueError:
    print(f"memory-mechanism-check: --today inválido: {today_s}", file=sys.stderr); sys.exit(2)

nodes, edges = {}, []
for p in paths:
    try:
        with open(p, encoding="utf-8") as fh:
            d = yaml.safe_load(fh) or {}
    except (OSError, yaml.YAMLError) as exc:
        print(f"memory-mechanism-check: não li {p}: {exc}", file=sys.stderr); sys.exit(2)
    if not isinstance(d, dict) or not isinstance(d.get("nodes"), list):
        print(f"memory-mechanism-check: {p} sem lista nodes: — não julguei", file=sys.stderr); sys.exit(2)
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

if summary:
    from collections import Counter
    c = Counter(k for k, _ in found)
    parts = ", ".join(f"{c[k]} {k}" for k in ("principle-without-mechanism", "metric-without-recent-measure", "metric-verified-at-mismatch", "recurrence-without-cure") if c[k])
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
