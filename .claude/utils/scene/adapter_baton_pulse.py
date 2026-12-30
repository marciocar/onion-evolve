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
import socket
import stat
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
                  "backlog", "agent_slots", "offer", "stale_beacons", "change", "gap", "warn", "measure", "sha",
                  "decided_stalled", "decided_scan", "refused", "epic", "self_beat", "wip", "scratch", "leftover", "tmp_entries")
SESSION_CLASSES = ("ACTIVE", "IDLE_WITH_QUEUE", "IDLE_WITH_BACKLOG", "IDLE_NO_QUEUE", "PARKED", "UNREACHABLE", "PARK_UNMEASURED")
# colunas opcionais depois das oito do contrato (SAC-1513): a máquina da sessão, que o baton-pulse.sh escreve na linha
# session (SAC-1521). O cabeçalho com ou sem elas é aceito; qualquer outro segue recusado.
OPTIONAL_COLUMNS = ("host",)
ABSENT = {"sentence": "Ausente: sumiu do retrato", "visual": {"pose": "away", "color": "#5A5F66", "badge": "none"}}
# A classe ACTIVE cobre a sessão ocupada e a que parou há menos que o limiar do pulso. Só a prova de ocupada diz que
# trabalha: o campo BUSY_NOTE, que o baton-pulse.sh escreve logo depois do nome (a bancada o tira do pulso de verdade).
BUSY_NOTE = "harness: busy"
RECENT = {"sentence": "Ativa há pouco", "visual": {"pose": "rest", "color": "#6E93A8", "badge": "none"}}
META_NOT_UTF8 = object()  # sentinela: o .meta existe e não é UTF-8 (lacuna declarada, nunca exceção)
UNMEASURED = {"sentence": "Não medido: sem retrato do pulso", "visual": {"pose": "away", "color": "#9AA0A8", "badge": "none"}}


def default_tsv():
    base = os.environ.get("BATON_STATE_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state"), "onion", "baton")
    return os.path.join(base, "pulse-latest.tsv")


# O nome da máquina vira nome de arquivo (KG-vps-451): padrão fechado, conferido aqui e no lint, sem ponto nem barra
MACHINE_RE = re.compile(r"(?=.{1,63}\Z)[a-z0-9]+(?:-[a-z0-9]+)*")


def machine_tsv(machine):
    """O retrato de outra máquina, onde o recebedor o grava; None se o nome não serve."""
    if not isinstance(machine, str) or not MACHINE_RE.fullmatch(machine):
        return None
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.path.join(base, "onion", "pulse-remote", machine + ".tsv")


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


def _iso(ts):
    return _dt.datetime.fromtimestamp(ts, _dt.timezone.utc).replace(microsecond=0).isoformat()


def _iso_mtime(path):
    st = os.stat(path)
    return _iso(st.st_mtime), st.st_mtime


REMOTE_MAX = 65536   # o recebedor limita a entrada a 16 KB; o retrato que ele escreve cabe com folga


def _read_remote(path):
    """(bytes, mtime) do retrato de outra máquina. A pasta é de um usuário menos confiável do que quem roda a cena: um
    atalho no lugar do arquivo faria a cena ler outro arquivo daqui, e um FIFO a travaria. Só arquivo comum, com teto.
    A PASTA pode ser um atalho: O_NOFOLLOW vale para a última parte do caminho."""
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC)
    try:   # numa pasta o os.open passa e o os.fdopen levanta sem fechar: confere antes e fecha sempre
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise OSError("não é arquivo comum")
        with os.fdopen(fd, "rb", closefd=False) as fh:
            raw = fh.read(REMOTE_MAX + 1)
    finally:
        os.close(fd)
    if len(raw) > REMOTE_MAX:
        raise OSError("grande demais")
    return raw, st.st_mtime


# Teto da fonte que não declara `stale_after` (SAC-1528): sem ele, um retrato de três horas saía «measured». São 25 min,
# o teto do painel da vps-ops, com o pulso a cada 10.
DEFAULT_STALE_AFTER = 1500


def human_age(seconds):
    """3 h 05 min, 20 min, 45 s: o ponto ao vivo é lido por uma pessoa, não por um parser."""
    seconds = int(seconds)
    if seconds < 60:
        return f"{seconds} s"
    minutes = seconds // 60
    if minutes < 60:
        return f"{minutes} min"
    return f"{minutes // 60} h {minutes % 60:02d} min"


def read_snapshot(tsv_path, stale_after, now, machine=None):
    """Lê UM retrato -> ({status, rev, at, age_s, reason, stale_after}, linhas ou None, motivo do congelamento, recusa)."""
    result = {"status": "measured", "rev": None, "at": None, "age_s": None, "reason": "", "stale_after": stale_after}
    rows, raw, remote_mtime = None, None, None
    frozen_why = ""   # SAC-1513: sessão não medida não está ausente; com motivo, a descoberta congela
    try:
        if machine:
            raw, remote_mtime = _read_remote(tsv_path)
        else:
            with open(tsv_path, "rb") as fh:
                raw = fh.read()
    except FileNotFoundError:
        result["status"] = "unmeasured"
        result["reason"] = "o retrato pulse-latest.tsv não existe: agende o baton-pulse --snapshot (veja a KB scene-projection)"
        if machine:
            result["reason"] = f"o retrato da máquina {machine} não chegou"
    except OSError as exc:  # ilegível ou sumiu entre duas rodadas: diga isso, nunca siga mostrando o último estado bom
        result["status"] = "unmeasured"
        result["reason"] = f"o retrato pulse-latest.tsv não pôde ser lido ({type(exc).__name__})"
        if machine:
            result["reason"] = f"o retrato da máquina {machine} não pôde ser lido"
    if raw is not None:
        result["rev"] = hashlib.sha256(raw).hexdigest()
        # só o \n separa linhas: splitlines() parte também em U+2028 e \x85, que o detalhe pode trazer, e a sessão sumia
        lines = raw.decode("utf-8", errors="replace").replace("\r\n", "\n").split("\n")
        header = lines[0].split("\t") if lines else []
        if header[:len(CONTRACT_HEADER)] != CONTRACT_HEADER or any(c not in OPTIONAL_COLUMNS for c in header[len(CONTRACT_HEADER):]):
            if machine:   # o que veio de fora não é repetido na tela
                return result, None, "", f"o retrato da máquina {machine} está fora do contrato"
            return result, None, "", f"cabeçalho do retrato fora do contrato: lido {header!r}, esperado {CONTRACT_HEADER!r}"
        rows = [dict(zip(header, ln.split("\t"))) for ln in lines[1:] if ln.strip()]
        degraded = []  # cada motivo de degradação, na ordem em que foi visto; o status sai «degraded» se houver algum
        # O baton-pulse.sh fecha o retrato com a linha `sha` e recusa publicar saída sem ela (_why «saída parcial»).
        # Retrato cuja última linha não é `sha` foi cortado no caminho: medido, mas incompleto (achado 2 do SAC-1154).
        if not rows or rows[-1].get("kind") != "sha":
            degraded.append("o retrato está truncado: falta a linha final sha, e parte das linhas pode ter se perdido")
        try:
            result["at"], mtime = (_iso(remote_mtime), remote_mtime) if machine else _iso_mtime(tsv_path)
        except OSError:
            result["at"], mtime = None, now
        # o recebedor não grava .meta: de outra máquina, a hora é a do arquivo
        meta = None if machine else read_meta(os.path.splitext(tsv_path)[0] + ".meta")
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
            result["status"] = "degraded"
            result["reason"] = "; ".join(degraded)
        result["age_s"] = int(max(0, now - mtime))
        # O velho vence o degradado (achado 5 do SAC-1154): um retrato degradado de três horas não pode seguir
        # «degradado» para sempre, porque o que ele diz já passou. O motivo da degradação fica no texto.
        if result["status"] in ("measured", "degraded") and result["age_s"] > stale_after:
            was = f"; e já era degradado: {result['reason']}" if result["status"] == "degraded" else ""
            result["status"] = "stale"
            result["reason"] = f"o retrato tem {human_age(result['age_s'])}, acima do limite de {human_age(stale_after)} da fonte{was}"
    return result, rows, frozen_why, None


LIVE_FRESH_S = 20   # duas leituras da lista (scene_calls.SESSIONS_TTL); a bancada compara os dois
PULSE_SPAN_S = 120   # folga da rodada do pulso, que dura dezenas de segundos
PRESENT = {"sentence": "Aberta: estado não medido", "visual": {"pose": "away", "color": "#9AA0A8", "badge": "none"}}
LOST = {"sentence": "Não medido: sem leitura recente da sessão", "visual": UNMEASURED["visual"]}
LIVE_NOTES = {"busy": BUSY_NOTE, "idle": "harness: idle", "waiting": "harness: waiting",
              "shell": "harness: shell"}   # todo scene_calls.LIVE_STATUS tem de estar aqui; a bancada compara


def _folders(row):
    """As listas de sessões em que o pulso viu a sessão: `peers` é a padrão, `peers@<pasta>` a de uma pasta declarada."""
    return {x for x in (row.get("source") or "").split("+") if x.startswith("peers")}


def _left(row, live, taken_at):
    """(quando se soube, há certeza?) de que a sessão do retrato saiu, ou None se nada o diz. A hora é None se é a lista de agora.

    Vale o que a lista confirmou enquanto o retrato não for mais novo que isso. O carimbo do retrato é o fim da rodada: na folga
    dela só há certeza da sessão que a lista já tinha mostrado; a outra pode ser nova.
    """
    folders, known = _folders(row), []
    if not folders or folders <= live["settled"]:
        return (None, True) if folders else None
    for f in folders:
        at, shown = live["proved"].get(f, (0, ()))
        ts = max(live["gone"].get(f, {}).get(row.get("ref"), (0,))[0], 0 if row.get("ref") in shown else at)
        if ts < taken_at - PULSE_SPAN_S or not ts:
            return None
        known.append((ts, ts >= taken_at or row.get("ref") in live["gone"].get(f, {})))
    return min(ts for ts, _ in known), all(sure for _, sure in known)


def _declared(name):
    """As linhas de um arquivo da pasta de estado do pulso, pela regra do `read_tsv` dele: [] se falta, None se existe e não se lê."""
    path = os.path.join(os.path.dirname(default_tsv()), name)
    if not os.path.lexists(path):
        return []
    try:
        if not os.path.isfile(path):   # um fifo prenderia o pedido
            return None
        with open(path, "rb") as fh:
            raw = fh.read(65537)
        if len(raw) > 65536:   # lida a cada pedido: o teto é o das outras listas
            return None
        lines = raw.decode("utf-8").replace("\r\n", "\n").split("\n")
        return [ln.split("\t") for ln in lines if ln.strip() and not ln.startswith("#")]
    except (OSError, UnicodeDecodeError):
        return None


def _until(text):
    """O prazo de uma parada em segundos; None se é até nova ordem, ou se não se lê: nos dois a parada vale."""
    m = re.fullmatch(r"(\d{4}-\d{2}-\d{2})(?:[T ](\d{2}:\d{2}(?::\d{2})?))?Z?", text, re.ASCII)
    try:
        return int(text) if re.fullmatch(r"[0-9]+", text) else _dt.datetime.fromisoformat(f"{m[1]}T{m[2] or '00:00'}+00:00").timestamp() if m else None
    except ValueError:
        return None


def halted_by_order(now):
    """Função (sessão da lista viva) -> parada por ordem? None se o parked.tsv existe e não se lê (SAC-1670).

    É o `parked_of` do baton-pulse.sh: a primeira linha que casa o id, o nome ou um rótulo decide. Sem rótulo no owners.tsv,
    valem o nome e a pasta, com e sem `onion-`, e `core` no checkout da fonte.
    """
    rows, owners = _declared("parked.tsv"), {r[0]: r[1] for r in _declared("owners.tsv") or [] if len(r) >= 2}

    def halted(s):
        if rows is None:
            return None
        keys = {s["ref"]}
        for name, cwd, core in s.get("who") or ():
            said = next((owners[k] for k in (s["ref"], name, cwd) if k and k in owners), None)
            own = {name, os.path.basename(cwd)}
            keys |= {name, said} if said is not None else own | {x[6:] for x in own if x.startswith("onion-")} | ({"core"} if core else set())
        line = next((r for r in rows if r[0] and r[0] in keys), None)
        ends = _until(line[2].strip()) if line and len(line) > 2 else None
        return line is not None and (ends is None or ends > now)
    return halted


def overlay(rows, live, seats, taken_at, now, source=None):
    """(linhas, {repo de quem saiu: (quando se soube, há quanto tempo), ou None se é a lista de agora}): as do retrato DESTA máquina, tirado em `taken_at`, com o estado da lista viva (KG-vps-746).

    Listada e ocupada, trabalha; listada e parada, ociosa. A que o retrato tirou de uma lista só sai daqui com duas leituras
    seguidas dessa lista sem ela (`settled`), e não volta por um retrato mais velho que essa saída (`_left`). A nova entra só se o repo dela já tem posto (`seats`), e sem estado claro entra
    como presente, para o posto não sair ausente. A parada por ordem fica como está, e vale para o id novo e ocioso do mesmo
    repo; a que o parked.tsv nomeia sai parada sem esperar o retrato (`halted_by_order`). Ficam como no retrato a que veio de uma pasta sem leitura boa ou vazia, a que só o farol conhece, a de outra máquina
    e a que a lista mostra sem estado claro. Mas a que a lista já mostrou com estado depois do retrato, e deixou de mostrar sem se
    saber se saiu (`lost`), sai «não medido»: o retrato diria um estado mais velho que o já visto.
    """
    halted = halted_by_order(now)
    lost = {ref: x for ref, x in live["lost"].items() if x["ts"] >= taken_at - PULSE_SPAN_S}
    unseen = lambda r, x: dict(r, **{"class": "", "idle_min": "", "detail": r.get("repo") or "", "_lost": ago(x["ts"])})
    listed, out, parked, gone = {s["ref"]: s for s in live["rows"]}, [], set(), {}
    ago = lambda ts: (ts, max(0, int(now - ts)))
    for r in rows:
        if r.get("kind") != "session" or r.get("host") not in (None, "", this_host()):
            out.append(r)
            continue
        s = listed.pop(r.get("ref"), None)
        if (r.get("class") or "").startswith("PARK"):
            parked.add(r.get("repo"))
            out.append(r)
        elif r.get("ref") in lost and _folders(r):
            out.append(unseen(r, lost[r["ref"]]))
        elif s is None:
            left = _left(r, live, taken_at)
            if left is None:
                out.append(r)
            elif left[1]:
                gone[r.get("repo")] = left[0] and ago(left[0])
            else:
                out.append(unseen(r, {"ts": left[0]}))
        elif s["status"] is None:
            stop = halted(s)   # sem saber da parada, só a que o retrato já dava fora do ar fica como está, como no pulso
            out.append(r if stop is False or (stop is None and r.get("class") == "UNREACHABLE") else _with_status(r, s, taken_at, halted))
        else:
            out.append(_with_status(r, s, taken_at, halted))
    known = {r.get("ref") for r in rows}
    for ref, s in [*listed.items(), *((k, dict(x, status=None)) for k, x in lost.items() if k not in listed and k not in known)]:
        if s["repo"] not in seats or (s["repo"] in parked and s["status"] != "busy"):
            continue
        new = {"kind": "session", "ref": ref, "class": "", "repo": s["repo"], "idle_min": "", "queue": "0", "source": "live",
               "detail": s["repo"], "host": this_host()}   # sem o nome da sessão: o retrato é que decide se ele aparece
        new = new if source is None else dict(new, _source=source)
        out.append(unseen(new, lost[ref]) if ref in lost else _with_status(new, s, taken_at, halted))
    for ts, repo in sorted(x for ids in live["gone"].values() for x in ids.values()):   # a que o retrato nem traz
        if ts >= taken_at - PULSE_SPAN_S and gone.get(repo, (0,)) is not None:
            gone[repo] = ago(max(ts, gone.get(repo, (0,))[0]))
    return out, gone


def _with_status(row, s, taken_at, halted):
    """A linha com o estado da lista. O que o retrato dizia do estado anterior sai: «ociosa há» e «espera o maestro».

    A que não trabalha e o parked.tsv nomeia sai parada. Sem saber se ela está parada, ou sem estado claro, sai como presente:
    nunca «sem trabalho»."""
    cls, parts, status = row.get("class") or "", (row.get("detail") or "").split(" · "), s["status"]
    stop = status != "busy" and halted(s)
    if stop or stop is None or status is None:
        return dict(row, **{"class": "PARKED" if stop else "", "idle_min": "", "detail": parts[0], "_live": s["ts"], "_unclear": not stop})
    # o pulso mede no começo da rodada e carimba no fim: a folga cobre a sessão vista ocupada no meio dela
    # e «ociosa há» só vale se a lista acompanhou a sessão sem buraco desde o retrato: num buraco ela pode ter trabalhado
    watched = s["since"] is not None and s["since"] <= taken_at - PULSE_SPAN_S
    rested = cls.startswith("IDLE_") and status != "busy" and watched and (s["busy_ts"] or 0) < taken_at - PULSE_SPAN_S
    if status == "busy":
        cls = "ACTIVE"
    elif not cls.startswith("IDLE_"):
        backlog = next((p[len("backlog: "):] for p in parts if p.startswith("backlog: ")), "—").strip()
        cls = "IDLE_WITH_QUEUE" if (row.get("queue") or "0") not in ("", "0") else "IDLE_WITH_BACKLOG" if backlog not in ("", "—") else "IDLE_NO_QUEUE"
    parts[1:2] = [LIVE_NOTES[status]]
    if status != "waiting":
        parts = [p for p in parts if p != "espera o maestro"]
    return dict(row, **{"class": cls, "idle_min": row.get("idle_min") if rested else "", "detail": " · ".join(parts), "_live": s["ts"]})


LIVE_USED = ("measured", "degraded")


def _which(label):   # o caminho da pasta não sai
    return "a lista padrão de sessões" if label == "peers" else "a lista de uma pasta de config declarada"


def _live_ready(live, rows, frozen, now):
    """A lista viva como vale agora: `measured` se ela se leu inteira há até LIVE_FRESH_S, `degraded` se falta uma pasta.

    O retrato que acaba de chegar não a derruba: o pulso lê as sessões no começo da rodada e carimba no fim, dezenas de
    segundos depois. Voltar a ele por instantes fazia o posto piscar a cada retrato.
    """
    out = {k: live[k] for k in ("status", "at", "age_s", "reason")}
    if out["status"] == "measured":
        if rows is None or frozen:
            out.update(status="unmeasured", reason="o retrato não mediu as sessões: a lista viva não o corrige")
        elif now - live["ts"] > LIVE_FRESH_S:
            out.update(status="unmeasured", reason="a lista viva venceu: vale o retrato")
        else:   # a pasta sem leitura boa, ou vazia onde o retrato tem sessão, só tira da lista viva as sessões dela
            here = set().union(*(_folders(r) for r in rows if r.get("kind") == "session" and r.get("host") in (None, "", this_host())))
            why = [f"{_which(x)} não pôde ser lida" for x in sorted(live["blind"])] + [f"{_which(x)} veio vazia" for x in sorted(live["empty"] & here)]
            if why:
                out.update(status="degraded", reason="; ".join(dict.fromkeys(why)) + ": as sessões dela seguem o retrato, ou saem não medidas se a lista já as viu depois dele")
    return out


def _only_lost(live):
    """A lista que não vale: dela só fica quais sessões ela já viu."""
    return dict(live, rows=[], settled=set())


def _live_seats(scene, rows, memory, source=None):
    """Os repos com posto nesta máquina: os dos atores declarados, os que o retrato trouxe, os que o discover já viu e os que
    a cena nomeia em `discover.functions`: sem estes, quem abrisse depois do retrato só entrava no seguinte (SAC-1670)."""
    me, seats = this_host(), set()
    for a in scene.get("actors") or []:
        b = a.get("binding") or {}
        m = b.get("match") or {}
        if b.get("kind") == "session" and source in (None, b.get("source")) and m.get("host") in (None, "", me):
            seats.add(m.get("repo"))
    if isinstance(scene.get("discover"), dict) and (source is None or source in _disc_sources(scene["discover"])):
        seats |= {r.get("repo") for r in rows if r.get("kind") == "session" and r.get("host") in (None, "", me)}
        seats |= {name for name, host in memory or {} if host == ""}
        if scene["discover"].get("key", "repo") == "repo":
            seats |= set(scene["discover"].get("functions") or {})
    return seats - {None, ""}


def _remember(scene, rows, memory, seen_at, per=None):
    """Guarda na memória do discover quem o retrato trouxe: a sessão que a lista tirou sai «ausente», e não some da cena."""
    if memory is not None:
        first = {}
        discover(scene, rows, first, seen_at, per=per)
        for k, v in first.items():
            memory.setdefault(k, v)


def _sign_live(result):
    """A revisão passa a cobrir o estado de cada ator e a fonte dele, sem a idade (que mudaria a cada leitura)."""
    sig = [result["live"]["status"], result["live"]["reason"],
           [[a["id"], a["station"], a["state"], a["class"], a["matches"], a.get("sessions"), a["state_from"]["source"], a["row"]] for a in result["actors"]]]
    result["rev"] = hashlib.sha256(f"{result['rev']}|{json.dumps(sig)}".encode("utf-8")).hexdigest()


def resolve(scene, tsv_path, now=None, memory=None, live=None, notes=None):
    """`memory` (dict, do processo vivo) guarda a última vez em que cada chave descoberta apareceu (SAC-1513).

    `live` é a leitura da lista viva de sessões (scene_calls.LiveStates): corrige o estado das sessões desta máquina, e cada
    ator passa a dizer em `state_from` de onde o estado dele veio e com que idade. Sem `live`, nada disso existe na saída.
    Em `notes` (uma lista de quem chama) entra, por retrato, (máquina, estado, motivo de não trazer as sessões medidas): o estado
    sozinho não o diz, e um campo novo na saída mudaria o /api/state.
    """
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
    # a fonte sem número ENTRA como o teto padrão, não é descartada: ao lado de uma em 3600, um retrato de 40 min saía
    # «measured» (SAC-1528)
    pool = [x if isinstance(x, (int, float)) and not isinstance(x, bool) else DEFAULT_STALE_AFTER for x in pool]
    stale_after = min(pool) if pool else DEFAULT_STALE_AFTER
    result = {"scene": scene.get("id"), "source": "baton-pulse", "status": "measured", "rev": None, "at": None,
              "age_s": None, "reason": "", "stale_after": stale_after, "attention": 0, "needs_you": 0, "actors": []}

    if any(v.get("machine") is not None for v in pulse.values()):
        return _resolve_sources(scene, pulse, tsv_path, now, memory, result, live, notes)
    snap, rows, frozen_why, refusal = read_snapshot(tsv_path, stale_after, now)
    if notes is not None:
        notes.append((None, "refused" if refusal else snap["status"], frozen_why))
    if refusal:
        return None, refusal
    result.update(snap)

    seen_at = _iso_to_ts(result["at"]) if result["at"] else now
    gone = {}
    if live is not None:
        result["live"] = _live_ready(live, rows, frozen_why, now)
        used = result["live"]["status"] in LIVE_USED
        if rows is not None and not frozen_why:
            _remember(scene, rows, memory, seen_at)
            rows, gone = overlay(rows, live if used else _only_lost(live), _live_seats(scene, rows, memory), seen_at, now)
            seen_at = live["ts"] if used else seen_at
    gen_rooms, gen_stations, gen_actors = discover(scene, rows, memory, seen_at, frozen=bool(frozen_why))
    if isinstance(scene.get("discover"), dict):   # cena sem discover sai igual a antes (SAC-1513)
        result["discovered"] = {"rooms": gen_rooms, "stations": gen_stations, "actors": len(gen_actors),
                                "frozen": bool(frozen_why), "frozen_reason": frozen_why}
    _resolve_actors(scene, states, pulse, rows, gen_actors, result, sessions_measured=not frozen_why, gone=gone, whole=bool(live and live["whole"]))
    if live is not None:
        _sign_live(result)
    return result, None


# do melhor ao pior: o topo da resposta com mais de uma fonte é o pior delas (transição, até o visor ler `sources`)
CLOCK_SKEW_S = 120   # hora adiantada até aqui é folga de relógio (idade 0); acima, a fonte sai degradada
STATUS_ORDER = ("measured", "degraded", "stale", "unmeasured", "refused")


def _resolve_sources(scene, pulse, tsv_path, now, memory, result, live=None, notes=None):
    """Um retrato por máquina (KG-vps-451): cada fonte com o próprio arquivo, estado, idade e prazo. As linhas se juntam só
    na memória, marcadas com a fonte (`_source`), e cada ator casa apenas com as da dele: a VPS parada envelhece a sala
    dela, e só ela. Retrato recusado também não derruba as outras."""
    room_ids = {r.get("id") for r in scene.get("rooms") or [] if isinstance(r, dict)}
    rows, sources, per, before, seen_before, gone = [], {}, {}, [], None, {}
    if live is not None:   # numa cena só de outras máquinas a lista daqui não vale para ninguém
        result["live"] = {"status": "unmeasured", "at": None, "age_s": None, "reason": "a cena não tem sessão desta máquina"}
    machines, me = {src.get("machine") for src in pulse.values()} - {None}, this_host()
    for sid, src in pulse.items():
        machine, limit = src.get("machine"), src.get("stale_after")
        if not isinstance(limit, (int, float)) or isinstance(limit, bool):
            limit = DEFAULT_STALE_AFTER
        path = tsv_path if machine is None else machine_tsv(machine)
        if path is None:
            snap, got, frozen, refusal = {"rev": None, "at": None, "age_s": None, "stale_after": limit}, None, "", "nome de máquina inválido"
        else:
            try:
                snap, got, frozen, refusal = read_snapshot(path, limit, now, machine)
            except Exception as exc:   # um campo torto de uma fonte não apaga as outras
                snap = {"rev": None, "at": None, "age_s": None, "stale_after": limit}
                got, frozen, refusal = None, "", f"a leitura do retrato falhou ({type(exc).__name__})"
        ahead = False
        if refusal:
            snap.update(status="refused", reason=refusal)
        elif snap["at"] and _iso_to_ts(snap["at"]) - now > CLOCK_SKEW_S:   # o futuro não é dado fresco
            snap.update(status="degraded", age_s=None, reason="; ".join(x for x in (snap["reason"], "relógio adiantado") if x))
            frozen, ahead = frozen or "relógio adiantado", True   # hora desconhecida: nenhum posto dela diz que trabalha
        if notes is not None:
            notes.append((machine, snap["status"], frozen))
        if machine is not None:   # a máquina de uma fonte é a declarada, não a que o retrato diz
            got = got and [dict(r, host=machine) for r in got]
        else:   # farol de outra máquina visto daqui: quem fala dela é o retrato dela
            got = got and [r for r in got if r.get("kind") != "session" or r.get("host") == me or _slug(r.get("host")) not in machines]
        others = next((r.get("queue") for r in got or [] if r.get("kind") == "gap" and r.get("ref") == "other-sessions"), "")
        sources[sid] = {"title": src.get("title"), "machine": machine, "room": machine if machine in room_ids else None, **snap,
                        # sem medida, None: zero afirmaria «nenhuma outra sessão»
                        "others": None if got is None or frozen else int(others) if re.fullmatch(r"[0-9]{1,6}", others or "") else 0}
        per[sid] = {"measured": got is not None and not ahead, "frozen": got is None or bool(frozen), "machine": machine,
                    "seen_at": min(now, _iso_to_ts(snap["at"])) if snap["at"] else now}
        got = got and [dict(r, _source=sid) for r in got]
        if live is not None and machine is None:   # a lista é desta máquina: a sala da outra segue o retrato dela
            result["live"] = _live_ready(live, got if per[sid]["measured"] else None, frozen, now)
            used, taken_at = result["live"]["status"] in LIVE_USED, per[sid]["seen_at"]
            if got is not None and per[sid]["measured"] and not frozen:
                before.extend(got)
                seen_before = dict(per[sid])
                per[sid]["seen_at"] = min(now, live["ts"]) if used else taken_at
                got, gone = overlay(got, live if used else _only_lost(live), _live_seats(scene, got, memory, sid), taken_at, now, sid)
        rows += got or []
    worst = max(sources, key=lambda k: (STATUS_ORDER.index(sources[k]["status"]), sources[k]["age_s"] or 0))
    top = sources[worst]
    result.update({k: top[k] for k in ("status", "at", "age_s", "stale_after")})
    # uma fonte recusada não apaga a tela das outras: o topo só diz refused quando todas foram
    if top["status"] == "refused" and any(v["status"] != "refused" for v in sources.values()):
        result["status"] = "unmeasured"
    result["reason"] = "; ".join(f"{k}: {v['reason']}" for k, v in sources.items() if v["reason"])
    # a rev cobre o estado de CADA fonte: a passagem de fresco a velho, sem dado novo, também redesenha; e a hora da fonte
    # que não está medida, porque a tela a escreve («sem sinal desde 12:00»)
    sig = [[k, v["rev"], v["status"], None if v["status"] == "measured" else v["at"]] for k, v in sources.items()]
    result["sources"] = {k: {f: x for f, x in v.items() if f != "rev"} for k, v in sources.items()}
    if before:
        _remember(scene, before, memory, now, per={**per, before[0]["_source"]: seen_before})
    gen_rooms, gen_stations, gen_actors = discover(scene, rows, memory, now, per=per)
    if isinstance(scene.get("discover"), dict):
        asked = [k for k in _disc_sources(scene["discover"]) if k in per]
        why = "; ".join(k for k in asked if per[k]["frozen"])
        result["discovered"] = {"rooms": gen_rooms, "stations": gen_stations, "actors": len(gen_actors),
                                "frozen": bool(why), "frozen_reason": f"sessões não medidas em: {why}" if why else ""}
    _resolve_actors(scene, scene.get("states") or {}, pulse, rows, gen_actors, result, per, gone=gone, whole=bool(live and live["whole"]))
    # e os atores: um posto que expira não muda os bytes de retrato nenhum
    sig.append([[a["id"], a["station"], a["state"], a["class"]] for a in result["actors"]])
    result["rev"] = hashlib.sha256(json.dumps(sig).encode("utf-8")).hexdigest()
    if live is not None:
        _sign_live(result)
    return result, None


def _disc_sources(d):
    src = d.get("source")
    return src if isinstance(src, list) else [src]


def _resolve_actors(scene, states, pulse, rows, gen_actors, result, per=None, sessions_measured=True, gone=None, whole=False):
    for actor in list(scene.get("actors") or []) + gen_actors:
        b = actor.get("binding") or {}
        entry = {"id": actor.get("id"), "title": actor.get("title"), "station": actor.get("station"),
                 "class": None, "matches": 0, "row": None}
        if actor.get("discovered"):
            entry["discovered"] = True
        own, row, hits = per.get(b.get("source")) if per is not None else None, None, []
        if per is not None:
            entry["source"] = b.get("source")
        if rows is None or (per is not None and not (own and own["measured"])):
            st_id, st = "unmeasured", UNMEASURED
        else:
            # o ator descoberto traz as próprias linhas: a máquina não medida numa rodada não casaria com o host dele
            hits = actor["rows"] if actor.get("discovered") else [r for r in rows if r.get("kind") == b.get("kind")
                    and (per is None or r["_source"] == b.get("source"))
                    and all(r.get(k) == v for k, v in (b.get("match") or {}).items())]
            entry["matches"] = len(hits)
            if hits:
                # o posto é repo e máquina, e pode ter mais de uma sessão (SAC-1528): o estado é o da mais ativa. No posto
                # descoberto, `sessions` conta as vivas, para nenhuma sumir calada dentro da outra
                row = _busiest(hits) if b.get("kind") == "session" else hits[0]
                if actor.get("discovered"):
                    entry["sessions"] = sum(1 for h in hits if h.get("class") != "UNREACHABLE")
                entry["class"] = row.get("class")
                # a linha dispatch traz o título do card no detail, e o título pode ter nome de cliente: não sai (KG-130)
                entry["row"] = {"ref": row.get("ref"), "idle_min": row.get("idle_min"), "queue": row.get("queue"),
                                "detail": None if row.get("kind") == "dispatch" else row.get("detail")}
                st_id = (b.get("map") or {}).get(row.get("class"), scene.get("default_state"))
            elif actor.get("last_class"):   # descoberta congelada: fica o último estado conhecido, nunca absent
                row = None
                entry["class"], entry["frozen"] = actor["last_class"], True
                st_id = (b.get("map") or {}).get(actor["last_class"], scene.get("default_state"))
            elif own and own["frozen"]:   # as sessões desta fonte não foram medidas: não medido, nunca ausente
                st_id = "unmeasured"
            else:
                st_id = "absent"
                if actor.get("discovered") and actor.get("last_seen") is not None:
                    entry["last_seen_at"] = _ts_to_iso(actor["last_seen"])
            st = states.get(st_id) or (UNMEASURED if st_id == "unmeasured" and own else ABSENT if actor.get("discovered") else
                                       {"sentence": "Sem linha no retrato para este ator",
                                        "visual": {"pose": "away", "color": "#5A5F66", "badge": "none"}})
            if row and row.get("_unclear"):   # a lista mostra a sessão, sem dizer se trabalha
                entry["class"], st_id, st = None, "unmeasured", PRESENT
            if row and row.get("_lost"):
                entry["class"], st_id, st = None, "unmeasured", LOST
            # na dúvida, «ativa há pouco»: nem a frase, nem a pose, nem o próximo passo dizem que trabalha
            if entry["class"] == "ACTIVE" and b.get("kind") == "session" and _says_working(st) and not is_busy(row):
                st_id, st = "recent", RECENT
            # o posto que ainda não tem quem o meça diz isso; nunca sobre linha casada nem sobre sessões não medidas: ali a
            # frase afirmaria uma ausência que ninguém mediu
            if st_id == "absent" and not hits and sessions_measured and isinstance(actor.get("absent_sentence"), str) \
                    and actor["absent_sentence"].strip():
                st = {**st, "sentence": actor["absent_sentence"]}
        if "live" in result:   # sem linha, quem diz «ausente» é a lista, se ela valeu nesta máquina
            here = b.get("kind") == "session" and not (own and own["machine"])
            # se alguma lista não provou nada, o posto vazio só é ausência da lista se foi ela que viu a sessão sair
            empty = not hits and (whole or (b.get("match") or {}).get("repo") in (gone or {}))
            left = here and not hits and (gone or {}).get((b.get("match") or {}).get("repo"))
            by_list = here and result["live"]["status"] in LIVE_USED and (bool(row.get("_live")) if row else empty)
            stamp = result["live"] if by_list else (result.get("sources") or {}).get(b.get("source")) or result
            if by_list and row:   # a hora é a da leitura que trouxe esta sessão
                stamp = {"at": _iso(row["_live"]), "age_s": max(0, stamp["age_s"] + round(_iso_to_ts(stamp["at"]) - row["_live"]))}
            if left:   # a saída se confirmou antes: a hora é a dela
                by_list, stamp = True, {"at": _iso(left[0]), "age_s": left[1]}
            if row and row.get("_lost"):   # a hora é a de quando a lista a viu pela última vez
                by_list, stamp = True, {"at": _iso(row["_lost"][0]), "age_s": row["_lost"][1]}
            entry["state_from"] = {"source": "live" if by_list else "snapshot", "at": stamp["at"], "age_s": stamp["age_s"]}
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


def _iso_to_ts(iso):
    try:
        return _dt.datetime.fromisoformat(iso.replace("Z", "+00:00")).timestamp()
    except (ValueError, AttributeError):
        return _dt.datetime.now(_dt.timezone.utc).timestamp()


def _ts_to_iso(ts):
    return _dt.datetime.fromtimestamp(ts, _dt.timezone.utc).replace(microsecond=0).isoformat()


def _busiest(rows):
    """A linha da sessão mais ativa, na ordem de SESSION_CLASSES (ACTIVE primeiro, e a ocupada antes da que só esteve
    ativa há pouco); classe desconhecida vai ao fim. A aberta sem estado (`_unclear`) vem antes da parada por ordem."""
    rank = {c: i for i, c in enumerate(SESSION_CLASSES)}
    return min(rows, key=lambda r: (rank["PARKED"] - 0.5 if r.get("_unclear") else rank.get(r.get("class"), len(rank)), not is_busy(r)))


def is_busy(row):
    """A sessão está ocupada agora? Só o segundo campo do detail diz: `<nome> · harness: busy · …`. O texto solto noutro
    lugar (a fila, o rótulo) não prova nada. Limite: um nome de sessão com ` · harness: busy` dentro passaria por prova, e um
    nome com outro ` · ` empurra o campo e a ocupada sai «Ativa há pouco»."""
    parts = ((row or {}).get("detail") or "").split(" · ")
    return len(parts) > 1 and parts[1] == BUSY_NOTE


def _says_working(st):
    nxt = st.get("next") if isinstance(st.get("next"), dict) else {}
    return (st.get("visual") or {}).get("pose") == "work" or nxt.get("who") == "agent"


def this_host():
    """O nome desta máquina, o mesmo que o baton-pulse.sh escreve em `host` e que o session_signal.py compara."""
    return os.environ.get("SESSION_SIGNAL_HOST") or socket.gethostname()


def _slug(text):
    return re.sub(r"[^a-z0-9]+", "-", (text or "").lower()).strip("-")


def discover(scene, rows, memory, seen_at, frozen=False, per=None):
    """Estações e atores gerados do retrato (SAC-1513) -> (salas novas, estações novas, atores).

    Cada par (chave, host) do kind do discover que nenhum ator manual casa (match[key] igual, binding kind igual) vira um
    ator `Sessão <chave>` numa estação. O id é o slug da chave se a sessão é desta máquina, e `<slug>--<máquina>` se é de
    outra, também no título. Com `memory`, a chave que sumiu do retrato segue como
    ator (o resolve a põe em `absent` com last_seen_at) até passar `absent_after` segundos do último retrato que a tinha.
    Com `frozen` (retrato degradado, rc do .meta diferente de 0, sem a linha measure sessions MEASURED), ninguém vira
    absent nem expira: quem não está no retrato fica com a última classe conhecida (`last_class`).
    Com `per` (um retrato por máquina), `seen_at` e `frozen` são os da fonte de cada posto, e a memória guarda qual é.
    """
    d = scene.get("discover")
    if not isinstance(d, dict):
        return [], [], []
    key, kind = d.get("key", "repo"), d.get("kind", "session")
    # quem o YAML já declara: a chave sozinha cobre todas as máquinas da fonte do ator; com `host` no match, só a dela
    manual = {(m.get(key), m.get("host"), b.get("source") if per is not None else None)
              for b in ((a.get("binding") or {}) for a in scene.get("actors") or [] if isinstance(a, dict))
              if b.get("kind") == kind for m in (b.get("match") or {},)}
    # A identidade é (chave, máquina), não a chave (SAC-1528): o núcleo na VPS e o notebook são o mesmo repo em duas
    # máquinas, e num posto só o estado de um cobria o do outro. O id da sessão não serve: muda a cada reabertura.
    # "" é ESTA máquina, e o id curto é só dela: assim ele não depende da ordem de chegada nem da memória, e um recado
    # ao id curto nunca é de outra. A sessão sem máquina medida veio do retrato daqui e fica no posto daqui.
    me = this_host()
    present, hosted = {}, set()
    asked = _disc_sources(d)
    for r in rows or []:
        src = r["_source"] if per is not None else None
        if r.get("kind") != kind or not r.get(key) or (per is not None and src not in asked):
            continue
        name, host = r[key], r.get("host") or ""
        if (name, None, src) in manual or (name, host, src) in manual:
            continue
        v = (name, "" if host in ("", me) and not (per is not None and per[src]["machine"]) else host)
        present.setdefault(v, []).append(r)   # duas sessões no mesmo posto ficam as duas
        if host:
            hosted.add(v)
    src_of = {v: rs[0]["_source"] for v, rs in present.items()} if per is not None else {}
    seen = {} if memory is None else memory

    def clock(v):   # a hora e o congelamento do retrato de onde o posto vem
        p = per.get(src_of.get(v) or (seen.get(v) or {}).get("source")) if per is not None else None
        return (p["seen_at"], p["frozen"]) if p else (seen_at, frozen)

    if memory is None:
        known = {v: {"last_seen": None, "hosted": v in hosted} for v in present}
    else:
        if rows is not None:
            for v, rs in present.items():
                memory[v] = {"last_seen": clock(v)[0], "class": _busiest(rs).get("class"),
                             "hosted": v in hosted or bool((memory.get(v) or {}).get("hosted"))}
                if per is not None:
                    memory[v]["source"] = src_of[v]
            for v in [v for v, m in memory.items() if v not in present and not clock(v)[1]
                      and clock(v)[0] - m["last_seen"] > d.get("absent_after", 0)]:
                del memory[v]
        known = memory
    rooms = [r for r in scene.get("rooms") or [] if isinstance(r, dict)]
    room_ids = {r.get("id") for r in rooms}
    taken = {f"{r.get('id')}/{s.get('id')}" for r in rooms for s in r.get("stations") or [] if isinstance(s, dict)}
    actor_ids = {a.get("id") for a in scene.get("actors") or [] if isinstance(a, dict)}
    cycle = d.get("prop_cycle") or ([d["prop"]] if d.get("prop") else [])
    functions = d.get("functions") or {}
    gen_rooms, gen_stations, gen_actors = [], [], []
    has_host = any("host" in r for r in rows or [])   # o retrato traz a coluna: host vazio é máquina não medida
    gen_sids = set()   # slugs que colidem (foo_bar, foo-bar, foo.bar) ganham sufixo: id de estação e de ator único
    for i, v in enumerate(sorted(known)):
        name, host = v[0], v[1] or (me if known[v].get("hosted") else "")
        shared = sum(1 for k in known if k[0] == name) > 1
        sid = _slug(name)
        if not sid:
            continue
        if v[1]:   # posto de outra máquina: `--` nunca sai de um slug, e o session_signal.py manda pelo core o id que o tem
            sid = f"{sid}--{_slug(v[1]) or 'host'}"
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
            stn = {"room": rid, "id": sid, "title": name}
            if cycle:
                stn["prop"] = cycle[i % len(cycle)]
            if name in functions:   # pela chave, não pelo posto: vale em toda máquina; fora do mapa não se inventa (KG-vps-504)
                stn["function"] = functions[name]
            gen_stations.append(stn)
        aid, n = (sid if sid not in actor_ids else f"discovered-{sid}"), 2
        while aid in actor_ids and aid != sid:
            aid, n = f"discovered-{sid}-{n}", n + 1
        actor_ids.add(aid)
        # a sessão de máquina desconhecida cai na sala padrão; sem dizê-lo, ela passaria por sessão daquela sala
        where = " · máquina não medida" if has_host and not host else f" · {host}" if v[1] or (shared and host) else ""
        gen_actors.append({"id": aid, "title": f"Sessão {name}{where}",
                           "station": f"{rid}/{sid}", "discovered": True, "rows": present.get(v) or [],
                           "last_seen": known[v].get("last_seen"),
                           "last_class": known[v].get("class") if clock(v)[1] and v not in present else None,
                           "binding": {"source": src_of.get(v) or known[v].get("source") or d.get("source"), "kind": kind, "match": {key: name, "host": host} if host else {key: name}, "map": d.get("map") or {}}})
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
         "binding": {"source": a.get("source") or d.get("source"), "kind": d.get("kind", "session"), "match": {}, "map": dict(d.get("map") or {})}}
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
                    and srow.get("_source") in (None, b.get("source")) \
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
