#!/usr/bin/env python3
r"""scene_viewer_check.py: guarda estática dos visores da cena (SAC-1211).

Uso:
  python3 -I scene_viewer_check.py [<pasta-do-viewer>]      (padrão: viewer/ ao lado deste arquivo)

Regras (cada uma tem caso e mutante em run_scene_selftests):
  external-url     o visor nunca depende de serviço externo (nada de CDN). A guarda lê o VALOR INTEIRO de cada string entre
                   aspas (atributo, literal de JS ou de CSS, até a aspa que fecha, sem teto) e de cada valor sem aspas de
                   atributo que busca recurso ou de url(): tira «\t», «\r» e «\n» (o navegador os remove), decodifica as
                   entidades HTML nos *.html (html.unescape), tira o branco e o controle iniciais (U+0000..U+0020) e só
                   então julga. Valor que começa com «//», «\\», «/\», «\/» ou «///» conta sempre como externo (o
                   visor não tem motivo para o relativo ao protocolo); valor que começa com esquema («http:»,
                   «https:host», «ftp:», «data:», …) conta como externo se o host não for exatamente 127.0.0.1, localhost
                   ou [::1] (palavra seguida de «: » e espaço é prosa, não esquema). O host sai do parse WHATWG (o separador aceita «/» e
                   «\», o userinfo cai no último «@») e falha FECHADO: «\», «%», «&», «)», espaço ou outro caractere fora
                   do alfabeto de host na autoridade (o host então dependeria de quem lê o texto) conta como externo, e
                   o «]» de um literal IPv6 tem de fechar o host ou vir antes de «:» («[::1].evil.example» é externo).
                   O valor de srcdoc (depois do html.unescape) é outro documento HTML e é varrido de novo como HTML,
                   até 8 níveis; srcdoc mais fundo que isso é defeito. O achado de dentro pode sair repetido no nível
                   de fora (o texto de dentro segue no de fora): barulho, nunca omissão.
                   Valem ainda: URL http(s)/ws(s) em qualquer lugar (comentário incluso), «//host» ou «\\host» em src,
                   href, (form)action, poster, data, background, ping, (image)srcset, url() e import, o literal «'//»,
                   «"//» ou «`//» nos .js e no script inline do HTML, e nenhum WebSocket/EventSource nos visores (no
                   scene3d.js quem barra é o 3d-own-state). A única URL aceita fora do loopback é o namespace XML do SVG,
                   e só como argumento de createElementNS ou numa declaração const/let/var *NS: um identificador que o
                   navegador nunca busca.
                   LIMITE: a guarda pega o descuido textual; a barreira contra serviço externo é o CSP do scene_server,
                   que a bancada confere em toda resposta. Ficam de fora URL montada por concatenação ou template, escape
                   de JS ou CSS no esquema ou no separador («htt\x70://», «\2f» em CSS, «https:\/\/» em JS), URL sem
                   aspas quebrada por tab ou linha e «<meta http-equiv=refresh>».
  core-own-state   o scene-core.js não usa fetch, XMLHttpRequest, WebSocket, EventSource, sessionStorage, indexedDB, sendBeacon,
                   Image, Worker, eval, Function, import() nem acesso por colchete a window/self/globalThis/navigator; só
                   window.localStorage, e toda chave de getItem/setItem é AUDIO_KEY (const AUDIO_KEY = 'onion-scene-audio'), KG-125
  3d-own-state     o scene3d.js lê a cena só por /api/scene e /api/state (exatamente um «fetch(» no arquivo, e todo
                   getJSON('…') aponta para essas rotas), não guarda estado próprio (storage, socket ou import dinâmico) e
                   nunca deriva a aparência do ator de outra coisa que não a função de estado do adaptador: nada de
                   scene.states, binding, stale_after ou nomes de classe medida, e a pose vem do visual do ator.
                   LIMITE: a guarda não vê pose derivada de a.class; ela confere que o trecho da pose lida do visual
                   aparece uma vez.
  shared-describe  o 2D e o 3D descrevem o que espera o dono pela MESMA função (KG-114, I_V_ONE_STATUS_TWO_RENDERS): o
                   scene-core.js existe, os dois HTML o carregam, scene.js e scene3d.js chamam window.SceneCore.renderYourMove
                   uma vez cada e nenhum dos dois lê `needs_you` nem filtra `attention` por conta (a cápsula divergiria).
                   LIMITE: a guarda lê texto (comentários saem); um filtro escrito por outro caminho não é visto.
  shared-nav       o 2D e o 3D leem as teclas, o que mudou e o minimapa da MESMA função (KG-115, I_V_CAMERA_PRESETS_AND_KEYS,
                   I_V_MINIMAP_AS_2D, I_V_TRANSITION_CUES): scene.js e scene3d.js chamam window.SceneCore.keyAction e
                   window.SceneCore.trackMoved uma vez cada, o scene3d.js chama window.SceneCore.renderMiniMap e o index3d.html
                   traz o `<svg id="minimap"` com role=img e aria-label; nenhum dos dois tem a sua tabela de dígitos
                   (`/^[0-9]$/`) nem compara estado com o retrato anterior por conta; e o scene.css desliga o pisca da
                   estação sob prefers-reduced-motion (`.station.pulse` no bloco reduce). LIMITE: a guarda lê texto; uma
                   comparação escrita por outro caminho (não `prevState.get(...) !== …state`) não é vista.
  shared-verb      o verbo do 3D (KG-130, C_OBJ_3D_IS_AESTHETIC) sai da MESMA função nos dois visores: scene.js e
                   scene3d.js chamam window.SceneCore.lightOf, roomLights, cardTrips e guide uma vez cada e cardsView ao
                   menos uma; nenhum dos dois divide a idade do retrato por conta (`age_s /`), compara cards com o
                   retrato anterior (`prevCards.has|get(`) nem corta a lista de cards à mão (`cards.slice(`). Com
                   movimento reduzido o card não voa e o caminho do foco aparece inteiro: o scene3d.js traz as duas
                   guardas de reduce, e o 2D rola sem animação. Desde a 2ª passada: age_s e stale_after não aparecem nos
                   visores fora de `state.age_s = d.age_s`; todo 'smooth' é o do ramo do reduce; e o único trips.set(
                   fica dentro do laço guardado pelo reduce. LIMITE: a guarda lê texto; a chamada dentro de uma string,
                   um 2º caminho desenhado sem o reduce e uma conta de luz com outros nomes não são vistos, e o voo e o
                   caminho no navegador só a bancada com navegador mede.
  mobile-touch     a interação e o celular (KG-128): scene.js e scene3d.js chamam window.SceneCore.liveLine (a faixa de uma
                   linha) e firstTab (o 1º Tab no 1º ator) uma vez cada, e nenhum dos dois escreve `state.reason` (o motivo
                   chega à faixa só pelo liveLine, que o manda ao detalhe); o scene3d.js tira a câmera de gesto do SceneCore
                   (camPan, camZoom, wheelFactor, pinchFactor, fitOf) e não escuta ponteiro nem roda no canvas (no celular
                   os rótulos cobrem o chão: o gesto é do palco); com tour no 3D, o gesture() chama stopTour() (quem
                   arrasta toma o controle, senão a parada seguinte puxa a câmera de volta). Os dois HTML trazem `id="live-detail"` e
                   `class="keys-text"`, e o h1 não tem tabindex. No scene.css o .stage tem touch-action: none, o bloco
                   `@media (max-width: 480px)` esconde o texto das teclas, faz do painel uma gaveta (position: fixed), deixa o
                   «próximo passo» encolher numa linha com os botões do tour (.nextstep flex com min-width: 0), não
                   esconde o minimapa, e todo seletor com fonte abaixo de 12 px fora dele é sobrescrito lá com 12 px ou
                   mais. LIMITE: a guarda lê texto; a fonte encolhida por transform, por escala do SVG ou por seletor mais
                   específico não é vista (a medida no navegador é do roteiro CDP do KG-128), e o gesto sem voo nem
                   inércia é dito no comentário do scene3d.js, não conferido.
  3d-no-fallback   o scene3d.js cai no 2D (location.replace para /?3d=no-webgl) quando falta WebGL e para /?3d=shader quando
                   o shader não compila ou não liga, e o 2D (scene.js) lê esses mesmos parâmetros para avisar, cada um com
                   o seu texto (falha de shader não é «sem WebGL»); o mesmo para o contexto perdido (/?3d=context-lost).
                   As âncoras são contadas no JS depois de um stripper de comentários simples, que não é um tokenizador.
                   LIMITE: o stripper não tokeniza literal de regex nem `${}` aninhado; âncora dentro de string conta. Um
                   comentário comum some, mas o que fica atrás de um literal de regex com aspa («/"/») sobrevive (r8).
                   Esta é a metade estática; a bancada também mede a queda num navegador headless quando há um.

Saída: 0 limpo · 1 ao menos um defeito (uma linha por defeito: «viewer-check: <código> <arquivo>: <mensagem>», em inglês,
contrato de máquina) · 2 não mediu (pasta, scene3d.js ou scene.js ausente, ou arquivo ilegível).
"""
import html
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
LOOPBACK = {"127.0.0.1", "localhost", "[::1]"}
NAMESPACES = {"http://www.w3.org/2000/svg"}   # identificadores, nunca buscados
URL_RE = re.compile(r"(?:https?|wss?):[/\\]{2}[^\s'\"`)<>]+", re.I)   # WHATWG: «/» e «\» valem como separador
PROTO_RELATIVE_RE = re.compile(r"""(?:\b(?:src|href|(?:form)?action|poster|data|background|ping)\s*=\s*["']?|url\(\s*["']?|@import\s*["']|\bfrom\s*["']|import\(\s*["'])[/\\]{2}""", re.I)
SRCSET_RE = re.compile(r"""\b(?:image)?srcset\s*=\s*(?:(["'])(?:(?:(?!\1)[^,])*,)*)?\s*[/\\]{2}""", re.I)   # em qualquer candidato
JS_PROTO_RELATIVE_RE = re.compile(r"""["'`][/\\]{2}""")   # fetch('//host'), fetch('///host'), fetch('\\\\host'): nada se exige depois
SOCKET_RE = re.compile(r"\b(?:WebSocket|EventSource)\b")   # o visor só faz polling em /api/state
HOST_SAFE_RE = re.compile(r"[A-Za-z0-9.\-_:\[\]@]*")   # alfabeto da autoridade; fora dele, o host não é lido, falha fechado
SCHEME_RE = re.compile(r"[A-Za-z][A-Za-z0-9+.\-]*:(?=[^\s]|$)")   # começo de valor com esquema (RFC 3986); «Atrasada: …» é prosa
SLASHES_START_RE = re.compile(r"[/\\]{2}")   # «//», «\\», «/\», «\/», «///»: relativo ao protocolo
LIST_ATTR_RE = re.compile(r"\b(?:ping|(?:image)?srcset)\s*=\s*$", re.I)   # atributos cujo valor é uma lista de URLs
NS_CONTEXT_RE = re.compile(r"(?:\bcreateElementNS\s*\(|\b(?:const|let|var)\s+[\w$]*NS\s*=)\s*$")   # onde o namespace vale: createElementNS(… ou const *NS =
FORBIDDEN_3D = [
    (re.compile(r"\b(?:XMLHttpRequest|WebSocket|EventSource|localStorage|sessionStorage|indexedDB)\b"), "keeps or fetches state outside /api/state"),
    (re.compile(r"\bimport\s*\("), "dynamic import"),
    (re.compile(r"\bscene\.states\b"), "reads scene.states: the look must come from the actor's state function"),
    (re.compile(r"\bbinding\b"), "reads a binding: resolving classes is the adapter's job"),
    (re.compile(r"\bstale_after\b"), "computes staleness: the adapter's status says it"),
    (re.compile(r"\b(?:ACTIVE|IDLE_WITH_QUEUE|IDLE_WITH_BACKLOG|IDLE_NO_QUEUE|UNREACHABLE|PARKED|PARK_UNMEASURED)\b"), "names a measured class"),
]
CORE_FORBIDDEN = re.compile(r"\b(?:fetch|XMLHttpRequest|WebSocket|EventSource|sessionStorage|indexedDB|sendBeacon|Image|Worker|SharedWorker|eval|Function)\b"
                            r"|\bimport\s*\(|\b(?:window|self|globalThis|navigator)\s*\[")   # o core compartilhado não busca nem guarda estado (KG-125)
AUDIO_KEY_DEF = "const AUDIO_KEY = 'onion-scene-audio';"   # a única chave de storage permitida, nomeada na KB
FALLBACK_CALL = "if (!gl) { fallback2D(); return; }"
FALLBACK_DEF = "function fallback2D(reason = 'no-webgl') { location.replace(`/?3d=${reason}`); }"   # a queda é a definição, não um texto solto
POSE_FROM_VISUAL = "const v = a.visual || {}, pose = v.pose || 'away'"
FALLBACK_ANNOUNCE = "fell === 'no-webgl'"   # o 2D lê o MESMO parâmetro que o 3D manda
FALLBACK_SHADER = "{ fallback2D('shader'); return; }"   # shader ou link falho: motivo próprio, nunca «sem WebGL»
SHADER_ANNOUNCE = "fell === 'shader'"
FALLBACK_CONTEXT = "fallback2D('context-lost')"   # contexto perdido sem restauração: motivo próprio
CONTEXT_ANNOUNCE = "fell === 'context-lost'"
FELL_GATE = "if (fell === 'no-webgl' || fell === 'shader' || fell === 'context-lost') {"   # o aviso abre para os três motivos
FELL_TEXT_USE = "note.textContent = FELL_TEXT[fell];"   # cada motivo tem o seu texto, e o aviso usa o do motivo
SHARED_CALL = "window.SceneCore.renderYourMove("   # a cápsula, a lista e o botão saem do scene-core.js nos dois visores
SHARED_OWN = re.compile(r"\bneeds_you\b|\.filter\(\s*\w+\s*=>\s*\w+\.attention\b")   # derivar a fila do dono por conta própria
SHARED_SCRIPT = '<script defer src="/scene-core.js"></script>'
NAV_CALLS = ("window.SceneCore.keyAction(", "window.SceneCore.trackMoved(")
NAV_OWN = re.compile(r"/\^\[0-9\]\$/|\bprev\w*\.get\([^)]*\)\s*!==\s*\w+\.state\b")   # tabela de dígitos ou diff de estado por conta própria
MINIMAP_SVG = '<svg id="minimap"'
VERB_ONCE = ("window.SceneCore.lightOf(", "window.SceneCore.roomLights(", "window.SceneCore.cardTrips(", "window.SceneCore.guide(")
VERB_SOME = "window.SceneCore.cardsView("
VERB_OWN = re.compile(r"\bage_s\s*/|\bprevCards\.(?:has|get)\(|\bcards\)?\s*(?:\|\|\s*\[\]\)?)?\s*\.slice\(")   # luz, diff ou teto feitos à mão
VERB_REDUCED_3D = ("if (!reduced.matches) for (const id of tr.arriving)", "shown = reduced.matches ? N :")   # sem voo e caminho inteiro
VERB_REDUCED_2D = "behavior: reduced.matches ? 'auto' : 'smooth'"
VERB_AGE_OK = "state.age_s = d.age_s"   # o único uso de age_s num visor: a idade nova do poll; a conta é do lightOf
VERB_AGE = re.compile(r"\bage_s\b|\bstale_after\b")
VERB_SMOOTH = re.compile(r"""['"`]smooth['"`]""")   # aspas simples, duplas e crase
VERB_TRIP_SET = "trips.set("
# KG-128 (fatia 10, interação e celular)
TOUCH_ONCE = ("window.SceneCore.liveLine(", "window.SceneCore.firstTab(")   # os dois visores, uma vez cada
MOUSE_3D = ("e.pointerType === 'mouse' && e.button !== 0", "e.pointerType === 'mouse' && !e.buttons")   # só o botão esquerdo arrasta, e o botão solto solta o ponteiro
TOUCH_3D = ("window.SceneCore.camPan(", "window.SceneCore.camZoom(", "window.SceneCore.wheelFactor(", "window.SceneCore.pinchFactor(", "window.SceneCore.fitOf(")
TOUCH_OWN = re.compile(r"\bstate\.reason\b|\bcanvas\.addEventListener\(\s*['\"](?:pointer\w*|wheel)['\"]")   # motivo na faixa à mão; gesto só no canvas
MOBILE_MEDIA = "@media (max-width: 480px)"
THREE_COLUMN_NEED = ("body.three { display: flex; flex-direction: column; height: 100svh; }", "body.three main { flex: 1; min-height: 0;")   # fora do bloco do celular: o 3D cabe na tela em qualquer largura
MOBILE_NEED = ("touch-action: none", )   # no scene.css, fora do bloco do celular (o palco inteiro)
MOBILE_BLOCK_NEED = (".keys .keys-text { display: none; }", ".panel, body.three .panel { position: fixed;",
                     ".nextstep { flex: 1 1 0; min-width: 0;")
MIN_FONT_PX = 12
FELL_TEXT_KEYS = ("'no-webgl': '", "'shader': '", "'context-lost': '")


def strip_js_comments(src):
    """O JS sem comentários («//…» e «/*…*/»), com strings e templates intactos. Não é tokenizador: literal de regex e
    `${}` aninhado não são lidos, e o texto dentro de string conta (LIMITE declarado no topo)."""
    out, i, n, quote = [], 0, len(src), None
    while i < n:
        c = src[i]
        if quote:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(src[i + 1]); i += 2; continue
            if c == quote:
                quote = None
            i += 1; continue
        if c in "'\"`":
            quote = c; out.append(c); i += 1; continue
        if src.startswith("//", i):
            j = src.find("\n", i); i = n if j < 0 else j; continue
        if src.startswith("/*", i):
            j = src.find("*/", i + 2); i = n if j < 0 else j + 2; out.append(" "); continue
        out.append(c); i += 1
    return "".join(out)


C0_AND_SPACE = "".join(map(chr, range(0x21)))   # o parse de URL tira U+0000..U+0020 do começo do valor (WHATWG)
UNQUOTED_RE = re.compile(r"""(?:\b(?:src|href|(?:form)?action|poster|data|background|ping|(?:image)?srcset)\s*=\s*|url\(\s*)([^\s"'`>)]+)""", re.I)


def quoted_values(text, is_html):
    """Cada string entre aspas, lida a partir de TODA aspa (abertura ou não: um apóstrofo da prosa não esconde a URL
    que vem depois). Devolve (início, valor normalizado): entidades HTML decodificadas nos *.html, depois sem «\t\r\n»
    e sem o branco e o caractere de controle iniciais (U+0000..U+0020), como o parse de URL faz em qualquer contexto."""
    for i, q in enumerate(text):
        if q not in "'\"`":
            continue
        close = text.find(q, i + 1)
        if close < 0:
            continue
        val = text[i + 1:close]
        if is_html:
            val = html.unescape(val)
        yield i, re.sub(r"[\t\r\n]", "", val).lstrip(C0_AND_SPACE)


def unquoted_values(text, is_html):
    """Valor SEM aspas de atributo que busca recurso e de url(): «src=https:host», «url(https:host)»."""
    for m in UNQUOTED_RE.finditer(text):
        val = html.unescape(m.group(1)) if is_html else m.group(1)
        yield m.start(1), val.lstrip(C0_AND_SPACE)


def ns_allowed(text, quote_at, url):
    """O namespace do SVG só vale como argumento de createElementNS ou valor de uma constante *NS."""
    return url in NAMESPACES and bool(NS_CONTEXT_RE.search(text[max(0, quote_at - 80):quote_at]))


def value_is_external(val):
    """Julga um valor inteiro: começa com esquema ou com duas barras (de qualquer lado) e o host não é exatamente o
    loopback. None quando o valor não é URL com autoridade (caminho relativo, texto)."""
    if SLASHES_START_RE.match(val):
        return True   # relativo ao protocolo: o visor não tem motivo para usá-lo, nem para o loopback
    m = SCHEME_RE.match(val)
    if not m:
        return None
    return host_of(val) not in LOOPBACK


def host_of(url):
    """O host pelo parse WHATWG: depois do esquema, toda barra («/» ou «\») cai; a autoridade vai até «/», «?» ou «#»;
    o userinfo cai no último «@». Fora do alfabeto de host na autoridade («\», «%», «&», «)», espaço…): None."""
    m = SCHEME_RE.match(url)
    if not m:
        return None
    rest = url[m.end():].lstrip("/\\")
    auth = re.split(r"[/?#]", rest, maxsplit=1)[0]
    if not auth or not HOST_SAFE_RE.fullmatch(auth):
        return None   # «\» (WHATWG o lê como «/», JS e CSS como escape), «%» ou «&»: o host depende do leitor, falha fechado
    host = auth.rsplit("@", 1)[-1]   # «http://localhost:80@evil.example/» vai a evil.example: o userinfo cai primeiro
    if host.startswith("["):
        literal, close, after = host.partition("]")
        if not close or (after and not after.startswith(":")):
            return None   # «[::1].evil.example»: o «]» tem de fechar o host ou vir antes da porta, senão falha fechado
        return literal + "]"
    return host.split(":", 1)[0].lower()


SRCDOC_MAX_DEPTH = 8   # srcdoc dentro de srcdoc além disso é defeito, nunca recursão sem teto (1100 níveis = RecursionError)
SRCDOC_RE = re.compile(r"""\bsrcdoc\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'`>]+))""", re.I)


def scan_external(name, text, is_html, defects, depth=0):
    """A regra external-url sobre um texto. Nos *.html, o valor de cada srcdoc (depois do html.unescape) é outro
    documento HTML: ele é varrido de novo, como HTML, até não sobrar srcdoc aninhado; além de SRCDOC_MAX_DEPTH
    níveis, o aninhamento é ele mesmo um defeito (o visor não tem motivo para isso)."""
    if is_html:
        for m in SRCDOC_RE.finditer(text):
            if depth >= SRCDOC_MAX_DEPTH:
                defects.append(("external-url", name, f"srcdoc nested deeper than {SRCDOC_MAX_DEPTH} levels: not read, counted as external"))
                break
            inner = html.unescape(next(g for g in m.groups() if g is not None))
            scan_external(f"{name} (srcdoc)", inner, True, defects, depth + 1)
    seen = set()
    for at, val in list(quoted_values(text, is_html)) + list(unquoted_values(text, is_html)):
        # ping e (image)srcset levam uma lista: cada item é um valor inteiro
        items = re.split(r"[\s,]+", val) if LIST_ATTR_RE.search(text[max(0, at - 40):at]) else [val]
        for item in items:
            if value_is_external(item) and not ns_allowed(text, at, item) and item not in seen:
                seen.add(item)
                defects.append(("external-url", name, f"external URL {item!r}: the viewer must not depend on an external service"))
    for m in URL_RE.finditer(text):
        url = m.group(0).rstrip(".,;")
        quote_at = m.start() - 1 if m.start() and text[m.start() - 1] in "'\"`" else m.start()
        if url in seen or ns_allowed(text, quote_at, url) or host_of(url) in LOOPBACK:
            continue
        defects.append(("external-url", name, f"external URL {url!r}: the viewer must not depend on an external service"))
    for rx in (PROTO_RELATIVE_RE, SRCSET_RE) + ((JS_PROTO_RELATIVE_RE,) if is_html or name.endswith(".js") else ()):
        for m in rx.finditer(text):
            defects.append(("external-url", name, f"protocol-relative reference near {text[m.start():m.end() + 30]!r}"))
    if name != "scene3d.js" and not name.endswith(".css"):   # o scene3d.js já responde por isso em 3d-own-state
        for m in SOCKET_RE.finditer(text):
            defects.append(("external-url", name, f"{m.group(0)!r}: the viewer only polls /api/state, it opens no socket or stream"))


def check(viewer):
    defects = []
    names = sorted(n for n in os.listdir(viewer) if n.endswith((".html", ".js", ".css")))
    for name in names:
        with open(os.path.join(viewer, name), encoding="utf-8") as fh:
            scan_external(name, fh.read(), name.endswith(".html"), defects)
    js3d = os.path.join(viewer, "scene3d.js")
    with open(js3d, encoding="utf-8") as fh:
        src = fh.read()
    code3d = strip_js_comments(src)
    for rx, why in FORBIDDEN_3D:
        for m in rx.finditer(src):
            defects.append(("3d-own-state", "scene3d.js", f"{m.group(0)!r}: {why}"))
    fetches = len(re.findall(r"\bfetch\s*\(", src))
    if fetches != 1:
        defects.append(("3d-own-state", "scene3d.js", f"{fetches} fetch() calls: exactly one, inside getJSON, is expected"))
    for m in re.finditer(r"\bgetJSON\(\s*(['\"`])([^'\"`]*)", src):
        if not (m.group(2).startswith("/api/scene") or m.group(2).startswith("/api/state")):
            defects.append(("3d-own-state", "scene3d.js", f"getJSON({m.group(2)!r}): only /api/scene and /api/state are read"))
    if code3d.count(POSE_FROM_VISUAL) != 1:
        defects.append(("3d-own-state", "scene3d.js", f"the pose is not read from the actor's visual ({POSE_FROM_VISUAL!r})"))
    if code3d.count(FALLBACK_CALL) != 1 or code3d.count(FALLBACK_DEF) != 1:
        defects.append(("3d-no-fallback", "scene3d.js", f"missing {FALLBACK_CALL!r} or the definition {FALLBACK_DEF!r}"))
    if code3d.count(FALLBACK_SHADER) != 1:
        defects.append(("3d-no-fallback", "scene3d.js", f"a failed shader or link does not fall back with its own reason ({FALLBACK_SHADER!r})"))
    if code3d.count(FALLBACK_CONTEXT) != 1:
        defects.append(("3d-no-fallback", "scene3d.js", f"a lost context does not fall back with its own reason ({FALLBACK_CONTEXT!r})"))
    with open(os.path.join(viewer, "scene.js"), encoding="utf-8") as fh:
        js2d = strip_js_comments(fh.read())
    if FALLBACK_ANNOUNCE not in js2d or "mode-note" not in js2d:
        defects.append(("3d-no-fallback", "scene.js", f"the 2D does not read {FALLBACK_ANNOUNCE!r} to announce the fallback"))
    if SHADER_ANNOUNCE not in js2d:
        defects.append(("3d-no-fallback", "scene.js", f"the 2D does not read {SHADER_ANNOUNCE!r}: a shader failure would read as «no WebGL»"))
    if CONTEXT_ANNOUNCE not in js2d:
        defects.append(("3d-no-fallback", "scene.js", f"the 2D does not read {CONTEXT_ANNOUNCE!r}: a lost context would go unannounced"))
    if js2d.count(FELL_GATE) != 1:
        defects.append(("3d-no-fallback", "scene.js", f"the 2D does not read every fallback reason where it announces ({FELL_GATE!r})"))
    missing = [k for k in FELL_TEXT_KEYS if k not in js2d]
    if FELL_TEXT_USE not in js2d or missing:
        defects.append(("3d-no-fallback", "scene.js", f"each fallback reason needs its own text ({FELL_TEXT_USE!r}; missing keys: {missing})"))
    core = os.path.join(viewer, "scene-core.js")
    if not os.path.isfile(core):
        defects.append(("shared-describe", "scene-core.js", "missing: the 2D and the 3D need one shared describe function"))
    else:
        with open(core, encoding="utf-8") as fh:
            ccode = strip_js_comments(fh.read())
        for m in CORE_FORBIDDEN.finditer(ccode):
            defects.append(("core-own-state", "scene-core.js", f"{m.group(0)!r}: the shared core reads nothing and keeps nothing outside /api/state, except the sound key"))
        for m in re.finditer(r"(?<!window\.)\blocalStorage\b", ccode):
            defects.append(("core-own-state", "scene-core.js", "'localStorage' only as window.localStorage (the sound preference)"))
        for m in re.finditer(r"\.(?:getItem|setItem|removeItem)\(\s*([^,)\s]*)", ccode):
            if m.group(1) != "AUDIO_KEY":
                defects.append(("core-own-state", "scene-core.js", f"storage key {m.group(1)!r}: the only key allowed is AUDIO_KEY"))
        if ccode.count(AUDIO_KEY_DEF) != 1:
            defects.append(("core-own-state", "scene-core.js", f"AUDIO_KEY must be defined once as {AUDIO_KEY_DEF!r}"))
    for html_name in ("index.html", "index3d.html"):
        hp = os.path.join(viewer, html_name)
        if os.path.isfile(hp):
            with open(hp, encoding="utf-8") as fh:
                if SHARED_SCRIPT not in fh.read():
                    defects.append(("shared-describe", html_name, f"does not load {SHARED_SCRIPT!r}"))
    for js_name, code in (("scene.js", js2d), ("scene3d.js", code3d)):
        if code.count(SHARED_CALL) != 1:
            defects.append(("shared-describe", js_name, f"does not call {SHARED_CALL!r} exactly once"))
        for m in SHARED_OWN.finditer(code):
            defects.append(("shared-describe", js_name, f"{m.group(0)!r}: derives the owner's queue itself instead of reading scene-core.js"))
    for js_name, code in (("scene.js", js2d), ("scene3d.js", code3d)):
        for call in NAV_CALLS:
            if code.count(call) != 1:
                defects.append(("shared-nav", js_name, f"does not call {call!r} exactly once"))
        for m in NAV_OWN.finditer(code):
            defects.append(("shared-nav", js_name, f"{m.group(0)!r}: keys or the moved diff written here instead of in scene-core.js"))
    for js_name, code in (("scene.js", js2d), ("scene3d.js", code3d)):
        for call in VERB_ONCE:
            if code.count(call) != 1:
                defects.append(("shared-verb", js_name, f"does not call {call!r} exactly once"))
        if VERB_SOME not in code:
            defects.append(("shared-verb", js_name, f"does not call {VERB_SOME!r}"))
        for m in VERB_OWN.finditer(code):
            defects.append(("shared-verb", js_name, f"{m.group(0)!r}: the light, the card diff or the card cap written here instead of in scene-core.js"))
        for m in VERB_AGE.finditer(code.replace(VERB_AGE_OK, "")):
            defects.append(("shared-verb", js_name, f"{m.group(0)!r} outside {VERB_AGE_OK!r}: the light is SceneCore.lightOf's, never the viewer's"))
        if len(VERB_SMOOTH.findall(code)) != code.count(VERB_REDUCED_2D):
            defects.append(("shared-verb", js_name, "a 'smooth' scroll outside the reduced-motion branch"))
    _a = code3d.find(VERB_REDUCED_3D[0])
    if code3d.count(VERB_TRIP_SET) != 1 or not (0 <= _a < code3d.find(VERB_TRIP_SET) <= _a + 300):
        defects.append(("shared-verb", "scene3d.js", f"{VERB_TRIP_SET!r} must occur once, inside the reduced-motion loop"))
    for anchor in VERB_REDUCED_3D:
        if code3d.count(anchor) != 1:
            defects.append(("shared-verb", "scene3d.js", f"reduced motion is not honoured ({anchor!r})"))
    if VERB_REDUCED_2D not in js2d:
        defects.append(("shared-verb", "scene.js", f"reduced motion is not honoured ({VERB_REDUCED_2D!r})"))
    if code3d.count("window.SceneCore.renderMiniMap(") != 1:
        defects.append(("shared-nav", "scene3d.js", "does not call 'window.SceneCore.renderMiniMap(' exactly once"))
    h3 = os.path.join(viewer, "index3d.html")
    if os.path.isfile(h3):
        with open(h3, encoding="utf-8") as fh:
            h3txt = fh.read()
        m = re.search(r'<svg id="minimap"[^>]*>', h3txt)
        if not m or 'role="img"' not in m.group(0) or "aria-label=" not in m.group(0):
            defects.append(("shared-nav", "index3d.html", f"needs {MINIMAP_SVG!r} with role=img and aria-label"))
    css = os.path.join(viewer, "scene.css")
    if os.path.isfile(css):
        with open(css, encoding="utf-8") as fh:
            ctext = fh.read()
        reduce_block = re.search(r"@media \(prefers-reduced-motion: reduce\)\s*\{(.*?)\n\}", ctext, re.S)
        if not reduce_block or ".station.pulse" not in reduce_block.group(1) or "animation: none" not in reduce_block.group(1):
            defects.append(("shared-nav", "scene.css", "the reduced-motion block does not turn off the station pulse (.station.pulse)"))
        check_mobile_css(ctext, defects)
    for js_name, code in (("scene.js", js2d), ("scene3d.js", code3d)):
        for call in TOUCH_ONCE:
            if code.count(call) != 1:
                defects.append(("mobile-touch", js_name, f"does not call {call!r} exactly once"))
        for m in TOUCH_OWN.finditer(code):
            defects.append(("mobile-touch", js_name, f"{m.group(0)!r}: the reason goes to the band only through SceneCore.liveLine, and the gesture listens on the stage"))
    for call in TOUCH_3D:
        if call not in code3d:
            defects.append(("mobile-touch", "scene3d.js", f"does not call {call!r}: the gesture camera is SceneCore's"))
    for need in MOUSE_3D:
        if need not in code3d:
            defects.append(("mobile-touch", "scene3d.js", f"needs {need!r}: a mouse drag only with the left button, and a released button drops the pointer (or the camera follows the hover)"))
    gest = re.search(r"function gesture\([^)]*\)\s*\{(.*?)\n  \}", code3d, re.S)
    if "function startTour" in code3d and (not gest or not re.search(r"\bstopTour\(\)", gest.group(1))):
        defects.append(("mobile-touch", "scene3d.js", "the drag/wheel/pinch gesture must stop the tour (stopTour() in gesture()), or the next stop pulls the camera back"))
    for html in ("index.html", "index3d.html"):
        hp = os.path.join(viewer, html)
        if os.path.isfile(hp):
            with open(hp, encoding="utf-8") as fh:
                htxt = fh.read()
            for need in ('id="live-detail"', 'class="keys-text"'):
                if need not in htxt:
                    defects.append(("mobile-touch", html, f"needs {need}"))
            if re.search(r"<h1\b[^>]*\btabindex=", htxt):
                defects.append(("mobile-touch", html, "the h1 must stay out of the focus order (tabindex on <h1>)"))
    return defects


def _rules(text):
    """(seletores, corpo) de cada regra plana do texto; o @media é tirado antes por quem chama."""
    return [([x.strip() for x in sel.split(",")], body) for sel, body in re.findall(r"([^{}]+)\{([^{}]*)\}", text)]


def check_mobile_css(ctext, defects):
    """O celular: o bloco (max-width: 480px) existe, compacta o cabeçalho, faz do painel uma gaveta, e todo seletor com
    fonte abaixo de 12 px fora dele é sobrescrito lá com 12 px ou mais; o minimapa não some; o palco inteiro tem
    touch-action: none (o gesto é da cena, não da página)."""
    m = re.search(re.escape(MOBILE_MEDIA) + r"\s*\{(.*?)\n\}", ctext, re.S)
    if not m:
        defects.append(("mobile-touch", "scene.css", f"no {MOBILE_MEDIA!r} block"))
        return
    block = m.group(1)
    outside = ctext[:m.start()] + ctext[m.end():]
    outside = re.sub(r"@media[^{]*\{(?:[^{}]*\{[^{}]*\})*[^{}]*\}", "", outside)
    flat = re.sub(r"/\*.*?\*/", " ", outside, flags=re.S)
    for sels, body in _rules(flat):
        if re.search(r"position:\s*(?:absolute|fixed)", body) and any(re.search(r"\.panel$", x) and not x.startswith("body.three ") for x in sels):
            defects.append(("mobile-touch", "scene.css", "the overlay panel is for the 3D stage only (body.three .panel): on the 2D desktop it covers the stations"))
            break
    if re.search(r"body\.three\s+\.panel\s*\{[^}]*position:\s*absolute", flat):
        bflat = re.sub(r"/\*.*?\*/", " ", block, flags=re.S)
        if not any("body.three .panel" in sels and re.search(r"position:\s*fixed", body) for sels, body in _rules(bflat)):
            defects.append(("mobile-touch", "scene.css", f"the {MOBILE_MEDIA} block must also name body.three .panel in the drawer rule: the 3D overlay rule is more specific and would win on the phone"))
    for need in THREE_COLUMN_NEED:
        if need not in flat:
            defects.append(("mobile-touch", "scene.css", f"the 3D needs {need!r} outside the {MOBILE_MEDIA} block (with a fixed stage height the minimap falls below the fold on the desktop)"))
    for need in MOBILE_NEED:
        if not re.search(r"\.stage\s*\{[^}]*" + re.escape(need), outside):
            defects.append(("mobile-touch", "scene.css", f".stage needs {need!r} (the gesture belongs to the scene, not the page)"))
    for need in MOBILE_BLOCK_NEED:
        if need not in block:
            defects.append(("mobile-touch", "scene.css", f"the {MOBILE_MEDIA} block needs {need!r}"))
    if re.search(r"\.minimap\s*\{[^}]*display:\s*none", block):
        defects.append(("mobile-touch", "scene.css", "the minimap is hidden on the phone"))
    covered = {}
    for sels, body in _rules(block):
        f = re.search(r"font-size:\s*(\d+(?:\.\d+)?)px", body)
        if f:
            for sel in sels:
                covered[sel] = float(f.group(1))
    for sels, body in _rules(outside):
        f = re.search(r"font-size:\s*(\d+(?:\.\d+)?)px", body)
        if not f or float(f.group(1)) >= MIN_FONT_PX:
            continue
        for sel in sels:
            if covered.get(sel, 0) < MIN_FONT_PX:
                defects.append(("mobile-touch", "scene.css", f"{sel!r} is {f.group(1)}px and the {MOBILE_MEDIA} block does not raise it to {MIN_FONT_PX}px"))


def main(argv):
    viewer = argv[0] if argv else os.path.join(HERE, "viewer")
    if not all(os.path.isfile(os.path.join(viewer, n)) for n in ("scene3d.js", "scene.js")):
        print(f"viewer-check: NOT MEASURED: {viewer} has no scene3d.js or scene.js", file=sys.stderr)
        return 2
    try:
        defects = check(viewer)
    except (OSError, UnicodeDecodeError) as exc:
        print(f"viewer-check: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    for code, name, msg in defects:
        print(f"viewer-check: {code} {name}: {msg}")
    return 1 if defects else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
