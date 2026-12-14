#!/usr/bin/env python3
r"""scene_viewer_check.py: guarda estática dos visores da cena (SAC-1211).

Uso:
  python3 -I scene_viewer_check.py [<pasta-do-viewer>]      (padrão: viewer/ ao lado deste arquivo)

Regras (cada uma tem caso e mutante em run_scene_selftests):
  external-url     nenhuma URL http(s)/ws(s) fora do loopback em viewer/ (*.html, *.js, *.css), nenhum
                   src/href/srcset/url()/import relativo ao protocolo («//host») e nenhum WebSocket/EventSource no JS do 2D:
                   o visor nunca depende de serviço externo (nada de CDN). O host sai do parse do padrão de URL (WHATWG):
                   «\» vale «/» nos esquemas especiais, então «http://evil.example\@localhost/» é evil.example. A única
                   URL aceita fora do loopback é o namespace XML do SVG, um identificador que o navegador nunca busca.
                   LIMITE: a guarda pega o descuido textual; a barreira contra serviço externo é o CSP do scene_server.
                   Ficam de fora URL montada por concatenação, escape «\2f» em CSS, «https:\/\/» em JS e «href="https:host"».
  3d-own-state     o scene3d.js lê a cena só por /api/scene e /api/state (um fetch, dentro do getJSON), não guarda estado
                   próprio (storage, socket ou import dinâmico) e nunca deriva a aparência do ator de outra coisa que não a
                   função de estado do adaptador: nada de scene.states, binding, stale_after ou nomes de classe medida, e a
                   pose vem do visual do ator.
  3d-no-fallback   o scene3d.js cai no 2D (location.replace para /?3d=no-webgl) quando falta WebGL e para /?3d=shader quando
                   o shader não compila ou não liga, e o 2D (scene.js) lê esses mesmos parâmetros para avisar, cada um com
                   o seu texto (falha de shader não é «sem WebGL»). Esta é a metade estática; a bancada também mede a queda num navegador
                   headless quando há um.

Saída: 0 limpo · 1 ao menos um defeito (uma linha por defeito: «viewer-check: <código> <arquivo>: <mensagem>», em inglês,
contrato de máquina) · 2 não mediu (pasta, scene3d.js ou scene.js ausente, ou arquivo ilegível).
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
LOOPBACK = {"127.0.0.1", "localhost", "[::1]"}
NAMESPACES = {"http://www.w3.org/2000/svg"}   # identificadores, nunca buscados
URL_RE = re.compile(r"(?:https?|wss?)://[^\s'\"`)<>]+", re.I)
PROTO_RELATIVE_RE = re.compile(r"""(?:\b(?:src|href|action)\s*=\s*["']?|url\(\s*["']?|@import\s*["']|\bfrom\s*["']|import\(\s*["'])//""", re.I)
SRCSET_RE = re.compile(r"""\bsrcset\s*=\s*["']?(?:[^"'>]*,)?\s*//""", re.I)   # «//host» em qualquer candidato do srcset
SOCKET_RE = re.compile(r"\b(?:WebSocket|EventSource)\b")   # o 2D só faz polling em /api/state
FORBIDDEN_3D = [
    (re.compile(r"\b(?:XMLHttpRequest|WebSocket|EventSource|localStorage|sessionStorage|indexedDB)\b"), "keeps or fetches state outside /api/state"),
    (re.compile(r"\bimport\s*\("), "dynamic import"),
    (re.compile(r"\bscene\.states\b"), "reads scene.states: the look must come from the actor's state function"),
    (re.compile(r"\bbinding\b"), "reads a binding: resolving classes is the adapter's job"),
    (re.compile(r"\bstale_after\b"), "computes staleness: the adapter's status says it"),
    (re.compile(r"\b(?:ACTIVE|IDLE_WITH_QUEUE|IDLE_WITH_BACKLOG|IDLE_NO_QUEUE|UNREACHABLE|PARKED|PARK_UNMEASURED)\b"), "names a measured class"),
]
FALLBACK_CALL = "if (!gl) { fallback2D(); return; }"
FALLBACK_DEF = "function fallback2D(reason = 'no-webgl') { location.replace(`/?3d=${reason}`); }"   # a queda é a definição, não um texto solto
POSE_FROM_VISUAL = "const v = a.visual || {}, pose = v.pose || 'away'"
FALLBACK_ANNOUNCE = "fell === 'no-webgl'"   # o 2D lê o MESMO parâmetro que o 3D manda
FALLBACK_SHADER = "{ fallback2D('shader'); return; }"   # shader ou link falho: motivo próprio, nunca «sem WebGL»
SHADER_ANNOUNCE = "fell === 'shader'"


def host_of(url):
    scheme, rest = url.split("://", 1)
    if scheme.lower() in ("http", "https", "ws", "wss"):
        rest = rest.replace("\\", "/")   # WHATWG: nos esquemas especiais «\» é «/», então ele também encerra o host
    host = rest.split("/", 1)[0].split("?", 1)[0].split("#", 1)[0]
    host = host.rsplit("@", 1)[-1]   # «http://localhost:80@evil.example/» vai a evil.example: o userinfo cai primeiro
    if host.startswith("["):
        return host.split("]", 1)[0] + "]"
    return host.split(":", 1)[0].lower()


def check(viewer):
    defects = []
    names = sorted(n for n in os.listdir(viewer) if n.endswith((".html", ".js", ".css")))
    for name in names:
        with open(os.path.join(viewer, name), encoding="utf-8") as fh:
            text = fh.read()
        for m in URL_RE.finditer(text):
            url = m.group(0).rstrip(".,;")
            if url in NAMESPACES or host_of(url) in LOOPBACK:
                continue
            defects.append(("external-url", name, f"external URL {url!r}: the viewer must not depend on an external service"))
        for rx in (PROTO_RELATIVE_RE, SRCSET_RE):
            for m in rx.finditer(text):
                defects.append(("external-url", name, f"protocol-relative reference near {text[m.start():m.end() + 30]!r}"))
        if name.endswith(".js") and name != "scene3d.js":   # o scene3d.js já responde por isso em 3d-own-state
            for m in SOCKET_RE.finditer(text):
                defects.append(("external-url", name, f"{m.group(0)!r}: the viewer only polls /api/state, it opens no socket or stream"))
    js3d = os.path.join(viewer, "scene3d.js")
    with open(js3d, encoding="utf-8") as fh:
        src = fh.read()
    for rx, why in FORBIDDEN_3D:
        for m in rx.finditer(src):
            defects.append(("3d-own-state", "scene3d.js", f"{m.group(0)!r}: {why}"))
    fetches = len(re.findall(r"\bfetch\s*\(", src))
    if fetches != 1:
        defects.append(("3d-own-state", "scene3d.js", f"{fetches} fetch() calls: exactly one, inside getJSON, is expected"))
    for m in re.finditer(r"\bgetJSON\(\s*(['\"`])([^'\"`]*)", src):
        if not (m.group(2).startswith("/api/scene") or m.group(2).startswith("/api/state")):
            defects.append(("3d-own-state", "scene3d.js", f"getJSON({m.group(2)!r}): only /api/scene and /api/state are read"))
    if src.count(POSE_FROM_VISUAL) != 1:
        defects.append(("3d-own-state", "scene3d.js", f"the pose is not read from the actor's visual ({POSE_FROM_VISUAL!r})"))
    if src.count(FALLBACK_CALL) != 1 or src.count(FALLBACK_DEF) != 1:
        defects.append(("3d-no-fallback", "scene3d.js", f"missing {FALLBACK_CALL!r} or the definition {FALLBACK_DEF!r}"))
    if src.count(FALLBACK_SHADER) != 1:
        defects.append(("3d-no-fallback", "scene3d.js", f"a failed shader or link does not fall back with its own reason ({FALLBACK_SHADER!r})"))
    with open(os.path.join(viewer, "scene.js"), encoding="utf-8") as fh:
        js2d = fh.read()
    if FALLBACK_ANNOUNCE not in js2d or "mode-note" not in js2d:
        defects.append(("3d-no-fallback", "scene.js", f"the 2D does not read {FALLBACK_ANNOUNCE!r} to announce the fallback"))
    if SHADER_ANNOUNCE not in js2d:
        defects.append(("3d-no-fallback", "scene.js", f"the 2D does not read {SHADER_ANNOUNCE!r}: a shader failure would read as «no WebGL»"))
    return defects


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
