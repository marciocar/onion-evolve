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

O freio (SAC-1655): `brake_owners()` lê a chave ops/backlog-brake-owners.txt (core-only) deste repo («all» = todo dono; ausente =
só [core]; outra coisa = não se lê), e `log_refusal()` grava cada recusa em …/onion/backlog-brake/<repo>.jsonl (0600), só
com hora, dono, origem, prioridade e título; a da troca recusada (create-replaces) entra também. Card
que nasceu com --security entra com a razão no campo «security», e não conta como recusa. Linha torta se conta
(`refusals_torn`) e se pula; linha com mais de 120 dias sai na escrita seguinte. O measure diz em `refused_7d` quantos TÍTULOS distintos o freio barrou em 7
dias (repetir o mesmo não conta de novo); null = registro que não se abre, ou rodada por --issues, que não lê o registro real.

O dia a dia: `daily` lê as mesmas duas fontes, sempre ao vivo (sem cache), e dá, por dia de Brasília (UTC−3), criados,
fechados e saldo dos cards SEM MÃE, por origem (a linha «Origem:» do corpo) e por prioridade, e o que o freio barrou:
cada título conta uma vez, no dia da primeira recusa da janela. Dia anterior ao começo do registro de recusas sai null
(«sem registro»), nunca zero. `sources` diz quantos cards vieram de cada fonte. Fonte que falha = NÃO MEDI, rc 2. Só leitura.

Uso:
  backlog-balance.py measure [--json|--pulse] [--max-age S] [--weeks N] [--issues F [--local-issues F]] [--now ISO] [--exe-kind py|sh --exe P]
    sem --exe, lê pelo tm.sh ao lado (que resolve o provider); --issues lê um arquivo (bancada, rodada reprodutível)
    e não toca no armazém real; --local-issues dá a ele a saída de um local.pending em arquivo.
  backlog-balance.py daily [--json] [--days N] [--issues F [--local-issues F] [--refusals F]] [--now ISO] [--exe-kind py|sh --exe P]
    N de 1 a 90 (padrão 14), hoje incluso (dia parcial).
Saída: texto curto (com --pulse, a linha do pulso da batuta, que marca «SALDO POSITIVO») ou JSON; rc 0 medido · 2 NÃO MEDI (com o motivo em stderr) · 3 uso.
Como módulo: `measure(kind, exe, max_age)` devolve o dict ou levanta Unmeasured.
"""
import datetime as dt
import fcntl
import hashlib
import json
import os
import re
import subprocess
import sys
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
CLOSED = {"completed", "canceled"}
LIST_TIMEOUT_S = 120
LIST_LIMIT = "20000"
QUOTA_FALLBACK = os.path.join(HERE, "quota-fallback.py")
LOCAL_TIMEOUT_S = 60
REFUSALS_KEEP_DAYS = 120   # mais que os 90 dias que o daily alcança
OWNERS_KEY = os.path.normpath(os.path.join(HERE, "..", "..", "..", "ops", "backlog-brake-owners.txt"))
BRASILIA = dt.timezone(dt.timedelta(hours=-3))   # sem horário de verão desde 2019
ORIGIN_LINE = re.compile(r"\borigem\W{1,6}(pedido|achado|ideia|subtarefa)\b", re.I)
NO_ORIGIN = "sem origem"
PRIORITIES = {0: "sem prioridade", 1: "urgente", 2: "alta", 3: "normal", 4: "baixa"}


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


def state_path(kind, ext):
    """O arquivo de estado deste repo (o mesmo para as worktrees dele), fora dele."""
    try:
        common = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], capture_output=True,
                                text=True, timeout=10).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        common = ""
    key = hashlib.sha256((common or os.getcwd()).encode()).hexdigest()[:12]
    base = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
    return os.path.join(base, "onion", kind, f"{key}.{ext}")


def cache_path():
    return state_path("backlog-balance", "json")


# ── o freio: alcance e recusas (SAC-1655) ────────────────────────────────────
def brake_owners():
    """«core» sem a chave, «all» com ela. O caminho é o do repo desta cópia, não o do cwd: quem não tem o arquivo não muda."""
    try:
        with open(OWNERS_KEY, encoding="utf-8") as fh:
            values = [line.strip() for line in fh if line.strip() and not line.lstrip().startswith("#")]
    except (FileNotFoundError, NotADirectoryError):
        if os.path.islink(OWNERS_KEY):
            raise Unmeasured(f"{OWNERS_KEY} é symlink sem destino")
        return "core"
    except (OSError, UnicodeDecodeError) as e:
        raise Unmeasured(f"{OWNERS_KEY} ilegível: {type(e).__name__}")
    if values != ["all"]:
        raise Unmeasured(f"{OWNERS_KEY} só aceita a linha «all» (li {values[:3]})")
    return "all"


def owner_of(title):
    m = re.match(r"\s*\[\s*([^\]\s·/]+)", title or "")
    return m.group(1).lower() if m else "-"


def origins_in(description):
    return [m.lower() for m in ORIGIN_LINE.findall(description or "")]


def log_refusal(title, origin, priority, security=None):
    """Uma linha por recusa, ou por card solto com a razão declarada em `security`. Na mesma trava, a poda: some o começo do arquivo até a primeira linha com menos de
    REFUSALS_KEEP_DAYS dias (a linha torta não tem idade e sai junto com as vizinhas velhas)."""
    path = state_path("backlog-brake", "jsonl")
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    now = _now()
    row = {"at": now.isoformat(timespec="seconds"), "owner": owner_of(title), "origin": origin, "priority": priority,
           "title": title, **({"security": security} if security else {})}
    with open(path + ".lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            with open(path, encoding="utf-8", errors="replace") as fh:
                lines = fh.read().splitlines()      # a linha cortada no meio ganha a quebra que lhe faltou
        except FileNotFoundError:
            lines = []
        cutoff = now - dt.timedelta(days=REFUSALS_KEEP_DAYS)
        ages = [r and r[0] for r in map(_refusal, lines)]
        if any(at and at < cutoff for at in ages):
            lines = lines[next((n for n, at in enumerate(ages) if at and at >= cutoff), len(lines)):]
        _write_private(path, "".join(f"{x}\n" for x in [*lines, json.dumps(row)]))


def _refusal(line):
    """(instante, título normalizado, é recusa?) de uma linha do registro; None se ela não se lê."""
    try:
        row = json.loads(line)
        at = _ts(row["at"])
        folded = unicodedata.normalize("NFKD", row["title"].lower())
        return (at, " ".join("".join(c for c in folded if not unicodedata.combining(c)).split()),
                "security" not in row) if at.tzinfo else None
    except (ValueError, KeyError, TypeError, AttributeError):
        return None


def read_refusals(path=None):
    """([(instante, título normalizado)] em ordem, quantas linhas tortas foram puladas). Sem arquivo, nenhuma recusa
    registrada; arquivo que não se abre levanta Unmeasured."""
    path = path or state_path("backlog-brake", "jsonl")
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            rows = [_refusal(line) for line in fh.read().splitlines() if line.strip()]
    except FileNotFoundError:
        return [], 0
    except OSError as e:
        raise Unmeasured(f"o registro de recusas não se leu ({type(e).__name__}): {path}")
    return sorted(r[:2] for r in rows if r and r[2]), sum(1 for r in rows if r is None)


def first_refusals(rows, lo, hi):
    """{título: instante da primeira recusa} em (lo, hi]: repetir o mesmo título não conta de novo."""
    out = {}
    for at, title in rows:
        if lo < at <= hi:
            out.setdefault(title, at)
    return out


def refused_7d():
    """(títulos barrados em 7 dias, linhas tortas puladas); (None, None), com o motivo no stderr, se o registro não se abre."""
    now = _now()
    try:
        rows, torn = read_refusals()
        return len(first_refusals(rows, now - dt.timedelta(days=7), now)), torn
    except Unmeasured as e:
        print(f"backlog-balance: {e}", file=sys.stderr)
        return None, None


def _list(kind, exe, description=False):
    if exe:
        cmd = (["python3", "-I", "-B", exe] if kind == "py" else ["bash", exe])
    else:
        cmd = ["bash", os.path.join(HERE, "tm.sh")]
    cmd += ["item.list", "--include-archived", "--limit", LIST_LIMIT, *(["--with-description"] if description else [])]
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


def closed_at(i):
    # o provider que não dá completedAt/canceledAt (o kg local) fecha pela última atualização do card fechado:
    # sem isto todo card fechado nele ficava fora da saída e o saldo só subia (revisão da branch, achado 1)
    if ((i.get("state") or {}).get("type")) not in CLOSED:
        return None
    return _ts(i.get("completedAt") or i.get("canceledAt") or i.get("updatedAt"))


def compute(data, now, weeks=4):
    if not isinstance(data, dict) or not isinstance(data.get("issues"), list):
        raise Unmeasured("a lista não tem «issues»")
    if data.get("truncated"):
        raise Unmeasured(f"a lista veio truncada ({data.get('count')} cards): o saldo sairia errado")
    if data.get("include_archived") is not True:
        raise Unmeasured("a lista veio sem os arquivados: os abertos arquivados ficariam fora")
    iss = data["issues"]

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


def compute_daily(data, refusals, now, days):
    """Um dia de Brasília por linha, do mais antigo ao de hoje. `refusals` None = o registro não se leu."""
    compute(data, now, 1)   # as mesmas recusas do measure: truncada, sem arquivados, data ou estado ilegível
    day = lambda t: t.astimezone(BRASILIA).date()   # noqa: E731
    today = day(now)
    rows = {today - dt.timedelta(days=k): {"created": 0, "closed": 0, "balance": 0, "origin": {}, "priority": {},
                                           "refused": None} for k in range(days - 1, -1, -1)}
    try:
        for i in data["issues"]:
            if i.get("parent"):
                continue
            # a última: o tm.sh põe a linha no pé do corpo, e o texto acima pode citar outra
            origin = (origins_in(i.get("description")) or [NO_ORIGIN])[-1]
            prio = PRIORITIES.get(i.get("priority") or 0, "sem prioridade")
            for what, at in (("created", _ts(i.get("createdAt"))), ("closed", closed_at(i))):
                row = rows.get(day(at)) if at and at <= now else None
                if row is None:
                    continue
                row[what] += 1
                for group, name in (("origin", origin), ("priority", prio)):
                    row[group].setdefault(name, {"created": 0, "closed": 0})[what] += 1
    except (TypeError, AttributeError) as e:
        raise Unmeasured(f"card torto na lista: {type(e).__name__}: {e}")
    if refusals:
        start = dt.datetime.combine(min(rows), dt.time(), BRASILIA) - dt.timedelta(microseconds=1)
        firsts = [day(t) for t in first_refusals(refusals, start, now).values()]
        for d, row in rows.items():
            if d >= day(refusals[0][0]):
                row["refused"] = firsts.count(d)
    for row in rows.values():
        row["balance"] = row["created"] - row["closed"]
    return {"measured_at": now.isoformat(timespec="seconds"), "timezone": "UTC-03:00", "scope": "cards sem mãe",
            "refusals": "unreadable" if refusals is None else ("ok" if refusals else "empty"),
            "days": [{"day": d.isoformat(), **row} for d, row in rows.items()]}


def _write_cache(path, res):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    _write_private(path, json.dumps(res, ensure_ascii=False))


def _write_private(path, text):
    """0600 e atômica: quem lê vê o arquivo antigo ou o novo, nunca a metade."""
    tmp = f"{path}.tmp.{os.getpid()}"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write(text)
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
    data, local = _sources(kind, exe, issues_file, local_file)
    res = compute(data if local is None else merge_local(data, local), now_dt, weeks)
    if local is None:
        res["open_local"] = None
    if not issues_file:
        try:
            _write_cache(path, res)
        except OSError as e:
            print(f"backlog-balance: medido, mas o cache não gravou ({e})", file=sys.stderr)
    return dict(res, source="leitura nova")


def _sources(kind, exe, issues_file=None, local_file=None, description=False):
    """(lista do provider, leitura do armazém local ou None)."""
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
        data = _list(kind, exe, description)
    return data, local


def daily(kind=None, exe=None, days=14, issues_file=None, now=None, local_file=None, refusals_file=None):
    data, local = _sources(kind, exe, issues_file, local_file, description=True)
    refusals, torn = [], 0
    if refusals_file or not issues_file:
        try:
            refusals, torn = read_refusals(refusals_file)
        except Unmeasured as e:
            print(f"backlog-balance: {e}", file=sys.stderr)
            refusals = None
    # o relógio DEPOIS da leitura: card que nasce durante ela não fica no futuro
    whole = data if local is None else merge_local(data, local)
    res = compute_daily(whole, refusals, _now(now), days)
    n = sum(1 for i in whole["issues"] if i.get("_local"))
    return dict(res, sources={"provider": len(whole["issues"]) - n, "local": None if local is None else n}, refusals_torn=torn)


def text(res, pulse=False):
    w = " · ".join(f"s-{r['week']}: +{r['created']}/−{r['closed']} ({r['balance']:+d})" for r in res["weeks"])
    flag = ""
    if pulse:
        try:
            who = "card de todo dono" if brake_owners() == "all" else "card [core]"
            holds = f"o freio do item.create segura {who} de achado/ideia em prioridade baixa"
        except Unmeasured as e:
            holds = f"o alcance do freio NÃO se leu, e o item.create recusa: {e}"
        flag = f" (SALDO POSITIVO: entra mais do que sai; {holds})" if res["balance_7d"] > 0 else " (saldo ≤ 0)"
        n = res.get("refused_7d")
        flag += " · recusas do freio NÃO MEDIDAS" if n is None else f" · o freio barrou {n} título(s) em 7 d"
        flag += f" ({res['refusals_torn']} linha(s) torta(s) pulada(s) no registro)" if res.get("refusals_torn") else ""
    local = res["open_local"]
    where = ("armazém local não lido" if local is None else
             f"fontes: {res['open_real'] - local} no provider + {local} só no armazém local")
    return (f"abertos reais {res['open_real']} ({res['open_visible']} visíveis + {res['open_archived']} arquivados ainda "
            f"abertos; {where}) · saldo 7 d {res['balance_7d']:+d}{flag} · {w} [{res.get('source', '')}]")


def daily_text(res):
    def group(cells, order):
        names = [n for n in order if n in cells]
        return ", ".join(f"{n} +{cells[n]['created']}/−{cells[n]['closed']}" for n in names) or "nenhum"
    origins = ("pedido", "achado", "ideia", "subtarefa", NO_ORIGIN)
    week = ("seg", "ter", "qua", "qui", "sex", "sáb", "dom")
    out = [f"Backlog por dia de Brasília ({res['scope']}; criados/fechados; medido em {res['measured_at']}, hoje é parcial)"]
    local = res["sources"]["local"]
    out.append(f"fontes (todos os cards, com e sem mãe): {res['sources']['provider']} no provider + "
               + ("armazém local não lido" if local is None else f"{local} só no armazém local deste repo, nesta máquina"))
    if res["refusals_torn"]:
        out.append(f"registro de recusas: {res['refusals_torn']} linha(s) torta(s) pulada(s)")
    for r in res["days"]:
        refused = r["refused"]
        if refused is None:
            refused = "NÃO MEDI" if res["refusals"] == "unreadable" else "sem registro"
        out.append(f"{r['day']} {week[dt.date.fromisoformat(r['day']).weekday()]} · +{r['created']}/−{r['closed']} "
                   f"({r['balance']:+d}) · origem: {group(r['origin'], origins)} · prioridade: "
                   f"{group(r['priority'], [PRIORITIES[k] for k in (1, 2, 3, 4, 0)])} · freio barrou: {refused}")
    created, closed = (sum(r[k] for r in res["days"]) for k in ("created", "closed"))
    out.append(f"total de {len(res['days'])} dia(s) · +{created}/−{closed} ({created - closed:+d})")
    return "\n".join(out)


def main(argv):
    if not argv or argv[0] not in ("measure", "daily"):
        print("uso: backlog-balance.py measure [--json] [--max-age S] [--weeks N] [--issues F [--local-issues F]] [--now ISO] "
              "[--exe-kind py|sh --exe P]\n     backlog-balance.py daily [--json] [--days N] [--issues F [--local-issues F] "
              "[--refusals F]] [--now ISO] [--exe-kind py|sh --exe P]", file=sys.stderr)
        return 3
    by_day = argv[0] == "daily"
    own_flags = ("--json",) if by_day else ("--json", "--pulse")
    own_opts = ("--days", "--refusals") if by_day else ("--max-age", "--weeks")
    opts, flags, i = {}, set(), 1
    while i < len(argv):
        a = argv[i]
        if a in own_flags:
            flags.add(a); i += 1
        elif a in (*own_opts, "--issues", "--local-issues", "--now", "--exe-kind", "--exe") and i + 1 < len(argv):
            opts[a] = argv[i + 1]; i += 2
        else:
            print(f"backlog-balance: opção desconhecida ou sem valor: {a}", file=sys.stderr)
            return 3
    try:
        max_age = int(opts.get("--max-age", "0")); weeks = int(opts.get("--weeks", "4"))
        days = int(opts.get("--days", "14"))
        assert max_age >= 0 and 1 <= weeks <= 52 and 1 <= days <= 90
    except (ValueError, AssertionError):
        print("backlog-balance: --max-age ≥ 0 e --weeks entre 1 e 52, --days entre 1 e 90, inteiros", file=sys.stderr)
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
        if opts.get("--refusals") and not opts.get("--issues"):
            print("backlog-balance: --refusals só vale com --issues (é de bancada; ao vivo o registro real é lido)",
                  file=sys.stderr)
            return 2
        if by_day:
            res = daily(opts.get("--exe-kind"), opts.get("--exe"), days, opts.get("--issues"), opts.get("--now"),
                        opts.get("--local-issues"), opts.get("--refusals"))
            print(json.dumps(res, ensure_ascii=False, indent=2) if "--json" in flags else daily_text(res))
            return 0
        res = measure(opts.get("--exe-kind"), opts.get("--exe"), max_age, weeks, opts.get("--issues"), opts.get("--now"),
                      opts.get("--local-issues"))
        # ao vivo, fora do cache
        res["refused_7d"], res["refusals_torn"] = (None, None) if opts.get("--issues") else refused_7d()
    except Unmeasured as e:
        print(f"backlog-balance: NÃO MEDI — {e}", file=sys.stderr)
        return 2
    print(json.dumps(res, ensure_ascii=False, indent=2) if "--json" in flags else text(res, "--pulse" in flags))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
