#!/usr/bin/env bash
# render-door-readme.sh — escreve o README da porta completa a partir do modelo, dentro da porta montada.
#
# Uso: ops/render-door-readme.sh <pasta-do-modelo> <porta-montada> --slug <nome> --pin <sha> --role <papel>
# rc 0 = escrito · 2 = uso ou fonte ausente · 3 = modelo reprovado (o README da porta não é trocado)
#
# Os números saem da PRÓPRIA porta montada (inventory.sh e lint-rules.md dela), nunca do modelo. Reprova:
# marcador sem valor, contagem vazia ou zero, e link relativo que não existe na porta.
set -uo pipefail
TPL="${1:-}"; DEST="${2:-}"; [ $# -ge 2 ] && shift 2
SLUG=""; PIN=""; ROLE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --slug) SLUG="${2:-}"; shift 2 || exit 2 ;;
    --pin)  PIN="${2:-}";  shift 2 || exit 2 ;;
    --role) ROLE="${2:-}"; shift 2 || exit 2 ;;
    *) echo "ERRO: argumento desconhecido: $1" >&2; exit 2 ;;
  esac
done
for v in "${SLUG}" "${PIN}" "${ROLE}"; do
  [ -n "${v}" ] || { echo "ERRO: --slug, --pin e --role são obrigatórios." >&2; exit 2; }
done
for f in "${TPL}/README.door.md" "${TPL}/hero.svg" "${DEST}/.claude/validation/inventory.sh" "${DEST}/.claude/validation/lint-rules.md"; do
  [ -s "${f}" ] || { echo "ERRO: fonte do README da porta ausente: ${f}" >&2; exit 2; }
done
ENVS="$(bash "${DEST}/.claude/validation/inventory.sh" --env)" || { echo "ERRO: o inventário da porta falhou." >&2; exit 3; }

TPL="${TPL}" DEST="${DEST}" SLUG="${SLUG}" PIN="${PIN}" ROLE="${ROLE}" ENVS="${ENVS}" python3 -I - <<'PY'
import os, pathlib, re, shutil, sys
tpl, dest = pathlib.Path(os.environ["TPL"]), pathlib.Path(os.environ["DEST"])
env = dict(l.split("=", 1) for l in os.environ["ENVS"].splitlines() if "=" in l)
rows = [l for l in (dest / ".claude/validation/lint-rules.md").read_text(encoding="utf-8").splitlines()
        if re.match(r"\|\s*\**\d+", l)]
counts = {
    "COMMANDS": env.get("ONION_COMMANDS_TOTAL", ""), "AGENTS": env.get("ONION_AGENTS_TOTAL", ""),
    "SKILLS": env.get("ONION_SKILLS_TOTAL", ""), "KBS": env.get("ONION_KBS_TOTAL", ""),
    "RULES": str(len(rows)), "RULES_HARD": str(sum("HARD" in l for l in rows)),
}
bad = [f"contagem inválida: {k}={v!r}" for k, v in counts.items() if not v.isdigit() or int(v) == 0]
text = (tpl / "README.door.md").read_text(encoding="utf-8")
for k, v in {**counts, "SLUG": os.environ["SLUG"], "PIN": os.environ["PIN"], "ROLE": os.environ["ROLE"]}.items():
    text = text.replace("{{%s}}" % k, v)
bad += [f"marcador sem valor: {m}" for m in sorted(set(re.findall(r"\{\{[^}]*\}\}", text)))]
ASSETS = "docs/onion/assets/onion-core-"          # cada <nome>.svg do modelo vira onion-core-<nome>.svg
art = {f"{ASSETS}{f.name}": f for f in sorted(tpl.glob("*.svg"))}
for link in re.findall(r"\]\(([^)\s]+)\)", text) + re.findall(r'src="([^"]+)"', text):
    if re.match(r"(https?:|mailto:|#)", link) or link in art:
        continue
    if not (dest / link.split("#")[0]).exists():
        bad.append(f"link que não existe na porta: {link}")
if bad:
    print("ERRO: o README da porta reprovou:", *bad, sep="\n  - ", file=sys.stderr)
    sys.exit(3)
for rel, src in art.items():
    (dest / rel).parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(src, dest / rel)
(dest / "README.md").write_text(text, encoding="utf-8")
PY
