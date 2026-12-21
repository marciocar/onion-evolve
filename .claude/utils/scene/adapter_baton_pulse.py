#!/usr/bin/env python3
"""adapter_baton_pulse.py: lê o retrato do baton-pulse e resolve uma scene.v1 em estados de ator (SAC-1154).

Uso:
  python3 -I adapter_baton_pulse.py <cena.yaml> [--tsv <pulse-latest.tsv>]

Descoberta (SAC-1513): com o bloco `discover` na cena, cada linha `session` do retrato cuja chave (`key: repo`) nenhum
ator manual casa vira estação e ator gerados, sem editar o YAML. O ator manual vence o descoberto com a mesma chave.
Quem sumiu do retrato fica no estado reservado `absent`, com `last_seen_at`, e sai depois de `absent_after` segundos;
isso pede memória entre retratos, que só o scene_server.py (processo vivo) passa em `memory`. Sem memória (esta CLI, o
tour) só aparece o que está no retrato. A coluna opcional `host` (depois das oito do contrato) manda a estação para a
sala do host com `room_by: host`; sem a coluna, tudo vai para `room_default`.

Sem --tsv, o retrato é ${BATON_STATE_DIR:-$XDG_STATE_HOME/onion/baton}/pulse-latest.tsv, o arquivo que
`.claude/validation/baton-pulse.sh --snapshot` grava (e que o `ops/baton-pulse-timer.sh` (core-only) agenda no core).
O `.meta` ao lado (pulse-latest.meta) é lido quando existe.

Saída: um objeto JSON no stdout:
  {"scene": id, "source": "baton-pulse", "status": "measured" | "degraded" | "unmeasured" | "stale",
   "rev": sha256 do TSV ou null, "at": hora ISO do retrato ou null, "age_s": int ou null,
   "reason": texto quando não está medido, "attention": n, "needs_you": n (KG-114),
   "actors": [{"id", "title", "station", "state", "class", "sentence", "attention", "next", "needs_you", "visual", "matches", "row"}]}

Quando sai «degraded» (KG-76 e achados 2 e 5 do SAC-1154):
  - o retrato está truncado: a última linha não é a `sha` com que o baton-pulse.sh fecha todo retrato;
  - o .meta existe e não é UTF-8: é ignorado, e a hora vem do mtime do retrato (lacuna declarada, nunca exceção);
  - o .meta diz rc=3, ou a linha measure/sessions do TSV diz DEGRADED.
  O «stale» vence o «degraded»: passou do stale_after, sai «stale» e o motivo da degradação segue no texto.

Códigos de saída:
  0  medido (também degradado ou stale: o JSON diz qual, e o visor põe o ponto ao vivo em âmbar)
  0  não medido quando o retrato não existe: todo ator recebe o estado "unmeasured", nunca uma cena vazia
  1  recusa: o cabeçalho do TSV não é o do contrato (o retrato mudou de forma: nunca adivinhar colunas)
  2  não mediu: uso, cena ilegível ou inválida (rode o scene_lint.py), PyYAML ausente

Só leitura: este adaptador nunca escreve (nem __pycache__), nunca roda o baton-pulse.sh e nunca usa a rede.
"""
import datetime as _dt
import copy
import hashlib
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True  # importar o vizinho não cria __pycache__: a KB promete que nada é escrito (KG-76)
import scene_lint  # noqa: E402  (mesma pasta; o -I não a põe no caminho)

# O cabeçalho de colunas é o CONTRATO do retrato (baton-pulse.sh: SNAPSHOT_HEADER). Se mudar lá, muda aqui no mesmo
# PR; a bancada (run_scene_selftests) compara os dois.
CONTRACT_HEADER = ["kind", "ref", "class", "repo", "idle_min", "queue", "source", "detail"]
# Os valores da coluna `kind` que o --tsv do baton-pulse.sh emite, e as classes da linha `session` (a tupla CLASSES de
# lá). O lint de cena usa os dois para recusar um binding que nunca casaria; a bancada (caso v3) os compara com o
# baton-pulse.sh. As classes dos outros kinds são abertas (o `pr` sai CI_<estado do CI>): só a `session` é conferida.
SNAPSHOT_KINDS = ("dispatch", "drain", "offload", "escalate", "session", "orphan_queue", "pr", "thread", "agent", "piece",
                  "hygiene", "cycle", "signal", "alarm", "maestro", "load", "cpu", "proc_orphan", "tmp_acc", "config_dirs",
                  "backlog", "agent_slots", "offer", "stale_beacons", "change", "gap", "warn", "measure", "sha")
SESSION_CLASSES = ("ACTIVE", "IDLE_WITH_QUEUE", "IDLE_WITH_BACKLOG", "IDLE_NO_QUEUE", "PARKED", "UNREACHABLE", "PARK_UNMEASURED")
# colunas opcionais depois das oito do contrato (SAC-1513): o retrato de outra máquina diz o host. O baton-pulse.sh de
# hoje não as escreve; o cabeçalho com elas é aceito, qualquer outro segue recusado.
OPTIONAL_COLUMNS = ("host",)
DEFAULT_STALE_AFTER = 1500   # SAC-1528: 25 min (o pulso roda a cada 10), o teto do painel da vps-ops, para a fonte sem stale_after
ABSENT = {"sentence": "Ausente: sumiu do retrato", "visual": {"pose": "away", "color": "#5A5F66", "badge": "none"}}
META_NOT_UTF8 = object()  # sentinela: o .meta existe e não é UTF-8 (lacuna declarada, nunca exceção)
UNMEASURED = {"sentence": "Não medido: sem retrato do pulso", "visual": {"pose": "away", "color": "#9AA0A8", "badge": "none"}}


def default_tsv():
    base = os.environ.get("BATON_STATE_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state"), "onion", "baton")
    return os.path.join(base, "pulse-latest.tsv")


def read_meta(path):
    """Lê o .meta (linhas chave=valor). None se não existe ou não se lê; META_NOT_UTF8 se os bytes não são UTF-8.

    Antes do KG-76 o arquivo era aberto em modo texto e um byte fora de UTF-8 levantava UnicodeDecodeError, que não é
    OSError: o adaptador caía e o /api/state parava de responder. Agora os bytes são lidos e decodificados aqui, e a
    falha vira lacuna que o resolve() declara.
    """
    try:
        with open(path, "rb") as fh:
            raw = fh.read()
    except OSError:
        return None
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        return META_NOT_UTF8
    meta = {}
    for line in text.splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            meta[k.strip()] = v.strip()
        elif "\t" in line:
            k, v = line.split("\t", 1)
            meta[k.strip()] = v.strip()
    return meta


def _iso_mtime(path):
    st = os.stat(path)
    return _dt.datetime.fromtimestamp(st.st_mtime, _dt.timezone.utc).replace(microsecond=0).isoformat(), st.st_mtime


def human_age(seconds):
    """3 h 05 min, 20 min, 45 s: o ponto ao vivo é lido por uma pessoa, não por um parser."""
    seconds = int(seconds)
    if seconds < 60:
        return f"{seconds} s"
    minutes = seconds // 60
    if minutes < 60:
        return f"{minutes} min"
    return f"{minutes // 60} h {minutes % 60:02d} min"


def _stat_key(path):
    try:
        st = os.stat(path)
    except OSError:
        return None
    return (st.st_mtime_ns, st.st_size, st.st_ino, st.st_ctime_ns)


def _copy_loaded(loaded):
    """Cópia do resultado cacheado: as linhas (dict) são copiadas, para quem recebe não alterar o que o cache guarda."""
    out = dict(loaded)
    if out.get("rows") is not None:
        out["rows"] = [dict(r) for r in out["rows"]]
    return out


_LOAD_CACHE = {}   # tsv_path -> (chave, resultado de load_snapshot)
LOADS = 0          # quantas vezes o TSV foi de fato relido (a bancada confere que o cache poupa a leitura)


def load_snapshot(tsv_path):
    """O que se tira do TSV e do .meta, sem olhar o relógio (SAC-1528): cacheado pela chave (mtime_ns, tamanho, inode e
    ctime) dos dois arquivos, e por isso igual para as duas rotas e para todas as abas enquanto o retrato não mudar.
    Retrato escrito há menos de 2 s (pelo maior entre mtime e ctime: o utime recua o mtime, o ctime não) não entra no
    cache: o relógio do kernel tem passo de alguns ms, e uma troca de
    mesmo tamanho dentro dele passaria por igual. A idade e o stale ficam no resolve, que roda a cada chamada.
    Devolve cópia das linhas: quem recebe pode alterá-las sem sujar o cache."""
    meta_path = os.path.splitext(tsv_path)[0] + ".meta"
    key = (_stat_key(tsv_path), _stat_key(meta_path))
    hit = _LOAD_CACHE.get(tsv_path)
    if hit and hit[0] == key and key[0] is not None:
        return _copy_loaded(hit[1])
    loaded = _load_snapshot(tsv_path)
    now = _dt.datetime.now(_dt.timezone.utc).timestamp()
    if key[0] is None or any(k and now - max(k[0], k[3]) / 1e9 < 2 for k in key):
        _LOAD_CACHE.pop(tsv_path, None)
    else:
        _LOAD_CACHE[tsv_path] = (key, loaded)
    return _copy_loaded(loaded)


def _load_snapshot(tsv_path):
    global LOADS
    LOADS += 1
    out = {"status": "measured", "reason": "", "rev": None, "at": None, "mtime": None, "rows": None, "frozen_why": ""}
    raw = None
    frozen_why = ""   # SAC-1513: sessão não medida não está ausente; com motivo, a descoberta congela
    try:
        with open(tsv_path, "rb") as fh:
            raw = fh.read()
    except FileNotFoundError:
        out["status"] = "unmeasured"
        out["reason"] = "o retrato pulse-latest.tsv não existe: agende o baton-pulse --snapshot (veja a KB scene-projection)"
    except OSError as exc:  # ilegível ou sumiu entre duas rodadas: diga isso, nunca siga mostrando o último estado bom
        out["status"] = "unmeasured"
        out["reason"] = f"o retrato pulse-latest.tsv não pôde ser lido ({type(exc).__name__})"
    if raw is None:
        return out
    out["rev"] = hashlib.sha256(raw).hexdigest()
    lines = raw.decode("utf-8", errors="replace").splitlines()
    header = lines[0].split("\t") if lines else []
    if header[:len(CONTRACT_HEADER)] != CONTRACT_HEADER or any(c not in OPTIONAL_COLUMNS for c in header[len(CONTRACT_HEADER):]):
        return {"refusal": f"cabeçalho do retrato fora do contrato: lido {header!r}, esperado {CONTRACT_HEADER!r}"}
    rows = [dict(zip(header, ln.split("\t"))) for ln in lines[1:] if ln.strip()]
    out["rows"] = rows
    degraded = []  # cada motivo de degradação, na ordem em que foi visto; o status sai «degraded» se houver algum
    # O baton-pulse.sh fecha o retrato com a linha `sha` e recusa publicar saída sem ela (_why «saída parcial»).
    # Retrato cuja última linha não é `sha` foi cortado no caminho: medido, mas incompleto (achado 2 do SAC-1154).
    if not rows or rows[-1].get("kind") != "sha":
        degraded.append("o retrato está truncado: falta a linha final sha, e parte das linhas pode ter se perdido")
    try:
        out["at"], mtime = _iso_mtime(tsv_path)
    except OSError:
        out["at"], mtime = None, None
    meta = read_meta(os.path.splitext(tsv_path)[0] + ".meta")
    if meta is META_NOT_UTF8:
        # lacuna declarada (KG-76): sem o .meta não há hora nem rc da rodada; a hora vem do mtime do retrato e o
        # veredito, da linha measure do próprio TSV
        meta = None
        degraded.append("o pulse-latest.meta não é UTF-8 e foi ignorado: a hora vem do arquivo do retrato")
    # O .meta e o .tsv trocam por dois rename, não um: um .meta da rodada anterior não pode emprestar a hora nem o
    # veredito ao .tsv novo. O baton-pulse.sh grava state_sha no .meta e `sha\t<estado>` como última linha do TSV;
    # quando os dois existem e diferem, o .meta é ignorado.
    tsv_sha = next((r.get("ref") for r in reversed(rows) if r.get("kind") == "sha"), None)
    if meta and meta.get("state_sha") and tsv_sha and meta["state_sha"] != tsv_sha:
        meta = None
    if meta:
        # o baton-pulse.sh escreve linhas chave=valor: at (ISO UTC, AAAA-MM-DDTHH:MM:SSZ), rc, sha, duration_s
        if meta.get("at"):
            try:
                mtime = _dt.datetime.strptime(meta["at"], "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=_dt.timezone.utc).timestamp()
                out["at"] = meta["at"]
            except ValueError:
                pass
        if str(meta.get("rc", "0")) != "0" or meta.get("degraded"):
            frozen_why = "o .meta do pulso diz rc diferente de 0 ou degraded"
        if str(meta.get("rc", "0")) == "3":
            degraded.append("o pulso gravou o retrato degradado (rc 3): parte das fontes não foi medida")
    # a linha de máquina do próprio TSV é o veredito sem corrida (a mesma que o baton-pulse.sh usa para gravar rc=3)
    measure = next((r for r in rows if r.get("kind") == "measure" and r.get("ref") == "sessions"), None)
    if measure and measure.get("class") == "DEGRADED":
        degraded.append("o pulso gravou o retrato degradado: as sessões não foram medidas")
    if not measure or measure.get("class") != "MEASURED":
        frozen_why = frozen_why or "o retrato não traz a lista de sessões medida (linha measure sessions)"
    if degraded:
        frozen_why = frozen_why or "o retrato está degradado"
        out["status"] = "degraded"
        out["reason"] = "; ".join(degraded)
    out["mtime"] = mtime
    out["frozen_why"] = frozen_why
    return out


def resolve(scene, tsv_path, now=None, memory=None):
    """`memory` (dict, do processo vivo) guarda a última vez em que cada chave descoberta apareceu (SAC-1513)."""
    now = now if now is not None else _dt.datetime.now(_dt.timezone.utc).timestamp()
    states = scene.get("states") or {}
    # a fonte é achada pelo adapter, não pelo nome: o lint aceita qualquer nome de fonte, e buscar pela chave fixa
    # deixava o stale_after de fora numa fonte renomeada (o retrato velho saía «measured»; passada isolada do KG-76)
    # Com mais de uma fonte baton-pulse vale o MENOR stale_after entre as que algum ator usa (o retrato é um só, e
    # o status também): a primeira da ordem do YAML, ou uma isca sem ator, deixava o retrato velho «measured»
    # (rodada 2 da passada isolada do KG-76). Sem ator ligado a nenhuma, vale o menor entre todas.
    srcs = scene.get("sources") or {}
    pulse = {k: v for k, v in srcs.items() if isinstance(v, dict) and v.get("adapter") == "baton-pulse"}
    used = {((a or {}).get("binding") or {}).get("source") for a in (scene.get("actors") or []) if isinstance(a, dict)}
    pool = [v.get("stale_after") for k, v in pulse.items() if k in used] or [v.get("stale_after") for v in pulse.values()]
    # SAC-1528: a fonte sem stale_after numérico ENTRA no pool como o teto padrão (não é descartada): com uma fonte em
    # 3600 e outra sem valor, vale o menor (1500), senão um retrato de 40 min saía «measured»
    pool = [x if isinstance(x, (int, float)) and not isinstance(x, bool) else DEFAULT_STALE_AFTER for x in pool]
    stale_after = min(pool) if pool else None
    result = {"scene": scene.get("id"), "source": "baton-pulse", "status": "measured", "rev": None, "at": None,
              "age_s": None, "reason": "", "stale_after": stale_after, "attention": 0, "needs_you": 0, "actors": []}

    if stale_after is None:   # SAC-1528: fonte sem stale_after não deixa retrato velho «medido»: vale o teto padrão
        stale_after = DEFAULT_STALE_AFTER
        result["stale_after"] = stale_after
    loaded = load_snapshot(tsv_path)
    if loaded.get("refusal"):
        return None, loaded["refusal"]
    rows, frozen_why = loaded["rows"], loaded["frozen_why"]
    result["status"], result["reason"], result["rev"], result["at"] = (
        loaded["status"], loaded["reason"], loaded["rev"], loaded["at"])
    if rows is not None:
        # a idade é o único dado que muda sem o arquivo mudar: nunca entra no cache
        result["age_s"] = int(max(0, now - (loaded["mtime"] if loaded["mtime"] is not None else now)))
        # O velho vence o degradado (achado 5 do SAC-1154): um retrato degradado de três horas não pode seguir
        # «degradado» para sempre, porque o que ele diz já passou. O motivo da degradação fica no texto.
        if result["status"] in ("measured", "degraded") and isinstance(stale_after, (int, float)) and result["age_s"] > stale_after:
            was = f"; e já era degradado: {result['reason']}" if result["status"] == "degraded" else ""
            result["status"] = "stale"
            result["reason"] = f"o retrato tem {human_age(result['age_s'])}, acima do limite de {human_age(stale_after)} da fonte{was}"

    seen_at = _iso_to_ts(result["at"]) if result["at"] else now
    gen_rooms, gen_stations, gen_actors = discover(scene, rows, memory, seen_at, frozen=bool(frozen_why))
    if isinstance(scene.get("discover"), dict):   # cena sem discover sai igual a antes (SAC-1513)
        result["discovered"] = {"rooms": gen_rooms, "stations": gen_stations, "actors": len(gen_actors),
                                "frozen": bool(frozen_why), "frozen_reason": frozen_why}
    for actor in list(scene.get("actors") or []) + gen_actors:
        b = actor.get("binding") or {}
        entry = {"id": actor.get("id"), "title": actor.get("title"), "station": actor.get("station"),
                 "class": None, "matches": 0, "row": None}
        if actor.get("discovered"):
            entry["discovered"] = True
        if rows is None:
            st_id, st = "unmeasured", UNMEASURED
        else:
            hits = [r for r in rows if r.get("kind") == b.get("kind")
                    and all(r.get(k) == v for k, v in (b.get("match") or {}).items())]
            entry["matches"] = len(hits)
            if hits:
                row = hits[0]
                entry["class"] = row.get("class")
                # a linha dispatch traz o título do card no detail, e o título pode ter nome de cliente: não sai (KG-130)
                entry["row"] = {"ref": row.get("ref"), "idle_min": row.get("idle_min"), "queue": row.get("queue"),
                                "detail": None if row.get("kind") == "dispatch" else row.get("detail")}
                st_id = (b.get("map") or {}).get(row.get("class"), scene.get("default_state"))
            elif actor.get("last_class"):   # descoberta congelada: fica o último estado conhecido, nunca absent
                entry["class"], entry["frozen"] = actor["last_class"], True
                st_id = (b.get("map") or {}).get(actor["last_class"], scene.get("default_state"))
            else:
                st_id = "absent"
                if actor.get("discovered") and actor.get("last_seen") is not None:
                    entry["last_seen_at"] = _ts_to_iso(actor["last_seen"])
            st = states.get(st_id) or (ABSENT if actor.get("discovered") else
                                       {"sentence": "Sem linha no retrato para este ator",
                                        "visual": {"pose": "away", "color": "#5A5F66", "badge": "none"}})
        nxt = st.get("next") if isinstance(st.get("next"), dict) else None
        # needsYou nasce do dado (next.who == you), nunca do visor: 2D e 3D só leem este campo (KG-114)
        entry.update({"state": st_id, "sentence": st.get("sentence", ""), "attention": bool(st.get("attention")),
                      "next": nxt, "needs_you": bool(nxt and nxt.get("who") == "you"), "visual": st.get("visual") or {}})
        result["attention"] += 1 if entry["attention"] else 0
        result["needs_you"] += 1 if entry["needs_you"] else 0
        result["actors"].append(entry)
    result["cards"], result["cards_unnamed"], result["cards_over"] = offers(scene, rows, set(pulse))
    # o retrato só traz ofertas quando o baton-pulse roda com --self (ou CLAUDE_CODE_SESSION_ID), e o TSV não diz se rodou:
    # sem nenhuma linha dispatch, as ofertas NÃO estão medidas (o hub vazio diria um zero que ninguém mediu)
    result["cards_measured"] = bool(rows) and any(r.get("kind") == "dispatch" for r in rows)
    return result, None


def _iso_to_ts(iso):
    try:
        return _dt.datetime.fromisoformat(iso.replace("Z", "+00:00")).timestamp()
    except (ValueError, AttributeError):
        return _dt.datetime.now(_dt.timezone.utc).timestamp()


def _ts_to_iso(ts):
    return _dt.datetime.fromtimestamp(ts, _dt.timezone.utc).replace(microsecond=0).isoformat()


def _slug(text):
    return re.sub(r"[^a-z0-9]+", "-", (text or "").lower()).strip("-")


def discover(scene, rows, memory, seen_at, frozen=False):
    """Estações e atores gerados do retrato (SAC-1513) -> (salas novas, estações novas, atores).

    Cada linha do kind do discover cuja chave nenhum ator manual casa (match[key] igual, binding kind igual) vira um ator
    `Sessão <chave>` numa estação de id igual ao slug da chave. Com `memory`, a chave que sumiu do retrato segue como
    ator (o resolve a põe em `absent` com last_seen_at) até passar `absent_after` segundos do último retrato que a tinha.
    Com `frozen` (retrato degradado, rc do .meta diferente de 0, sem a linha measure sessions MEASURED), ninguém vira
    absent nem expira: quem não está no retrato fica com a última classe conhecida (`last_class`).
    """
    d = scene.get("discover")
    if not isinstance(d, dict):
        return [], [], []
    key, kind = d.get("key", "repo"), d.get("kind", "session")
    manual = {((a.get("binding") or {}).get("match") or {}).get(key) for a in scene.get("actors") or []
              if isinstance(a, dict) and (a.get("binding") or {}).get("kind") == kind}
    present = {}
    for r in rows or []:
        v = r.get(key) or ""
        if r.get("kind") == kind and v and v not in manual and v not in present:
            present[v] = (r.get("host") or "", r.get("class"))
    if memory is None:
        known = {v: {"last_seen": None, "host": h} for v, (h, _) in present.items()}
    else:
        if rows is not None:
            for v, (h, c) in present.items():
                memory[v] = {"last_seen": seen_at, "host": h, "class": c}
            if not frozen:
                for v in [v for v, m in memory.items() if v not in present and seen_at - m["last_seen"] > d.get("absent_after", 0)]:
                    del memory[v]
        known = memory
    rooms = [r for r in scene.get("rooms") or [] if isinstance(r, dict)]
    room_ids = {r.get("id") for r in rooms}
    taken = {f"{r.get('id')}/{s.get('id')}" for r in rooms for s in r.get("stations") or [] if isinstance(s, dict)}
    actor_ids = {a.get("id") for a in scene.get("actors") or [] if isinstance(a, dict)}
    cycle = d.get("prop_cycle") or ([d["prop"]] if d.get("prop") else [])
    gen_rooms, gen_stations, gen_actors = [], [], []
    gen_sids = set()   # slugs que colidem (foo_bar, foo-bar, foo.bar) ganham sufixo: id de estação e de ator único
    for i, v in enumerate(sorted(known)):
        sid, host = _slug(v), known[v].get("host") or ""
        if not sid:
            continue
        base, n = sid, 2
        while sid in gen_sids:
            sid, n = f"{base}-{n}", n + 1
        gen_sids.add(sid)
        rid = d.get("room_default")
        if d.get("room_by") == "host" and _slug(host):
            rid = _slug(host) if _slug(host) in room_ids else f"host-{_slug(host)}"
            if rid not in room_ids:
                room_ids.add(rid)
                gen_rooms.append({"id": rid, "title": host, "stations": []})
        if f"{rid}/{sid}" not in taken:   # estação de mesmo id já declarada na sala: o ator gerado a ocupa
            taken.add(f"{rid}/{sid}")
            stn = {"room": rid, "id": sid, "title": v}
            if cycle:
                stn["prop"] = cycle[i % len(cycle)]
            gen_stations.append(stn)
        aid, n = (sid if sid not in actor_ids else f"discovered-{sid}"), 2
        while aid in actor_ids and aid != sid:
            aid, n = f"discovered-{sid}-{n}", n + 1
        actor_ids.add(aid)
        gen_actors.append({"id": aid, "title": f"Sessão {v}", "station": f"{rid}/{sid}", "discovered": True,
                           "last_seen": known[v].get("last_seen"),
                           "last_class": known[v].get("class") if frozen and v not in present else None,
                           "binding": {"source": d.get("source"), "kind": kind, "match": {key: v}, "map": d.get("map") or {}}})
    return gen_rooms, gen_stations, gen_actors


def effective_scene(scene, result):
    """A cena com as salas, estações e atores gerados pelo discover de um resolve (o que o visor desenha). Os atores
    gerados levam o map do discover no binding (o tour tira dele as classes permitidas) e o match vazio (não sai)."""
    disc = (result or {}).get("discovered") or {}
    gen = [a for a in (result or {}).get("actors") or [] if a.get("discovered")]
    if not (disc.get("rooms") or disc.get("stations") or gen):
        return scene
    d = scene.get("discover") or {}
    eff = copy.deepcopy(scene)
    eff["rooms"] = list(eff.get("rooms") or []) + copy.deepcopy(disc.get("rooms") or [])
    by_id = {r.get("id"): r for r in eff["rooms"]}
    for s in disc.get("stations") or []:
        by_id[s["room"]].setdefault("stations", []).append({k: v for k, v in s.items() if k != "room"})
    eff["actors"] = list(eff.get("actors") or []) + [
        {"id": a["id"], "title": a["title"], "station": a["station"],
         "binding": {"source": d.get("source"), "kind": d.get("kind", "session"), "match": {}, "map": dict(d.get("map") or {})}}
        for a in gen]
    return eff


# KG-130: as linhas `dispatch` do retrato são OFERTAS de card a uma sessão (o baton-pulse as escreve como DESPACHAR), não
# atendimento. Cada uma vira {id, to}. A coluna repo da linha dispatch é o stag do baton-pulse.sh, `nome·sid8` (o def
# stag de lá); o `to` é o ator (binding kind session, numa fonte cujo adapter é baton-pulse, achada como no resolve:
# o nome da fonte é livre) cujo match casa a linha session ÚNICA daquele
# sid. Nome repetido entre sessões não confunde, e sid ambíguo ou ausente dá None.
# Só o id do card sai, e só se tiver forma de id (PREFIXO-123): o título pode carregar nome de cliente (REGRA 36), e o
# visor pode ser servido por túnel. A linha com outra forma no ref não vira card; fica contada em cards_unnamed.
# LIMITE: as linhas ESCALATE_* e o despacho de fato (o card aceito pela sessão) não entram nesta fatia. O retrato agendado
# (--snapshot sem --self) não traz dispatch: aí cards_measured é falso e o visor diz «ofertas não medidas».
CARD_ID_RE = re.compile(r"[A-Z][A-Z0-9]{0,9}-[0-9]{1,6}")
CARDS_MAX = 64   # teto do que o adaptador entrega; o visor mostra menos (SceneCore.cardsView) e diz o resto


def _stag_sid8(repo):
    _, sep, sid8 = (repo or "").rpartition("·")
    return sid8 if sep and len(sid8) == 8 else None


def offers(scene, rows, pulse_sources=("baton-pulse",)):
    cards, unnamed, over, seen = [], 0, 0, set()
    sessions = [r for r in rows or [] if r.get("kind") == "session"]
    for r in rows or []:
        if r.get("kind") != "dispatch":
            continue
        ref = r.get("ref") or ""
        if not CARD_ID_RE.fullmatch(ref):
            unnamed += 1
            continue
        if ref in seen:
            continue
        seen.add(ref)
        if len(cards) >= CARDS_MAX:
            over += 1   # o excedente não some: o visor o soma ao «+N fora da cena»
            continue
        sid8 = _stag_sid8(r.get("repo"))
        hits = [x for x in sessions if sid8 and (x.get("ref") or "").startswith(sid8)]
        srow = hits[0] if len(hits) == 1 else None
        to = None
        for actor in (scene.get("actors") or []) if srow else []:
            b = actor.get("binding") or {}
            match = b.get("match") or {}
            if b.get("kind") == "session" and b.get("source") in pulse_sources and match \
                    and all(srow.get(k) == v for k, v in match.items()):
                to = actor.get("id")
                break
        cards.append({"id": ref, "to": to})
    return cards, unnamed, over


def main(argv):
    args, tsv = [], None
    it = iter(argv)
    for a in it:
        if a == "--tsv":
            tsv = next(it, None)
        else:
            args.append(a)
    if len(args) != 1 or (tsv is None and "--tsv" in argv):
        print("usage: adapter_baton_pulse.py <scene.yaml> [--tsv <pulse-latest.tsv>]", file=sys.stderr)
        return 2
    try:
        scene = scene_lint.load_yaml(args[0])
        with open(scene_lint.SCHEMA_PATH, encoding="utf-8") as fh:
            schema = json.load(fh)
    except Exception as exc:
        print(f"baton-pulse adapter: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    try:
        defects = scene_lint.lint(scene, schema)
    except Exception as exc:
        print(f"baton-pulse adapter: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    if defects:
        print(f"baton-pulse adapter: NOT MEASURED: the scene has {len(defects)} defect(s); run scene_lint.py", file=sys.stderr)
        return 2
    result, refusal = resolve(scene, tsv or default_tsv())
    if refusal:
        print(f"baton-pulse adapter: REFUSED: {refusal}", file=sys.stderr)
        return 1
    print(json.dumps(result, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
