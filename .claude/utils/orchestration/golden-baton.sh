#!/usr/bin/env bash
# ===========================================================================
# golden-baton.sh — a BATUTA DOURADA ABSOLUTA (SAC-1515, 2026-12-20): com a concessão dourada válida, os vetos de
# EXECUÇÃO da casa liberam o ato da sessão principal e gravam uma linha num ledger fora do repo.
#
# Ordem do maestro (20/12, verbatim): «quero que aqui no core com batuta de dourada possa rodar qualquer script, comando
# no terminal, instalação, pr, merge, rodar comando e escolhe opções no terminal e em outras sessões da vps, notebook,
# celular ou qualquer sessão, o padrão da batuta dourada deve ser absoluta e poder executar tudo sem restrição».
#
# A CONCESSÃO é a MESMA do SAC-671/SAC-721 (o motor `../approval/baton_grant.py`, core-only): o maestro DIGITA «batuta dourada
# por 4h» (teto 24 h) e o hook UserPromptSubmit a grava por sessão. Este helper não cria outra: importa o motor e chama
# a MESMA conferência (live: esquema, hash, sessão, prazo, transcript humano) e exige `kind == "batuta dourada"`.
# A «batuta» simples segue valendo só para o --maestro do merge verificado (o escopo antigo, no moat-judge).
#
# SÓ COM PAPEL `source` (dito pelo onion-version.sh, que lê repo sem carimbo como source): com carimbo adopted, hub ou
# standalone a concessão válida não libera nada, e papel que não se lê conta como não sendo source. O papel é o do repo da SESSÃO (CLAUDE_PROJECT_DIR, que o Claude
# Code dá ao hook) e o do repo onde este helper mora; a pasta do comando não entra. A conferência vem depois da concessão:
# sem concessão ativa ela não roda.
#
# Uso:
#   golden-baton.sh active --session SID [--agent AID]  rc 0 só com a concessão DOURADA válida para a sessão principal SID
#   golden-baton.sh release --hook NOME  < payload PreToolUse   rc 0: gravou o ledger e imprime o additionalContext
#   golden-baton.sh ledger-path                          imprime o caminho do ledger
# Falha FECHADA: qualquer dúvida (python ausente, motor ilegível, payload sem sessão, chamada de SUBAGENTE com
# agent_id, ledger que não grava, link no estado) devolve rc != 0 e o veto fica como estava.
#
# O QUE NÃO SE LIBERA (de propósito, declarado no context da sessão golden-baton-absolute):
#   · o veto do segredo (pretooluse-env-guard.sh): ordem do maestro, a batuta não lê nem imprime segredo;
#   · o estado da batuta e dos recibos do ciclo (pretooluse-baton-grant-guard.sh, pretooluse-cycle-receipt-guard.sh e
#     as classes `batuta`/estado do MOAT): liberar seria a sessão estender o próprio prazo ou forjar a prova do ciclo;
#   · o subagente: a concessão é da sessão em que o maestro digitou, não dos ajudantes dela (agent_id no payload).
# Ledger: ${XDG_STATE_HOME:-~/.local/state}/onion/baton/golden-ledger.tsv, 0600, só-acréscimo:
#   epoch<TAB>sessão<TAB>hook<TAB>ferramenta<TAB>comando redigido (padrões comuns de segredo viram <redigido>, 400 caracteres; não todo segredo possível)
# TETO: camada de CONFORMIDADE, não fronteira de segurança (mesmo uid; a fronteira é a F0, D_DELEGATION_CHAIN_AUTONOMY_1202).
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
engine="${here}/../approval/baton_grant.py"
sub="${1:-}"; shift || true
command -v python3 >/dev/null 2>&1 || { echo "golden-baton: python3 ausente (fechado)" >&2; exit 1; }
[ -f "${engine}" ] || { echo "golden-baton: motor da batuta ausente (fechado)" >&2; exit 1; }
case "${sub}" in
  active|release|ledger-path) ;;
  *) echo "uso: golden-baton.sh active --session SID [--agent AID] | release --hook NOME < payload | ledger-path" >&2; exit 64 ;;
esac
SUB="${sub}" ENGINE="${engine}" HOME_REPO="${here}/../../.." python3 -I - "$@" 3<&0 <<'PY'
import importlib.util, json, os, re, stat, subprocess, sys, time

sub = os.environ["SUB"]
args = sys.argv[1:]


def arg(name):
    return args[args.index(name) + 1] if name in args and args.index(name) + 1 < len(args) else ""


def engine():
    s = importlib.util.spec_from_file_location("onion_baton_grant", os.environ["ENGINE"])
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


def ledger_path(m):
    return os.path.join(m.state_dir(), "golden-ledger.tsv")


def source_role(root):
    """O repo em `root` é a fonte do Onion? Qualquer dúvida (sem o script, carimbo que não é arquivo legível, erro) é não."""
    stamp, script = (os.path.join(root, ".claude", *p) for p in ((".onion-version",), ("validation", "onion-version.sh")))
    if os.path.lexists(stamp) and not (os.path.isfile(stamp) and os.access(stamp, os.R_OK)):
        return False
    try:
        r = subprocess.run(["bash", script, "--json"], capture_output=True, text=True, timeout=10, stdin=subprocess.DEVNULL)
        return r.returncode == 0 and json.loads(r.stdout).get("role") == "source"
    except (OSError, ValueError, AttributeError, subprocess.SubprocessError):
        return False


def golden(m, sid, agent):
    """-> (concessão, '') ou (None, porquê). A mesma conferência do motor, mais o tipo dourado e a sessão principal."""
    if agent:
        return None, "chamada de subagente (agent_id): a batuta dourada é da sessão principal"
    g, why = m.live(sid)
    if not g:
        return None, why
    if g.get("kind") != "batuta dourada":
        return None, "a batuta desta sessão não é dourada (%s)" % g.get("kind")
    roots = {os.path.realpath(p) for p in (os.environ["HOME_REPO"], os.environ.get("CLAUDE_PROJECT_DIR")) if p}
    if not all(source_role(p) for p in roots):
        return None, "a batuta dourada só vale no repo-fonte (role: source), e este não é, ou o papel não se leu"
    return g, ""


_SECRET = [
    (re.compile(r"(?i)\b(gh[pousr]_[A-Za-z0-9]{16,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9_-]{16,}|xox[abpr]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16})"), "<redigido>"),
    (re.compile(r"(?i)\b((?:proxy-)?authorization|cookie|x-api-key)\s*:\s*[^'\"\n]*"), r"\1: <redigido>"),
    (re.compile(r"(?i)(^|\s)(-u|--user)(\s+|=)[^\s:]+:[^\s'\"]+"), r"\1\2 <redigido>"),
    (re.compile(r"(^|\s)-p(?=[^\s-])[^\s]+"), r"\1-p<redigido>"),
    (re.compile(r"(?i)\b(bearer|basic|token)\s+[^\s'\"]+"), r"\1 <redigido>"),
    (re.compile(r"(?i)([A-Za-z0-9_]*(token|secret|passw(or)?d|pwd|api[_-]?key|auth|credential)[A-Za-z0-9_]*)(\s*[=:]\s*|\s+)('[^']*'|\"[^\"]*\"|[^\s;&|]+)"), r"\1=<redigido>"),
    (re.compile(r"(?i)(https?://)[^/\s:@]+:[^/\s@]+@"), r"\1<redigido>@"),
    (re.compile(r"[A-Za-z0-9+/_=-]{40,}"), "<redigido>"),
]


def redact(s):
    s = re.sub(r"[\t\r\n]+", " ", s or "")
    for rx, rep in _SECRET:
        s = rx.sub(rep, s)
    return s[:400]


def write_ledger(m, sid, hook, tool, what):
    p = ledger_path(m)
    d = os.path.dirname(p)
    os.makedirs(d, mode=0o700, exist_ok=True)
    if os.path.islink(d) or os.path.islink(m.state_dir()):
        raise OSError("estado da batuta com symlink")
    fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_APPEND | os.O_NOFOLLOW, 0o600)
    try:
        st = os.fstat(fd)
        if st.st_nlink > 1 or not stat.S_ISREG(st.st_mode) or st.st_uid != os.getuid():
            raise OSError("ledger com hardlink, tipo ou dono inesperado")
        os.fchmod(fd, 0o600)
        line = "\t".join([str(int(time.time())), sid, re.sub(r"[^A-Za-z0-9_.-]", "_", hook)[:64],
                          re.sub(r"[^A-Za-z0-9_.-]", "_", tool)[:32], redact(what)]) + "\n"
        os.write(fd, line.encode("utf-8", "backslashreplace"))
    finally:
        os.close(fd)
    return p


try:
    m = engine()
except Exception as e:  # noqa: BLE001 — qualquer falha do motor fecha
    print("golden-baton: motor ilegível (%s), fechado" % type(e).__name__, file=sys.stderr)
    sys.exit(1)

if sub == "ledger-path":
    print(ledger_path(m))
    sys.exit(0)

if sub == "active":
    g, why = golden(m, arg("--session"), arg("--agent"))
    if not g:
        print(why)
        sys.exit(1)
    print("batuta dourada até %s UTC (%s)" % (g["end"], g["hash"][:12]))
    sys.exit(0)

# release
hook = arg("--hook")
if not hook:
    print("golden-baton: release sem --hook (fechado)", file=sys.stderr)
    sys.exit(1)
try:
    with os.fdopen(3, encoding="utf-8", errors="replace") as f:
        d = json.loads(f.read() or "{}")
except (OSError, ValueError):
    sys.exit(1)
if not isinstance(d, dict):
    sys.exit(1)
sid = str(d.get("session_id") or "")
agent = str(d.get("agent_id") or "")
g, why = golden(m, sid, agent)
if not g:
    print("golden-baton: %s" % why, file=sys.stderr)
    sys.exit(1)
ti = d.get("tool_input") if isinstance(d.get("tool_input"), dict) else {}
tool = str(d.get("tool_name") or "")
what = ti.get("command") or ti.get("file_path") or ti.get("notebook_path") or ti.get("pattern") or ""
try:
    p = write_ledger(m, sid, hook, tool, str(what))
except OSError as e:
    print("golden-baton: o ledger não gravou (%s), fechado" % e, file=sys.stderr)
    sys.exit(1)
msg = ("BATUTA DOURADA: o veto %s foi liberado pela concessão dourada do maestro (até %s UTC); o ato foi gravado em %s. "
       "O resto (CI, conflito, conferência do script) segue com quem executa." % (hook, g["end"][11:16], p))
print(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "additionalContext": msg}}, ensure_ascii=False))
sys.exit(0)
PY
