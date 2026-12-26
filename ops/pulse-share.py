#!/usr/bin/env python3
"""O retrato mínimo das sessões de uma máquina, para a cena de outra (nó Q_VPS_PULSE do mapa dos mundos 3D). Core-only.

  pulse-share.py pack    [--tsv <retrato>]                       escreve o JSON mínimo no stdout (na máquina de origem)
  pulse-share.py receive --machine <nome> [--dir <pasta>]        lê o JSON do stdin e grava <pasta>/<nome>.tsv
  pulse-share.py --selftest

Este arquivo não abre rede, não usa chave e não agenda nada: quem liga as duas pontas é decisão do maestro.

O QUE VIAJA: a hora da medida, se as sessões foram medidas, e por sessão {repo, classe, minutos parada}; das que estão
fora da lista REPOS, só a contagem. Nome e id de sessão, fila, detalhe, caminho, PR e nome da máquina não saem.
O campo `busy` (sim ou não: ocupada agora) está pronto e DESLIGADO: só `pack --busy` o escreve, e nada aqui o chama assim.
Ligar aumenta o que viaja: é decisão do maestro. O recebedor já o aceita; sem o campo, a cena fica na dúvida.

QUEM MANDA EM QUÊ. --machine e --dir vêm da linha da chave na máquina de destino, nunca do conteúdo nem do comando que
o cliente pede. O recebedor recusa inteiro, nunca corta nem conserta: o último retrato bom fica e envelhece sozinho.
A hora do arquivo é a da MEDIDA, não a da chegada: um envio repetido não pode parecer fresco.

rc  0 ok · 2 uso · 3 recusado (o código sai no stdout e no refused.log, sem nada do conteúdo) · 4 falha de escrita
"""
import argparse
import fcntl
import hashlib
import json
import os
import re
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time

# Nome exato da pasta -> nome que viaja. Lista fechada: o prefixo onion- não serve de filtro (há pasta onion-… com nome
# de terceiros). Repo novo entra só com a palavra do maestro.
REPOS = {"onion-evolve": "onion-evolve", "onion-factory-viz": "onion-factory", "onion-factory": "onion-factory",
         "onion-construction": "onion-construction"}
CLASSES = ("ACTIVE", "IDLE_WITH_QUEUE", "IDLE_WITH_BACKLOG", "IDLE_NO_QUEUE", "PARKED", "UNREACHABLE", "PARK_UNMEASURED")
BUSY_NOTE = "harness: busy"   # o campo do baton-pulse.sh que prova a ocupada; a cena lê o mesmo (adapter_baton_pulse.py)
MAX_BYTES, MAX_SESSIONS, MAX_COUNT, FUTURE_S = 16384, 50, 1_000_000, 120
MACHINE_RE = re.compile(r"(?=.{1,63}\Z)[a-z0-9]+(?:-[a-z0-9]+)*")   # a mesma régua do adaptador da cena: vira nome de arquivo
HEAD = "kind\tref\tclass\trepo\tidle_min\tqueue\tsource\tdetail\thost"
LOG_MAX = 65536
READ_S = 30


class Refused(Exception):
    pass


def state_home():
    return os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "onion")


def pack(tsv, host, busy=False):
    # só o \n separa linhas: splitlines() também parte em U+2028 e \x85, que o nome de uma sessão pode trazer, e a
    # sessão partida sumia sem ser contada
    with open(tsv, encoding="utf-8", newline="\n") as fh:
        measured_at = int(os.fstat(fh.fileno()).st_mtime)
        lines = [ln for ln in fh.read().split("\n") if ln]
    head = lines[0].split("\t") if lines else []
    if not {"kind", "host"} <= set(head):
        raise Refused("no-host-column")   # sem ela não se sabe quais sessões são desta máquina
    cells = [ln.split("\t") for ln in lines[1:]]
    if any(c[0] == "session" and len(c) != len(head) for c in cells):
        raise Refused("bad-row")
    rows = [dict(zip(head, c)) for c in cells]
    measured = any(r["kind"] == "measure" and r.get("ref") == "sessions" and r.get("class") == "MEASURED" for r in rows)
    sessions, others = [], 0
    for r in rows if measured else []:
        if r["kind"] != "session" or r.get("host") != host:
            continue
        name = REPOS.get(r.get("repo"))
        if name is None or r.get("class") not in CLASSES:
            others += 1
            continue
        idle = r.get("idle_min") or ""
        sessions.append({"repo": name, "class": r["class"], "idle_min": min(int(idle), MAX_COUNT) if re.fullmatch(r"[0-9]{1,9}", idle) else None})
        if busy:
            sessions[-1]["busy"] = (r.get("detail") or "").split(" · ")[1:2] == [BUSY_NOTE]
    return {"v": 1, "measured_at": measured_at, "measured": measured, "sessions": sessions, "others": others}


def _is_count(x):
    return type(x) is int and 0 <= x <= MAX_COUNT


def _no_dup(pairs):
    if len({k for k, _ in pairs}) != len(pairs):
        raise Refused("schema")
    return dict(pairs)


def check(raw, now):
    if len(raw) > MAX_BYTES:
        raise Refused("too-big")
    try:
        d = json.loads(raw.decode("utf-8"), object_pairs_hook=_no_dup)
    except (ValueError, RecursionError):
        raise Refused("not-json") from None
    if not isinstance(d, dict) or set(d) != {"v", "measured_at", "measured", "sessions", "others"}:
        raise Refused("schema")
    if type(d["v"]) is not int or d["v"] != 1 or type(d["measured_at"]) is not int or d["measured_at"] < 0 \
            or type(d["measured"]) is not bool or not _is_count(d["others"]) or not isinstance(d["sessions"], list):
        raise Refused("schema")
    if len(d["sessions"]) > MAX_SESSIONS:
        raise Refused("too-many")
    if not d["measured"] and (d["sessions"] or d["others"]):
        raise Refused("schema")
    for s in d["sessions"]:
        if not isinstance(s, dict) or set(s) - {"busy"} != {"repo", "class", "idle_min"}:
            raise Refused("schema")
        if not isinstance(s["repo"], str) or s["repo"] not in REPOS.values():   # a lista fechada vale nos dois lados
            raise Refused("repo-name")
        if s["class"] not in CLASSES if isinstance(s["class"], str) else True:
            raise Refused("class")
        if s["idle_min"] is not None and not _is_count(s["idle_min"]):
            raise Refused("schema")
        if type(s.get("busy", False)) is not bool:
            raise Refused("schema")
    if d["measured_at"] > now + FUTURE_S:
        raise Refused("future")
    return d


def to_tsv(d, machine):
    out = [HEAD]
    for i, s in enumerate(d["sessions"], 1):
        idle = "" if s["idle_min"] is None else str(s["idle_min"])
        out.append("\t".join(("session", f"{machine}-{i}", s["class"], s["repo"], idle, "", "share",
                              f"sessão · {BUSY_NOTE}" if s.get("busy") else "", machine)))
    if d["others"]:
        out.append("\t".join(("gap", "other-sessions", "-", "-", "", str(d["others"]), "share", "outras sessões", machine)))
    out.append("\t".join(("measure", "sessions", "MEASURED" if d["measured"] else "DEGRADED", "-", "", "", "-", "—", machine)))
    body = "\n".join(out) + "\n"
    # a cena lê o retrato sem a linha final `sha` como truncado
    return body + "\t".join(("sha", hashlib.sha256(body.encode()).hexdigest()[:16], "-", "-", "", "", "-", "", machine)) + "\n"


def log_refusal(folder, code, now):
    path = os.path.join(folder, "refused.log")
    fresh = not os.path.exists(path) or os.path.getsize(path) > LOG_MAX
    with open(path, "w" if fresh else "a", encoding="ascii") as fh:
        fh.write(f"{int(now)} {code}\n")


def _late(*_):
    raise TimeoutError


def receive(stream, machine, folder, now):
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, machine + ".tsv")
    # lê ANTES da trava e com teto: uma conexão muda (o notebook que dormiu no meio) prenderia os envios seguintes
    raw = None
    signal.signal(signal.SIGALRM, _late)
    signal.alarm(READ_S)
    try:
        raw = stream.read(MAX_BYTES + 1)
    except TimeoutError:
        pass
    finally:
        signal.alarm(0)
    with open(os.path.join(folder, "." + machine + ".lock"), "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            if raw is None:
                raise Refused("timeout")
            d = check(raw, now)
            last = os.stat(path).st_mtime if os.path.exists(path) else -1
            # um arquivo gravado com o relógio daqui errado (no futuro) não pode travar os próximos
            if d["measured_at"] <= last <= now + FUTURE_S:
                raise Refused("not-newer")
        except Refused as exc:
            log_refusal(folder, str(exc), now)
            raise
        fd, tmp = tempfile.mkstemp(dir=folder, prefix=".tmp-")
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                fh.write(to_tsv(d, machine))
            os.chmod(tmp, 0o644)
            os.utime(tmp, (d["measured_at"], d["measured_at"]))
            os.replace(tmp, path)
        except BaseException:
            os.unlink(tmp)
            raise


def main(argv):
    if argv == ["--selftest"]:
        return selftest()
    p = argparse.ArgumentParser(prog="pulse-share.py")
    sub = p.add_subparsers(dest="cmd", required=True)
    a = sub.add_parser("pack")
    a.add_argument("--tsv", default=os.path.join(os.environ.get("BATON_STATE_DIR") or os.path.join(state_home(), "baton"),
                                                 "pulse-latest.tsv"))
    a.add_argument("--host", default=socket.gethostname())
    a.add_argument("--busy", action="store_true", help="manda também se a sessão está ocupada (desligado: ver o cabeçalho)")
    a = sub.add_parser("receive")
    a.add_argument("--machine", required=True)
    a.add_argument("--dir", default=os.path.join(state_home(), "pulse-remote"))
    o = p.parse_args(argv)
    try:
        if o.cmd == "pack":
            text = json.dumps(pack(o.tsv, o.host, o.busy), separators=(",", ":"))
            check(text.encode(), time.time())   # não manda o que o outro lado recusaria
            print(text)
        else:
            if not MACHINE_RE.fullmatch(o.machine):
                p.error("--machine inválido")
            receive(sys.stdin.buffer, o.machine, o.dir, time.time())
            print("ok")
    except Refused as exc:
        print(f"refused {exc}")
        return 3
    except (OSError, UnicodeDecodeError) as exc:
        print(f"pulse-share: {type(exc).__name__}", file=sys.stderr)
        return 4
    return 0


def selftest():
    base = tempfile.mkdtemp(prefix="pulse-share-")
    me, now, n = os.path.abspath(__file__), int(time.time()), [0, 0]
    box = os.path.join(base, "box")
    out = os.path.join(box, "notebook.tsv")
    log = os.path.join(box, "refused.log")

    def run(args, data=b""):
        r = subprocess.run([sys.executable, "-I", me] + args, input=data, capture_output=True, timeout=30)
        return r.returncode, r.stdout.decode().strip()

    def case(name, cond):
        n[0] += 1
        n[1] += bool(cond)
        print(("  ✓ " if cond else "  ✗ ") + name)

    def read(path):
        try:
            with open(path, encoding="utf-8") as fh:
                return fh.read()
        except FileNotFoundError:
            return ""

    def msg(**kw):
        d = {"v": 1, "measured_at": now - 60, "measured": True, "others": 0,
             "sessions": [{"repo": "onion-evolve", "class": "ACTIVE", "idle_min": 0}]}
        d.update(kw)
        return json.dumps(d).encode()

    def send(data):
        return run(["receive", "--machine", "notebook", "--dir", box], data)

    try:
        tsv = os.path.join(base, "pulse.tsv")
        rows = [("session", "id-secreto", "ACTIVE", "onion-evolve", "3", "9", "peers", "nome-secreto · fila", "box-a"),
                ("session", "x2", "IDLE_NO_QUEUE", "onion-factory-viz", "", "0", "peers", "d", "box-a"),
                ("session", "x3", "ACTIVE", "onion-cliente", "0", "0", "peers", "d", "box-a"),
                ("session", "x4", "ACTIVE", "onion-evolve", "0", "0", "peers", "d", "box-b"),
                ("session", "x5", "UNREACHABLE", "onion-evolve", "0", "0", "peers", "d", ""),
                ("pr", "#1", "CI_OK", "onion-evolve", "", "", "gh", "pr-secreto", ""),
                ("measure", "sessions", "MEASURED", "-", "", "", "-", "—", "")]
        with open(tsv, "w", encoding="utf-8") as fh:
            fh.write("\n".join([HEAD] + ["\t".join(r) for r in rows]) + "\n")
        os.utime(tsv, (now - 90, now - 90))
        rc, text = run(["pack", "--tsv", tsv, "--host", "box-a"])
        d = json.loads(text) if rc == 0 else {}
        case("pack leva só as sessões desta máquina, com o nome público do repo", d.get("sessions") == [
            {"repo": "onion-evolve", "class": "ACTIVE", "idle_min": 3},
            {"repo": "onion-factory", "class": "IDLE_NO_QUEUE", "idle_min": None}])
        case("repo fora da lista vira contagem, sem o nome", d.get("others") == 1 and "cliente" not in text)
        case("nada de id, nome, detalhe, PR ou máquina", not any(w in text for w in ("secreto", "box-a", "#1", "fila")))
        case("a hora é a da medida", d.get("measured_at") == now - 90)
        case("o que o pack escreve o receive aceita", send(text.encode())[0] == 0 and "outras sessões" in read(out))
        def packed(*lines, flags=()):
            with open(tsv, "w", encoding="utf-8", newline="\n") as fh:
                fh.write("\n".join((HEAD,) + lines + ("\t".join(rows[-1]),)) + "\n")
            code, text = run(["pack", "--tsv", tsv, "--host", "box-a", *flags])
            return (code, json.loads(text)) if code == 0 else (code, text)

        odd = [packed("\t".join(rows[0]).replace("fila", f"a{c}b")) for c in ("\x85", "\r", "\x0c", "\u2028")]
        case("separador de linha exótico no detalhe não some com a sessão",
             all(code == 0 and len(p["sessions"]) == 1 and p["others"] == 0 for code, p in odd))
        told = ["\t".join(rows[0]).replace("nome-secreto · fila", t) for t in
                (f"n · {BUSY_NOTE} · fila", "n · atividade há 2min", f"n · x · {BUSY_NOTE}", BUSY_NOTE, "")]
        case("sem --busy o campo não sai, nem da sessão ocupada", all("busy" not in x for x in packed(*told)[1]["sessions"]))
        case("com --busy sai só sim ou não, e na dúvida não",
             [x["busy"] for x in packed(*told, flags=("--busy",))[1]["sessions"]] == [True, False, False, False, False])
        case("linha de sessão com coluna a menos recusa", packed("session\tx\tACTIVE") == (3, "refused bad-row"))
        case("o pack não manda o que o receive recusaria", packed(*["\t".join(rows[0])] * (MAX_SESSIONS + 1)) == (3, "refused too-many"))
        case("minutos demais ficam no teto", packed("\t".join(rows[0]).replace("\t3\t", "\t2000000\t"))[1]["sessions"][0]["idle_min"] == MAX_COUNT)
        with open(tsv, "w", encoding="utf-8") as fh:
            fh.write(HEAD.rsplit("\t", 1)[0] + "\n")
        case("retrato sem a coluna host não sai", run(["pack", "--tsv", tsv]) == (3, "refused no-host-column"))
        with open(tsv, "w", encoding="utf-8") as fh:
            fh.write(HEAD + "\n" + "\t".join(rows[0]) + "\n")
        rc, text = run(["pack", "--tsv", tsv, "--host", "box-a"])
        case("sessões não medidas saem como não medidas, nunca como nenhuma",
             rc == 0 and json.loads(text)["measured"] is False and json.loads(text)["sessions"] == [])

        rc, _ = send(msg())
        good = read(out)
        case("aceita, e a hora do arquivo é a da medida", rc == 0 and int(os.stat(out).st_mtime) == now - 60)
        case("o retrato termina na linha sha, que diz à cena que ele chegou inteiro", good.splitlines()[-1].startswith("sha\t"))
        case("quem roda a cena consegue ler o retrato (0644)", os.stat(out).st_mode & 0o777 == 0o644)
        case("a máquina vem da linha da chave", good.splitlines()[1].endswith("\tnotebook"))
        pad = msg(measured_at=now - 50)
        case("no teto passa", send(pad + b" " * (MAX_BYTES - len(pad)))[0] == 0)
        good = read(out)
        one = {"repo": "onion-evolve", "class": "ACTIVE", "idle_min": 0}
        for name, code, data in (
                ("um byte acima do teto", "too-big", pad + b" " * (MAX_BYTES + 1 - len(pad))),
                ("campo a mais", "schema", msg(measured_at=now - 40, note="oi")),
                ("campo a mais na sessão", "schema", msg(measured_at=now - 40, sessions=[dict(one, detail="x")])),
                ("máquina vinda do conteúdo", "schema", msg(measured_at=now - 40, machine="vps")),
                ("chave repetida", "schema", msg(measured_at=now - 40)[:-1] + b', "v": 1}'),
                ("número negativo", "schema", msg(measured_at=now - 40, others=-1)),
                ("sessões num retrato que se diz não medido", "schema", msg(measured_at=now - 40, measured=False)),
                ("booleano no lugar de número", "schema", msg(measured_at=now - 40, others=True)),
                ("classe desconhecida", "class", msg(measured_at=now - 40, sessions=[dict(one, **{"class": "ROOT"})])),
                ("nome com tab e quebra de linha", "repo-name", msg(measured_at=now - 40, sessions=[dict(one, repo="a\tb\n")])),
                ("nome com quebra de linha no fim", "repo-name", msg(measured_at=now - 40, sessions=[dict(one, repo="a\n")])),
                ("repo fora da lista fechada", "repo-name", msg(measured_at=now - 40, sessions=[dict(one, repo="cliente-x")])),
                ("sessões demais", "too-many", msg(measured_at=now - 40, sessions=[one] * (MAX_SESSIONS + 1))),
                ("não é JSON", "not-json", b"\xff\xfe"),
                ("aninhamento fundo", "not-json", b"[" * MAX_BYTES),
                ("hora repetida", "not-newer", msg(measured_at=now - 50)),
                ("hora mais antiga", "not-newer", msg(measured_at=now - 55)),
                ("hora do futuro", "future", msg(measured_at=now + 3600))):
            case(f"recusa {name}: {code}, e o último bom fica",
                 send(data) == (3, f"refused {code}") and read(out) == good and int(os.stat(out).st_mtime) == now - 50)
        for bad in ("true", 1, 0, None, [], {}):
            case(f"recusa busy que não é sim ou não ({bad!r})",
                 send(msg(measured_at=now - 40, sessions=[dict(one, busy=bad)])) == (3, "refused schema") and read(out) == good)
        lines = read(log).splitlines()
        case("o log da recusa tem só hora e código", len(lines) == 24
             and all(re.fullmatch(r"\d+ [a-z-]+", ln) for ln in lines))
        case("sessões não medidas chegam como DEGRADED, a palavra que a cena lê",
             send(msg(measured_at=now - 35, measured=False, sessions=[]))[0] == 0 and "measure\tsessions\tDEGRADED\t" in read(out))
        cell = {}
        for i, (key, extra) in enumerate((("antigo", {}), ("sim", {"busy": True}), ("não", {"busy": False}))):
            code = send(msg(measured_at=now - 34 + i, sessions=[dict(one, **extra)]))[0]
            cell[key] = (code, read(out).splitlines()[1].split("\t")[7])
        case("o retrato antigo, sem o campo, entra e fica na dúvida", cell["antigo"] == (0, ""))
        case("o sim chega como a prova que a cena lê, e o não chega vazio",
             cell["sim"] == (0, f"sessão · {BUSY_NOTE}") and cell["não"] == (0, ""))
        os.utime(out, (now + 9000, now + 9000))
        case("arquivo com hora do futuro não trava o próximo envio", send(msg(measured_at=now - 30))[0] == 0)
        mute = subprocess.Popen([sys.executable, "-I", me, "receive", "--machine", "notebook", "--dir", box], stdin=subprocess.PIPE,
                                stdout=subprocess.DEVNULL)
        try:
            mute.stdin.write(b"{")
            mute.stdin.flush()
            time.sleep(0.5)
            try:
                free = subprocess.run([sys.executable, "-I", me, "receive", "--machine", "notebook", "--dir", box],
                                      input=msg(measured_at=now - 20), capture_output=True, timeout=10).returncode == 0
            except subprocess.TimeoutExpired:
                free = False
            case("uma conexão muda não prende o envio seguinte", free)
        finally:
            mute.kill()
            mute.wait()
        globals()["READ_S"] = 1
        r_fd, w_fd = os.pipe()
        shut = threading.Timer(4, os.close, (w_fd,))   # sem o teto, a leitura acabaria aqui, e não por ele
        shut.start()
        try:
            with os.fdopen(r_fd, "rb") as fh:
                receive(fh, "notebook", box, now)
            why = ""
        except Refused as exc:
            why = str(exc)
        shut.cancel()
        try:
            os.close(w_fd)
        except OSError:
            pass
        case("a leitura tem teto de tempo", why == "timeout")
        case("nome de máquina com barra, ponto ou maiúscula é uso errado",
             all(run(["receive", "--machine", m, "--dir", box], msg())[0] == 2 for m in ("../x", "a.b", "A", "a--b", "a-")))
        case("nenhum temporário sobra", not [f for f in os.listdir(box) if f.startswith(".tmp-")])
    finally:
        subprocess.run(["rm", "-r", "--", base], check=False)
    print(f"pulse-share selftest: {n[1]}/{n[0]} ok")
    return 0 if n[0] == n[1] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
