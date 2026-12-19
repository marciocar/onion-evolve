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

Higiene (antes de escrever qualquer coisa):
  - a cena sai por scene_server.public_scene (sem bindings), o estado sai sem a linha crua do pulso (`row`) de cada ator;
  - toda string do retrato é conferida contra caminho de máquina (/home/, /root/, /Users/, /tmp/, /var/, /etc/, C:\\,
    file:, ~/): achou, recusa.
Varredura (depois de escrever): door-leak-scan.sh (o passo 5a da publicação das portas) sobre a pasta inteira, com o
registro da federação quando legível (famílias word,home) ou só home quando não (declarado na saída). Achado apaga a pasta.

Os visores de viewer/ NÃO mudam: cada reescrita é uma âncora textual que tem de casar exatamente uma vez; se um visor
mudou e a âncora sumiu ou dobrou, o gerador recusa (rc 2) em vez de publicar um tour que aponta para o servidor.

Exit: 0 = tour pronto e varrido · 1 = recusado (cena com defeito, retrato recusado, caminho de máquina, vazamento)
      · 2 = não mediu (uso errado, pasta de saída não vazia, âncora do visor, varredura que não rodou).
"""
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys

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
MACHINE_PATH = re.compile(r"(/home/|/root/|/Users/|/tmp/|/var/|/etc/|[A-Za-z]:\\|file:|~/)")
DROP_ACTOR_KEYS = ("row",)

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


def machine_paths(value, where="$"):
    """Lista (onde, trecho) de toda string do retrato que nomeia um caminho de máquina."""
    hits = []
    if isinstance(value, dict):
        for k, v in value.items():
            hits += machine_paths(k, f"{where}.<key>")
            hits += machine_paths(v, f"{where}.{k}")
    elif isinstance(value, list):
        for i, v in enumerate(value):
            hits += machine_paths(v, f"{where}[{i}]")
    elif isinstance(value, str) and MACHINE_PATH.search(value):
        hits.append((where, MACHINE_PATH.search(value).group(0)))
    return hits


def frozen_snapshot(scene, tsv):
    """O que o scene_server serviria em /api/scene e /api/state, sem dado cru do pulso."""
    state, refusal = adapter_baton_pulse.resolve(scene, tsv)
    if refusal:
        raise Refused(f"o adaptador recusou o retrato: {refusal}")
    state["rev"] = hashlib.sha256(f"{state.get('rev')}|{state['status']}|{state.get('at')}".encode()).hexdigest()[:32]
    state["frozen"] = True
    for actor in state.get("actors") or []:
        for k in DROP_ACTOR_KEYS:
            actor.pop(k, None)
    snap = {"scene": scene_server.public_scene(scene), "state": state}
    hits = machine_paths(snap)
    if hits:
        raise Refused("caminho de máquina no retrato: " + "; ".join(f"{w} ({h})" for w, h in hits[:5]))
    return snap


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


def leak_scan(out, members):
    if not os.path.isfile(LEAK_SCAN):
        raise Unmeasured(f"a varredura de vazamento não existe em {os.path.relpath(LEAK_SCAN, REPO)}")
    args = ["bash", LEAK_SCAN]
    if members and os.access(members, os.R_OK):
        args += ["--members", members, "--families", "word,home"]
        declared = "famílias word,home com o registro da federação"
    else:
        args += ["--families", "home"]
        declared = "só a família home: o registro da federação não foi lido, os ids onion-* NÃO foram varridos"
    proc = subprocess.run(args + [out], capture_output=True, text=True)
    return proc.returncode, proc.stdout, proc.stderr, declared


def build(scene_path, tsv, out, members):
    if os.path.exists(out) and (not os.path.isdir(out) or os.listdir(out)):
        raise Unmeasured(f"a pasta de saída existe e não está vazia: {out}")
    scene = scene_lint.load_yaml(scene_path)
    with open(scene_lint.SCHEMA_PATH, encoding="utf-8") as fh:
        defects = scene_lint.lint(scene, json.load(fh))
    if defects:
        raise Refused("a cena tem defeitos: " + "; ".join(f"{c} {p}" for c, p, _ in defects[:5]))
    snap = frozen_snapshot(scene, tsv)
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
    os.makedirs(out, exist_ok=True)
    for name, text in files.items():
        with open(os.path.join(out, name), "w", encoding="utf-8") as fh:
            fh.write(text)
    rc, so, se, declared = leak_scan(out, members)
    if rc != 0:
        shutil.rmtree(out, ignore_errors=True)
        if rc == 1:
            raise Refused(f"a varredura de vazamento achou {len(so.splitlines())} linha(s); a pasta foi apagada:\n{so.strip()}")
        raise Unmeasured(f"a varredura de vazamento não julgou (rc {rc}): {se.strip()[:300]}")
    return snap, declared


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
        snap, declared = build(scene_path, tsv, os.path.abspath(out), members)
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
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
