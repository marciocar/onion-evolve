#!/usr/bin/env bash
# render-door-readme.sh — escreve o README da porta completa a partir do modelo, dentro da porta montada.
#
# Uso: ops/render-door-readme.sh <pasta-do-modelo> <porta-montada> --slug <nome> --pin <sha> --role <papel>
# rc 0 = escrito · 2 = uso ou fonte ausente · 3 = modelo reprovado (o README da porta não é trocado)
#
# Os números saem da PRÓPRIA porta montada (inventory.sh e lint-rules.md dela), nunca do modelo. Reprova:
# marcador sem valor, contagem vazia ou zero, link relativo que não existe na porta (ou sai dela) e âncora morta.
# RULES conta as regras REGISTRADAS, por número único: a 2ª tabela do lint-rules.md (aplicabilidade por papel)
# repete parte delas e não tem severidade.
# LIMITE: erra para o lado de recusar. Saem rc 3, embora legítimos: link em código inline, caminho com espaço,
# âncora de título repetido, título que contém link, âncora para <a id> e src="data:…".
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
import os, pathlib, re, shutil, sys, unicodedata
from urllib.parse import unquote
tpl, dest = pathlib.Path(os.environ["TPL"]), pathlib.Path(os.environ["DEST"])
env = dict(l.split("=", 1) for l in os.environ["ENVS"].splitlines() if "=" in l)
rules = {}
for l in (dest / ".claude/validation/lint-rules.md").read_text(encoding="utf-8").splitlines():
    c = [x.strip(" *") for x in re.split(r"(?<!\\)\|", l)]
    if len(c) > 4 and c[1].isdigit() and re.match(r"(HARD|SOFT)\b", c[3]):
        rules[c[1]] = c[3]
counts = {
    "COMMANDS": env.get("ONION_COMMANDS_TOTAL", ""), "AGENTS": env.get("ONION_AGENTS_TOTAL", ""),
    "SKILLS": env.get("ONION_SKILLS_TOTAL", ""), "KBS": env.get("ONION_KBS_TOTAL", ""),
    "RULES": str(len(rules)), "RULES_HARD": str(sum("HARD" in s for s in rules.values())),
}
bad = [f"contagem inválida: {k}={v!r}" for k, v in counts.items() if not v.isdigit() or int(v) == 0]
text = (tpl / "README.door.md").read_text(encoding="utf-8")
for k, v in {**counts, "SLUG": os.environ["SLUG"], "PIN": os.environ["PIN"], "ROLE": os.environ["ROLE"]}.items():
    text = text.replace("{{%s}}" % k, v)
bad += [f"marcador sem valor: {m}" for m in sorted(set(re.findall(r"\{\{[^}]*\}\}", text)))]
ASSETS = "docs/onion/assets/onion-core-"          # cada <nome>.svg do modelo vira onion-core-<nome>.svg
art = {f"{ASSETS}{f.name}": f for f in sorted(tpl.glob("*.svg"))}
def slug(h):                                       # a âncora que o GitHub dá ao título
    h = re.sub(r"[`*]", "", h).strip().lower()
    return "".join("-" if c == " " else c for c in h if c in " -_" or c.isalnum() or unicodedata.category(c)[0] == "M")
prose = re.sub(r"(?ms)^```.*?^```", "", text)
anchors = {slug(h) for h in re.findall(r"(?m)^#{1,6} +(.+)$", prose)}
links = re.findall(r"\]\(\s*<?([^)\s>]+)", prose) + re.findall(r"(?m)^\[[^\]]+\]:\s*<?([^\s>]+)", prose)
for v in re.findall(r"""(?:src|href|srcset)\s*=\s*["']([^"']+)""", prose):
    links += [p.split()[0] for p in v.split(",") if p.strip()]
for link in links:
    if re.match(r"(https?:|mailto:)", link) or link in art:
        continue
    path, _, frag = unquote(link).partition("#")
    if not path:
        if frag not in anchors:
            bad.append(f"âncora que não existe no README: {link}")
    elif path.startswith("/") or not (dest / path).resolve().is_relative_to(dest.resolve()) or not (dest / path).exists():
        bad.append(f"link que não existe na porta: {link}")
if bad:
    print("ERRO: o README da porta reprovou:", *bad, sep="\n  - ", file=sys.stderr)
    sys.exit(3)
for rel, src in art.items():
    (dest / rel).parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(src, dest / rel)
(dest / "README.md").write_text(text, encoding="utf-8")
PY
