#!/usr/bin/env python3
"""As previsões de entrega dadas ao maestro, por card, num registro local (KG-vps-867).

Uso (do dono da cena; o registro mora na máquina que serve a cena):
  python3 -I scene_forecasts.py add <ref> --from <hora> --until <hora> --by <quem> [--title <texto>] [--cause <texto>]
  python3 -I scene_forecasts.py done <ref> --by <quem> [--at <hora>]
  python3 -I scene_forecasts.py list            o que a cena serve em /api/work/forecasts, em JSON
  python3 -I scene_forecasts.py --selftest

  - Hora em ISO 8601 com fuso (2026-12-28T03:00-03:00). `ref` na forma da lista de cards: KG-1, KG-vps-1, SAC-1 ou <repo>/KG-1.
  - Só acréscimo: a previsão nova do mesmo card substitui a que valia, que fica no arquivo com o motivo (`cause`, exigido na troca). A
    entrega (`done`) fecha a previsão; outra depois dela é um ciclo novo.
  - Recusa, com motivo e sem gravar: hora sem fuso, `from` maior que `until`, `until` que já passou, texto vazio ou acima do limite, troca
    igual à que vale, entrega de card sem previsão aberta, entrega no futuro ou antes da previsão.
  - O registro é ${ONION_FORECASTS_DIR:-$XDG_STATE_HOME/onion/forecasts}/forecasts.jsonl: pasta 0700, arquivo 0600, fora do repo. Linha torta não
    derruba a leitura: sai contada em `unreadable`, e a fonte vira `degraded`. Sem registro, `absent`; o que não se lê é `unmeasured`.
  - Previsão não é espera (doutrina da data no compromisso) e nada aqui calcula hora: só repete a que alguém deu.

rc: 0 gravou ou leu · 1 recusou · 2 uso errado ou registro que não se lê
"""
import datetime as dt
import fcntl
import hashlib
import json
import os
import re
import stat
import sys
import time

REF = re.compile(r"(?:[A-Za-z0-9][A-Za-z0-9._-]{0,99}/)?[A-Z][A-Z0-9]{0,9}(?:-[a-z]{1,10})?-[0-9]{1,9}", re.ASCII)
ISO = re.compile(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2}(?:\.\d{1,6})?)?(?:Z|[+-]\d{2}:\d{2})", re.ASCII)
LIMITS = {"title": 200, "by": 60, "cause": 300}
MAX_BYTES = 4 * 1024 * 1024
KEEP_DAYS = 30   # a entrega mais velha que isto sai da resposta (segue no arquivo); a previsão aberta nunca sai
FIELDS = {"add": {"op", "ref", "title", "from", "until", "said_at", "by", "cause"}, "done": {"op", "ref", "done_at", "said_at", "by"}}


class Refused(ValueError):
    """O pedido não entra no registro; a mensagem diz por quê."""


def folder():
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.environ.get("ONION_FORECASTS_DIR") or os.path.join(base, "onion", "forecasts")


def path():
    return os.path.join(folder(), "forecasts.jsonl")


def utcnow():
    return dt.datetime.now(dt.timezone.utc)


def parse_time(value, name):
    if not isinstance(value, str) or not ISO.fullmatch(value):
        raise Refused(f"{name}: a hora tem de ser ISO 8601 com fuso, como 2026-12-28T03:00-03:00")
    try:
        return dt.datetime.fromisoformat(value.replace("Z", "+00:00")).astimezone(dt.timezone.utc)
    except (ValueError, OverflowError):
        raise Refused(f"{name}: hora que não existe") from None


def iso(when):
    return when.strftime("%Y-%m-%dT%H:%M:%SZ")


def text(value, name, required=False):
    if value is None and not required:
        return None
    clean = " ".join(value.split()) if isinstance(value, str) else ""
    if not clean:
        raise Refused(f"{name}: texto vazio")
    if len(clean) > LIMITS[name]:
        raise Refused(f"{name}: {len(clean)} caracteres; o limite é {LIMITS[name]}")
    if not clean.isprintable():
        raise Refused(f"{name}: caractere de controle ou invisível")
    return clean


def check(row):
    """A linha na forma do registro, com as horas já lidas; levanta Refused no que não serve. A gravação e a leitura usam a mesma."""
    if not isinstance(row, dict) or row.get("op") not in FIELDS or set(row) != FIELDS[row["op"]]:
        raise Refused("linha fora da forma do registro")
    if not isinstance(row["ref"], str) or not REF.fullmatch(row["ref"]):
        raise Refused("ref: esperava um card como KG-1, KG-vps-1, SAC-1 ou <repo>/KG-1")
    out = {"op": row["op"], "ref": row["ref"], "by": text(row["by"], "by", True), "said_at": parse_time(row["said_at"], "said_at")}
    if row["op"] == "done":
        return {**out, "done_at": parse_time(row["done_at"], "done_at")}
    out.update({"title": text(row["title"], "title"), "cause": text(row["cause"], "cause"),
                "from": parse_time(row["from"], "from"), "until": parse_time(row["until"], "until")})
    if out["from"] > out["until"]:
        raise Refused("from depois de until")
    return out


def read_lines(fd):
    """(linhas boas, quantas ilegíveis) do arquivo aberto."""
    if os.fstat(fd).st_size > MAX_BYTES:
        raise OSError(f"registro acima de {MAX_BYTES} bytes")
    os.lseek(fd, 0, os.SEEK_SET)
    chunks = []
    while chunk := os.read(fd, 1 << 20):
        chunks.append(chunk)
    good, bad = [], 0
    for line in b"".join(chunks).split(b"\n"):
        if not line.strip():
            continue
        try:
            good.append(check(json.loads(line.decode("utf-8"))))
        except (ValueError, RecursionError):   # Refused, JSON torto e UTF-8 torto são ValueError
            bad += 1
    return good, bad


def fold(rows):
    """{ref: o ciclo de agora}: `now` é a previsão que vale, `first` a primeira do ciclo, `moved` quantas trocas houve."""
    cards = {}
    for r in rows:   # a ordem do arquivo é a da gravação
        c = cards.get(r["ref"])
        if r["op"] == "done":
            if c and c["done_at"] is None:
                c["done_at"] = r["done_at"]
        elif c is None or c["done_at"] is not None:
            cards[r["ref"]] = {"now": r, "first": r, "moved": 0, "done_at": None, "title": r["title"]}
        else:
            c.update({"now": r, "moved": c["moved"] + 1, "title": r["title"] or c["title"]})
    return cards


def record(row, now=None):
    """Confere o pedido contra o que já vale e acrescenta uma linha, sob trava."""
    now = now or utcnow()
    new = check(row)
    os.makedirs(folder(), mode=0o700, exist_ok=True)
    fd = os.open(path(), os.O_RDWR | os.O_APPEND | os.O_CREAT | os.O_NOFOLLOW | os.O_CLOEXEC | os.O_NONBLOCK, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        os.fchmod(fd, 0o600)
        old = fold(read_lines(fd)[0]).get(new["ref"])
        live = old if old and old["done_at"] is None else None
        if new["op"] == "add":
            if new["until"] <= now:
                raise Refused("until: essa hora já passou")
            if live and (live["now"]["from"], live["now"]["until"]) == (new["from"], new["until"]):
                raise Refused("essa já é a previsão que vale")
            if live and not new["cause"]:
                raise Refused("cause: diga por que a previsão mudou")
        else:
            if not live:
                raise Refused("o card não tem previsão aberta")
            if new["done_at"] > now:
                raise Refused("done_at: entrega no futuro")
            if new["done_at"] < live["first"]["said_at"]:
                raise Refused("done_at: entrega antes da previsão")
        raw = (json.dumps(row, ensure_ascii=False, sort_keys=True) + "\n").encode("utf-8")
        size = os.fstat(fd).st_size
        if size and os.pread(fd, 1, size - 1) != b"\n":   # linha cortada no meio por uma queda: a nova começa na linha dela
            raw = b"\n" + raw
        if size + len(raw) > MAX_BYTES:
            raise OSError(f"registro cheio ({MAX_BYTES} bytes)")
        done = 0
        while done < len(raw):
            done += os.write(fd, raw[done:])
        os.fsync(fd)
    finally:
        os.close(fd)


def forecasts(now=None):
    """O que a cena serve: {rev, status, as_of, reason, unreadable, items}. Nunca lança por causa do registro."""
    now = now or utcnow()
    out = {"status": "measured", "as_of": iso(now), "reason": "", "unreadable": 0, "items": []}
    try:
        fd = os.open(path(), os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC | os.O_NONBLOCK)
        try:
            for left in range(20, -1, -1):   # a gravação dura um instante: espera até 1 s antes de dizer «não medi»
                try:
                    fcntl.flock(fd, fcntl.LOCK_SH | fcntl.LOCK_NB)
                    break
                except BlockingIOError:
                    if not left:
                        raise
                    time.sleep(0.05)
            rows, out["unreadable"] = read_lines(fd)
        finally:
            os.close(fd)
    except FileNotFoundError:
        out.update({"status": "absent", "reason": "ninguém registrou previsão nesta máquina"})
        rows = []
    except BlockingIOError:
        out.update({"status": "unmeasured", "reason": "o registro das previsões estava em gravação"})
        rows = []
    except OSError as exc:
        out.update({"status": "unmeasured", "reason": f"o registro das previsões não se lê ({type(exc).__name__})"})
        rows = []
    if out["unreadable"]:
        out.update({"status": "degraded", "reason": f"linhas ilegíveis no registro: {out['unreadable']}"})
    floor = now - dt.timedelta(days=KEEP_DAYS)
    for ref, c in fold(rows).items():
        if c["done_at"] and c["done_at"] < floor:
            continue
        r = c["now"]
        out["items"].append({
            "ref": ref, "title": c["title"], "from": iso(r["from"]), "until": iso(r["until"]), "said_at": iso(r["said_at"]), "by": r["by"],
            "cause": r["cause"], "moved": c["moved"], "first": {"from": iso(c["first"]["from"]), "until": iso(c["first"]["until"])},
            "done_at": iso(c["done_at"]) if c["done_at"] else None, "overdue": c["done_at"] is None and r["until"] < now})
    out["items"].sort(key=lambda i: (i["from"], i["until"], i["ref"]))
    stable = json.dumps({k: v for k, v in out.items() if k != "as_of"}, ensure_ascii=False, sort_keys=True)
    return {"rev": hashlib.sha256(stable.encode("utf-8")).hexdigest()[:16], **out}


def main(argv):
    if argv == ["list"]:
        got = forecasts()
        print(json.dumps(got, ensure_ascii=False, indent=1))
        return 2 if got["status"] == "unmeasured" else 0
    allowed = {"add": {"--from", "--until", "--by", "--title", "--cause"}, "done": {"--by", "--at"}}
    if len(argv) < 2 or argv[0] not in allowed or len(argv) % 2:
        print(__doc__, file=sys.stderr)
        return 2
    opts = dict(zip(argv[2::2], argv[3::2]))
    if set(opts) - allowed[argv[0]] or len(opts) != (len(argv) - 2) // 2:
        print(__doc__, file=sys.stderr)
        return 2
    now = utcnow()
    row = {"op": argv[0], "ref": argv[1], "by": opts.get("--by"), "said_at": iso(now)}
    if argv[0] == "add":
        row.update({"from": opts.get("--from"), "until": opts.get("--until"), "title": opts.get("--title"), "cause": opts.get("--cause")})
    else:
        row["done_at"] = opts.get("--at", iso(now))
    try:
        record(row, now)
    except Refused as exc:
        print(f"scene-forecasts: RECUSADO: {exc}", file=sys.stderr)
        return 1
    except OSError as exc:
        print(f"scene-forecasts: NÃO GRAVEI: {exc}", file=sys.stderr)
        return 2
    print(f"scene-forecasts: gravado: {row['op']} {row['ref']}")
    return 0


def selftest(only=""):
    import subprocess
    import tempfile
    import threading
    base = dt.datetime(2026, 12, 28, 5, 0, tzinfo=dt.timezone.utc)
    at = lambda h, m=0: iso(base + dt.timedelta(hours=h, minutes=m))
    fails, ran = [], 0

    def add(ref="KG-1", a=1, b=2, now=base, **kw):
        record({"op": "add", "ref": ref, "title": "Exemplo", "from": at(a), "until": at(b), "said_at": iso(now), "by": "core", "cause": None, **kw}, now)

    def done(ref="KG-1", when=1.5, now=None):
        now = now or base + dt.timedelta(hours=when)
        record({"op": "done", "ref": ref, "done_at": at(when), "said_at": iso(now), "by": "core"}, now)

    def refuses(word, fn):
        before = open(path(), "rb").read() if os.path.exists(path()) else b""
        try:
            fn()
        except Refused as exc:
            after = open(path(), "rb").read() if os.path.exists(path()) else b""
            return word in str(exc) and before == after
        return False

    def one(now=base):
        got = forecasts(now)
        return got["items"][0] if len(got["items"]) == 1 else {}

    def case_absent():
        got = forecasts(base)
        return got["status"] == "absent" and got["items"] == [] and got["reason"]

    def case_add():
        add()
        i = one()
        return i["ref"] == "KG-1" and i["from"] == at(1) and i["until"] == at(2) and i["moved"] == 0 and i["done_at"] is None and i["overdue"] is False \
            and stat.S_IMODE(os.stat(path()).st_mode) == 0o600 and stat.S_IMODE(os.stat(folder()).st_mode) == 0o700

    def case_mode():
        add()
        os.chmod(path(), 0o644)
        add("KG-2")
        return stat.S_IMODE(os.stat(path()).st_mode) == 0o600

    def case_zone():
        add(**{"from": "2026-12-28T03:00-03:00", "until": "2026-12-28T03:40-03:00"})
        i = one()
        return i["from"] == "2026-12-28T06:00:00Z" and i["until"] == "2026-12-28T06:40:00Z" \
            and refuses("fuso", lambda: add("KG-2", **{"until": "2026-12-28T09:00"})) and refuses("não existe", lambda: add("KG-2", until="2026-12-32T09:00Z"))

    def case_order():
        return refuses("depois de until", lambda: add(a=3, b=2))

    def case_past():
        add("KG-2", a=-1, b=1)   # a faixa já começou, mas não acabou: vale
        return refuses("já passou", lambda: add(a=-2, b=-1)) and refuses("já passou", lambda: add(a=-2, b=0))

    def case_ref():
        for ref in ("SAC-1", "KG-vps-2", "demo-hub/KG-3"):
            add(ref)
        return len(forecasts(base)["items"]) == 3 and all(refuses("ref", lambda r=r: add(r)) for r in ("kg-1", "KG", "../KG-1", "KG-1\n", "a/b/KG-1", 7))

    def case_text():
        return refuses("limite", lambda: add(title="x" * 201)) and refuses("limite", lambda: add(by="x" * 61)) and refuses("limite", lambda: add(cause="x" * 301)) \
            and refuses("by", lambda: add(by=" ")) and refuses("invisível", lambda: add(title="a\u202eb")) and refuses("forma", lambda: add(extra=1))

    def case_moved():
        add()
        ok = refuses("cause", lambda: add(a=3, b=4)) and refuses("já é a previsão", lambda: add(cause="nada mudou"))
        add(a=3, b=4, cause="a revisão achou um erro", title=None)
        i = one()
        return ok and i["moved"] == 1 and i["until"] == at(4) and i["first"] == {"from": at(1), "until": at(2)} and i["cause"] == "a revisão achou um erro" \
            and i["title"] == "Exemplo" and len(open(path()).readlines()) == 2

    def case_done():
        add()
        done()
        i = one(base + dt.timedelta(hours=5))
        return i["done_at"] == at(1.5) and i["overdue"] is False and i["until"] == at(2) and refuses("previsão aberta", done)

    def case_done_bad():
        ok = refuses("previsão aberta", done)
        add()
        return ok and refuses("futuro", lambda: done(when=3, now=base + dt.timedelta(hours=1))) and refuses("antes da previsão", lambda: done(when=-1, now=base))

    def case_again():
        add()
        done()
        add(a=6, b=7, now=base + dt.timedelta(hours=2))
        i = one(base + dt.timedelta(hours=2))
        return i["done_at"] is None and i["moved"] == 0 and i["first"]["from"] == at(6)

    def case_overdue():
        add()
        a, b = forecasts(base + dt.timedelta(hours=2)), forecasts(base + dt.timedelta(hours=2, seconds=1))
        return a["items"][0]["overdue"] is False and b["items"][0]["overdue"] is True and a["rev"] != b["rev"] and one(base + dt.timedelta(days=90))["overdue"] is True

    def case_window():
        add()
        done()
        return one(base + dt.timedelta(days=KEEP_DAYS)) and forecasts(base + dt.timedelta(days=KEEP_DAYS, hours=2))["items"] == []

    def case_broken():
        add()
        with open(path(), "ab") as fh:
            fh.write(b'{"op":"add"\n\xff\xfe\n[]\n{"op":"add","ref":"KG-9"')   # a última sem quebra, como numa queda
        add("KG-2")
        got = forecasts(base)
        return got["status"] == "degraded" and got["unreadable"] == 4 and "4" in got["reason"] and [i["ref"] for i in got["items"]] == ["KG-1", "KG-2"]

    def case_unmeasured():
        os.makedirs(path())
        folder_at = forecasts(base)
        os.rmdir(path())
        os.symlink("/etc/hostname", path())
        link = forecasts(base)
        os.unlink(path())
        os.mkfifo(path())
        pipe = forecasts(base)
        return all(g["status"] == "unmeasured" and g["items"] == [] and g["reason"] for g in (folder_at, link, pipe))

    def case_locked():
        add()
        with open(path(), "rb") as fh:
            fcntl.flock(fh, fcntl.LOCK_EX)
            stuck = forecasts(base)
            threading.Timer(0.2, lambda: fcntl.flock(fh, fcntl.LOCK_UN)).start()
            return stuck["status"] == "unmeasured" and "gravação" in stuck["reason"] and forecasts(base)["status"] == "measured"

    def case_huge():
        add()
        with open(path(), "ab") as fh:
            fh.truncate(MAX_BYTES + 1)
        return forecasts(base)["status"] == "unmeasured"

    def case_rev():
        add()
        a, b = forecasts(base), forecasts(base + dt.timedelta(minutes=5))
        return a["rev"] == b["rev"] and a["as_of"] != b["as_of"]

    def case_together():
        env = dict(os.environ)
        run = [subprocess.Popen([sys.executable, "-I", os.path.abspath(__file__), "add", f"KG-{n}", "--from", "2999-01-01T00:00Z", "--until", "2999-01-02T00:00Z",
                                 "--by", "core", "--title", "x" * 200], env=env, stdout=subprocess.DEVNULL) for n in range(1, 13)]
        rcs = [p.wait() for p in run]
        gate = open(path(), "rb")   # com a trava na mão de outro, nenhum passa; solta, só um grava
        fcntl.flock(gate, fcntl.LOCK_EX)
        same = [subprocess.Popen([sys.executable, "-I", os.path.abspath(__file__), "add", "KG-50", "--from", "2999-01-01T00:00Z", "--until", "2999-01-02T00:00Z",
                                  "--by", "core"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL) for _ in range(12)]
        time.sleep(0.6)
        held = all(p.poll() is None for p in same)
        gate.close()
        won = sorted(p.wait() for p in same)
        got = forecasts()
        return not any(rcs) and held and won == [0] + [1] * 11 and got["status"] == "measured" and len(got["items"]) == 13

    def case_cli():
        def run(*a):
            return subprocess.run([sys.executable, "-I", os.path.abspath(__file__), *a], env=dict(os.environ), capture_output=True, text=True)
        good = run("add", "KG-1", "--from", "2999-01-01T00:00Z", "--until", "2999-01-02T00:00Z", "--by", "core")
        got = run("list")
        return good.returncode == 0 and run("done", "KG-1", "--by", "core").returncode == 0 and json.loads(got.stdout)["items"][0]["ref"] == "KG-1" \
            and run("add", "KG-1", "--from", "2020-01-01T00:00Z", "--until", "2020-01-02T00:00Z", "--by", "core").returncode == 1 \
            and [run(*a).returncode for a in ((), ("add",), ("add", "KG-1", "--nope", "1"), ("done", "KG-1", "--by", "a", "--by", "b"), ("list", "x"))] == [2] * 5

    names = {"sem registro": case_absent, "a previsão gravada volta": case_add, "o arquivo aberto a todos é fechado": case_mode, "fuso": case_zone,
             "from depois de until": case_order, "hora no passado": case_past, "ref": case_ref, "texto": case_text, "troca": case_moved, "entrega": case_done,
             "entrega recusada": case_done_bad, "ciclo novo": case_again, "vencida": case_overdue, "janela": case_window, "linha torta": case_broken,
             "registro que não se lê": case_unmeasured, "registro em gravação": case_locked, "registro grande demais": case_huge, "rev": case_rev, "ao mesmo tempo": case_together, "linha de comando": case_cli}
    kept = os.environ.get("ONION_FORECASTS_DIR")
    for name, fn in names.items():
        if not name.startswith(only):
            continue
        with tempfile.TemporaryDirectory() as tmp:
            os.environ["ONION_FORECASTS_DIR"] = os.path.join(tmp, "f")
            if fn in (case_unmeasured,):
                os.makedirs(folder())
            try:
                ok = bool(fn())
            except Exception as exc:   # o caso que estoura é um caso que reprova
                ok = False
                name = f"{name} ({type(exc).__name__}: {exc})"
        ran += 1
        print(("ok   " if ok else "FALHA ") + name)
        if not ok:
            fails.append(name)
    if kept is None:
        os.environ.pop("ONION_FORECASTS_DIR", None)
    else:
        os.environ["ONION_FORECASTS_DIR"] = kept
    print(f"{ran - len(fails)}/{ran}")
    return 0 if ran and not fails else 1


if __name__ == "__main__":
    if sys.argv[1:2] == ["--selftest"]:
        sys.exit(selftest(" ".join(sys.argv[2:])))
    sys.exit(main(sys.argv[1:]))
