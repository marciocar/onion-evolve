#!/usr/bin/env python3
"""O índice por palavra dos textos privados que os nós citam (kg-ssot.texts/1): achar uma conversa pelo que se disse.

O texto fica fora do git, num arquivo por conversa, e o grafo só guarda o nó: provenance.source (o caminho, começando
pelo PREFIXO), provenance.sha256 (o arquivo inteiro) e provenance.scheme: text com provenance.locator: line=0, (o arquivo
inteiro) ou line=A,B (um trecho; RFC 5147: conta a partir de 0, e o fim não entra). Sem o scheme, o locator é texto
livre: vale se tiver essa forma, e senão o arquivo entra inteiro. O --texts PREFIXO=PASTA diz onde a pasta está nesta
máquina, e se repete, um por prefixo. O índice é uma cópia, ao lado do grafo: se estragar, apaga-se e monta-se de novo.

Vários nós podem citar o mesmo texto (o da conversa e o de uma frase dela): a linha sai uma vez só, com todos os nós que
a citam, do trecho mais curto ao mais longo. O nó de um texto apagado de propósito (o prazo venceu) fica com status:
unverifiable, o destino do nó sem fonte no contrato: a falta do texto dele se conta em expired e não é problema.

  build   lê os grafos e os textos citados, confere o sha256 de cada um e grava o índice, uma linha do texto por
          entrada. O texto que falta, que mudou ou que não se lê fica fora do índice, com o motivo dito.
  search  acha as linhas que têm todas as palavras pedidas. Antes de responder, confere de novo o sha256 de cada texto:
          o que mudou ou sumiu depois do build não aparece no resultado e é citado como problema.
  verify  compara o índice com os grafos e os textos de agora: o que falta, o que mudou, o que sobrou e o que ainda não
          entrou.

A data de uma linha é a que abre a linha (AAAA-MM-DD, com ou sem colchete); sem ela, a da linha de cima, e por último o
valid_from do nó.

A busca ignora acento e maiúscula, e junta plural e verbo do português cortando sufixos (stem): «reunião» acha
«reuniões» e «comprar» acha «comprei». Entre aspas, a frase tem de aparecer igual, fora acento, maiúscula e pontuação.
O corte é aproximado: junta às vezes palavras diferentes («casa» e «casar»), não junta palavra muito curta («pé» e
«pés») e não conhece sinônimo.

O índice contém o texto das conversas. Ele nasce legível só pelo dono (0600); o build recusa gravá-lo dentro de um
repositório git, e recusa a pasta cujo sistema de arquivos o deixaria mais aberto que os textos. No Windows a permissão
é a da pasta, e não é conferida. Apagar um texto só o tira do arquivo do índice no próximo build, que grava um arquivo
novo no lugar; os blocos antigos do disco não são sobrescritos.

rc: build e verify dão 0 sem problema, 1 com algum; search dá 0 quando acha e 1 quando não acha; 2 é entrada quebrada.
"""
import argparse
import hashlib
import json
import os
import pathlib
import re
import sqlite3
import sys
import unicodedata

sys.dont_write_bytecode = True
if __package__:
    from . import kg_i18n, kg_index, kg_query
else:
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
    import kg_i18n  # noqa: E402
    import kg_index  # noqa: E402
    import kg_query  # noqa: E402
_ = kg_i18n._
Broken = kg_index.Broken

FORMAT = "kg-ssot.texts/1"
SHA256 = re.compile(r"[0-9a-f]{64}")
LINES = re.compile(r"line=(\d*),(\d*)")
DATE = re.compile(r"\[?(\d{4}-\d{2}-\d{2})(?!\d)")
WORD = re.compile(r"[^\W_]+")
EXCERPT = 240

# as palavras que a busca não exige (a frase entre aspas exige todas)
STOPWORDS = frozenset("""a o as os um uma uns umas de do da dos das em no na nos nas por pelo pela para pra pro com sem e
ou que se eu me meu minha meus minhas ao aos""".split())
# os verbos irregulares mais comuns, e dois plurais: a forma, já sem acento, leva à palavra de base
IRREGULAR = {}
for _base, _forms in {
        "ir": "ir vou vai vamos vao fui foi fomos foram ia iam indo ido iria",
        "ser": "ser sou eh somos sao era eram sendo sido seria",
        "fazer": "fazer faco faz fazemos fazem fiz fez fizemos fizeram fazia faziam fazendo feito fara farei faria "
                 "faca facam fizer",
        "ter": "ter tenho tem temos tive teve tivemos tiveram tinha tinham tendo tido tera terei teria tenha tiver",
        "por": "por ponho poe pomos poem pus pos pusemos puseram punha pondo posto porei ponha puser",
        "trazer": "trazer trago traz trazemos trazem trouxe trouxemos trouxeram trazia trazendo trazido trarei traria "
                  "traga trouxer",
        "dizer": "dizer digo diz dizemos dizem disse dissemos disseram dizia dizendo dito direi diria diga disser",
        "ver": "ver vejo ve vemos veem vi viu vimos viram via vendo visto verei veria veja",
        "vir": "vir venho vem viemos vieram vim veio vinha vindo virei viria venha vier",
        "dar": "dar dou da damos dao dei deu demos deram dava dando dado darei daria",
        "poder": "poder posso pode podemos podem pude puderam podia podendo podera poderia possa puder",
        "querer": "querer quero quer queremos querem quis quiseram queria querendo quisera queira quiser",
        "saber": "saber sei sabe sabemos sabem soube souberam sabia sabendo sabido saiba souber",
        "estar": "estar estou esta estamos estao estive esteve estiveram estava estavam estando estado esteja estiver",
        "sair": "sair saio sai saimos saem sais saiu sairam saia saiam saindo saido sairei saira sairia",
        "cair": "cair caio cai caimos caem caiu cairam caia caiam caindo caido caira cairia",
        "ler": "ler leio le lemos leem li leu leram lia liam lendo lido lerei lera leria leia",
        "pedir": "peco peca pecam", "perder": "perco perca", "ouvir": "ouco ouca", "dormir": "durmo durma",
        "pao": "paes", "cao": "caes"}.items():
    for _form in _forms.split():
        IRREGULAR.setdefault(_form, _base)
PLURALS = (("oes", "ao"), ("aes", "ao"), ("ais", "al"), ("eis", "el"), ("ois", "ol"), ("ns", "m"), ("res", "r"),
           ("zes", "z"))
VERB_ENDINGS = sorted("""aria ariam aremos arao arei ara eria eriam eremos erao erei era iria iriam iremos irao irei ira
assemos assem asse essem esse issem isse aramos eramos iramos aram eram iram avamos avam ava iamos iam ia
ando endo indo ado ada ados adas ido ida idos idas amos emos imos aste este iste ar er ir ou ei eu iu am em a e o i
""".split(), key=len, reverse=True)


def fold(text):
    """O texto em minúsculas e sem acento."""
    return "".join(c for c in unicodedata.normalize("NFD", text.lower()) if not unicodedata.combining(c))


def words(text):
    return WORD.findall(fold(text))


def stem(word):
    """A palavra dobrada sem o plural e sem o fim do verbo. Aproximado: serve para comparar, não para mostrar."""
    word = IRREGULAR.get(word, word)
    if len(word) > 4:
        for end, single in PLURALS:
            if word.endswith(end):
                word = word[:-len(end)] + single
                break
        else:
            if word.endswith("s") and not word.endswith("ss"):
                word = word[:-1]
        if word.endswith("il"):  # fáceis dá facel: o singular acompanha
            word = word[:-2] + "el"
    elif len(word) == 4 and word.endswith("s") and not word.endswith("ss"):
        word = word[:-2] + "m" if word.endswith("ns") else word[:-1]
    for end in VERB_ENDINGS:
        if word.endswith(end) and len(word) - len(end) >= 3:
            word = word[:-len(end)]
            break
    # a grafia que muda antes de «e» e «i»: fiquei e ficar, paguei e pagar
    if word.endswith("qu"):
        return word[:-2] + "c"
    return word[:-1] if word.endswith("gu") else word


def parse_texts(specs):
    """[(prefixo, pasta)] dos --texts PREFIXO=PASTA, do prefixo mais longo ao mais curto: o mais longo que casa vale."""
    out = {}
    for spec in specs:
        prefix, sep, folder = spec.partition("=")
        if not sep or not prefix or not folder:
            raise Broken(_("--texts takes PREFIX=FOLDER, not {spec}").format(spec=spec))
        if prefix in out:
            raise Broken(_("--texts gives the prefix {prefix} twice").format(prefix=prefix))
        base = pathlib.Path(folder)
        if not base.is_dir():
            raise Broken(_("the folder of --texts does not exist: {folder}").format(folder=folder))
        out[prefix] = base.resolve()
    return sorted(out.items(), key=lambda kv: (-len(kv[0]), kv[0]))


def place(source, texts):
    """(pasta, caminho dentro dela) do source, pelo prefixo mais longo que casa; None quando nenhum casa."""
    return next(((base, source[len(prefix):]) for prefix, base in texts if source.startswith(prefix)), None)


def read_text(base, rel):
    """(estado, bytes, permissão) do texto rel sob base: ok, missing ou outside (sai da pasta)."""
    try:
        full = (base / rel).resolve()
        if base not in full.parents:
            return "outside", None, None
        if not full.is_file():
            return "missing", None, None
        with open(full, "rb") as fh:
            return "ok", fh.read(), os.fstat(fh.fileno()).st_mode & 0o777
    except (OSError, RuntimeError, ValueError):  # ValueError: o caminho com um byte nulo
        return "unreadable", None, None


def line_range(prov, total):
    """(início, fim) das linhas que o nó cita, a partir de 0 e sem o fim; None quando o scheme não é o text ou o
    locator não é um trecho de linhas que caiba no texto. Sem scheme, o locator fora dessa forma é texto livre."""
    locator, scheme = prov.get("locator"), prov.get("scheme")
    if scheme not in (None, "text", "http://tools.ietf.org/rfc/rfc5147"):
        return None
    m = LINES.fullmatch(locator.strip()) if isinstance(locator, str) else None
    if m is None or not (m.group(1) or m.group(2)):
        return (0, total) if scheme is None else None
    start, end = int(m.group(1) or 0), int(m.group(2) or total)
    return (start, end) if start <= end <= total else None


def split_lines(data):
    """As linhas do texto, com CRLF, LF ou CR como quebra (RFC 5147); None quando não é UTF-8."""
    try:
        text = data.decode("utf-8-sig")
    except UnicodeDecodeError:
        return None
    lines = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
    return lines[:-1] if lines[-1] == "" else lines


def scan(root, texts):
    """O que os grafos citam sob os prefixos, lido agora: (fontes, linhas, lacunas, permissões). As lacunas são o que
    ficou sem ler e por isso falta na resposta: unreadable_graphs, untracked_graphs (o --root de um repositório git só
    lê os rastreados) e unused_prefixes (o prefixo que nenhum nó usa: pode ser erro de digitação). Cada fonte é um nó, com
    file, node, source, sha256, state, start e end (as linhas citadas) e since (o valid_from). As linhas são
    {source: {número a partir de 1: (data, texto)}}, só as que algum nó com state ok cita."""
    try:
        corpus = kg_query.load(root=str(root))
    except ValueError as exc:
        raise Broken(str(exc)) from None
    if not corpus.files and not corpus.unreadable:
        raise Broken(_("no graph was read under {root}; in a git repository, only tracked graphs are read")
                     .format(root=root))
    sources, lines, modes, read = [], {}, [], {}
    for file, nid in corpus.order:
        node = corpus.nodes[(file, nid)]
        prov = node.get("provenance")
        source = prov.get("source") if isinstance(prov, dict) else None
        where = place(source, texts) if isinstance(source, str) else None
        if where is None:
            continue
        sha, since = prov.get("sha256"), node.get("valid_from")
        entry = {"file": file, "node": str(nid), "source": source, "sha256": sha if isinstance(sha, str) else None,
                 "start": None, "end": None, "since": str(since)[:10] if since is not None else None}
        sources.append(entry)
        if source not in read:
            read[source] = read_text(*where)
        state, data, mode = read[source]
        entry["state"] = state
        if state == "missing" and node.get("status") == "unverifiable":
            entry["state"] = "expired"
        elif entry["sha256"] is None or not SHA256.fullmatch(entry["sha256"]):
            entry["state"] = "no-sha256"
        elif data is not None:
            if hashlib.sha256(data).hexdigest() != entry["sha256"]:
                entry["state"] = "changed"
                continue
            found = split_lines(data)
            if found is None:
                entry["state"] = "not-text"
                continue
            span = line_range(prov, len(found))
            if span is None:
                entry["state"] = "bad-locator"
                continue
            entry["start"], entry["end"] = span
            modes.append(mode)
            kept, date = lines.setdefault(source, {}), None
            for n, line in enumerate(found[:span[1]]):
                m = DATE.match(line)
                date = m.group(1) if m else date
                if n >= span[0] and line.strip():
                    kept[n + 1] = (date, line)
    others = kg_query._git(str(root), "ls-files", "-z", "--others", "--", "*.kg.yaml", "*.kg.json")
    used = {prefix for s in sources for prefix, _base in [next(p for p in texts if s["source"].startswith(p[0]))]}
    gaps = {"unreadable_graphs": [u["file"] for u in corpus.unreadable],
            "untracked_graphs": sorted(n for n in others.stdout.decode("utf-8", "replace").split("\0") if n)
            if others.returncode == 0 else [],
            "unused_prefixes": sorted(prefix for prefix, _base in texts if prefix not in used)}
    return sources, lines, gaps, modes


QUIET = ("ok", "expired")  # o que não é problema


def problem(entry, state=None):
    return {"state": state or entry["state"], "file": entry["file"], "node": entry["node"], "source": entry["source"]}


def in_git(folder):
    """A pasta mais próxima, para cima, que é um repositório git (ou uma worktree); None se não há."""
    folder = folder.resolve()
    return next((p for p in (folder, *folder.parents) if (p / ".git").exists()
                 or all((p / n).exists() for n in ("HEAD", "objects", "refs"))), None)  # o segundo é o repositório --bare


def is_index(path):
    try:
        open_index(path).close()
    except Broken:
        return False
    return True


def open_index(path):
    """O índice aberto só para leitura, conferido pelo formato."""
    p = pathlib.Path(path)
    if not p.is_file():
        raise Broken(_("{file} is not a file").format(file=path))
    try:
        conn = sqlite3.connect(p.resolve().as_uri() + "?mode=ro", uri=True)
        try:
            row = conn.execute("SELECT value FROM meta WHERE key = 'format'").fetchone()
        except sqlite3.DatabaseError:
            conn.close()
            row = None
    except sqlite3.OperationalError as exc:
        raise Broken(_("{file} does not open: {error}").format(file=path, error=exc)) from None
    if row is None or row[0] != FORMAT:
        conn.close()
        raise Broken(_("{file} is not a {format} index").format(file=path, format=FORMAT))
    conn.execute("PRAGMA temp_store = MEMORY")  # senão a ordenação de muitas linhas grava o texto numa pasta temporária
    return conn


def build(root, texts, out):
    """Monta o índice em out e devolve o relatório. O arquivo nasce ao lado, só do dono, e só toma o lugar do antigo no
    fim."""
    kg_index.require_sqlite()
    texts = parse_texts(texts)
    out = pathlib.Path(out)
    if not out.parent.is_dir():
        raise Broken(_("the folder of --out does not exist: {folder}").format(folder=out.parent))
    repo = in_git(out.parent)
    if repo is not None:
        raise Broken(_("--out is inside the git repository {repo}, and the index holds private text; choose a folder "
                       "outside git").format(repo=repo))
    if out.is_symlink() or (out.exists() and not is_index(out)):
        raise Broken(_("--out exists and is not a {format} index: {out}").format(format=FORMAT, out=out))
    sources, lines, gaps, modes = scan(root, texts)
    for p in kg_index.stale_temps(out):
        p.unlink()
    tmp = out.with_name(f".{out.name}.{os.getpid()}.tmp")
    try:
        os.close(os.open(tmp, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600))
        if os.name != "nt":
            allowed = 0o077
            for mode in modes:
                allowed &= mode
            got = tmp.stat().st_mode & 0o077
            if got & ~allowed:
                raise Broken(_("the folder {folder} would leave the index open to other users ({mode:o}), more than the "
                               "texts; choose another folder").format(folder=out.parent, mode=got))
        write(tmp, sources, lines, {"format": FORMAT, "root": str(pathlib.Path(root).resolve()),
                                    "texts": json.dumps([[p, str(b)] for p, b in texts]), "gaps": json.dumps(gaps)})
        os.replace(tmp, out)
    except BaseException:
        if tmp.exists():
            tmp.unlink()
        raise
    bad = [problem(s) for s in sources if s["state"] not in QUIET]
    expired = sum(s["state"] == "expired" for s in sources)
    return {"format": FORMAT, "nodes": len(sources), "indexed": len(sources) - len(bad) - expired, "expired": expired,
            "files": len({s["source"] for s in sources if s["state"] == "ok"}),
            "lines": sum(len(kept) for kept in lines.values()), "bytes": out.stat().st_size, "problems": bad, **gaps}


# as colunas de cada fonte, na ordem da tabela
SOURCE = ("file", "node", "source", "sha256", "state", "start", "end", "since")


def write(path, sources, lines, meta):
    clean = kg_index.clean
    conn = sqlite3.connect(path)
    try:
        # sem diário e sem arquivo temporário: nenhuma outra cópia do texto toca o disco
        conn.execute("PRAGMA journal_mode = OFF")
        conn.execute("PRAGMA temp_store = MEMORY")
        conn.executescript("""
            CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
            CREATE TABLE sources (id INTEGER PRIMARY KEY, file TEXT NOT NULL, node TEXT NOT NULL, source TEXT NOT NULL,
                                  sha256 TEXT, state TEXT NOT NULL, "start" INTEGER, "end" INTEGER, since TEXT);
            CREATE TABLE lines (id INTEGER PRIMARY KEY, source TEXT NOT NULL, line INTEGER NOT NULL, date TEXT,
                                text TEXT NOT NULL);
            CREATE VIRTUAL TABLE stems USING fts5(words, content='', tokenize='unicode61 remove_diacritics 2');
        """)
        conn.executemany("INSERT INTO meta VALUES (?, ?)", [(k, clean(v)) for k, v in sorted(meta.items())])
        conn.executemany("INSERT INTO sources VALUES (NULL, ?, ?, ?, ?, ?, ?, ?, ?)",
                         [tuple(clean(s[k]) for k in SOURCE) for s in sources])
        rowid = 0
        for source, kept in lines.items():
            for number, (date, text) in sorted(kept.items()):
                rowid += 1
                conn.execute("INSERT INTO lines VALUES (?, ?, ?, ?, ?)", (rowid, clean(source), number, date, clean(text)))
                conn.execute("INSERT INTO stems (rowid, words) VALUES (?, ?)",
                             (rowid, " ".join(stem(w) for w in words(text))))
        conn.commit()
    finally:
        conn.close()


def stored(conn):
    """As fontes gravadas no índice, na ordem do build."""
    return [dict(zip(SOURCE, r))
            for r in conn.execute('SELECT file, node, source, sha256, state, "start", "end", since FROM sources ORDER BY id')]


GAPS = ("unreadable_graphs", "untracked_graphs", "unused_prefixes")


def meta_of(conn):
    """O meta do índice, com texts como o parse_texts o devolve."""
    try:
        meta = dict(conn.execute("SELECT key, value FROM meta"))
        gaps = json.loads(meta["gaps"])
        return {"root": meta["root"], "gaps": {k: list(gaps[k]) for k in GAPS},
                "texts": [(p, pathlib.Path(b)) for p, b in json.loads(meta["texts"])]}
    except (KeyError, TypeError, ValueError):
        raise Broken(_("the index is damaged; run build")) from None


def recheck(conn):
    """({source: [as fontes dele que seguem iguais]}, problemas): cada texto, conferido agora contra o sha256 do nó."""
    texts, good, bad, read = meta_of(conn)["texts"], {}, [], {}
    for s in stored(conn):
        if s["state"] in ("no-sha256", "bad-locator", "not-text", "outside"):
            bad.append(problem(s))
            continue
        if s["source"] not in read:
            state, data, _mode = read_text(*place(s["source"], texts))
            read[s["source"]] = (state, hashlib.sha256(data).hexdigest() if data is not None else None)
        state, sha = read[s["source"]]
        if state == "missing" and s["state"] == "expired":
            continue
        if state == "ok" and sha != s["sha256"]:
            state = "changed"
        if state == "ok" and s["state"] != "ok":
            state = "not-indexed"  # faltava ou estava diferente no build, e agora confere: falta remontar
        if state == "ok":
            good.setdefault(s["source"], []).append(s)
        else:
            bad.append(problem(s, state))
    return good, bad


def parse_query(text):
    """(termos, frases): as palavras soltas que a busca exige e as frases entre aspas, tudo já dobrado."""
    phrases, loose = [], []
    for i, part in enumerate(text.replace("“", '"').replace("”", '"').split('"')):
        found = words(part)
        if i % 2:
            phrases += [found] if found else []
        else:
            loose += found
    kept = [w for w in loose if w not in STOPWORDS]
    if not kept and not phrases:
        kept = loose
    return kept, phrases


def has_phrase(text, phrase):
    found, size = words(text), len(phrase)
    return any(found[i:i + size] == phrase for i in range(len(found) - size + 1))


def excerpt(text, wanted):
    """O texto da linha, cortado em volta da primeira palavra achada quando passa de EXCERPT caracteres."""
    text = "".join(c if c.isprintable() else " " for c in text).strip()
    if len(text) <= EXCERPT:
        return text
    at = next((m.start() for m in re.finditer(r"[^\W_]+", text) if any(stem(w) in wanted for w in words(m.group()))), 0)
    start = max(0, min(at - EXCERPT // 3, len(text) - EXCERPT))
    end = start + EXCERPT
    return ("…" if start else "") + text[start:end] + ("…" if end < len(text) else "")


def search(path, query, limit=10):
    """As linhas com todas as palavras (e as frases) pedidas, da mais à menos relevante."""
    if limit < 1:
        raise Broken(_("--limit takes a number from 1 up"))
    terms, phrases = parse_query(query)
    if not terms and not phrases:
        raise Broken(_("the query has no word to look for"))
    stems = [stem(w) for w in terms]
    asked = [f'"{s}"' for s in stems] + ['"%s"' % " ".join(stem(w) for w in p) for p in phrases]
    conn = open_index(path)
    try:
        gaps = meta_of(conn)["gaps"]
        good, bad = recheck(conn)
        found, total = [], 0
        wanted = set(stems) | {stem(w) for p in phrases for w in p}
        for source, number, date, text in conn.execute(
                "SELECT l.source, l.line, l.date, l.text FROM stems JOIN lines l ON l.id = stems.rowid "
                "WHERE stems MATCH ? ORDER BY bm25(stems), l.id", (" ".join(asked),)):
            citing = [s for s in good.get(source, ()) if s["start"] < number <= s["end"]]
            if not citing or not all(has_phrase(text, p) for p in phrases):
                continue
            total += 1
            if len(found) < limit:
                citing.sort(key=lambda s: s["end"] - s["start"])
                found.append({"nodes": [{"file": s["file"], "node": s["node"]} for s in citing], "source": source,
                              "line": number, "date": date or next((s["since"] for s in citing if s["since"]), None),
                              "text": excerpt(text, wanted)})
    except sqlite3.DatabaseError as exc:
        raise Broken(_("{file} does not read: {error}").format(file=path, error=exc)) from None
    finally:
        conn.close()
    return {"format": FORMAT, "query": query, "total": total, "results": found, "problems": bad, **gaps}


def verify(path, root=None, texts=None):
    """O índice contra os grafos e os textos de agora."""
    conn = open_index(path)
    try:
        if conn.execute("PRAGMA quick_check(1)").fetchone()[0] != "ok":
            raise Broken(_("the index is damaged; run build"))
        meta, before = meta_of(conn), stored(conn)
    except sqlite3.DatabaseError as exc:
        raise Broken(_("{file} does not read: {error}").format(file=path, error=exc)) from None
    finally:
        conn.close()
    texts = parse_texts(texts if texts else [f"{p}={b}" for p, b in meta["texts"]])
    now, _lines, gaps, _modes = scan(root if root is not None else meta["root"], texts)
    clean = kg_index.clean
    old = {(s["file"], s["node"]): s for s in before}
    bad, seen = [], set()
    for s in now:
        key = (clean(s["file"]), clean(s["node"]))
        seen.add(key)
        if s["state"] not in QUIET:
            bad.append(problem(s))
            continue
        was = old.get(key)
        if s["state"] == "expired":
            if was is not None and was["state"] == "ok":  # o texto venceu, e o índice ainda o guarda
                bad.append(problem(s, "leftover-text"))
        elif was is None or was["state"] != "ok":
            bad.append(problem(s, "not-indexed"))
        elif any(was[k] != clean(s[k]) for k in SOURCE):
            bad.append(problem(s, "outdated"))
    bad += [problem(s, "leftover") for key, s in old.items() if key not in seen]
    cited = {(place(s["source"], texts)[0] / place(s["source"], texts)[1]).resolve() for s in now}
    index = pathlib.Path(path).resolve()
    uncited = sorted({prefix + p.relative_to(base).as_posix() for prefix, base in texts for p in base.rglob("*")
                      if p.is_file() and p.resolve() not in cited | {index}})
    return {"format": FORMAT, "nodes": len(now), "problems": bad, **gaps, "uncited": uncited,
            "moved": sorted(p for p, b in texts if dict(meta["texts"]).get(p) != b)}


def state_text(state):
    return {"missing": _("the text is missing"), "changed": _("the text changed and no longer matches the sha256"),
            "unreadable": _("the text does not read"),
            "outside": _("the source leaves the folder of --texts; does the prefix lack a final slash?"),
            "no-sha256": _("the node has no valid sha256"), "not-text": _("the text is not UTF-8"),
            "bad-locator": _("the locator is not a line range of the text"),
            "not-indexed": _("not in the index; run build"), "outdated": _("the index has an older version; run build"),
            "leftover-text": _("the text was deleted, and the index still has it; run build"),
            "leftover": _("in the index, and no node cites it now; run build")}[state]


def say_problems(report):
    for p in report["problems"]:
        print(_("⚠ {source}: {why} ({file}#{node})").format(source=p["source"], why=state_text(p["state"]),
                                                            file=p["file"], node=p["node"]), file=sys.stderr)
    for prefix in report["unused_prefixes"]:
        print(_("⚠ no node cites a source that starts with {prefix}; check --texts").format(prefix=prefix), file=sys.stderr)
    lost = report["untracked_graphs"]  # sem mandar versionar: o grafo pode estar fora do git de propósito
    if lost:
        print(_("⚠ {n} graph(s) that git does not track were not read: {names}")
              .format(n=len(lost), names=", ".join(lost[:3]) + (", …" if len(lost) > 3 else "")), file=sys.stderr)
    for prefix in report.get("moved", ()):
        print(_("⚠ {prefix}: the index still reads the old folder; run build with the new one").format(prefix=prefix),
              file=sys.stderr)
    for name in report["unreadable_graphs"]:
        print(_("⚠ {file}: the graph does not read, and its texts are not in the index").format(file=name),
              file=sys.stderr)


def main(argv=None):
    ap = argparse.ArgumentParser(description=_("The word index of the private texts that the nodes cite "
                                               "(kg-ssot.texts/1)."))
    sub = ap.add_subparsers(dest="command", required=True)
    b = sub.add_parser("build", help=_("build the index of the texts that the graphs cite"))
    b.add_argument("--root", required=True, metavar=_("FOLDER"), help=_("the graphs, read as kg_query --root reads them"))
    b.add_argument("--texts", required=True, action="append", metavar=_("PREFIX=FOLDER"),
                   help=_("where the sources that start with PREFIX are on this machine; repeat it for each prefix"))
    b.add_argument("--out", required=True, metavar=_("FILE"), help=_("the index file to write, outside git"))
    s = sub.add_parser("search", help=_("find the lines that have every word asked for"))
    s.add_argument("index", metavar=_("FILE"), help=_("the index to read"))
    s.add_argument("query", nargs="+", metavar=_("WORD"), help=_("the words; a phrase in double quotes must appear as is"))
    s.add_argument("--limit", type=int, default=10, metavar="N", help=_("how many lines to show (10 by default)"))
    v = sub.add_parser("verify", help=_("compare the index with the graphs and the texts as they are now"))
    v.add_argument("index", metavar=_("FILE"), help=_("the index to read"))
    v.add_argument("--root", metavar=_("FOLDER"), help=_("the graphs, when they moved since the build"))
    v.add_argument("--texts", action="append", metavar=_("PREFIX=FOLDER"), help=_("the texts, when they moved since the build"))
    for p in (b, s, v):
        p.add_argument("--json", action="store_true", help=_("print the whole result as JSON"))
    args = ap.parse_args(argv)
    kg_query.kg_validate._utf8_stdio()
    try:
        if args.command == "build":
            res = build(args.root, args.texts, args.out)
            line = _("{indexed} of {nodes} citation(s) indexed: {files} text(s), {lines} line(s)").format(**res)
            if res["expired"]:
                line += "\n" + _("{n} text(s) deleted on purpose (status: unverifiable)").format(n=res["expired"])
            rc = 1 if res["problems"] or res["unreadable_graphs"] else 0
        elif args.command == "search":
            res = search(args.index, " ".join(args.query), args.limit)
            line = "\n".join([f"{r['date'] or '-'}  {r['nodes'][0]['file']}#{r['nodes'][0]['node']}  {r['source']}:{r['line']}  {r['text']}"
                              for r in res["results"]]
                             + [_("{shown} of {total} line(s)").format(shown=len(res["results"]), total=res["total"])])
            rc = 0 if res["results"] else 1
        else:
            res = verify(args.index, args.root, args.texts)
            line = "\n".join([_("· {source}: no node cites it").format(source=u) for u in res["uncited"]]
                             + [_("{nodes} citation(s) checked, {bad} problem(s)").format(nodes=res["nodes"],
                                                                                    bad=len(res["problems"]))])
            rc = 1 if res["problems"] or res["unreadable_graphs"] or res["moved"] else 0
    except (Broken, OSError, sqlite3.Error) as exc:
        print(_("BROKEN INPUT  {error}").format(error=kg_index.clean(str(exc))), file=sys.stderr)
        if args.command == "build" and is_index(args.out):
            print(_("⚠ {out} was not touched and still holds the old texts; if they were deleted, delete it too")
                  .format(out=args.out), file=sys.stderr)
        return 2
    text = json.dumps(res, ensure_ascii=False, indent=1) if args.json else line
    print(text.encode("utf-8", "backslashreplace").decode("utf-8"))
    if not args.json:
        say_problems(res)
    return rc


if __name__ == "__main__":
    sys.exit(main())
