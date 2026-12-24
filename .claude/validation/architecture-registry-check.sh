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
# Uso : architecture-registry-check.sh [--repo <dir>] [--run [--run-foreign]]
#   sem --run   valida só a forma; nenhum comando roda
#   --run       valida a forma, roda cada check com o teto dele (max_s) e imprime id · ring · owner · estado
#   --repo      o mesmo arquivo noutro repo (padrão: o repo deste script); os comandos rodam na pasta dele
# Exit: 0 forma certa (com --run: nada violado e nada sem medida) · 1 forma errada ou item VIOLADO ·
#       2 não medido (registro ou PyYAML ausente, item que não mediu) ou uso errado. O 1 vence o 2.
#
# HARD (rc 1): unreadable-yaml · empty-registry · bad-item · missing-field · missing-owner · missing-evidence ·
#   bad-id · duplicate-id · bad-text (controle ou não texto) · unknown-top-field · unknown-field · unknown-kind ·
#   unknown-ring · missing-retire-by · bad-date · future-date · expired-retire-by · bad-check · evidence-not-found
#   (caminho) · evidence-node-not-found (o id não está em `nodes` do grafo). Alias e âncora de YAML não são aceitos.
# Estado do item: rc 0 do comando = de pé · rc 1 = VIOLADO · qualquer outro rc ou teto estourado = não medido ·
#   sem check = declarado (ninguém conferiu, e o resumo diz quantos são).
# TETO: não abre a URL da evidência; não prova que o comando só lê nem que ele mede o que o item afirma; comando que
#   quebra com rc 1 sai VIOLADO, nunca de pé. O grupo de processos do comando morre ao fim dele; processo que troca
#   de sessão (setsid) escapa disso e pode sobreviver.
# Determinístico, sem LLM. Exercitado por lint-selftest.sh (run_architecture_registry_selftests).
# =============================================================================
set -uo pipefail
export LC_ALL=C

usage() { echo "uso: architecture-registry-check.sh [--repo <dir>] [--run [--run-foreign]]" >&2; exit 2; }
OWN="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)" || exit 2
REPO="${OWN}"; RUN=0; FOREIGN=0
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) [ -n "${2:-}" ] || usage; REPO="$2"; shift ;;
    --run) RUN=1 ;;
    --run-foreign) FOREIGN=1 ;;
    -h|--help) sed -n '2,31p' "$0"; exit 0 ;;
    *) usage ;;
  esac
  shift
done
[ -d "${REPO}" ] || { echo "architecture-registry: repo inexistente: ${REPO}" >&2; exit 2; }
REPO="$(cd "${REPO}" && pwd -P)" || exit 2
[ "${FOREIGN}" = 0 ] || [ "${RUN}" = 1 ] || usage
if [ "${RUN}" = 1 ] && [ "${REPO}" != "${OWN}" ] && [ "${FOREIGN}" = 0 ]; then
  echo "architecture-registry: o registro é de outro repo e --run executa os comandos dele. Leia o registro e repita com --run-foreign." >&2
  exit 2
fi
command -v python3 >/dev/null 2>&1 || { echo "architecture-registry: python3 ausente, NÃO MEDIDO" >&2; exit 2; }

PYTHONIOENCODING=utf-8 python3 -I -X utf8 - "${REPO}" "${RUN}" <<'PY'
import datetime, os, re, signal, subprocess, sys, time, unicodedata
try:
    import yaml
except ImportError:
    print("architecture-registry: PyYAML ausente, NÃO MEDIDO", file=sys.stderr); sys.exit(2)

repo, run = sys.argv[1], sys.argv[2] == "1"
REL = "docs/onion/architecture-registry.yaml"
KINDS = ("library", "pattern", "environment", "tool")
RINGS = ("emerging", "in_use", "retiring")
FIELDS = {"id", "kind", "ring", "owner", "what", "evidence", "where_runs", "check", "last_verified", "retire_by"}
NOW = datetime.datetime.now(datetime.timezone.utc)
# «hoje» muda com o fuso: só é futuro, ou vencido, o que o é em qualquer lugar da Terra
LATEST, EARLIEST = (NOW + datetime.timedelta(hours=14)).date(), (NOW - datetime.timedelta(hours=12)).date()
problems = []


def clean(value):  # o registro pode ser de outro repo: nada de controle no terminal
    return "".join(c if c.isprintable() else "?" for c in str(value))[:120]


def bad(where, code, message):
    problems.append(f"HARD  {code}  {clean(where)}: {message}")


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


def strict_map(loader, node, deep=False):
    if not all(isinstance(k, yaml.ScalarNode) for k, _ in node.value):
        raise yaml.constructor.ConstructorError(None, None, "chave que não é texto", node.start_mark)
    keys = [str(loader.construct_object(k)) for k, _ in node.value]
    if len(set(keys)) != len(keys):
        raise yaml.constructor.ConstructorError(None, None, "chave repetida", node.start_mark)
    return yaml.SafeLoader.construct_mapping(loader, node, deep)


Strict.add_constructor("tag:yaml.org,2002:map", strict_map)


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
    if (leaves_on is not None and leaves_on < EARLIEST): bad(where, "expired-retire-by", "o prazo de saída venceu: tire o item ou decida um prazo novo")
    if (not filled(item.get("evidence"))): bad(where, "missing-evidence", "sem evidência o item é opinião")
    if filled(item.get("evidence")) and "evidence" not in broken_text: check_evidence(where, item["evidence"].strip())
    if "check" in item:
        c = item["check"]
        ok = isinstance(c, dict) and set(c) == {"cmd", "max_s"} and filled(c["cmd"]) and not has_control(c["cmd"], "\n\t") and type(c["max_s"]) is int and 1 <= c["max_s"] <= 120
        if (not ok): bad(where, "bad-check", "check é {cmd: texto, max_s: inteiro de 1 a 120}")


def measure(check):
    try:
        proc = subprocess.Popen(["bash", "-o", "pipefail", "-c", check["cmd"]], cwd=repo, stdin=subprocess.DEVNULL,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    except OSError as err:
        return "unmeasured", clean(err.strerror)
    deadline, ended = time.monotonic() + check["max_s"], None
    while ended is None and time.monotonic() < deadline:
        # WNOWAIT: o líder fica zumbi, então o número do grupo segue dele até o killpg abaixo
        ended = os.waitid(os.P_PID, proc.pid, os.WEXITED | os.WNOWAIT | os.WNOHANG)
        if ended is None:
            time.sleep(0.02)
    os.killpg(proc.pid, signal.SIGKILL)   # também na saída normal: filho deixado no fundo não sobrevive ao check
    rc = proc.wait()
    if ended is None:
        return "unmeasured", f"teto de {check['max_s']} s"
    state = "up" if rc == 0 else "violated" if rc == 1 else "unmeasured"
    return state, f"rc {rc}"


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

for line in problems:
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
