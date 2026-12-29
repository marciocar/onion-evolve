#!/usr/bin/env python3
"""scene_server.py: visor local, só leitura, de uma projeção scene.v1 (SAC-1154).

Uso:
  python3 -I scene_server.py --scene <cena.yaml> [--tsv <pulse-latest.tsv>] [--calls <censo.tsv>] [--repo <checkout do core>] [--operator] [--port 4180]
  python3 -I scene_server.py --demo [--port 4180]        (cena e retrato sintéticos de demo/)

Garantias (cada uma tem um caso em run_scene_selftests):
  - escuta só em 127.0.0.1 (não há opção para mudar);
  - recusa com 403 um Host que não seja 127.0.0.1:<porta> ou localhost:<porta> (DNS rebinding);
  - aceita só GET e HEAD; todo outro método recebe 405. A única escrita é na subida, fora da --demo: o sal dos ids do calls,
    se ainda não existe (scene_calls.shared_salt, KG-vps-612);
  - serve uma lista fixa de arquivos de viewer/, nunca um caminho tirado da URL;
  - /api/state?sig=<rev> responde {"same": true, "age_s": N} sem corpo de estado quando nada mudou (polling condicional,
    KG-116); sig diferente ou ausente recebe o estado inteiro;
  - /api/state sempre responde: se o adaptador falhar, o estado sai «unmeasured» com o motivo (KG-76), nunca a
    conexão fechada sem resposta. Texto que não vira UTF-8 sai escapado, e qualquer outra falha vira 500 com JSON curto;
  - toda resposta leva os mesmos cabeçalhos de segurança (CSP, nosniff, no-store), os erros da biblioteca inclusos:
    linha de requisição malformada (400), versão HTTP ruim (505), HTTP/0.9 (400), URL ou cabeçalho longo demais
    (414, 431) respondem um JSON curto;
  - porta ocupada sai rc 2 com uma linha «NOT MEASURED», sem traceback (KG-76);
  - os arquivos do visor e /api/scene levam ETag forte e Cache-Control no-cache: If-None-Match igual responde 304 sem
    corpo; com Accept-Encoding gzip, o corpo vai comprimido, com ETag próprio e Vary: Accept-Encoding (KG-129).
    /api/state segue no-store (o polling condicional dele é o ?sig=);
  - /api/state diz ao visor o que desenhar em "view": "ready", "empty" (a cena sem ator, ou nenhum ator casou uma
    linha do retrato) ou "error" (retrato recusado, ou o adaptador falhou), com o motivo em "view_reason" (KG-129);
  - arquivo do visor que some ou não se lê responde 500 com um JSON curto, nunca a conexão fechada (KG-129);
  - com `discover` na cena (SAC-1513), /api/scene traz as salas, estações e atores gerados do retrato e uma "rev";
    /api/state traz "discovered" e "scene_rev", e o visor recarrega a cena quando a scene_rev muda. A memória de quem
    sumiu (estado absent, last_seen_at, saída depois de absent_after) mora neste processo, nunca em disco.
  - /api/state leva "calls" (KG-vps-543): o que espera o maestro, com fonte e idade (scene_calls.py). O padrão é a visão
    pública, sem "label"; só --operator a leva, e ele só rege este bloco e o "work": o resto do /api/state é igual com ou sem ele. As perguntas são
    relidas no máximo a cada 2,5 s (scene_calls.AskCache). A lista de sessões é lida em segundo plano (scene_calls.SessionCache),
    e o /api/scene não a pede. A resposta curta do ?sig= traz "calls_ages", na ordem de calls.sources.
  - /api/state corrige o estado das sessões desta máquina pela lista viva (KG-vps-746): "live" diz se ela valeu, e cada ator diz em
    "state_from" de onde veio o estado. A resposta curta traz "live_age_s". Só com --operator: sem ele, vale o retrato;
  - /api/state leva "work" (KG-vps-744): os cards, os PRs e os merges de cada posto (scene_work.py). Sem --operator ele sai vazio
    e nenhuma fonte é lida. O que custa caro é lido em segundo plano, e o pedido não espera. Com --operator, a resposta curta traz "work_ages", na ordem
    de work.sources. --repo diz de que checkout são os caches da batuta (padrão: o deste arquivo).
  - com --operator e página aberta, o "work" não espera o pulso (KG-vps-762, scene_live.py): o GitHub é perguntado a cada 30 s por repo com
    posto, com If-None-Match, e os cards são relidos quando o tm.sh avisa. Sem --operator, nenhuma chamada externa.
  - /api/work/cards[?sig=<rev>] (SAC-1696) traz a lista única dos cards abertos, com ou sem posto, das leituras que o "work" já faz: aqui
    nada pergunta ao provider. Com a sig igual, sai {"same": true, "age_s": N, "ages": {fonte: N}}. Sem --operator, e na --demo, a rota
    não existe: é o 404 de qualquer caminho desconhecido, e nada é lido.
  - /api/work/deliveries[?sig=<rev>] (SAC-1704) traz os PRs mesclados hoje (dia de Brasília) nos repos dos postos, do git desta máquina, sem
    rede. Como a de cima, só existe com --operator; com a sig igual, sai {"same": true, "age_s": N, "ages": {posto: N}}.
  - /api/work/forecasts[?sig=<rev>] (KG-vps-867) traz as previsões de entrega dadas ao maestro, do registro local do scene_forecasts.py. Só com
    --operator, como as duas de cima; com a sig igual, sai {"same": true, "as_of": hora}.
  - /api/work/requests?card=<ref> (SAC-1723) traz os pedidos mandados à sessão sobre um card, do registro dos sinais desta máquina
    (session_signal.py list): estado, ação e resposta, nunca o texto do recado. Só lê. Card fora da forma, ausente ou repetido: 400. Só com --operator.

Rotas: / e /index.html (visor 2D), /3d (visor 3D, cai em /?3d=no-webgl sem WebGL), /index3d.html (301 para /3d), /scene.js, /scene-core.js, /scene3d.js,
/scene.css, /api/scene (salas, estações, estados, títulos dos atores), /api/state, /api/work/cards, /api/work/deliveries, /api/work/forecasts e /api/work/requests (só com --operator); qualquer outro caminho dá 404.
"""
import gzip
import hashlib
import http.server
import json
import os
import signal
import sys
import threading
import time
import urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True  # importar os vizinhos não cria __pycache__: nada é escrito (KG-76)
import adapter_baton_pulse  # noqa: E402
import scene_calls  # noqa: E402
import scene_forecasts  # noqa: E402
import scene_lint  # noqa: E402
import scene_work  # noqa: E402

BIND = "127.0.0.1"
VIEWER = os.path.join(HERE, "viewer")
STATIC = {
    "/": ("index.html", "text/html; charset=utf-8"),
    "/index.html": ("index.html", "text/html; charset=utf-8"),
    "/scene.js": ("scene.js", "text/javascript; charset=utf-8"),
    "/scene-core.js": ("scene-core.js", "text/javascript; charset=utf-8"),
    "/scene.css": ("scene.css", "text/css; charset=utf-8"),
    "/3d": ("index3d.html", "text/html; charset=utf-8"),
    "/scene3d.js": ("scene3d.js", "text/javascript; charset=utf-8"),
}
ALIASES = {"/index3d.html": "/3d"}   # atalho antigo do visor 3D: 301 para o endereço canônico, com a query (KG-129)
GZIP_MIN = 256   # corpo menor que isto vai cru: o cabeçalho do gzip come o ganho
CSP = "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self'; frame-ancestors 'none'"


def public_scene(scene):
    """A parte da cena de que o navegador precisa: sem os bindings (eles nomeiam repos e colunas, e não servem ao desenho)."""
    return {
        "id": scene.get("id"), "title": scene.get("title"),
        "rooms": scene.get("rooms") or [],
        "states": {k: {"sentence": v.get("sentence", ""), "attention": bool(v.get("attention")), "next": v.get("next"), "visual": v.get("visual", {})}
                   for k, v in (scene.get("states") or {}).items()},
        "actors": [{"id": a.get("id"), "title": a.get("title"), "station": a.get("station")} for a in scene.get("actors") or []],
        "transitions": scene.get("transitions") or [],
        "sources": {k: {"title": v.get("title", k), "stale_after": v.get("stale_after"),
                        **({"machine": v["machine"]} if v.get("machine") is not None else {})} for k, v in (scene.get("sources") or {}).items()},
    }


def _json_bytes(obj, **kw):
    """O JSON em UTF-8; com surrogate solto, que não vira UTF-8, o mesmo JSON com escapes ASCII."""
    try:
        return json.dumps(obj, ensure_ascii=False, **kw).encode("utf-8")
    except UnicodeEncodeError:
        return json.dumps(obj, **kw).encode("ascii")


def make_handler(scene, tsv_path, port, census=None, operator=False, demo=False, salt=scene_calls.SALT, repo=None):
    allowed_hosts = {f"127.0.0.1:{port}", f"localhost:{port}"}
    asks_reader, sessions_reader = scene_calls.AskCache(), scene_calls.SessionCache()
    core = None if demo else scene_work.Core(repo)
    live_reader = scene_calls.LiveStates(sessions_reader, core=core.checkout if core.checkout and core.is_source() else None) if operator and not demo else None   # sem --operator, só o retrato
    work_reader = scene_work.Reader(repo) if operator and not demo else None
    if work_reader and work_reader.core.checkout:
        import scene_live   # só aqui: sem --operator, nem o módulo que chama o GitHub é carregado
        work_reader.live = scene_live.Live(work_reader.core)
    if work_reader:
        work_reader.provider = scene_work.provider_id(work_reader.core)
        work_reader.sessions = live_reader   # o card declarado só conta com a sessão viva: as mesmas listas, sem outra leitura
    last_live, asked = [None], [None]   # asked: os sinais já lidos, para a rota dos pedidos só reler o que mudou
    memory, lock = {}, threading.Lock()   # quem o discover já viu (SAC-1513): só neste processo

    def scene_json(result):
        """A cena que o visor desenha: a declarada mais a gerada pelo discover, com a rev dela (o ETag e a scene_rev)."""
        body = public_scene(adapter_baton_pulse.effective_scene(scene, result))
        body["rev"] = hashlib.sha256(_json_bytes(body, sort_keys=True)).hexdigest()[:16]
        return body

    def state_payload(calls=True, notes=None):
        try:
            now, live = time.time(), None   # uma hora só: a lista não pode vencer entre a leitura e a resolução
            if live_reader and calls:   # fora da trava: a primeira leitura pode levar 1 s
                live = last_live[0] = live_reader(now)
            live = live or last_live[0]   # o /api/scene não lê a lista: usa a do último estado, para as duas rotas darem a mesma cena
            with lock:
                result, refusal = adapter_baton_pulse.resolve(scene, tsv_path, now=now, memory=memory, live=live, notes=notes)
        except Exception as exc:  # noqa: BLE001
            # Falha do adaptador não derruba a rota (KG-76): o .meta fora de UTF-8 levantava UnicodeDecodeError aqui e
            # o socketserver fechava a conexão sem resposta. Hoje o adaptador trata esse caso; esta rede pega o próximo
            # que ninguém previu, e o visor mostra «não medido» com o motivo em vez de ficar sem ponto ao vivo.
            result, refusal = {"scene": scene.get("id"), "source": "baton-pulse", "status": "unmeasured",
                               "reason": f"o adaptador falhou ao ler o retrato ({type(exc).__name__})",
                               "rev": None, "at": None, "age_s": None, "attention": 0, "actors": []}, None
        if refusal:
            result = {"scene": scene.get("id"), "source": "baton-pulse", "status": "refused", "reason": refusal,
                      "rev": None, "at": None, "age_s": None, "attention": 0, "actors": []}
        if not calls:   # o /api/scene só quer os postos: não espera as fontes do calls
            return result
        seats = set()
        try:
            result["calls"] = scene_calls.project(scene, result, census, salt=salt, operator=operator, demo=demo, asks_reader=asks_reader,
                                                  sessions_reader=sessions_reader, seats=seats, own=core and core.slug)
            scene_calls.light(result, seats)
        except Exception as exc:  # a rota sempre responde (noqa: BLE001; e a falha nunca passa por «nada espera você»)
            result["calls"] = scene_calls.unmeasured(f"a projeção falhou ({type(exc).__name__})")
        try:
            result["work"] = scene_work.project(scene, result, census, demo=demo, operator=operator, salt=salt, reader=work_reader)
        except Exception as exc:  # como no calls (noqa: BLE001)
            result["work"] = scene_work.unmeasured(f"a projeção do trabalho falhou ({type(exc).__name__})")
        result["scene_rev"] = scene_json(result if not refusal else None)["rev"]
        result["view"], result["view_reason"] = view_of(result)
        # a revisão cobre os bytes do retrato E o veredito sobre eles (um arquivo que envelhece muda a rev)
        # com mais de uma fonte, a rev do adaptador já cobre o estado e a hora de cada uma
        own = "" if result.get("sources") else f"|{result['status']}|{result.get('at')}"
        result["rev"] = hashlib.sha256(f"{result.get('rev')}{own}|{scene_calls.signature(result['calls'])}|{scene_work.signature(result['work'])}".encode("utf-8", "backslashreplace")).hexdigest()[:32]
        result["work"].pop("unseated", None)   # só a revisão o usa: quem lê o bloco tem o contrato fechado, e um campo novo o derruba
        return result

    def view_of(result):
        """O que o visor desenha (KG-129): error vence empty, que vence ready. O motivo vai em pt-BR, para a tela."""
        if result["status"] == "refused" or str(result.get("reason", "")).startswith("o adaptador falhou"):
            return "error", result.get("reason") or "o retrato foi recusado"
        if not (scene.get("actors") or result.get("actors")):
            return "empty", "a cena não tem atores: declare ao menos um em actors"
        if result["status"] != "unmeasured" and not any(a.get("matches") for a in result.get("actors") or []):
            return "empty", "nenhum ator casou uma linha do retrato: confira o binding de cada um"
        return "ready", ""

    class Handler(http.server.BaseHTTPRequestHandler):
        live = work_reader.live if work_reader else None   # quem sobe o servidor o fecha
        server_version = "onion-scene/1"
        sys_version = ""

        def log_message(self, fmt, *args):  # calado por padrão; a bancada lê os códigos de status, não o log
            if os.environ.get("ONION_SCENE_LOG"):
                sys.stderr.write("scene-server: " + (fmt % args) + "\n")

        def parse_request(self):
            if not super().parse_request():
                return False
            if self.request_version == "HTTP/0.9":   # o HTTP/0.9 não tem cabeçalhos, o CSP não viajaria: recusado
                self.send_error(400, "HTTP/0.9 is not served")
                return False
            if self.command not in ("GET", "HEAD"):
                self._send(405, b'{"error":"read only: GET or HEAD"}', "application/json", extra={"Allow": "GET, HEAD"})
                return False
            # dois (ou nenhum) Host: o get() leria só o primeiro, e um proxy na frente pode ler o outro (KG-159). Recusa
            # antes de julgar qual vale, com os mesmos cabeçalhos de segurança e o JSON curto dos outros erros
            if len(self.headers.get_all("Host") or []) != 1:
                self._send(400, b'{"error":"exactly one Host header"}', "application/json", extra={"Connection": "close"})
                return False
            if self.headers.get("Host", "") not in allowed_hosts:
                self._send(403, b'{"error":"open the loopback address printed by the server"}', "application/json")
                return False
            return True

        def send_error(self, code, message=None, explain=None):
            # os erros da biblioteca (400 de linha ruim, 414, 431, 505) saem do parse_request e do handle_one_request
            # antes do _send e da checagem de Host; eles também saem pelo _send, e toda resposta leva o CSP
            # (o protocol_version fica em HTTP/1.0: uma requisição por conexão, e um corpo não lido nunca desalinha a próxima)
            self.log_error("code %d, message %s", code, message)
            short = self.responses.get(code, ("error",))[0]
            self._send(code, json.dumps({"error": short}).encode("utf-8"), "application/json", extra={"Connection": "close"})

        def _cached(self, body, ctype):
            """Corpo estável (arquivo do visor, /api/scene): ETag forte do corpo como vai, gzip se o cliente aceita, e 304
            quando o If-None-Match já tem a mesma versão (KG-129)."""
            zipped = len(body) >= GZIP_MIN and self._accepts_gzip()
            tag = '"' + hashlib.sha256(body).hexdigest()[:32] + ('-gz"' if zipped else '"')
            extra = {"ETag": tag, "Vary": "Accept-Encoding"}
            # comparação fraca (RFC 9110 §13.1.2): o W/ não conta, e o * casa com qualquer versão
            seen = [t.strip() for t in self.headers.get("If-None-Match", "").split(",")]
            if "*" in seen or tag in [t[2:] if t.startswith("W/") else t for t in seen]:
                return self._send(304, b"", ctype, extra=extra, cache="no-cache")
            if zipped:
                body = gzip.compress(body, mtime=0)
                extra["Content-Encoding"] = "gzip"
            return self._send(200, body, ctype, extra=extra, cache="no-cache")

        def _accepts_gzip(self):
            for part in self.headers.get("Accept-Encoding", "").split(","):
                name, _, params = part.strip().partition(";")
                if name.strip().lower() == "gzip":
                    q = params.strip().lower()
                    return not (q.startswith("q=") and q[2:].strip() in ("0", "0.0", "0.00", "0.000"))
            return False

        def _send(self, code, body, ctype, extra=None, cache="no-store"):
            if self.request_version == "HTTP/0.9":   # a resposta HTTP/0.9 não tem cabeçalhos: responde em HTTP/1.0 para eles saírem
                self.request_version = "HTTP/1.0"
            self.answered = True
            self.send_response(code)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", cache)
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("Content-Security-Policy", CSP)
            for k, v in (extra or {}).items():
                self.send_header(k, v)
            self.end_headers()
            # a 505 (e os 400 da primeira linha) saem do parse_request antes de o self.command existir: o método vem então
            # da linha de requisição, partida em qualquer branco como a biblioteca faz (tab ou branco inicial ainda nomeiam
            # o HEAD); a linha vazia não tem método
            words = (getattr(self, "requestline", "") or "").split(None, 1)
            method = self.command or (words[0] if words else "")
            if method != "HEAD":
                self.wfile.write(body)

        def do_HEAD(self):
            self.do_GET()

        answered = False   # HTTP/1.0: um pedido por objeto

        def do_GET(self):
            try:
                self._route()
            except Exception as exc:  # rede para o que ninguém previu (noqa: BLE001); com a resposta já começada, só resta fechar
                if self.answered:
                    raise
                self.log_error("%s", type(exc).__name__)
                self._send(500, _json_bytes({"error": f"internal: {type(exc).__name__}"}), "application/json")

        def _route(self):
            url = urllib.parse.urlsplit(self.path)
            if url.path in ALIASES:
                target = ALIASES[url.path] + (f"?{url.query}" if url.query else "")
                # o http.server lê a linha do pedido em latin-1: o Location devolve os mesmos bytes, e o JSON leva o texto em UTF-8
                moved = target.encode("latin-1").decode("utf-8", "replace")
                return self._send(301, json.dumps({"moved": moved}).encode("utf-8"), "application/json", extra={"Location": target})
            if url.path in STATIC:
                name, ctype = STATIC[url.path]
                try:
                    with open(os.path.join(VIEWER, name), "rb") as fh:
                        body = fh.read()
                except OSError as exc:   # arquivo do visor sumiu ou não se lê: 500 com o nome, nunca a conexão fechada
                    return self._send(500, json.dumps({"error": f"viewer file unreadable: {name} ({type(exc).__name__})"}).encode(),
                                      "application/json")
                return self._cached(body, ctype)
            if url.path == "/api/scene":
                payload = state_payload(calls=False) if scene.get("discover") else None
                body = scene_json(payload if payload and payload.get("status") != "refused" else None)
                return self._cached(_json_bytes(body), "application/json; charset=utf-8")
            if url.path == "/api/state":
                payload = state_payload()
                # polling condicional (KG-116): o cliente manda ?sig=<a revisão que tem>; igual à atual, a resposta não leva
                # corpo de estado, só a idade do retrato (a frase ao vivo «há N s» a usa). sig diferente ou ausente: o estado
                # inteiro, com a revisão nova em "rev". Status novo muda a revisão, então o ramo same nunca esconde um status.
                sig = urllib.parse.parse_qs(url.query).get("sig", [""])[0]
                if sig and sig == payload["rev"]:
                    calls_ages = [s["age_s"] for s in payload["calls"]["sources"]]
                    work_ages = [s["age_s"] for s in payload["work"]["sources"]]
                    live_age = {"live_age_s": payload["live"]["age_s"]} if payload.get("live") else {}
                    ages = {k: v.get("age_s") for k, v in (payload.get("sources") or {}).items()}
                    payload = {"same": True, "age_s": payload.get("age_s"), **({"ages": ages} if ages else {})}
                    payload.update(live_age)
                    payload["calls_ages"] = calls_ages
                    if operator:   # sem ele, a resposta curta é a que o visor já lia
                        payload["work_ages"] = work_ages
                return self._send(200, _json_bytes(payload), "application/json; charset=utf-8")
            if url.path == "/api/work/cards" and work_reader:   # sem --operator, cai no 404 de qualquer caminho
                now, notes = time.time(), []
                payload = scene_work.card_list(scene, state_payload(False, notes), work_reader, now, notes)
                if urllib.parse.parse_qs(url.query).get("sig", [""])[0] == payload["rev"]:
                    payload = {"same": True, "age_s": scene_work.list_age(payload["as_of"], now),
                               "ages": {s["id"]: scene_work.list_age(s["as_of"], now) for s in payload["sources"]}}
                return self._send(200, _json_bytes(payload), "application/json; charset=utf-8")
            if url.path == "/api/work/deliveries" and work_reader:
                now, notes = time.time(), []
                payload = scene_work.deliveries(scene, state_payload(False, notes), work_reader, now, notes)
                if urllib.parse.parse_qs(url.query).get("sig", [""])[0] == payload["rev"]:
                    payload = {"same": True, "age_s": scene_work.list_age(payload["measured_at"], now), "ages": {s["station"]: s["age_s"] for s in payload["sources"]}}
                return self._send(200, _json_bytes(payload), "application/json; charset=utf-8")
            if url.path == "/api/work/forecasts" and work_reader:
                payload = scene_forecasts.forecasts()
                if urllib.parse.parse_qs(url.query).get("sig", [""])[0] == payload["rev"]:
                    payload = {"same": True, "as_of": payload["as_of"]}
                return self._send(200, _json_bytes(payload), "application/json; charset=utf-8")
            if url.path == "/api/work/requests" and work_reader:
                import session_signal   # só aqui: sem --operator, nem o módulo que lê os sinais é carregado
                refs = urllib.parse.parse_qs(url.query, keep_blank_values=True).get("card", [])   # card= vazio também conta
                if len(refs) != 1:
                    return self._send(400, b'{"error":"exactly one card"}', "application/json")
                try:
                    payload, asked[0] = session_signal.card_requests(refs[0], asked[0])
                except session_signal.Fail as exc:
                    return self._send(400 if exc.rc == 2 else 500, _json_bytes({"error": "bad card" if exc.rc == 2 else "request registry unreadable"}), "application/json")
                return self._send(200, _json_bytes(payload), "application/json; charset=utf-8")
            return self._send(404, b'{"error":"not found"}', "application/json")

    return Handler


def main(argv):
    scene_path, tsv, port, demo, census, operator, repo = None, None, 4180, False, None, False, None
    it = iter(argv)
    try:
        for a in it:
            if a == "--scene":
                scene_path = next(it)
            elif a == "--tsv":
                tsv = next(it)
            elif a == "--calls":
                census = next(it)
            elif a == "--repo":
                repo = next(it)
            elif a == "--operator":
                operator = True
            elif a == "--port":
                port = int(next(it))
                if not 0 <= port <= 65535:  # fora da faixa: uso errado (rc 2), nunca o OverflowError do bind
                    raise ValueError(port)
            elif a == "--demo":
                demo = True
            else:
                raise ValueError(a)
    except (StopIteration, ValueError):
        print(__doc__, file=sys.stderr)
        return 2
    if demo:
        scene_path = scene_path or os.path.join(HERE, "demo", "scene.demo.yaml")
        tsv = tsv or os.path.join(HERE, "demo", "pulse-latest.demo.tsv")
    if not scene_path:
        print(__doc__, file=sys.stderr)
        return 2
    try:
        scene = scene_lint.load_yaml(scene_path)
        with open(scene_lint.SCHEMA_PATH, encoding="utf-8") as fh:
            defects = scene_lint.lint(scene, json.load(fh))
    except Exception as exc:
        print(f"scene-server: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    if defects:
        for c, p, m in defects:
            print(f"scene-lint: {c} {p}: {m}", file=sys.stderr)
        print("scene-server: the scene has defects; fix them before serving", file=sys.stderr)
        return 1
    tsv = tsv or adapter_baton_pulse.default_tsv()
    try:
        httpd = http.server.ThreadingHTTPServer((BIND, port), http.server.BaseHTTPRequestHandler)
    except OSError as exc:
        # porta ocupada ou proibida: uma linha legível e rc 2 (não mediu), nunca o traceback (achado 6 do SAC-1154)
        print(f"scene-server: NOT MEASURED: a porta {port} em {BIND} não abriu ({exc.strerror or type(exc).__name__}); "
              "escolha outra com --port", file=sys.stderr)
        return 2
    # --port 0 deixa o sistema escolher (a bancada usa); a lista de Host tem de nomear a porta de fato aberta
    httpd.RequestHandlerClass = make_handler(scene, tsv, httpd.server_address[1], census, operator, demo,
                                             scene_calls.SALT if demo else scene_calls.shared_salt(), repo)
    if httpd.RequestHandlerClass.live:   # o SIGTERM do systemd fecha como o Ctrl+C: sem isto o `gh` em curso ficaria para trás
        signal.signal(signal.SIGTERM, signal.default_int_handler)
    print(f"scene-server: http://{BIND}:{httpd.server_address[1]}/ (read only; snapshot {tsv})", flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        if httpd.RequestHandlerClass.live:
            httpd.RequestHandlerClass.live.close()
        httpd.server_close()
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
