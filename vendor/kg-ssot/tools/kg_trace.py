#!/usr/bin/env python3
"""O trace que não resolve (release 4.25): a âncora `trace:` de um nó foi declarada, mas o arquivo existe?

O leitor do contrato não toca o disco (é o que o deixa rodar em qualquer lugar, inclusive no JS), então quem confere a
âncora é esta ferramenta, a partir da raiz do repo, como o kg_criterion.py confere o sha256. Um `trace:` que aponta
para um arquivo movido ou renomeado passa no gate e mente para quem tenta voltar ao "porquê".

O que é julgado (as regras de um resolvedor de adotante, medidas num corpus de milhares de traces; cada corte foi pago
por um falso positivo):
- só o texto do trace até o primeiro `:` (arquivo:linha, arquivo:seção), o primeiro `#` (comentário, âncora) e o
  primeiro `?` (a query), sem as aspas e os <> em volta e sem o prefixo kg-node:// (clean_ref e cut_ref, que o
  kg_gate.py --classification-cites também usa);
- fora de julgamento, e contados à parte, nunca em silêncio:
  - absolute: caminho absoluto ou URL (outra máquina, outra rede);
  - external_root: um prefixo declarado com --external-root (um diretório fora do repo, como a memória da sessão);
  - not_path: o texto que não parece caminho: um caractere fora de [A-Za-z0-9_./-] (comando, prosa), um nome sem
    barra (palavra solta, chave de config), ou o primeiro segmento com ponto e sem começar por ponto (um hostname,
    como support.example.com/...);
- a exceção do nome sem barra: o arquivo rastreado na raiz do repo, com o nome EXATO (`ARCHITECTURE.md`), entra; se o mesmo
  nome existe ao lado do grafo ou no pai dele, é ambíguo e fica de fora;
- `./x` e `x` são o mesmo alvo, mas as regras leem o texto original.
Resolve quando o alvo existe numa de três raízes: a do repo, a pasta do grafo e a pasta pai do grafo (esta só quando o
grafo não está na raiz). Um alvo que sai da raiz (`../irmão/x`) não resolve: no clone do CI ele não existe.

Lê os .kg.yaml e .kg.json que o git rastreia sob a raiz, fora do vendor, de docs/materials/ e das pastas de fixture
(fixture/, fixtures/, __fixtures__/, testdata/, __snapshots__/, em qualquer nível); --exclude soma padrões, e
--no-default-excludes tira os padrões. Um corpus que ancora numa pasta de fora (a memória de uma sessão) fica
vermelho até que ela seja declarada com --external-root. A fonte do provenance (o source que o scheme ou o sha256 leem) só é lida
quando o git a rastreia (4.49.0), pelo blob do índice e nunca pelo disco: a fonte fora do índice é ausente, exista ou
não no disco (o arquivo gerado no CI ou ignorado inclusive); a do submódulo não baixado, o link que sai da raiz ou vai ao
.git e o caminho com segmento .git (em qualquer caixa), . ou .. contam como não conferidos e nunca são lidos, para nenhum
nó virar um oráculo do que o CI tem no disco. A edição local sem git add é julgada pela versão do índice. O trace que não é texto sai em not_text, e o nó com id
repetido ou fora de texto, que o gate já reprova no MUST, não é lido aqui.

Uso:
  kg_trace.py check [--root DIR] [--exclude GLOB]... [--no-default-excludes] [--external-root PREFIXO]...
                    [--format human|json]
rc: 0 todo trace julgável resolve · 1 integrity.trace-target-missing, ou grafo ilegível · 2 entrada quebrada · 3 nenhum
grafo lido (desde a 4.27: o corpus vazio não passa por "todo trace resolve" num CI que só olha o rc) · 4 só com
--strict-sources (4.44.0): nenhum dos anteriores, e alguma fonte com esquema ou sha256 ausente. A fonte sem nenhum dos
dois fica fora, inclusive a URL com commit e sem hash: ela não se julga, nem com a opção.

A citação a nó de repositório privado (4.51.0, contrato v4.22): o provenance.source ou o trace que é o marcador
private-cite:<id> NA FORMA (o id de 22 a 43 caracteres base64url) é uma citação declarada não conferível. Nunca é
lida, nunca conta como ausente e nunca vai à rede; a saída a conta em schemes.private_cite (o source) e em
skipped.private_cite (o trace), só quando acima de 0. O locator de um nó com a fonte privada é da fonte privada e não é
julgado contra o trace. O valor que começa com private-cite: e está fora da forma não é citação declarada: é conferido
como fonte ou trace comum e, por não nomear arquivo, cai como ausente.

  kg_trace.py private-cite-id   imprime um marcador novo, private-cite:<id>, com o id de secrets.token_urlsafe(16)
"""
import argparse
import hashlib
import json
import pathlib
import re
import secrets
import subprocess
import sys
import unicodedata
import urllib.parse
import fnmatch

import yaml

sys.dont_write_bytecode = True
if __package__:  # no pacote kg_ssot, o vizinho vem pelo pacote, sem mexer no sys.path de quem importa
    from . import kg_i18n, kg_query, kg_validate
else:  # script ou vendor
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
    import kg_i18n  # noqa: E402
    import kg_query  # noqa: E402
    import kg_validate  # noqa: E402
_ = kg_i18n._

SCHEMA_VERSION = "kg-ssot.trace/1"
EXTENDED_VERSION = "kg-ssot.trace/2"  # desde a 4.44.0, com --strict-sources ou a forma repo#id@commit: o /1 é fechado
LOCATOR_MISSING = "integrity.trace-locator-missing"
LOCATOR_UNREADABLE = "integrity.trace-locator-unreadable"
# desde a 4.37.0 (contrato v4.17): o locator lido pelo provenance.scheme e o provenance.sha256 contra a fonte
OUT_OF_RANGE = "integrity.trace-locator-out-of-range"
QUOTE_MISSING = "integrity.trace-quote-missing"
SHA_MISMATCH = "integrity.trace-sha256-mismatch"
NODE_SHA_MISMATCH = "integrity.trace-node-sha256-mismatch"  # desde a 4.38.0 (contrato v4.18)
# os códigos do scheme, e os aliases (as URIs do conformsTo do Web Annotation) para eles, como no schema SHOULD
SCHEME_ALIASES = {
    "http://tools.ietf.org/rfc/rfc6901": "json-pointer", "http://tools.ietf.org/rfc/rfc5147": "text",
    "http://tools.ietf.org/rfc/rfc7111": "csv", "http://tools.ietf.org/rfc/rfc3778": "pdf",
    "http://tools.ietf.org/rfc/rfc8118": "pdf", "http://www.w3.org/TR/media-frags/": "media",
    "http://tools.ietf.org/rfc/rfc3236": "html",
}
READ_SCHEMES = {"json-pointer", "text", "csv", "quote", "kg-node"}  # os que abrem a fonte
FORM_SCHEMES = {"pdf", "media", "html", "receipt"}  # julgados só pela forma, no schema (receipt desde o v4.31)
TEXT_LOCATOR = re.compile(r"(line|char)=(?:([0-9]+)(?:,([0-9]*))?|,([0-9]+))"
                          r"(?:;length=[0-9]+(?:,[A-Za-z0-9!#$%&'+^_`{}~-]+)?)*")
_POS = r"(?:[1-9][0-9]*|\*)"
CSV_LOCATOR = re.compile(rf"(?:row|col)={_POS}(?:-{_POS})?(?:;{_POS}(?:-{_POS})?)*"
                         rf"|cell={_POS},{_POS}(?:-{_POS},{_POS})?(?:;{_POS},{_POS}(?:-{_POS},{_POS})?)*")
# a citação sem caminho, <repo>#<id>@<commit> (4.44.0): daqui ela é contada; quem a resolve é o kg_refs, que a procura no commit
REF_HOST = r"(?:https?://)?(?:[\w-]+\.)+[a-zA-Z]{2,}/"
REF_FORM = re.compile(r"(?<![\w./@:#-])(?:" + REF_HOST + r")?(?:(?P<owner>[\w.-]+)/)?"
                      r"(?P<name>[A-Za-z0-9][\w.-]*)#(?P<id>[\w.-]+)@(?P<commit>[\w-]+)")
KG_NODE = re.compile(r"[A-Za-z][A-Za-z0-9_]*")
# o marcador de citação a nó privado (contrato v4.22): o grafo público troca o repositório privado por private-cite:<id>
PRIVATE_CITE_PREFIX = "private-cite:"
PRIVATE_CITE = re.compile(r"private-cite:[A-Za-z0-9_-]{22,43}")  # a forma do schema SHOULD; julgada pelo leitor
# no trace, o marcador pode levar o id do nó citado: a troca só do nome do repositório (repo#NÓ vira
# private-cite:<id>#NÓ). Só o id de nó, na forma de id do contrato (o KG_NODE, ^[A-Za-z][A-Za-z0-9_]*$): o fragmento com
# /, ., :, #, @ ou espaço cai como ausente. Um hash de commit sozinho ou uma palavra solta é id válido e não se distingue,
# então o id do nó é público e não deve nomear assunto, arquivo, caminho ou commit privado
PRIVATE_CITE_TRACE = re.compile(r"private-cite:[A-Za-z0-9_-]{22,43}(?:#" + KG_NODE.pattern + r")?")


def is_private_cite(value):
    """O valor é o marcador de citação a nó privado NA FORMA (o prefixo, sensível à caixa, e o id de 22 a 43 caracteres
    base64url, o texto inteiro)? Só ele tira a fonte ou o trace da conferência."""
    return isinstance(value, str) and PRIVATE_CITE.fullmatch(value) is not None


def is_private_cite_trace(value):
    """O trace é o marcador na forma, sozinho ou seguido de #<id do nó> (o nó citado no repositório privado, como
    D_PLANO_1112): citação declarada não conferível, como no source. Depois do # só vai o id do nó: o fragmento com /, ., :,
    #, @ ou espaço cai como ausente, e um hash de commit sozinho ou uma palavra solta é id válido e não se distingue, então
    o id do nó é público e não deve nomear assunto, arquivo, caminho ou commit privado. No source e no locator, o marcador
    é o valor inteiro."""
    return isinstance(value, str) and PRIVATE_CITE_TRACE.fullmatch(value) is not None


def malformed_private_cite(value):
    """Começa pelo prefixo e está fora da forma: não é citação privada declarada, e não nomeia arquivo nenhum. É
    conferido como fonte comum e, por não existir, cai como ausente (o leitor também o alerta, no SHOULD)."""
    return isinstance(value, str) and value.startswith(PRIVATE_CITE_PREFIX) and not is_private_cite(value)


def new_private_cite():
    """Um marcador novo, com o id de 128 bits aleatórios em base64url (22 caracteres), um por citação."""
    return PRIVATE_CITE_PREFIX + secrets.token_urlsafe(16)
# a forma do json-pointer, a mesma do schema SHOULD: /a/b (RFC 6901) ou o fragmento #/a/b, sem espaço cru
JSON_POINTER = re.compile(r"(?:/(?:[^/~]|~[01])*)*|#(?:/(?:[^/~ \t\n\r]|~[01])*)*")
COMMIT_REF = re.compile(r"[0-9a-fA-F]{7,64}")  # o nome de um commit (SHA-1 ou SHA-256, abreviado ou inteiro)
SHA256 = re.compile(r"[0-9a-f]{64}")
QUOTES = ("\"\"", "''", "“”", "«»", "‘’")
INDEX = re.compile(r"0|[1-9][0-9]*")
PROJECTION_SCHEMA = "kg-ssot.projection/1"
PROJECTION_MISSING = "integrity.projection-id-missing"
PROJECTION_UNANCHORED = "integrity.projection-unanchored"  # desde a 4.47.0: o bloco de prosa sem id, na página fiel
FAITHFUL_MIN_WORDS = 8  # o bloco mais curto que isso (rótulo, rodapé, frase de transição) não é afirmação a ancorar
CITED_ID = re.compile(r"`([A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+)`")
FRONTMATTER = re.compile(r"\A---[ \t]*\r?\n(.*?)\r?\n---[ \t]*(?:\r?\n|\Z)", re.S)
KG_KEY = re.compile(r"^kg[ \t]*:", re.M)  # a migalha que diz de que grafo nasceu (o candidato 15 da v5)
KG_REF_TRIM = "<>\"'`()[]{}"
KG_REF_TAIL = ".,;:!?"  # a pontuação da frase colada ao fim do caminho: «(g/a.kg.yaml).»
PATH_CHARS = re.compile(r"[A-Za-z0-9_./-]+")
CODE = "integrity.trace-target-missing"
# as pastas de fixture que um adotante usa (Vitest, Go, Jest), além das do kg_query: um grafo inválido de propósito
# ali não é âncora de ninguém (o incidente que pagou a regra: 5 grafos de __fixtures__/ viraram achado no dia 1)
FIXTURE_SEGMENTS = {"fixture", "fixtures", "__fixtures__", "testdata", "__snapshots__"}


KG_NODE_URL = "kg-node://"


def clean_ref(value):
    """O texto de um trace ou de um provenance.source antes do julgamento: sem os espaços, as aspas e os <> em volta (o
    delimitador de URI do apêndice C da RFC 3986) e sem o prefixo kg-node://: kg-node é o esquema do contrato (v4.17)
    para um nó de um grafo do repositório, e nunca nomeia um host. Não há NFC: o caminho julgável é ASCII (PATH_CHARS),
    e o nome com acento já é not_path."""
    text = value.strip().strip("\"'<>").strip()
    if text[:len(KG_NODE_URL)].casefold() == KG_NODE_URL:
        text = text[len(KG_NODE_URL):].lstrip("/")  # kg-node:///docs/x, com a autoridade vazia, é docs/x
    return text


def cut_ref(text):
    """O caminho de um texto já limpo (clean_ref): até o primeiro #, : ou ? (a âncora, a linha ou a seção, e a query
    da RFC 3986), sem as aspas e os <> que sobram. As barras repetidas não colapsam: o alvo que só resolve normalizando
    (docs//x, docs/./x) não é lido, de propósito, e o locate_source o conta como outside_root."""
    return re.split(r"[#:?]", text, maxsplit=1)[0].strip().strip("\"'<>").strip()


def candidate_paths(target, graph_dir):
    """Os caminhos relativos à raiz que um alvo pode nomear, na ordem em que se procura: a raiz, a pasta do grafo e a
    pasta pai dela (esta só quando o grafo não está na raiz), com . e .. resolvidos e o que sai da raiz descartado. É a
    mesma regra do locate e do locate_source, e o kg_gate.py --classification-cites a usa para achar o homônimo."""
    import posixpath
    gdir = pathlib.PurePosixPath(graph_dir)
    rels = [pathlib.PurePosixPath(target)] + ([gdir / target] if str(gdir) != "." else []) + \
        ([gdir.parent / target] if str(gdir) != "." and str(gdir.parent) != "." else [])
    out = []
    for rel in rels:
        norm = posixpath.normpath(rel.as_posix())
        if norm != ".." and not norm.startswith("../") and not norm.startswith("/"):
            out.append(norm)
    return list(dict.fromkeys(out))


def exact_graph(target, graph_dir, graphs):
    """O grafo rastreado que o alvo nomeia EXATAMENTE, ou None: o caminho, sem o ./ do começo, de um dos grafos de
    graphs (os .kg.yaml e .kg.json do índice), a partir da raiz, da pasta do grafo ou da pasta pai dela, na junção crua
    (sem resolver . nem .., sem colapsar barras), comparada em NFC dos dois lados (o macOS pode guardar o nome em NFD).
    É a única exceção à forma de PATH_CHARS e do nome solto: o índice é a verdade, e um nome com acento, espaço, + ou @
    que é o de um grafo rastreado resolve para ele. Nada de sufixo, nome de arquivo ou caixa."""
    if not graphs or not target:
        return None
    while target.startswith("./"):
        target = target[2:]
    gdir = pathlib.PurePosixPath(graph_dir)
    # a junção crua, sem normalizar: docs//x e docs/sub/../x não são o caminho exato de docs/x
    raw = [target] + ([f"{gdir.as_posix()}/{target}"] if str(gdir) != "." else []) + \
        ([f"{gdir.parent.as_posix()}/{target}"] if str(gdir) != "." and str(gdir.parent) != "." else [])
    nfc = {unicodedata.normalize("NFC", g): g for g in graphs}
    return next((nfc[c] for c in (unicodedata.normalize("NFC", r) for r in raw) if c in nfc), None)


def tracked_root_files(root):
    """Os arquivos rastreados na raiz do repo (sem barra no nome), para a exceção do nome exato; sem git, os arquivos
    regulares da raiz."""
    out = kg_query._git(str(root), "ls-files", "-z")
    if out.returncode == 0:
        return {n for n in out.stdout.decode("utf-8", "surrogateescape").split("\0") if n and "/" not in n}
    return {p.name for p in pathlib.Path(root).iterdir() if p.is_file()}


def classify(trace, graph_dir, root, root_files, external_roots=()):
    """(classe, alvo): classe é absolute, external_root, not_path, resolved ou missing; o alvo é o texto julgado."""
    return locate(trace, graph_dir, root, root_files, external_roots)[:2]


def locate(trace, graph_dir, root, root_files, external_roots=(), graphs=None):
    """(classe, alvo, caminho), desde a 4.25.1: o de classify() e, só no resolved, o arquivo que o check viu existir,
    relativo à raiz, com os links seguidos (um link seguido de .. não pode apontar para outro arquivo), e se ele é
    file ou dir. graphs (os grafos do índice, opcional): o alvo que é EXATAMENTE o caminho de um deles resolve antes de
    virar not_path (exact_graph); sem ele, a regra de sempre."""
    if is_private_cite_trace(trace):
        return "not_path", trace, None  # a citação privada declarada: nunca lida, nunca ausente (v4.22)
    if malformed_private_cite(trace):
        return "missing", trace.strip(), None  # o marcador fora da forma não nomeia arquivo: ausente (v4.22)
    text = clean_ref(trace)
    if text.startswith("/") or re.match(r"[A-Za-z][A-Za-z0-9+.-]*://", text):
        return "absolute", text, None
    original = cut_ref(text)
    if any(original.startswith(p) for p in external_roots):
        return "external_root", original, None
    hit = exact_graph(original, graph_dir, graphs)
    if hit is not None:  # o caminho exato de um grafo do índice: o índice é a verdade
        return "resolved", original[2:] if original.startswith("./") else original, (hit, "file")
    if not original or not PATH_CHARS.fullmatch(original):
        return "not_path", original, None
    target = original
    while target.startswith("./"):
        target = target[2:]
    if not target:
        return "not_path", original, None
    gdir = pathlib.PurePosixPath(graph_dir)
    root_file = False
    if "/" not in original:  # nome solto: só o arquivo rastreado da raiz, com o nome exato, e sem homônimo vizinho
        if target in root_files and (root / target).is_file():
            root_file = True
            if str(gdir) != "." and ((root / gdir / target).exists() or (root / gdir.parent / target).exists()):
                root_file = False
        if not root_file:
            return "not_path", original, None
    first = original.split("/", 1)[0]
    if not root_file and not first.startswith(".") and "." in first:
        return "not_path", original, None  # um hostname: support.example.com/...
    base = root.resolve()
    candidates = [root / target, root / gdir / target]
    if str(gdir) != ".":
        candidates.append(root / gdir.parent / target)
    for c in candidates:
        try:
            full = c.resolve()
        except (OSError, RuntimeError):
            continue
        if (full == base or base in full.parents) and full.exists():  # fora da raiz não resolve: o CI não o tem
            return "resolved", target, (full.relative_to(base).as_posix() or ".", "dir" if full.is_dir() else "file")
    return "missing", target, None


def resolve_pointer(doc, locator):
    """True quando o JSON Pointer em fragmento (#, #/a/0, RFC 6901) resolve em doc: o fragmento perde o
    percent-encoding, cada token troca ~1 por / e ~0 por ~, objeto por chave e lista por índice decimal sem zero à
    esquerda (desde a 4.35.0)."""
    frag = urllib.parse.unquote(locator[1:])
    if frag == "":
        return True
    cur = doc
    for token in frag.split("/")[1:]:
        token = token.replace("~1", "/").replace("~0", "~")
        if isinstance(cur, dict) and token in cur:
            cur = cur[token]
        elif isinstance(cur, list) and INDEX.fullmatch(token) and int(token) < len(cur):
            cur = cur[int(token)]
        else:
            return False
    return True


_UNSET = object()


class TrackedIndex:
    """O que o git rastreia sob a raiz (4.49.0), com o caminho relativo a ela: é a fronteira do que a fonte pode ler. O
    arquivo não rastreado (o que o CI cria, o ignorado, o .git/config onde o actions/checkout grava o token) nunca é
    lido, e o disco não decide nada: o conteúdo lido é o blob do índice, e um link é seguido pelo blob dele. O que não
    está no índice é ausente, sem olhar o disco nem o histórico."""

    def __init__(self, root, entries):
        self.root = str(root)
        self.modes = entries  # caminho -> modo
        self.files = {n for n, m in entries.items() if m != "160000"}
        self.gitlinks = {n for n, m in entries.items() if m == "160000"}
        self.dirs = {"/".join(n.split("/")[:k]) for n in entries for k in range(1, n.count("/") + 1)}

    def follow(self, rel):
        """O arquivo regular rastreado que rel nomeia, com os links do índice seguidos (até 8), ou None: o link que
        sai da raiz, que passa por .git, ou que chega a algo não rastreado não é seguido."""
        import posixpath
        for _hop in range(8):
            mode = self.modes.get(rel)
            if mode is None or mode == "160000":
                return None
            if mode != "120000":
                return rel
            out = kg_query._git(self.root, "show", "--end-of-options", f":./{rel}", offline=True)
            if out.returncode != 0:
                return None
            link = out.stdout.decode("utf-8", "surrogateescape")
            if link.startswith("/"):
                return None
            rel = posixpath.normpath(posixpath.join(posixpath.dirname(rel), link))
            if rel == ".." or rel.startswith("../") or unsafe_target(rel):
                return None
        return None

    def in_gitlink(self, rel):
        return any(rel.startswith(g + "/") for g in self.gitlinks)


def tracked_index(root):
    """O TrackedIndex da raiz, ou None fora de um repo git (aí vale a regra de antes, só o disco)."""
    out = kg_query._git(str(root), "ls-files", "-s", "-z")
    if out.returncode != 0:
        return None
    entries = {}
    for rec in out.stdout.decode("utf-8", "surrogateescape").split("\0"):
        meta, tab, name = rec.partition("\t")
        if tab and name:
            entries[name] = meta.split(" ", 1)[0]
    return TrackedIndex(root, entries)


def unsafe_target(target):
    """O alvo com segmento vazio, . ou .., ou com um segmento .git em qualquer caixa (e com o ponto ou o espaço do fim
    que o Windows descarta): não se lê, porque só resolveria normalizando o caminho, ou cairia dentro do .git."""
    return any(seg in ("", ".", "..") or seg.rstrip(". ").casefold() == ".git" for seg in target.split("/"))


def locate_source(source, graph_dir, root, tracked=_UNSET, graphs=None):
    """(classe, alvo, caminho) do provenance.source como caminho do repo, para o locator: diferente do trace, o nome
    solto com extensão (gone.json) é caminho, porque a fonte não é prosa; absolute para URL ou caminho absoluto;
    not_path para o texto que não parece arquivo (a fala de alguém); outside_root para o que sai da raiz ou não é um
    caminho limpo (segmento ., .. ou .git; contado, não julgado); resolved, missing ou untracked contra a raiz, a pasta
    do grafo e a pasta pai dele. Num repo git, só o índice decide (4.49.0): resolved é o arquivo rastreado (o link do
    índice seguido até um arquivo rastreado), untracked é o que mora num submódulo ou o link do índice que não se segue
    (contado, nunca lido), e missing é todo o resto, o que não está no índice, exista ou não no disco. Fora do git, o
    disco, como antes. tracked: o tracked_index() já lido, para não chamar o git por nó. graphs (opcional): como no
    locate, o alvo que é EXATAMENTE o caminho de um grafo do índice resolve antes de virar not_path."""
    if malformed_private_cite(source):
        return "missing", source.strip(), None  # o marcador fora da forma não nomeia arquivo: ausente (v4.22)
    text = clean_ref(source)
    if text.startswith("/") or re.match(r"[A-Za-z][A-Za-z0-9+.-]*://", text):
        return "absolute", text, None
    target = cut_ref(text)
    while target.startswith("./"):
        target = target[2:]
    hit = exact_graph(target, graph_dir, graphs)
    if hit is not None:  # o caminho exato de um grafo do índice: o índice é a verdade
        return "resolved", target, (hit, "file")
    if not target or not PATH_CHARS.fullmatch(target) or "." not in target.rsplit("/", 1)[-1]:
        return "not_path", target, None
    if unsafe_target(target):
        return "outside_root", target, None
    if tracked is _UNSET:
        tracked = tracked_index(root)
    rels = candidate_paths(target, graph_dir)
    if tracked is not None:  # num repo git, só o índice decide: o disco (um stat, um arquivo do CI) não muda o resultado
        for rel in rels:
            real = tracked.follow(rel)
            if real is not None:
                return "resolved", target, (real, "file")
            if rel in tracked.dirs and rel not in tracked.modes:
                return "resolved", target, (rel, "dir")
        if any(rel in tracked.modes or tracked.in_gitlink(rel) for rel in rels):
            return "untracked", target, None  # no índice e não se segue (link para fora ou para o .git), ou num submódulo
        return "missing", target, None  # fora do índice: ausente, exista ou não no disco (nem stat, nem histórico)
    base = pathlib.Path(root).resolve()  # fora do git (uma pasta solta): a regra de antes, só o disco
    inside = False
    for rel in rels:
        try:
            full = (base / rel).resolve()
        except (OSError, RuntimeError):
            continue
        if full == base or base not in full.parents:
            continue
        inside = True
        if full.exists():
            return "resolved", target, (full.relative_to(base).as_posix(), "dir" if full.is_dir() else "file")
    return ("missing" if inside else "outside_root"), target, None


def check_locators(corpus, root, root_files, external_roots=(), located=frozenset()):
    """O provenance.locator que é JSON Pointer (#/...) contra o .json do repo que o nó nomeia: o do provenance.source
    quando ele é caminho do repo, senão o do trace (desde a 4.35.0). O que não se julga é contado: not_pointer (locator
    que não é ponteiro), absolute (fonte por URL ou caminho absoluto, sem caminho do repo) e no_json_file (o arquivo não
    é um .json do repo que existe)."""
    res = {"judged": 0, "resolved": 0, "missing": [], "unreadable": [],
           "skipped": {"not_pointer": 0, "absolute": 0, "no_json_file": 0, "outside_root": 0}}
    cache = {}
    tracked = tracked_index(root)
    for key in corpus.order:
        node = corpus.nodes[key]
        prov = node.get("provenance")
        locator = prov.get("locator") if isinstance(prov, dict) else None
        if not isinstance(locator, str) or not locator.strip():
            continue
        if key in located:
            continue  # o check_schemes já julgou este ponteiro (4.37.0); o que ele não pôde julgar segue aqui
        if is_private_cite(prov.get("source")):
            continue  # o locator é da fonte privada (v4.22), contada em schemes.private_cite: nunca vai ao trace
        locator = locator.strip()
        if not (locator == "#" or locator.startswith("#/")):
            res["skipped"]["not_pointer"] += 1
            continue
        gdir = pathlib.PurePosixPath(key[0]).parent.as_posix()
        path, absolute, gone, outside = None, False, None, False
        for which, anchor in (("source", prov.get("source")), ("trace", node.get("trace"))):
            if not isinstance(anchor, str) or not anchor.strip():
                continue  # o locator é da fonte: o source manda quando é caminho, e o trace só vale sem ele
            if which == "source":
                kind, target, found = locate_source(anchor, gdir, root, tracked)
            else:
                kind, target, found = locate(anchor, gdir, root, root_files, external_roots)
            if kind == "absolute":
                absolute = True
                continue
            if kind == "outside_root":
                outside = True
                break
            if kind == "untracked":
                break  # existe, mas o git não rastreia: nunca é lido (4.49.0), e conta como sem .json do repo
            if kind == "resolved":
                # o trace resolve pelo disco: o .json lido tem de ser rastreado, como a fonte (4.49.0)
                if found[1] == "file" and found[0].lower().endswith(".json") and \
                        (tracked is None or found[0] in tracked.files) and not unsafe_target(found[0]):
                    path = found[0]
                break  # um caminho do repo que existe e não é .json: o locator não é JSON Pointer dele
            if kind == "missing":
                gone = target  # o arquivo da fonte sumiu: o locator não se julga em outro arquivo
                break
        if outside:
            res["skipped"]["outside_root"] += 1
            continue
        if gone is not None:
            res["judged"] += 1
            res["missing"].append({"code": LOCATOR_MISSING, "file": key[0], "id": key[1], "target": gone,
                                   "locator": locator})
            continue
        if path is None:
            res["skipped"]["absolute" if absolute else "no_json_file"] += 1
            continue
        res["judged"] += 1
        if path not in cache:
            try:
                cache[path] = (True, json.loads(repo_bytes(root, path).decode("utf-8-sig")))  # o blob, no git
            except (OSError, ValueError, UnicodeDecodeError):
                cache[path] = (False, None)
        ok, doc = cache[path]
        entry = {"file": key[0], "id": key[1], "target": path, "locator": locator}
        if not ok:
            res["unreadable"].append({"code": LOCATOR_UNREADABLE, **entry})
        elif resolve_pointer(doc, locator):
            res["resolved"] += 1
        else:
            res["missing"].append({"code": LOCATOR_MISSING, **entry})
    return res


def scheme_of(prov):
    """O código do provenance.scheme (o alias vira o código), ou None sem scheme ou com um valor fora da tabela."""
    value = prov.get("scheme")
    if not isinstance(value, str):
        return None
    value = SCHEME_ALIASES.get(value, value)
    return value if value in READ_SCHEMES | FORM_SCHEMES else None


def read_source(source, gdir, root, withs, files=None, tracked=_UNSET):
    """(estado, alvo, bytes) da fonte que o provenance.source nomeia: ok com os bytes, absolute (URL ou caminho
    absoluto sem --with que case), missing (o arquivo não está no repo, ou não está no commit da URL), outside_root, ou
    not_path. Pelo --with, a URL <prefixo>/<ref>/<caminho> é lida no ref, de uma pasta git, com o mesmo cuidado do
    kg_query (--end-of-options: um ref que começa com - nunca vira opção). O ref que a pasta não tem é missing, e a
    pasta que não é a raiz de um clone git também (uma subpasta comum dentro de outro clone faria o git subir até ele):
    sem o git, o commit da URL não se confere, e ler a árvore julgaria outra versão da fonte em silêncio (o kg_query lê
    a árvore porque navega; aqui se verifica). O ref que não tem forma de commit (main, HEAD, uma tag) é unpinned: ele
    anda com o tempo, e o que se confere é uma fonte fixada."""
    if malformed_private_cite(source):
        return "missing", source.strip(), None  # o marcador fora da forma não nomeia arquivo: ausente (v4.22)
    text = source.strip().strip("\"'").strip()
    url = text.split("#", 1)[0].split("?", 1)[0]
    for prefix, folder in withs:
        if not url.startswith(prefix + "/"):
            continue
        ref, _sep, rel = url[len(prefix) + 1:].partition("/")
        while rel.startswith("./"):
            rel = rel[2:]
        if not ref or ref.startswith("-") or not rel or rel.startswith("/") or ".." in rel.split("/"):
            return "missing", url, None
        if not COMMIT_REF.fullmatch(ref):
            return "unpinned", url, None
        try:
            top = kg_query._git(folder, "rev-parse", "--show-toplevel")
            if top.returncode != 0 or pathlib.Path(top.stdout.decode("utf-8").strip()).resolve() != \
                    pathlib.Path(folder).resolve():
                return "missing", url, None
            full = kg_query.commit_of(folder, ref)
            if full is None:
                return "missing", url, None
            if not kg_query.commit_fixes(full, ref):
                return "unpinned", url, None  # o ref resolveu para um branch ou tag de nome hexadecimal, que anda
            out = kg_query._git(folder, "show", "--end-of-options", f"{ref}:./{rel}")
            return ("ok", url, out.stdout) if out.returncode == 0 else ("missing", url, None)
        except OSError:
            return "missing", url, None
    kind, target, found = locate_source(text, gdir, root, tracked)
    if kind != "resolved":
        return kind, target, None
    if found[1] != "file":
        return "not_path", target, None
    try:
        return "ok", found[0], repo_bytes(root, found[0], files)
    except OSError:
        return "missing", target, None


def repo_bytes(root, path, cache=None):
    """Os bytes de uma fonte do repo, como o git a versiona: num repo git, sempre o blob do índice (git show :caminho),
    nunca o disco (4.49.0). O arquivo rastreado que o CI reescreve antes dos testes (um segredo no lugar do
    placeholder) não pode virar um sim ou não no log, e um checkout com autocrlf (o padrão do git no Windows) não muda o
    sha256 de sistema para sistema. A edição local sem git add não é julgada até entrar no índice. OSError quando o
    índice não tem o blob (um conflito de merge sem o estágio 0). Fora de um repo git, o disco. cache guarda a leitura
    por caminho."""
    if cache is not None and path in cache:
        return cache[path]
    rel = "./" + path
    staged = kg_query._git(str(root), "ls-files", "-s", "--", rel)
    if staged.returncode == 0:
        out = kg_query._git(str(root), "show", "--end-of-options", f":0:{rel}", offline=True)
        if out.returncode != 0:
            raise OSError(path)
        data = out.stdout
    else:
        data = (pathlib.Path(root) / path).read_bytes()
    if cache is not None:
        cache[path] = data
    return data


def rfc5147_text(text):
    """O texto com cada quebra de linha (CRLF, LF ou CR) como um só caractere, como manda a RFC 5147 §4.1."""
    return text.replace("\r\n", "\n").replace("\r", "\n")


def text_in_range(text, locator):
    """O locator text (RFC 5147) cabe no texto? True, False, ou None quando o locator não segue a gramática da norma.
    Posições contadas a partir de 0, como fronteiras, de 0 ao número de linhas (line) ou de caracteres (char, em code
    points), com cada quebra de linha, CRLF, LF ou CR, contada como um caractere; o início não passa do fim. O
    ;length= da norma é aceito e não é conferido (o hash vai no provenance.sha256)."""
    m = TEXT_LOCATOR.fullmatch(locator)
    if not m:
        return None
    norm = rfc5147_text(text)
    if m.group(1) == "line":
        total = norm.count("\n") + (1 if norm and not norm.endswith("\n") else 0)
    else:
        total = len(norm)
    if m.group(2) is None:  # ,N: do começo até N
        start, end = 0, int(m.group(4))
    else:
        start = int(m.group(2))
        if m.group(3) is None:  # N: uma posição só
            end = start
        elif m.group(3) == "":  # N,: de N até o fim
            end = total
        else:
            end = int(m.group(3))
    return 0 <= start <= end <= total


def csv_in_range(text, locator):
    """O locator csv (RFC 7111 §3) existe no CSV? True, False, ou None fora da gramática da norma: uma seleção é só
    row=, só col= ou só cell=, com posições a partir de 1 e * para a última. A coluna de uma célula é conferida contra
    a linha dela, não contra a maior linha do arquivo."""
    import csv as _csv
    import io
    m = CSV_LOCATOR.fullmatch(locator)
    if not m:
        return None
    rows = list(_csv.reader(io.StringIO(text)))
    nrows, ncols = len(rows), max((len(r) for r in rows), default=0)

    def pos(value, last):
        return last if value == "*" else int(value)

    kind, _eq, specs = locator.partition("=")
    for spec in specs.split(";"):
        if kind in ("row", "col"):
            total = nrows if kind == "row" else ncols
            first, _sep, second = spec.partition("-")
            lo, hi = pos(first, total), pos(second, total) if second else pos(first, total)
            if not 1 <= lo <= hi <= total:
                return False
        else:
            first, _sep, second = spec.partition("-")
            r1, c1 = first.split(",")
            r1 = pos(r1, nrows)
            if not 1 <= r1 <= nrows:
                return False
            c1 = pos(c1, len(rows[r1 - 1]))
            if not 1 <= c1 <= len(rows[r1 - 1]):
                return False
            if second:
                r2, c2 = second.split(",")
                r2 = pos(r2, nrows)
                if not r1 <= r2 <= nrows:
                    return False
                c2 = pos(c2, len(rows[r2 - 1]))
                if not c1 <= c2 <= len(rows[r2 - 1]):
                    return False
    return True


def quote_found(text, locator):
    """O texto exato do locator (sem as aspas em volta) aparece na fonte? Os espaços em sequência contam como um só,
    dos dois lados (a citação copiada de um texto quebrado em linhas). None para a citação em branco."""
    exact = locator.strip()
    for pair in QUOTES:
        if len(exact) >= 2 and exact[0] == pair[0] and exact[-1] == pair[1]:
            exact = exact[1:-1]
            break
    if not exact.strip():
        return None
    squash = lambda s: " ".join(s.split())  # noqa: E731
    return exact in text or squash(exact) in squash(text)


def kg_node_found(name, text, locator):
    """O locator kg-node (#ID ou ID) é o id de um nó do grafo lido? None quando o locator não tem a forma de um id."""
    nid = locator.strip()
    nid = nid[1:] if nid.startswith("#") else nid
    if not KG_NODE.fullmatch(nid):
        return None
    _tree, doc, code = kg_validate.parse_v1(kg_validate.as_source(name, text))
    if code or not isinstance(doc, dict) or not isinstance(doc.get("nodes"), list):
        return False
    return any(isinstance(n, dict) and n.get("id") == nid for n in doc["nodes"])


def pointer_found(text, locator):
    """O JSON Pointer (RFC 6901, /a/b ou o fragmento #/a/b) resolve no JSON? None fora da forma do schema (o texto em
    branco, o fragmento com espaço cru); False quando o JSON não se lê, que também é a fonte que não sustenta o
    locator. O locator chega sem strip: uma chave que termina em espaço é outra chave."""
    if not locator or not JSON_POINTER.fullmatch(locator):
        return None
    try:
        doc = json.loads(text)
    except ValueError:
        return False
    if locator.startswith("#"):
        return resolve_pointer(doc, locator)
    return resolve_pointer(doc, "#" + urllib.parse.quote(locator, safe="/~"))


def check_schemes(corpus, root, withs=()):
    """O locator lido pelo provenance.scheme e o provenance.sha256 contra a fonte (desde a 4.37.0, contrato v4.17). A
    fonte é o arquivo do repo que o source nomeia ou, pelo --with, o arquivo da URL no commit fixado. O sha256 confere
    os bytes da fonte. O locator é lido pelos esquemas que abrem a fonte: text, csv, quote, kg-node e json-pointer (este
    numa fonte .json, no repo ou pelo --with, nas duas formas da RFC 6901). O que se declara e não se julga é contado em
    skipped, nunca como ok: form_only (pdf, media, html e, desde o v4.31, receipt, julgados só pela forma no schema), absolute, missing_source,
    not_path, outside_root, unpinned (o ref da URL não é um commit), malformed (o locator fora da gramática do esquema,
    o scheme fora da tabela ou o sha256 fora da forma, que o schema SHOULD já alerta), not_json e not_text. Devolve
    também, fora da saída, o conjunto dos nós cujo locator foi julgado aqui (o check_locators não os julga de novo)."""
    keys = ("form_only", "absolute", "missing_source", "not_path", "outside_root", "unpinned", "malformed", "not_json",
            "not_text", "not_canonical", "untracked")
    res = {"judged": 0, "ok": 0, "sha256_checked": 0, "node_sha256_checked": 0, "failures": [],
           "skipped": {k: 0 for k in keys}, "repo_refs": 0, "missing_sources": [], "absolute_urls": 0,
           "private_cite": 0}
    located = set()
    cache, files = {}, {}
    tracked = tracked_index(root)  # uma leitura do índice por rodada
    for key in corpus.order:
        node = corpus.nodes[key]
        prov = node.get("provenance")
        if not isinstance(prov, dict) or not isinstance(prov.get("source"), str):
            continue
        if is_private_cite(prov["source"]):
            res["private_cite"] += 1  # a citação privada declarada (v4.22): nunca lida, nunca ausente, nunca à rede
            continue
        if REF_FORM.fullmatch(prov["source"].strip()):
            res["repo_refs"] += 1  # a classe própria (4.44.0), que não muda as outras contas nem o rc
        raw_scheme, raw_sha = prov.get("scheme"), prov.get("sha256")
        if raw_scheme is None and raw_sha is None and prov.get("node_sha256") is None:
            continue
        scheme = scheme_of(prov)
        sha = raw_sha if isinstance(raw_sha, str) and SHA256.fullmatch(raw_sha) else None
        # o que foi declarado e não se julga: o scheme fora da tabela, o hash fora da forma, o esquema só de forma
        unjudged = []
        if raw_scheme is not None and scheme is None:
            unjudged.append("malformed")
        if raw_sha is not None and sha is None:
            unjudged.append("malformed")
        if scheme in FORM_SCHEMES:
            unjudged.append("form_only")
        raw_node_sha = prov.get("node_sha256")
        node_sha = raw_node_sha if isinstance(raw_node_sha, str) and SHA256.fullmatch(raw_node_sha) else None
        if raw_node_sha is not None and (node_sha is None or scheme != "kg-node"):
            unjudged.append("malformed")  # fora da forma, ou sem o scheme kg-node que o define
            node_sha = None
        if scheme not in READ_SCHEMES and sha is None:
            for k in dict.fromkeys(unjudged or ["malformed"]):
                res["skipped"][k] += 1
            continue
        gdir = pathlib.PurePosixPath(key[0]).parent.as_posix()
        ck = (prov["source"], gdir)
        if ck not in cache:
            cache[ck] = read_source(prov["source"], gdir, root, withs, files, tracked)
        state, target, data = cache[ck]
        if state != "ok":
            res["skipped"]["missing_source" if state == "missing" else state] += 1
            if state == "absolute" and "://" in target:
                res["absolute_urls"] += 1  # fora da saída JSON: o gate separa a URL do caminho absoluto
            if state == "missing":
                res["missing_sources"].append({"file": key[0], "id": key[1], "target": target})
            continue
        raw_locator = prov.get("locator") if isinstance(prov.get("locator"), str) else ""
        locator = raw_locator if scheme == "json-pointer" else raw_locator.strip()
        entry = {"file": key[0], "id": key[1], "target": target, "locator": locator, "scheme": scheme}
        failed = None
        if sha is not None and hashlib.sha256(data).hexdigest() != sha:
            failed = SHA_MISMATCH
        if failed is None and scheme in READ_SCHEMES:
            try:
                text = data.decode("utf-8-sig")
            except UnicodeDecodeError:
                text = None
            if text is None:
                unjudged.append("not_text")
            elif scheme == "json-pointer" and not target.lower().endswith(".json"):
                unjudged.append("not_json")
            else:
                found = {"text": text_in_range, "csv": csv_in_range, "quote": quote_found,
                         "json-pointer": pointer_found}.get(scheme)
                fits = kg_node_found(target, text, locator) if scheme == "kg-node" else found(text, locator)
                if fits is None:
                    unjudged.append("malformed")
                else:
                    located.add(key)
                    if not fits:
                        failed = QUOTE_MISSING if scheme == "quote" else OUT_OF_RANGE
                    elif node_sha is not None:
                        res["node_sha256_checked"] += 1
                        nid = locator[1:] if locator.startswith("#") else locator
                        _tree, doc, _code = kg_validate.parse_v1(kg_validate.as_source(target, text))
                        digest = kg_validate.node_digest(doc, nid)
                        if digest is None:  # o nó se repete ou não tem forma JCS: não há hash a conferir
                            unjudged.append("not_canonical")
                            res["node_sha256_checked"] -= 1
                        elif digest != node_sha:
                            failed = NODE_SHA_MISMATCH
        for k in dict.fromkeys(unjudged):  # um motivo conta uma vez por nó
            res["skipped"][k] += 1
        if sha is None and key not in located and failed is None:
            continue  # nem o hash nem o locator foram julgados: o nó fica só em skipped
        res["judged"] += 1
        res["sha256_checked"] += 1 if sha is not None else 0
        if failed:
            res["failures"].append({"code": failed, **entry})
        else:
            res["ok"] += 1
    return res, located


def contract_words():
    """O vocabulário do contrato em maiúsculas (os tipos de aresta e os valores de enum na forma de id), que uma página
    cita entre crases sem ser id de nó."""
    words = set()

    def walk(o):
        if isinstance(o, dict):
            for v in o.values():
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)
        elif isinstance(o, str) and re.fullmatch(r"[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+", o):
            words.add(o)
    walk(json.loads(kg_validate.CONTRACT_MUST.read_text(encoding="utf-8")))
    return words


def prose_blocks(body, anchored):
    """Os blocos de prosa de uma página, para a fidelidade (4.47.0): (linha, texto, o título da seção ancora). Bloco é o
    parágrafo ou o item de lista; ficam fora o código cercado (a cerca fecha só com o mesmo caractere, comprimento igual
    ou maior e nada depois), o código indentado em quatro espaços, o título ATX (# seguido de espaço) e o setext (=== ou
    --- sob a linha), a linha de tabela, a citação (>), o HTML e o comentário. anchored(texto) diz se o texto cita um id
    que resolve. A linha conta só o \\n, como o arquivo (U+2028 não quebra linha aqui)."""
    out, cur, start, heading_ok, fence = [], [], 0, False, None

    def flush():
        if cur:
            out.append((start, " ".join(cur), heading_ok))
            cur.clear()

    for n, raw in enumerate(body.split("\n"), 1):
        line = raw.rstrip("\r")
        s = line.strip()
        if fence:
            m = re.match(r"(`{3,}|~{3,})\s*$", s)
            if m and m.group(1)[0] == fence[0] and len(m.group(1)) >= len(fence):
                fence = None
            continue
        m = re.match(r"(`{3,}|~{3,})", s)
        if m:
            flush()
            fence = m.group(1)
            continue
        if re.match(r"#{1,6}(?:\s|$)", s):
            flush()
            heading_ok = anchored(s)
            continue
        if cur and re.fullmatch(r"=+|-+", s):  # setext: a linha de cima vira título
            heading_ok = anchored(" ".join(cur))
            cur.clear()
            continue
        if not cur and (line.startswith("    ") or line.startswith("\t")):
            continue  # código indentado
        if not s or s.startswith(("|", ">", "<")) or re.fullmatch(r"(?:[-*_]\s*){3,}", s):
            flush()
            continue
        if re.match(r"(?:[-*+]|\d+[.)])\s", s):
            flush()
        if not cur:
            start = n
        cur.append(s)
    flush()
    return out


def kg_targets(value):
    """Os grafos de um kg: do frontmatter (desde o candidato 15 da v5): o texto, ou cada item de uma lista, partido em
    espaço, vírgula, ponto e vírgula e no «](» de um link Markdown; sem aspas, parênteses e colchetes em volta, nem a
    pontuação final; fica o pedaço que termina em .kg.yaml ou .kg.json, caminho ou URL. O resto é comentário
    («caminho — por quê», «caminho ← nota», a URL de outra coisa), e não é lido. Nada que pareça grafo dá a lista vazia."""
    items = value if isinstance(value, list) else [value]
    out = []
    for item in items:
        if not isinstance(item, str):
            continue
        for token in re.split(r"[\s;,]+|\]\(", item):
            token = token.strip(KG_REF_TRIM).rstrip(KG_REF_TAIL).strip(KG_REF_TRIM)
            if token.startswith(KG_NODE_URL):
                continue  # o ponteiro a um nó não é grafo a ler
            if token and token.endswith(kg_query.GRAPH_SUFFIXES) and token not in out:
                out.append(token)
    return out


def kg_text(value):
    """O valor do kg: em texto legível, para o aviso: a lista vira itens separados por «; »."""
    if value is None:
        return ""
    if isinstance(value, list):
        return "; ".join(kg_text(v) for v in value)[:200]
    if isinstance(value, (dict, bool, int, float)):
        return json.dumps(value, ensure_ascii=False, default=str)[:200]
    return str(value)[:200]


def _local(ref):
    while ref.startswith("./"):
        ref = ref[2:]
    return ref


def projection(root, pages, withs=(), exclude=(), defaults=True):
    """O checador de projeção (4.35.0): cada página .md com projection_of no frontmatter, e cada id que ela cita entre
    crases, contra os grafos que ela declara. Os baldes: resolved (num grafo do projection_of), elsewhere (em outro
    grafo do corpus, não declarado: aviso), outside (o projection_of declara uma URL de outro repositório que o --with
    não carregou: não julgado) e missing (integrity.projection-id-missing). Ficam fora, contados: o vocabulário do
    contrato e o projection_ignore da página. Desde a 4.46.0, aditivo na projection/1: o id que resolve SÓ em nós
    superseded ou refuted dos grafos declarados entra também em superseded_cited, como aviso: a página se apoia no que
    o grafo já trocou ou derrubou. Se algum grafo declarado tem o id vivo, não avisa. O rc não muda. Desde a 4.47.0, a página que
    declara projection_faithful: true tem cada bloco de prosa (parágrafo ou item de lista, com FAITHFUL_MIN_WORDS
    palavras ou mais, fora de código, título, tabela, citação e HTML) cobrado: ele cita entre crases um id que resolve num
    grafo do projection_of (o ignorado e o de outro grafo não ancoram), ou o título da seção dele cita. O texto vai
    cortado em 120 caracteres. O que falta entra em unanchored (integrity.projection-unanchored) e reprova (rc 1). É presença de
    citação, não prova de que a frase se apoia no nó: isso é leitura humana. Desde o candidato 15 da v5 (aditivo na
    projection/1), o kg: do frontmatter também declara a projeção: a página sem projection_of e com kg: é conferida
    contra os grafos do kg: (kg_targets), e conta em kg_pages. Ali nada reprova, para o que passava seguir passando: o
    id que não resolve vai a kg_missing, e o kg: que não dá um grafo que se lê vai a kg_unresolved, os dois avisos; a
    página do kg: que não cita id vai a kg_uncited, e o id dela que mora em outro grafo, ou fica sem veredito porque o
    grafo não foi lido, vai a kg_elsewhere e kg_outside, e o id dela que resolve só em nó superseded ou refuted vai a
    kg_superseded_cited (avisos, com a forma de uncited, elsewhere, outside e superseded_cited, que ficam só com as
    páginas do projection_of, como antes do candidato 15); o
    frontmatter que não se lê, o corpo fora de UTF-8 e a marca malformada (projection_ignore, projection_faithful) da
    página que só o kg: trouxe vão a kg_broken, também aviso, e a página não é conferida. Com
    os dois campos, vale o projection_of, e o grafo do kg: que ele não lista vai a kg_mismatch (aviso). O
    projection_faithful só vale com projection_of. ValueError: frontmatter que não se lê ou --root que não é pasta."""
    root = pathlib.Path(root)
    if not root.is_dir():
        raise ValueError(_("--root {root} is not a directory").format(root=root))
    corpus = kg_query.load(str(root), (), exclude, defaults)
    corpus.withs = list(withs)
    every = {}
    for f, i in corpus.order:
        every.setdefault(i, []).append(f)
    if not pages:
        out = kg_query._git(str(root), "ls-files", "-z", "--", "*.md")
        pages = [n for n in out.stdout.decode("utf-8", "surrogateescape").split("\0") if n
                 and not any(fnmatch.fnmatch(n, g) for g in (kg_query.DEFAULT_EXCLUDE if defaults else ()) + tuple(exclude))]
        explicit = False
    else:
        explicit = True
    words = contract_words()
    res = {"pages": 0, "cited": 0, "resolved": 0, "elsewhere": [], "outside": [], "missing": [], "graph_errors": [],
           "unpinned": [], "uncited": [], "superseded_cited": [], "unanchored": [],
           "kg_pages": 0, "kg_missing": [], "kg_unresolved": [], "kg_mismatch": [], "kg_broken": [],
           "kg_uncited": [], "kg_elsewhere": [], "kg_outside": [], "kg_superseded_cited": [],
           "skipped": {"contract": 0, "ignored": 0, "no_projection": 0}}
    for page in pages:
        try:
            raw = (root / page).read_bytes()
        except OSError:
            if explicit:
                raise ValueError(_("{page}: the page does not read").format(page=page))
            continue  # rastreada e apagada da árvore: na varredura, não é página
        text = raw.decode("utf-8", "replace").lstrip("\ufeff")
        m = FRONTMATTER.match(text)
        if not explicit and (not m or ("projection_of" not in m.group(1) and not KG_KEY.search(m.group(1)))):
            continue  # na varredura, só a página que declara projeção: o frontmatter alheio não é julgado
        # a página que só o kg: traz à varredura (sem projection_of no frontmatter) era pulada antes do candidato 15:
        # o defeito dela vira aviso em kg_broken, nunca rc 2 (a regressão que a revisão separada do PR #526 pegou)
        kg_scan = not explicit and "projection_of" not in m.group(1)
        try:
            meta = yaml.safe_load(m.group(1)) if m else None
        except yaml.YAMLError as exc:
            if kg_scan:
                res["kg_broken"].append({"page": page, "reason": _("the front matter does not read ({error})").format(
                    error=" ".join(str(exc).split())[:200])})
                continue
            raise ValueError(_("{page}: the front matter does not read ({error})").format(page=page, error=exc))
        if b"\xef\xbf\xbd" not in raw and "\ufffd" in text:
            if kg_scan:
                res["kg_broken"].append({"page": page, "reason": _("the page is not UTF-8")})
                continue
            raise ValueError(_("{page}: the page is not UTF-8").format(page=page))
        decl = meta.get("projection_of") if isinstance(meta, dict) else None
        has_kg = isinstance(meta, dict) and "kg" in meta
        via_kg = False  # a página que só o kg: declara: conferida, e nada nela reprova
        if not decl and has_kg:
            targets = kg_targets(meta["kg"])
            if not targets:  # o kg: que não nomeia um grafo: aviso, e a página fica sem conferência
                res["kg_unresolved"].append({"page": page, "kg": kg_text(meta["kg"])})
                continue
            decl, via_kg = targets, True
        if not decl:  # ausente, ou declarado vazio: contado, nunca em silêncio
            if explicit or (isinstance(meta, dict) and "projection_of" in meta):
                res["skipped"]["no_projection"] += 1
            continue
        if isinstance(decl, str):
            decl = [decl]
        ignore = meta.get("projection_ignore") or []
        if via_kg and (not isinstance(ignore, list) or meta.get("projection_faithful") not in (None, True, False)):
            res["kg_broken"].append({"page": page, "reason": _(
                "projection_ignore is a list of text, and projection_faithful is true or false")})
            continue  # sem projection_of, a marca malformada não reprova: avisa, e a página fica sem conferência
        if not isinstance(decl, list) or not all(isinstance(d, str) for d in decl) or not isinstance(ignore, list):
            raise ValueError(_("{page}: projection_of and projection_ignore are lists of text").format(page=page))
        if has_kg and not via_kg:  # os dois campos: vale o projection_of, e o kg: que aponta para fora dele avisa
            listed = {_local(d.strip()) for d in decl}
            extra = [t for t in kg_targets(meta["kg"]) if _local(t) not in listed]
            if extra:
                res["kg_mismatch"].append({"page": page, "kg": extra, "projection_of": [d.strip() for d in decl]})
        res["pages"] += 1
        res["kg_pages"] += via_kg
        graph_errors = res["kg_unresolved"] if via_kg else res["graph_errors"]
        files, unloaded = set(), []
        for d in decl:
            d = d.strip()
            if "://" in d:
                got = kg_query.load_external(corpus, d)
                if got:
                    files.add(d)
                    if not corpus.external[d]["pinned"] and d not in res["unpinned"]:
                        res["unpinned"].append(d)  # lido da árvore: o ref da URL não está na pasta do --with
                elif got is False:  # o --with cobre a URL, e o grafo não se lê: é erro, não "outro repositório"
                    graph_errors.append({"page": page, ("kg" if via_kg else "graph"): d})
                    unloaded.append(d)  # o id que ele teria não é julgado: sem leitura, não há veredito sobre o id
                else:
                    unloaded.append(d)
                continue
            rel = _local(d)
            if rel in corpus.files and not any(u["file"] == rel for u in corpus.unreadable):
                files.add(rel)
            else:
                graph_errors.append({"page": page, ("kg" if via_kg else "graph"): d})
                unloaded.append(d)  # idem: o erro do grafo reprova a página, e o id fica sem veredito
        known = {i for f, i in corpus.order if f in files}
        body = text[m.end():] if m else text
        faithful = meta.get("projection_faithful")
        if faithful not in (None, True, False):
            raise ValueError(_("{page}: projection_faithful is true or false").format(page=page))
        if faithful and not via_kg:
            offset = text[:m.end()].count("\n") if m else 0
            def anchored(text):  # só o id que resolve num grafo declarado ancora: nem o ignorado nem o de outro grafo
                return any(c in known and c not in ignore and c not in words for c in CITED_ID.findall(text))

            for line, block, covered in prose_blocks(body, anchored):
                if len(block.split()) >= FAITHFUL_MIN_WORDS and not covered and not anchored(block):
                    res["unanchored"].append({"code": PROJECTION_UNANCHORED, "page": page, "line": line + offset,
                                              "text": block[:120]})
        found = list(dict.fromkeys(CITED_ID.findall(body)))
        if not found:  # declara projeção e não cita id entre crases: nada foi conferido, e isso não passa calado
            res["kg_uncited" if via_kg else "uncited"].append(page)
        for cited in found:
            if cited in words:
                res["skipped"]["contract"] += 1
                continue
            if cited in ignore:
                res["skipped"]["ignored"] += 1
                continue
            res["cited"] += 1
            entry = {"page": page, "id": cited}
            if cited in known:
                res["resolved"] += 1
                states = [corpus.nodes[(f, i)].get("status") for f, i in corpus.order
                          if i == cited and f in files and isinstance(corpus.nodes.get((f, i)), dict)]
                if states and all(s in ("superseded", "refuted") for s in states):
                    res["kg_superseded_cited" if via_kg else "superseded_cited"].append(
                        {**entry, "status": sorted(states)[-1]})
            elif cited in every:
                res["kg_elsewhere" if via_kg else "elsewhere"].append({**entry, "graphs": sorted(set(every[cited]))[:5]})
            elif unloaded:
                res["kg_outside" if via_kg else "outside"].append({**entry, "declared": unloaded})
            elif via_kg:
                res["kg_missing"].append(entry)
            else:
                res["missing"].append({"code": PROJECTION_MISSING, **entry})
    return res


def check(corpus, root, external_roots=(), withs=()):
    """{graphs, judged, resolved, resolved_targets: [...], missing: [...], skipped: {absolute, external_root, not_path,
    not_text}}. O trace que não é texto (lista, mapa, número) entra em not_text: o gate já o reprova (form.type), e
    aqui ele não some. resolved_targets (desde a 4.25.1) diz onde cada trace resolvido mora, para quem monta um índice
    de leitura a partir dele."""
    root = pathlib.Path(root)
    root_files = tracked_root_files(root)
    res = {"graphs": len(corpus.files) - len(corpus.unreadable), "judged": 0, "resolved": 0, "resolved_targets": [],
           "missing": [],
           "skipped": {"absolute": 0, "external_root": 0, "not_path": 0, "not_text": 0, "private_cite": 0}}
    for key in corpus.order:
        node = corpus.nodes[key]
        if "trace" not in node:
            continue
        trace = node["trace"]
        if not isinstance(trace, str):
            res["skipped"]["not_text"] += 1
            continue
        if not trace.strip():
            continue
        if is_private_cite_trace(trace):
            res["skipped"]["private_cite"] += 1  # a citação a nó privado (v4.22): nunca lida, nunca ausente
            continue
        kind, target, path = locate(trace, pathlib.PurePosixPath(key[0]).parent.as_posix(), root, root_files,
                                external_roots)
        if kind in res["skipped"]:
            res["skipped"][kind] += 1
            continue
        res["judged"] += 1
        node_type = node.get("node_type") if isinstance(node.get("node_type"), str) else None
        if kind == "resolved":
            res["resolved"] += 1
            res["resolved_targets"].append({"file": key[0], "id": key[1], "node_type": node_type, "target": target,
                                            "path": path[0], "kind": path[1]})
        else:
            res["missing"].append({"code": CODE, "file": key[0], "id": key[1], "node_type": node_type,
                                   "target": target})
    res["schemes"], located = check_schemes(corpus, root, withs)
    res["locators"] = check_locators(corpus, root, root_files, external_roots, located)
    return res


def main(argv=None):
    ap = argparse.ArgumentParser(description=_("The trace that does not resolve: each node's trace: anchor against "
                                               "the files of the repository."))
    ap.add_argument("command", choices=("check", "projection", "digest", "private-cite-id"))
    ap.add_argument("pages", nargs="*", metavar=_("PAGE.md"),
                    help=_("projection: the pages to check (default: every tracked .md with projection_of)"))
    ap.add_argument("--with", action="append", default=[], dest="withs", metavar=_("PREFIX=FOLDER"),
                    help=_("read a file of another repository that a URL names, in the commit of the URL: the graph of "
                           "projection_of, or the provenance.source of check"))
    ap.add_argument("--root", default=".", help=_("the repository root (default: .)"))
    ap.add_argument("--exclude", action="append", default=[], metavar="GLOB",
                    help=_("paths to leave out (repeatable), added to the defaults"))
    ap.add_argument("--no-default-excludes", action="store_true", help=_("also read the vendor and the fixtures"))
    ap.add_argument("--external-root", action="append", default=[], metavar=_("PREFIX"),
                    help=_("a trace prefix that lives outside the repository (repeatable), counted apart"))
    ap.add_argument("--strict-sources", action="store_true",
                    help=_("check: a source with a scheme or a sha256 that is absent, in the repository or at the commit of "
                           "a URL read with --with, gives rc 4 instead of only being counted, and the JSON output is then "
                           "kg-ssot.trace/2; a source with neither, a URL with a commit and no hash included, is not judged"))
    ap.add_argument("--format", default="human", choices=("human", "json"))
    args = ap.parse_intermixed_args(argv)  # as páginas podem vir depois das opções
    kg_validate._utf8_stdio()
    if args.command == "private-cite-id":
        if args.pages:
            print(_("BROKEN INPUT  {error}").format(error=_("private-cite-id takes no argument")), file=sys.stderr)
            return 2
        print(new_private_cite())
        return 0
    if not pathlib.Path(args.root).is_dir():
        print(_("BROKEN INPUT  {error}").format(error=_("--root {root} is not a directory").format(root=args.root)),
              file=sys.stderr)
        return 2
    if args.command == "digest":
        return main_digest(args)
    if args.command == "projection":
        return main_projection(args)
    if args.pages:
        print(_("BROKEN INPUT  {error}").format(error=_("pages go with projection")), file=sys.stderr)
        return 2
    try:
        withs = [kg_query.with_spec(w) for w in args.withs]
    except ValueError as exc:
        print(_("BROKEN INPUT  {error}").format(error=exc), file=sys.stderr)
        return 2
    if any(not p or p.startswith("/") for p in args.external_root):
        print(_("BROKEN INPUT  {error}").format(error=_("--external-root takes a relative prefix")), file=sys.stderr)
        return 2
    try:
        # as pastas de fixture de outros ecossistemas, em qualquer nível, ficam de fora ANTES da leitura: um grafo
        # ilegível de propósito ali não pode virar unreadable nem contar em graphs
        fixtures = [] if args.no_default_excludes else [p for seg in sorted(FIXTURE_SEGMENTS)
                                                        for p in (f"{seg}/*", f"*/{seg}/*")]
        corpus = kg_query.load(args.root, (), list(args.exclude) + fixtures, not args.no_default_excludes)
    except (OSError, ValueError, UnicodeDecodeError) as exc:
        print(_("BROKEN INPUT  {error}").format(error=exc), file=sys.stderr)
        return 2
    res = check(corpus, args.root, args.external_root, withs)
    repo_refs, absent = res["schemes"]["repo_refs"], res["schemes"]["missing_sources"]
    del res["schemes"]["absolute_urls"]
    private_sources, private_traces = res["schemes"]["private_cite"], res["skipped"]["private_cite"]
    if not private_sources:  # só quando ocorre (v4.22): a saída sem marcador segue válida no schema da 4.50
        del res["schemes"]["private_cite"]
    if not private_traces:
        del res["skipped"]["private_cite"]
    if not res["schemes"]["skipped"]["untracked"]:  # só quando ocorre: a saída de antes segue válida no schema da 4.48
        del res["schemes"]["skipped"]["untracked"]
    if not repo_refs:  # o campo só existe quando a forma ocorre: fora disso, o kg-ssot.trace/1 é o de sempre
        del res["schemes"]["repo_refs"]
    if not args.strict_sources:
        del res["schemes"]["missing_sources"]
    if args.format == "json":
        print(json.dumps({"schema_version": EXTENDED_VERSION if args.strict_sources or repo_refs else SCHEMA_VERSION, **res,
                          "unreadable": corpus.unreadable}, ensure_ascii=False, indent=1))
    else:
        for m in res["missing"]:
            print(f"{CODE}  {m['file']}#{m['id']}  → {m['target']}  {kg_validate.message_of(CODE)}")
        loc = res["locators"]
        for m in loc["missing"] + loc["unreadable"]:
            print(f"{m['code']}  {m['file']}#{m['id']}  → {m['target']}{m['locator']}  {kg_validate.message_of(m['code'])}")
        sch = res["schemes"]
        for m in sch["failures"]:
            print(f"{m['code']}  {m['file']}#{m['id']}  → {m['target']} [{m['scheme'] or 'sha256'}] {m['locator']}  "
                  f"{kg_validate.message_of(m['code'])}")
        for u in corpus.unreadable:
            print(_("UNREADABLE  {file}  {code}").format(file=u["file"], code=u["code"]))
        if sch["judged"] or any(sch["skipped"].values()):
            ss = sch["skipped"]
            print(_("· {judged} source(s) read by scheme or sha256: {ok} ok, {failed} failed ({sha} sha256 checked); "
                    "not judged (counted): {form} form only, {absolute} URL with no --with, {missing} source not found, "
                    "{malformed} malformed scheme, locator or hash, {other} other").format(
                        judged=sch["judged"], ok=sch["ok"], failed=len(sch["failures"]), sha=sch["sha256_checked"],
                        form=ss["form_only"], absolute=ss["absolute"], missing=ss["missing_source"],
                        malformed=ss["malformed"],
                        other=ss["not_path"] + ss["outside_root"] + ss["unpinned"] + ss["not_json"]
                        + ss["not_text"] + ss["not_canonical"] + ss.get("untracked", 0)))
        if loc["judged"] or loc["skipped"]["no_json_file"] or loc["skipped"]["absolute"]:
            ls = loc["skipped"]
            print(_("· {judged} JSON locator(s) judged: {resolved} resolve, {missing} missing, {unreadable} unreadable "
                    "file; not judged (counted): {absolute} URL or absolute source, {nofile} with no JSON file of the "
                    "repository").format(judged=loc["judged"], resolved=loc["resolved"], missing=len(loc["missing"]),
                                         unreadable=len(loc["unreadable"]), absolute=ls["absolute"],
                                         nofile=ls["no_json_file"]))
        if private_sources or private_traces:
            print(_("· {sources} provenance.source and {traces} trace as private-cite: (a node in a private repository, "
                    "declared not checkable): never read, never missing").format(sources=private_sources,
                                                                                 traces=private_traces))
        if repo_refs:
            print(_("· {n} provenance.source in the form repo#id@commit, not read here: kg_refs pins compares them").format(n=repo_refs))
        if args.strict_sources:
            for m in absent:
                print(_("SOURCE MISSING  {file}#{id}  → {target}").format(file=m["file"], id=m["id"], target=m["target"]))
        s = res["skipped"]
        if not res["graphs"] and not corpus.unreadable:  # nenhum grafo lido não é "todo trace resolve"
            print(_("· no graph read: git tracks no .kg.yaml or .kg.json under {root} outside the excludes").format(
                root=args.root))
        print(_("· {judged} trace(s) judged: {resolved} resolve, {missing} missing; not judged (counted): {absolute} "
                "absolute or URL, {external} external root, {not_path} not a path, {not_text} not text").format(
                    judged=res["judged"], resolved=res["resolved"], missing=len(res["missing"]),
                    absolute=s["absolute"], external=s["external_root"], not_path=s["not_path"],
                    not_text=s["not_text"]))
    if (res["missing"] or corpus.unreadable or res["locators"]["missing"] or res["locators"]["unreadable"]
            or res["schemes"]["failures"]):
        return 1
    if args.strict_sources and absent:
        return 4
    return 3 if not res["graphs"] else 0  # o corpus vazio tem rc próprio: zero lido não é "tudo resolve"


def main_digest(args):
    """kg_trace.py digest ARQUIVO#ID...: o provenance.node_sha256 de cada nó (contrato v4.18), o SHA-256 do JCS (RFC
    8785) do nó no modelo canônico do grafo, para quem anota a ponte kg-node. rc 0 · 1 nó que não existe ou se repete
    (NOT FOUND), grafo que não parseia (UNREADABLE, desde a 4.39.1, com o código do leitor) ou nó sem forma JCS, como um
    inteiro fora de ±(2^53−1) (NO CANONICAL FORM) · 2 entrada quebrada, que para o lote antes de qualquer resultado: o
    caminho fora da raiz ou a referência sem ARQUIVO#ID. Desde a 4.40.0, o arquivo que não existe (FILE MISSING) e o
    que não decodifica em UTF-8 (UNREADABLE, code encoding.not-utf8) ou não se lê (code io.unreadable) são resultados da
    própria referência, com rc 1, e
    não param o lote. Com --format json, kg-ssot.digest/2 (spec/digest.schema.json, /2 desde a 4.40.0): um resultado
    por referência, com o status ok, not_found, file_missing, unreadable ou no_canonical_form."""
    if not args.pages:
        print(_("BROKEN INPUT  {error}").format(error=_("digest takes FILE#ID")), file=sys.stderr)
        return 2
    rc, results, refs = 0, [], []
    for ref in args.pages:  # primeiro a entrada inteira: a entrada quebrada para o lote antes de qualquer resultado
        path, sep, nid = ref.rpartition("#")
        if not sep or not path or not nid:
            print(_("BROKEN INPUT  {error}").format(error=_("digest takes FILE#ID")), file=sys.stderr)
            return 2
        base = pathlib.Path(args.root).resolve()
        full = (base / path).resolve()
        if full != base and base not in full.parents:
            print(_("BROKEN INPUT  {error}").format(error=_("{path} is outside the root").format(path=path)), file=sys.stderr)
            return 2
        refs.append((ref, path, nid, full))
    for ref, path, nid, full in refs:
        if not full.is_file():  # 4.40.0: o arquivo ausente é um achado da referência, e não para o lote
            results.append({"ref": ref, "file": path, "id": nid, "node_sha256": None, "status": "file_missing"})
            rc = 1
            continue
        try:
            text = full.read_bytes().decode("utf-8-sig")
            _tree, doc, code = kg_validate.parse_v1(kg_validate.as_source(path, text))
        except UnicodeDecodeError:
            _tree, doc, code = None, None, "encoding.not-utf8"
        except OSError:  # o arquivo existe e não se lê (sem permissão, por exemplo): achado da referência
            _tree, doc, code = None, None, "io.unreadable"
        digest = None if code else kg_validate.node_digest(doc, nid)
        status, extra = "ok", {}
        if code:
            status, extra = "unreadable", {"code": code}  # o grafo não parseia: o nó não foi procurado, não está ausente
            rc = 1
        elif digest is None:
            found = isinstance(doc, dict) and isinstance(doc.get("nodes"), list) and sum(
                1 for n in doc["nodes"] if isinstance(n, dict) and n.get("id") == nid) == 1
            status = "no_canonical_form" if found else "not_found"
            rc = 1
        results.append({"ref": ref, "file": path, "id": nid, "node_sha256": digest, "status": status, **extra})
    if args.format == "json":
        print(json.dumps({"schema_version": "kg-ssot.digest/2", "results": results}, ensure_ascii=False, indent=1))
        return rc
    for r in results:
        if r["status"] == "ok":
            print(f"{r['node_sha256']}  {r['ref']}")
        elif r["status"] == "file_missing":
            print(_("FILE MISSING  {ref}").format(ref=r["ref"]))
        elif r["status"] == "unreadable":
            print(_("UNREADABLE  {ref}  {code}").format(ref=r["ref"], code=r["code"]))
        else:
            print((_("NO CANONICAL FORM  {ref}") if r["status"] == "no_canonical_form" else
                   _("NOT FOUND  {ref}")).format(ref=r["ref"]))
    return rc


def main_projection(args):
    """rc 0 sem missing · 1 com missing, com bloco sem âncora numa página fiel (4.47.0), ou com grafo do projection_of
    que não existe ou não se lê · 2 entrada quebrada."""
    try:
        withs = [kg_query.with_spec(w) for w in args.withs]
        fixtures = [] if args.no_default_excludes else [p for seg in sorted(FIXTURE_SEGMENTS)
                                                        for p in (f"{seg}/*", f"*/{seg}/*")]
        res = projection(args.root, args.pages, withs, list(args.exclude) + fixtures, not args.no_default_excludes)
    except (OSError, ValueError, UnicodeDecodeError) as exc:
        print(_("BROKEN INPUT  {error}").format(error=exc), file=sys.stderr)
        return 2
    if args.format == "json":
        print(json.dumps({"schema_version": PROJECTION_SCHEMA, **res}, ensure_ascii=False, indent=1))
    else:
        for m in res["missing"]:
            print(f"{PROJECTION_MISSING}  {m['page']}  `{m['id']}`  {kg_validate.message_of(PROJECTION_MISSING)}")
        for g in res["graph_errors"]:
            print(_("GRAPH NOT READ  {page}  projection_of: {graph}").format(page=g["page"], graph=g["graph"]))
        for page in res["uncited"]:
            print(_("· {page} declares projection_of but cites no id between backticks: nothing was checked").format(
                page=page))
        for page in res["kg_uncited"]:
            print(_("· {page}  kg: cites no id between backticks: nothing was checked (a warning)").format(page=page))
        for e in res["kg_unresolved"]:
            print(_("· {page}  kg: {kg} names no graph that reads: the page is not checked against it").format(
                page=e["page"], kg=e["kg"]))
        for e in res["kg_broken"]:
            print(_("· {page}  kg: page not checked: {reason}").format(page=e["page"], reason=e["reason"]))
        for e in res["kg_missing"]:
            print(_("· {page}  `{id}` is in no graph of its kg: (a warning: only projection_of fails)").format(
                page=e["page"], id=e["id"]))
        for e in res["kg_mismatch"]:
            print(_("· {page}  kg: names {graphs}, which projection_of does not list: projection_of rules").format(
                page=e["page"], graphs=", ".join(e["kg"])))
        for u in res["unpinned"]:
            print(_("· {url} read from the working tree: the commit in the URL is not in that folder").format(url=u))
        for e in res["elsewhere"]:
            print(_("· {page}  `{id}` is in a graph that projection_of does not list: {graphs}").format(
                page=e["page"], id=e["id"], graphs=", ".join(e["graphs"])))
        for e in res["kg_elsewhere"]:
            print(_("· {page}  `{id}` is in a graph that its kg: does not list: {graphs} (a warning)").format(
                page=e["page"], id=e["id"], graphs=", ".join(e["graphs"])))
        for u in res["unanchored"]:
            print(f"{PROJECTION_UNANCHORED}  {u['page']}:{u['line']}  {kg_validate.message_of(PROJECTION_UNANCHORED)}  "
                  f"«{u['text']}»")
        for e in res["superseded_cited"]:
            print(_("· {page}  `{id}` is {status} in the graph: the page rests on what the graph replaced or "
                    "overturned").format(page=e["page"], id=e["id"], status=e["status"]))
        for e in res["kg_superseded_cited"]:
            print(_("· {page}  `{id}` is {status} in a graph of its kg: the page rests on what the graph replaced or "
                    "overturned (a warning)").format(page=e["page"], id=e["id"], status=e["status"]))
        s = res["skipped"]
        print(_("· {pages} page(s), {cited} id(s) cited: {resolved} resolve, {elsewhere} elsewhere, {outside} in "
                "another repository not read (--with), {missing} missing; not judged (counted): {contract} contract "
                "words, {ignored} in projection_ignore").format(
                    pages=res["pages"], cited=res["cited"], resolved=res["resolved"],
                    elsewhere=len(res["elsewhere"]), outside=len(res["outside"]), missing=len(res["missing"]),
                    contract=s["contract"], ignored=s["ignored"]))
        if res["kg_pages"]:
            print(_("· {count} of those page(s) declare the projection by kg: only: there, nothing fails").format(
                count=res["kg_pages"]))
            print(_("· on the kg: page(s), warnings only: {uncited} cite no id, {elsewhere} id(s) elsewhere, {outside} in "
                    "another repository not read (--with), {missing} missing, {superseded} superseded or refuted").format(
                        uncited=len(res["kg_uncited"]), elsewhere=len(res["kg_elsewhere"]),
                        outside=len(res["kg_outside"]), missing=len(res["kg_missing"]),
                        superseded=len(res["kg_superseded_cited"])))
    return 1 if res["missing"] or res["graph_errors"] or res["unanchored"] else 0


if __name__ == "__main__":
    sys.exit(main())
