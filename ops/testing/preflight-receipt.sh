#!/usr/bin/env bash
# =============================================================================
# preflight-receipt.sh — o RECIBO do pré-voo: uma máquina roda a bancada completa, a outra aproveita o verde
#
# POR QUÊ (KG-36, 2026-12-16): a completa leva ~33 min no notebook e pesa na VPS, onde o provedor corta a CPU por uso
#   contínuo. A mesma ÁRVORE git é o mesmo conteúdo nas duas máquinas, e o cache do pré-voo (onion-preflight-ok) já é
#   por árvore: basta levar a linha com a prova de que a rodada aconteceu, inteira, naquele commit.
#
# O QUE ELE NÃO É: proteção contra forja. Quem escreve o JSON pode mentir, e o hash do próprio recibo só pega corrupção
#   no caminho. O recibo evita repetir trabalho entre sessões que se confiam; o CI segue sendo o juiz do merge. O carimbo
#   importado libera o --stamped (o atalho do pr-finalize e a passada do pre-pr/pr), nunca o CI.
#
# USO
#   1. na máquina que roda, com o checkout LIMPO no commit:
#        ONION_SELFTEST_FULL=1 bash ops/testing/preflight-run.sh --artifacts <dir ABS>
#        preflight-receipt.sh emit <commit de 40 hex> --artifacts <dir> --requested-by <quem pediu> --read-by <quem leu>
#                             --machine <rótulo> [--repeat <tsv>]... [--out <json>]
#   2. na máquina que aproveita:
#        preflight-receipt.sh import <json> [--reference-tsv <report.tsv do CI da main> --reference-commit <sha>]
#   3. SÓ O DEFEITO NOVO (KG-245, decisão do maestro de 2026-12-21, «Só o defeito novo»):
#        a completa diária da main → preflight-receipt.sh import <json da main> --as-base
#        o recibo do PR (pode ser só das famílias do diff) → preflight-receipt.sh import <json do PR> --baseline-main
#
# O IMPORT RECUSA (rc 1, com a causa): recibo corrompido no caminho (o hash não bate; quem refaz o hash passa); commit e árvore que não batem; rc ≠ 0; qualquer vermelho; rodada
#   que não é a completa do commit (as famílias têm de ser exatamente as do `lint-selftest.sh --list` DAQUELE commit);
#   conta que não fecha (famílias = TOTAL = sumário do log); scripts que não são os do commit; disco sujo na rodada;
#   pulado fora de preflight-receipt-skips.tsv; recibo com mais de 24 h ou do futuro; sem quem pediu e quem leu.
#   NÃO MEDIU (rc 2): não tenho o commit; o --list falhou; a lista de pulados tem prefixo vazio; família que o diff não
#   tocou perdeu casos contra a referência.
#   Referência = os recibos aceitos da fronteira de ANCESTRAIS do commit (irmã não vale: o mapa mede o diff desde o ponto
#   de fork e não veria o que mudou do lado dela; os dois pais de um merge valem os dois); na falta, o TSV do CI que o chamador der; sem nenhum,
#   diz «sem referência» e segue. Família TOCADA que perde casos sai como aviso: cortar caso pode ser o próprio diff.
#   Versão de ferramenta diferente da daqui é aviso.
#   rc 0: acrescenta a linha ao onion-preflight-ok e guarda o recibo, modo 600, fora do repo.
#
# A BASE DA MAIN (--as-base): o recibo da COMPLETA de um commit contido na origin/main, com os ✗ pelo nome (o caso de
#   cada linha FAIL do report.tsv; ✗ na conta sem nome recusa). Passa pelas mesmas guardas, menos rc e vermelho; fica em
#   <guardados>/bases/ e NÃO carimba o cache: vermelho não vira verde.
# O PR PELA BASE (--baseline-main): as mesmas guardas, menos rc, vermelho e completa (o recibo pode ser só das famílias
#   selecionadas, que têm de ser as do --list do commit). A base que julga é a mais nova entre as que CONTÊM o ponto de
#   partida do PR: merge-base(commit do recibo, origin/main) é ancestral do commit da base, ou é ele. Sem isso, a base
#   da manhã (com o ✗ R) julgaria o PR que sai de um commit da tarde que já curou R, e o R reintroduzido passaria como
#   herdado. Aceita quando TODO ✗ dele está nessa base, contado (Counter: o mesmo ✗ duas vezes contra uma na base é um
#   novo) e pelo nome exato (texto que varia vira ✗ novo: o lado seguro); a família entra pela conta de ✗ de cada uma,
#   porque a linha FAIL do report.tsv não traz a família: família com mais ✗ que a mesma família da base recusa, e isso
#   pega o ✗ de mesmo nome que mudou de família SÓ quando a família de destino passa a ter mais ✗ que na base. LIMITE
#   declarado: se a família de destino curou outro ✗ na mesma rodada, a conta empata e a troca de família passa como
#   herdada (o CI segue sendo o juiz do merge). O ✗ só vale com rc 1 (rc 2 é bancada que não terminou: recusa).
#   Recusa (rc 1, com a causa): ✗ novo, nomeando cada um; família com mais ✗ que na base; base ausente; nenhuma base que
#   contenha o ponto de partida do PR; base de data (UTC) anterior à do recibo; base cujo commit saiu da origin/main;
#   família do recibo que a base não mediu; base guardada com o hash quebrado; ✗ com rc diferente de 1. Aceito: carimba
#   a árvore com o nível do recibo (0 parcial, 1 completa) e as famílias dele, e o --stamped e o pr-finalize leem o
#   carimbo como sempre.
#   O NÍVEL 0 VALE PARA O --stamped SEM CONFERIR AS FAMÍLIAS: quem lê o carimbo não confere se as famílias dele cobrem o
#   diff, e o aceita com a mesma confiança que daria ao pré-voo local de nível 0 (o parcial que a máquina daqui
#   rodasse). O recibo do PR não dá mais garantia que esse pré-voo, nem menos; o CI segue sendo o juiz do merge.
# AS CORTADAS PELO TETO (SAC-1642): o campo «over» do meta.tsv e do recibo traz as famílias que o seletor deixou de fora; o
#   import as nomeia e as leva ao carimbo, e o --stamped diz PARCIAL. Meta ou recibo sem o campo (de antes dele) vale
#   «nenhuma cortada»; campo presente e fora do formato recusa. Um import antigo aceita o recibo novo, mas não as nomeia.
# VERMELHO REPETIDO (--repeat): fica registrado e NÃO salva o recibo. Intermitente pede rodada nova; aceitar por
#   repetição afrouxaria a guarda, e essa decisão é do maestro.
# Bancada: ops/testing/preflight-receipt-selftest.sh, pela família run_preflight_receipt_selftests.
# =============================================================================
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
usage() { sed -n '/^# USO/,/^# O IMPORT/p' "${BASH_SOURCE[0]}" | sed '$d; s/^# \{0,1\}//' >&2; exit 2; }
case "${1:-}" in emit|import) ;; *) usage ;; esac
command -v python3 >/dev/null 2>&1 || { echo "recibo: python3 ausente — NÃO MEDI" >&2; exit 2; }
git rev-parse --git-dir >/dev/null 2>&1 || { echo "recibo: fora de um repo git — NÃO MEDI" >&2; exit 2; }

exec python3 -I -B - "${SELF_DIR}" "$@" <<'PY'
import argparse, collections, datetime as dt, getpass, hashlib, json, os, re, subprocess, sys, tempfile

SELF_DIR = sys.argv[1]
SCHEMA = "onion-preflight-receipt/1"
BENCH, RUNNER = ".claude/validation/lint-selftest.sh", "ops/testing/preflight-run.sh"
MAX_AGE_H, FUTURE_MIN = 24, 5
HEX40 = re.compile(r"[0-9a-f]{40}")
FAMS_CSV = re.compile(r"[a-z0-9_,]+")      # a mesma régua do --record-green


class Refused(Exception):
    """O recibo não vale: rc 1."""


class Unmeasured(Exception):
    """Não deu para julgar: rc 2."""


def run(*cmd, cwd=None, text=True):
    return subprocess.run(cmd, capture_output=True, text=text, cwd=cwd)


def git(*args, text=True):
    return run("git", *args, text=text)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def read(path):
    try:
        with open(path, "rb") as fh:
            return fh.read()
    except OSError as e:
        raise Unmeasured(f"não li {path}: {e.strerror}")


def tree_of(commit):
    r = git("rev-parse", "--verify", "-q", f"{commit}^{{tree}}")
    if r.returncode != 0:
        raise Unmeasured(f"não tenho o commit {commit[:12]} aqui: rode git fetch origin {commit}")
    return r.stdout.strip()


def blob_sha(commit, path):
    r = git("show", f"{commit}:{path}", text=False)
    if r.returncode != 0:
        raise Unmeasured(f"o commit {commit[:12]} não tem {path}")
    return sha(r.stdout)


def families_of(commit):
    """As famílias da bancada DO COMMIT, pelo --list dela, que não roda guarda nenhuma."""
    with tempfile.TemporaryDirectory(prefix="onion-receipt-") as d:
        tar = git("archive", commit, ".claude", "ops", text=False)
        if tar.returncode != 0:
            raise Unmeasured(f"git archive de {commit[:12]} falhou: {tar.stderr.decode(errors='replace').strip()[:200]}")
        if subprocess.run(["tar", "x", "-C", d], input=tar.stdout, capture_output=True).returncode != 0:
            raise Unmeasured("não extraí a bancada do commit")
        r = run("bash", os.path.join(d, BENCH), "--list", cwd=d)
    fams = [x for x in r.stdout.splitlines() if re.fullmatch(r"[a-z0-9_]+", x)]
    if r.returncode != 0 or not fams:
        raise Unmeasured(f"o --list da bancada de {commit[:12]} falhou (rc {r.returncode})")
    return fams


def parse_report(raw):
    """report.tsv → famílias somadas (a fixtures sai uma vez por fatia), vermelhos e pulados nomeados, e o TOTAL."""
    fams, reds, skips, total = {}, [], [], None
    for line in raw.decode("utf-8", "replace").splitlines():
        c = line.split("\t")
        if c[0] == "familia" or not line.strip():
            continue
        if c[0] == "FAIL":
            reds.append("\t".join(c[1:]))
        elif c[0] == "SKIP":
            skips.append("\t".join(c[1:]))
        elif len(c) >= 4 and all(x.isdigit() for x in c[1:4]):
            n = [int(x) for x in c[1:4]]
            if c[0] == "TOTAL":
                total = n
            else:
                fams[c[0]] = [a + b for a, b in zip(fams.get(c[0], [0, 0, 0]), n)]
        else:
            raise Unmeasured(f"linha fora do formato no report.tsv: {line[:120]!r}")
    if total is None:
        raise Unmeasured("o report.tsv não tem a linha TOTAL: a bancada não terminou")
    return fams, reds, skips, total


def log_counts(raw):
    text, out = raw.decode("utf-8", "replace"), []
    for label in ("Passaram", "Falharam", "Pularam"):
        m = re.findall(rf"^\s*{label}\s*:\s*(\d+)", text, re.M)
        if not m:
            raise Unmeasured(f"o log não tem a linha «{label}»: a bancada não terminou")
        out.append(int(m[-1]))
    return out


def scrub(text):
    """Recibo viaja: sai sem caminho de casa nem nome de usuário."""
    text = re.sub(r"/(home|Users)/[^/\s]+", "~", text)
    return re.sub(rf"\b{re.escape(getpass.getuser())}\b", "<usuário>", text)


def seal(rec):
    body = {k: v for k, v in rec.items() if k != "receipt_sha256"}
    return sha(json.dumps(body, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode())


def ts(s):
    try:
        return dt.datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=dt.timezone.utc)
    except (TypeError, ValueError):
        raise Refused(f"data fora do formato: {s!r}")


def cut_list(v, where):
    """As famílias cortadas pelo teto, conferidas; vazio = nenhuma."""
    if not isinstance(v, str) or (v and not FAMS_CSV.fullmatch(v)):
        raise Refused(f"famílias cortadas fora do formato no {where}: {str(v)[:120]!r}")
    return v


def emit(a):
    if not HEX40.fullmatch(a.commit):
        raise Refused("o commit vem inteiro, com 40 caracteres: nunca branch nem sha curto")
    for flag, v in (("--requested-by", a.requested_by), ("--read-by", a.read_by)):
        if not v.strip():
            raise Refused(f"{flag} vazio: o recibo guarda quem pediu e quem leu o commit")
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,31}", a.machine) or a.machine == getpass.getuser().lower():
        raise Refused("--machine é um rótulo curto (a-z, 0-9 e hífen), e não o nome do usuário")
    tree = tree_of(a.commit)
    meta = dict(x.split("\t", 1) for x in read(os.path.join(a.artifacts, "meta.tsv")).decode().splitlines() if "\t" in x)
    log, tsv = read(os.path.join(a.artifacts, "bench.log")), read(os.path.join(a.artifacts, "report.tsv"))
    if meta.get("head") != a.commit or meta.get("tree") != tree:
        raise Refused(f"a rodada foi no head {meta.get('head', '?')[:12]}, árvore {meta.get('tree', '?')[:12]}; o pedido é {a.commit[:12]}, árvore {tree[:12]}")
    if (meta.get("state_start"), meta.get("state_end")) != ("limpo", "limpo"):
        raise Refused(f"o disco não era o commit: {meta.get('state_start')} no início, {meta.get('state_end')} no fim")
    top = git("rev-parse", "--show-toplevel").stdout.strip()
    scripts = {p: sha(read(os.path.join(top, p))) for p in (RUNNER, BENCH)}      # do disco, de propósito
    for p, h in scripts.items():
        if h != blob_sha(a.commit, p):
            raise Refused(f"{p} no disco não é o do commit")
    over = cut_list(meta.get("over", ""), "meta.tsv")
    fams, reds, skips, total = parse_report(tsv)
    repeats = []
    for path in a.repeat:
        raw = read(path)
        rf, rr, _, rt = parse_report(raw)
        repeats.append({"families": sorted(rf), "total": rt, "reds": [scrub(x) for x in rr], "tsv_sha256": sha(raw)})
    missing = sorted(set(families_of(a.commit)) ^ set(fams))
    rec = {"schema": SCHEMA, "commit": a.commit, "tree": tree, "requested_by": a.requested_by.strip(), "read_by": a.read_by.strip(),
           "machine": a.machine, "complete": meta.get("full") == "1" and not missing, "selected": meta.get("selected", ""), "over": over,
           "rc": int(meta.get("rc", "-1")), "families": {k: fams[k] for k in sorted(fams)}, "total": total, "log_total": log_counts(log),
           "reds": [scrub(x) for x in reds], "red_repeats": repeats, "skips": [scrub(x) for x in skips],
           "log_sha256": sha(log), "tsv_sha256": sha(tsv), "scripts": scripts, "start": meta.get("start"), "end": meta.get("end"),
           "jobs": meta.get("jobs"), "load_max": meta.get("load_max"), "env": meta.get("env"), "state": "limpo",
           "versions": {k[8:]: scrub(v) for k, v in meta.items() if k.startswith("version.")}}
    rec["receipt_sha256"] = seal(rec)
    out = json.dumps(rec, ensure_ascii=False, indent=1, sort_keys=True) + "\n"
    if a.out:
        with open(a.out, "w", encoding="utf-8") as fh:
            fh.write(out)
    else:
        sys.stdout.write(out)
    print(f"recibo {rec['receipt_sha256'][:12]} de {a.commit[:12]}: {'completa' if rec['complete'] else 'NÃO completa'}, rc {rec['rc']}, "
          f"{total[0]} ✓ · {total[1]} ✗ · {total[2]} ⊘{'; PARCIAL, fora do teto: ' + over if over else ''}", file=sys.stderr)
    if missing:
        print(f"recibo: famílias que faltam ou sobram: {', '.join(missing[:8])}", file=sys.stderr)
    if rec["rc"] != 0 or not rec["complete"]:
        print("recibo: fica como registro; o import vai recusá-lo", file=sys.stderr)


def store_dir():
    return os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "onion", "preflight-receipts")


def previous(commit):
    """Os recibos aceitos da FRONTEIRA de ancestrais do commit: os ancestrais guardados que não são ancestrais de outro
    guardado (KG-36, passada isolada). Irmã não entra (achado 1: uma irmã mais nova escondia a queda do ancestral), e
    entre ancestrais paralelos, como os dois pais de um merge, nenhum desempate por data (re-revisão: o pai mais novo
    escondia a queda que a resolução do merge fez no lado do outro): todos valem, e a queda contra qualquer um conta.
    Do mesmo commit guardado duas vezes, vale o recibo que terminou por último."""
    by = {}
    try:
        names = sorted(os.listdir(store_dir()))
    except FileNotFoundError:
        return []
    for n in names:
        if not n.endswith(".json"):
            continue
        try:
            with open(os.path.join(store_dir(), n), encoding="utf-8") as fh:
                r = json.load(fh)["receipt"]
            key = (r["end"], r["commit"], r["families"])
        except (OSError, ValueError, KeyError, TypeError):
            print(f"recibo: aviso: guardado ilegível, ignorado: {n}", file=sys.stderr)
            continue
        if key[1] == commit or git("merge-base", "--is-ancestor", key[1], commit).returncode != 0:
            continue
        if key[1] not in by or key[0] > by[key[1]][0]:
            by[key[1]] = key
    front = [k for c, k in by.items() if not any(o != c and git("merge-base", "--is-ancestor", c, o).returncode == 0 for o in by)]
    return [("recibo aceito", k[1], k[2]) for k in sorted(front, key=lambda k: k[1])]


def touched(old, new, fams):
    """Famílias que o diff toca, pela linha de máquina do mapa da bancada daqui. «ALL» é o failsafe dela (não decidiu), e
    conta como NENHUMA: dizer que tudo foi tocado rebaixaria toda queda a aviso."""
    top = git("rev-parse", "--show-toplevel").stdout.strip()
    r = run("bash", os.path.join(top, BENCH), "--dry-run", "--affected-range", f"{old}...{new}", cwd=top)
    m = re.search(r"^#ONION_SELFTEST_SELECTION covered=(\S*)$", r.stdout, re.M)
    if r.returncode != 0 or not m or m[1] == "ALL":
        return set()
    return set(m[1].split(",")) & set(fams)


def named_reds(rec):
    """Todo ✗ da conta tem nome, e o rc diz o mesmo que os ✗: sem isso um ✗ sem nome passaria como herdado. Vermelho é
    rc 1 exato: rc 2 é a bancada que não mediu, e o ✗ dela não é o retrato da árvore."""
    if len(rec["reds"]) != rec["total"][1]:
        raise Refused(f"✗ sem nome: {rec['total'][1]} na conta, {len(rec['reds'])} nomeados, rc {rec['rc']}")
    if rec["rc"] != (1 if rec["reds"] else 0):
        raise Refused(f"rc {rec['rc']} com {len(rec['reds'])} ✗: vermelho é rc 1, verde é rc 0 (rc 2 é bancada que não mediu)")


def in_main(commit):
    r = git("merge-base", "--is-ancestor", commit, "origin/main")
    if r.returncode != 0:
        raise Refused(f"o commit {commit[:12]} não está na origin/main (rc {r.returncode}): a base é a main")


def main_base(rec):
    """A base mais nova entre as que contêm o ponto de partida do PR, conferida: data, main, famílias e o ✗ de cada
    uma, contado e por família. Devolve (base, herdados)."""
    d, bases = os.path.join(store_dir(), "bases"), []
    for n in sorted(os.listdir(d)) if os.path.isdir(d) else []:
        try:
            with open(os.path.join(d, n), encoding="utf-8") as fh:
                b = json.load(fh)["receipt"]
            ok = b["receipt_sha256"] == seal(b) and isinstance(b["end"], str) and isinstance(b["reds"], list) and isinstance(b["families"], dict)
        except (OSError, ValueError, KeyError, TypeError):
            ok = False
        if not ok:
            raise Refused(f"base guardada ilegível ou com o hash quebrado: {n}")
        bases.append(b)
    if not bases:
        raise Refused("sem base da main: importe a completa da main do dia com --as-base")
    mb = git("merge-base", rec["commit"], "origin/main")
    if mb.returncode != 0:
        raise Refused(f"o commit {rec['commit'][:12]} não tem ponto de partida na origin/main (merge-base rc {mb.returncode})")
    mb = mb.stdout.strip()
    fit = [x for x in bases if git("merge-base", "--is-ancestor", mb, x["commit"]).returncode == 0]
    if not fit:
        top = max(bases, key=lambda x: x["end"])
        raise Refused(f"nenhuma base contém o ponto de partida do PR ({mb[:12]}): a mais nova guardada é {top['commit'][:12]} de "
                      f"{top['end'][:10]}, anterior a ele; importe com --as-base a completa de {mb[:12]} ou de um commit da main depois dele")
    b = max(fit, key=lambda x: x["end"])
    if b["end"][:10] < rec["end"][:10]:
        raise Refused(f"base da main velha: a mais nova é de {b['end'][:10]} ({b['commit'][:12]}), e o recibo é de {rec['end'][:10]}")
    in_main(b["commit"])
    unmeasured = sorted(set(rec["families"]) - set(b["families"]))
    if unmeasured:
        raise Refused(f"família que a base da main {b['commit'][:12]} não mediu: {', '.join(unmeasured[:8])}")
    new = list((collections.Counter(rec["reds"]) - collections.Counter(b["reds"])).elements())
    if new:
        raise Refused(f"{len(new)} ✗ novo(s), ausente(s) da base da main {b['commit'][:12]} de {b['end'][:10]}: {'; '.join(new)[:600]}")
    more = [f"{f} {v[1]} contra {b['families'][f][1]}" for f, v in sorted(rec["families"].items()) if v[1] > b["families"][f][1]]
    if more:
        raise Refused(f"família com mais ✗ que na base da main {b['commit'][:12]}: {', '.join(more[:8])}")
    return b, list(rec["reds"])


def imports(a):
    raw = read(a.receipt)
    try:
        rec = json.loads(raw)
    except ValueError:
        raise Refused("o recibo não é JSON: chegou cortado ou alterado")
    if not isinstance(rec, dict) or rec.get("schema") != SCHEMA:
        raise Refused(f"esquema desconhecido: {rec.get('schema') if isinstance(rec, dict) else type(rec).__name__}")
    if rec.get("receipt_sha256") != seal(rec):
        raise Refused("o recibo chegou corrompido: o hash dele não bate (o hash pega corrupção no caminho, não forja)")
    need = {"commit": str, "tree": str, "requested_by": str, "read_by": str, "complete": bool, "rc": int, "families": dict, "total": list,
            "log_total": list, "reds": list, "skips": list, "scripts": dict, "start": str, "end": str, "state": str, "versions": dict, "selected": str}
    for k, t in need.items():
        if not isinstance(rec.get(k), t):
            raise Refused(f"campo ausente ou do tipo errado: {k}")
    over = cut_list(rec.get("over", ""), "recibo")
    if not HEX40.fullmatch(rec["commit"]):
        raise Refused("o commit do recibo não é um sha inteiro")
    if not rec["requested_by"] or not rec["read_by"]:
        raise Refused("o recibo não diz quem pediu ou quem leu o commit")
    now, end, start = dt.datetime.now(dt.timezone.utc), ts(rec["end"]), ts(rec["start"])
    if start > end or end > now + dt.timedelta(minutes=FUTURE_MIN):
        raise Refused(f"datas impossíveis: {rec['start']} a {rec['end']}")
    if now - end > dt.timedelta(hours=MAX_AGE_H):
        raise Refused(f"recibo velho: terminou em {rec['end']}, e o limite é {MAX_AGE_H} h")
    if rec["tree"] != tree_of(rec["commit"]):
        raise Refused("a árvore do recibo não é a do commit")
    if rec["state"] != "limpo":
        raise Refused("o disco não era o commit durante a rodada")
    for p in (RUNNER, BENCH):
        if rec["scripts"].get(p) != blob_sha(rec["commit"], p):
            raise Refused(f"{p} da rodada não é o do commit")
    mode = "base" if a.as_base else "pr" if a.baseline_main else ""
    if mode:
        named_reds(rec)
    else:
        if rec["rc"] != 0:
            raise Refused(f"a bancada saiu rc {rec['rc']}")
        if rec["reds"] or rec["total"][1:2] != [0]:
            raise Refused(f"há vermelho, e repetição isolada não salva o recibo: {'; '.join(rec['reds'])[:200]}")
    fams = rec["families"]
    want = set(families_of(rec["commit"]))
    diff = sorted(want ^ set(fams))
    if mode != "pr" or rec["complete"]:
        if diff or not rec["complete"]:
            raise Refused(f"não é a completa do commit: {len(want)} famílias esperadas, {len(fams)} no recibo; diferença: {', '.join(diff[:8]) or 'nenhuma, mas a rodada não pediu a completa'}")
    elif not fams or set(fams) != set(rec["selected"].split(",")) or set(fams) - want:
        raise Refused(f"as famílias do recibo não são as selecionadas do commit: recibo {', '.join(sorted(fams))[:200]}; selecionadas {rec['selected'][:200]}")
    if not all(isinstance(v, list) and len(v) == 3 and all(type(x) is int and x >= 0 for x in v) for v in fams.values()):
        raise Refused("contagem de família fora do formato")
    summed = [sum(v[i] for v in fams.values()) for i in range(3)]
    if not summed == rec["total"] == rec["log_total"]:
        raise Refused(f"a conta não fecha: famílias {summed}, TOTAL {rec['total']}, log {rec['log_total']}")
    if len(rec["skips"]) != rec["total"][2]:
        raise Refused(f"{rec['total'][2]} pulados na conta e {len(rec['skips'])} nomeados")
    allow = [x.split("\t")[0] for x in read(os.path.join(SELF_DIR, "preflight-receipt-skips.tsv")).decode().splitlines() if x.strip() and not x.startswith("#")]
    if any(not p.strip() for p in allow):
        raise Unmeasured("a lista de pulados tem linha com prefixo vazio, que aceitaria qualquer pulado")
    extra = [s for s in rec["skips"] if not any(s.startswith(p) for p in allow)]
    if extra:
        raise Refused(f"pulado fora da lista aceita: {'; '.join(extra)[:300]}")
    # referência
    refs = previous(rec["commit"])
    if not refs and a.reference_tsv:
        if not a.reference_commit or not HEX40.fullmatch(a.reference_commit):
            raise Unmeasured("--reference-tsv pede --reference-commit com o sha inteiro")
        tree_of(a.reference_commit)
        refs = [("CI da main", a.reference_commit, parse_report(read(a.reference_tsv))[0])]
    warn, label = [], "sem referência: nenhum recibo aceito antes, e nenhum TSV do CI dado"
    if refs:
        label = " + ".join(f"{r[0]} {r[1][:12]}" for r in refs)
    for ref in refs:
        one = f"{ref[0]} {ref[1][:12]}"
        drops = {f: (sum(v), sum(fams[f])) for f, v in ref[2].items() if f in fams and sum(fams[f]) < sum(v)}
        hit = touched(ref[1], rec["commit"], drops) if drops else set()
        cold = [f"{f} {o}→{n}" for f, (o, n) in sorted(drops.items()) if f not in hit]
        if cold:
            raise Unmeasured(f"família perdeu casos, e o mapa não diz que o diff desde {one} a toca: {', '.join(cold[:6])}")
        warn += [f"família tocada pelo diff perdeu casos: {f} {drops[f][0]}→{drops[f][1]}" for f in sorted(hit)]
    here = {"python": ("python3", "-V"), "pyyaml": ("python3", "-I", "-c", "import yaml; print(yaml.__version__)"), "node": ("node", "--version"), "git": ("git", "--version")}
    for k, cmd in here.items():
        try:
            mine = (run(*cmd).stdout.strip().splitlines() or ["ausente"])[0]
        except OSError:
            mine = "ausente"
        if rec["versions"].get(k) != mine:
            warn.append(f"versão de {k}: {rec['versions'].get(k)} na rodada, {mine} aqui")
    base, inherited = main_base(rec) if mode == "pr" else (None, [])
    if mode == "base":
        in_main(rec["commit"])
    # guarda o recibo ANTES de carimbar: carimbo sem recibo não teria de onde ser conferido
    d = store_dir()
    os.makedirs(d, mode=0o700, exist_ok=True)
    os.chmod(d, 0o700)
    if mode == "base":
        d = os.path.join(d, "bases")
        os.makedirs(d, mode=0o700, exist_ok=True)
    dest = os.path.join(d, f"{rec['commit']}-{rec['receipt_sha256'][:12]}.json")
    fd, tmp = tempfile.mkstemp(dir=d, prefix=".receipt-")      # mkstemp já cria 600
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump({"receipt": rec, "reference": label, "imported_at": now.strftime("%Y-%m-%dT%H:%M:%SZ"), "warnings": warn}, fh, ensure_ascii=False, indent=1)
    os.replace(tmp, dest)
    if mode == "base":
        for w in warn:
            print(f"recibo: aviso: {w}", file=sys.stderr)
        print(f"BASE DA MAIN guardada: {rec['commit'][:12]} de {rec['end'][:10]}, {rec['total'][0]} ✓ · {rec['total'][1]} ✗ · {rec['total'][2]} ⊘, "
              f"{len(fams)} famílias; sem carimbo (vermelho não vira verde); ✗: {'; '.join(rec['reds'])[:600] or 'nenhum'}; guardada em {dest}")
        return
    level = "0" if mode == "pr" and not rec["complete"] else "1"
    r = run("bash", os.path.join(SELF_DIR, "preflight-run.sh"), "--record-green", rec["tree"], level, rec["selected"], *([over] if over else []))
    if r.returncode != 0:
        os.unlink(dest)
        raise Unmeasured(f"não carimbei o cache: {r.stderr.strip()[:200]}")
    for w in warn:
        print(f"recibo: aviso: {w}", file=sys.stderr)
    if mode == "pr":
        print(f"recibo ACEITO pela base da main {base['commit'][:12]} de {base['end'][:10]}: 0 ✗ novo, {len(inherited)} ✗ herdado(s)"
              f"{': ' + '; '.join(inherited)[:600] if inherited else ''}")
    print(f"recibo ACEITO: {rec['commit'][:12]}, {rec['total'][0]} ✓ · {rec['total'][1]} ✗ · {rec['total'][2]} ⊘, {len(fams)} famílias{'; PARCIAL, fora do teto: ' + over if over else ''}, pedido por {rec['requested_by']}; "
          f"referência: {label}; guardado em {dest}")


def main():
    p = argparse.ArgumentParser(prog="preflight-receipt.sh", allow_abbrev=False)
    sub = p.add_subparsers(dest="cmd", required=True)
    e = sub.add_parser("emit", allow_abbrev=False)
    e.add_argument("commit")
    for f in ("--artifacts", "--requested-by", "--read-by", "--machine"):
        e.add_argument(f, required=True)
    e.add_argument("--repeat", action="append", default=[])
    e.add_argument("--out")
    i = sub.add_parser("import", allow_abbrev=False)
    i.add_argument("receipt")
    i.add_argument("--reference-tsv")
    i.add_argument("--reference-commit")
    m = i.add_mutually_exclusive_group()
    m.add_argument("--as-base", action="store_true")
    m.add_argument("--baseline-main", action="store_true")
    a = p.parse_args(sys.argv[2:])
    try:
        (emit if a.cmd == "emit" else imports)(a)
    except Refused as e:
        print(f"recibo RECUSADO: {e}", file=sys.stderr)
        return 1
    except Unmeasured as e:
        print(f"recibo NÃO MEDIDO: {e}", file=sys.stderr)
        return 2
    except Exception as e:  # noqa: BLE001 — recibo torto nunca vira aceite nem traceback
        print(f"recibo NÃO MEDIDO: exceção {type(e).__name__}: {e}", file=sys.stderr)
        return 2
    return 0


sys.exit(main())
PY
