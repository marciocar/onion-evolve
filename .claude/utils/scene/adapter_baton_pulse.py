#!/usr/bin/env python3
"""adapter_baton_pulse.py: lê o retrato do baton-pulse e resolve uma scene.v1 em estados de ator (SAC-1154).

Uso:
  python3 -I adapter_baton_pulse.py <cena.yaml> [--tsv <pulse-latest.tsv>]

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


def resolve(scene, tsv_path, now=None):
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
    pool = [x for x in pool if isinstance(x, (int, float)) and not isinstance(x, bool)]
    stale_after = min(pool) if pool else None
    result = {"scene": scene.get("id"), "source": "baton-pulse", "status": "measured", "rev": None, "at": None,
              "age_s": None, "reason": "", "stale_after": stale_after, "attention": 0, "needs_you": 0, "actors": []}

    rows, raw = None, None
    try:
        with open(tsv_path, "rb") as fh:
            raw = fh.read()
    except FileNotFoundError:
        result["status"] = "unmeasured"
        result["reason"] = "o retrato pulse-latest.tsv não existe: agende o baton-pulse --snapshot (veja a KB scene-projection)"
    except OSError as exc:  # ilegível ou sumiu entre duas rodadas: diga isso, nunca siga mostrando o último estado bom
        result["status"] = "unmeasured"
        result["reason"] = f"o retrato pulse-latest.tsv não pôde ser lido ({type(exc).__name__})"
    if raw is not None:
        result["rev"] = hashlib.sha256(raw).hexdigest()
        lines = raw.decode("utf-8", errors="replace").splitlines()
        header = lines[0].split("\t") if lines else []
        if header != CONTRACT_HEADER:
            return None, f"cabeçalho do retrato fora do contrato: lido {header!r}, esperado {CONTRACT_HEADER!r}"
        rows = [dict(zip(CONTRACT_HEADER, ln.split("\t"))) for ln in lines[1:] if ln.strip()]
        degraded = []  # cada motivo de degradação, na ordem em que foi visto; o status sai «degraded» se houver algum
        # O baton-pulse.sh fecha o retrato com a linha `sha` e recusa publicar saída sem ela (_why «saída parcial»).
        # Retrato cuja última linha não é `sha` foi cortado no caminho: medido, mas incompleto (achado 2 do SAC-1154).
        if not rows or rows[-1].get("kind") != "sha":
            degraded.append("o retrato está truncado: falta a linha final sha, e parte das linhas pode ter se perdido")
        try:
            result["at"], mtime = _iso_mtime(tsv_path)
        except OSError:
            result["at"], mtime = None, now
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
                    result["at"] = meta["at"]
                except ValueError:
                    pass
            if str(meta.get("rc", "0")) == "3":
                degraded.append("o pulso gravou o retrato degradado (rc 3): parte das fontes não foi medida")
        # a linha de máquina do próprio TSV é o veredito sem corrida (a mesma que o baton-pulse.sh usa para gravar rc=3)
        measure = next((r for r in rows if r.get("kind") == "measure" and r.get("ref") == "sessions"), None)
        if measure and measure.get("class") == "DEGRADED":
            degraded.append("o pulso gravou o retrato degradado: as sessões não foram medidas")
        if degraded:
            result["status"] = "degraded"
            result["reason"] = "; ".join(degraded)
        result["age_s"] = int(max(0, now - mtime))
        # O velho vence o degradado (achado 5 do SAC-1154): um retrato degradado de três horas não pode seguir
        # «degradado» para sempre, porque o que ele diz já passou. O motivo da degradação fica no texto.
        if result["status"] in ("measured", "degraded") and isinstance(stale_after, int) and result["age_s"] > stale_after:
            was = f"; e já era degradado: {result['reason']}" if result["status"] == "degraded" else ""
            result["status"] = "stale"
            result["reason"] = f"o retrato tem {human_age(result['age_s'])}, acima do limite de {human_age(stale_after)} da fonte{was}"

    for actor in scene.get("actors") or []:
        b = actor.get("binding") or {}
        entry = {"id": actor.get("id"), "title": actor.get("title"), "station": actor.get("station"),
                 "class": None, "matches": 0, "row": None}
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
            else:
                st_id = "absent"
            st = states.get(st_id) or {"sentence": "Sem linha no retrato para este ator",
                                       "visual": {"pose": "away", "color": "#5A5F66", "badge": "none"}}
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
