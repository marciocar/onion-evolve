#!/usr/bin/env bash
# PostToolUse(Skill) e UserPromptSubmit — o RECIBO CANÁRIO de cada comando da casa do ciclo (SAC-708, 2026-12-02).
#
# ── POR QUÊ ───────────────────────────────────────────────────────────────────────────────────────────────────
# O /engineer:cycle media o ARTEFATO de cada etapa, não o COMANDO: no SAC-691 três etapas passaram feitas à mão. O
# recibo é a prova determinística de que o comando da casa RODOU, gravada pelo harness (este hook), num lugar que a
# sessão não escreve (pretooluse-cycle-receipt-guard.sh para Write/Edit; para o Bash, no core, o MOAT pela linha
# `deploy path` do ops/moat-targets.tsv) (core-only).
#
# ── AS DUAS FONTES (medidas ao vivo em 2026-12-02, CC 2.1.334; spike SAC-716) ─────────────────────────────────
#   modo `tool`   (PostToolUse, matcher Skill): o comando chamado pelo MODELO chega com tool_name Skill e
#                 tool_input {skill, args}. Fixture: .claude/validation/fixtures/cycle-receipt/posttooluse-skill.json.
#   modo `prompt` (UserPromptSubmit): o comando DIGITADO não passa pelo PostToolUse; chega como prompt cru
#                 «/<comando> <args>». No 1º prompt de uma sessão nova o transcript ainda não existe: sem hash.
#   Payload sem o evento do modo, sem session_id ou sem transcript_path não gera recibo.
#
# ── O RECIBO ──────────────────────────────────────────────────────────────────────────────────────────────────
#   ${XDG_STATE_HOME:-~/.local/state}/onion/cycle/receipts/<CARD>/<etapa>-<UTC>-<nonce>.json, modo 0400, criado
#   com O_EXCL. CARD = o 1º id dos args (ABC-123, ou o id nativo do ClickUp como 1º token), o card PRINCIPAL, e o recibo credita SÓ ele (campo `card`; os outros
#   ids citados vão em `cards`, como contexto, e não creditam: «SAC-1 ver SAC-2» não é recibo do SAC-2); sem id,
#   `_sem-card` (o leitor casa pela worktree). Campos: comando, etapa, fonte, card, cards, args (até 500), sessão, hora UTC,
#   nonce, cwd, branch, HEAD, tool_use_id e o sha256 + tamanho do transcript naquele ponto.
#   Só os comandos do ciclo e de apoio (lista CYCLE abaixo) geram recibo; o resto passa calado.
#
# ── TETO (honestidade) ────────────────────────────────────────────────────────────────────────────────────────
# Canário de CONFORMIDADE, não fronteira: no mesmo usuário Unix um python escreve no diretório; o $HOME indireto do
# SAC-690 também fura o MOAT aqui. O recibo prova que o Skill foi INVOCADO, não que a sessão seguiu o que ele mandou.
# Uma sessão que roda `claude -p "/product:refine X"` pelo Bash, ou este hook com um payload montado, gera recibo que o
# leitor de hoje conta (ele não confere sessão nem transcript); o leitor lê o diretório pelo ambiente de quem o chama
# (XDG_STATE_HOME, CYCLE_RECEIPT_DIR). A exigência do recibo e o corte por TEMPO (o recibo só vale depois do done_at
# da etapa anterior, então o de antes do begin ou do rewind não conta) entraram no SAC-709 (fatia 2 do SAC-707), no
# condutor (engineer-cycle.sh). Seguem ABERTOS: o corte por HEAD (o recibo não se liga ao commit medido) e o casamento
# do recibo sem card pela worktree, que erra para os dois lados (a sessão no checkout principal grava esse cwd, e um
# ciclo aberto sem --worktree no checkout principal casa todo `_sem-card` dali). O card PRINCIPAL é o 1º id ABC-123 dos
# args, e a regex casa sigla técnica (SHA-256, UTF-8, ISO-8601): «corrigir o SHA-256 do SAC-9» vira recibo do «SHA-256»
# e não conta para o SAC-9. Escreva o card primeiro nos args. Herdado do juiz textual do MOAT, como na batuta: glob e chaves
# (`rm -rf …/onion/cyc*`, `mv …/cycle{,.bak}`) passam pelo pré-filtro.
# Este hook nunca veta: falhou, avisa (exit 1, não bloqueante) e a ferramenta segue.
mode="${1:-tool}"
input=$(cat)
command -v python3 >/dev/null 2>&1 || { echo "cycle-receipt: python3 ausente, recibo NÃO gravado" >&2; exit 1; }
if [ "$mode" = prompt ]; then
  # filtro barato: só prompt que começa por «/» segue para o python (o hook roda em todo prompt)
  grep -qE '"prompt"[[:space:]]*:[[:space:]]*"[[:space:]]*/' <<< "$input" || exit 0
fi
RECEIPT_BASE="${XDG_STATE_HOME:-${HOME:-/nonexistent}/.local/state}/onion/cycle/receipts" MODE="$mode" python3 -I -c '
import datetime, hashlib, json, os, re, subprocess, sys

CYCLE = {
    "product:collect": "collect", "product:refine": "refine", "product:task": "task",
    "product:validate-task": "validate-task", "product:task-check": "task-check", "engineer:start": "start",
    "engineer:work": "work", "engineer:pre-pr": "pre-pr", "engineer:pr": "pr",
    "meta:peek": "peek", "meta:realign": "realign", "meta:decide": "decide", "onion-research": "research",
}
# o id do kg local com etiqueta da máquina (KG-vps-383; etiqueta [a-z]{2,8} de adapters/kg.py), só com o prefixo KG (KG-365)
CARD = re.compile(r"(?<![A-Za-z0-9])([A-Z]{2,6}-[0-9]+|KG-[a-z]{2,8}-[0-9]+)(?![0-9])")
# id nativo do ClickUp (o hub usa ids de 9 a 10 como wdqp10u2t9; o adapter aceita 5 a 15): a FORMA não basta, porque
# 98% dos sha curtos de git e palavras como utf8mb4 casam. Vale só com o CONTEXTO: 1º token dos args, etapa do ciclo de
# task, provider clickup na casa, e o token não é um commit que existe no repo (refutador de 03/12, SAC-765).
# forma: 9 a 10 de [a-z0-9] com letra e PELO MENOS 2 dígitos (86adfe9eb, wdqp10u2t9); fase1, phase2, utf8mb4, oauth2flow não
CLICKUP = re.compile(r"^#?((?=(?:[a-z]*[0-9]){2})(?=[a-z0-9]*[a-z])[a-z0-9]{9,10})$")
TASK_STAGES = {"collect", "refine", "task", "validate-task", "task-check", "start", "work", "pre-pr", "pr"}

try:
    d = json.loads(sys.stdin.read() or "{}")
except ValueError:
    sys.exit(0)
if not isinstance(d, dict):
    sys.exit(0)
mode = os.environ["MODE"]
# o payload do harness traz o evento, a sessão e o transcript; sem eles não é o harness (refutador do SAC-708, item 4).
# Só levanta a barra: quem roda este hook pelo Bash monta os três campos. A cura é o leitor conferir o recibo contra o
# transcript da sessão dona do ciclo (fatia 2 do SAC-707).
if d.get("hook_event_name") != ("UserPromptSubmit" if mode == "prompt" else "PostToolUse"):
    sys.exit(0)
if not isinstance(d.get("session_id"), str) or not d["session_id"]:
    sys.exit(0)
if not isinstance(d.get("transcript_path"), str) or not d["transcript_path"]:
    sys.exit(0)
if mode == "prompt":
    m = re.match(r"\s*/([A-Za-z0-9][A-Za-z0-9:_-]*)(?:\s+(.*))?\Z", str(d.get("prompt") or ""), re.S)
    if not m:
        sys.exit(0)
    name, args, source = m.group(1), m.group(2) or "", "typed"
else:
    if d.get("tool_name") != "Skill":
        sys.exit(0)
    ti = d.get("tool_input")
    if not isinstance(ti, dict) or not isinstance(ti.get("skill"), str):
        sys.exit(0)
    name, args, source = ti["skill"].lstrip("/"), ti.get("args") if isinstance(ti.get("args"), str) else "", "skill"
stage = CYCLE.get(name)
if stage is None:
    sys.exit(0)

cards = []
for c in CARD.findall(args):
    if c not in cards:
        cards.append(c)
cards = cards[:5]
cwd = str(d.get("cwd") or os.getcwd())

def git(*a):
    try:
        r = subprocess.run(["git", "-C", cwd] + list(a), capture_output=True, text=True, timeout=3)
        return r.stdout.strip() if r.returncode == 0 else None
    except Exception:
        return None

def provider():
    v = os.environ.get("TASK_MANAGER_PROVIDER", "").strip().lower()
    if v:
        return v
    top = git("rev-parse", "--show-toplevel")
    ec = os.path.join(top or "", ".claude/utils/task-manager/env-check.sh")
    if not top or not os.path.isfile(ec):
        return ""
    try:
        r = subprocess.run(["bash", ec, "--provider"], cwd=top, capture_output=True, text=True, timeout=3)
        return r.stdout.strip().lower() if r.returncode == 0 else ""
    except Exception:
        return ""

_tok = args.split()[0] if args.split() else ""
_m = CLICKUP.match(_tok)
if _m and stage in TASK_STAGES and provider() == "clickup" and git("rev-parse", "--verify", "-q", _m.group(1) + "^{commit}") is None:
    cards = [_m.group(1)] + [c for c in cards if c != _m.group(1)]
    cards = cards[:5]

tsha, tbytes, tp = None, None, d.get("transcript_path")
if isinstance(tp, str) and tp:
    try:
        h = hashlib.sha256()
        with open(tp, "rb") as f:
            for chunk in iter(lambda: f.read(1 << 20), b""):
                h.update(chunk)
                tbytes = (tbytes or 0) + len(chunk)
        tsha = h.hexdigest()
    except (OSError, ValueError):   # caminho com NUL levanta ValueError: sem hash, não queda
        tsha, tbytes = None, None

now = datetime.datetime.now(datetime.timezone.utc)
nonce = os.urandom(8).hex()
rec = {
    "schema": "onion.cycle-receipt/v1", "command": name, "stage": stage, "source": source,
    "card": cards[0] if cards else None, "cards": cards, "args": args[:500], "session_id": d.get("session_id"), "agent_id": d.get("agent_id"),
    "at": now.strftime("%Y-%m-%dT%H:%M:%S.%fZ"), "nonce": nonce, "cwd": cwd,
    "branch": git("rev-parse", "--abbrev-ref", "HEAD"), "head": git("rev-parse", "HEAD"),
    "tool_use_id": d.get("tool_use_id"), "transcript_path": tp if isinstance(tp, str) else None,
    "transcript_sha256": tsha, "transcript_bytes": tbytes,
}
dirp = os.path.join(os.environ["RECEIPT_BASE"], cards[0] if cards else "_sem-card")
try:
    os.makedirs(dirp, mode=0o700, exist_ok=True)
    path = os.path.join(dirp, "%s-%s-%s.json" % (stage, now.strftime("%Y%m%dT%H%M%S%fZ"), nonce))
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o400)
    with os.fdopen(fd, "w") as f:
        json.dump(rec, f, ensure_ascii=False, indent=1)
        f.write("\n")
except OSError as e:
    print("cycle-receipt: recibo de %s NÃO gravado (%s)" % (name, e), file=sys.stderr)
    sys.exit(1)
' <<< "$input"
rc=$?
[ "$rc" = 0 ] && exit 0
# rc 1 = o python disse por que o recibo não foi gravado, com a frase dele ou com o traceback de uma queda (os dois vão ao
# stderr); só o rc fora de 0 e 1 (python morto por sinal, ausente no meio) ganha a frase genérica
[ "$rc" = 1 ] || echo "cycle-receipt: falha do hook do recibo (rc ${rc}); o comando seguiu, sem recibo." >&2
exit 1
