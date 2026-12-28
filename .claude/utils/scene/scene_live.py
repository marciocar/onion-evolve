#!/usr/bin/env python3
"""scene_live.py: os avisos do bloco `work`, para o trabalho novo aparecer em segundos (KG-vps-762).

A lista completa segue a do scene_work.py (os caches e o censo do pulso, o `git log` do checkout), que é a rede. Aqui ficam os avisos,
só no scene_server.py com --operator e só com página aberta (ASLEEP_S sem ninguém perguntar, nada se lê):
  PR e merge  por repo com posto, uma pergunta condicional ao GitHub (`gh api` com If-None-Match) a cada INTERVAL_S, espalhadas no
              tempo. O 304 confirma a leitura anterior e não gasta a cota. Só o 200 com PR mudado relê os abertos e os merges das 24 h
              daquele repo. A cada FULL_S a leitura é completa, sem ETag: o 304 fala da lista de mexidos, não da de abertos;
  card        o tm.sh toca ${XDG_STATE_HOME:-~/.local/state}/onion/tm/changed quando muda um card; com o arquivo novo, os cards são
              relidos pelo mesmo `tm.sh item.list` do pulso, mais os armazéns locais, no máximo uma vez a cada CARDS_GAP_S. O aviso só
              conhece o que mudou por esta máquina: enquanto alguém pede a lista única (/api/work/cards), o provider é relido também sem
              aviso, a cada CARDS_EVERY_S. Aí os armazéns locais ficam de fora: o SlowCache do scene_work.py já os lê.

As regras:
  - conta o mesmo que o scene_work.py: todo PR aberto, com rascunho e robô, e o merge das 24 h na main. Lista que o teto cortou sai
    marcada, e o total vira null, nunca um número menor calado;
  - falha guarda a última leitura com a hora dela, e a espera dobra até WAIT_MAX_S (nos cards, até CARDS_WAIT_MAX_S). O `retry-after` e o `x-ratelimit-reset` valem para
    todos os repos: a cota é da credencial, não do repo;
  - nenhum nome de repo sai em log: este arquivo não escreve em lugar nenhum;
  - close() para as linhas de execução e derruba o grupo de processos do que estiver rodando.
"""
import datetime as _dt
import json
import os
import re
import signal
import subprocess
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import scene_work as work  # noqa: E402

INTERVAL_S = 30.0      # segundos entre duas perguntas do mesmo repo
LIMIT_WAIT_S = 60.0    # limite de taxa sem prazo no cabeçalho: o GitHub pede ao menos um minuto
FULL_S = 600.0         # idade da última leitura completa que pede outra: é a rede, no passo do pulso
WAIT_MAX_S = 600.0     # teto da espera que dobra
HOLD_MAX_S = 7200.0    # teto do que o GitHub manda esperar: a janela da cota é de 1 h
ASLEEP_S = 120.0       # sem página perguntando por este tempo, nada se lê (a aba escondida pergunta a cada 30 s)
CARDS_GAP_S = 20.0     # segundos entre duas leituras de card
CARDS_EVERY_S = 60.0   # segundos entre duas leituras sem aviso, com a lista única aberta; é também a 1ª espera depois de falha
CARDS_WAIT_MAX_S = 300.0   # teto da espera dos cards depois de falha
GH_TIMEOUT = 15.0
TM_TIMEOUT = 30.0      # o teto do pulso
TICK_S = 1.0
RECENT_PAGE, OPEN_PAGE = 30, 100
RECENT_PAGES, OPEN_PAGES = 10, 5   # no teto de páginas a lista sai marcada como cortada
CARD_LISTS = (("backlog-cache", ["--state-type", "backlog,unstarted,triage", "--with-description"]),   # os dois pedidos do baton-pulse.sh
              ("wip-cache", ["--state-type", "started"]))


class Failed(Exception):
    """A pergunta não deu leitura. `wait` é o que o GitHub mandou esperar, ou None."""

    def __init__(self, wait=None):
        super().__init__("no reading")
        self.wait = wait


class Runner:
    """Roda um comando com teto, em grupo próprio. close() derruba o que estiver rodando, e nada mais sobe."""

    def __init__(self):
        self.lock, self.procs, self.closed = threading.Lock(), set(), False

    def __call__(self, cmd, cwd, timeout):
        """(rc, stdout em texto); (None, "") se não subiu ou passou do teto."""
        env = {k: v for k, v in os.environ.items() if k not in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE")}
        env.update(GH_PROMPT_DISABLED="1", GH_NO_UPDATE_NOTIFIER="1")
        with self.lock:
            if self.closed:
                return None, ""
            try:
                proc = subprocess.Popen(cmd, cwd=cwd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                        env=env, start_new_session=True)
            except OSError:
                return None, ""
            self.procs.add(proc)
        try:
            raw = proc.communicate(timeout=timeout)[0]
            return proc.returncode, raw.decode("utf-8", "replace")
        except subprocess.TimeoutExpired:
            self._kill(proc)
            proc.communicate()
            return None, ""
        finally:
            with self.lock:
                self.procs.discard(proc)

    @staticmethod
    def _kill(proc):
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            pass

    def close(self):
        with self.lock:
            self.closed = True
            for proc in self.procs:
                self._kill(proc)


# ── PRs e merges ──
def parse_response(text):
    """(código, {cabeçalho: valor}, corpo) do `gh api -i`; código None sem linha de status."""
    head, _, body = text.replace("\r\n", "\n").partition("\n\n")
    lines = head.split("\n")
    m = re.match(r"HTTP/[0-9.]+ ([0-9]{3})\b", lines[0])
    fields = {k.strip().lower(): v.strip() for k, _, v in (ln.partition(":") for ln in lines[1:])}
    return (int(m.group(1)) if m else None), fields, body


def _seconds(value):
    return int(value) if re.fullmatch(r"[0-9]{1,12}", value or "") else None


def hold_of(code, fields, now):
    """Quantos segundos o GitHub mandou esperar, ou None. O 403 sem esses cabeçalhos é só falta de acesso àquele repo."""
    wait = _seconds(fields.get("retry-after"))
    reset = _seconds(fields.get("x-ratelimit-reset"))
    if wait is None and fields.get("x-ratelimit-remaining") == "0" and reset is not None:
        wait = reset - now
    if wait is None and code == 429:
        wait = LIMIT_WAIT_S
    return None if wait is None else min(HOLD_MAX_S, max(1.0, wait))


def _epoch(value):
    return int(_dt.datetime.fromisoformat(value.replace("Z", "+00:00")).timestamp())


class Forge:
    """As leituras do GitHub, uma por repo. `clock` é a hora do dia; `ticks` conta as esperas, e não anda para trás."""

    def __init__(self, cwd, run, clock=time.time, ticks=time.monotonic):
        self.cwd, self.run, self.clock, self.ticks = cwd, run, clock, ticks
        self.lock, self.repos, self.last, self.hold = threading.Lock(), {}, None, 0.0

    def _get(self, slug, query, etag=None):
        cmd = ["gh", "api", "-i"] + (["-H", f"If-None-Match: {etag}"] if etag else []) + [f"repos/{slug}/pulls?{query}"]
        code, fields, body = parse_response(self.run(cmd, self.cwd, GH_TIMEOUT)[1])
        if code == 304 and etag:
            return None, etag
        if code != 200:
            raise Failed(hold_of(code, fields, self.clock()))
        rows = json.loads(body)
        if not isinstance(rows, list):
            raise ValueError("not a list")
        return rows, fields.get("etag")

    def _read(self, slug, old, now):
        """A leitura nova de um repo. Levanta se qualquer página falhar: meia leitura não vale."""
        recent = "&".join(("state=all", "sort=updated", "direction=desc", f"per_page={RECENT_PAGE}"))
        if old and now - old["full_at"] >= FULL_S:
            old = None
        rows, etag = self._get(slug, recent, old["etag"] if old else None)
        if rows is None:
            return dict(old, at=now)
        seen = [(r["number"], r["state"], r["updated_at"], r["merged_at"], r["title"], r["base"]["repo"]["full_name"]) for r in rows]
        if old and seen == old["seen"]:   # mudou só o que não é PR (estrela, push): nada a reler
            return dict(old, at=now, etag=etag)
        name = rows[0]["base"]["repo"]["full_name"] if rows else slug   # o repo renomeado responde pelo nome velho: vale o de hoje
        since, page, merged, whole, state = now - work.DAY_S, 1, {}, True, {}
        while True:
            for r in rows:
                state[r["number"]] = r["state"], r["title"]
                if r["merged_at"] and r["base"]["ref"] == "main":   # o recorte das 24 h é da projeção, na hora dela
                    merged[r["number"]] = {"ref": work.pr_url(name, r["number"]), "at": _epoch(r["merged_at"]), "title": r["title"], "sha": r["merge_commit_sha"] or ""}
            # quem foi mergeado nas 24 h foi mexido nas 24 h: a lista já passou delas quando o último é mais velho
            if len(rows) < RECENT_PAGE or _epoch(rows[-1]["updated_at"]) < since:
                break
            if page >= RECENT_PAGES:
                whole = False
                break
            page += 1
            rows, _ = self._get(slug, f"{recent}&page={page}")
        opened, page, complete = {}, 1, False
        while not complete and page <= OPEN_PAGES:
            rows, _ = self._get(slug, "&".join(("state=open", f"per_page={OPEN_PAGE}", f"page={page}")))
            opened.update((r["number"], r["title"]) for r in rows)
            complete, page = len(rows) < OPEN_PAGE, page + 1
        # as duas listas podem discordar por um instante: a de mexidos diz quem fechou e quem abriu
        opened.update((n, title) for n, (st, title) in state.items() if st == "open")
        opened = {n: title for n, title in opened.items() if state.get(n, ("open",))[0] == "open"}
        return {"at": now, "full_at": now, "name": name, "etag": etag, "seen": seen, "open": opened, "open_whole": complete, "merged": list(merged.values()), "merged_whole": whole}

    def step(self, slugs):
        """Pergunta por no máximo um repo e devolve quantos segundos esperar até a próxima vez."""
        now = self.ticks()
        with self.lock:
            due = {s: self.repos.get(s, {}).get("due", 0.0) for s in slugs}
        if not due:
            return TICK_S
        slug = min(sorted(due), key=due.get)
        turn = self.last + INTERVAL_S / len(due) if self.last is not None else 0.0   # as perguntas se espalham pelo intervalo
        wait = max(due[slug], turn, self.hold) - now
        if wait > 0:
            return min(wait, TICK_S)
        self.last = now
        entry = self.repos.get(slug, {"data": None, "wait": INTERVAL_S})
        data, wait = entry["data"], INTERVAL_S
        try:
            data = self._read(slug, data, self.clock())
        except Exception as exc:  # noqa: BLE001  (resposta torta também é falha: vale a última leitura)
            wait = min(WAIT_MAX_S, entry["wait"] * 2)
            asked = exc.wait if isinstance(exc, Failed) else None
            if asked is not None:
                self.hold = now + asked
        with self.lock:
            self.repos[slug] = {"data": data, "wait": wait, "due": now + wait}
        return 0.0

    def get(self, slug):
        with self.lock:
            return self.repos.get(slug, {}).get("data")


# ── cards ──
def notice_path():
    return os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "onion", "tm", "changed")


class Reading:
    """Uma leitura dos cards: a última boa, o aviso que ela já atendeu e a espera dela. Cada fonte tem a sua, e a falha de uma não toca as outras."""

    def __init__(self, read, ticks):
        self.read, self.ticks, self.data, self.seen, self.due, self.wait = read, ticks, None, None, 0.0, CARDS_EVERY_S
        self.tried = None   # quando começou a última, boa ou não

    def step(self, stamp, routine):
        """Relê se `stamp` (a hora do aviso, ou None) é novo para ela, ou se é hora da leitura sem aviso."""
        now, stamp = self.ticks(), stamp or self.seen
        noticed = stamp != self.seen
        if now < self.due:
            return
        if not noticed and not (routine and (self.tried is None or now - self.tried >= CARDS_EVERY_S)):
            return
        self.tried = now
        try:
            self.data, self.seen, self.wait, self.due = self.read(), stamp, CARDS_EVERY_S, now + CARDS_GAP_S
        except Exception:  # noqa: BLE001  (vale a última leitura, e o aviso segue pendente para ela)
            self.due = self.ticks() + self.wait   # do FIM da leitura: a que estoura o prazo de 30 s não come metade da 1ª espera
            self.wait = min(CARDS_WAIT_MAX_S, self.wait * 2)


class Cards:
    """A releitura dos cards: quando o tm.sh avisa e, com a lista única aberta (`routine`), também sem aviso.

    São três: o provider, o armazém local do core e os dos outros repos. Só a do provider roda sem aviso, e numa linha de execução só dela:
    armazém pendurado não a atrasa. Os dos outros repos só se leem com a lista única aberta."""

    def __init__(self, core, run, clock=time.time, ticks=time.monotonic):
        self.core, self.run, self.clock, self.path = core, run, clock, notice_path()
        self.provider, self.local, self.stores = Reading(self._provider, ticks), Reading(self._local, ticks), Reading(self._stores, ticks)

    def _start(self):
        """({"at": hora}, o dia): a hora de antes de ler, porque o que mudar durante a leitura não está garantido nela."""
        data = {"at": self.clock()}
        return data, _dt.datetime.fromtimestamp(self.clock(), work._tz()).strftime("%Y-%m-%d")

    def _text(self, cmd):
        rc, text = self.run(cmd, self.core.checkout, TM_TIMEOUT)
        return text if rc == 0 else None

    @staticmethod
    def _good(part):
        if part is None:
            raise Failed()
        return part

    def _provider(self):
        data, today = self._start()
        tm = os.path.join(self.core.checkout, ".claude", "utils", "task-manager", "tm.sh")
        limit = os.environ.get("BATON_BACKLOG_LIMIT") or "500"
        for name, args in CARD_LISTS:
            raw = self._text(["bash", tm, "item.list", *args, "--limit", limit])
            data[name] = self._good(raw and work.parse_cards(raw, today) or None)
        return data

    def _local(self):
        data, today = self._start()
        return dict(data, local=self._good(self.core.stores.core_part(today, self._text)))

    def _stores(self):
        """O aviso não diz de que repo veio: todos se conferem. O armazém que não se lê sai None, sem derrubar os outros."""
        data, today = self._start()
        return dict(data, stores=self.core.stores(today, self._text))

    def _notice(self):
        """A hora do último aviso, ou None. Lida antes dos cards: o aviso que chega no meio pede outra leitura."""
        try:
            return os.stat(self.path).st_mtime_ns
        except OSError:
            return None

    def step(self, routine=False):
        """Um passo da leitura do provider; devolve quantos segundos esperar até o próximo."""
        if self.core.checkout:
            self.provider.step(self._notice(), routine)
        return TICK_S

    def step_local(self, listed=False):
        """O mesmo para os armazéns locais; `listed` é a lista única aberta."""
        stamp = self._notice()
        if self.core.checkout:
            self.local.step(stamp, False)
            if listed:
                self.stores.step(stamp, False)
        return TICK_S


class Live:
    """As três linhas de execução do servidor: GitHub, provider dos cards e armazéns locais. Só sobem quando a página pergunta: o /api/state pede as três, a lista única só as dos cards."""

    def __init__(self, core):
        self.run, self.stop, self.lock = Runner(), threading.Event(), threading.Lock()
        self.forge, self.cards_reader = Forge(core.checkout, self.run), Cards(core, self.run)
        self.slugs, self.asked, self.list_asked, self.threads = (), float("-inf"), float("-inf"), {}
        self.known = {}   # {pasta do repo: último dono/nome lido do remoto}: o git log que falha uma vez não o apaga

    def _loop(self, asked, step):
        while not self.stop.is_set():
            wait = TICK_S
            if time.monotonic() - asked() < ASLEEP_S:
                wait = step()
            self.stop.wait(wait)

    def _start(self, name, asked, step):
        if name not in self.threads and not self.stop.is_set():
            if thread := work.launch(self._loop, asked, step):   # a que não subiu não fica registrada: o pedido seguinte tenta de novo
                self.threads[name] = thread

    def _start_cards(self):
        listed = lambda: time.monotonic() - self.list_asked < ASLEEP_S
        self._start("cards", lambda: max(self.asked, self.list_asked), lambda: self.cards_reader.step(listed()))
        self._start("stores", lambda: max(self.asked, self.list_asked), lambda: self.cards_reader.step_local(listed()))

    def want(self, slugs):
        """A página perguntou, e estes são os repos com posto. Sobe as linhas de execução na primeira vez."""
        with self.lock:
            self.slugs, self.asked = tuple(sorted(slugs)), time.monotonic()
            self._start("forge", lambda: self.asked, lambda: self.forge.step(self.slugs))
            self._start_cards()

    def want_list(self):
        """Alguém pediu a lista única: os cards passam a ser relidos também sem aviso. Não acorda o GitHub, e não espera leitura."""
        with self.lock:
            self.list_asked = time.monotonic()
            self._start_cards()

    def repo(self, slug):
        return self.forge.get(slug)

    def cards(self):
        return self.cards_reader.provider.data

    def local(self):
        return self.cards_reader.local.data

    def stores(self):
        return self.cards_reader.stores.data

    def close(self):
        with self.lock:
            self.stop.set()
        self.run.close()
        for t in self.threads.values():
            t.join(2)
