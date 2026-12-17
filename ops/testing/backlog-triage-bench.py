#!/usr/bin/env python3
"""Bancada da triagem do backlog (ops/backlog-triage.py) e da seção «Saldo do backlog» do pulso (SAC-1295). LOCAL.

Roda pela família run_backlog_triage_selftests do lint-selftest.sh (core-only: sem ops/, a família pula).
  · triagem: fixtures de cards, PRs e commits em arquivo (--issues/--prs/--commits), sem rede; prova as quatro classes
    candidatas, que o arquivado ainda aberto conta, que vereditos fundem e que veredito torto ou sem evidência recusa,
    que lista truncada ou sem arquivados é NÃO MEDI (rc 2) e que a planilha nasce 0600;
  · pulso: a função _backlog_balance_section é extraída do baton-pulse.sh e roda num bash com um medidor FALSO
    (BATON_BACKLOG_BALANCE): a linha aparece, a falha vira «NÃO MEDIDO», e no --quiet só o saldo positivo fala.
O que NÃO prova: a qualidade do classificador no Linear real (medida no relatório de 2026-12-17: 20 de 139).
Três partes: CASOS; CÓPIA LIMPA (a árvore copiada roda os casos e TEM de ficar verde); MUTANTES (cada um reverte uma
cura na cópia e exige que o caso dela reprove). Última linha com as contagens; rc 0 ou 1.
"""
import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile

ROOT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.getcwd())
SCRATCH = tempfile.mkdtemp(prefix="backlog-triage-bench-")
NOW = "2026-12-17T00:00:00Z"


def iss(n, stype="backlog", created="2026-12-10T00:00:00Z", updated="2026-12-16T00:00:00Z", prio=3, started=None,
        archived=None, parent=None, title=None):
    return {"identifier": f"SAC-{n}", "title": title or f"Card número {n} sobre assunto {n}", "priority": prio,
            "createdAt": created, "updatedAt": updated, "startedAt": started, "archivedAt": archived,
            "state": {"name": stype, "type": stype}, "parent": {"identifier": parent} if parent else None}


ISSUES = [
    iss(1),                                                                   # citado no PR → entregue
    iss(2),                                                                   # mãe com as fatias fechadas → entregue
    iss(21, "completed", parent="SAC-2"), iss(22, "canceled", parent="SAC-2"),
    iss(3, title="[core] Portão xilofone zebra quântica laranja"),            # duplicado de SAC-30 (concluído)
    iss(30, "completed", title="[core] Portão xilofone zebra quântica"),
    iss(4, updated="2026-11-01T00:00:00Z", archived="2026-12-03T00:00:00Z"),  # parado, baixa, arquivado aberto → obsoleto
    iss(5, updated="2026-11-01T00:00:00Z", prio=2),                           # parado mas P2 → vivo
    iss(6, started="2026-12-01T00:00:00Z", updated="2026-11-01T00:00:00Z"),   # começou → vivo
    iss(7, "completed"),                                                      # fechado: fora da planilha
    iss(8),                                                                   # SAC-80 no texto do PR não é SAC-8
    iss(9),                                                                   # citado só no commit → entregue
]
PRS = [{"number": 10, "title": "feat: entrega o SAC-1", "body": "fecha SAC-80", "headRefName": "feat/x", "mergedAt": NOW}]
COMMITS = "abc1234\tfix: cura do SAC-9\n\x00def5678\tdocs: outra coisa\n\x00"


def write(d, name, data):
    p = os.path.join(d, name)
    with open(p, "w", encoding="utf-8") as fh:
        fh.write(data if isinstance(data, str) else json.dumps(data))
    return p


def triage(tree, d, issues=None, verdicts=None, extra=()):
    lst = issues if issues is not None else {"issues": ISSUES, "truncated": False, "include_archived": True}
    args = ["python3", "-I", "-B", os.path.join(tree, "ops", "backlog-triage.py"), "--issues", write(d, "i.json", lst),
            "--prs", write(d, "p.json", PRS), "--commits", write(d, "c.txt", COMMITS), "--now", NOW,
            "--out", os.path.join(d, "out.tsv"), "--json", *extra]
    if verdicts is not None:
        args += ["--verdicts", write(d, "v.tsv", verdicts)]
    p = subprocess.run(args, capture_output=True, text=True, timeout=60)
    try:
        out = json.loads(p.stdout) if p.returncode == 0 and p.stdout.strip() else None
    except ValueError:
        out = None
    return p.returncode, out, p.stderr


def rows(d):
    with open(os.path.join(d, "out.tsv"), encoding="utf-8") as fh:
        lines = [ln.rstrip("\n").split("\t") for ln in fh]
    head = lines[0]
    return {r[0]: dict(zip(head, r)) for r in lines[1:]}


def c_classes(tree):
    d = tempfile.mkdtemp(dir=SCRATCH)
    rc, out, err = triage(tree, d)
    if rc != 0 or not out:
        return f"rc {rc} ({err[:160]})"
    r = rows(d)
    want = {"SAC-1": "entregue", "SAC-2": "entregue", "SAC-3": "duplicado", "SAC-4": "obsoleto", "SAC-5": "vivo",
            "SAC-6": "vivo", "SAC-8": "vivo", "SAC-9": "entregue"}
    got = {k: r.get(k, {}).get("candidate") for k in want}
    if got != want:
        return f"classes erradas: {got}"
    if "SAC-7" in r or "SAC-30" in r or out["open_real"] != 8 or out["open_archived"] != 1:
        return f"fechado entrou ou contagem errada: open_real {out['open_real']} arquivados {out['open_archived']}"
    if stat.S_IMODE(os.stat(os.path.join(d, "out.tsv")).st_mode) != 0o600:
        return "a planilha não nasceu 0600"
    return ""


def c_verdicts(tree):
    d = tempfile.mkdtemp(dir=SCRATCH)
    rc, out, err = triage(tree, d, verdicts="SAC-1\tvivo\tPR#10 só cita\nSAC-4\tobsoleto\tsuperado por SAC-30\n")
    if rc != 0 or not out or out["verdicts"]["vivo"] != 1 or out["read"] != 2 or out["unread_candidates"] != 3:
        return f"vereditos não fundiram: rc {rc} {out} ({err[:120]})"
    if rows(d)["SAC-1"]["verdict"] != "vivo" or "só cita" not in rows(d)["SAC-1"]["evidence"]:
        return "veredito não chegou à planilha"
    for bad in ("SAC-1\tfechar\tx\n", "SAC-1\tvivo\t  \n", "SAC-1\tvivo\n"):
        rc, _, err = triage(tree, d, verdicts=bad)
        if rc != 3:
            return f"veredito torto {bad!r} saiu rc {rc}, esperado 3"
    return ""


def c_unmeasured(tree):
    d = tempfile.mkdtemp(dir=SCRATCH)
    for lst in ({"issues": ISSUES, "truncated": True, "include_archived": True},
                {"issues": ISSUES, "truncated": False}, {"nada": []}):
        rc, out, err = triage(tree, d, issues=lst)
        if rc != 2 or "NÃO MEDI" not in err:
            return f"lista {list(lst)} saiu rc {rc}, esperado 2 com NÃO MEDI ({err[:120]})"
    return ""


FAKE_BB = r'''import os, sys
m = os.environ.get("BB_MODE", "pos")
if m == "fail":
    print("backlog-balance: NÃO MEDI — rede fora", file=sys.stderr); sys.exit(2)
flag = " (SALDO POSITIVO: entra mais do que sai)" if m == "pos" else " (saldo ≤ 0)"
print(f"abertos reais 488 (229 visíveis + 259 arquivados ainda abertos) · saldo 7 d {'+7' if m == 'pos' else '-3'}{flag}")
'''


def section(tree):
    with open(os.path.join(tree, ".claude", "validation", "baton-pulse.sh"), encoding="utf-8") as fh:
        src = fh.read()
    i = src.index("_backlog_balance_section() {")
    j = src.index("\n}\n", i)
    return src[i:j + 3]


def pulse(tree, mode, quiet):
    d = tempfile.mkdtemp(dir=SCRATCH)
    bb = write(d, "bb.py", FAKE_BB)
    script = section(tree) + "\n_backlog_balance_section\n"
    env = dict(os.environ, FMT="--markdown", BACKLOG="1", QUIET=quiet, REPO=d, BATON_TM="x", BATON_BACKLOG_BALANCE=bb,
               BB_MODE=mode)
    p = subprocess.run(["bash", "-c", script], capture_output=True, text=True, env=env, timeout=60)
    return p.returncode, p.stdout


def c_pulse(tree):
    rc, out = pulse(tree, "pos", "0")
    if rc != 0 or "## Saldo do backlog" not in out or "abertos reais 488" not in out:
        return f"a linha do saldo não saiu: rc {rc} {out!r}"
    rc, out = pulse(tree, "fail", "0")
    if rc != 0 or "NÃO MEDIDO (rc 2)" not in out:
        return f"a falha não virou NÃO MEDIDO: rc {rc} {out!r}"
    return ""


def c_pulse_quiet(tree):
    _, out = pulse(tree, "neg", "1")
    if out.strip():
        return f"no --quiet o saldo ≤ 0 falou: {out!r}"
    _, out = pulse(tree, "pos", "1")
    if "SALDO POSITIVO" not in out:
        return f"no --quiet o saldo positivo calou: {out!r}"
    return ""


CASES = [
    ("classes", "as quatro classes candidatas, arquivado aberto conta, fechado fica fora, planilha 0600", c_classes),
    ("verdicts", "vereditos fundem; classe fora da lista ou sem evidência recusa rc 3", c_verdicts),
    ("unmeasured", "lista truncada, sem arquivados ou sem «issues»: NÃO MEDI rc 2", c_unmeasured),
    ("pulse", "o pulso mostra a linha do saldo, e a falha do medidor vira NÃO MEDIDO", c_pulse),
    ("pulsequiet", "no --quiet só o saldo positivo fala", c_pulse_quiet),
]

MUTANTS = [
    ("citação ignorada", "ops/backlog-triage.py", "        if cited.get(ident):", "        if False:", "classes"),
    ("arquivado aberto some", "ops/backlog-triage.py",
     '    opened = [i for i in issues if (i.get("state") or {}).get("type") not in CLOSED]',
     '    opened = [i for i in issues if (i.get("state") or {}).get("type") not in CLOSED and not i.get("archivedAt")]',
     "classes"),
    ("prioridade ignorada no obsoleto", "ops/backlog-triage.py", ' and (i.get("priority") or 0) in LOW_PRIO and', " and",
     "classes"),
    ("id como substring", "ops/backlog-triage.py", r'tok = re.compile(r"(?<![A-Za-z0-9-])([A-Z][A-Z0-9]*-\d+)(?![0-9])")',
     r'tok = re.compile(r"([A-Z][A-Z0-9]*-\d)")', "classes"),
    ("veredito sem evidência aceito", "ops/backlog-triage.py", "            if not parts[2].strip():", "            if False:",
     "verdicts"),
    ("truncada vira conta", "ops/backlog-triage.py", '    if d.get("truncated"):', "    if False:", "unmeasured"),
    ("sem arquivados vira conta", "ops/backlog-triage.py", '    if d.get("include_archived") is not True:', "    if False:",
     "unmeasured"),
    ("falha calada no pulso", ".claude/validation/baton-pulse.sh", '  if [ "${_bbrc}" != 0 ]; then\n    printf',
     '  if false; then\n    printf', "pulse"),
    ("quiet cala o positivo", ".claude/validation/baton-pulse.sh",
     '''  if [ "${QUIET}" = 1 ] && ! grep -q 'SALDO POSITIVO' <<< "${_bbo}"; then return 0; fi''',
     '''  if [ "${QUIET}" = 1 ]; then return 0; fi''', "pulsequiet"),
]


def build(dst):
    for rel in ("ops/backlog-triage.py", ".claude/validation/baton-pulse.sh"):
        os.makedirs(os.path.dirname(os.path.join(dst, rel)), exist_ok=True)
        shutil.copy2(os.path.join(ROOT, rel), os.path.join(dst, rel))
    return dst


def run_case(fn, tree):
    try:
        return fn(tree)
    except Exception as exc:  # noqa: BLE001 — caso que estoura é vermelho
        return f"exceção {type(exc).__name__}: {exc}"


def main():
    fails, ok = [], 0
    for key, desc, fn in CASES:
        msg = run_case(fn, ROOT)
        if msg:
            fails.append(f"({key}) {desc}: {msg}")
        else:
            ok += 1
            print(f"ok   ({key}) {desc}")
    by_key = {k: fn for k, _, fn in CASES}
    clean = build(os.path.join(SCRATCH, "clean"))
    clean_bad = [f"({k}) {m}" for k in sorted({m[4] for m in MUTANTS}) if (m := run_case(by_key[k], clean))]
    kills = 0
    if clean_bad:
        fails.append("cópia limpa NÃO ficou verde — nenhum mutante conta: " + "; ".join(clean_bad))
    else:
        for n, (name, rel, old, new, target) in enumerate(MUTANTS):
            tree = build(os.path.join(SCRATCH, f"mut-{n}"))
            path = os.path.join(tree, rel)
            with open(path, encoding="utf-8") as fh:
                src = fh.read()
            if src.count(old) != 1:
                fails.append(f"mutante «{name}»: a âncora não está no {rel} exatamente uma vez")
                continue
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(src.replace(old, new))
            if run_case(by_key[target], tree):
                kills += 1
                print(f"ok   mutante «{name}» morde ({target})")
            else:
                fails.append(f"mutante «{name}» NÃO morde: o caso ({target}) ficou verde")
    shutil.rmtree(SCRATCH, ignore_errors=True)
    if fails:
        print(f"FALHA ({len(fails)}):")
        for f in fails:
            print(f"- {f}")
    print(f"backlog-triage-bench: {ok}/{len(CASES)} caso(s) verdes; {kills}/{len(MUTANTS)} mutante(s) mordem; "
          f"cópia limpa {'vermelha' if clean_bad else 'verde'}")
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
