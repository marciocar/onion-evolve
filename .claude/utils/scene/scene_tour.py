#!/usr/bin/env python3
"""scene_tour.py: monta o tour público da cena por retrato congelado e higienizado (KG-123, fatia 7 da Fábrica 3D).

Uso:
  python3 -I scene_tour.py --demo --out <pasta>
  python3 -I scene_tour.py --scene <cena.yaml> --tsv <pulse-latest.tsv> --out <pasta> [--members <members.yaml>]

O que sai em <pasta> (estático puro: abre sem servidor, inclusive por file://):
  index.html, 3d.html            cópias de viewer/index.html e viewer/index3d.html com os caminhos relativos, o CSP
                                 em <meta> (connect-src 'none': o tour não alcança a rede) e um aviso de retrato congelado;
  scene.css, scene-core.js, scene.js, scene3d.js   cópias dos visores (só os caminhos absolutos reescritos);
  tour-shim.js                   de tour/: GET de /api/scene e /api/state pelo retrato, todo outro método {"ok": false},
                                 EventSource como stub;
  tour-data.js                   window.SCENE_TOUR = {scene, state}: o que o scene_server serviria, congelado.

Higiene, por LISTA DE PERMISSÃO (antes de escrever qualquer coisa):
  - cada campo do retrato tem tipo declarado (SCENE_SPEC, STATE_SPEC); campo fora da lista é descartado e nomeado na
    saída (a linha crua do pulso, `row`, sai assim); valor fora da forma (id, cor, data, enum) recusa;
  - o `class` de cada ator só passa se for chave do binding.map daquele ator;
  - o texto livre (título, frase, rótulo, motivo, ofício da estação) recusa com o campo nomeado se casar caminho de
    máquina (inclusive qualquer caminho absoluto de 2+ segmentos), «..», drive do Windows, e-mail, IPv4, IPv6, URL, JWT ou
    token (sk-, sk_live_/sk_test_, session_, gh[pousr]_, github_pat_, xox?-, AKIA);
  - a estação leva o objeto de cena (prop, enum do schema) e o ofício (about, texto livre); das ofertas vão só as
    contagens (cards_over, cards_unnamed, cards_measured), nunca a lista `cards`.
Varredura (depois de escrever, numa pasta temporária irmã): door-leak-scan.sh (o passo 5a da publicação das portas)
com o registro da federação quando legível (famílias sub,word,home) ou só home quando não (declarado na saída). Achado
apaga a temporária e nada chega ao destino; só com tudo verde a temporária é renomeada para --out. --out que é link
simbólico recusa (rc 2).

Os visores de viewer/ mudam num ponto só: com `frozen: true` no estado, os dois mostram «Retrato congelado em <data>» no
lugar do veredito de frescor. O resto é cópia com as reescritas de caminho: cada uma é uma âncora textual que tem de casar
exatamente uma vez; se um visor mudou e a âncora sumiu ou dobrou, o gerador recusa (rc 2) em vez de publicar um tour que
aponta para o servidor.

Exit: 0 = tour pronto e varrido · 1 = recusado (cena com defeito, retrato recusado, campo fora da forma, texto com
      segredo ou contato, vazamento) · 2 = não mediu (uso errado, pasta de saída não vazia ou link, âncora do visor,
      varredura que não rodou, temporária que não apagou).
"""
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True  # importar os vizinhos não cria __pycache__ (KG-76)
import adapter_baton_pulse  # noqa: E402
import scene_lint  # noqa: E402
import scene_server  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
VIEWER = os.path.join(HERE, "viewer")
SHIM = os.path.join(HERE, "tour", "tour-shim.js")
LEAK_SCAN = os.path.join(REPO, ".claude", "validation", "door-leak-scan.sh")
DEFAULT_MEMBERS = os.path.join(REPO, "docs", "evolution", "federation", "members.yaml")

CSP = ("default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'none'; "
       "base-uri 'none'; form-action 'none'; object-src 'none'")
# Texto livre (título, frase, rótulo, motivo) passa por padrões de caminho, segredo e contato: casou, recusa com o campo
# nomeado. É rede textual: nome de pessoa ou de cliente fora do registro não é visto aqui (a família `sub` da varredura
# vê os ids do registro).
SECRET_OR_CONTACT = [
    ("caminho de máquina", re.compile(r"/home/|/root/|/Users/|/tmp/|/var/|/etc/|\bfile:|~/|~[a-z]")),
    # caminho absoluto Unix de 2+ segmentos (/opt/x, /srv/a): a barra inicial não pode vir colada a letra, dígito, ponto,
    # «~», «:» ou outra barra, então «2D/3D», «1/2» e «e/ou» seguem passando (KG-159)
    ("caminho de máquina", re.compile(r"(?<![\w.~:/\\-])/[\w.-]+/[\w.-]")),
    ("caminho relativo para cima", re.compile(r"(^|[\s\\/])\.\.([\\/]|$)")),
    ("drive do Windows", re.compile(r"(?<![A-Za-z])[A-Za-z]:[\\/]")),
    ("e-mail", re.compile(r"[\w.+-]+@[\w-]+(\.[\w-]+)+")),
    ("IPv4", re.compile(r"(?<![\d.])\d{1,3}(\.\d{1,3}){3}(?![\d.])")),
    ("URL", re.compile(r"(?i)\b[a-z][a-z0-9+.-]*://")),
    # IPv6 com «::» (fe80::1, ::1) ou nas 8 partes; a hora «12:30:45» não casa (sem «::» e com menos de 8 partes)
    ("IPv6", re.compile(r"(?i)(?<![\w:])(?:(?:[0-9a-f]{1,4}:){7}[0-9a-f]{1,4}"
                        r"|(?=[0-9a-f:]*[0-9a-f])(?:[0-9a-f]{1,4}(?::[0-9a-f]{1,4})*)?::(?:[0-9a-f]{1,4}(?::[0-9a-f]{1,4})*)?)(?![\w:])")),
    ("token", re.compile(r"(?i)\bsk-|\bsk_(live|test)_|\bsession_|\bgh[pousr]_|\bgithub_pat_|\bxox[abp]-|\bAKIA[0-9A-Z]{8}")),
    ("JWT", re.compile(r"\beyJ[\w-]+\.eyJ[\w-]+")),
]
RX_ID = re.compile(r"^[a-z0-9][a-z0-9-]*$")
RX_STATION = re.compile(r"^[a-z0-9-]+/[a-z0-9-]+$")
RX_COLOR = re.compile(r"^#[0-9A-Fa-f]{6}$")
RX_HEX = re.compile(r"^[0-9a-f]{8,64}$")
RX_ISO = re.compile(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:?\d{2})$")
STATUSES = ("measured", "degraded", "unmeasured", "stale", "refused")
POSES = ("work", "wave", "rest", "blocked", "pass", "fail", "away")
BADGES = ("none", "attention", "alarm")
WHO = ("you", "agent", "system")


def schema_props():
    """Os objetos de cena (prop) que o schema aceita, lidos dele: a lista não se copia aqui. Schema ilegível dá a lista
    vazia, e aí todo prop recusa (falha fechada, nunca um prop sem conferência)."""
    try:
        with open(scene_lint.SCHEMA_PATH, encoding="utf-8") as fh:
            sch = json.load(fh)
        return tuple(sch["properties"]["rooms"]["items"]["properties"]["stations"]["items"]["properties"]["prop"]["enum"])
    except (OSError, ValueError, KeyError, TypeError):
        return ()


PROPS = schema_props()

# A LISTA DE PERMISSÃO do que vai ao tour-data.js. Tipo por campo; campo que não está aqui é descartado e nomeado.
# O `function` da estação fica fora de propósito (KG-vps-504): nenhum visor do tour o lê, e o tour é público.
VISUAL = {"pose": ("enum", POSES), "color": ("re", RX_COLOR), "badge": ("enum", BADGES)}
NEXT = {"who": ("enum", WHO), "kind": ("re", RX_ID), "label": ("text",)}
SCENE_SPEC = {
    "id": ("re", RX_ID), "title": ("text",),
    "rooms": ("list", {"id": ("re", RX_ID), "title": ("text",),
                       "stations": ("list", {"id": ("re", RX_ID), "title": ("text",), "color": ("re", RX_COLOR),
                                                     "prop": ("enum", PROPS), "about": ("text",)})}),
    "states": ("map", RX_ID, {"sentence": ("text",), "attention": ("bool",), "next": ("obj", NEXT), "visual": ("obj", VISUAL)}),
    "actors": ("list", {"id": ("re", RX_ID), "title": ("text",), "station": ("re", RX_STATION)}),
    "transitions": ("list", {"from": ("re", RX_ID), "to": ("re", RX_ID), "cue": ("re", RX_ID)}),
    "sources": ("map", RX_ID, {"title": ("text",), "stale_after": ("int",)}),
}
STATE_ACTOR = {"id": ("re", RX_ID), "title": ("text",), "station": ("re", RX_STATION), "class": ("class",),
               "matches": ("int",), "state": ("re", RX_ID), "sentence": ("text",), "attention": ("bool",),
               "next": ("obj", NEXT), "needs_you": ("bool",), "visual": ("obj", VISUAL)}
STATE_SPEC = {
    "scene": ("re", RX_ID), "source": ("re", RX_ID), "status": ("enum", STATUSES), "rev": ("re", RX_HEX),
    "at": ("re", RX_ISO), "age_s": ("int",), "reason": ("text",), "stale_after": ("int",), "attention": ("int",),
    "needs_you": ("int",), "frozen": ("bool",), "actors": ("list", STATE_ACTOR),
    # ofertas (KG-130): só as contagens. A lista `cards` fica fora (é descartada e nomeada): o id do card tem prefixo de
    # projeto, que pode nomear cliente, e o tour é público. As ofertas que havia entram no cards_over (KG-159), e o hub
    # diz «+N fora da cena» em vez de um zero que ninguém mediu
    "cards_over": ("int",), "cards_unnamed": ("int",), "cards_measured": ("bool",),
}


class Sanitizer:
    """Projeta o retrato pela lista de permissão. `classes` é o enum de `class` por ator (as chaves do binding.map)."""

    def __init__(self, classes):
        self.classes, self.dropped, self.actor = classes, [], None

    def text(self, v, where):
        if not isinstance(v, str):
            raise Refused(f"{where}: texto esperado, veio {type(v).__name__}")
        for label, rx in SECRET_OR_CONTACT:
            if rx.search(v):
                raise Refused(f"{where}: {label} no texto do retrato")
        return v

    def value(self, spec, v, where):
        if v is None:
            return None
        kind = spec[0]
        if kind == "text":
            return self.text(v, where)
        if kind == "bool":
            if not isinstance(v, bool): raise Refused(f"{where}: booleano esperado")
            return v
        if kind == "int":
            if isinstance(v, bool) or not isinstance(v, int): raise Refused(f"{where}: inteiro esperado")
            return v
        if kind == "re":
            if not isinstance(v, str) or not spec[1].match(v): raise Refused(f"{where}: valor fora da forma permitida")
            return v
        if kind == "enum":
            if v not in spec[1]: raise Refused(f"{where}: valor fora do enum ({', '.join(spec[1])})")
            return v
        if kind == "class":
            allowed = self.classes.get(self.actor, ())
            if v not in allowed: raise Refused(f"{where}: class fora do enum do binding.map do ator")
            return v
        if kind == "obj":
            return self.obj(spec[1], v, where)
        if kind == "list":
            if not isinstance(v, list): raise Refused(f"{where}: lista esperada")
            return [self.obj(spec[1], x, f"{where}[{i}]") for i, x in enumerate(v)]
        if kind == "map":
            if not isinstance(v, dict): raise Refused(f"{where}: mapa esperado")
            out = {}
            for k, x in v.items():
                if not isinstance(k, str) or not spec[1].match(k): raise Refused(f"{where}: chave fora da forma permitida")
                out[k] = self.obj(spec[2], x, f"{where}.{k}")
            return out
        raise Unmeasured(f"tipo de campo desconhecido na lista de permissão: {kind}")

    def obj(self, spec, v, where):
        if not isinstance(v, dict):
            raise Refused(f"{where}: objeto esperado")
        if spec is STATE_ACTOR:
            self.actor = v.get("id")
        out = {}
        for k, x in v.items():
            if k not in spec:
                self.dropped.append(f"{where}.{k}")
                continue
            out[k] = self.value(spec[k], x, f"{where}.{k}")
        return out


HEAD_ANCHOR = '<meta charset="utf-8">'
BODY_ANCHOR = '<header class="bar">'
# arquivo -> [(âncora, troca)]: cada âncora tem de casar exatamente uma vez
REWRITES = {
    "index.html": [
        ('href="/scene.css"', 'href="scene.css"'),
        ('<script defer src="/scene-core.js"></script>',
         '<script defer src="tour-data.js"></script>\n  <script defer src="tour-shim.js"></script>\n'
         '  <script defer src="scene-core.js"></script>'),
        ('src="/scene.js"', 'src="scene.js"'),
        ('href="/3d"', 'href="3d.html"'),
    ],
    "index3d.html": [
        ('href="/scene.css"', 'href="scene.css"'),
        ('<script defer src="/scene-core.js"></script>',
         '<script defer src="tour-data.js"></script>\n  <script defer src="tour-shim.js"></script>\n'
         '  <script defer src="scene-core.js"></script>'),
        ('src="/scene3d.js"', 'src="scene3d.js"'),
        ('href="/"', 'href="index.html"'),
    ],
    "scene.js": [("href: '/3d'", "href: '3d.html'")],
    "scene3d.js": [("location.replace(`/?3d=${reason}`)", "location.replace(`index.html?3d=${reason}`)")],
}
OUT_NAME = {"index.html": "index.html", "index3d.html": "3d.html", "scene.js": "scene.js", "scene3d.js": "scene3d.js",
            "scene-core.js": "scene-core.js", "scene.css": "scene.css"}


class Refused(Exception):
    """rc 1: o tour não pode sair assim."""


class Unmeasured(Exception):
    """rc 2: não deu para julgar."""


def frozen_snapshot(scene, tsv):
    """O que o scene_server serviria em /api/scene e /api/state, pela lista de permissão. Devolve (retrato, descartados)."""
    state, refusal = adapter_baton_pulse.resolve(scene, tsv)
    if refusal:
        raise Refused(f"o adaptador recusou o retrato: {refusal}")
    state["rev"] = hashlib.sha256(f"{state.get('rev')}|{state['status']}|{state.get('at')}".encode()).hexdigest()[:32]
    state["frozen"] = True
    if isinstance(state.get("cards"), list) and isinstance(state.get("cards_over"), int):
        state["cards_over"] += len(state["cards"])   # as ofertas não desenhadas seguem contadas no «+N» do hub
    # os atores e as estações gerados pelo discover (SAC-1513) passam pelo mesmo filtro: a classe de cada um é a do map do discover
    scene = adapter_baton_pulse.effective_scene(scene, state)
    classes = {a.get("id"): tuple(((a.get("binding") or {}).get("map") or {}).keys()) for a in scene.get("actors") or []}
    san = Sanitizer(classes)
    snap = {"scene": san.obj(SCENE_SPEC, scene_server.public_scene(scene), "scene"),
            "state": san.obj(STATE_SPEC, state, "state")}
    return snap, san.dropped


def rewrite(name, text, banner):
    for anchor, repl in REWRITES.get(name, []):
        n = text.count(anchor)
        if n != 1:
            raise Unmeasured(f"âncora do visor casou {n} vez(es) em viewer/{name}: {anchor!r} (o visor mudou; ajuste o REWRITES)")
        text = text.replace(anchor, repl)
    if name.endswith(".html"):
        for anchor in (HEAD_ANCHOR, BODY_ANCHOR):
            if text.count(anchor) != 1:
                raise Unmeasured(f"âncora do visor casou {text.count(anchor)} vez(es) em viewer/{name}: {anchor!r}")
        text = text.replace(HEAD_ANCHOR, HEAD_ANCHOR + f'\n  <meta http-equiv="Content-Security-Policy" content="{CSP}">')
        text = text.replace(BODY_ANCHOR, f'<p class="tour-banner" role="note">{banner}</p>\n  ' + BODY_ANCHOR)
    return text


def current_umask():
    """O umask do processo, lido sem alterá-lo: no Linux pelo /proc/self/status; fora dele, pelo par os.umask (a única
    via do Python, que o troca e o repõe na hora)."""
    try:
        with open("/proc/self/status", encoding="ascii") as fh:
            for line in fh:
                if line.startswith("Umask:"):
                    return int(line.split()[1], 8)
    except OSError:
        pass
    mask = os.umask(0o022)
    os.umask(mask)
    return mask


def leak_scan(path, members):
    if not os.path.isfile(LEAK_SCAN):
        raise Unmeasured(f"a varredura de vazamento não existe em {os.path.relpath(LEAK_SCAN, REPO)}")
    args = ["bash", LEAK_SCAN]
    if members and os.access(members, os.R_OK):
        args += ["--members", members, "--families", "sub,word,home"]
        declared = "famílias sub,word,home com o registro da federação"
    else:
        args += ["--families", "home"]
        declared = "só a família home: o registro da federação não foi lido, os ids de adotante (sub e word) NÃO foram varridos"
    proc = subprocess.run(args + [path], capture_output=True, text=True)
    return proc.returncode, proc.stdout, proc.stderr, declared


def build(scene_path, tsv, out, members):
    # --out que é link: recusa (o rmtree de um link falha calado e o conteúdo ficaria no alvo, achado 2 da passada isolada)
    if os.path.islink(out):
        raise Unmeasured(f"a pasta de saída é um link simbólico: {out} (passe o caminho real)")
    out = os.path.realpath(out)
    if os.path.exists(out) and (not os.path.isdir(out) or os.listdir(out)):
        raise Unmeasured(f"a pasta de saída existe e não está vazia: {out}")
    scene = scene_lint.load_yaml(scene_path)
    with open(scene_lint.SCHEMA_PATH, encoding="utf-8") as fh:
        defects = scene_lint.lint(scene, json.load(fh))
    if defects:
        raise Refused("a cena tem defeitos: " + "; ".join(f"{c} {p}" for c, p, _ in defects[:5]))
    snap, dropped = frozen_snapshot(scene, tsv)
    at = snap["state"].get("at") or "sem data"
    banner = f"Tour: retrato congelado de {at}. Nada aqui é ao vivo e nada é enviado."
    files = {}
    for src, dst in OUT_NAME.items():
        with open(os.path.join(VIEWER, src), encoding="utf-8") as fh:
            files[dst] = rewrite(src, fh.read(), banner)
    with open(SHIM, encoding="utf-8") as fh:
        files["tour-shim.js"] = fh.read()
    files["tour-data.js"] = ("// gerado por scene_tour.py (KG-123): retrato congelado e higienizado; não edite\n"
                             "window.SCENE_TOUR = " + json.dumps(snap, ensure_ascii=False, indent=1).replace("</", "<\\/") + ";\n")
    # escreve numa pasta irmã temporária e só a renomeia para o destino com tudo verde (achado 4): falha no meio
    # nunca deixa pasta parcial no destino, e a temporária some no finally
    parent = os.path.dirname(out)
    os.makedirs(parent, exist_ok=True)
    tmp = tempfile.mkdtemp(prefix=".scene-tour-", dir=parent)
    try:
        for name, text in files.items():
            with open(os.path.join(tmp, name), "w", encoding="utf-8") as fh:
                fh.write(text)
        rc, so, se, declared = leak_scan(tmp, members)
        if rc == 1:
            raise Refused(f"a varredura de vazamento achou {len(so.splitlines())} linha(s); nada foi publicado:\n"
                          + so.replace(tmp, "<tour>").strip())
        if rc != 0:
            raise Unmeasured(f"a varredura de vazamento não julgou (rc {rc}): {se.strip()[:300]}")
        if os.path.isdir(out):
            os.rmdir(out)   # vazia, conferida acima; rmdir falha alto se algo entrou nela no meio
        # o mkdtemp nasce 0700: sem isto o --out publicado não seria lido por um servidor de outro usuário. A pasta fica
        # com o modo que o umask do processo daria a um mkdir comum
        os.chmod(tmp, 0o777 & ~current_umask())
        os.replace(tmp, out)
    finally:
        if os.path.lexists(tmp):
            shutil.rmtree(tmp, ignore_errors=True)
            if os.path.lexists(tmp):
                raise Unmeasured(f"a pasta temporária não foi apagada: {tmp}")
    return snap, declared, dropped


def main(argv):
    scene_path, tsv, out, demo, members = None, None, None, False, DEFAULT_MEMBERS
    it = iter(argv)
    try:
        for a in it:
            if a == "--scene": scene_path = next(it)
            elif a == "--tsv": tsv = next(it)
            elif a == "--out": out = next(it)
            elif a == "--members": members = next(it)
            elif a == "--demo": demo = True
            else: raise ValueError(a)
    except (StopIteration, ValueError):
        print(__doc__, file=sys.stderr)
        return 2
    if demo:
        scene_path = scene_path or os.path.join(HERE, "demo", "scene.demo.yaml")
        tsv = tsv or os.path.join(HERE, "demo", "pulse-latest.demo.tsv")
    if not (scene_path and tsv and out):
        print(__doc__, file=sys.stderr)
        return 2
    try:
        snap, declared, dropped = build(scene_path, tsv, os.path.abspath(out), members)
    except Refused as exc:
        print(f"scene-tour: REFUSED: {exc}", file=sys.stderr)
        return 1
    except Unmeasured as exc:
        print(f"scene-tour: NOT MEASURED: {exc}", file=sys.stderr)
        return 2
    except Exception as exc:  # noqa: BLE001
        print(f"scene-tour: NOT MEASURED: {type(exc).__name__}: {exc}", file=sys.stderr)
        return 2
    st = snap["state"]
    print(f"scene-tour: {out} pronto (cena {snap['scene'].get('id')}, retrato {st.get('status')} de {st.get('at')}, "
          f"{len(st.get('actors') or [])} ator(es)); varredura de vazamento limpa ({declared})")
    if dropped:
        print("scene-tour: campos fora da lista de permissão, descartados: " + ", ".join(dropped))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
