#!/usr/bin/env python3
"""work_now.py: o card que cada sessão declara estar fazendo agora (SAC-1692).

Por que existe: medido em 2026-12-27, de 10 sessões vivas só 1 dava para ligar com certeza ao card dela. Ramo, pasta e ciclo
aberto não dizem o que a sessão faz agora; quem sabe é ela. A cena lê este registro (scene_work.py) e nunca adivinha.

Uso, de qualquer repo da máquina, pelo caminho deste arquivo (a sessão é a do CLAUDE_CODE_SESSION_ID, ou --session):
  work_now.py set <CARD> [--via <quem>] [--session <id>]     declara ou renova; `since` fica o da primeira vez
  work_now.py clear <CARD>|--all [--session <id>]            tira; card que não estava lá sai rc 0
  work_now.py rename <KG-n> <CARD>                           o card local subiu: troca a ref em todas as sessões, neste repo
  work_now.py list [--json]                                  o que está gravado, de sessão viva ou não
  --wait <0 a 3>   segundos de espera pela trava (padrão 3); quem chama sozinho passa no máximo 1

Quem chama sozinho: o `tm.sh status.transition` (em andamento declara; concluído, cancelado ou de volta à fila tira), o
engineer-cycle.sh (begin e advance declaram; done tira) e o `tm.sh sync` (rename). Falha aqui nunca muda o rc nem a saída deles.

Registro: ${XDG_STATE_HOME:-~/.local/state}/onion/work-now/<sessão>.json (pasta 0700, arquivo 0600, troca atômica):
  {"schema": "onion.work-now/v1", "session": id, "repo": nome, "cards": [{"ref", "repo", "since", "renewed_at", "via"}]}
`repo` é o nome do repositório de onde se declarou (o da última vez, no topo). O do card existe porque KG-<n> é numerado por
repositório: o KG-5 de um não é o KG-5 de outro. Título e conteúdo de card nunca entram aqui.

Exit: 0 ok · 1 não gravou · 2 uso (ref ou sessão fora da forma).
"""
import contextlib
import datetime
import fcntl
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
import time

SCHEMA = "onion.work-now/v1"
REF_RE = re.compile(r"(?:[A-Z][A-Z0-9]{1,9}|KG-[a-z]{2,8})-[1-9][0-9]{0,8}")   # SAC-12, KG-12 ou KG-vps-12
SESSION_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9-]{7,63}")
TIME_RE = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z")
VIA_RE = re.compile(r"[a-z][a-z0-9.:-]{0,39}")
FIELDS = {"ref": REF_RE, "since": TIME_RE, "renewed_at": TIME_RE, "via": VIA_RE}
LOCK_WAIT_S = 3.0


class Fail(Exception):
    def __init__(self, msg, rc=1):
        super().__init__(msg)
        self.rc = rc


def folder():
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    if not os.path.isabs(base):
        raise Fail("sem pasta de estado: XDG_STATE_HOME ou HOME precisa ser caminho absoluto", 2)
    return os.path.join(base, "onion", "work-now")


def path_of(session):
    if not SESSION_RE.fullmatch(session or ""):
        raise Fail("sem id de sessão válido: rode dentro de uma sessão (CLAUDE_CODE_SESSION_ID) ou passe --session", 2)
    return os.path.join(folder(), session + ".json")


def check_ref(ref):
    if not REF_RE.fullmatch(ref):
        raise Fail(f"'{ref[:40]}' não é ref de card (SAC-12, KG-12 ou KG-vps-12)", 2)
    return ref


def parse(raw):
    """Os cards de um registro, ou None se a forma é outra: quem lê nunca toma arquivo torto por «sem card»."""
    try:
        cards = json.loads(raw)["cards"]
        ok = all(c["repo"].isprintable() and all(p.fullmatch(c[k]) for k, p in FIELDS.items()) for c in cards)
        for c in cards:      # a data tem de existir: 2026-13-45 casa a expressão
            datetime.datetime.fromisoformat(c["since"]), datetime.datetime.fromisoformat(c["renewed_at"])
    except (ValueError, KeyError, TypeError, AttributeError, RecursionError):
        return None
    return cards if ok and isinstance(cards, list) else None


def read(path):
    """Os cards do registro em `path`; [] se não existe, Fail se não se lê. FIFO, link e pasta não prendem nem enganam."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW | os.O_CLOEXEC)
    except FileNotFoundError:
        return []
    except OSError as exc:
        raise Fail(f"registro ilegível: {path} ({exc.strerror})")
    with os.fdopen(fd, "rb") as fh:
        cards = parse(fh.read(1 << 20)) if stat.S_ISREG(os.fstat(fd).st_mode) else None
    if cards is None:
        raise Fail(f"registro ilegível: {path}")
    return cards


def repo_name():
    """O nome do checkout principal da pasta de agora; a worktree responde pelo principal, e fora de um git é a pasta."""
    r = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], capture_output=True, text=True, timeout=5)
    home = os.path.realpath(r.stdout.strip() if r.returncode == 0 and r.stdout.strip() else os.getcwd())
    return os.path.basename(os.path.dirname(home) if os.path.basename(home) == ".git" else home)


@contextlib.contextmanager
def locked(until=None):
    """Uma escrita por vez na pasta: os subagentes de uma sessão dividem o id dela. `until` (relógio monotônico) é o fim da
    espera; quem faz duas escritas passa o mesmo às duas, e o teto vale para a soma."""
    os.makedirs(folder(), mode=0o700, exist_ok=True)
    os.chmod(folder(), 0o700)
    fd = os.open(os.path.join(folder(), ".lock"), os.O_RDWR | os.O_CREAT | os.O_CLOEXEC, 0o600)
    try:
        limit = time.monotonic() + LOCK_WAIT_S if until is None else until
        while True:
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                if time.monotonic() >= limit:
                    raise Fail("outra escrita segura a trava do registro")
                time.sleep(0.05)
        yield
    finally:
        os.close(fd)


def write(path, session, repo, cards):
    if not cards:
        with contextlib.suppress(FileNotFoundError):
            os.unlink(path)
        return
    fd, tmp = tempfile.mkstemp(prefix=".", suffix=".tmp", dir=folder())   # o mkstemp já cria 0600
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump({"schema": SCHEMA, "session": session, "repo": repo, "cards": cards}, fh, ensure_ascii=False)
        os.replace(tmp, path)
    except BaseException:
        os.unlink(tmp)
        raise


def same(card, ref, repo):
    return card["ref"] == ref and (not ref.startswith("KG-") or card["repo"] == repo)


def declare(session, ref, via, until=None):
    path, repo = path_of(session), repo_name()
    check_ref(ref)
    if not VIA_RE.fullmatch(via):
        raise Fail(f"--via fora da forma: '{via[:40]}'", 2)
    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    with locked(until):
        cards = read(path)
        old = next((c for c in cards if same(c, ref, repo)), None)
        if old:
            old.update(renewed_at=now, via=via)
        else:
            cards.append({"ref": ref, "repo": repo, "since": now, "renewed_at": now, "via": via})
        write(path, session, repo, cards)


def clear(session, ref=None, until=None):
    path, repo = path_of(session), repo_name()
    if ref is not None:
        check_ref(ref)
    if not os.path.lexists(path):
        return
    with locked(until):
        cards = read(path) if ref is not None else []
        write(path, session, repo, [c for c in cards if not same(c, ref, repo)])


def sessions():
    try:
        names = sorted(os.listdir(folder()))
    except FileNotFoundError:
        return []
    return [n[:-5] for n in names if n.endswith(".json") and SESSION_RE.fullmatch(n[:-5])]


def rename(old, new, until=None):
    """Troca a ref em todas as sessões. A sessão que falha sai no stderr, e as outras seguem; devolve quantas falharam."""
    check_ref(old), check_ref(new)
    repo, failed, until = repo_name(), 0, time.monotonic() + LOCK_WAIT_S if until is None else until
    for session in sessions():
        path = path_of(session)
        try:
            with locked(until):
                cards = read(path)
                if any(same(c, old, repo) for c in cards):
                    kept = [c for c in cards if not same(c, new, repo)]
                    write(path, session, repo, [dict(c, ref=new) if same(c, old, repo) else c for c in kept])
        except (Fail, OSError) as exc:
            failed += 1
            print(f"work-now: a sessão {session} segue com {old}: {exc}", file=sys.stderr)
    return failed


def show(as_json):
    rows = []
    for session in sessions():
        try:
            rows.append({"session": session, "cards": read(path_of(session))})
        except (Fail, OSError) as exc:
            rows.append({"session": session, "cards": None, "error": str(exc)})
    if as_json:
        print(json.dumps({"sessions": rows}, ensure_ascii=False, indent=2))
        return
    for r in rows:
        if r["cards"] is None:
            print(f"{r['session']}\tilegível")
        for c in r["cards"] or []:
            print("\t".join((r["session"], c["ref"], c["repo"], c["since"], c["renewed_at"], c["via"])))


def main(argv):
    opts, pos, i = {"--session": os.environ.get("CLAUDE_CODE_SESSION_ID", ""), "--via": "manual", "--wait": str(LOCK_WAIT_S)}, [], 1
    while i < len(argv):
        if argv[i] in opts and i + 1 < len(argv):
            opts[argv[i]] = argv[i + 1]
            i += 1
        else:
            pos.append(argv[i])
        i += 1
    verb = argv[0] if argv else ""
    if not re.fullmatch(r"[0-9]([.][0-9]{1,6})?", opts["--wait"]) or float(opts["--wait"]) > LOCK_WAIT_S:
        raise Fail(f"--wait vai de 0 a {LOCK_WAIT_S:g} segundos", 2)
    until = time.monotonic() + float(opts["--wait"])
    if verb == "set" and len(pos) == 1:
        declare(opts["--session"], pos[0], opts["--via"], until)
    elif verb == "clear" and len(pos) == 1:
        clear(opts["--session"], None if pos[0] == "--all" else pos[0], until)
    elif verb == "rename" and len(pos) == 2:
        return 1 if rename(*pos, until) else 0
    elif verb == "list" and pos in ([], ["--json"]):
        show(bool(pos))
    else:
        raise Fail("uso: work_now.py set <CARD> [--via <quem>] | clear <CARD>|--all | rename <KG-n> <CARD> | list [--json]   (--session <id> troca a sessão; --wait <s> a espera)", 2)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except (Fail, OSError, subprocess.SubprocessError) as exc:
        print(f"work-now: {exc}", file=sys.stderr)
        sys.exit(getattr(exc, "rc", 1))
