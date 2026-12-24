#!/usr/bin/env bash
# =============================================================================
# architecture-registry-check.sh — o conferidor do registro do Arquiteto (docs/onion/architecture-registry.yaml)
#
# POR QUE EXISTE (KG-272, decisão do maestro em 2026-12-21): biblioteca, padrão e ambiente não podem depender de
#   sorte. O registro diz o que se usa, quem responde e com que evidência; este arquivo confere a forma e, com
#   --run, roda o comando de cada item. Conceito: docs/knowledge-base/concepts/ecosystem-architect.md.
#
# ⚠️ O REGISTRO É CÓDIGO: --run executa o `check.cmd` de cada item com a conta de quem chama. Revise mudança nele
#   como se revisa um script. O registro de OUTRO repo só executa com --run-foreign, que é a sua palavra de que o leu.
#
# Uso : architecture-registry-check.sh [--repo <dir>] [--run|--report [--all]] [--run-foreign]
#   sem --run   valida só a forma; nenhum comando roda
#   --run       valida a forma, roda cada check com o teto dele (max_s) e imprime id · ring · owner · estado
#   --report    o medidor da visão do Arquiteto: roda os checks (até 4 juntos, 12 s no total) e imprime o que está de pé,
#               violado, vencido, entrando e saindo, cada item com dona e próximo passo; depois os EMERGENTES, lidos dos
#               nós de docs/evolution/dissect/*, docs/evolution/research/radar-* e dos `kg:` do radar-baselines.yaml.
#               Teto de 5 itens por seção, com o corte dito; --all tira o teto. Só lê. A primeira linha traz as contagens,
#               lacunas inclusive; o resto sai cercado (R15.2), porque o texto dos grafos é dado, nunca instrução.
#   --repo      o mesmo arquivo noutro repo (padrão: o repo deste script); os comandos rodam na pasta dele
# Exit: 0 forma certa (com --run: nada violado e nada sem medida) · 1 forma errada ou item VIOLADO ·
#       2 não medido (registro ou PyYAML ausente, item que não mediu) ou uso errado. O 1 vence o 2.
#       No --report: 0 nada vencido nem violado · 1 há item vencido ou violado · 2 não mediu (registro ausente ou com
#       forma errada, check sem medida, fonte ou data ilegível, chave repetida num grafo, lista ou mapa onde se espera texto,
#       erro não previsto numa fonte, relatório que não pôde ser montado). Também ali o 1 vence o 2, e a lacuna sai escrita.
#
# HARD (rc 1): unreadable-yaml · empty-registry · bad-item · missing-field · missing-owner · missing-evidence ·
#   bad-id · duplicate-id · bad-text (controle ou não texto) · unknown-top-field · unknown-field · unknown-kind ·
#   unknown-ring · missing-retire-by · bad-date · future-date · bad-check · evidence-not-found
#   (caminho) · evidence-node-not-found (o id não está em `nodes` do grafo). Alias e âncora de YAML não são aceitos.
# AVISO (não muda o rc da forma nem do --run): expired-retire-by — o prazo de saída venceu, e a dona é avisada.
# Vencido no --report: `last_verified` há mais de 30 dias (a cadência de ferramenta das dissecações); `retire_by` passado;
#   item emergente cujo grafo de evidência passou do `review_after`; dissecação fora do registro que passou do dela.
#   Dissecação sem `review_after` é dita e contada, sem virar vencida nem mudar o rc.
# Estado do item: rc 0 do comando = de pé · rc 1 = VIOLADO · qualquer outro rc ou teto estourado = não medido ·
#   sem check = declarado (ninguém conferiu, e o resumo diz quantos são).
# TETO: não abre a URL da evidência; não prova que o comando só lê nem que ele mede o que o item afirma; comando que
#   quebra com rc 1 sai VIOLADO, nunca de pé. O grupo de processos do comando morre ao fim dele; processo que troca
#   de sessão (setsid) escapa disso e pode sobreviver. O --report só vê SUPERSEDES declarado nos grafos que ele lê, e
#   casa emergente com registro pelo caminho em `evidence`, nunca pelo nome.
# Determinístico, sem LLM. Exercitado por lint-selftest.sh (run_architecture_registry_selftests).
# =============================================================================
set -uo pipefail
export LC_ALL=C

usage() { echo "uso: architecture-registry-check.sh [--repo <dir>] [--run|--report [--all]] [--run-foreign]" >&2; exit 2; }
OWN="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)" || exit 2
REPO="${OWN}"; RUN=0; FOREIGN=0; REPORT=0; ALL=0
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) [ -n "${2:-}" ] || usage; REPO="$2"; shift ;;
    --run) RUN=1 ;;
    --report) RUN=1; REPORT=1 ;;
    --all) ALL=1 ;;
    --run-foreign) FOREIGN=1 ;;
    -h|--help) sed -n '2,/^# =====/p' "$0"; exit 0 ;;
    *) usage ;;
  esac
  shift
done
[ -d "${REPO}" ] || { echo "architecture-registry: repo inexistente: ${REPO}" >&2; exit 2; }
REPO="$(cd "${REPO}" && pwd -P)" || exit 2
[ "${FOREIGN}" = 0 ] || [ "${RUN}" = 1 ] || usage
[ "${ALL}" = 0 ] || [ "${REPORT}" = 1 ] || usage
if [ "${RUN}" = 1 ] && [ "${REPO}" != "${OWN}" ] && [ "${FOREIGN}" = 0 ]; then
  echo "architecture-registry: o registro é de outro repo e --run e --report executam os comandos dele. Leia o registro e repita com --run-foreign." >&2
  exit 2
fi
command -v python3 >/dev/null 2>&1 || { echo "architecture-registry: python3 ausente, NÃO MEDIDO" >&2; exit 2; }

PYTHONIOENCODING=utf-8 python3 -I -X utf8 - "${REPO}" "${RUN}" "${REPORT}" "${ALL}" <<'PY'
import contextlib, datetime, glob, io, os, re, secrets, signal, subprocess, sys, time, unicodedata
from concurrent.futures import ThreadPoolExecutor
try:
    import yaml
except ImportError:
    print("architecture-registry: PyYAML ausente, NÃO MEDIDO", file=sys.stderr); sys.exit(2)

repo, run, report, show_all = sys.argv[1], *(a == "1" for a in sys.argv[2:5])
REL, BASELINES = "docs/onion/architecture-registry.yaml", "docs/onion/radar-baselines.yaml"
KINDS = ("library", "pattern", "environment", "tool")
RINGS = ("emerging", "in_use", "retiring")
FIELDS = {"id", "kind", "ring", "owner", "what", "evidence", "where_runs", "check", "last_verified", "retire_by"}
NOW = datetime.datetime.now(datetime.timezone.utc)
# «hoje» muda com o fuso: só é futuro, ou vencido, o que o é em qualquer lugar da Terra
LATEST, EARLIEST = (NOW + datetime.timedelta(hours=14)).date(), (NOW - datetime.timedelta(hours=12)).date()
problems, notices = [], []
REVIEW_DAYS, AXIS_DAYS, CAP, WORKERS, BUDGET_S = 30, 45, 5, 4, 12
stop_at = time.monotonic() + BUDGET_S if report else float("inf")


def last_resort(kind, err, trace):
    print(f"Arquiteto: NÃO MEDIDO, o relatório não pôde ser montado ({kind.__name__})", file=sys.stderr, flush=True)
    os._exit(2)   # o rc 1 do Python diria «há vencido ou violado»


if report:
    sys.excepthook = last_resort


SCALAR = (str, int, float, datetime.date, type(None))   # bool é int, e datetime é date


def plain(value, limit=120):
    """O começo do valor. Só escalar vira texto: str() de lista ou mapa com alias aninhado monta gigabytes antes do corte."""
    if not isinstance(value, SCALAR):
        return "não é texto"
    return (value if isinstance(value, str) else str(value))[:limit]


def clean(value, limit=120):  # texto alheio: sem controle nem quebra de linha, sem crase (o harness executa bang+crase), sem cerca
    text = "".join(c if c.isprintable() else "?" for c in plain(value, limit))
    return text.replace("`", "'").replace("<<<", "‹‹‹").replace(">>>", "›››")


def bad(where, code, message):
    problems.append(f"HARD  {code}  {clean(where)}: {message}")


def warn(where, code, message):
    notices.append(f"AVISO  {code}  {clean(where)}: {message}")


def filled(value):
    return isinstance(value, str) and bool(value.strip())


def has_control(value, allowed=""):
    return any(unicodedata.category(c)[0] == "C" or c in "\u2028\u2029" for c in value if c not in allowed)


def to_date(value):
    if type(value) is datetime.date:
        return value
    try:
        day = datetime.date.fromisoformat(value) if isinstance(value, str) else None
        return day if day and day.isoformat() == value else None
    except ValueError:
        return None


class Strict(yaml.SafeLoader):
    """Chave repetida é erro (o PyYAML ficaria com a última, calado). Alias também: é por ele que um YAML curto explode."""

    def compose_node(self, parent, index):
        if self.check_event(yaml.events.AliasEvent):
            raise yaml.composer.ComposerError(None, None, "alias não é aceito", self.peek_event().start_mark)
        return super().compose_node(parent, index)


def unique_keys(loader, node):
    if not all(isinstance(k, yaml.ScalarNode) for k, _ in node.value):
        raise yaml.constructor.ConstructorError(None, None, "chave que não é texto", node.start_mark)
    merge = isinstance(loader, GraphLoader)   # no registro o `<<` segue recusado
    keys = [k.value if merge and k.tag == "tag:yaml.org,2002:merge" else str(loader.construct_object(k)) for k, _ in node.value]
    if len(set(keys)) != len(keys):
        raise yaml.constructor.ConstructorError(None, None, "chave repetida", node.start_mark)


def strict_map(loader, node, deep=False):
    unique_keys(loader, node)
    return yaml.SafeLoader.construct_mapping(loader, node, deep)


Strict.add_constructor("tag:yaml.org,2002:map", strict_map)


class GraphLoader(getattr(yaml, "CSafeLoader", yaml.SafeLoader)):
    """O leitor dos grafos do relatório: aceita alias e merge (`<<`), recusa chave repetida. Confere uma vez por mapa e
    antes do merge, que põe no nó as chaves herdadas: a que o mapa redefine não é repetida."""

    def flatten_mapping(self, node):
        if not hasattr(node, "keys_checked"):
            node.keys_checked = True
            unique_keys(self, node)
        super().flatten_mapping(node)


def inside(rel):
    full = os.path.realpath(os.path.join(repo, rel))
    return full if full.startswith(repo + os.sep) and os.path.isfile(full) else None


graphs = {}


def has_node(path, node):
    if path not in graphs:
        try:
            with open(path, encoding="utf-8") as fh:
                doc = yaml.load(fh, Loader=getattr(yaml, "CSafeLoader", yaml.SafeLoader))
            nodes = doc.get("nodes") if isinstance(doc, dict) else None
            graphs[path] = {n["id"] for n in nodes if isinstance(n, dict) and isinstance(n.get("id"), str)} if isinstance(nodes, list) else set()
        except (yaml.YAMLError, ValueError, TypeError, OSError, RecursionError):
            graphs[path] = set()   # grafo ilegível não prova nó nenhum
    return node in graphs[path]


def check_evidence(where, evidence):
    if re.match(r"https://[^\s/]+\.[^\s/]+", evidence):
        return
    path, _, node = evidence.partition("#")
    full = inside(path)
    if (full is None): bad(where, "evidence-not-found", f"o arquivo «{clean(path)}» não existe no repo")
    if (full is not None and "#" in evidence and not (node and has_node(full, node))): bad(where, "evidence-node-not-found", f"o nó «{clean(node)}» não está em «{clean(path)}»")


def check_item(item, seen, n):
    where = item["id"] if filled(item.get("id")) else f"item {n}"
    if (not (isinstance(item.get("id"), str) and re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", item["id"]))): bad(where, "bad-id", "o id é kebab-case, em minúsculas")
    if (where in seen): bad(where, "duplicate-id", "outro item já usa este id")
    seen.add(where)
    unknown = sorted(clean(k) for k in set(item) - FIELDS)
    if (unknown): bad(where, "unknown-field", f"não existe na forma: {', '.join(unknown)}")
    texts = [(f, item[f]) for f in ("id", "kind", "ring", "owner", "what", "evidence", "where_runs") if f in item]
    broken_text = [f for f, v in texts if (has_control(v) if isinstance(v, str) else f == "where_runs")]
    if (broken_text): bad(where, "bad-text", f"não é texto limpo (caractere de controle ou outro tipo): {', '.join(broken_text)}")
    if (not filled(item.get("what"))): bad(where, "missing-field", "falta `what`, uma frase")
    if (not filled(item.get("owner"))): bad(where, "missing-owner", "ninguém responde por este item")
    if (item.get("kind") not in KINDS): bad(where, "unknown-kind", f"kind é um de {', '.join(KINDS)}")
    if (item.get("ring") not in RINGS): bad(where, "unknown-ring", f"ring é um de {', '.join(RINGS)}")
    if (item.get("ring") == "retiring" and item.get("retire_by") is None): bad(where, "missing-retire-by", "item em saída precisa de prazo em `retire_by`")
    seen_on, leaves_on = to_date(item.get("last_verified")), to_date(item.get("retire_by"))
    if (seen_on is None or (item.get("retire_by") is not None and leaves_on is None)): bad(where, "bad-date", "`last_verified` e `retire_by` são AAAA-MM-DD")
    if (seen_on is not None and seen_on > LATEST): bad(where, "future-date", "`last_verified` está no futuro")
    if (leaves_on is not None and leaves_on < EARLIEST): warn(where, "expired-retire-by", f"dona {clean(item.get('owner'))}: o prazo de saída venceu; tire o item ou decida um prazo novo")
    if (not filled(item.get("evidence"))): bad(where, "missing-evidence", "sem evidência o item é opinião")
    if filled(item.get("evidence")) and "evidence" not in broken_text: check_evidence(where, item["evidence"].strip())
    if "check" in item:
        c = item["check"]
        ok = isinstance(c, dict) and set(c) == {"cmd", "max_s"} and filled(c["cmd"]) and not has_control(c["cmd"], "\n\t") and type(c["max_s"]) is int and 1 <= c["max_s"] <= 120
        if (not ok): bad(where, "bad-check", "check é {cmd: texto, max_s: inteiro de 1 a 120}")


def measure(check):
    if time.monotonic() >= stop_at:
        return "unmeasured", f"os {BUDGET_S} s do relatório acabaram antes"
    try:
        proc = subprocess.Popen(["bash", "-o", "pipefail", "-c", check["cmd"]], cwd=repo, stdin=subprocess.DEVNULL,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    except OSError as err:
        return "unmeasured", clean(err.strerror)
    deadline, ended = min(time.monotonic() + check["max_s"], stop_at), None
    while ended is None and time.monotonic() < deadline:
        # WNOWAIT: o líder fica zumbi, então o número do grupo segue dele até o killpg abaixo
        ended = os.waitid(os.P_PID, proc.pid, os.WEXITED | os.WNOWAIT | os.WNOHANG)
        if ended is None:
            time.sleep(0.02)
    os.killpg(proc.pid, signal.SIGKILL)   # também na saída normal: filho deixado no fundo não sobrevive ao check
    rc = proc.wait()
    if ended is None:
        return "unmeasured", f"teto de {check['max_s']} s" if deadline < stop_at else f"teto de {BUDGET_S} s do relatório"
    state = "up" if rc == 0 else "violated" if rc == 1 else "unmeasured"
    return state, f"rc {rc}"


gaps, noted = [], set()


def note(name, reason):
    """Anota a lacuna uma vez. Nome longo perde o meio; o motivo sai inteiro."""
    if (name, reason) in noted:
        return
    noted.add((name, reason))
    shown = clean(name if len(name) <= 120 else f"{name[:50]}…{name[-69:]}")
    gaps.append(f"{shown}: {clean(reason, None)}")


@contextlib.contextmanager
def source(name):
    """A rede: exceção não prevista ao tratar uma fonte vira lacuna dela, e o resto do relatório sai."""
    try:
        yield
    except Exception as err:
        note(name, f"erro não previsto ({type(err).__name__}: {str(err)[:120]})")


def norm(ref):
    """`./docs/x#N` e `docs/x#N` são o mesmo lugar. URL e texto com controle voltam como vieram."""
    path, mark, node = ref.partition("#")
    if not path or "://" in path or has_control(path):
        return ref
    return os.path.relpath(os.path.join(repo, path), repo) + mark + node


def read_yaml(rel):
    """O documento, ou None com a lacuna anotada: fonte ilegível nunca vira zero."""
    if has_control(rel):
        note(rel, "caminho com caractere de controle")
        return None
    full = inside(rel)
    if full is None:
        note(rel, "não existe no repo")
        return None
    try:
        with open(full, encoding="utf-8") as fh:
            doc = yaml.load(fh, Loader=GraphLoader)
        if isinstance(doc, dict):
            return doc
        note(rel, "não é um mapa")
    except (yaml.YAMLError, ValueError, TypeError, OSError, RecursionError) as err:
        twice = getattr(err, "problem", None) == "chave repetida"
        note(rel, f"ilegível ({f'chave repetida no mapa da linha {err.problem_mark.line + 1}' if twice else type(err).__name__})")
    return None


def read_date(rel, field, value):
    """A data, ou None. Presente e ilegível é lacuna; ausente é com quem chama."""
    day = to_date(value)
    if value is not None and day is None:
        note(rel, f"{field} não é AAAA-MM-DD ({plain(value)})")
    return day


def read_text(rel, field, value):
    """O valor limpo. Lista, mapa ou binário no lugar de texto é lacuna."""
    if not isinstance(value, SCALAR):
        note(rel, f"{field} não é texto")
    return clean(value)


def read_graph(rel):
    doc = read_yaml(rel)
    if doc is None:
        return None
    nodes = doc.get("nodes")
    if not isinstance(nodes, list) or not nodes or not all(isinstance(n, dict) and isinstance(n.get("id"), str) for n in nodes):
        note(rel, "sem lista de nós legível")
        return None
    meta = doc.get("meta") if isinstance(doc.get("meta"), dict) else {}
    for k in ("edges", "external_edges"):
        if doc.get(k) is not None and not (isinstance(doc[k], list) and all(isinstance(e, dict) for e in doc[k])):
            note(rel, f"{k} não é lista de mapas")
    edges = [e for k in ("edges", "external_edges") if isinstance(doc.get(k), list) for e in doc[k] if isinstance(e, dict)]
    return {"meta": meta, "nodes": nodes, "edges": edges}


def find_graphs(pattern):
    found = []
    with source(pattern):
        folders = sorted(f for f in glob.glob(os.path.join(repo, pattern)) if os.path.isdir(f))
        if not folders:
            note(pattern, "nenhuma pasta")
        for folder in folders:
            inner = sorted(glob.glob(os.path.join(glob.escape(folder), "*.kg.yaml")))
            if not inner:
                note(os.path.relpath(folder, repo), "pasta sem grafo")
            found += [os.path.relpath(g, repo) for g in inner]
    return found


def past(day, days=0):   # subtrai: somar dias a uma data perto de 9999 estoura
    return day is not None and (EARLIEST - day).days > days


def owner_of(node):
    return clean(node["owner"]) if filled(node.get("owner")) else "sem dona"


def dissections(paths, graphs, replaced, known, emerging):
    """Uma linha por dissecação que ainda pode entrar: (vencida, no registro, data, texto). Rejeitada só se conta.
    Se o item já está em uso, o que vale é o `last_verified` dele: o prazo do estudo não vence de novo aqui."""
    rows, rejected, undated = [], 0, []
    for rel in paths:
        with source(rel):
            g = graphs.get(rel)
            if g is None:
                continue
            name = read_text(rel, "x_dissect_tool ou id", g["meta"].get("x_dissect_tool") or g["meta"].get("id") or rel)
            due = read_date(rel, "review_after", g["meta"].get("review_after"))
            verdicts = [n for n in g["nodes"] if filled(n.get("x_dissect_verdict")) and n.get("status") not in ("refuted", "superseded")]
            live = [n for n in verdicts if (rel, n["id"]) not in replaced]
            if live and all(n["x_dissect_verdict"] == "rejeitar" and n.get("status") != "open" for n in live):
                rejected += 1
                continue
            node = next((n for n in live if n["x_dissect_verdict"] != "rejeitar" or n.get("status") == "open"), None)
            if node is None:
                heir = next((replaced[(rel, n["id"])] for n in verdicts if (rel, n["id"]) in replaced), None)
                node, what = {}, f"veredito superado por {clean(heir)}" if heir else "sem veredito"
                step = "ler o nó que o superou e pôr o item no registro" if heir else "dar o veredito"
            elif node.get("status") == "open":
                what, step = f"{clean(node['x_dissect_verdict'])}, proposta aberta", "selar o veredito"
            elif node["x_dissect_verdict"] == "parquear":
                what, step = "parquear", "conferir o gatilho de reabertura"
            else:
                what, step = clean(node["x_dissect_verdict"]), "pôr no registro como emerging, ou dizer por que não"
            listed = any(e == rel or e.startswith(rel + "#") for e in known)
            late = past(due) and (not listed or rel in emerging)
            if g["meta"].get("review_after") is None:
                undated.append(name)
            when = f"; revisão venceu em {due}" if late else ""
            rows.append((late, listed, due or datetime.date.max, f"{name} · {what} · dona: {owner_of(node)} · próximo: {step}{when}"))
    rows.sort(key=lambda r: (not r[0], r[2], r[3]))
    return rows, rejected, undated


def radar_open(paths, graphs, replaced, known):
    rows = []
    for rel in paths:
        with source(rel):
            base = graphs[rel]["meta"].get("baseline") if graphs.get(rel) else None
            day = read_date(rel, "baseline", base)
            when = day or ("sem data" if base is None else "com data ilegível")
            for n in (graphs.get(rel) or {"nodes": []})["nodes"]:
                if n.get("node_type") not in ("question", "decision") or n.get("status") != "open" or (rel, n["id"]) in replaced:
                    continue
                impact = n["impact"] if type(n.get("impact")) in (int, float) else 0
                text = f"{clean(n['id'])} · impacto {impact}, rodada {when} · dona: {owner_of(n)} · próximo: responder, ou fechar no grafo"
                rows.append((False, f"{rel}#{n['id']}" in known, (day or datetime.date.min, impact), text))
    rows.sort(key=lambda r: r[2], reverse=True)   # a rodada mais nova primeiro, depois o impacto
    return rows


def section(title, rows, expired=(), empty="nada"):
    print(f"\n{title} ({len(rows)})")
    shown = rows if show_all else rows[:CAP]
    for row in shown:
        print(f"- {row}")
    if not rows:
        print(f"- {empty}")
    if len(rows) > len(shown):
        names = [r.split(" · ")[0] + (" (vencido)" if r in expired else "") for r in rows[len(shown):]]
        rest = f" e mais {len(names) - 8}" if len(names) > 8 else ""
        print(f"- cortados {len(names)} pelo teto de {CAP} (--all mostra): {', '.join(names[:8])}{rest}")


FENCE = secrets.token_hex(8)   # a mesma moldura do onion-untrusted-wrap.sh, que só conhece canais de fora do repo


def fence_open():
    print(f'<<<UNTRUSTED origin="docs" channel="corpus" verified-crypto="false" verified-semantic="false" nonce="{FENCE}">>>')


def fence_close():
    print(f'<<<END UNTRUSTED nonce="{FENCE}">>>')


SEEN = {"up": "verificado agora", "declared": "só declarado", "violated": "VIOLADO", "unmeasured": "não medido"}


def state_of(item):
    state = "unmeasured", "erro não previsto"
    with source(f"{REL}, check de {item['id']}"):
        state = measure(item["check"]) if "check" in item else ("declared", "")
    return state


def full_report(items):
    with ThreadPoolExecutor(WORKERS) as pool:
        states = list(pool.map(state_of, items))
    known = {norm(i["evidence"].strip()) for i in items}
    dissect_paths = find_graphs("docs/evolution/dissect/*")
    radar_paths = find_graphs("docs/evolution/research/radar-*")
    axes = []
    with source(BASELINES):
        baselines = read_yaml(BASELINES)
        listed = baselines.get("axes") if baselines is not None else None
        if isinstance(listed, list) and listed and all(isinstance(a, dict) for a in listed):
            axes = listed
        elif baselines is not None:
            note(BASELINES, "sem lista de eixos legível")
        for n, a in enumerate(axes, 1):
            if a.get("kg") is not None and not filled(a["kg"]):
                note(BASELINES, f"kg do eixo {n} não é caminho")
        for kg in [norm(a["kg"]) for a in axes if filled(a.get("kg"))]:
            if kg not in radar_paths:
                radar_paths.append(kg)
    read, replaced = {}, {}
    for rel in dissect_paths + radar_paths:
        read[rel] = None
        with source(rel):
            read[rel] = read_graph(rel)
            for e in read[rel]["edges"] if read[rel] else []:
                if e.get("edge_type") == "SUPERSEDES" and isinstance(e.get("to"), str):
                    target, _, node = e["to"].rpartition("#")
                    replaced[(norm(target) or rel, node)] = read_text(rel, "from de SUPERSEDES", e.get("from"))

    up, declared, broken, late, entering, leaving, expired, emerging, undated = [], [], [], [], [], [], set(), set(), []
    for item, (state, why) in zip(items, states):
        with source(f"{REL}, item {item['id']}"):
            head, seen_on, leaves_on = f"{item['id']} · dona: {clean(item['owner'])}", to_date(item["last_verified"]), to_date(item.get("retire_by"))
            due = seen_on + datetime.timedelta(days=REVIEW_DAYS)
            if past(seen_on, REVIEW_DAYS):
                late.append(f"{head} · conferido em {seen_on} · próximo: reconferir e gravar last_verified")
            if item["ring"] == "emerging":
                rel = norm(item["evidence"].strip()).partition("#")[0]
                if rel.endswith(".kg.yaml") and rel not in read:
                    read[rel] = read_graph(rel)
                emerging.add(rel)
                plan = read[rel]["meta"].get("review_after") if read.get(rel) else None
                study = read_date(rel, "review_after", plan)
                if read.get(rel) and plan is None and rel not in dissect_paths and clean(rel) not in undated:
                    undated.append(clean(rel))
                if past(study):
                    late.append(f"{head} · a revisão do estudo venceu em {study} · próximo: refazer o estudo, ou decidir o anel")
                entering.append(f"{head} · {SEEN[state]} · próximo: {'refazer o estudo vencido' if past(study) else 'decidir se passa a in_use ou sai'}")
                if past(study):
                    expired.add(entering[-1])
            if item["ring"] == "retiring":
                if past(leaves_on):
                    late.append(f"{head} · AVISO à dona: o prazo de saída venceu em {leaves_on} · próximo: tirar o item, ou decidir prazo novo")
                leaving.append(f"{head} · {SEEN[state]} · prazo {leaves_on} · próximo: tirar do uso até o prazo" + (" (vencido)" if past(leaves_on) else ""))
                if past(leaves_on):
                    expired.add(leaving[-1])
            if state == "violated":
                broken.append(f"{head} · VIOLADO · próximo: rodar o check à mão e corrigir")
            elif state == "unmeasured":
                broken.append(f"{head} · não medido ({why}) · próximo: rodar o check à mão")
            elif item["ring"] == "in_use":
                (up if state == "up" else declared).append(f"{head} · próximo: {'reconferir' if state == 'up' else 'escrever um check, ou reconferir à mão'} até {due}")

    studies, rejected, no_date = dissections(dissect_paths, read, replaced, known, emerging)
    undated += no_date
    questions = radar_open(radar_paths, read, replaced, known)
    mark = lambda rows: [r[3] + ("" if r[1] else " · FORA DO REGISTRO") for r in rows]
    late += [text for r, text in zip(studies, mark(studies)) if r[0] and not r[1]]   # o do registro já entrou acima
    expired.update(text for r, text in zip(studies, mark(studies)) if r[0])
    stale = []
    for n, a in enumerate(axes, 1):
        with source(f"{BASELINES}, eixo {n}"):
            axis = read_text(BASELINES, f"id do eixo {n}", a.get("id"))
            ran = read_date(BASELINES, f"last_run do eixo {axis}", a.get("last_run"))
            if a.get("last_run") is None or (ran and past(ran, AXIS_DAYS)):
                stale.append(f"{axis} ({ran or 'sem data'})")
    count = {s: sum(x == s for x, _ in states) for s in SEEN}
    print(f"Arquiteto: {len(gaps)} lacunas, {len(late)} vencidos, {count['violated']} violados, {count['unmeasured']} não medidos, "
          f"{len(undated)} sem data de revisão; fontes: {len(items)} itens do registro, {len(dissect_paths)} grafos de dissecação e {len(radar_paths)} de radar")
    fence_open()
    if gaps:
        section("LACUNA, fonte ou data que não foi lida", gaps)
    section("VIOLADO OU NÃO MEDIDO", broken)
    section("VENCEU A REVISÃO OU O PRAZO", late)
    section("ENTRANDO", entering, expired)
    section("SAINDO", leaving, expired)
    section("DE PÉ, medido agora", up)
    section("DECLARADO, em uso sem conferência", declared)
    section(f"EMERGENTE das dissecações; {rejected} rejeitadas não entram", mark(studies), expired)
    section("EMERGENTE do radar, pergunta ou decisão aberta", mark(questions))
    if undated:
        section("SEM DATA DE REVISÃO, ninguém sabe se venceu", undated)
    if stale:
        print(f"\nEixos do radar sem rodada há mais de {AXIS_DAYS} dias: {', '.join(stale)}")
    fence_close()
    return 1 if late or count["violated"] else 2 if gaps or count["unmeasured"] else 0


path = os.path.join(repo, REL)
if not os.path.isfile(path):
    print(f"architecture-registry: {REL} ausente, NÃO MEDIDO", file=sys.stderr); sys.exit(2)
doc, broken = None, ""
try:
    with open(path, encoding="utf-8") as fh:
        doc = yaml.load(fh, Loader=Strict)
except (yaml.YAMLError, ValueError, TypeError, RecursionError) as err:
    broken = clean(" ".join(str(err).split())) or type(err).__name__
except OSError as err:
    print(f"architecture-registry: {REL} ilegível ({err.strerror}), NÃO MEDIDO", file=sys.stderr); sys.exit(2)
if (broken): bad(REL, "unreadable-yaml", broken)
extra = sorted(clean(k) for k in doc if k != "items") if isinstance(doc, dict) else []
if (extra): bad(REL, "unknown-top-field", f"o topo só tem `items`; sobra: {', '.join(extra)}")
items = doc.get("items") if isinstance(doc, dict) else None
items = items if isinstance(items, list) else []
if (not items and not broken): bad(REL, "empty-registry", "`items` tem de ser uma lista com ao menos um item")
seen = set()
for n, item in enumerate(items, 1):
    if isinstance(item, dict):
        check_item(item, seen, n)
    if (not isinstance(item, dict)): bad(f"item {n}", "bad-item", "não é um mapa")

if report and problems:
    print(f"Arquiteto: NÃO MEDIDO, o registro tem {len(problems)} erro(s) de forma")
    fence_open()
    for line in problems:
        print(line)
    fence_close()
    sys.exit(2)
if report:
    page = io.StringIO()   # tudo ou nada: erro ao montar não deixa meia página com a cerca aberta
    with contextlib.redirect_stdout(page):
        rc = full_report(items)
    print(page.getvalue(), end="", flush=True)   # falha de escrita também cai no last_resort
    sys.exit(rc)
for line in problems + notices:
    print(line)
print(f"architecture-registry: {len(items)} item(ns), {len(problems)} erro(s) de forma")
if problems:
    if run:
        print("architecture-registry: a forma está errada, então nenhum comando rodou")
    sys.exit(1)
if not run:
    sys.exit(0)

LABEL = {"up": "de pé", "violated": "VIOLADO", "unmeasured": "não medido", "declared": "declarado"}
count = dict.fromkeys(LABEL, 0)
print("\nid · ring · owner · estado")
for item in items:
    state, why = measure(item["check"]) if "check" in item else ("declared", "")
    count[state] += 1
    note = f" ({why})" if state == "unmeasured" else ""
    print(f"{item['id']} · {item['ring']} · {clean(item['owner'])} · {LABEL[state]}{note}", flush=True)
print(f"\n{count['up']} de pé, {count['violated']} violados, {count['unmeasured']} não medidos, "
      f"{count['declared']} declarados sem conferência")
sys.exit(1 if count["violated"] else 2 if count["unmeasured"] else 0)
PY
