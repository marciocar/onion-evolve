#!/usr/bin/env bash
# core-principles-project.sh — projeta o NÚCLEO de princípios do grafo para a regra sempre carregada.
#
# Por que existe (SAC-597, 2026-11-29): o índice da memória carregado na sessão corta cada descrição em ~35 caracteres;
# o que chegava ao modelo era o nome do arquivo, não a regra, e o maestro relembrava (2,9 por dia em 14 dias). O núcleo
# mora em .claude/rules/core-principles.md SEM `paths:`, que o Claude Code carrega no início de toda sessão. A fonte
# única é o grafo docs/onion/graph/memory-mechanisms-2026-11.kg.yaml: cada linha é um nó `rule` de impact 5, com
# `x_core_order` (a posição), `x_core_title` (o negrito; o `label` começa por ele) e, opcional, `x_core_tail` (o resto da linha, quando o `label` passaria do teto de 280 do contrato). A regra é PROJEÇÃO: não se edita à
# mão, e a REGRA 123 (Núcleo de princípios é projeção do grafo, teto 15) confere no lint que ela está igual ao grafo.
#
# TETO de 15 linhas: o núcleo não incha. O que entra novo tira um, ou vira mecanismo e sai do núcleo.
#
# Uso:  bash .claude/validation/core-principles-project.sh --write | --check | --print   [--graph G] [--out F]
#       --write  grava a projeção · --check compara com o arquivo (diff no stderr) · --print imprime a projeção
# rc:   0 = projeção gravada ou igual · 1 = projeção diverge do arquivo, ou o grafo viola o contrato do núcleo
#       (teto, ordem, título) · 2 = não pôde projetar (grafo ausente, python3/PyYAML faltando, opção ruim).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"   # o repo do SCRIPT, não o do diretório atual
GRAPH="${ROOT}/docs/onion/graph/memory-mechanisms-2026-11.kg.yaml"
OUT="${ROOT}/.claude/rules/core-principles.md"
MODE=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --write|--check|--print) MODE="$1" ;;
    --graph) [ "$#" -ge 2 ] || { echo "core-principles-project: --graph pede um caminho" >&2; exit 2; }; GRAPH="$2"; shift ;;
    --out) [ "$#" -ge 2 ] || { echo "core-principles-project: --out pede um caminho" >&2; exit 2; }; OUT="$2"; shift ;;
    -h|--help) sed -n '2,19p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "core-principles-project: opção desconhecida: $1" >&2; exit 2 ;;
  esac
  shift
done
[ -n "${MODE}" ] || { echo "uso: core-principles-project.sh --write|--check|--print [--graph G] [--out F]" >&2; exit 2; }
[ -f "${GRAPH}" ] || { echo "core-principles-project: grafo ausente: ${GRAPH} — não projetei" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "core-principles-project: python3 ausente — não projetei" >&2; exit 2; }

TMP="$(mktemp)" || exit 2
trap 'rm -f "${TMP}"' EXIT
_gabs="$(cd "$(dirname "${GRAPH}")" && pwd)/$(basename "${GRAPH}")"; REL_GRAPH="${_gabs#"${ROOT}"/}"
PYTHONDONTWRITEBYTECODE=1 python3 -I -B - "${GRAPH}" "${REL_GRAPH}" > "${TMP}" <<'PY'
import sys
try:
    import yaml
except ImportError:
    print("core-principles-project: PyYAML ausente — não projetei", file=sys.stderr); sys.exit(2)
CAP = 15
path, rel = sys.argv[1], sys.argv[2]
try:
    with open(path, encoding="utf-8") as fh:
        d = yaml.safe_load(fh) or {}
except (OSError, yaml.YAMLError) as exc:
    print(f"core-principles-project: não li {path}: {exc}", file=sys.stderr); sys.exit(2)
rules = [n for n in (d.get("nodes") or []) if isinstance(n, dict) and n.get("node_type") == "rule"
         and n.get("impact") == 5 and n.get("status") not in ("superseded", "refuted")]
bad = []
if len(rules) > CAP:
    bad.append(f"o núcleo tem {len(rules)} rule de impact 5, acima do teto de {CAP}: tire uma, ou a torne mecanismo e baixe o impact")
orders = [r.get("x_core_order") for r in rules]
for r in rules:
    o, t, lab = r.get("x_core_order"), r.get("x_core_title"), str(r.get("label") or "")
    if not isinstance(o, int) or isinstance(o, bool) or o < 1:
        bad.append(f"{r.get('id')}: x_core_order ausente ou inválido ({o!r})")
    elif orders.count(o) > 1:
        bad.append(f"{r.get('id')}: x_core_order {o} repetido")
    if not t or not lab.startswith(str(t) + " "):
        bad.append(f"{r.get('id')}: x_core_title ausente, ou o label não começa por ele seguido de espaço")
    if "\n" in lab + str(r.get("x_core_tail") or ""):
        bad.append(f"{r.get('id')}: label com quebra de linha (cada princípio é UMA linha)")
if bad:
    for b in bad: print(f"core-principles-project: {b}", file=sys.stderr)
    sys.exit(1)
rules.sort(key=lambda r: r["x_core_order"])
print("<!-- GERADO por .claude/validation/core-principles-project.sh a partir de " + rel + " (as rule de impact 5).")
print("     Não edite à mão: edite o grafo e rode `bash .claude/validation/core-principles-project.sh --write`.")
print("     Sem `paths:` de propósito: carrega em toda sessão. Teto de 15 linhas (REGRA 123). -->")
print()
print("# Núcleo: os princípios que valem sempre")
print()
print("Cada linha é um nó do grafo; o mecanismo que a faz valer (ou a pergunta aberta, quando falta) está lá.")
print()
for i, r in enumerate(rules, 1):
    t = str(r["x_core_title"]); rest = str(r["label"])[len(t) + 1:] + (" " + str(r["x_core_tail"]) if r.get("x_core_tail") else "")
    print(f"{i}. **{t}** {rest}")
PY
rc=$?
[ "${rc}" -eq 0 ] || exit "${rc}"
case "${MODE}" in
  --print) cat "${TMP}" ;;
  --write) mkdir -p "$(dirname "${OUT}")" && cp "${TMP}" "${OUT}" && echo "core-principles-project: gravado ${OUT#"${ROOT}"/}" ;;
  --check)
    if [ ! -f "${OUT}" ]; then echo "core-principles-project: ${OUT#"${ROOT}"/} ausente — rode --write" >&2; exit 1; fi
    if ! diff -u "${OUT}" "${TMP}" >&2; then
      echo "core-principles-project: ${OUT#"${ROOT}"/} diverge do grafo ${REL_GRAPH} — edite o grafo e rode --write (nunca a regra à mão)" >&2
      exit 1
    fi ;;
esac
exit 0
