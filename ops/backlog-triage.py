#!/usr/bin/env python3
"""backlog-triage.py — a planilha de triagem dos cards ABERTOS REAIS do task manager (SAC-1295, 2026-12-17). Core-only.

Por que existe: o maestro em 17/12, «estamos abrindo mais cards que fechando», e sobre a primeira proposta «ações
efetivas, pensadas, medidas e não só imaginadas sem critério». Medido no mesmo dia: 488 abertos reais (230 visíveis e
259 ARQUIVADOS ainda abertos, 193 deles arquivados em 03/12 no estouro do teto do Linear) e saldo de +39 cards/semana.
O arquivamento escondia abertos do contador; este script conta o que está aberto de verdade e propõe um destino a cada um.

O que faz (determinístico, sem LLM, NADA escreve no task manager):
  1. lê os cards (`tm.sh item.list --include-archived`), os PRs mergeados (`gh pr list --state merged`) e os commits
     da origin/main (`git log`), ou os arquivos dados por --issues/--prs/--commits (bancada e rodada reprodutível);
  2. para cada card aberto real (estado fora de completed/canceled, arquivado ou não) propõe UMA classe candidata, na
     ordem: entregue → duplicado → obsoleto → vivo, com o MOTIVO medido (PR que cita, par de título, idade);
  3. funde o arquivo de vereditos LIDOS (--verdicts: id<TAB>classe<TAB>evidência), que é onde mora a classe final: o
     candidato é hipótese, o veredito é de quem leu o card inteiro (`tm.sh item.read`) e o PR citado;
  4. grava a planilha (TSV 0600) fora do repo, em ~/.local/state/onion/backlog-triage/, e imprime as contagens.

Classes candidatas (o critério é este, e só este):
  entregue   o id do card aparece (palavra inteira) num PR mergeado (título, corpo ou branch) ou num commit da
             origin/main; OU é mãe com ao menos uma subtarefa e todas fechadas;
  duplicado  o título (sem o prefixo [dono] e sem palavras vazias) divide ≥ DUP_JACCARD dos termos com outro card
             aberto mais antigo ou com um card concluído (o par vai no motivo);
  obsoleto   nunca começou, prioridade baixa (0 sem prioridade, 3 ou 4) e sem atualização há ≥ STALE_DAYS dias;
  vivo       o resto.
Limites declarados: citação em PR não prova entrega (por isso a leitura); termo em comum não prova duplicata; idade
não prova obsolescência. O script só ordena a leitura; a classe final é a do veredito.

Uso:
  ops/backlog-triage.py [--issues F] [--prs F] [--commits F] [--verdicts F] [--out F] [--now ISO] [--json]
  ops/backlog-triage.py --candidates-only     → só os ids com classe candidata ≠ vivo, um por linha (fila de leitura)
Saída: a planilha no --out; em stdout as contagens (ou JSON com --json); rc 0 ok · 2 NÃO MEDI (leitura falhou,
lista truncada ou sem arquivados) · 3 uso.
"""
import argparse
import datetime as dt
import json
import os
import re
import subprocess
import sys
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
TM = os.path.join(ROOT, ".claude", "utils", "task-manager", "tm.sh")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "onion", "backlog-triage")
CLOSED = {"completed", "canceled"}
DUP_JACCARD = 0.4
PR_LIMIT = "5000"   # o gh corta calado no --limit: lista do tamanho do teto é NÃO MEDI
STALE_DAYS = 21
LOW_PRIO = {0, 3, 4}
STOP = set("""
a o os as um uma de do da dos das no na nos nas em ao aos por para pra com sem que se e ou não nao é ser como quando
onde mais já ja até entre sobre depois antes isso este esta esse essa the and for with from into this that card cards
core vira volta todo toda cada pelo pela fica
""".split())


def die(msg, rc):
    print(f"backlog-triage: {msg}", file=sys.stderr)
    sys.exit(rc)


def fold(s):
    return "".join(c for c in unicodedata.normalize("NFKD", (s or "").lower()) if not unicodedata.combining(c))


def terms(title):
    t = re.sub(r"^\s*(\[[^\]]*\]\s*)+", "", title or "")
    return {w for w in re.findall(r"[0-9a-z][0-9a-z_-]{2,}", fold(t)) if w not in STOP}


def ts(s):
    if not s:
        return None
    t = dt.datetime.fromisoformat(s.replace("Z", "+00:00"))
    return t if t.tzinfo else t.replace(tzinfo=dt.timezone.utc)   # --now sem fuso vale como UTC


def load_json(path, what):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError) as e:
        die(f"NÃO MEDI — {what} ilegível em {path}: {e}", 2)


def parse_json(text, what):
    try:
        return json.loads(text)
    except ValueError as e:
        die(f"NÃO MEDI — {what} devolveu JSON inválido: {e}", 2)


def run(cmd, what, timeout=180):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, cwd=ROOT)
    except (OSError, subprocess.TimeoutExpired) as e:
        die(f"NÃO MEDI — {what}: {e}", 2)
    if r.returncode != 0:
        die(f"NÃO MEDI — {what} saiu rc {r.returncode}: {r.stderr.strip()[:300]}", 2)
    return r.stdout


def read_issues(path):
    d = load_json(path, "a lista de cards") if path else parse_json(
        run(["bash", TM, "item.list", "--include-archived", "--limit", "5000"], "tm.sh item.list --include-archived"),
        "tm.sh item.list")
    if not isinstance(d, dict) or not isinstance(d.get("issues"), list):
        die("NÃO MEDI — a lista de cards não tem «issues»", 2)
    if d.get("truncated"):
        die(f"NÃO MEDI — a lista veio truncada ({d.get('count')} cards): os abertos reais ficariam subcontados", 2)
    if d.get("include_archived") is not True:
        die("NÃO MEDI — a lista veio sem os arquivados: os abertos arquivados ficariam fora", 2)
    return d["issues"]


def read_prs(path):
    d = load_json(path, "os PRs mergeados") if path else parse_json(run(
        ["gh", "pr", "list", "--state", "merged", "--limit", PR_LIMIT, "--json", "number,title,body,headRefName,mergedAt"],
        "gh pr list --state merged"), "gh pr list")
    if not isinstance(d, list):
        die("NÃO MEDI — os PRs mergeados não são uma lista", 2)
    if not path and len(d) >= int(PR_LIMIT):
        die(f"NÃO MEDI — gh devolveu {len(d)} PRs, o teto pedido: a lista pode ter cortado", 2)
    return d


def read_commits(path):
    if path:
        with open(path, encoding="utf-8", errors="replace") as fh:
            raw = fh.read()
    else:
        raw = run(["git", "log", "origin/main", "--format=%h%x09%s%n%b%x00"], "git log origin/main")
    out = []
    for chunk in raw.split("\x00"):
        chunk = chunk.strip()
        if chunk:
            sha, _, rest = chunk.partition("\t")
            out.append((sha, rest))
    return out


def id_pattern(ident):
    return re.compile(r"(?<![A-Za-z0-9-])" + re.escape(ident) + r"(?![0-9])", re.I)


def classify(issues, prs, commits, now):
    by_id = {i["identifier"]: i for i in issues}
    children = {}
    for i in issues:
        p = (i.get("parent") or {}).get("identifier")
        if p:
            children.setdefault(p, []).append(i)
    opened = [i for i in issues if (i.get("state") or {}).get("type") not in CLOSED]
    # índice invertido: só os ids abertos se procuram nos textos (um regex por id custaria ids × textos)
    texts = [(f"PR#{p['number']}", " ".join(str(p.get(k) or "") for k in ("title", "body", "headRefName"))) for p in prs]
    texts += [(f"commit {sha}", body) for sha, body in commits]
    tok = re.compile(r"(?<![A-Za-z0-9-])([A-Z][A-Z0-9]*-\d+)(?![0-9])")
    open_ids = {i["identifier"] for i in opened}
    cited = {}
    for src, text in texts:
        for m in set(tok.findall(text or "")):
            if m in open_ids:
                cited.setdefault(m, []).append(src)
    tset = {i["identifier"]: terms(i["title"]) for i in issues}
    rows = []
    for i in sorted(opened, key=lambda x: x["identifier"]):
        ident = i["identifier"]
        cand, why = "vivo", ""
        kids = children.get(ident, [])
        if cited.get(ident):
            srcs = cited[ident]
            prs_ = [s for s in srcs if s.startswith("PR#")]
            cand, why = "entregue", f"citado em {len(srcs)} fonte(s): {', '.join((prs_ or srcs)[:5])}"
        elif kids and all((k.get("state") or {}).get("type") in CLOSED for k in kids):
            cand, why = "entregue", f"mãe com {len(kids)} subtarefa(s), todas fechadas"
        if cand == "vivo" and len(tset[ident]) >= 3:
            best = None
            for o in issues:
                if o["identifier"] == ident or len(tset[o["identifier"]]) < 3:
                    continue
                ost = (o.get("state") or {}).get("type")
                older_open = ost not in CLOSED and (o.get("createdAt") or "") < (i.get("createdAt") or "")
                if not (older_open or ost == "completed"):
                    continue
                a, b = tset[ident], tset[o["identifier"]]
                j = len(a & b) / len(a | b)
                if j >= DUP_JACCARD and (best is None or j > best[0]):
                    best = (j, o["identifier"], (o.get("state") or {}).get("name"))
            if best:
                cand, why = "duplicado", f"título divide {best[0]:.2f} dos termos com {best[1]} ({best[2]})"
        if cand == "vivo":
            upd = ts(i.get("updatedAt"))
            age = (now - upd).days if upd else None
            if not i.get("startedAt") and (i.get("priority") or 0) in LOW_PRIO and age is not None and age >= STALE_DAYS:
                cand, why = "obsoleto", f"nunca começou, prioridade {i.get('priority') or 0}, parado há {age} d"
        rows.append({
            "id": ident, "candidate": cand, "reason": why,
            "state": (i.get("state") or {}).get("name"), "archived": "sim" if i.get("archivedAt") else "não",
            "priority": i.get("priority") or 0, "created": (i.get("createdAt") or "")[:10],
            "updated": (i.get("updatedAt") or "")[:10], "parent": (i.get("parent") or {}).get("identifier") or "",
            "title": (i.get("title") or "").replace("\t", " ").replace("\n", " "),
        })
    return rows


def read_verdicts(path):
    out = {}
    if not path:
        return out
    with open(path, encoding="utf-8") as fh:
        for n, line in enumerate(fh, 1):
            line = line.rstrip("\n")
            if not line or line.startswith("#"):
                continue
            parts = line.split("\t")
            if len(parts) < 3 or parts[1] not in ("entregue", "duplicado", "obsoleto", "vivo"):
                die(f"--verdicts linha {n} inválida (id<TAB>entregue|duplicado|obsoleto|vivo<TAB>evidência): {line[:120]}", 3)
            if not parts[2].strip():
                die(f"--verdicts linha {n}: veredito sem evidência ({parts[0]})", 3)
            out[parts[0]] = (parts[1], parts[2].strip())
    return out


COLS = ["id", "candidate", "verdict", "evidence", "reason", "state", "archived", "priority", "created", "updated",
        "parent", "title"]


def main():
    ap = argparse.ArgumentParser(description="planilha de triagem dos abertos reais (só propõe)")
    ap.add_argument("--issues"); ap.add_argument("--prs"); ap.add_argument("--commits")
    ap.add_argument("--verdicts"); ap.add_argument("--out"); ap.add_argument("--now")
    ap.add_argument("--json", action="store_true"); ap.add_argument("--candidates-only", action="store_true")
    try:
        a = ap.parse_args()
    except SystemExit as e:
        sys.exit(0 if e.code == 0 else 3)
    now = ts(a.now) if a.now else dt.datetime.now(dt.timezone.utc)
    issues = read_issues(a.issues)
    try:
        rows = classify(issues, read_prs(a.prs), read_commits(a.commits), now)
    except (ValueError, TypeError, AttributeError, KeyError) as e:
        die(f"NÃO MEDI — card com campo ilegível: {type(e).__name__}: {e}", 2)
    if a.candidates_only:
        print("\n".join(r["id"] for r in rows if r["candidate"] != "vivo"))
        return 0
    ver = read_verdicts(a.verdicts)
    unknown = sorted(set(ver) - {r["id"] for r in rows})
    for r in rows:
        v = ver.get(r["id"])
        r["verdict"], r["evidence"] = (v if v else ("", ""))
    out = a.out or os.path.join(STATE, f"triage-{now.date().isoformat()}.tsv")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    tmp = out + f".tmp.{os.getpid()}"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write("\t".join(COLS) + "\n")
        for r in rows:
            fh.write("\t".join(str(r[c]).replace("\t", " ") for c in COLS) + "\n")
    os.chmod(tmp, 0o600)
    os.replace(tmp, out)
    count = lambda key: {k: sum(1 for r in rows if r[key] == k) for k in ("entregue", "duplicado", "obsoleto", "vivo")}
    summary = {
        "measured_at": now.isoformat(timespec="seconds"), "cards": len(issues), "open_real": len(rows),
        "open_archived": sum(1 for r in rows if r["archived"] == "sim"),
        "candidates": count("candidate"), "verdicts": count("verdict"),
        "read": sum(1 for r in rows if r["verdict"]), "unread_candidates": sum(1 for r in rows if r["candidate"] != "vivo" and not r["verdict"]),
        "verdicts_unknown_ids": unknown, "out": out,
    }
    if a.json:
        print(json.dumps(summary, ensure_ascii=False, indent=2))
    else:
        print(f"{summary['open_real']} abertos reais ({summary['open_archived']} arquivados) de {summary['cards']} cards")
        print("candidatos: " + " · ".join(f"{k} {v}" for k, v in summary["candidates"].items()))
        print(f"lidos: {summary['read']} · " + " · ".join(f"{k} {v}" for k, v in summary["verdicts"].items())
              + f" · candidatos sem leitura: {summary['unread_candidates']}")
        if unknown:
            print(f"vereditos de ids que não estão abertos: {', '.join(unknown[:10])}")
        print(f"planilha: {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
