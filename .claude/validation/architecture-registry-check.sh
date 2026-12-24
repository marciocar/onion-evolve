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
#   bad-id · duplicate-id · unknown-field · unknown-kind · unknown-ring · missing-retire-by · bad-date · bad-check ·
#   evidence-not-found (caminho) · evidence-node-not-found (nó `arquivo#ID`)
# Estado do item: rc 0 do comando = de pé · rc 1 = VIOLADO · qualquer outro rc ou teto estourado = não medido ·
#   sem check = declarado (ninguém conferiu, e o resumo diz quantos são).
# TETO: não abre a URL da evidência; não prova que o comando só lê nem que ele mede o que o item afirma; comando que
#   quebra com rc 1 sai VIOLADO, nunca de pé.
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
    -h|--help) sed -n '2,28p' "$0"; exit 0 ;;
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
import datetime, os, re, signal, subprocess, sys
try:
    import yaml
except ImportError:
    print("architecture-registry: PyYAML ausente, NÃO MEDIDO", file=sys.stderr); sys.exit(2)

repo, run = sys.argv[1], sys.argv[2] == "1"
REL = "docs/onion/architecture-registry.yaml"
KINDS = ("library", "pattern", "environment", "tool")
RINGS = ("emerging", "in_use", "retiring")
FIELDS = {"id", "kind", "ring", "owner", "what", "evidence", "where_runs", "check", "last_verified", "retire_by"}
problems = []


def clean(value):  # o registro pode ser de outro repo: nada de controle no terminal
    return "".join(c if c.isprintable() else "?" for c in str(value))[:120]


def bad(where, code, message):
    problems.append(f"HARD  {code}  {clean(where)}: {message}")


def filled(value):
    return isinstance(value, str) and bool(value.strip())


def is_date(value):
    if type(value) is datetime.date:
        return True
    try:
        return isinstance(value, str) and datetime.date.fromisoformat(value).isoformat() == value
    except ValueError:
        return False


class Strict(yaml.SafeLoader):
    """Chave repetida é erro: o PyYAML ficaria com a última, calado."""


def strict_map(loader, node, deep=False):
    keys = [loader.construct_object(k, deep=True) for k, _ in node.value]
    if len(set(map(str, keys))) != len(keys):
        raise yaml.constructor.ConstructorError(None, None, "chave repetida", node.start_mark)
    return yaml.SafeLoader.construct_mapping(loader, node, deep)


Strict.add_constructor("tag:yaml.org,2002:map", strict_map)


def inside(rel):
    full = os.path.realpath(os.path.join(repo, rel))
    return full if full.startswith(repo + os.sep) and os.path.isfile(full) else None


def has_node(path, node):
    with open(path, encoding="utf-8", errors="replace") as fh:
        return re.search(r"(?m)^[ \t]*(?:-[ \t]+)?\{?[ \t]*[\"']?id[\"']?:[ \t]*[\"']?" + re.escape(node) + r"[\"']?[ \t]*(?:[,}#].*)?$", fh.read()) is not None


def check_evidence(where, evidence):
    if re.match(r"https://[^\s/]+\.[^\s/]+", evidence):
        return
    path, _, node = evidence.partition("#")
    full = inside(path)
    if (full is None): bad(where, "evidence-not-found", f"o arquivo «{clean(path)}» não existe no repo")
    if (full is not None and "#" in evidence and not (node and has_node(full, node))): bad(where, "evidence-node-not-found", f"o nó «{clean(node)}» não está em «{clean(path)}»")


def check_item(item, seen):
    where = str(item.get("id") or "(sem id)")
    if (not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", str(item.get("id")))): bad(where, "bad-id", "o id é kebab-case, em minúsculas")
    if (where in seen): bad(where, "duplicate-id", "outro item já usa este id")
    seen.add(where)
    for name in sorted(map(str, set(item) - FIELDS)):
        bad(where, "unknown-field", f"campo «{clean(name)}» não existe na forma")
    if (not filled(item.get("what"))): bad(where, "missing-field", "falta `what`, uma frase")
    if (not filled(item.get("owner"))): bad(where, "missing-owner", "ninguém responde por este item")
    if (item.get("kind") not in KINDS): bad(where, "unknown-kind", f"kind é um de {', '.join(KINDS)}")
    if (item.get("ring") not in RINGS): bad(where, "unknown-ring", f"ring é um de {', '.join(RINGS)}")
    if (item.get("ring") == "retiring" and item.get("retire_by") is None): bad(where, "missing-retire-by", "item em saída precisa de prazo em `retire_by`")
    if (not is_date(item.get("last_verified"))): bad(where, "bad-date", "`last_verified` é AAAA-MM-DD")
    if (item.get("retire_by") is not None and not is_date(item["retire_by"])): bad(where, "bad-date", "`retire_by` é AAAA-MM-DD")
    if (not filled(item.get("evidence"))): bad(where, "missing-evidence", "sem evidência o item é opinião")
    if filled(item.get("evidence")): check_evidence(where, item["evidence"].strip())
    if "check" in item:
        c = item["check"]
        ok = isinstance(c, dict) and set(c) == {"cmd", "max_s"} and filled(c["cmd"]) and type(c["max_s"]) is int and 1 <= c["max_s"] <= 120
        if (not ok): bad(where, "bad-check", "check é {cmd: texto, max_s: inteiro de 1 a 120}")


def measure(check):
    proc = subprocess.Popen(["bash", "-o", "pipefail", "-c", check["cmd"]], cwd=repo, stdin=subprocess.DEVNULL,
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    try:
        rc = proc.wait(timeout=check["max_s"])
    except subprocess.TimeoutExpired:
        os.killpg(proc.pid, signal.SIGKILL)
        proc.wait()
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
except (yaml.YAMLError, ValueError, TypeError) as err:
    broken = clean(" ".join(str(err).split())) or type(err).__name__
except OSError as err:
    print(f"architecture-registry: {REL} ilegível ({err.strerror}), NÃO MEDIDO", file=sys.stderr); sys.exit(2)
if (broken): bad(REL, "unreadable-yaml", broken)
items = doc.get("items") if isinstance(doc, dict) else None
items = items if isinstance(items, list) else []
if (not items and not broken): bad(REL, "empty-registry", "`items` tem de ser uma lista com ao menos um item")
seen = set()
for n, item in enumerate(items, 1):
    if isinstance(item, dict):
        check_item(item, seen)
    else:
        bad(f"item {n}", "bad-item", "não é um mapa")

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
