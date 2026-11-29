#!/usr/bin/env python3
"""a2a-revocation.py — a lista de revogação da federação A2A: leitor de referência e escritor.

Contrato: docs/evolution/federation/a2a-revocation-list.md (D_DEV_BRAIN_REVOCATION_LIST_FORMAT_1129).

A ponte (onion-bridge), o gate do core (a2a-verify.sh) e o repassador da pasta de troca leem a MESMA lista, a cada
mensagem e a cada leitura de caixa, por ESTE leitor. É uma lista de NEGAÇÃO por cima da lista de permissão que já
existe (o kid pinado em jwks/ e declarado em members.yaml a2a.keys): o pino entra por PR, a revogação sai na hora.
O modelo é o da CRL do X.509 (RFC 5280 §5): número de sequência, `this_update`, `next_update` e motivo por entrada.
Lista vencida (passou do `next_update`) vale como lista ilegível: falha fechada.

Uso:
  a2a-revocation.py check   --member <id> [--kid <kid>] [--file F] [--now EPOCH]
  a2a-revocation.py revoke  (--member <id> | --kid <kid> --member <dono>) --reason <motivo> [--logto-sub S]
                            [--file F] [--valid-days N] [--dry-run]
  a2a-revocation.py refresh [--file F] [--valid-days N]
  a2a-revocation.py init    --issuer <id> [--file F] [--valid-days N]
  a2a-revocation.py show    [--file F]

Arquivo: --file, senão $A2A_REVOCATIONS_FILE, senão /srv/onion-a2a/revocations.json.

check imprime UMA linha JSON e sai:
  0  allowed      nem o membro nem o kid estão na lista
  1  revoked      reason = member-revoked | kid-revoked
  3  unavailable  a lista não serve (ausente, ilegível, insegura, vencida, fora da forma): RECUSE
  2  usage        argumento errado
O motivo é de vocabulário fechado; a linha nunca ecoa valor lido do arquivo.

Python só da biblioteca padrão, rodado com -I por quem chama (nenhum módulo do cwd entra no leitor).
"""
import argparse
import calendar
import errno
import fcntl
import json
import os
import re
import stat
import sys
import time

DEFAULT_FILE = "/srv/onion-a2a/revocations.json"
LIST_TYPE = "onion-a2a-revocation-list"
MAX_BYTES = 1024 * 1024
MAX_VALIDITY_S = 31 * 86400          # um next_update além disso não é prazo, é «nunca vence»
CLOCK_SKEW_S = 300                    # this_update até 5 min no futuro (relógio do escritor adiantado)
DEFAULT_VALID_DAYS = 7
ID_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,127}")
KID_RE = re.compile(r"[A-Za-z0-9_-][A-Za-z0-9._-]{0,159}")   # a forma do kid do a2a-verify (sem "." no início)
ISO_RE = re.compile(r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z")
SUB_RE = re.compile(r"[A-Za-z0-9._-]{1,128}")
# Motivos: o subconjunto do CRLReason do RFC 5280 que faz sentido aqui, mais o desligamento no Logto.
REASONS = ("unspecified", "key-compromise", "superseded", "cessation-of-operation", "logto-suspended")
TOP_KEYS = {"version", "type", "issuer", "sequence", "this_update", "next_update", "members", "keys"}
MEMBER_KEYS_REQ = {"member", "revoked_at", "reason"}
MEMBER_KEYS_OPT = {"logto_sub"}
KEY_KEYS_REQ = {"kid", "member", "revoked_at", "reason"}

EXIT_ALLOWED, EXIT_REVOKED, EXIT_USAGE, EXIT_UNAVAILABLE = 0, 1, 2, 3


class Unavailable(Exception):
    """A lista não serve. O texto é um rótulo de vocabulário fechado."""


class _Dup(ValueError):
    pass


def _no_dups(pairs):
    seen = set()
    for k, _ in pairs:
        if k in seen:
            raise _Dup()
        seen.add(k)
    return dict(pairs)


def _iso_epoch(s):
    if not isinstance(s, str) or not ISO_RE.fullmatch(s):
        raise Unavailable("bad-timestamp")
    try:
        return calendar.timegm(time.strptime(s, "%Y-%m-%dT%H:%M:%SZ"))
    except ValueError:
        raise Unavailable("bad-timestamp")


def _iso(epoch):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(int(epoch)))


def resolve_path(arg):
    p = arg or os.environ.get("A2A_REVOCATIONS_FILE", "").strip() or DEFAULT_FILE
    if not os.path.isabs(p):
        raise Unavailable("path-not-absolute")
    return os.path.normpath(p)


def read_bytes(path):
    """Lê sem seguir link e confere posse e modo do arquivo e do diretório. Quem grava no diretório troca o
    arquivo por rename e apaga revogações, então o diretório também é julgado."""
    d = os.path.dirname(path)
    try:
        dst = os.stat(d, follow_symlinks=False)
    except OSError:
        raise Unavailable("dir-absent")
    if not stat.S_ISDIR(dst.st_mode):
        raise Unavailable("dir-not-directory")
    if dst.st_mode & 0o022:
        raise Unavailable("dir-writable-by-others")
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except OSError as e:
        if e.errno == errno.ENOENT:
            raise Unavailable("absent")
        if e.errno == errno.ELOOP:
            raise Unavailable("symlink")
        raise Unavailable("unreadable")
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise Unavailable("not-regular")
        if st.st_mode & 0o022:
            raise Unavailable("writable-by-others")
        # o arquivo é do dono do diretório ou do root (um `sudo revoke` grava como root num diretório do core; a
        # régua antiga exigia os dois iguais e fechava todo o tráfego nesse caso, achado do refutador de 29/11)
        if st.st_uid not in (0, dst.st_uid):
            raise Unavailable("owner-not-dir-owner")
        pin = os.environ.get("A2A_REVOCATIONS_OWNER_UID", "").strip()
        if pin and (not pin.isdigit() or st.st_uid != int(pin)):
            raise Unavailable("owner-not-pinned")
        if st.st_size > MAX_BYTES:
            raise Unavailable("too-large")
        chunks, total = [], 0
        while True:
            b = os.read(fd, 65536)
            if not b:
                break
            total += len(b)
            if total > MAX_BYTES:
                raise Unavailable("too-large")
            chunks.append(b)
        return b"".join(chunks)
    finally:
        os.close(fd)


def parse(data, now):
    """O documento inteiro na forma, ou Unavailable. Entrada fora da forma derruba a lista toda: pular uma
    entrada seria deixar de pé o membro que ela revogava."""
    try:
        doc = json.loads(data.decode("utf-8"), object_pairs_hook=_no_dups)
    except _Dup:
        raise Unavailable("duplicate-key")
    except (ValueError, UnicodeDecodeError, RecursionError):
        raise Unavailable("not-json")
    if not isinstance(doc, dict):
        raise Unavailable("not-object")
    if set(doc) != TOP_KEYS:
        raise Unavailable("bad-keys")
    if doc["version"] != 1 or isinstance(doc["version"], bool):
        raise Unavailable("bad-version")
    if doc["type"] != LIST_TYPE:
        raise Unavailable("bad-type")
    if not isinstance(doc["issuer"], str) or not ID_RE.fullmatch(doc["issuer"]):
        raise Unavailable("bad-issuer")
    seq = doc["sequence"]
    if not isinstance(seq, int) or isinstance(seq, bool) or seq < 1:
        raise Unavailable("bad-sequence")
    tu, nu = _iso_epoch(doc["this_update"]), _iso_epoch(doc["next_update"])
    if tu > now + CLOCK_SKEW_S:
        raise Unavailable("issued-in-future")
    if nu <= tu or nu - tu > MAX_VALIDITY_S:
        raise Unavailable("bad-validity")
    if now >= nu:
        raise Unavailable("stale")
    members, keys = doc["members"], doc["keys"]
    if not isinstance(members, list) or not isinstance(keys, list):
        raise Unavailable("bad-entries")
    rm, rk = set(), set()
    for e in members:
        if not isinstance(e, dict) or not MEMBER_KEYS_REQ <= set(e) <= MEMBER_KEYS_REQ | MEMBER_KEYS_OPT:
            raise Unavailable("bad-member-entry")
        if not isinstance(e["member"], str) or not ID_RE.fullmatch(e["member"]):
            raise Unavailable("bad-member-entry")
        _iso_epoch(e["revoked_at"])
        if e["reason"] not in REASONS:
            raise Unavailable("bad-member-entry")
        if "logto_sub" in e and (not isinstance(e["logto_sub"], str) or not SUB_RE.fullmatch(e["logto_sub"])):
            raise Unavailable("bad-member-entry")
        rm.add(e["member"])
    for e in keys:
        if not isinstance(e, dict) or set(e) != KEY_KEYS_REQ:
            raise Unavailable("bad-key-entry")
        if not isinstance(e["kid"], str) or not KID_RE.fullmatch(e["kid"]):
            raise Unavailable("bad-key-entry")
        if not isinstance(e["member"], str) or not ID_RE.fullmatch(e["member"]):
            raise Unavailable("bad-key-entry")
        _iso_epoch(e["revoked_at"])
        if e["reason"] not in REASONS:
            raise Unavailable("bad-key-entry")
        rk.add(e["kid"])
    return doc, rm, rk


def decide(doc_sets, member, kid):
    _, rm, rk = doc_sets
    if member in rm:
        return "member-revoked"
    if kid is not None and kid in rk:
        return "kid-revoked"
    return None


def _out(obj, code):
    sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\n")
    return code


def cmd_check(a):
    if not ID_RE.fullmatch(a.member or ""):
        return _out({"result": "usage", "reason": "bad-member"}, EXIT_USAGE)
    if a.kid is not None and not KID_RE.fullmatch(a.kid):
        return _out({"result": "usage", "reason": "bad-kid"}, EXIT_USAGE)
    now = int(time.time()) if a.now is None else a.now
    try:
        parsed = parse(read_bytes(resolve_path(a.file)), now)
    except Unavailable as e:
        return _out({"result": "unavailable", "reason": f"revocation-list-{e}"}, EXIT_UNAVAILABLE)
    why = decide(parsed, a.member, a.kid)
    seq = parsed[0]["sequence"]
    if why:
        return _out({"result": "revoked", "reason": why, "sequence": seq}, EXIT_REVOKED)
    return _out({"result": "allowed", "reason": "ok", "sequence": seq}, EXIT_ALLOWED)


# --- escritor -------------------------------------------------------------------------------------------------
def _write_atomic(path, doc):
    data = (json.dumps(doc, indent=2, sort_keys=False) + "\n").encode("utf-8")
    d = os.path.dirname(path)
    tmp = os.path.join(d, f".{os.path.basename(path)}.{os.getpid()}.tmp")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644)
    try:
        os.fchmod(fd, 0o644)
        os.write(fd, data)
        os.fsync(fd)
    finally:
        os.close(fd)
    os.rename(tmp, path)
    dfd = os.open(d, os.O_RDONLY)
    try:
        os.fsync(dfd)
    finally:
        os.close(dfd)


def _locked(path):
    lf = os.open(os.path.join(os.path.dirname(path), ".revocations.lock"), os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    fcntl.flock(lf, fcntl.LOCK_EX)
    return lf


def _stamp(doc, now, days):
    doc["sequence"] += 1
    doc["this_update"] = _iso(now)
    doc["next_update"] = _iso(now + days * 86400)


def _valid_days(a):
    if not 1 <= a.valid_days <= 31:
        raise SystemExit(_out({"result": "usage", "reason": "valid-days-out-of-range"}, EXIT_USAGE))
    return a.valid_days


def cmd_init(a):
    path, days, now = resolve_path(a.file), _valid_days(a), int(time.time())
    if not ID_RE.fullmatch(a.issuer or ""):
        return _out({"result": "usage", "reason": "bad-issuer"}, EXIT_USAGE)
    if os.path.lexists(path):
        return _out({"result": "usage", "reason": "already-exists"}, EXIT_USAGE)
    doc = {"version": 1, "type": LIST_TYPE, "issuer": a.issuer, "sequence": 0, "this_update": "", "next_update": "",
           "members": [], "keys": []}
    _stamp(doc, now, days)
    if not a.dry_run:
        lf = _locked(path)
        try:
            _write_atomic(path, doc)
        finally:
            os.close(lf)
    return _out({"result": "written" if not a.dry_run else "dry-run", "sequence": doc["sequence"]}, 0)


def _load_for_write(path, now):
    # o escritor lê pela MESMA régua do leitor, mas aceita a lista vencida: refrescar é justamente o que a cura
    try:
        doc, _, _ = parse(read_bytes(path), now)
    except Unavailable as e:
        if str(e) != "stale":
            raise
        doc, _, _ = parse(read_bytes(path), _iso_epoch(json.loads(read_bytes(path))["this_update"]))
    return doc


def cmd_revoke(a):
    path, days, now = resolve_path(a.file), _valid_days(a), int(time.time())
    if a.reason not in REASONS:
        return _out({"result": "usage", "reason": "bad-reason"}, EXIT_USAGE)
    if not ID_RE.fullmatch(a.member or ""):
        return _out({"result": "usage", "reason": "bad-member"}, EXIT_USAGE)
    if a.kid is not None and not KID_RE.fullmatch(a.kid):
        return _out({"result": "usage", "reason": "bad-kid"}, EXIT_USAGE)
    if a.logto_sub is not None and (a.kid is not None or not SUB_RE.fullmatch(a.logto_sub)):
        return _out({"result": "usage", "reason": "bad-logto-sub"}, EXIT_USAGE)
    lf = None if a.dry_run else _locked(path)
    try:
        try:
            doc = _load_for_write(path, now)
        except Unavailable as e:
            return _out({"result": "unavailable", "reason": f"revocation-list-{e}"}, EXIT_UNAVAILABLE)
        if a.kid is None:
            if any(e["member"] == a.member for e in doc["members"]):
                return _out({"result": "already", "sequence": doc["sequence"]}, 0)
            ent = {"member": a.member, "revoked_at": _iso(now), "reason": a.reason}
            if a.logto_sub:
                ent["logto_sub"] = a.logto_sub
            doc["members"].append(ent)
        else:
            if any(e["kid"] == a.kid for e in doc["keys"]):
                return _out({"result": "already", "sequence": doc["sequence"]}, 0)
            doc["keys"].append({"kid": a.kid, "member": a.member, "revoked_at": _iso(now), "reason": a.reason})
        _stamp(doc, now, days)
        if a.dry_run:
            return _out({"result": "dry-run", "sequence": doc["sequence"]}, 0)
        _write_atomic(path, doc)
        return _out({"result": "written", "sequence": doc["sequence"]}, 0)
    finally:
        if lf is not None:
            os.close(lf)


def cmd_refresh(a):
    path, days, now = resolve_path(a.file), _valid_days(a), int(time.time())
    lf = None if a.dry_run else _locked(path)
    try:
        try:
            doc = _load_for_write(path, now)
        except Unavailable as e:
            return _out({"result": "unavailable", "reason": f"revocation-list-{e}"}, EXIT_UNAVAILABLE)
        _stamp(doc, now, days)
        if not a.dry_run:
            _write_atomic(path, doc)
        return _out({"result": "written" if not a.dry_run else "dry-run", "sequence": doc["sequence"],
                     "next_update": doc["next_update"]}, 0)
    finally:
        if lf is not None:
            os.close(lf)


def cmd_show(a):
    try:
        doc, rm, rk = parse(read_bytes(resolve_path(a.file)), int(time.time()))
    except Unavailable as e:
        return _out({"result": "unavailable", "reason": f"revocation-list-{e}"}, EXIT_UNAVAILABLE)
    return _out({"result": "ok", "sequence": doc["sequence"], "next_update": doc["next_update"],
                 "revoked_members": len(rm), "revoked_keys": len(rk)}, 0)


def main(argv):
    p = argparse.ArgumentParser(prog="a2a-revocation.py", add_help=True)
    sub = p.add_subparsers(dest="cmd")
    c = sub.add_parser("check")
    c.add_argument("--member", required=True)
    c.add_argument("--kid")
    c.add_argument("--file")
    c.add_argument("--now", type=int)
    for name in ("revoke", "refresh", "init"):
        s = sub.add_parser(name)
        s.add_argument("--file")
        s.add_argument("--valid-days", type=int, default=DEFAULT_VALID_DAYS)
        s.add_argument("--dry-run", action="store_true")
        if name == "revoke":
            s.add_argument("--member", required=True)
            s.add_argument("--kid")
            s.add_argument("--reason", required=True)
            s.add_argument("--logto-sub")
        if name == "init":
            s.add_argument("--issuer", required=True)
    sh = sub.add_parser("show")
    sh.add_argument("--file")
    try:
        a = p.parse_args(argv)
    except SystemExit:
        return _out({"result": "usage", "reason": "bad-arguments"}, EXIT_USAGE)
    if a.cmd is None:
        return _out({"result": "usage", "reason": "no-command"}, EXIT_USAGE)
    try:
        return {"check": cmd_check, "revoke": cmd_revoke, "refresh": cmd_refresh, "init": cmd_init,
                "show": cmd_show}[a.cmd](a)
    except Unavailable as e:
        return _out({"result": "unavailable", "reason": f"revocation-list-{e}"}, EXIT_UNAVAILABLE)
    except OSError:
        return _out({"result": "unavailable", "reason": "revocation-list-io-error"}, EXIT_UNAVAILABLE)


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except SystemExit:
        raise
    except Exception:   # qualquer outra quebra do leitor é lista que não serve, nunca «permitido»
        sys.exit(_out({"result": "unavailable", "reason": "revocation-list-internal-error"}, EXIT_UNAVAILABLE))
