"""kgssot_tools.py — espelho python do resolver da pasta das ferramentas do KG-SSOT (kgssot-tools.sh, ao lado).

A doutrina, a ordem e o porquê estão no cabeçalho do kgssot-tools.sh; aqui só a mesma ordem:
  1. KG_SSOT_TOOLS, se definida e for pasta existente (override explícito);
  2. <raiz>/vendor/kg-ssot/tools (core e adotantes);
  3. <raiz>/tools, só quando <raiz>/spec/release.json declara tag kg-ssot-v* (a raiz É o produto).
Nada casou: None, e o chamador segue no caminho e no rc de hoje.

Uso:  sys.path.insert(0, <.claude/utils/kg>); import kgssot_tools; kgssot_tools.resolve(root) -> (dir|None, kind)
Linha de comando (a bancada mede a paridade com o bash):  python3 -I -B kgssot_tools.py <raiz>
  imprime "<kind>\t<dir>" e sai 0, ou sai 1 sem imprimir.
"""
import os
import re
import sys

_TAG = re.compile(r'"tag"\s*:\s*"kg-ssot-v[0-9]')


def _is_source_root(root):
    try:
        with open(os.path.join(root, "spec", "release.json"), encoding="utf-8", errors="replace") as fh:
            return bool(_TAG.search(fh.read()))
    except OSError:
        return False


def resolve(root="."):
    """(pasta, kind) com kind em env|vendor|source, ou (None, None)."""
    env = os.environ.get("KG_SSOT_TOOLS", "")
    if env and os.path.isdir(env):
        return env.rstrip("/") or "/", "env"
    vendor = os.path.join(root, "vendor", "kg-ssot", "tools")
    if os.path.isdir(vendor):
        return vendor, "vendor"
    tools = os.path.join(root, "tools")
    if os.path.isdir(tools) and _is_source_root(root):
        return tools, "source"
    return None, None


def store_tools(root="."):
    """A pasta do kg_store.py, onde o task manager GRAVA card: (pasta, "vendor" | "source") ou (None, o que falta).

    A ordem é fixa: o vendor, depois o tools/ do próprio repo, e este só quando a raiz é o produto (a tag kg-ssot-v* no
    spec/release.json): o tools/kg_store.py de outro projeto não roda por engano. A prova é a tag no texto do
    arquivo; não é barreira contra repo hostil, que já controla os dois. O KG_SSOT_TOOLS não vale aqui, de propósito:
    ele troca a ferramenta que MEDE, e quem grava é sempre a versão que o repo carrega (SAC-1527)."""
    vendor, own = os.path.join(root, "vendor", "kg-ssot", "tools"), os.path.join(root, "tools")
    if os.path.isfile(os.path.join(vendor, "kg_store.py")):
        return vendor, "vendor"
    if not os.path.isfile(os.path.join(own, "kg_store.py")):
        return None, "não há kg_store.py em %s nem em %s" % (vendor, own)
    if not _is_source_root(root):
        return None, ("não há kg_store.py em %s, e o de %s não é o da kg-ssot (o spec/release.json da raiz não declara a "
                      "tag kg-ssot-v*)" % (vendor, own))
    return own, "source"


def tool(root, name):
    """o caminho de uma ferramenta: na pasta resolvida, ou no caminho de hoje (vendor) quando nada casou —
    e aí o chamador mede a ausência como sempre mediu (rc 3 / "não medi"), com a mesma mensagem."""
    d, _ = resolve(root)
    return os.path.normpath(os.path.join(d or os.path.join(root, "vendor", "kg-ssot", "tools"), name))


if __name__ == "__main__":
    d, kind = resolve(sys.argv[1] if len(sys.argv) > 1 else ".")
    if not d:
        sys.exit(1)
    print("%s\t%s" % (kind, d))
