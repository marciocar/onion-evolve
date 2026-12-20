#!/usr/bin/env python3
"""O índice SQLite derivado de um corpus de grafos .kg.yaml e .kg.json: o retrato (kg-ssot.index.snapshot/1).

O retrato é derivado e só de leitura: o git segue como a fonte. O corpus é lido pelo kg_query, com as mesmas regras
de arquivo do --root (os rastreados pelo git, menos os DEFAULT_EXCLUDE e as pastas com o carimbo do vendor), da árvore
de trabalho (build --root) ou dos objetos de um commit (build --repo --commit, sem a árvore de trabalho). O retrato
traz os nós (com o JSON do nó, o grau local da atenção e o texto dobrado do --text), as arestas internas, as externas
(com as pontas resolvidas e a referência crua de cada uma), os grafos (o meta e o sha256 do arquivo), o FTS5 sobre
label e narrative, e o meta. O formato está em spec/index-snapshot.schema.json.

O arquivo é reproduzível: dois builds do mesmo commit, com o mesmo Python e o mesmo SQLite, dão o mesmo sha256. Não há
carimbo de hora: o built_at é a data do commit. O --root e o --commit do mesmo commit dão a mesma exportação, também
num checkout com CRLF; com algum grafo diferente do HEAD, o --root não grava commit (a árvore está suja). Entre
plataformas e versões do SQLite vale a exportação canônica (export), uma linha JSON por linha de tabela, gerada pelo
próprio SQLite, cujo sha256 é o do texto em UTF-8. O surrogate solto sai escrito como \\udXXX em todo texto gravado.

Essa escrita não é sem perda: o id "A\\ud800" (com o surrogate solto) e o "A\\\\ud800" (o texto da barra) viram a mesma
chave. O build recusa essa colisão, pela decisão do maestro de 2026-12-18 (a opção B): antes de gravar qualquer coisa,
o check_keys confere a chave de cada tabela (o nome do grafo, o arquivo e o id do nó, a chave das arestas internas e
das externas) e, na colisão, sai com rc 2 e a mensagem que nomeia o arquivo e as duas chaves em repr, sem retrato e
sem cópia temporária. O kg_query segue lendo esse corpus. Sem colisão, a exportação é a mesma de antes, byte a byte.
A opção A (escapar sem perda, a barra também escrita) aceitaria o corpus, mas mudaria a exportação de todo retrato
com barra ou surrogate num texto, e pediria a versão 2 do critério.

O delta (kg-ssot.index.delta/1, em spec/index-delta.schema.json) leva um retrato a outro: as operações insert,
update e delete de linha inteira, por tabela, na ordem fixa das tabelas (meta, graphs, nodes, edges, external_edges) e,
dentro de cada uma, os delete, os insert e os update, cada grupo pela chave. Do meta, as operações só tocam as chaves
canônicas; as outras (built_at, graphs, unreadable, unreadable_files, worktree) vão inteiras em to_meta, com o sha256
delas (to_meta_sha256) tirado do destino. O delta traz o commit, o sha256 da exportação canônica e as contagens de
origem e de destino, e não traz o sha256 do arquivo, que muda com a versão do SQLite: o mesmo par de retratos dá o mesmo delta,
byte a byte, em qualquer plataforma. O load_delta confere a forma, o tipo de cada coluna e a ordem canônica das
operações. O apply confere que o retrato é a origem do delta (o commit, o sha256 da exportação e as contagens) antes de
tocar em qualquer coisa, aplica numa cópia e confere a cópia inteira: a exportação de destino, as contagens, o commit do
meta igual ao to_commit e o sha256 do meta fora das chaves canônicas igual ao to_meta_sha256. Só então troca o --out,
de uma vez. Os sha256 de destino provam que o delta chegou aonde promete, e não quem o escreveu. Nas operações, o sha256
da exportação de destino pega a adulteração de um campo só; no meta fora das chaves canônicas, o to_meta_sha256 pega a
corrupção, não a reescrita: o to_meta e o to_meta_sha256 trocados juntos passam, porque esse sha256 é só o de um JSON
que está no próprio delta.

Uso:
  kg_index.py build (--root DIR | --repo DIR --commit REV) --out ARQUIVO
  kg_index.py export ARQUIVO [--sha256]
  kg_index.py delta ORIGEM DESTINO --out DELTA
  kg_index.py apply RETRATO DELTA --out NOVO
  kg_index.py recipe RETRATO NOME [PARAM=VALOR ...] [--format json|brief]
rc: 0 feito · 2 entrada quebrada (o FTS5 ausente no SQLite, o commit que não se lê, a colisão de chave que o clean
    cria, o arquivo que não é um retrato, o --out que é pasta, o delta fora de forma, o retrato que não é a origem do
    delta, o delta que não chega ao destino; na receita, o mesmo pedido quebrado do kg_query, como o ID que não
    existe, a receita do kg_diff e a opção que o índice não responde) e qualquer erro inesperado, com a mensagem e
    sem traceback

O recipe responde as receitas do kg_query (spec/kg-query-recipes.json) sobre o retrato, inteiras e sem página, com a
semântica do kg_query, e não a do FTS5: o conjunto, os grupos, os campos e o total são os do kg_query --format json da
mesma receita, e as diferenças (a ordem fora da fila da atenção, o ref a mais, sem out e in) estão no recipe.
"""
import argparse
import fnmatch
import hashlib
import json
import os
import pathlib
import re
import sqlite3
import subprocess
import sys
import time
import unicodedata

sys.dont_write_bytecode = True
if __package__:  # no pacote kg_ssot, o vizinho vem pelo pacote, sem mexer no sys.path de quem importa
    from . import kg_i18n, kg_query
else:  # script ou vendor
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
    import kg_i18n  # noqa: E402
    import kg_query  # noqa: E402
_ = kg_i18n._

SNAPSHOT_FORMAT = "kg-ssot.index.snapshot/1"
DELTA_FORMAT = "kg-ssot.index.delta/1"

# a ordem das colunas de cada tabela, a mesma na exportação canônica
COLUMNS = {
    "meta": ["key", "value"],
    "graphs": ["file", "sha256", "meta_json"],
    "nodes": ["file", "id", "node_type", "status", "impact", "confidence", "label", "narrative", "local_degree",
              "text_fold", "json"],
    "edges": ["key", "file", "from", "to", "edge_type", "event"],
    "external_edges": ["key", "file", "from_file", "from", "to_file", "to", "edge_type", "from_ref", "to_ref"],
}
KEYS = {"meta": ["key"], "graphs": ["file"], "nodes": ["file", "id"], "edges": ["key"], "external_edges": ["key"]}
# só estas chaves do meta entram na exportação canônica; as outras (built_at, graphs, unreadable, unreadable_files)
# são dado de quem lê o retrato, e não do grafo
CANONICAL_META = ("format", "commit", "graphs_sha256")
# o delta: as tabelas na ordem das operações, os grupos de operação na ordem dentro de cada tabela e os campos do
# documento, na ordem em que são gravados
TABLES = ("meta", "graphs", "nodes", "edges", "external_edges")
OPS = ("delete", "insert", "update")
DELTA_FIELDS = ("format", "snapshot_format", "from_commit", "to_commit", "from_export_sha256", "to_export_sha256",
                "from_counts", "to_counts", "columns", "keys", "to_meta", "to_meta_sha256", "summary", "ops")
COUNT_KEYS = ("nodes", "edges", "external_edges", "graphs")

SCHEMA_SQL = """
CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT);
CREATE TABLE graphs (file TEXT PRIMARY KEY, sha256 TEXT NOT NULL, meta_json TEXT);
CREATE TABLE nodes (
  rowid INTEGER PRIMARY KEY,
  file TEXT NOT NULL, id TEXT NOT NULL,
  node_type TEXT, status TEXT, impact REAL, confidence REAL,
  label TEXT, narrative TEXT,
  local_degree INTEGER NOT NULL DEFAULT 0,
  text_fold TEXT NOT NULL DEFAULT '',
  json TEXT NOT NULL,
  UNIQUE (file, id)
);
CREATE TABLE edges (key TEXT PRIMARY KEY, file TEXT NOT NULL, "from" TEXT NOT NULL, "to" TEXT NOT NULL,
                    edge_type TEXT, event TEXT);
CREATE TABLE external_edges (key TEXT PRIMARY KEY, file TEXT NOT NULL, from_file TEXT NOT NULL, "from" TEXT,
                             to_file TEXT NOT NULL, "to" TEXT, edge_type TEXT, from_ref TEXT, to_ref TEXT);
CREATE INDEX nodes_type ON nodes (node_type);
CREATE INDEX nodes_status ON nodes (status);
CREATE INDEX nodes_id ON nodes (id);
CREATE INDEX edges_from ON edges (file, "from");
CREATE INDEX edges_to ON edges (file, "to");
CREATE INDEX edges_type ON edges (edge_type);
CREATE INDEX external_from ON external_edges (from_file, "from");
CREATE INDEX external_to ON external_edges (to_file, "to");
CREATE VIRTUAL TABLE nodes_fts USING fts5(label, narrative, content='nodes', content_rowid='rowid',
                                          tokenize='unicode61 remove_diacritics 2');
CREATE TRIGGER nodes_ai AFTER INSERT ON nodes BEGIN
  INSERT INTO nodes_fts (rowid, label, narrative) VALUES (new.rowid, new.label, new.narrative);
END;
CREATE TRIGGER nodes_ad AFTER DELETE ON nodes BEGIN
  INSERT INTO nodes_fts (nodes_fts, rowid, label, narrative) VALUES ('delete', old.rowid, old.label, old.narrative);
END;
CREATE TRIGGER nodes_au AFTER UPDATE ON nodes BEGIN
  INSERT INTO nodes_fts (nodes_fts, rowid, label, narrative) VALUES ('delete', old.rowid, old.label, old.narrative);
  INSERT INTO nodes_fts (rowid, label, narrative) VALUES (new.rowid, new.label, new.narrative);
END;
"""

# A exportação canônica: uma linha JSON por linha de tabela, gerada pelo próprio SQLite, ordenada por tabela e por
# chave. O número vira texto pelo printf do SQLite, com 15 dígitos, para não depender da conversão de ponto flutuante
# de cada versão. O sha256 é o do texto das linhas unidas por \n, em UTF-8, sem \n no fim.
NUM = "CASE typeof({c}) WHEN 'real' THEN printf('%.15g', {c}) WHEN 'integer' THEN printf('%d', {c}) ELSE {c} END"
EXPORT_SQL = (
    "SELECT line FROM ("
    " SELECT 'a' AS t, key AS k1, '' AS k2, json_array('meta', key, value) AS line FROM meta"
    "  WHERE key IN ('format', 'commit', 'graphs_sha256')"
    " UNION ALL SELECT 'b', file, '', json_array('graph', file, sha256, meta_json) FROM graphs"
    " UNION ALL SELECT 'c', file, id, json_array('node', file, id, node_type, status, "
    + NUM.format(c="impact") + ", " + NUM.format(c="confidence") +
    ", label, narrative, local_degree, text_fold, json) FROM nodes"
    " UNION ALL SELECT 'd', key, '', json_array('edge', key, file, \"from\", \"to\", edge_type, event) FROM edges"
    " UNION ALL SELECT 'e', key, '', json_array('external_edge', key, file, from_file, \"from\", to_file, \"to\","
    " edge_type, from_ref, to_ref) FROM external_edges"
    ") ORDER BY t, k1, k2"
)
COUNT_SQL = ("SELECT (SELECT count(*) FROM nodes) AS nodes, (SELECT count(*) FROM edges) AS edges, "
             "(SELECT count(*) FROM external_edges) AS external_edges, (SELECT count(*) FROM graphs) AS graphs")
# a sonda do que o build exige do SQLite: o FTS5 (o índice de texto) e o JSON (a exportação canônica)
FTS5_PROBE = "CREATE VIRTUAL TABLE temp.kg_index_probe USING fts5(x)"
JSON_PROBE = "SELECT json_array(1)"


class Broken(Exception):
    """Entrada quebrada: rc 2, sem retrato parcial."""




# o surrogate solto (o YAML aceita "\ud800"; o UTF-8 do SQLite, não): sai escrito como \udXXX, o mesmo texto que o
# json.dumps com ensure_ascii escreveria. Num campo JSON, é o escape válido do mesmo valor; num texto, a forma legível
SURROGATE = re.compile("[\ud800-\udfff]")
# o nome da cópia temporária do build: .<nome do --out>.<pid>.tmp, e o -journal dela
TMP_NAME = re.compile(r"\.(?P<name>.+)\.(?P<pid>[0-9]+)\.tmp(?:-journal)?")
# no Windows não há sonda de pid sem risco (o os.kill de lá encerra o processo): a sobra vale pela idade do arquivo
STALE_AGE_SECONDS = 3600


def clean(v):
    """O texto que vai ao SQLite, com cada surrogate solto escrito como \\udXXX. Sem surrogate, o próprio texto."""
    if isinstance(v, str) and SURROGATE.search(v):
        return SURROGATE.sub(lambda m: "\\u%04x" % ord(m.group()), v)
    return v


def _row(*values):
    return tuple(clean(v) for v in values)


def sha256_bytes(data):
    return hashlib.sha256(data).hexdigest()


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def require_sqlite():
    """O SQLite deste Python tem o FTS5 e o JSON? Broken com a mensagem, antes de qualquer escrita."""
    conn = sqlite3.connect(":memory:")
    try:
        try:
            conn.execute(FTS5_PROBE)
        except sqlite3.OperationalError as exc:
            raise Broken(_("this SQLite ({version}) has no FTS5, which the index requires: {error}").format(
                version=sqlite3.sqlite_version, error=exc)) from None
        try:
            conn.execute(JSON_PROBE)
        except sqlite3.OperationalError as exc:
            raise Broken(_("this SQLite ({version}) has no JSON functions, which the index requires: {error}").format(
                version=sqlite3.sqlite_version, error=exc)) from None
    finally:
        conn.close()


def _num(v):
    ok = isinstance(v, (int, float)) and not isinstance(v, bool) and v == v and v not in (float("inf"), float("-inf"))
    return v if ok else None


def _str(v):
    return v if isinstance(v, str) else None


def _dumps(v):
    return json.dumps(kg_query._plain(v), ensure_ascii=False, sort_keys=True, separators=(",", ":"), default=str)


def edge_key(*parts):
    return json.dumps(list(parts), ensure_ascii=False, separators=(",", ":"))


def _raw_external(text_of, name):
    """As arestas externas cruas de um grafo (os mapas, na ordem do texto), do mesmo parse que o kg_query fez."""
    doc = kg_query.kg_validate.parse_v1(kg_query.kg_validate.as_source(name, text_of(name)))[1]
    raw = doc.get("external_edges") if isinstance(doc, dict) else None
    return [r for r in raw if isinstance(r, dict)] if isinstance(raw, list) else []


def external_refs(corpus, text_of):
    """[(aresta externa, ref de from, ref de to)] na ordem de corpus.edges, com a referência crua de cada ponta.

    A referência sai do próprio Corpus: o _link guarda, para cada aresta, a referência da outra ponta em out[origem] e
    em into[destino], na ordem em que as arestas entram, e um cursor por chave percorre as duas listas na mesma ordem
    de corpus.edges. Quando uma ponta não existe (from ou to ausente, ou que não é texto), o Corpus não guarda a
    referência da ponta que existe: só nesses casos o texto do grafo é lido de novo (text_of), pelo mesmo parse, e a
    referência sai como está nele, na posição da aresta entre as externas do arquivo."""
    cur_out, cur_in, per_file, raw_cache, refs = {}, {}, {}, {}, []
    for e in corpus.edges:
        src, dst = e["from"], e["to"]
        from_ref = to_ref = None
        if src[1] is not None:
            i = cur_out.get(src, 0)
            cur_out[src] = i + 1
            to_ref = corpus.out[src][i][2]
        if dst[1] is not None:
            i = cur_in.get(dst, 0)
            cur_in[dst] = i + 1
            from_ref = corpus.into[dst][i][2]
        if e["scope"] != "external":
            continue
        name = e["file"]
        pos = per_file.get(name, 0)
        per_file[name] = pos + 1
        if src[1] is None or dst[1] is None:
            if name not in raw_cache:
                raw_cache[name] = _raw_external(text_of, name)
            if pos >= len(raw_cache[name]):
                raise Broken(_("{file}: the external edges do not match the corpus").format(file=name))
            raw = raw_cache[name][pos]
            from_ref, to_ref = raw.get("from"), raw.get("to")
        refs.append((e, _str(from_ref), _str(to_ref)))
    return refs


def _git(folder, *args):
    out = kg_query._git(str(folder), *args, offline=True)
    return out.stdout.decode("utf-8").strip() if out.returncode == 0 else None


def _git_env():
    env = {k: v for k, v in os.environ.items() if k not in kg_query.GIT_ENV_DROP}
    env.update(GIT_NO_LAZY_FETCH="1", GIT_OPTIONAL_LOCKS="0", GIT_TERMINAL_PROMPT="0", LC_ALL="C")
    return env


def blob_sha256(repo, oids):
    """{objeto: sha256 do conteúdo} dos blobs, lidos de uma vez pelo git cat-file --batch."""
    if not oids:
        return {}
    batch = "".join(f"{o}\n" for o in oids).encode()
    out = subprocess.run(["git", "-C", str(repo), "cat-file", "--batch"], input=batch, capture_output=True,
                         env=_git_env())
    if out.returncode != 0:
        raise Broken(_("{folder}: the git objects do not read").format(folder=repo))
    data, pos, found = out.stdout, 0, {}
    for oid in oids:
        nl = data.index(b"\n", pos)
        head = data[pos:nl].split()
        if len(head) != 3 or head[1] != b"blob":
            raise Broken(_("{folder}: the git objects do not read").format(folder=repo))
        size = int(head[2])
        found[oid] = sha256_bytes(data[nl + 1: nl + 1 + size])
        pos = nl + 1 + size + 1
    return found


def blob_text(repo, oid):
    out = subprocess.run(["git", "-C", str(repo), "cat-file", "blob", oid], capture_output=True, env=_git_env())
    if out.returncode != 0:
        raise Broken(_("{folder}: the git objects do not read").format(folder=repo))
    return out.stdout.decode("utf-8")


def _changed_graphs(root, head, vendors):
    """Os grafos sob root que a árvore de trabalho (com o índice) muda em relação ao HEAD, com as regras de arquivo do
    corpus: o git diff aplica os filtros do checkout (o core.autocrlf), e um CRLF só do checkout não conta."""
    out = kg_query._git(str(root), "diff", "--name-only", "-z", "--no-renames", "--relative", "--ignore-submodules",
                        head, "--", ".", offline=True)
    if out.returncode != 0:
        return None
    names = [n for n in out.stdout.decode("utf-8", "surrogateescape").split("\0") if n]
    return sorted(n for n in names if n.endswith(kg_query.GRAPH_SUFFIXES)
                  and kg_query.file_kept(n, kg_query.DEFAULT_EXCLUDE, vendors))


def read_root(root):
    """(corpus, {arquivo: sha256}, commit, data do commit, árvore suja?, texto de um grafo) da árvore de trabalho, como
    o kg_query --root a lê.

    Num repo git em que nenhum grafo do corpus difere do HEAD, o commit é o HEAD e o sha256 de cada grafo é o do blob
    do HEAD: o mesmo do build --commit, também num checkout com core.autocrlf=true. Com algum grafo diferente do HEAD,
    a árvore está suja e o retrato não grava commit (não é o HEAD que ele retrata). Fora do git, ou na árvore suja, o
    sha256 sai dos bytes do disco com o CRLF trocado por LF, como o git os guardaria com a conversão de fim de linha."""
    try:
        corpus = kg_query.load(root=str(root))
    except ValueError as exc:
        raise Broken(str(exc)) from None
    base = pathlib.Path(root)
    head = _git(root, "rev-parse", "--verify", "--quiet", "HEAD^{commit}")
    dirty, blobs = False, {}
    if head:
        changed = _changed_graphs(root, head, kg_query.kg_validate.find_vendor_dirs(base))
        if changed is None:
            raise Broken(_("{folder}: the commit {rev} does not read").format(folder=root, rev=head))
        dirty = bool(changed)
        if not dirty:
            try:
                listing = kg_query.commit_listing(str(root), head)
            except ValueError as exc:
                raise Broken(str(exc)) from None
            blobs = {n: listing[n] for n in corpus.files if n in listing}
    by_oid = blob_sha256(root, sorted(set(blobs.values())))
    sha = {}
    for name in corpus.files:
        if name in blobs:
            sha[name] = by_oid[blobs[name]]
        else:
            sha[name] = sha256_bytes((base / name).read_bytes().replace(b"\r\n", b"\n"))
    commit = None if dirty else head
    date = _git(root, "show", "-s", "--format=%cI", commit) if commit else None
    return corpus, sha, commit, date, dirty, lambda name: (base / name).read_text(encoding="utf-8")


def read_commit(repo, rev):
    """(corpus, {arquivo: sha256}, commit, data do commit, False, texto de um grafo) de um commit, pelos objetos do git,
    sem a árvore de trabalho: as mesmas regras de arquivo do kg_query --root, com o carimbo do vendor daquele commit."""
    if not pathlib.Path(repo).is_dir():
        raise Broken(_("--repo {repo} is not a directory").format(repo=repo))
    commit = kg_query.commit_of(str(repo), rev, offline=True)
    if commit is None:
        raise Broken(_("{folder}: the commit {rev} does not read").format(folder=repo, rev=rev))
    try:
        listing = kg_query.commit_listing(str(repo), commit)
    except ValueError as exc:
        raise Broken(str(exc)) from None
    vendors = kg_query.kg_validate.vendor_dirs(list(listing))
    corpus = kg_query.load_commit(str(repo), listing, kg_query.DEFAULT_EXCLUDE, vendors)
    oids = {name: listing[name] for name in corpus.files}
    by_oid = blob_sha256(repo, sorted(set(oids.values())))
    sha = {name: by_oid[oid] for name, oid in oids.items()}
    date = _git(repo, "show", "-s", "--format=%cI", commit)
    return corpus, sha, commit, date, False, lambda name: blob_text(repo, oids[name])


def plan_rows(corpus, graph_sha, commit, date, text_of, dirty=False):
    """As linhas do retrato, na ordem fixa em que o fill as grava: o meta, os grafos por nome, os nós na ordem do
    corpus, as arestas na ordem do corpus. Cada uma vai como (tabela, chave crua, linha já passada pelo clean), e a
    chave crua é a de antes do clean (o nome do grafo, o (arquivo, id) do nó, a chave da aresta). As linhas saem
    conferidas pelo check_keys: a colisão que o clean cria é Broken, antes de qualquer escrita."""
    graphs_sha256 = sha256_bytes("\n".join(clean(f"{n}\t{graph_sha[n]}") for n in sorted(graph_sha)).encode("utf-8"))
    unreadable = {u["file"] for u in corpus.unreadable}
    meta = [("format", SNAPSHOT_FORMAT)]
    if commit:
        meta.append(("commit", commit))
    meta.append(("graphs_sha256", graphs_sha256))
    if date:
        meta.append(("built_at", date))
    if dirty:
        meta.append(("worktree", "dirty"))
    meta += [("graphs", str(len(corpus.files))), ("unreadable", str(len(corpus.unreadable))),
             ("unreadable_files", json.dumps(sorted(corpus.unreadable, key=lambda u: (u["file"], u["code"])),
                                             ensure_ascii=False, sort_keys=True, separators=(",", ":")))]
    rows = [("meta", k, _row(k, v)) for k, v in meta]
    for name in sorted(corpus.files):
        if name in unreadable:
            continue
        m = corpus.metas.get(name)
        rows.append(("graphs", name, _row(name, graph_sha[name], _dumps(m) if m is not None else None)))
    for key in corpus.order:
        node = corpus.nodes[key]
        fold = kg_query.fold(kg_query._text(node, "label") + "\n" + kg_query._text(node, "narrative"))
        rows.append(("nodes", key,
                     _row(key[0], key[1], _str(node.get("node_type")), _str(node.get("status")),
                          _num(node.get("impact")), _num(node.get("confidence")), _str(node.get("label")),
                          _str(node.get("narrative")), int(corpus.local_degree.get(key, 0)), fold, _dumps(node))))
    seen = {}
    for e in corpus.edges:
        if e["scope"] == "internal":
            base = ("i", e["file"], e["from"][1], e["to"][1], e["edge_type"], e.get("event"))
            seen[base] = seen.get(base, 0) + 1
            raw = edge_key(*base, seen[base])
            rows.append(("edges", (e["file"], raw),
                         _row(raw, e["file"], e["from"][1], e["to"][1], e["edge_type"], e.get("event"))))
    for e, fref, tref in external_refs(corpus, text_of):
        base = ("x", e["file"], e["from"][0], e["from"][1], e["to"][0], e["to"][1], e["edge_type"], fref, tref)
        seen[base] = seen.get(base, 0) + 1
        raw = edge_key(*base, seen[base])
        rows.append(("external_edges", (e["file"], raw),
                     _row(raw, e["file"], e["from"][0], e["from"][1], e["to"][0], e["to"][1], e["edge_type"], fref,
                          tref)))
    check_keys(rows)
    return rows


def _collision(table, first, second):
    """A mensagem da colisão de chave que o clean criou (no meta, as chaves são fixas e não colidem), com as duas chaves
    cruas em repr (o surrogate solto sai escrito como \\udXXX, e o texto da barra, com a barra dobrada: as duas se
    distinguem na mensagem)."""
    if table == "graphs":
        return _("the graph files {first} and {second} are written as the same name in the index; the build refuses"
                 " the collision").format(first=repr(first), second=repr(second))
    if table == "nodes":
        return _("{file}: the node ids {first} and {second} are written as the same key in the index; the build"
                 " refuses the collision").format(file=clean(first[0]), first=repr(first[1]), second=repr(second[1]))
    if table == "edges":
        return _("{file}: the edges {first} and {second} are written as the same key in the index; the build"
                 " refuses the collision").format(file=clean(first[0]), first=repr(first[1]), second=repr(second[1]))
    return _("{file}: the external edges {first} and {second} are written as the same key in the index; the build"
             " refuses the collision").format(file=clean(first[0]), first=repr(first[1]), second=repr(second[1]))


def check_keys(rows):
    """Broken na primeira colisão de chave primária, na ordem das linhas: duas linhas da mesma tabela com chaves cruas
    diferentes que o clean escreve iguais (o id "A\\ud800", com o surrogate solto, e o "A\\\\ud800", o texto da
    barra, viram ambos A\\ud800). As chaves cruas do corpus são distintas, então toda chave repetida depois do clean
    é uma colisão que ele criou. Sem colisão, nada muda nas linhas nem na exportação."""
    taken = {}
    for table, raw, row in rows:
        cols = COLUMNS[table]
        key = (table,) + tuple(row[cols.index(k)] for k in KEYS[table])
        if key in taken:
            raise Broken(_collision(table, taken[key], raw))
        taken[key] = raw


def fill(conn, corpus, graph_sha, commit, date, text_of, dirty=False, rows=None):
    """Grava o corpus no retrato aberto, na ordem do plan_rows (as linhas dele, ou as já planejadas em rows). Todo
    texto passa pelo clean."""
    if rows is None:
        rows = plan_rows(corpus, graph_sha, commit, date, text_of, dirty)
    sql = {t: f'INSERT INTO "{t}" ({_quoted(c)}) VALUES ({_marks(c)})' for t, c in COLUMNS.items()}
    for table, _raw, row in rows:
        conn.execute(sql[table], row)


def canonical_export(conn):
    """(texto, sha256, contagens) da exportação canônica de um retrato aberto."""
    text = "\n".join(row[0] for row in conn.execute(EXPORT_SQL))
    counts = dict(zip(("nodes", "edges", "external_edges", "graphs"), conn.execute(COUNT_SQL).fetchone()))
    return text, sha256_bytes(text.encode("utf-8")), counts


def write_snapshot(path, corpus, graph_sha, commit, date, text_of, dirty=False, rows=None):
    """Constrói o retrato em path (que não existe), na sequência fixa: o esquema, as linhas (as do plan_rows, ou as já
    planejadas em rows), o optimize do FTS5 e o VACUUM. Devolve (sha256 da exportação, contagens)."""
    conn = sqlite3.connect(str(path))
    try:
        conn.executescript("PRAGMA page_size=4096; PRAGMA auto_vacuum=NONE; PRAGMA journal_mode=DELETE;")
        conn.executescript(SCHEMA_SQL)
        with conn:
            fill(conn, corpus, graph_sha, commit, date, text_of, dirty, rows)
        conn.execute("INSERT INTO nodes_fts (nodes_fts) VALUES ('optimize')")
        conn.commit()
        _text, export_sha, counts = canonical_export(conn)
        conn.execute("VACUUM")
    finally:
        conn.close()
    return export_sha, counts


def pid_alive(pid):
    """O processo pid ainda vive? Só no POSIX, pelo sinal 0, que não entrega nada: o PermissionError é de um processo
    vivo de outro usuário."""
    try:
        os.kill(pid, 0)
    except (ProcessLookupError, OverflowError, ValueError):  # o pid que não existe, ou que nem cabe num pid
        return False
    except PermissionError:
        return True
    except OSError:
        return True
    return True


def is_stale(path, pid, now=None):
    """A sobra é de um build que não está mais em curso? No POSIX, o pid do nome não vive mais (o próprio processo
    nunca é sobra). No Windows, o arquivo tem mais de STALE_AGE_SECONDS."""
    if pid == os.getpid():
        return False
    if os.name == "nt":
        now = time.time() if now is None else now
        try:
            return now - path.stat().st_mtime > STALE_AGE_SECONDS
        except OSError:
            return False
    return not pid_alive(pid)


def stale_temps(out):
    """As cópias temporárias (e o -journal delas) que um build interrompido do mesmo --out deixou: só as com o nome que
    esta ferramenta dá, .<nome do --out>.<pid>.tmp, e só as de um build que não está mais em curso (is_stale): o .tmp
    de um build vivo no mesmo --out fica."""
    found = []
    for p in out.parent.iterdir():
        m = TMP_NAME.fullmatch(p.name)
        if m and m.group("name") == out.name and p.is_file() and is_stale(p, int(m.group("pid"))):
            found.append(p)
    return sorted(found)


def build(out, root=None, repo=None, rev=None):
    """Grava o retrato em out e devolve o relatório. O arquivo nasce numa cópia temporária ao lado e só toma o lugar de
    out no fim: uma falha no meio não deixa índice parcial nem toca no out que já existia."""
    require_sqlite()
    out = pathlib.Path(out)
    if not out.parent.is_dir():
        raise Broken(_("the folder of --out does not exist: {folder}").format(folder=out.parent))
    if out.is_dir():
        raise Broken(_("--out is a folder, not a file: {out}").format(out=out))
    for p in stale_temps(out):
        p.unlink()
    corpus, graph_sha, commit, date, dirty, text_of = read_commit(repo, rev) if repo is not None else read_root(root)
    rows = plan_rows(corpus, graph_sha, commit, date, text_of, dirty)  # a colisão de chave sai aqui, antes do .tmp
    tmp = out.with_name(f".{out.name}.{os.getpid()}.tmp")
    try:
        export_sha, counts = write_snapshot(tmp, corpus, graph_sha, commit, date, text_of, dirty, rows)
        os.replace(tmp, out)
    except BaseException:
        for p in (tmp, tmp.with_name(tmp.name + "-journal")):
            if p.exists():
                p.unlink()
        raise
    return {"format": SNAPSHOT_FORMAT, "commit": commit, "dirty": dirty, "bytes": out.stat().st_size,
            "sha256": sha256_file(out), "export_sha256": export_sha, "counts": counts,
            "unreadable": len(corpus.unreadable)}


def open_snapshot(path):
    """O retrato aberto só para leitura, conferido pelo formato. Broken quando o arquivo não é um retrato deste
    formato."""
    p = pathlib.Path(path)
    if not p.is_file():
        raise Broken(_("{file} is not a file").format(file=path))
    conn = sqlite3.connect(p.resolve().as_uri() + "?mode=ro", uri=True)
    try:
        row = conn.execute("SELECT value FROM meta WHERE key = 'format'").fetchone()
    except sqlite3.DatabaseError:
        row = None
    if row is None or row[0] != SNAPSHOT_FORMAT:
        conn.close()
        raise Broken(_("{file} is not a {format} snapshot").format(file=path, format=SNAPSHOT_FORMAT))
    return conn


def export(path):
    """(texto, sha256, contagens) da exportação canônica do retrato em path."""
    conn = open_snapshot(path)
    try:
        return canonical_export(conn)
    finally:
        conn.close()


# ---------------------------------------------------------------------------------------------------------------------
# O delta (kg-ssot.index.delta/1)
# ---------------------------------------------------------------------------------------------------------------------
SHA256_HEX = re.compile("[0-9a-f]{64}")
COMMIT_HEX = re.compile("[0-9a-f]{40}(?:[0-9a-f]{24})?")
# o tipo de cada coluna, na ordem de COLUMNS, como o load_delta confere e o schema diz: text é texto sem surrogate
# solto; text? é texto ou null; number? é número ou null; count é inteiro >= 0 (68.0 vale, como no JSON Schema);
# sha256 é hex minúsculo de 64. O value do meta depende da chave (META_VALUE_TYPES)
COLUMN_TYPES = {
    "meta": ["text", "meta_value"],
    "graphs": ["text", "sha256", "text?"],
    "nodes": ["text", "text", "text?", "text?", "number?", "number?", "text?", "text?", "count", "text", "text"],
    "edges": ["text", "text", "text", "text", "text?", "text?"],
    "external_edges": ["text", "text", "text", "text?", "text", "text?", "text?", "text?", "text?"],
}
META_VALUE_TYPES = {"format": "format", "commit": "commit", "graphs_sha256": "sha256"}


def _quoted(names):
    return ", ".join(f'"{c}"' for c in names)


def _marks(names):
    return ", ".join("?" for _n in names)


def table_rows(conn, table):
    """{chave: linha inteira, na ordem de COLUMNS} de uma tabela do retrato; do meta, só as chaves canônicas."""
    cols, keys = COLUMNS[table], KEYS[table]
    sql, params = f'SELECT {_quoted(cols)} FROM "{table}"', ()
    if table == "meta":
        sql, params = sql + f" WHERE key IN ({_marks(CANONICAL_META)})", CANONICAL_META
    at = [cols.index(k) for k in keys]
    return {tuple(r[i] for i in at): list(r) for r in conn.execute(sql, params)}


def op_key(op):
    """A chave da linha que a operação toca: a do delete e a do update, ou a tirada da linha do insert."""
    if "key" in op:
        return op["key"]
    cols = COLUMNS[op["table"]]
    return [op["row"][cols.index(k)] for k in KEYS[op["table"]]]


def op_rank(op):
    """A posição canônica da operação: a tabela na ordem de TABLES, o grupo na ordem de OPS e a chave."""
    return (TABLES.index(op["table"]), OPS.index(op["op"]), op_key(op))


def diff_ops(src, dst):
    """As operações que levam o retrato src ao dst, na ordem canônica (op_rank): por tabela, na ordem de TABLES;
    dentro de cada uma, os delete, os insert e os update, cada grupo ordenado pela chave (lista de textos, por ponto de
    código, sem depender do hash)."""
    ops = []
    for table in TABLES:
        a, b = table_rows(src, table), table_rows(dst, table)
        for key in sorted(a.keys() - b.keys()):
            ops.append({"op": "delete", "table": table, "key": list(key)})
        for key in sorted(b.keys() - a.keys()):
            ops.append({"op": "insert", "table": table, "row": b[key]})
        for key in sorted(a.keys() & b.keys()):
            if a[key] != b[key]:
                ops.append({"op": "update", "table": table, "key": list(key), "row": b[key]})
    return ops


def summarize(ops):
    """{"<tabela>.<operação>": quantas}, pela ordem do nome."""
    counts = {}
    for op in ops:
        name = f"{op['table']}.{op['op']}"
        counts[name] = counts.get(name, 0) + 1
    return {k: counts[k] for k in sorted(counts)}


def meta_value(conn, key):
    row = conn.execute("SELECT value FROM meta WHERE key = ?", (key,)).fetchone()
    return row[0] if row else None


def extra_meta(conn):
    """{chave: valor} do meta fora das chaves canônicas, pela ordem da chave."""
    sql = f"SELECT key, value FROM meta WHERE key NOT IN ({_marks(CANONICAL_META)}) ORDER BY key"
    return {k: v for k, v in conn.execute(sql, CANONICAL_META)}


def meta_sha256(meta):
    """O sha256 do meta fora das chaves canônicas: o JSON com as chaves em ordem, compacto, em UTF-8."""
    return sha256_bytes(json.dumps(meta, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8"))


def delta_bytes(doc):
    """O texto gravado do delta: JSON compacto em UTF-8, com os campos na ordem de DELTA_FIELDS e \\n no fim."""
    return (json.dumps({k: doc[k] for k in DELTA_FIELDS}, ensure_ascii=False, separators=(",", ":"),
                       allow_nan=False) + "\n").encode("utf-8")


def make_delta(source, target):
    """O documento do delta de source para target, dois retratos já construídos."""
    src = open_snapshot(source)
    try:
        dst = open_snapshot(target)
        try:
            _t, from_sha, from_counts = canonical_export(src)
            _t, to_sha, to_counts = canonical_export(dst)
            ops = diff_ops(src, dst)
            to_meta = extra_meta(dst)
            return {"format": DELTA_FORMAT, "snapshot_format": SNAPSHOT_FORMAT,
                    "from_commit": meta_value(src, "commit"), "to_commit": meta_value(dst, "commit"),
                    "from_export_sha256": from_sha, "to_export_sha256": to_sha,
                    "from_counts": from_counts, "to_counts": to_counts,
                    "columns": COLUMNS, "keys": KEYS, "to_meta": to_meta, "to_meta_sha256": meta_sha256(to_meta),
                    "summary": summarize(ops), "ops": ops}
        finally:
            dst.close()
    finally:
        src.close()


def _check_out(out):
    out = pathlib.Path(out)
    if not out.parent.is_dir():
        raise Broken(_("the folder of --out does not exist: {folder}").format(folder=out.parent))
    if out.is_dir():
        raise Broken(_("--out is a folder, not a file: {out}").format(out=out))
    return out


def _temp_for(out):
    """A cópia temporária ao lado de out, depois de apagar as sobras de um processo morto com o mesmo --out."""
    for p in stale_temps(out):
        p.unlink()
    return out.with_name(f".{out.name}.{os.getpid()}.tmp")


def _drop(tmp):
    for p in (tmp, tmp.with_name(tmp.name + "-journal")):
        if p.exists():
            p.unlink()


def write_delta(source, target, out):
    """Grava o delta de source para target em out, de uma vez (a cópia temporária e a troca), e devolve o
    relatório. Uma falha no meio da escrita não toca no out que já existia."""
    out = _check_out(out)
    doc = make_delta(source, target)
    data = delta_bytes(doc)
    tmp = _temp_for(out)
    try:
        with open(tmp, "wb") as fh:
            fh.write(data)
        os.replace(tmp, out)
    except BaseException:
        _drop(tmp)
        raise
    return {"format": DELTA_FORMAT, "from_commit": doc["from_commit"], "to_commit": doc["to_commit"],
            "from_export_sha256": doc["from_export_sha256"], "to_export_sha256": doc["to_export_sha256"],
            "ops": len(doc["ops"]), "summary": doc["summary"], "bytes": len(data), "sha256": sha256_bytes(data)}


def _text_ok(v):
    return isinstance(v, str) and SURROGATE.search(v) is None


def _count_ok(v, minimum=0):
    """Inteiro >= minimum, como o integer do JSON Schema: 68.0 vale, o booleano e o 68.5 não."""
    return isinstance(v, (int, float)) and not isinstance(v, bool) and float(v).is_integer() and v >= minimum


def _commit_ok(v):
    return isinstance(v, str) and COMMIT_HEX.fullmatch(v) is not None


def _sha_ok(v):
    return isinstance(v, str) and SHA256_HEX.fullmatch(v) is not None


TYPE_CHECKS = {
    "text": _text_ok,
    "text?": lambda v: v is None or _text_ok(v),
    "number?": lambda v: v is None or (isinstance(v, (int, float)) and not isinstance(v, bool)),
    "count": _count_ok,
    "sha256": _sha_ok,
    "commit": _commit_ok,
    "format": lambda v: v == SNAPSHOT_FORMAT,
}


def _counts_ok(v):
    return isinstance(v, dict) and sorted(v) == sorted(COUNT_KEYS) and all(_count_ok(v[k]) for k in COUNT_KEYS)


OP_FIELDS = {"delete": {"op", "table", "key"}, "insert": {"op", "table", "row"},
             "update": {"op", "table", "key", "row"}}
SUMMARY_NAMES = tuple(f"{t}.{o}" for t in TABLES for o in OPS)


def _row_ok(table, row):
    if not (isinstance(row, list) and len(row) == len(COLUMNS[table])):
        return False
    types = COLUMN_TYPES[table]
    if table == "meta":
        if row[0] not in META_VALUE_TYPES:
            return False
        types = ["text", META_VALUE_TYPES[row[0]]]
    return all(TYPE_CHECKS[t](v) for t, v in zip(types, row))


def _op_ok(op):
    """A operação tem a forma do schema: os campos do tipo dela, a chave com os textos da chave da tabela, a linha
    inteira na ordem de COLUMNS com o tipo de cada coluna, a chave da linha igual à do update, e, no meta, só as chaves
    canônicas, sem apagar o format."""
    if not isinstance(op, dict) or op.get("table") not in TABLES or op.get("op") not in OPS:
        return False
    table, kind = op["table"], op["op"]
    if set(op) != OP_FIELDS[kind]:
        return False
    if "key" in op:
        key = op["key"]
        if not (isinstance(key, list) and len(key) == len(KEYS[table]) and all(_text_ok(k) for k in key)):
            return False
        if table == "meta" and (key[0] not in CANONICAL_META or (kind == "delete" and key[0] == "format")):
            return False
    if "row" in op:
        if not _row_ok(table, op["row"]):
            return False
        if "key" in op and op_key({"table": table, "op": "insert", "row": op["row"]}) != op["key"]:
            return False
    return True


def _reject_constant(name):
    raise ValueError(f"{name} is not JSON")


def _no_duplicates(pairs):
    seen = {}
    for k, v in pairs:
        if k in seen:
            raise ValueError(f"duplicate key {k!r}")
        seen[k] = v
    return seen


DELTA_CHECKS = {
    "format": lambda v: v == DELTA_FORMAT,
    "snapshot_format": lambda v: v == SNAPSHOT_FORMAT,
    "from_commit": lambda v: v is None or _commit_ok(v),
    "to_commit": lambda v: v is None or _commit_ok(v),
    "from_export_sha256": _sha_ok,
    "to_export_sha256": _sha_ok,
    "from_counts": _counts_ok,
    "to_counts": _counts_ok,
    "columns": lambda v: v == COLUMNS,
    "keys": lambda v: v == KEYS,
    "to_meta": lambda v: isinstance(v, dict) and all(
        k not in CANONICAL_META and _text_ok(k) and _text_ok(x) for k, x in v.items()),
    "to_meta_sha256": _sha_ok,
    "summary": lambda v: isinstance(v, dict) and all(k in SUMMARY_NAMES and _count_ok(n, 1) for k, n in v.items()),
    "ops": lambda v: isinstance(v, list),
}


def load_delta(path):
    """O documento do delta em path, conferido pela forma que spec/index-delta.schema.json descreve (os campos, o tipo
    de cada coluna, as chaves do meta) e pelo que o schema não diz (x_delta.checked_by_apply_not_by_schema): a chave
    da linha igual à do update, a ordem canônica das operações, o summary que conta as operações e o to_meta_sha256
    que é o do to_meta. Broken com o campo ou a operação que falhou."""
    def bad(error):
        return Broken(_("{file} is not a {format} delta: {error}").format(file=path, format=DELTA_FORMAT,
                                                                       error=error))
    p = pathlib.Path(path)
    if not p.is_file():
        raise Broken(_("{file} is not a file").format(file=path))
    try:
        doc = json.loads(p.read_bytes().decode("utf-8"), parse_constant=_reject_constant,
                         object_pairs_hook=_no_duplicates)
    except (UnicodeDecodeError, ValueError) as exc:
        raise bad(_("it does not read as JSON ({error})").format(error=clean(str(exc)))) from None
    if not isinstance(doc, dict):
        raise bad(_("the field {field} is missing or out of shape").format(field="(document)"))
    for field in sorted(set(doc) - set(DELTA_FIELDS)) + list(DELTA_FIELDS):
        if field not in doc or field not in DELTA_CHECKS or not DELTA_CHECKS[field](doc[field]):
            raise bad(_("the field {field} is missing or out of shape").format(field=clean(field)))
    previous = None
    for n, op in enumerate(doc["ops"], 1):
        if not _op_ok(op):
            raise bad(_("operation {n} is out of shape").format(n=n))
        rank = op_rank(op)
        if previous is not None and rank <= previous:
            raise bad(_("operation {n} is out of the canonical order").format(n=n))
        previous = rank
    if doc["summary"] != summarize(doc["ops"]):
        raise bad(_("the summary does not count the operations"))
    if meta_sha256(doc["to_meta"]) != doc["to_meta_sha256"]:
        raise bad(_("to_meta_sha256 is not the sha256 of to_meta"))
    return doc


def apply_ops(conn, doc):
    """Aplica as operações do delta, na ordem, e troca o meta fora das chaves canônicas pelo to_meta. Cada delete e
    cada update acham exatamente uma linha pela chave, e cada insert acha a chave livre: senão, Broken."""
    for n, op in enumerate(doc["ops"], 1):
        table, kind = op["table"], op["op"]
        cols, keys = COLUMNS[table], KEYS[table]
        where = " AND ".join(f'"{k}" = ?' for k in keys)
        if kind == "delete":
            changed = conn.execute(f'DELETE FROM "{table}" WHERE {where}', op["key"]).rowcount
        elif kind == "update":
            changed = conn.execute(f'UPDATE "{table}" SET ' + ", ".join(f'"{c}" = ?' for c in cols)
                                   + f" WHERE {where}", op["row"] + op["key"]).rowcount
        else:
            try:
                conn.execute(f'INSERT INTO "{table}" ({_quoted(cols)}) VALUES ({_marks(cols)})', op["row"])
                changed = 1
            except sqlite3.IntegrityError:
                changed = 0
        if changed != 1:
            raise Broken(_("the delta does not apply: operation {n} ({op} on {table}) does not fit the row with key "
                           "{key}").format(n=n, op=kind, table=table, key=json.dumps(op_key(op), ensure_ascii=False)))
    conn.execute(f"DELETE FROM meta WHERE key NOT IN ({_marks(CANONICAL_META)})", CANONICAL_META)
    conn.executemany("INSERT INTO meta VALUES (?, ?)", list(doc["to_meta"].items()))


def check_target(conn, doc):
    """A cópia aplicada é o destino que o delta promete? A exportação e as contagens, o commit do meta igual ao
    to_commit e o sha256 do meta fora das chaves canônicas igual ao to_meta_sha256. Broken com o que falhou."""
    _t, got, got_counts = canonical_export(conn)
    if (got, got_counts) != (doc["to_export_sha256"], doc["to_counts"]):
        raise Broken(_("the delta does not reach its target: the export gives {got}, and the delta promises "
                       "{want}").format(got=got, want=doc["to_export_sha256"]))
    commit = meta_value(conn, "commit")
    if commit != doc["to_commit"]:
        raise Broken(_("the delta does not reach its target: the commit is {got}, and the delta promises "
                       "{want}").format(got=commit, want=doc["to_commit"]))
    extra = meta_sha256(extra_meta(conn))
    if extra != doc["to_meta_sha256"]:
        raise Broken(_("the delta does not reach its target: the meta outside the canonical keys gives {got}, and "
                       "the delta promises {want}").format(got=extra, want=doc["to_meta_sha256"]))
    return got, got_counts


def apply(snapshot, delta_path, out):
    """Aplica o delta ao retrato e grava o retrato novo em out. Nada é tocado se o retrato não for a origem do delta
    (o commit, o sha256 da exportação e as contagens), nem se a cópia aplicada não for o destino (check_target): o
    retrato novo nasce numa cópia temporária ao lado de out, com o optimize do FTS5 e o VACUUM, e só toma o lugar de
    out no fim. O out pode ser o próprio retrato.

    O retrato aplicado é igual ao construído na exportação canônica e no meta inteiro, mas não nos rowid: o insert
    ganha o próximo rowid livre, e não o da ordem do corpus. Quem ordena pelo rowid, ou pelo rank do FTS5 com empate,
    vê outra ordem; quem lê o retrato desempata pela chave (file, id)."""
    require_sqlite()
    out = _check_out(out)
    doc = load_delta(delta_path)
    src = open_snapshot(snapshot)
    try:
        _t, sha, counts = canonical_export(src)
        commit = meta_value(src, "commit")
    finally:
        src.close()
    if (sha, commit, counts) != (doc["from_export_sha256"], doc["from_commit"], doc["from_counts"]):
        raise Broken(_("{file} is not the source of the delta: it has commit {commit} and export {sha}, and the delta "
                       "starts from commit {want_commit} and export {want_sha}").format(
            file=snapshot, commit=commit, sha=sha, want_commit=doc["from_commit"], want_sha=doc["from_export_sha256"]))
    tmp = _temp_for(out)
    try:
        src = open_snapshot(snapshot)
        conn = sqlite3.connect(str(tmp))
        try:
            src.backup(conn)
            with conn:
                apply_ops(conn, doc)
            conn.execute("INSERT INTO nodes_fts (nodes_fts) VALUES ('optimize')")
            conn.commit()
            got, got_counts = check_target(conn, doc)
            conn.execute("INSERT INTO nodes_fts (nodes_fts, rank) VALUES ('integrity-check', 1)")
            conn.commit()
            conn.execute("VACUUM")
        finally:
            src.close()
            conn.close()
        os.replace(tmp, out)
    except BaseException:
        _drop(tmp)
        raise
    return {"format": SNAPSHOT_FORMAT, "commit": doc["to_commit"], "ops": len(doc["ops"]),
            "bytes": out.stat().st_size, "sha256": sha256_file(out), "export_sha256": got, "counts": got_counts}


# ---------------------------------------------------------------------------------------------------------------------
# A receita: as receitas do kg_query (spec/kg-query-recipes.json) respondidas pelo retrato
# ---------------------------------------------------------------------------------------------------------------------
# As opções do kg_query que o recipe responde, com o padrão de cada uma. A receita é expandida pelo próprio kg_query
# (expand_recipe) e lida pelo parser dele; uma opção fora desta lista, com valor diferente do padrão, sai com rc 2,
# porque o índice não a responde, e nunca é ignorada em silêncio.
RECIPE_OPTIONS = {
    "node_type": None, "status": None, "plane": None, "layer": None, "file": None, "text": None, "in_narrative": False,
    "open_only": False, "around": None, "where": [], "has": [], "missing": [], "group_by": [], "edges": False,
    "depth": 1, "edge_types": [], "direction": "both", "sort": "corpus", "limit": 50, "narrative": False, "fields": [],
    "format": "human", "files": [], "root": None,
}
# os campos de texto (ou null) das arestas, que o --where de aresta compara por igualdade direto no SQL
# (o id da ponta não entra: ele sai do JSON do nó, que guarda o surrogate solto sem perda, ver _edge_field_sql)
EDGE_TEXT_COLUMNS = {"edge_type": "a.edge_type", "scope": "a.scope", "file": "a.file", "from.file": "a.from_file",
                     "to.file": "a.to_file"}
# as arestas como o kg_query as vê: as internas e as externas, com as pontas já resolvidas
EDGES_SQL = ('SELECT \'internal\' AS scope, e.key AS key, e.file AS file, e.file AS from_file, e."from" AS from_id,'
             ' e.file AS to_file, e."to" AS to_id, e.edge_type AS edge_type FROM edges AS e'
             ' UNION ALL SELECT \'external\', x.key, x.file, x.from_file, x."from", x.to_file, x."to", x.edge_type'
             ' FROM external_edges AS x')
ARROW_PROBE = "SELECT '{\"a\":1.0}' -> '$.a'"


def _json_path(parts):
    """O caminho JSON do SQLite para as chaves dadas, cada uma entre aspas ($."x_raci"."responsible"). A chave com aspas
    ou barra invertida não cabe no caminho do SQLite: Broken, em vez de outro campo."""
    for part in parts:
        if '"' in part or "\\" in part:
            raise Broken(_("the index does not read a field whose name has a double quote or a backslash: {field}")
                         .format(field=".".join(parts)))
    return "$" + "".join(f'."{p}"' for p in parts)


def _keys_sql(parts, binds):
    """A condição necessária, barata, antes de ler o JSON do nó: cada chave do caminho aparece no texto do JSON como o
    _dumps a escreve (entre aspas, sem escape de não ASCII). Ela só corta o que o json_type e o kg_hit cortariam: a
    chave com surrogate solto (que o clean reescreve) fica sem o corte."""
    out = []
    for part in parts:
        if SURROGATE.search(part) is None:
            out.append("instr(n.json, ?) > 0")
            binds.append(json.dumps(part, ensure_ascii=False))
    return " AND ".join(out + ["1"])


def _hit(raw, op, value, mode):
    """Uma condição do --where do kg_query, com as funções dele, sobre o valor em JSON que o SQL tirou do retrato
    (registrada no SQLite como kg_hit). raw None: o campo falta (no nó, não casa; na aresta, é o null). mode: node, o
    --where de nó (where_matches); number, o impact e o confidence, numéricos também no =; edge, o de aresta
    (edge_matches)."""
    if raw is None:
        if mode != "edge":
            return 0
        cur = None
    else:
        cur = json.loads(raw)
    found = cur if isinstance(cur, list) else [cur]
    if mode == "number":
        return int(any(kg_query._number_hit(v, op or "=", value) for v in found))
    return int(any(kg_query._number_hit(v, op, value) if op in kg_query.NUMERIC_OPS else
                   kg_query._text_hit(v, op, value) if op else kg_query._scalar_text(v) == value for v in found))


def _nfc(text):
    return None if text is None else unicodedata.normalize("NFC", text)


def _fold(text):
    return kg_query.fold(text or "")


def open_recipe(path):
    """O retrato aberto só para leitura, com as funções do kg_query que o SQL da receita chama: kg_hit (a condição do
    --where), kg_nfc, kg_fold (a dobra do --text) e kg_forms (a forma do termo do vocabulário, como palavra). Broken quando o SQLite não tem o operador -> do JSON (3.38)."""
    conn = open_snapshot(path)
    try:
        conn.execute(ARROW_PROBE)
    except sqlite3.OperationalError as exc:
        conn.close()
        raise Broken(_("this SQLite ({version}) has no JSON -> operator, which the recipe requires: {error}").format(
            version=sqlite3.sqlite_version, error=exc)) from None
    conn.create_function("kg_hit", 4, _hit, deterministic=True)
    conn.create_function("kg_nfc", 1, _nfc, deterministic=True)
    conn.create_function("kg_fold", 1, _fold, deterministic=True)
    conn.create_function("kg_forms", 2, _forms_fn, deterministic=True)
    conn.create_function("kg_text", 3, _text_fn, deterministic=True)
    conn.create_function("kg_label_len", 1, _label_len, deterministic=True)
    return conn


class _EdgeTypes:
    """O que o normalize_edge_types do kg_query lê do corpus: os tipos que as arestas usam, aqui tirados do retrato."""

    def __init__(self, conn):
        self.edges = [{"edge_type": t} for (t,) in conn.execute(
            "SELECT DISTINCT edge_type FROM edges WHERE edge_type IS NOT NULL UNION "
            "SELECT DISTINCT edge_type FROM external_edges WHERE edge_type IS NOT NULL ORDER BY 1")]


def _unreadable(conn, file):
    """Os ilegíveis do retrato, com o filtro do --file do kg_query (o trecho no caminho)."""
    raw = meta_value(conn, "unreadable_files")
    items = json.loads(raw) if raw else []
    return [u for u in items if not file or file in u["file"]]


def _resolve(conn, ref, flag="--around"):
    """O resolve do kg_query sobre o retrato: <caminho>#<id>, ou o id sozinho, único no corpus. ValueError, com a mesma
    mensagem."""
    if "#" in ref:
        path, nid = ref.rsplit("#", 1)
        if conn.execute("SELECT 1 FROM nodes WHERE file = ? AND id = ?", (path, nid)).fetchone() is None:
            raise ValueError(_("{flag} {ref}: the node does not exist in the corpus").format(flag=flag, ref=ref))
        return (path, nid)
    hits = conn.execute("SELECT file, id FROM nodes WHERE id = ? ORDER BY file", (ref,)).fetchall()
    if not hits:
        raise ValueError(_("{flag} {ref}: the node does not exist in the corpus").format(flag=flag, ref=ref))
    if len(hits) > 1:
        raise ValueError(_("{flag} {ref}: the id exists in {n} graphs; use <path>#{ref}")
                         .format(flag=flag, ref=ref, n=len(hits)))
    return tuple(hits[0])


def _neighborhood(conn, start, depth, edge_types, direction):
    """O neighborhood do kg_query sobre o retrato: as chaves alcançadas a partir de start (inclusive) em até depth
    saltos, pelas arestas internas e externas dos tipos pedidos, na direção pedida; só entra nó que existe."""
    types = sorted(edge_types)
    e_type = f" AND e.edge_type IN ({_marks(types)})" if types else ""
    x_type = f" AND x.edge_type IN ({_marks(types)})" if types else ""
    sides = []
    if direction in ("out", "both"):
        sides.append(f'SELECT e.file AS f, e."to" AS i FROM edges AS e WHERE e.file = ? AND e."from" = ?{e_type}'
                     f' UNION ALL SELECT x.to_file, x."to" FROM external_edges AS x WHERE x.from_file = ?'
                     f' AND x."from" = ?{x_type}')
    if direction in ("in", "both"):
        sides.append(f'SELECT e.file AS f, e."from" AS i FROM edges AS e WHERE e.file = ? AND e."to" = ?{e_type}'
                     f' UNION ALL SELECT x.from_file, x."from" FROM external_edges AS x WHERE x.to_file = ?'
                     f' AND x."to" = ?{x_type}')
    sql = ("SELECT DISTINCT o.f, o.i FROM (" + " UNION ALL ".join(sides) + ") AS o"
           " JOIN nodes AS n ON n.file = o.f AND n.id = o.i")
    seen, frontier = {start}, [start]
    for _hop in range(depth):
        if not frontier:
            break
        nxt = []
        for key in frontier:
            binds = []
            for _side in sides:
                binds += [key[0], key[1], *types, key[0], key[1], *types]
            for other in conn.execute(sql, binds):
                other = tuple(other)
                if other not in seen:
                    seen.add(other)
                    nxt.append(other)
        frontier = nxt
    return seen


def _merge_groups(rows, fields):
    """Os grupos do kg_query (aggregate) a partir das contagens do SQL: o valor de cada campo vem em JSON, é lido e
    normalizado pelo _group_norm do kg_query, e os grupos que a normalização junta (1.0 e 1) somam. A ordem é a do
    aggregate: a contagem maior primeiro e, no empate, a chave, com o null antes do texto."""
    counts = {}
    for row in rows:
        key = tuple((type(v) is bool, v) for v in
                    (kg_query._group_norm(json.loads(raw) if raw is not None else None) for raw in row[:-1]))
        counts[key] = counts.get(key, 0) + row[-1]
    order = sorted(counts.items(),
                   key=lambda kv: (-kv[1], [(v is not None, b, str(v), type(v).__name__) for b, v in kv[0]]))
    return [{"key": dict(zip(fields, (v for _b, v in values))), "count": n} for values, n in order]


def _node_field_sql(field):
    """A expressão SQL do valor em JSON de um campo de grupo de nó: file, meta.<chave> do grafo ou o campo do nó."""
    if field == "file":
        return "json_quote(n.file)", False
    path = field.split(".")
    if path[0] == "meta":
        return f"(g.meta_json -> '{_json_path(path[1:])}')", True
    if kg_query._degree_path(path):
        raise Broken(_("the index does not answer {option} yet: run kg_query").format(option="--group-by " + field))
    return f"(n.json -> '{_json_path(path)}')", False


def _edge_field_sql(field):
    """(expressão SQL do valor em JSON de um campo de aresta, junções que ela pede) para o --where e o --group-by."""
    path = field.split(".")
    if len(path) == 1:
        return f"json_quote(a.{path[0]})", set()
    if path[0] == "meta":
        return f"(g.meta_json -> '{_json_path(path[1:])}')", {"g"}
    end, rest = path[0], path[1:]
    alias = "fn" if end == "from" else "tn"
    if rest == ["id"]:  # o id do JSON do nó, quando a ponta existe: a coluna guarda o surrogate solto como \\udXXX
        return (f"(CASE WHEN {alias}.id IS NOT NULL THEN {alias}.json -> '$.\"id\"' ELSE json_quote(a.{end}_id) END)",
                {alias})
    if rest == ["file"]:
        return f"json_quote(a.{end}_file)", set()
    if rest == ["found"]:
        return f"(CASE WHEN a.{end}_id IS NULL OR {alias}.id IS NOT NULL THEN 'true' ELSE 'false' END)", {alias}
    return f"({alias}.json -> '{_json_path(rest)}')", {alias}


def _node_text_sql(text, in_narrative, expanded, binds):
    """O --text do kg_query em SQL: cada palavra dobrada (fold) é um trecho do texto dobrado, sem o FTS5. Com
    --in-narrative, o texto é o text_fold do retrato (o fold de label + \\n + narrative, o mesmo do kg_query); sem ele,
    o fold só do label. O termo do vocabulário (term_forms) casa pelo nó do termo, pela forma e pela notation.

    O text_fold, o label e a narrative do retrato guardam o surrogate solto escrito como \\udXXX (o clean do build), e
    o kg_query não casa esse escape. A linha cujo text_fold tem \\ud (o escape, ou o mesmo texto escrito no grafo) é
    julgada de novo pelo kg_text, a partir do label e da narrative do JSON, que voltam com o surrogate."""
    words = kg_query.fold(text).split()
    forms = list(dict.fromkeys(form for t in expanded for form in t["forms"]))
    notations = list(dict.fromkeys(t["notation"] for t in expanded if t["notation"]))
    narr = "n.json -> '$.\"narrative\"'" if in_narrative else "NULL"
    binds.append(json.dumps({"words": words, "forms": forms, "notations": notations, "in_narrative": in_narrative},
                            ensure_ascii=False))
    slow = f"kg_text(n.json -> '$.\"label\"', {narr}, ?)"
    hay = "n.text_fold" if in_narrative else "kg_fold(n.label)"
    parts = []
    for w in words:
        parts.append(f"instr({hay}, ?) > 0")
        binds.append(w)
    fast = "(" + (" AND ".join(parts) if parts else "1") + ")"
    if expanded:
        raw = "coalesce(n.label, '')" + (" || char(10) || coalesce(n.narrative, '')" if in_narrative else "")
        fast = f"({fast} OR kg_forms({hay}, ?) OR kg_forms({raw}, ?))"
        binds += [json.dumps(forms), json.dumps(notations)]
    sql = f"(CASE WHEN instr(n.text_fold, '\\ud') > 0 THEN {slow} ELSE {fast} END)"
    if not expanded:
        return sql
    binds.append(json.dumps([[t["file"], t["id"]] for t in expanded]))
    return f"({sql} OR (n.file, n.id) IN (SELECT value ->> 0, value ->> 1 FROM json_each(?)))"


def _text_fn(label_raw, narr_raw, spec_json):
    """O teste de texto do matches do kg_query (as palavras, as formas e as notations do termo), a partir do label e da
    narrative em JSON (registrada no SQLite como kg_text)."""
    spec = json.loads(spec_json)
    label = json.loads(label_raw) if label_raw is not None else None
    raw = label if isinstance(label, str) else ""
    if spec["in_narrative"]:
        narr = json.loads(narr_raw) if narr_raw is not None else None
        raw += "\n" + (narr if isinstance(narr, str) else "")
    hay = kg_query.fold(raw)
    return int(all(w in hay for w in spec["words"]) or any(kg_query._word(f).search(hay) for f in spec["forms"])
               or any(kg_query._word(n).search(raw) for n in spec["notations"]))


def _label_len(label_raw):
    """O comprimento do label em pontos de código, como o len do kg_query, a partir do JSON (registrada no SQLite como
    kg_label_len): o length do SQLite para no U+0000 e conta o surrogate escrito pelo clean como 6."""
    label = json.loads(label_raw) if label_raw is not None else None
    return len(label) if isinstance(label, str) else None


def _term_forms(conn, text):
    """O term_forms do kg_query sobre o retrato: os termos vivos do perfil x_term cujo pref ou sinônimo de domínio,
    dobrado, é o texto inteiro dobrado, ou cuja notation é o texto exato. A ordem é a da chave (file, id)."""
    want = kg_query.fold(text)
    out = []
    for file, nid, raw in conn.execute(
            "SELECT file, id, json FROM nodes WHERE instr(json, '\"x_term\"') > 0"
            " AND json_type(json, '$.\"x_term\"') = 'object' ORDER BY file, id"):
        node = json.loads(raw)
        term = node["x_term"]
        if not isinstance(term.get("pref"), str) or node.get("status") in ("superseded", "refuted"):
            continue
        forms = [term["pref"]] + [lab["literal"] for lab in (term.get("labels") if isinstance(term.get("labels"), list)
                                                             else []) if kg_query.domain_label(lab)]
        folded = [f for f in dict.fromkeys(kg_query.fold(x) for x in forms) if f]
        notation = term["notation"] if isinstance(term.get("notation"), str) and term["notation"].strip() else None
        if want in folded or (notation is not None and text.strip() == notation):
            out.append({"file": file, "id": nid, "pref": term["pref"], "forms": folded, "notation": notation})
    return out


def _forms_fn(hay, forms):
    return int(any(kg_query._word(f).search(hay or "") for f in json.loads(forms)))


def _check_options(args):
    """Broken quando a receita pede uma opção que o índice não responde (com valor fora do padrão)."""
    for dest, value in vars(args).items():
        if dest not in RECIPE_OPTIONS and value not in (None, False, [], ""):
            raise Broken(_("the index does not answer {option} yet: run kg_query").format(option="--" + dest))
    if args.sort not in ("corpus", "impact", "attention"):
        raise Broken(_("the index does not answer {option} yet: run kg_query").format(option="--sort " + args.sort))
    # o que as receitas do spec não pedem hoje e a bancada de mutantes não prova: a atenção sem --open (o fator do
    # status só importa fora do open), a vizinhança além de 1 salto e a ponta from das arestas saem com rc 2
    if args.sort == "attention" and not args.open_only and args.status != "open":
        raise Broken(_("the index does not answer {option} yet: run kg_query").format(
            option="--sort attention without --open"))
    if args.depth > 1:
        raise Broken(_("the index does not answer {option} yet: run kg_query").format(
            option=f"--depth {args.depth}"))
    for item in list(args.where) + list(args.group_by):
        if args.edges and item.split("=")[0].split("<")[0].split(">")[0].startswith("from."):
            raise Broken(_("the index does not answer {option} yet: run kg_query").format(
                option="--where/--group-by from.*"))


def _limited(argv):
    return any(a == "--limit" or a.startswith("--limit=") for a in argv)


def _project(row_json, file, nid, narrative, fields):
    """O nó como o project do kg_query o entrega, sem as arestas (out e in): o rótulo, os campos do contrato, a narrativa
    com --narrative e, com --fields, o extra, com o valor como o grafo o tem. O nid é o do JSON do nó (node_recipe),
    com o surrogate solto que a coluna id guarda escrito como \\udXXX."""
    node = json.loads(row_json)
    out = {"file": file, "id": nid, "ref": f"{file}#{nid}", "label": kg_query._text(node, "label") or None}
    for field in kg_query.NODE_FIELDS:
        v = node.get(field)
        out[field] = v if isinstance(v, (str, int, float)) and not isinstance(v, bool) else None
    if narrative:
        out["narrative"] = kg_query._text(node, "narrative") or None
    if fields:
        out["extra"] = {k: v for k, v in node.items() if any(fnmatch.fnmatchcase(k, p) for p in fields)}
    return out


def _attention_sql():
    """A atenção do kg_query (impact × confidence × fator do status × (1 + grau local)) em SQL, com o fator tirado do
    STATUS_FACTOR dele; o campo que falta ou não é número conta zero."""
    cases = " ".join(f"WHEN {_sql_text(s)} THEN {float(f)!r}" for s, f in kg_query.STATUS_FACTOR.items())
    return ("(CASE WHEN n.impact IS NULL OR n.confidence IS NULL THEN 0.0 ELSE n.impact * n.confidence * "
            f"(CASE n.status {cases} ELSE 0.0 END) * (1 + n.local_degree) END)")


def _sql_text(s):
    return "'" + s.replace("'", "''") + "'"


def node_recipe(conn, args, argv):
    """A consulta de nós do kg_query (query) sobre o retrato: o mesmo pedido, as mesmas recusas e o mesmo resultado,
    inteiro (sem página, salvo o --limit que a receita dá)."""
    if not 1 <= args.limit <= kg_query.MAX_LIMIT:
        raise ValueError(_("--limit must be between 1 and {max}").format(max=kg_query.MAX_LIMIT))
    group_by = kg_query.parse_group_by(args.group_by)
    if args.depth < 0:
        raise ValueError(_("--depth must be 0 or more"))
    edge_types, _notes = kg_query.normalize_edge_types(args.edge_types, _EdgeTypes(conn))
    if edge_types and args.around is None:
        raise ValueError(_("--edge-type goes with --around, --chain or --edges"))
    where = kg_query.parse_where(args.where)
    has = kg_query.parse_presence(args.has, "--has")
    missing = kg_query.parse_presence(args.missing, "--missing")
    both = [".".join(path) for path in has if path in missing]
    if both:
        raise ValueError(_("--has and --missing ask for opposite things about {fields}: no node has and lacks a field")
                         .format(fields=", ".join(both)))
    expanded = _term_forms(conn, args.text) if args.text else []
    if args.open_only and args.status not in (None, "open"):
        raise ValueError(_("--open and --status ask for different statuses"))
    status = "open" if args.open_only else args.status
    conds, binds = [], []
    if args.node_type is not None:
        conds.append("n.node_type = ?")
        binds.append(args.node_type)
    if status is not None:
        conds.append("n.status = ?")
        binds.append(status)
    for field, value in (("plane", args.plane), ("layer", args.layer)):
        if value is not None:
            conds.append(f"json_type(n.json, '$.\"{field}\"') = 'text' AND n.json ->> '$.\"{field}\"' = ?")
            binds.append(value)
    if args.file:
        conds.append("instr(n.file, ?) > 0")
        binds.append(args.file)
    if args.text:
        conds.append(_node_text_sql(args.text, args.in_narrative, expanded, binds))
    for path, op, value in where:
        if kg_query._degree_path(path):
            raise Broken(_("the index does not answer {option} yet: run kg_query").format(
                option="--where " + ".".join(path)))
        if path == ("label", "length"):
            sql_op = {"": "=", "=": "="}.get(op, op)
            conds.append(f"n.label IS NOT NULL AND (CASE WHEN instr(n.label, '\\ud') > 0"
                         f" OR instr(CAST(n.label AS BLOB), x'00') > 0 THEN kg_label_len(n.json -> '$.\"label\"')"
                         f" ELSE length(n.label) END) {sql_op} ?")
            binds.append(kg_query._number(value))
            continue
        mode = "number" if path in kg_query.NUMBER_ONLY else "node"
        conds.append(_keys_sql(path, binds))
        conds.append(f"kg_hit(n.json -> '{_json_path(path)}', ?, ?, '{mode}')")
        binds += [op, value]
    for path in has:
        conds.append(_keys_sql(path, binds))
        conds.append(f"coalesce(json_type(n.json, '{_json_path(path)}'), 'null') <> 'null'")
    for path in missing:
        conds.append(f"coalesce(json_type(n.json, '{_json_path(path)}'), 'null') = 'null'")
    if args.around is not None:
        reach = _neighborhood(conn, _resolve(conn, args.around), args.depth, set(edge_types), args.direction)
        conds.append("(n.file, n.id) IN (SELECT value ->> 0, value ->> 1 FROM json_each(?))")
        binds.append(json.dumps(sorted([list(k) for k in reach])))
    where_sql = " WHERE " + " AND ".join(conds) if conds else ""
    base = {"graphs": int(meta_value(conn, "graphs") or 0), "unreadable": _unreadable(conn, args.file)}
    if group_by:
        exprs = [_node_field_sql(f) for f in group_by]
        join = " LEFT JOIN graphs AS g ON g.file = n.file" if any(j for _e, j in exprs) else ""
        cols = ", ".join(e for e, _j in exprs)
        rows = conn.execute(f"SELECT {cols}, count(*) FROM nodes AS n{join}{where_sql} GROUP BY {cols}",
                            binds).fetchall()
        groups = _merge_groups(rows, group_by)
        return {"schema_version": kg_query.GROUPS_VERSION, **base, "subject": "nodes", "counted": "rows",
                "total": sum(g["count"] for g in groups), "groups": groups}, expanded
    att = _attention_sql()
    rows = conn.execute(f"SELECT n.file, n.json -> '$.\"id\"', n.json, {att}, n.impact FROM nodes AS n{where_sql}",
                        binds).fetchall()
    # a ordem sai aqui, e não no SQL: o id vem do JSON do nó (o da coluna guarda o surrogate solto como \\udXXX, e a
    # barra ordenaria antes do til), e a comparação é a de texto do Python, a mesma do kg_query
    rows = [(file, json.loads(jid), raw, value, impact) for file, jid, raw, value, impact in rows]
    if args.sort == "attention":  # o by_attention do kg_query: a atenção, maior primeiro; no empate, o id e o arquivo
        rows.sort(key=lambda r: (r[1], r[0]), reverse=True)
        rows.sort(key=lambda r: -r[3])
    elif args.sort == "impact":
        rows.sort(key=lambda r: (r[4] is None, -(r[4] or 0.0), r[0], r[1]))
    else:
        rows.sort(key=lambda r: (r[0], r[1]))
    shown = rows[:args.limit] if _limited(argv) else rows
    nodes = []
    for file, nid, raw, value, _impact in shown:
        node = _project(raw, file, nid, args.narrative, args.fields)
        if args.sort == "attention":
            node["attention"] = round(value, 6)
        nodes.append(node)
    return {"schema_version": kg_query.SCHEMA_VERSION, **base, "total": len(rows), "next_cursor": None,
            "nodes": nodes}, expanded


def edge_recipe(conn, args, argv):
    """A consulta de arestas do kg_query (edge_query) sobre o retrato: o mesmo pedido, as mesmas recusas e o mesmo
    resultado, inteiro."""
    node_only = [flag for flag, on in (("--type", args.node_type), ("--status", args.status), ("--plane", args.plane),
                                       ("--layer", args.layer), ("--text", args.text),
                                       ("--in-narrative", args.in_narrative), ("--open", args.open_only),
                                       ("--around", args.around), ("--fields", args.fields),
                                       ("--narrative", args.narrative), ("--sort", args.sort != "corpus"),
                                       ("--has", args.has), ("--missing", args.missing),
                                       ("--depth", args.depth != 1), ("--direction", args.direction != "both"))
                 if on not in (None, False, [], "")]
    if node_only:
        raise ValueError(_("--edges counts edges: it does not combine with {flags}; filter the edges with --where "
                           "(edge_type=…, from.status=…)").format(flags=", ".join(node_only)))
    if not 1 <= args.limit <= kg_query.MAX_LIMIT:
        raise ValueError(_("--limit must be between 1 and {max}").format(max=kg_query.MAX_LIMIT))
    group_by = kg_query.parse_group_by(args.group_by, edges=True)
    conds_in = kg_query.parse_edge_where(args.where)
    types = _EdgeTypes(conn)
    edge_types, _notes = kg_query.normalize_edge_types(args.edge_types, types)
    for i, (key, op, value) in enumerate(conds_in):
        if key == "edge_type" and not op:
            got, _more = kg_query.normalize_edge_types([value], types, "--where edge_type=")
            if len(got) != 1:
                raise ValueError(_("--where edge_type={value}: one type per condition; for more than one, use "
                                   "--edge-type A,B").format(value=value))
            conds_in[i] = (key, op, got[0])
    conds, binds, joins = [], [], set()
    if args.file:
        conds.append("instr(a.file, ?) > 0")
        binds.append(args.file)
    if edge_types:
        conds.append(f"a.edge_type IN ({_marks(edge_types)})")
        binds += list(edge_types)
    for key, op, value in conds_in:
        if key in EDGE_TEXT_COLUMNS and not op:  # o texto ou null, pela igualdade do _scalar_text, sem a função
            col = EDGE_TEXT_COLUMNS[key]
            conds.append(f"(CASE WHEN {col} IS NULL THEN 'null' = ? WHEN {col} = ? THEN 1"
                         f" WHEN {col} GLOB '*[^ -~]*' THEN kg_nfc({col}) = ? ELSE 0 END)")
            binds += [value, value, value]
            continue
        expr, need = _edge_field_sql(key)
        joins |= need
        conds.append(f"kg_hit({expr}, ?, ?, 'edge')")
        binds += [op, value]
    exprs = [_edge_field_sql(f) for f in group_by]
    for _e, need in exprs:
        joins |= need
    if not group_by:
        joins |= {"fn", "tn"}
    join_sql = "".join({
        "fn": " LEFT JOIN nodes AS fn ON fn.file = a.from_file AND fn.id = a.from_id",
        "tn": " LEFT JOIN nodes AS tn ON tn.file = a.to_file AND tn.id = a.to_id",
        "g": " LEFT JOIN graphs AS g ON g.file = a.file"}[j] for j in ("fn", "tn", "g") if j in joins)
    from_sql = f" FROM ({EDGES_SQL}) AS a{join_sql}" + (" WHERE " + " AND ".join(conds) if conds else "")
    base = {"graphs": int(meta_value(conn, "graphs") or 0), "unreadable": _unreadable(conn, args.file)}
    if group_by:
        cols = ", ".join(e for e, _j in exprs)
        groups = _merge_groups(conn.execute(f"SELECT {cols}, count(*){from_sql} GROUP BY {cols}", binds).fetchall(),
                               group_by)
        return {"schema_version": kg_query.GROUPS_VERSION, **base, "subject": "edges", "counted": "rows",
                "total": sum(g["count"] for g in groups), "groups": groups}
    rows = conn.execute("SELECT a.edge_type, a.scope, a.file, a.from_file, a.from_id, fn.json, a.to_file, a.to_id,"
                        f" tn.json{from_sql} ORDER BY a.file, a.key", binds).fetchall()

    def end(file, nid, raw):
        node = json.loads(raw) if raw is not None else None
        if node is not None:  # o id do JSON do nó, com o surrogate solto
            nid = node["id"]
        return {"file": file, "id": nid, "found": node is not None if nid is not None else True,
                "node_type": kg_query._text(node, "node_type") or None if node else None,
                "status": kg_query._text(node, "status") or None if node else None}
    shown = rows[:args.limit] if _limited(argv) else rows
    edges = [{"edge_type": r[0], "scope": r[1], "file": r[2], "from": end(r[3], r[4], r[5]),
              "to": end(r[6], r[7], r[8])} for r in shown]
    return {"schema_version": kg_query.EDGES_VERSION, **base, "total": len(rows), "next_cursor": None, "edges": edges}


def recipe(snapshot, name, params=()):
    """A receita do kg_query respondida pelo retrato do mesmo commit, inteira e sem página. O conjunto dos nós (por
    <caminho>#<id>), os grupos com a contagem, as arestas, o extra do --fields, o total e os ilegíveis são os do kg_query
    --format json da mesma receita; a fila da atenção (my-open-queue) sai na mesma ordem. A receita é expandida pelo
    expand_recipe do kg_query, dos parâmetros dados e dos padrões do spec, e o SQL sai das opções dela, nunca de
    valores fixos. A semântica é a do kg_query, e não a do FTS5: o --text exige todas as palavras dobradas, como
    trecho; o texto, o label.length, o --where e o --fields leem o JSON do nó quando a coluna guarda o surrogate solto
    reescrito pelo clean (ou o NUL, que o length do SQLite não passa).

    O id do nó (na lista, no desempate da fila e na ponta to de uma aresta que chega a um nó) sai do JSON do nó, que
    guarda o surrogate solto sem perda, e a ordem é a comparação de texto do Python, a do kg_query.

    O que difere do kg_query, na forma, e o P1 do critério não compara:
    - a ordem com --sort corpus e --sort impact: o índice ordena pela chave (file, id), e não pela ordem do corpus,
      que o retrato não guarda (o retrato aplicado por delta tem outros rowid, e a ordem nunca depende deles); o P1
      compara essas receitas como conjunto;
    - o nó traz o campo ref (<caminho>#<id>) a mais, e não traz as arestas out e in do project;
    - o root é null, e o pedido sai em query.recipe, query.params e query.argv.

    O que pode divergir também no P1, porque o retrato não tem fonte sem perda (declarado, e fora da medida):
    - o surrogate solto no id de uma ponta de aresta que não é nó do corpus, no caminho do grafo e no edge_type: eles só
      existem nas colunas, com o surrogate escrito como \\udXXX pelo clean do build;
    - o surrogate solto e o NUL num valor de parâmetro (o VALOR do --where, o MARK, o OWNER): eles não passam pelo argv
      de um processo, e as duas ferramentas nunca os recebem pela linha de comando.

    O que o recipe responde está preso ao spec de hoje (o pin por sha256 do critério é provisório): a atenção só com
    --open, a vizinhança de 1 salto e as arestas sem a ponta from. Fora disso, e fora das opções de RECIPE_OPTIONS, a
    receita sai com rc 2, e não com um resultado que ninguém provou; uma receita nova no spec que peça uma delas falha
    no teste test_o_spec_so_pede_o_que_o_indice_responde.

    ValueError: o pedido quebrado, com a mesma mensagem do kg_query (rc 2). Broken: a receita do kg_diff, a opção que o
    índice não responde e o retrato que não se lê."""
    prepared = prepare_recipe(name, params)
    conn = open_recipe(snapshot)
    try:
        return answer(conn, name, params, prepared)
    finally:
        conn.close()


def prepare_recipe(name, params=()):
    """(argv, args) da receita: expandida pelo expand_recipe do kg_query e lida pelo parser dele. Broken: a receita
    que não existe ou que não se expande, a do kg_diff e a opção que o índice não responde."""
    try:
        rec, argv = kg_query.expand_recipe(name, params)
    except ValueError as exc:
        raise Broken(str(exc)) from None
    if rec["tool"] != "kg_query":
        raise Broken(_("--recipe {name} runs {tool}, which compares two revisions and does not read the index")
                     .format(name=name, tool=rec["tool"]))
    parser = kg_query.build_parser()
    parser.exit_on_error = False
    try:
        args = parser.parse_args(argv)
    except (argparse.ArgumentError, SystemExit) as exc:
        raise Broken(_("--recipe {name}: the options do not read: {error}").format(name=name, error=exc)) from None
    _check_options(args)
    return argv, args


def answer(conn, name, params=(), prepared=None):
    """A receita respondida sobre um retrato já aberto por open_recipe (o recipe sem abrir e fechar o arquivo: é o
    tempo que o P5 do critério mede)."""
    argv, args = prepared if prepared is not None else prepare_recipe(name, params)
    if args.edges:
        res, expanded = edge_recipe(conn, args, argv), None
    else:
        res, expanded = node_recipe(conn, args, argv)
    out = {"schema_version": res.pop("schema_version"), "root": None,
           "index": {"format": SNAPSHOT_FORMAT, "commit": meta_value(conn, "commit")},
           "query": {"recipe": name, "params": list(params), "argv": argv}, **res}
    if args.text:
        out["expanded"] = expanded
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(
        description=_("The derived SQLite index of a graph corpus (kg-ssot.index.snapshot/1)."))
    sub = ap.add_subparsers(dest="command", required=True)
    b = sub.add_parser("build", help=_("build the snapshot of a corpus"))
    src = b.add_mutually_exclusive_group(required=True)
    src.add_argument("--root", metavar=_("FOLDER"), help=_("the working tree, read as kg_query --root reads it"))
    src.add_argument("--repo", metavar=_("FOLDER"), help=_("the git repository, read at --commit from its objects"))
    b.add_argument("--commit", metavar="REV", help=_("the commit to read, with --repo"))
    b.add_argument("--out", required=True, metavar=_("FILE"), help=_("the snapshot file to write"))
    e = sub.add_parser("export", help=_("print the canonical export of a snapshot"))
    e.add_argument("file", metavar=_("FILE"))
    e.add_argument("--sha256", action="store_true", help=_("print the sha256 and the counts as JSON, not the export"))
    d = sub.add_parser("delta", help=_("write the delta that takes one snapshot to another"))
    d.add_argument("source", metavar=_("SOURCE"), help=_("the snapshot the delta starts from"))
    d.add_argument("target", metavar=_("TARGET"), help=_("the snapshot the delta arrives at"))
    d.add_argument("--out", required=True, metavar=_("FILE"), help=_("the delta file to write"))
    a = sub.add_parser("apply", help=_("apply a delta to its source snapshot, checked at both ends"))
    a.add_argument("snapshot", metavar=_("FILE"), help=_("the snapshot the delta starts from"))
    a.add_argument("delta", metavar=_("DELTA"), help=_("the delta file"))
    a.add_argument("--out", required=True, metavar=_("FILE"), help=_("the new snapshot file to write"))
    r = sub.add_parser("recipe", help=_("answer a kg_query recipe from a snapshot, with the result of kg_query"))
    r.add_argument("file", metavar=_("FILE"), help=_("the snapshot to read"))
    r.add_argument("name", metavar=_("NAME"), help=_("the recipe, as kg_query --recipe list names it"))
    r.add_argument("params", nargs="*", metavar=_("PARAM=VALUE"), help=_("the parameters of the recipe"))
    r.add_argument("--format", choices=("brief", "json"), default="brief",
                   help=_("brief (the default), one line per result, or json, the whole result"))
    args = ap.parse_args(argv)
    try:
        if args.command == "build":
            if (args.repo is None) != (args.commit is None):
                raise Broken(_("--commit goes with --repo, and --repo needs --commit"))
            report = build(args.out, root=args.root, repo=args.repo, rev=args.commit)
            print(json.dumps(report, ensure_ascii=False, indent=1))
        elif args.command == "delta":
            print(json.dumps(write_delta(args.source, args.target, args.out), ensure_ascii=False, indent=1))
        elif args.command == "apply":
            print(json.dumps(apply(args.snapshot, args.delta, args.out), ensure_ascii=False, indent=1))
        elif args.command == "recipe":
            try:
                res = recipe(args.file, args.name, args.params)
            except ValueError as exc:  # o pedido quebrado do kg_query: a mesma mensagem e o mesmo rc
                raise Broken(str(exc)) from None
            text = json.dumps(res, ensure_ascii=False, indent=1) if args.format == "json" else \
                kg_query.brief(dict(res, query=dict(res["query"], cursor=None)))
            kg_query.kg_validate._utf8_stdio()  # no Windows, o pipe sairia em cp1252
            print(text.encode("utf-8", "backslashreplace").decode("utf-8"))
        else:
            text, digest, counts = export(args.file)
            if args.sha256:
                print(json.dumps({"format": SNAPSHOT_FORMAT, "export_sha256": digest, "counts": counts}, indent=1))
            else:
                sys.stdout.flush()
                sys.stdout.buffer.write(text.encode("utf-8"))
                sys.stdout.buffer.flush()
    except Broken as exc:
        print(_("BROKEN INPUT  {error}").format(error=exc), file=sys.stderr)
        return 2
    except Exception as exc:  # o inesperado também sai com rc 2 e mensagem, sem traceback e sem retrato parcial
        print(_("BROKEN INPUT  {error}").format(
            error=_("unexpected {kind}: {error}").format(kind=type(exc).__name__, error=clean(str(exc)))),
            file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
