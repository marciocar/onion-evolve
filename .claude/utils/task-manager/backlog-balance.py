#!/usr/bin/env python3
"""backlog-balance.py — o SALDO do backlog: quantos cards entram e quantos saem, e quantos estão abertos DE VERDADE
(SAC-1295, 2026-12-17).

Por que existe: o maestro em 17/12, «estamos abrindo mais cards que fechando». Medido no mesmo dia: 821 cards criados
em 28 dias, saldo de +39 na última semana, e 488 abertos reais, dos quais 259 ARQUIVADOS ainda abertos (193 arquivados em
03/12 no estouro do teto do Linear). O contador que todos olhavam (abertos visíveis, 229) escondia mais da metade.
Nenhuma peça media a entrada contra a saída. Esta mede, e é a régua que o freio do item.create (create-search-gate.py)
e o pulso da batuta (baton-pulse.sh) leem.

Duas fontes (SAC-1653, 2026-12-26): o provider (`item.list --include-archived`, uma leitura paginada pelo executável
dele) e o armazém LOCAL da queda por cota (`quota-fallback.py … local.pending`: só o que ainda não subiu). Com a cota do
Linear cheia a maior parte dos cards nasce no local, e o saldo só do provider saía +10 quando o real era +256.
O que mede, das duas somadas:
  · open_real       cards com estado fora de completed/canceled, arquivados OU não;
  · open_archived   desses, os arquivados (o contador visível não os vê);
  · open_visible    desses, os não arquivados (open_real = open_visible + open_archived);
  · open_local      desses, os que só existem no armazém local (nunca arquivados: estão dentro de open_visible); null
                    quando o local não foi lido (--issues sem --local-issues);
  · weeks[k]        criados e fechados na semana k (k=0: os últimos 7 dias até agora), fechado = completedAt ou
                    canceledAt; saldo = criados − fechados;
  · balance_7d      o saldo da semana 0 (é o que o freio lê).
Lista truncada ou sem os arquivados, armazém local ilegível, com card ilegível, rc ≠ 0 ou JSON torto = NÃO MEDI (rc 2),
nunca um número menor. Sem armazém (adotante novo) = zero cards locais, sem erro.
Não conta duas vezes: o local.pending já tira o que subiu; e quando o provider ativo lê o próprio armazém (kg), o mesmo
card sai das duas fontes com o mesmo id E o mesmo createdAt, e conta uma vez (só o id não basta: dois armazéns têm KG-1).
Card que chegou ao provider e ainda não foi marcado no local (envio que caiu, ou sync entre as duas leituras) se reconhece
pelo delivery_uuid, que é o id dele lá, e vale o do provider.

Cache: o resultado vai para ${XDG_STATE_HOME:-~/.local/state}/onion/backlog-balance/<repo>.json (0600, escrita
atômica) com o instante da medida; `--max-age S` aceita o cache mais novo que S segundos (o freio usa 3600). Falha
nunca entra no cache, e cache sem open_local (gravado antes da soma) não vale: mede de novo.

Uso:
  backlog-balance.py measure [--json|--pulse] [--max-age S] [--weeks N] [--issues F [--local-issues F]] [--now ISO] [--exe-kind py|sh --exe P]
    sem --exe, lê pelo tm.sh ao lado (que resolve o provider); --issues lê um arquivo (bancada, rodada reprodutível)
    e não toca no armazém real; --local-issues dá a ele a saída de um local.pending em arquivo.
Saída: texto curto (com --pulse, a linha do pulso da batuta, que marca «SALDO POSITIVO») ou JSON; rc 0 medido · 2 NÃO MEDI (com o motivo em stderr) · 3 uso.
Como módulo: `measure(kind, exe, max_age)` devolve o dict ou levanta Unmeasured.
"""
import datetime as dt
import hashlib
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CLOSED = {"completed", "canceled"}
LIST_TIMEOUT_S = 120
LIST_LIMIT = "20000"
QUOTA_FALLBACK = os.path.join(HERE, "quota-fallback.py")
LOCAL_TIMEOUT_S = 60


class Unmeasured(Exception):
    pass


def _now(now=None):
    # o relógio só se fixa por --now, e só junto com --issues (arquivo de bancada); nenhuma variável de ambiente o
    # move: um BACKLOG_BALANCE_NOW no futuro esvaziava a semana 0 e soltava o freio sem rastro (passada isolada)
    if now:
        return dt.datetime.fromisoformat(now.replace("Z", "+00:00"))
    return dt.datetime.now(dt.timezone.utc)


def _ts(s):
    return dt.datetime.fromisoformat(s.replace("Z", "+00:00")) if s else None


def cache_path():
    try:
        common = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], capture_output=True,
                                text=True, timeout=10).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        common = ""
    key = hashlib.sha256((common or os.getcwd()).encode()).hexdigest()[:12]
    base = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
    return os.path.join(base, "onion", "backlog-balance", f"{key}.json")


def _list(kind, exe):
    if exe:
        cmd = (["python3", "-I", "-B", exe] if kind == "py" else ["bash", exe])
    else:
        cmd = ["bash", os.path.join(HERE, "tm.sh")]
    cmd += ["item.list", "--include-archived", "--limit", LIST_LIMIT]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=LIST_TIMEOUT_S)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise Unmeasured(f"item.list --include-archived não terminou: {e}")
    if r.returncode != 0:
        raise Unmeasured(f"item.list --include-archived saiu rc {r.returncode}: {r.stderr.strip()[:200]}")
    try:
        return json.loads(r.stdout)
    except ValueError as e:
        raise Unmeasured(f"item.list devolveu JSON inválido: {e}")


def _local():
    """A saída do local.pending. O verbo não chama o provider: «none py /dev/null» é a mesma chamada do pulso."""
    cmd = ["python3", "-I", "-B", QUOTA_FALLBACK, "none", "py", "/dev/null", "local.pending"]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=LOCAL_TIMEOUT_S)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise Unmeasured(f"o armazém local não se leu: {e}")
    if r.returncode != 0:
        raise Unmeasured(f"o armazém local não se leu: local.pending saiu rc {r.returncode}: "
                         f"{' '.join(r.stderr.split())[-300:]}")   # numa linha e pelo fim: o pulso só mostra a última
    try:
        return json.loads(r.stdout)
    except ValueError as e:
        raise Unmeasured(f"o armazém local não se leu: local.pending devolveu JSON inválido: {e}")


def merge_local(data, local):
    """Soma os cards locais à lista do provider, marcados com «_local»."""
    if not isinstance(local, dict) or not isinstance(local.get("issues"), list) or not isinstance(
            local.get("unreadable"), list):
        raise Unmeasured("a leitura do armazém local não tem «issues» e «unreadable»")
    if local["unreadable"]:
        raise Unmeasured(f"o armazém local tem {len(local['unreadable'])} item(ns) ilegível(is): "
                         f"{', '.join(map(str, local['unreadable'][:5]))}")
    if not isinstance(data, dict) or not isinstance(data.get("issues"), list):
        raise Unmeasured("a lista não tem «issues»")
    try:
        if any(_ts(c["createdAt"]).tzinfo is None for c in local["issues"]):
            raise ValueError("createdAt sem fuso")
        seen = {(i.get("identifier"), i.get("createdAt")) for i in data["issues"]}
        there = {i["id"] for i in data["issues"] if i.get("id")}
        extra = [dict(c, _local=True) for c in local["issues"]
                 if (c["identifier"], c["createdAt"]) not in seen and c.get("delivery_uuid") not in there]
    except (ValueError, TypeError, AttributeError, KeyError) as e:
        raise Unmeasured(f"card torto na leitura do armazém local: {type(e).__name__}: {e}")
    return dict(data, issues=data["issues"] + extra)


def compute(data, now, weeks=4):
    if not isinstance(data, dict) or not isinstance(data.get("issues"), list):
        raise Unmeasured("a lista não tem «issues»")
    if data.get("truncated"):
        raise Unmeasured(f"a lista veio truncada ({data.get('count')} cards): o saldo sairia errado")
    if data.get("include_archived") is not True:
        raise Unmeasured("a lista veio sem os arquivados: os abertos arquivados ficariam fora")
    iss = data["issues"]

    def closed_at(i):
        # o provider que não dá completedAt/canceledAt (o kg local) fecha pela última atualização do card fechado:
        # sem isto todo card fechado nele ficava fora da saída e o saldo só subia (revisão da branch, achado 1)
        if ((i.get("state") or {}).get("type")) not in CLOSED:
            return None
        return _ts(i.get("completedAt") or i.get("canceledAt") or i.get("updatedAt"))

    rows = []
    try:
        opened = [i for i in iss if ((i.get("state") or {}).get("type")) not in CLOSED]
        created_ts = [_ts(i.get("createdAt")) for i in iss]
        closed_ts = [closed_at(i) for i in iss]
        if any(t and t.tzinfo is None for t in created_ts + closed_ts):
            raise ValueError("data sem fuso")
    except (ValueError, TypeError, AttributeError) as e:
        raise Unmeasured(f"data ou estado ilegível num card: {e}")
    for k in range(weeks):
        hi, lo = now - dt.timedelta(days=7 * k), now - dt.timedelta(days=7 * (k + 1))
        created = sum(1 for t in created_ts if t and lo < t <= hi)
        closed = sum(1 for t in closed_ts if t and lo < t <= hi)
        rows.append({"week": k, "created": created, "closed": closed, "balance": created - closed})
    return {
        "measured_at": now.isoformat(timespec="seconds"), "cards": len(iss), "open_real": len(opened),
        "open_archived": sum(1 for i in opened if i.get("archivedAt")),
        "open_visible": sum(1 for i in opened if not i.get("archivedAt")),
        "open_local": sum(1 for i in opened if i.get("_local")),
        "balance_7d": rows[0]["balance"] if rows else 0, "weeks": rows,
    }


def _write_cache(path, res):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = f"{path}.tmp.{os.getpid()}"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump(res, fh, ensure_ascii=False)
    os.chmod(tmp, 0o600)
    os.replace(tmp, path)


def measure(kind=None, exe=None, max_age=0, weeks=4, issues_file=None, now=None, local_file=None):
    now_dt = _now(now)
    path = cache_path()
    if max_age > 0 and not issues_file:
        try:
            with open(path, encoding="utf-8") as fh:
                c = json.load(fh)
            age = (now_dt - _ts(c["measured_at"])).total_seconds()
            # sem open_local, o cache é de antes da soma do armazém local (ou de um checkout antigo): não vale
            sound = type(c.get("open_local")) is int and c["open_local"] >= 0 and type(c.get("balance_7d")) is int
            if sound and 0 <= age < max_age and len(c.get("weeks") or []) >= min(weeks, 1):
                return dict(c, source=f"cache de {int(age)} s (teto {max_age} s)")
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            pass
    if issues_file:
        try:
            with open(issues_file, encoding="utf-8") as fh:
                data = json.load(fh)
        except (OSError, ValueError) as e:
            raise Unmeasured(f"--issues ilegível: {e}")
        local = None
        if local_file:
            try:
                with open(local_file, encoding="utf-8") as fh:
                    local = json.load(fh)
            except (OSError, ValueError) as e:
                raise Unmeasured(f"--local-issues ilegível: {e}")
    else:
        # o local ANTES do provider: card que sobe entre as duas leituras aparece nas duas, e o delivery_uuid o conta uma
        # vez; na ordem inversa ele sumiria das duas
        local = _local()
        data = _list(kind, exe)
    res = compute(data if local is None else merge_local(data, local), now_dt, weeks)
    if local is None:
        res["open_local"] = None
    if not issues_file:
        try:
            _write_cache(path, res)
        except OSError as e:
            print(f"backlog-balance: medido, mas o cache não gravou ({e})", file=sys.stderr)
    return dict(res, source="leitura nova")


def text(res, pulse=False):
    w = " · ".join(f"s-{r['week']}: +{r['created']}/−{r['closed']} ({r['balance']:+d})" for r in res["weeks"])
    flag = ""
    if pulse:
        flag = (" (SALDO POSITIVO: entra mais do que sai; o freio do item.create segura card [core] de achado/ideia em "
                "prioridade baixa)" if res["balance_7d"] > 0 else " (saldo ≤ 0)")
    local = res["open_local"]
    where = ("armazém local não lido" if local is None else
             f"fontes: {res['open_real'] - local} no provider + {local} só no armazém local")
    return (f"abertos reais {res['open_real']} ({res['open_visible']} visíveis + {res['open_archived']} arquivados ainda "
            f"abertos; {where}) · saldo 7 d {res['balance_7d']:+d}{flag} · {w} [{res.get('source', '')}]")


def main(argv):
    if not argv or argv[0] != "measure":
        print("uso: backlog-balance.py measure [--json] [--max-age S] [--weeks N] [--issues F [--local-issues F]] [--now ISO] "
              "[--exe-kind py|sh --exe P]", file=sys.stderr)
        return 3
    opts, flags, i = {}, set(), 1
    while i < len(argv):
        a = argv[i]
        if a in ("--json", "--pulse"):
            flags.add(a); i += 1
        elif a in ("--max-age", "--weeks", "--issues", "--local-issues", "--now", "--exe-kind", "--exe") and i + 1 < len(argv):
            opts[a] = argv[i + 1]; i += 2
        else:
            print(f"backlog-balance: opção desconhecida ou sem valor: {a}", file=sys.stderr)
            return 3
    try:
        max_age = int(opts.get("--max-age", "0")); weeks = int(opts.get("--weeks", "4"))
        assert max_age >= 0 and 1 <= weeks <= 52
    except (ValueError, AssertionError):
        print("backlog-balance: --max-age ≥ 0 e --weeks entre 1 e 52, inteiros", file=sys.stderr)
        return 3
    try:
        if opts.get("--now") and not opts.get("--issues"):
            print("backlog-balance: --now só vale com --issues (relógio fixo é de bancada, nunca da medida ao vivo)",
                  file=sys.stderr)
            return 2
        if opts.get("--local-issues") and not opts.get("--issues"):
            print("backlog-balance: --local-issues só vale com --issues (é de bancada; ao vivo o armazém real é lido)",
                  file=sys.stderr)
            return 2
        res = measure(opts.get("--exe-kind"), opts.get("--exe"), max_age, weeks, opts.get("--issues"), opts.get("--now"),
                      opts.get("--local-issues"))
    except Unmeasured as e:
        print(f"backlog-balance: NÃO MEDI — {e}", file=sys.stderr)
        return 2
    print(json.dumps(res, ensure_ascii=False, indent=2) if "--json" in flags else text(res, "--pulse" in flags))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
