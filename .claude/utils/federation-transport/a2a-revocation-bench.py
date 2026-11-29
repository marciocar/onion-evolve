#!/usr/bin/env python3
"""a2a-revocation-bench.py — a bancada do leitor da lista de revogação (a2a-revocation.py).

Roda o leitor como a ponte e o gate o rodam (subprocesso, python -I) contra listas forjadas num diretório
temporário. Cada caso é o que reprovaria sem a trava correspondente; o a2a-revocation-mutants.sh prova isso
removendo cada trava numa cópia do leitor (A2A_REVOCATION_READER aponta a cópia).
Contagem, não exit de terceiros: sai 1 se qualquer caso falhar e imprime «N/N».
"""
import json
import os
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
READER = os.environ.get("A2A_REVOCATION_READER") or os.path.join(HERE, "a2a-revocation.py")
NOW = int(time.time())
T = lambda e: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(e))

passed = failed = 0


def case(label, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"  ✓ {label}")
    else:
        failed += 1
        print(f"  ✗ {label} {detail}")


def run(args, env_extra=None, timeout=20):
    env = {k: v for k, v in os.environ.items() if not k.startswith("A2A_REVOCATIONS")}
    env.update(env_extra or {})
    try:
        r = subprocess.run([sys.executable, "-I", READER] + args, capture_output=True, text=True, env=env,
                           timeout=timeout)
    except subprocess.TimeoutExpired:
        return 99, {}
    lines = [ln for ln in r.stdout.splitlines() if ln.strip()]
    try:
        out = json.loads(lines[-1]) if lines else {}
    except ValueError:
        out = {}
    return r.returncode, out


def doc(**over):
    d = {"version": 1, "type": "onion-a2a-revocation-list", "issuer": "onion-evolve", "sequence": 3,
         "this_update": T(NOW - 60), "next_update": T(NOW + 86400),
         "members": [{"member": "dev-gone", "revoked_at": T(NOW - 120), "reason": "logto-suspended",
                      "logto_sub": "sub-123"}],
         "keys": [{"kid": "dev-ok-1", "member": "dev-ok", "revoked_at": T(NOW - 120), "reason": "key-compromise"}]}
    d.update(over)
    return d


root = tempfile.mkdtemp(prefix="a2a-revo-bench-")
os.chmod(root, 0o755)
n = [0]


def lst(content, mode=0o644, dmode=0o755):
    """Um diretório novo por caso, com o arquivo escrito como o escritor escreve (ou como o caso o estraga)."""
    n[0] += 1
    d = os.path.join(root, f"c{n[0]}")
    os.mkdir(d)
    p = os.path.join(d, "revocations.json")
    if content is not None:
        with open(p, "w", encoding="utf-8") as f:
            f.write(content if isinstance(content, str) else json.dumps(content))
        os.chmod(p, mode)
    os.chmod(d, dmode)
    return p


def check(path, member, kid=None, env=None, now=None):
    a = ["check", "--member", member, "--file", path]
    if kid:
        a += ["--kid", kid]
    if now is not None:
        a += ["--now", str(now)]
    return run(a, env)


print("━━ leitor: o que a lista decide ━━")
good = lst(doc())
rc, o = check(good, "dev-ok", "dev-ok-2")
case("membro fora da lista e kid fora da lista → allowed (0)", rc == 0 and o.get("result") == "allowed", f"{rc} {o}")
case("allowed ecoa a sequência da lista", o.get("sequence") == 3, f"{o}")
rc, o = check(good, "dev-gone", "dev-gone-1")
case("membro revogado → revoked member-revoked (1)", rc == 1 and o.get("reason") == "member-revoked", f"{rc} {o}")
rc, o = check(good, "dev-gone")
case("membro revogado sem kid → revoked (1)", rc == 1 and o.get("reason") == "member-revoked", f"{rc} {o}")
rc, o = check(good, "dev-ok", "dev-ok-1")
case("kid revogado de membro ativo → revoked kid-revoked (1)", rc == 1 and o.get("reason") == "kid-revoked", f"{rc} {o}")
rc, o = check(good, "intruso", "dev-ok-1")
case("kid revogado reivindicado por outro membro → kid-revoked (1)", rc == 1 and o.get("reason") == "kid-revoked",
     f"{rc} {o}")
case("a linha não ecoa valor do arquivo (sem logto_sub nem membro)", "sub-123" not in json.dumps(o) and "dev-ok" not in json.dumps(o))

print("━━ leitor: falha fechada (3) ━━")


def closed(label, path, reason, env=None, now=None, member="dev-ok"):
    rc, o = check(path, member, env=env, now=now)
    case(f"{label} → unavailable {reason}", rc == 3 and o.get("reason") == f"revocation-list-{reason}", f"{rc} {o}")


closed("arquivo ausente", lst(None), "absent")
closed("diretório ausente", os.path.join(root, "nao-existe", "revocations.json"), "dir-absent")
closed("JSON inválido", lst("{nope"), "not-json")
closed("lista vazia (arquivo de 0 byte)", lst(""), "not-json")
closed("chave duplicada", lst('{"version":1,"version":1}'), "duplicate-key")
closed("raiz não objeto", lst("[]"), "not-object")
closed("chave de topo a mais", lst(dict(doc(), extra=1)), "bad-keys")
d = doc(); d.pop("keys")
closed("chave de topo a menos", lst(d), "bad-keys")
closed("versão desconhecida", lst(doc(version=2)), "bad-version")
closed("versão booleana", lst(doc(version=True)), "bad-version")
closed("tipo errado", lst(doc(type="jwks")), "bad-type")
closed("emissor fora da forma", lst(doc(issuer="../x")), "bad-issuer")
closed("sequência zero", lst(doc(sequence=0)), "bad-sequence")
closed("sequência booleana", lst(doc(sequence=True)), "bad-sequence")
closed("lista vencida (next_update no passado)", lst(doc(this_update=T(NOW - 7200), next_update=T(NOW - 60))), "stale")
closed("vence agora (now == next_update)", lst(doc(this_update=T(NOW - 60), next_update=T(NOW))), "stale", now=NOW)
closed("emitida no futuro além da folga", lst(doc(this_update=T(NOW + 3600), next_update=T(NOW + 7200))), "issued-in-future")
closed("validade além do teto de 31 dias", lst(doc(this_update=T(NOW - 60), next_update=T(NOW + 40 * 86400))), "bad-validity")
closed("next_update antes do this_update", lst(doc(this_update=T(NOW - 60), next_update=T(NOW - 120))), "bad-validity")
closed("data fora da forma", lst(doc(next_update="amanhã")), "bad-timestamp")
closed("data com fuso não-Z", lst(doc(next_update="2099-01-01T00:00:00+00:00")), "bad-timestamp")
closed("members não lista", lst(doc(members={})), "bad-entries")
closed("entrada de membro sem motivo", lst(doc(members=[{"member": "x", "revoked_at": T(NOW)}])), "bad-member-entry")
closed("entrada de membro com motivo fora do vocabulário",
       lst(doc(members=[{"member": "x", "revoked_at": T(NOW), "reason": "porque sim"}])), "bad-member-entry")
closed("entrada de membro com chave estranha",
       lst(doc(members=[{"member": "x", "revoked_at": T(NOW), "reason": "unspecified", "y": 1}])), "bad-member-entry")
closed("entrada de membro com id fora da forma",
       lst(doc(members=[{"member": "a/b", "revoked_at": T(NOW), "reason": "unspecified"}])), "bad-member-entry")
closed("entrada malformada derruba a lista mesmo com outra válida",
       lst(doc(members=[{"member": "dev-gone", "revoked_at": T(NOW), "reason": "unspecified"}, "lixo"])), "bad-member-entry")
closed("entrada de kid sem dono", lst(doc(keys=[{"kid": "k", "revoked_at": T(NOW), "reason": "superseded"}])), "bad-key-entry")
closed("entrada de kid com kid fora da forma",
       lst(doc(keys=[{"kid": ".k", "member": "m", "revoked_at": T(NOW), "reason": "superseded"}])), "bad-key-entry")
closed("arquivo gravável por outros", lst(doc(), mode=0o666), "writable-by-others")
closed("arquivo gravável pelo grupo", lst(doc(), mode=0o664), "writable-by-others")
closed("diretório gravável pelo grupo", lst(doc(), dmode=0o775), "dir-writable-by-others")
p = lst(doc())
link_dir = os.path.dirname(p)
os.chmod(link_dir, 0o755)
os.rename(p, p + ".real")
os.symlink(p + ".real", p)
closed("arquivo é symlink", p, "symlink")
fifo = lst(None)
os.mkfifo(fifo, 0o644)
closed("arquivo é FIFO (sem travar)", fifo, "not-regular")
closed("arquivo grande demais", lst(json.dumps(doc()) + " " * (1024 * 1024 + 1)), "too-large")
closed("dono fora do pino A2A_REVOCATIONS_OWNER_UID", lst(doc()), "owner-not-pinned",
       env={"A2A_REVOCATIONS_OWNER_UID": str(os.getuid() + 1)})
rc, o = check(lst(doc()), "dev-ok", env={"A2A_REVOCATIONS_OWNER_UID": str(os.getuid())})
case("dono igual ao pino → lê (0)", rc == 0, f"{rc} {o}")
closed("caminho relativo", "revocations.json", "path-not-absolute")
closed("revogado em lista ilegível não vira allowed", lst("{"), "not-json", member="dev-gone")

print("━━ leitor: caminho pelo ambiente e uso ━━")
rc, o = run(["check", "--member", "dev-gone"], {"A2A_REVOCATIONS_FILE": good})
case("A2A_REVOCATIONS_FILE é lido quando falta --file", rc == 1 and o.get("reason") == "member-revoked", f"{rc} {o}")
rc, o = run(["check", "--member", "a b", "--file", good])
case("membro fora da forma → usage (2)", rc == 2 and o.get("result") == "usage", f"{rc} {o}")
rc, o = run(["check", "--file", good])
case("sem --member → usage (2)", rc == 2, f"{rc} {o}")

print("━━ escritor: init, revoke, refresh ━━")
wd = os.path.join(root, "w")
os.mkdir(wd, 0o755)
wf = os.path.join(wd, "revocations.json")
rc, o = run(["init", "--issuer", "onion-evolve", "--file", wf])
case("init escreve a lista vazia com sequência 1", rc == 0 and o.get("sequence") == 1, f"{rc} {o}")
case("init grava 0644 (legível pela ponte, que roda com outro uid)", (os.stat(wf).st_mode & 0o777) == 0o644)
rc, o = run(["init", "--issuer", "onion-evolve", "--file", wf])
case("init não sobrescreve lista existente", rc == 2 and o.get("reason") == "already-exists", f"{rc} {o}")
rc, o = check(wf, "dev-a", "dev-a-1")
case("lista recém-criada → allowed", rc == 0, f"{rc} {o}")
rc, o = run(["revoke", "--member", "dev-a", "--reason", "logto-suspended", "--logto-sub", "sub-9", "--file", wf, "--dry-run"])
case("revoke --dry-run não escreve", rc == 0 and o.get("result") == "dry-run" and check(wf, "dev-a")[0] == 0, f"{rc} {o}")
rc, o = run(["revoke", "--member", "dev-a", "--reason", "logto-suspended", "--logto-sub", "sub-9", "--file", wf])
case("revoke do membro escreve e sobe a sequência", rc == 0 and o.get("sequence") == 2, f"{rc} {o}")
rc, o = check(wf, "dev-a", "dev-a-1")
case("a próxima leitura já recusa o membro (sem restart)", rc == 1 and o.get("reason") == "member-revoked", f"{rc} {o}")
rc, o = run(["revoke", "--member", "dev-a", "--reason", "logto-suspended", "--file", wf])
case("revoke repetido é idempotente (already)", rc == 0 and o.get("result") == "already", f"{rc} {o}")
rc, o = run(["revoke", "--member", "dev-b", "--kid", "dev-b-1", "--reason", "key-compromise", "--file", wf])
case("revoke de kid escreve", rc == 0 and o.get("sequence") == 3, f"{rc} {o}")
case("kid revogado recusa e o outro kid do membro passa",
     check(wf, "dev-b", "dev-b-1")[0] == 1 and check(wf, "dev-b", "dev-b-2")[0] == 0)
rc, o = run(["revoke", "--member", "dev-c", "--reason", "porque", "--file", wf])
case("revoke com motivo fora do vocabulário → usage", rc == 2, f"{rc} {o}")
case("nenhum temporário sobra no diretório", not [x for x in os.listdir(wd) if x.endswith(".tmp")])
# lista vencida: o leitor fecha; o refresh do escritor reabre sem perder as entradas
with open(wf, encoding="utf-8") as f:
    cur = json.load(f)
cur["this_update"], cur["next_update"] = T(NOW - 3 * 86400), T(NOW - 86400)
with open(wf, "w", encoding="utf-8") as f:
    json.dump(cur, f)
rc, o = check(wf, "dev-z")
case("lista vencida recusa até quem não está nela", rc == 3 and o.get("reason") == "revocation-list-stale", f"{rc} {o}")
rc, o = run(["refresh", "--file", wf])
case("refresh reabre a lista vencida", rc == 0 and check(wf, "dev-z")[0] == 0, f"{rc} {o}")
case("refresh preserva as revogações", check(wf, "dev-a")[0] == 1 and check(wf, "dev-b", "dev-b-1")[0] == 1)
# concorrência: 20 revoke em paralelo, nenhuma revogação perdida (a trava flock)
cd_ = os.path.join(root, "conc"); os.mkdir(cd_, 0o755); cf = os.path.join(cd_, "revocations.json")
run(["init", "--issuer", "onion-evolve", "--file", cf])
env_c = {k: v for k, v in os.environ.items() if not k.startswith("A2A_REVOCATIONS")}
procs = [subprocess.Popen([sys.executable, "-I", READER, "revoke", "--member", f"dev-c{i}", "--reason", "unspecified",
                           "--file", cf], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=env_c) for i in range(20)]
for pr in procs:
    pr.wait(timeout=60)
with open(cf, encoding="utf-8") as f:
    cdoc = json.load(f)
case("20 revoke em paralelo: 20 membros e sequência 21 (nenhuma perdida)",
     len(cdoc["members"]) == 20 and cdoc["sequence"] == 21, f"{len(cdoc['members'])} seq={cdoc['sequence']}")
# kid com hífen inicial: forma válida, não vira opção do argparse
rc, o = run(["check", "--member=dev-ok", "--kid=-k1", "--file", good])
case("kid com «-» inicial passado com = → lido como valor (allowed)", rc == 0, f"{rc} {o}")
broken = lst("{")
rc, o = run(["revoke", "--member", "dev-q", "--reason", "unspecified", "--file", broken])
case("revoke sobre lista ilegível recusa (não recria por cima)", rc == 3, f"{rc} {o}")

print(f"\na2a-revocation-bench: {passed}/{passed + failed}")
sys.exit(1 if failed else 0)
