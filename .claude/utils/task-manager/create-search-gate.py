#!/usr/bin/env python3
"""create-search-gate.py — portão «buscar antes de abrir card» do `tm.sh item.create` (SAC-1233).

Por que existe: palavra do maestro em 2026-12-14, «antes de abrir um card deveria ver que já tem nos cards e backlog,
por isso temos os grafos e os cards ligados nos grafos», e «não pode ficar só na memoria». Medido no mesmo dia: nada
buscava antes do item.create (grep por dedup/duplic no tm.sh, nos adapters e nos hooks: zero), e SAC-1229..1231
nasceram sem ligar os relacionados que existiam.

Onde mora e por quê: no dispatcher `tm.sh`, que todo `item.create` atravessa, de todo chamador (sessão, script,
comando) e de todo provedor com executável. Um hook PreToolUse só veria o Bash do modelo.

Contrato (o tm.sh chama `create-search-gate.py <provider> <py|sh> <executável> <args do item.create>`):
  · sem --related e sem --no-match: busca com os termos do título no task manager (o `search.query` do próprio
    executável, um termo por chamada, com placar), nos grafos (`kg-corpus-grep.sh --json`) e nos nós de card (card-node.py). Grava o RECIBO da busca
    e sai rc 1 SEMPRE: com candidatos, lista id, estado e título; sem candidatos, pede o --no-match com os termos;
  · --no-match "<termos>": sem recibo fresco deste título, busca agora e, se achar candidato, sai rc 1 (você ainda
    não o viu). Com recibo (a busca já foi mostrada), cria e grava no corpo «Busca antes de abrir: <termos>» e os
    candidatos vistos e descartados;
  · --related <ids>: cria e grava no corpo «Relacionados (busca antes de abrir): <ids>»;
  · --node <arquivo.kg.yaml#ID> (SAC-1244): o nó que gerou o card. O card sai com nó próprio no grafo, com aresta para
    ele e para os --related (card-node.py); nó que não existe ou armazém que não abre sai rc 1, nada criado;
  · busca que falha (rede, timeout, rc do executável ou do grep) é LACUNA declarada no stderr, nunca zero: FALHA
    FECHADA, rc 2, nada criado. Criar card não é urgente a ponto de criar às cegas, e com a rede fora o item.create
    do provedor remoto também falharia;
  · executável sem `search.query`: só os grafos, e a lacuna vai no stderr e no corpo. Repo sem grafo versionado ou
    instalação sem o kg-corpus-grep: idem, lacuna declarada que não bloqueia.
  · --origin pedido|achado|ideia|subtarefa (SAC-1295): OBRIGATÓRIA, antes de qualquer busca. Ausente sai rc 1 com o
    JSON do portão («gate»: «create-origin»); valor fora da lista ou repetida, rc 2. Vai no corpo como «Origem: <x>»;
  · FREIO DE ENTRADA (SAC-1295): card de dono [core] (título começa por «[core»), sem --parent, no Backlog (--state/
    --status ausente ou «Backlog»), origem achado ou ideia e prioridade baixa (ausente, 0, 3 ou 4) só abre com o saldo
    de 7 dias ≤ 0 (backlog-balance.py, cache de 1 h). Saldo positivo sai rc 1 («gate»: «create-brake») salvo
    `--replaces <id>` (gravado no corpo), prioridade 1/2 ou `--security "<razão>"`: quem abre declara que o card é de
    segurança, e a razão vai no corpo dele e no registro local (depois que ele nasce). A recusa diz essa saída. Saldo que não se mede é LACUNA rc 2, nada criado (como a
    busca); executável sem `item.list` não mede e a lacuna vai no stderr, sem frear. Cada recusa vira uma linha no
    registro local de recusas (backlog-balance.py);
  · --priority que não é 0 a 4 nem none|urgent|high|normal|medium|low sai rc 2, nada criado: lida como baixa, freava urgente;
  · A CHAVE ops/backlog-brake-owners.txt (core-only) com `all` (SAC-1655) liga a regra larga, e só no repo que a tem: o
    arquivo não viaja para adotante nem porta. Ausente, tudo fica como na linha acima e o --replaces só vai no corpo;
    ilegível ou com outro valor, o card no alcance sai rc 2 com LACUNA. Com `all`:
    (a) o freio vale para card de qualquer dono e sem prefixo;
    (b) título ou corpo com termo de segurança (SECURITY) passa, dito no stderr. A lista ajuda e deixa escapar; quem
        decide é a declaração (--security aqui, --replaced-read na troca);
    (c) o --replaces confere ANTES de criar, com o card trocado travado nesta máquina até o fim do comando. Recusa (rc 1,
        «gate»: «create-replaces», e a recusa entra no registro) card fechado, em andamento, de prioridade 1 ou 2, de
        segurança (termo no título ou no corpo), com subtarefa aberta em qualquer nível, ou que seja PEDIDO: origem
        pedido, ou o maestro citado no título, no corpo ou num comentário; segurança e pedido valem no card e em
        qualquer mãe dele. O que passa ainda exige SEMPRE `--replaced-read "<razão>"`, que declara que ele foi lido
        inteiro e não é pedido nem segurança; ela não vence nenhuma das outras recusas. Depois de travar, relê. Leitura que falha ou vem cortada: rc 2. Outro dono: aviso no stderr;
    (d) DEPOIS que o novo nasceu, relê o trocado, comenta nele o motivo (com a razão, se veio) e o passa a Canceled.
        Fechamento que falha: rc 4, o card novo FICA (não repita a criação) e o JSON traz «replaced»;
Fora (declarado): `hierarchy.subtask_create`, porque a mãe já é a relação; provedor `none` e provedor sem
executável, porque o tm.sh sai rc 2 antes (nada é criado); busca semântica (embeddings): a busca é por termo.
Saída: JSON em stdout (o do provedor quando cria; o do portão quando recusa) · prosa pt-BR em stderr.
"""
import fcntl
import hashlib
import importlib.util
import json
import os
import re
import subprocess
import sys
import time
import unicodedata

HERE = os.path.dirname(os.path.abspath(__file__))
KG_GREP = os.path.normpath(os.path.join(HERE, "..", "..", "validation", "kg-corpus-grep.sh"))
KG_FIXTURE_PATHS = os.path.normpath(os.path.join(HERE, "..", "..", "validation", "kg-fixture-paths.sh"))
QUOTA_FALLBACK = os.path.join(HERE, "quota-fallback.py")
BACKLOG_BALANCE = os.path.join(HERE, "backlog-balance.py")
ORIGINS = ("pedido", "achado", "ideia", "subtarefa")
BRAKE_ORIGINS = ("achado", "ideia")
BRAKE_MAX_AGE_S = 3600
# Termo de segurança no título ou no corpo, palavra inteira, sem acento. Lista larga de propósito: título comum que case («token» de
# design) só deixa de ser freado, e card de segurança que escape seria segurado ou cancelado, que é o erro caro.
# Nenhuma lista pega tudo: por isso o --security e o --replaced-read obrigatório.
SECURITY = re.compile(
    r"(?<![a-z0-9])(?:segurancas?|insegur[oa]s?|security|insecure|vulnerabilidades?|vulneravel|vulneraveis|"
    r"vulnerabilit(?:y|ies)|vulnerable|cve|vaza|vazou|vazar|vazad[oa]s?|vazamentos?|vazando|leak(?:s|ed|ing)?|"
    r"expost[oa]s?|exposed|exposure|exposicao|segredos?|secrets?|credencia(?:l|is)|credentials?|senhas?|passwords?|"
    r"tokens?|chaves? (?:privadas?|secretas?|mestras?|(?:de|da) api|ssh|gpg)|(?:api|private|secret)[ _-]?keys?|"
    r"inje(?:cao|coes|tar)|injections?|xss|csrf|ssrf|rce|invasao|invasoes|"
    r"exp(?:oe|oem|or|ondo)|exposes?|exposing|bypass[a-z]*|privilegios?|privileges?|backdoors?|malwares?|exploits?|traversal|"
    r"sqli|execucao remota|remote code execution|sem autenticacao|unauthenticated|brechas?)(?![a-z0-9])")
MAESTRO = re.compile(r"(?<![a-z0-9])maestros?(?![a-z0-9])")
MIN_READ_REASON = 8    # letras: a razão do --replaced-read e do --security diz algo
MAX_LINEAGE = 10       # mães acima e níveis de subtarefa abaixo
REPLACE_LOCK_WAIT_S = 120
REPLACE_VERBS = ("item.read", "comment.add", "status.transition")
REPLACEABLE_STATES = {"triage", "backlog", "unstarted", "open"}   # aberto e parado; o que não se conhece não se fecha
CLOSED_STATES = {"completed", "canceled", "done", "closed"}
RC_NOT_CLOSED = 4      # o card novo existe e o trocado não fechou: nem 1 nem 2, que dizem «nada criado»
REPLACED = None        # o id do card a fechar depois que o novo nascer; só com a chave ligada
READ_REASON = None     # a razão do --replaced-read
SECURITY_REASON = None  # a razão do --security
UNREAD = ("falta a declaração de quem o leu: leia o card inteiro, com os comentários, e confira que ele não é de segurança nem "
          'pedido do maestro ou do adotante; se não for, repita com --replaced-read "<razão>"')
REPLACE_LOCK = None    # o arquivo travado: fica aberto até o processo acabar
PRIO_NAMES = {"none": 0, "urgent": 1, "high": 2, "normal": 3, "medium": 3, "low": 4}
ORIGIN_FOOTER = None   # «Origem: <x>» (e «Substitui: <id>»), posto no corpo por create(), depois das outras linhas
CORE_OWNER = re.compile(r"^\s*\[\s*core\b", re.I)
CARD_NODE = os.path.join(HERE, "card-node.py")
TERM_LIMIT = 25
RECEIPT_TTL_S = 24 * 3600
CALL_TIMEOUT_S = 30
MAX_TERMS = 5
MAX_SHOW = 8
STOP = set("""
a o os as um uma uns umas de do da dos das no na nos nas em ao aos à às por para pra com sem que se e ou mas
não nao é ser foi como quando onde mais menos já ja até ate entre sobre depois antes isso este esta esse essa
the and for with from into this that when then not are was have has its card cards core
""".split())
ID_OK = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_#./:-]*$")


def fold(s):
    return "".join(c for c in unicodedata.normalize("NFKD", (s or "").lower()) if not unicodedata.combining(c))


def terms_of(title):
    t = re.sub(r"^\s*(\[[^\]]*\]\s*)+", "", title or "")
    words = re.findall(r"[0-9A-Za-zÀ-ÿ][0-9A-Za-zÀ-ÿ._-]*", t)
    seen, out = set(), []
    for w in words:
        w = w.strip("._-")
        f = fold(w)
        if len(f) < 4 or f in STOP or f in seen:
            continue
        seen.add(f)
        out.append(w.lower())
    # os mais longos discriminam mais; a ordem original desempata
    out = sorted(out, key=lambda w: -len(w))[:MAX_TERMS]
    return out


def need_hits(n):
    # medido em 2026-12-14 contra os casos do reforço: com 3 de 5 o SAC-818 (pr-ready, pronto) sumia do SAC-1230;
    # com 2 de 5 aparece. Relacionado que não divide termo do título (SAC-767 para o SAC-1231) a busca por termo
    # não acha: lacuna declarada (não é semântica).
    return 1 if n <= 2 else 2


def score(text, terms):
    # início de palavra, não substring: «abrir» não casa «reabrir»; «grafo» casa «grafos»
    f = fold(text)
    return sum(1 for t in terms if re.search(r"(?<![0-9a-z])" + re.escape(fold(t)), f))


def die(msg, rc):
    print(f"tm (busca antes de abrir): {msg}", file=sys.stderr)
    sys.exit(rc)


def run_exe(kind, exe, args):
    cmd = (["python3", "-I", "-B", exe] if kind == "py" else ["bash", exe]) + args
    return subprocess.run(cmd, capture_output=True, text=True, timeout=CALL_TIMEOUT_S)


def tm_capabilities(kind, exe):
    try:
        r = run_exe(kind, exe, ["--capabilities"])
    except subprocess.TimeoutExpired:
        return None
    if r.returncode != 0:
        return None
    return set(r.stdout.split())


def norm_hit(h):
    if "identifier" in h:
        st = h.get("state") or {}
        return {"id": h.get("identifier"), "state": st.get("name") if isinstance(st, dict) else st, "title": h.get("title", "")}
    st = h.get("status")
    if isinstance(st, dict):
        st = st.get("status") or st.get("name")
    return {"id": h.get("custom_id") or h.get("id"), "state": st, "title": h.get("name", "")}


def search_local(provider, kind, exe, terms):
    """Cards gravados no kg local à espera do sync (SAC-1294): o provedor ainda não os conhece, e sem esta busca o
    mesmo card nasceria duas vezes enquanto durasse o teto."""
    if provider != "linear" or not os.path.isfile(QUOTA_FALLBACK):
        return []
    r = subprocess.run(["python3", "-I", "-B", QUOTA_FALLBACK, provider, kind, exe, "local.pending"],
                       capture_output=True, text=True, timeout=CALL_TIMEOUT_S)
    if r.returncode != 0:
        raise RuntimeError(f"a lista dos cards locais pendentes saiu rc {r.returncode}: {r.stderr.strip()[:200]}")
    out = []
    for h in json.loads(r.stdout)["issues"]:
        n = norm_hit(h)
        n["hits"] = score(n["title"], terms)
        if n["hits"] >= need_hits(len(terms)):
            out.append(n)
    return out


def search_tm(kind, exe, terms, gaps):
    caps = tm_capabilities(kind, exe)
    if caps is None:
        raise RuntimeError("o executável não respondeu ao --capabilities")
    if "search.query" not in caps:
        gaps.append("task manager: o executável não tem search.query; só os grafos foram buscados")
        return []
    found = {}
    for t in terms:
        try:
            r = run_exe(kind, exe, ["search.query", t, "--limit", str(TERM_LIMIT)])
        except subprocess.TimeoutExpired:
            raise RuntimeError(f"search.query «{t}» passou de {CALL_TIMEOUT_S}s")
        if r.returncode != 0:
            raise RuntimeError(f"search.query «{t}» saiu rc {r.returncode}: {r.stderr.strip()[:200]}")
        try:
            data = json.loads(r.stdout)
        except ValueError:
            raise RuntimeError(f"search.query «{t}» não devolveu JSON")
        if not isinstance(data, dict):
            raise RuntimeError(f"search.query «{t}» devolveu JSON que não é objeto")
        rows = data.get("issues") or data.get("tasks") or []
        if data.get("truncated"):
            if len(rows) < TERM_LIMIT:
                # cortou ANTES de encher o --limit: o executável parou no teto de páginas (o clickup.py no
                # SEARCH_MAX_PAGES) e o duplicado pode estar depois do corte. Busca incompleta, nunca «zero».
                raise RuntimeError(f"search.query «{t}» veio cortada (truncated) antes do --limit: o executável "
                                   "parou no teto de páginas")
            # encheu o --limit que nós pedimos: o termo é comum, e os primeiros TERM_LIMIT são a amostra (o mesmo
            # teto que o Linear aplica calado). Lacuna declarada, não bloqueio: recusar aqui fecharia o --no-match.
            gaps.append(f"task manager: o termo «{t}» passou de {TERM_LIMIT} resultados; só os {TERM_LIMIT} "
                        "primeiros foram vistos")
        for h in rows:
            n = norm_hit(h)
            if n["id"]:
                found[n["id"]] = n
    need = need_hits(len(terms))
    out = []
    for n in found.values():
        n["hits"] = score(n["title"], terms)
        if n["hits"] >= need:
            out.append(n)
    return sorted(out, key=lambda n: -n["hits"])


def search_graphs(terms, gaps):
    if not os.path.isfile(KG_GREP):
        gaps.append("grafos: esta instalação não tem o kg-corpus-grep.sh; os grafos não foram buscados")
        return []
    if os.environ.get("ONION_KG_CORPUS_FILES"):   # a lista explícita do kg-corpus-grep dispensa o git
        return _grep_graphs(terms)
    root = os.environ.get("ONION_KG_CORPUS_ROOT") or "."   # a mesma raiz que o kg-corpus-grep usa
    inside = subprocess.run(["git", "-C", root, "rev-parse", "--is-inside-work-tree"], capture_output=True, text=True,
                            timeout=CALL_TIMEOUT_S)
    if inside.returncode != 0:
        gaps.append("grafos: o diretório de trabalho não é repo git; os grafos não foram buscados")
        return []
    # da RAIZ do repo, como o kg-corpus-grep: o ls-files do cwd não vê o grafo de uma pasta acima (rodar de src/
    # dava «o repo não tem .kg.yaml», falso, e o --no-match criava sem ninguém ter visto o nó)
    top = subprocess.run(["git", "-C", root, "rev-parse", "--show-toplevel"], capture_output=True, text=True,
                         timeout=CALL_TIMEOUT_S)
    if top.returncode != 0 or not top.stdout.strip():
        raise RuntimeError(f"git rev-parse --show-toplevel saiu rc {top.returncode}")
    ls = subprocess.run(["git", "-C", top.stdout.strip(), "ls-files", "*.kg.yaml"], capture_output=True, text=True,
                        timeout=CALL_TIMEOUT_S)
    if ls.returncode != 0:
        raise RuntimeError(f"git ls-files saiu rc {ls.returncode}")
    # o MESMO filtro do kg-corpus-grep (vendor, fixtures, material didático): sem ele, repo cujo único .kg.yaml é do
    # vendor ou de fixture passava daqui, o kg-corpus-grep saía rc 2 (corpus vazio) e todo create virava LACUNA
    if not os.path.isfile(KG_FIXTURE_PATHS):
        raise RuntimeError("falta o kg-fixture-paths.sh, o filtro que o kg-corpus-grep usa")
    kept = subprocess.run(["bash", KG_FIXTURE_PATHS, "--filter-knowledge"], input=ls.stdout, capture_output=True,
                          text=True, timeout=CALL_TIMEOUT_S)
    if kept.returncode != 0:
        raise RuntimeError(f"kg-fixture-paths.sh saiu rc {kept.returncode}")
    if not kept.stdout.strip():
        gaps.append("grafos: o repo não tem .kg.yaml de conhecimento versionado (só vendor, fixture ou material); "
                    "os grafos não foram buscados")
        return []
    return _grep_graphs(terms)


def _grep_graphs(terms):
    try:
        r = subprocess.run(["bash", KG_GREP, *terms, "--json"], capture_output=True, text=True, timeout=CALL_TIMEOUT_S)
    except subprocess.TimeoutExpired:
        raise RuntimeError(f"kg-corpus-grep passou de {CALL_TIMEOUT_S}s")
    if r.returncode != 0:
        raise RuntimeError(f"kg-corpus-grep saiu rc {r.returncode}: {r.stderr.strip()[:200]}")
    try:
        data = json.loads(r.stdout)
        hits = data.get("hits") or []
        read = int(data.get("graphs") or 0)
    except (ValueError, AttributeError, TypeError):
        raise RuntimeError("kg-corpus-grep não devolveu o JSON esperado")
    if read == 0:
        # só chegamos aqui com grafo listado: lido zero (arquivo da lista ausente, ilegível) é busca que não houve,
        # e o kg-corpus-grep devolve isso com rc 0 e hits vazio
        raise RuntimeError("kg-corpus-grep não leu nenhum grafo do corpus listado")
    need = need_hits(len(terms))
    out = []
    for h in hits:
        s = score(f"{h.get('id', '')} {h.get('label', '')}", terms)
        if s >= need:
            out.append({"id": f"{h.get('grafo')}#{h.get('id')}", "state": h.get("status"),
                        "title": (h.get("label") or "")[:140], "hits": s})
    return sorted(out, key=lambda n: -n["hits"])


def search_card_nodes(provider, terms, known, gaps):
    """Os nós de card (SAC-1244), que o kg-corpus-grep não lê: moram fora do repo. Trazem o card que o provedor já não
    devolve e o vizinho que o título não diz. O card que a busca do provedor já achou não se repete."""
    if provider == "kg":
        return []      # o card local é o próprio grafo, e o search.query dele já o leu
    cn = card_node()
    try:
        hits = cn.search(lambda text: score(text, terms), need_hits(len(terms)))
    except cn.NoVendor as exc:
        gaps.append(f"nós de card: {exc}; não foram buscados")
        return []
    except cn.Fail as exc:
        raise RuntimeError(str(exc))
    return [h for h in hits if h["id"] not in known]


def corpus_scope():
    """O corpus de grafos que a busca leu: entra na chave do recibo, para o recibo de um repo não liberar o
    --no-match em outro (o estado mora em ~/.local/state, que todas as sessões da máquina dividem)."""
    if os.environ.get("ONION_KG_CORPUS_FILES"):
        return "files:" + os.environ["ONION_KG_CORPUS_FILES"]
    root = os.environ.get("ONION_KG_CORPUS_ROOT") or "."
    try:
        top = subprocess.run(["git", "-C", root, "rev-parse", "--show-toplevel"], capture_output=True, text=True,
                             timeout=CALL_TIMEOUT_S)
        if top.returncode == 0 and top.stdout.strip():
            return "repo:" + os.path.realpath(top.stdout.strip())
    except (OSError, subprocess.SubprocessError):
        pass
    return "dir:" + os.path.realpath(root)


def receipt_path(provider, title):
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    key = hashlib.sha256(f"{provider}\n{corpus_scope()}\n{fold(title).strip()}".encode()).hexdigest()[:24]
    return os.path.join(base, "onion", "tm-create-search", f"{key}.json")


def load_receipt(path):
    try:
        with open(path, encoding="utf-8") as fh:
            r = json.load(fh)
    except (OSError, ValueError):
        return None
    try:
        if time.time() - float(r.get("at", 0)) > RECEIPT_TTL_S:
            return None
        if not all(isinstance(r.get(k), list) for k in ("terms", "task_manager", "graphs", "gaps")):
            return None
    except (AttributeError, TypeError, ValueError):
        return None   # recibo corrompido vale como ausente: busca de novo
    return r


def consume_receipt(path):
    """O recibo vale para UMA criação: repetir o mesmo comando depois busca de novo (e acha o card que acabou de nascer)."""
    try:
        os.remove(path)
    except FileNotFoundError:
        pass
    except OSError as e:
        die(f"não consegui consumir o recibo {path} ({e}); nada foi criado, para o recibo não valer duas vezes", 2)


def search(provider, kind, exe, title):
    terms = terms_of(title)
    if not terms:
        die(f"o título «{title}» não tem termo buscável (palavras de 4+ letras fora das vazias); "
            "escreva um título que diga o assunto", 2)
    gaps = []
    try:
        tm = search_local(provider, kind, exe, terms) + search_tm(kind, exe, terms, gaps)
        kg = search_card_nodes(provider, terms, {c["id"] for c in tm}, gaps) + search_graphs(terms, gaps)
    except (RuntimeError, OSError, ValueError, KeyError, subprocess.SubprocessError) as e:
        die(f"LACUNA: a busca falhou ({e}). Isto NÃO é «nenhum candidato»: nada foi criado (falha fechada). "
            "Repita quando a busca voltar.", 2)
    for g in gaps:
        print(f"tm (busca antes de abrir): lacuna declarada: {g}", file=sys.stderr)
    rec = {"title": title, "provider": provider, "terms": terms, "at": time.time(),
           "task_manager": tm, "graphs": kg, "gaps": gaps}
    path = receipt_path(provider, title)
    try:
        os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
        with open(path, "w", encoding="utf-8") as fh:
            json.dump(rec, fh)   # ASCII: título com byte inválido (surrogate) não derruba o recibo
    except OSError as e:
        die(f"LACUNA: não consegui gravar o recibo da busca em {path} ({e}); sem recibo o --no-match não se prova. "
            "Nada foi criado (falha fechada). Aponte XDG_STATE_HOME para um diretório gravável.", 2)
    return rec


def refuse(rec, reason, cure):
    out = {"gate": "create-search", "created": False, "reason": reason, "terms": rec["terms"],
           "candidates": {"task_manager": rec["task_manager"][:MAX_SHOW], "graphs": rec["graphs"][:MAX_SHOW]},
           "gaps": rec["gaps"], "cure": cure}
    print(json.dumps(out, ensure_ascii=False, indent=2))
    lines = [f"tm (busca antes de abrir): {reason}"]
    for label, key in (("cards", "task_manager"), ("grafos", "graphs")):
        for c in rec[key][:MAX_SHOW]:
            lines.append(f"  [{label}] {c['id']} · {c['state']} · {c['title'][:100]}")
    lines.append(f"  cura: {cure}")
    print("\n".join(lines), file=sys.stderr)
    sys.exit(1)


def pop_flag(args, flag):
    vals, rest, i = [], [], 0
    while i < len(args):
        if args[i] == flag:
            if i + 1 >= len(args) or not args[i + 1].strip():
                die(f"{flag} exige valor", 2)
            vals.append(args[i + 1])
            i += 2
        else:
            rest.append(args[i])
            i += 1
    return vals, rest


def opt_value(args, name):
    """Valor de --name. Repetida ou na forma --name=valor, recusa: o adapter fica com a última e o portão buscaria outra."""
    hits = [i for i, a in enumerate(args[:-1]) if a == name]
    if len(hits) > 1:
        die(f"{name} repetida: passe uma só (o executável ficaria com a última e a busca com outra)", 2)
    if any(a.startswith(name + "=") for a in args):
        die(f"use {name} <valor>, não {name}=<valor>", 2)
    return (hits[0], args[hits[0] + 1]) if hits else (None, None)


def with_footer(args, footer):
    i, desc = opt_value(args, "--description")
    if i is None:
        return args + ["--description", footer]
    args = list(args)
    args[i + 1] = (desc.rstrip() + "\n\n" + footer) if desc.strip() else footer
    return args


def fmt(cands):
    return ", ".join(f"{c['id']} ({c['state']})" for c in cands)


def main():
    if len(sys.argv) < 4:
        die("uso interno: create-search-gate.py <provider> <py|sh> <executável> item.create [args]", 2)
    provider, kind, exe = sys.argv[1:4]
    args = sys.argv[4:]
    if not args or args[0] != "item.create":
        die("o portão só serve o item.create", 2)
    args = args[1:]
    related, args = pop_flag(args, "--related")
    no_match, args = pop_flag(args, "--no-match")
    nodes, args = pop_flag(args, "--node")
    origin, args = pop_flag(args, "--origin")
    replaces, args = pop_flag(args, "--replaces")
    read_reason, args = pop_flag(args, "--replaced-read")
    security, args = pop_flag(args, "--security")
    _, title = opt_value(args, "--title")
    _, parent = opt_value(args, "--parent")
    cn = card_node()
    opt_value(args, "--description")   # recusa a repetida antes de qualquer busca
    if title is None:
        # sem --title o executável dá o uso; não há o que criar, nem o que buscar
        cmd = cn.child(provider, kind, exe, ["item.create", *args])
        os.execvp(cmd[0], cmd)
    if not title.strip() or title.startswith("--"):
        die(f"--title sem valor (veio «{title}»): o título é o que a busca usa", 2)
    global ORIGIN_FOOTER, REPLACED, READ_REASON, SECURITY_REASON
    try:
        _prio(opt_value(args, "--priority")[1])
    except ValueError as e:
        die(f"--priority {e}; nada foi criado. Use 0 a 4 (1 = urgente) ou none|urgent|high|normal|low", 2)
    ORIGIN_FOOTER = check_origin(origin, replaces, parent)
    READ_REASON = check_read_reason(read_reason, replaces)
    SECURITY_REASON = check_reason("--security", security, "o que está exposto ou em risco")
    if SECURITY_REASON:
        ORIGIN_FOOTER += f"\nSegurança declarada: {SECURITY_REASON}"
    if replaces:
        REPLACED = check_replaced(cn, provider, kind, exe, replaces[0], parent, title, origin[0], args)
    brake(provider, kind, exe, title, origin[0], replaces, args, parent)
    if related:
        ids = [x for v in related for x in re.split(r"[,\s]+", v) if x]
        bad = [x for x in ids if not ID_OK.match(x)]
        if not ids or bad:
            die(f"--related com id inválido: {', '.join(bad) or '(vazio)'} (ids do task manager ou grafo#nó, separados por vírgula)", 2)
        footer = f"Relacionados (busca antes de abrir): {', '.join(ids)}"
        if no_match:
            footer += f"\nBusca antes de abrir: {no_match[0]}"
        create(cn, provider, kind, exe, with_footer(args, footer), nodes, ids, parent)
    if no_match:
        rpath = receipt_path(provider, title)
        rec = load_receipt(rpath)
        seen_before = rec is not None
        if not seen_before:
            rec = search(provider, kind, exe, title)
        cands = rec["task_manager"] + rec["graphs"]
        if cands and not seen_before:
            refuse(rec, f"--no-match sem ter visto a busca: há {len(cands)} candidato(s) que você ainda não viu",
                   f'leia os candidatos; relacionado → --related <ids>; nenhum é o mesmo → repita o MESMO comando com --no-match (o recibo desta busca vale {RECEIPT_TTL_S // 3600} h)')
        footer = f"Busca antes de abrir: {no_match[0]} (termos do título: {', '.join(rec['terms'])}; task manager e grafos)"
        if cands:
            footer += f"\nCandidatos vistos e descartados: {fmt(cands[:MAX_SHOW])}"
        for g in rec["gaps"]:
            footer += f"\nLacuna da busca: {g}"
        create(cn, provider, kind, exe, with_footer(args, footer), nodes, [], parent, lambda: consume_receipt(rpath))
    rec = search(provider, kind, exe, title)
    n_tm, n_kg = len(rec["task_manager"]), len(rec["graphs"])
    terms = " ".join(rec["terms"])
    if n_tm or n_kg:
        refuse(rec, f"achei {n_tm} card(s) e {n_kg} nó(s) parecidos com o título",
               f'é o mesmo card → não abra, comente nele; relacionado → --related <id,id>; nenhum serve → --no-match "{terms}"')
    refuse(rec, "nenhum candidato nos cards nem nos grafos; a busca tem de ser declarada no card",
           f'repita com --no-match "{terms}" (grava a busca no corpo)')


def check_origin(origin, replaces, parent):
    """A origem do card é obrigatória (SAC-1295): sem ela não se mede de onde vem a entrada."""
    if len(origin) > 1:
        die("--origin repetida: passe uma só", 2)
    if not origin:
        print(json.dumps({"gate": "create-origin", "created": False, "origins": list(ORIGINS)}, ensure_ascii=False))
        print("tm (origem do card): RECUSADO, nada criado: falta --origin pedido|achado|ideia|subtarefa (pedido = o maestro "
              "ou o adotante pediu; achado = defeito ou lacuna medida; ideia = proposta sem pedido; subtarefa = fatia de "
              "um card). A origem mede de onde vem a entrada do backlog (SAC-1295)", file=sys.stderr)
        sys.exit(1)
    if origin[0] not in ORIGINS:
        die(f"--origin «{origin[0]}» fora da lista ({'|'.join(ORIGINS)})", 2)
    if origin[0] == "subtarefa" and parent is None:
        # subtarefa sem mãe seria a porta de fuga do freio (revisão da branch, achado 2)
        die("--origin subtarefa exige --parent <ID> (a mãe); card solto escolhe pedido, achado ou ideia", 2)
    if len(replaces) > 1:
        die("--replaces repetida: passe um id só (o card que este fecha ou junta)", 2)
    if replaces and not ID_OK.match(replaces[0]):
        die(f"--replaces com id inválido: {replaces[0]}", 2)
    footer = f"Origem: {origin[0]}"
    if replaces:
        footer += f"\nSubstitui: {replaces[0]} (este card fecha ou junta aquele)"
    return footer


def _prio(v):
    """0 a 4; ausente é 0. Valor desconhecido levanta ValueError: lido como 0, «P1» e «Urgente» eram freados."""
    if v is None:
        return 0
    v = v.strip().lower()
    if v in PRIO_NAMES:
        return PRIO_NAMES[v]
    if v not in ("0", "1", "2", "3", "4"):
        raise ValueError(f"«{v}» não se reconhece")
    return int(v)


def balance_module():
    spec = importlib.util.spec_from_file_location("backlog_balance", BACKLOG_BALANCE)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def wide_scope(bb):
    """A chave do repo liga a regra larga? Ilegível ou com valor desconhecido: falha fechada."""
    try:
        return bb.brake_owners() == "all"
    except bb.Unmeasured as e:
        die(f"LACUNA: o alcance do freio não se leu ({e}); nada foi criado. Conserte o arquivo, ou apague-o para voltar ao "
            "freio só de [core]", 2)


def security_term(*texts):
    m = SECURITY.search(fold("\n".join(t or "" for t in texts)))
    return m.group(0) if m else None


def check_read_reason(values, replaces):
    """--replaced-read "<razão>": quem abre declara que leu o trocado inteiro; a razão vai no comentário dele."""
    if values and not replaces:
        die("--replaced-read só vale com --replaces", 2)
    return check_reason("--replaced-read", values, "li o card: <por que o novo o substitui>")


def check_reason(flag, values, hint):
    """A razão de uma declaração, numa linha; None sem a flag. Repetida, vazia ou que engoliu outra flag: rc 2."""
    if not values:
        return None
    if len(values) > 1:
        die(f"{flag} repetida: passe uma só", 2)
    if values[0].startswith("--") or len(re.findall(r"\w", values[0])) < MIN_READ_REASON:
        die(f'{flag} exige a razão em palavras: {flag} "{hint}"', 2)
    return " ".join(values[0].split())


def read_whole(cn, provider, kind, exe, ident):
    """O item.read COMPLETO de um card. Falha, corte ou campo que não veio levanta RuntimeError: o que não se leu não se fecha."""
    r = subprocess.run(cn.child(provider, kind, exe, ["item.read", ident]), capture_output=True, text=True,
                       timeout=2 * CALL_TIMEOUT_S)
    if r.returncode != 0:
        raise RuntimeError(f"item.read {ident} saiu rc {r.returncode}: {' '.join(r.stderr.split())[-200:]}")
    try:
        card = json.loads(r.stdout)
        tree, cuts = card.get("hierarchy"), card.get("truncated") or {}
        if not isinstance(tree, dict) or not isinstance(tree.get("subtasks"), list):
            raise RuntimeError(f"item.read {ident} veio sem a hierarquia")
        if not isinstance(card.get("comments"), list) or "priority" not in card:
            raise RuntimeError(f"item.read {ident} veio sem os comentários ou sem a prioridade")
        if tree.get("truncated") or cuts.get("comments") or cuts.get("hierarchy"):
            raise RuntimeError(f"item.read {ident} veio cortado: há subtarefa ou comentário que não li")
    except (ValueError, AttributeError, TypeError) as e:
        raise RuntimeError(f"item.read {ident} devolveu um card torto ({type(e).__name__})")
    return card


def lineage(read, card):
    """O card e as mães dele, até a raiz."""
    out, seen = [card], set()
    while out[-1].get("parent"):
        up = out[-1]["parent"]
        up = (up.get("identifier") or up.get("id")) if isinstance(up, dict) else up
        if not up or up in seen or len(out) > MAX_LINEAGE:
            raise RuntimeError(f"não consegui subir às mães do card (parei em {up or 'mãe sem id'})")
        seen.add(up)
        out.append(read(up))
    return out


def open_below(read, kids, depth=1):
    """As subtarefas abertas em qualquer nível. O provider que só dá um nível (o kg) se lê filha a filha."""
    if depth > MAX_LINEAGE:
        raise RuntimeError(f"subtarefas com mais de {MAX_LINEAGE} níveis")
    out = []
    for k in kids:
        key = k.get("identifier") or k.get("id")
        if ((k.get("state") or {}).get("type") or "").lower() not in CLOSED_STATES:
            out.append(str(key))
        below = k.get("subtasks")
        out += open_below(read, read(key)["hierarchy"]["subtasks"] if below is None else below, depth + 1)
    return out


def replaced_problem(cn, bb, provider, kind, exe, ident):
    """(card, id dele, motivo de ele não poder ser o trocado ou None). O que não se lê inteiro levanta RuntimeError."""
    def read(key):
        return read_whole(cn, provider, kind, exe, key)
    card = read(ident)
    try:
        key, title, state, _ = cn.facts(card)
        if not key:
            raise RuntimeError(f"item.read {ident} devolveu um card sem id")
        if state in CLOSED_STATES:
            return card, key, "já está fechado"
        if state not in REPLACEABLE_STATES:
            return card, key, f"está em andamento (estado {state or 'desconhecido'})"
        prio = card["priority"]
        if isinstance(prio, dict):      # o ClickUp devolve {id, name}
            prio = prio.get("id", prio.get("priority"))
        prio = _prio(None if prio is None else str(prio))
        if prio in (1, 2):
            return card, key, f"tem prioridade {prio}"
        for c in lineage(read, card):
            name, what = cn.facts(c)[0], cn.facts(c)[1]
            whose = "" if c is card else f"a mãe {name} "
            text = fold("\n".join([what, c.get("description") or "", *((n.get("body") or "") for n in c["comments"])]))
            if "pedido" in bb.origins_in(c.get("description")):
                return card, key, f"{whose}é pedido do maestro ou do adotante"
            if MAESTRO.search(text):
                return card, key, f"{whose}cita o maestro, e pode ser pedido, decisão ou ordem dele"
            word = security_term(what, c.get("description"))
            if word:
                return card, key, f"{whose}é de segurança («{word}» no título ou no corpo)"
        kids = open_below(read, card["hierarchy"]["subtasks"])
        if kids:
            return card, key, f"tem subtarefa aberta ({', '.join(kids[:5])})"
        if not READ_REASON:
            return card, key, UNREAD
    except (AttributeError, TypeError, ValueError) as e:
        raise RuntimeError(f"item.read {ident} devolveu um card torto ({type(e).__name__})")
    return card, key, None


def lock_replaced(key):
    """Trava o card trocado nesta máquina até este processo acabar."""
    global REPLACE_LOCK
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    folder = os.path.join(base, "onion", "backlog-replace")
    os.makedirs(folder, mode=0o700, exist_ok=True)
    REPLACE_LOCK = open(os.path.join(folder, re.sub(r"[^A-Za-z0-9_-]", "_", str(key)) + ".lock"), "w")
    limit = time.monotonic() + REPLACE_LOCK_WAIT_S
    while True:
        try:
            fcntl.flock(REPLACE_LOCK, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return
        except BlockingIOError:
            if time.monotonic() > limit:
                raise RuntimeError(f"outra troca segura {key} há {REPLACE_LOCK_WAIT_S} s")
            time.sleep(0.2)


def check_replaced(cn, provider, kind, exe, ident, parent, title, origin, args):
    """Com a chave ligada, confere o trocado antes de qualquer busca e devolve o id a fechar; sem ela, None (só o corpo)."""
    bb = balance_module()
    if not wide_scope(bb):
        return None
    if ident == parent:
        die(f"--replaces {ident} é a mãe do card novo: fechá-la deixaria o novo sem mãe aberta; nada foi criado", 2)
    missing = [v for v in REPLACE_VERBS if v not in (tm_capabilities(kind, exe) or ())]
    if missing:
        die(f"LACUNA: o executável de {provider} não oferece {', '.join(missing)}; não consigo fechar {ident}, e nada foi "
            "criado", 2)
    try:
        card, key, why = replaced_problem(cn, bb, provider, kind, exe, ident)
        # travado já aqui, e não só ao fechar: a segunda troca do mesmo card é recusada antes de criar o dela. Relê sempre,
        # tenha esperado ou não: entre a leitura e a trava outra troca pode ter fechado o card e saído
        if why is None:
            lock_replaced(key)
            card, key, why = replaced_problem(cn, bb, provider, kind, exe, ident)
    except (RuntimeError, OSError, subprocess.SubprocessError) as e:
        die(f"o card {ident} do --replaces não existe ou não se leu ({e}); nada foi criado", 2)
    if why:
        if why != UNREAD:      # a flag que falta não é título barrado
            log_refusal(bb, title, origin, args)
        print(json.dumps({"gate": "create-replaces", "created": False, "replaces": key, "reason": why}, ensure_ascii=False))
        cure = "" if why == UNREAD else " Escolha outro card aberto e parado; nenhuma flag vence esta recusa"
        print(f"tm (troca): RECUSADO, nada criado: {key} não pode ser o card trocado: {why}.{cure} (SAC-1655)", file=sys.stderr)
        sys.exit(1)
    owner = bb.owner_of(cn.facts(card)[1])
    if owner not in ("-", bb.owner_of(title)):
        print(f"tm (troca): atenção: {key} é de outro dono ({owner}); avise-o", file=sys.stderr)
    return key


def log_refusal(bb, title, origin, args):
    try:
        bb.log_refusal(title, origin, _prio(opt_value(args, "--priority")[1]))
    except OSError as e:
        print(f"tm (freio de entrada): a recusa não entrou no registro ({e})", file=sys.stderr)


def log_declared(title, args):
    """O card declarado de segurança já nasceu: a razão vai também para o registro local, sem contar como recusa."""
    try:
        origin = re.match(r"Origem: (\w+)", ORIGIN_FOOTER).group(1)
        balance_module().log_refusal(title, origin, _prio(opt_value(args, "--priority")[1]), SECURITY_REASON)
    except OSError as e:
        print(f"tm (freio de entrada): a declaração de segurança está no corpo do card e não entrou no registro ({e})",
              file=sys.stderr)


def close_replaced(cn, provider, kind, exe, old, data):
    """O card novo já nasceu: comenta o motivo no trocado e o fecha. Devolve o rc e grava «replaced» no JSON."""
    new, title, _, _ = cn.facts(data)
    reopen = f"tm.sh status.transition {old} Backlog"
    done = "nada foi feito nele"
    try:
        if not new:
            raise RuntimeError("o provider não devolveu o id do card novo")
        # de novo, agora: entre a conferência e o nascimento alguém pode ter começado o trocado
        _, _, why = replaced_problem(cn, balance_module(), provider, kind, exe, old)
        if why:
            raise RuntimeError(f"ele {why}")
        body = (f"Fechado por troca: {new} («{title}») entrou no lugar deste, pela regra «entra um, sai um» do backlog "
                f"(--replaces, SAC-1655). {f'Razão de quem o leu: {READ_REASON}. ' if READ_REASON else ''}"
                f"Para reabrir: `{reopen}`")
        steps = (("comment.add", cn.child(provider, kind, exe, ["comment.add", old, body])),
                 # pelo card-node.py, como o tm.sh: o nó do card fecha junto
                 ("status.transition", ["python3", "-I", "-B", CARD_NODE, "run", provider, kind, exe, "status.transition",
                                        old, "Canceled"]))
        for verb, cmd in steps:
            r = subprocess.run(cmd, capture_output=True, text=True, timeout=2 * CALL_TIMEOUT_S)
            if r.returncode != 0:
                raise RuntimeError(f"{verb} saiu rc {r.returncode}: {' '.join(r.stderr.split())[-200:]}")
            done = "o comentário da troca já está nele"
        if cn.facts(json.loads(r.stdout))[2] not in CLOSED_STATES:
            raise RuntimeError("o provider respondeu sem fechar o card")
    except (RuntimeError, OSError, ValueError, AttributeError, subprocess.SubprocessError) as e:
        data["replaced"] = {"id": old, "closed": False, "error": str(e)}
        print(f"tm (troca): o card {new or 'novo'} FOI criado, mas {old} NÃO foi confirmado como fechado ({e}; {done}). Não "
              f"repita a criação. Cura: confira com tm.sh item.read {old} e feche com tm.sh status.transition {old} Canceled",
              file=sys.stderr)
        return RC_NOT_CLOSED
    data["replaced"] = {"id": old, "closed": True, "reopen": reopen}
    print(f"tm (troca): {old} foi fechado (Canceled) porque {new} entrou no lugar. Para reabrir: {reopen}", file=sys.stderr)
    return 0


def brake(provider, kind, exe, title, origin, replaces, args, parent):
    """O freio de entrada (SAC-1295): com o saldo de 7 dias positivo, card novo de backlog de achado ou ideia em prioridade
    baixa não abre, salvo --replaces ou prioridade 1/2. Vale para [core]; com a chave do repo, para todo dono (SAC-1655).
    Só mede quando o card está no alcance do freio."""
    _, prio = opt_value(args, "--priority")
    _, state = opt_value(args, "--state")
    _, status = opt_value(args, "--status")
    st = state if state is not None else status
    in_scope = (parent is None and origin in BRAKE_ORIGINS
                and _prio(prio) not in (1, 2) and (st is None or fold(st).strip() == "backlog"))
    if not in_scope or replaces:
        return
    bb = balance_module()
    wide = wide_scope(bb)
    if not wide and not CORE_OWNER.match(title):
        return
    if SECURITY_REASON:
        print("tm (freio de entrada): segurança declarada (--security): o freio não atua", file=sys.stderr)
        return
    word = security_term(title, opt_value(args, "--description")[1]) if wide else None
    if word:
        print(f"tm (freio de entrada): card de segurança («{word}» no título ou no corpo): o freio não atua", file=sys.stderr)
        return
    caps = tm_capabilities(kind, exe)
    if caps is None:
        die("LACUNA: não li as capacidades do executável; o freio de entrada não se mede e nada foi criado", 2)
    if "item.list" not in caps:
        print(f"tm (freio de entrada): LACUNA declarada: o executável de {provider} não tem item.list, o saldo não se "
              "mede e o freio não atua", file=sys.stderr)
        return
    try:
        res = bb.measure(kind, exe, BRAKE_MAX_AGE_S)
    except bb.Unmeasured as e:
        die(f"LACUNA: o saldo do backlog não se mediu ({e}); o card está no alcance do freio e nada foi criado. "
            "Repita quando a leitura voltar, ou use --replaces <id> / prioridade 1|2 se couber", 2)
    if res["balance_7d"] <= 0:
        return
    log_refusal(bb, title, origin, args)
    print(json.dumps({"gate": "create-brake", "created": False, "balance_7d": res["balance_7d"],
                      "open_real": res["open_real"], "measured_at": res["measured_at"]}, ensure_ascii=False))
    print(f"tm (freio de entrada): RECUSADO, nada criado: o backlog abriu mais do que fechou nos últimos 7 dias (saldo "
          f"{res['balance_7d']:+d}, {res['open_real']} abertos reais, {res.get('source', '')}). Card {'' if wide else '[core] '}de {origin} em "
          f"prioridade baixa só abre com saldo ≤ 0. Saídas: {'passe --replaces <id>, e o tm.sh fecha aquele card' if wide else 'feche ou junte outro e passe --replaces <id>'}; se é urgente, "
          "--priority 1|2; se cabe num card aberto, comente nele. Card de segurança é isento: se este for, declare com "
          '--security "<o que está exposto ou em risco>", que vai no corpo e no registro (SAC-1295, SAC-1655)', file=sys.stderr)
    sys.exit(1)


def card_node():
    """O card-node.py como módulo: a conferência do nó e a criação correm no processo do portão (SAC-1244)."""
    spec = importlib.util.spec_from_file_location("card_node", CARD_NODE)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def create(cn, provider, kind, exe, args, nodes, related, parent, before=lambda: None):
    """Cria o card com o nó. `before` corre depois da conferência: nó recusado não gasta o recibo da busca."""
    try:
        refs = cn.split_ids(nodes)
        plan = cn.preflight(provider, refs, related, parent)
        before()
        if ORIGIN_FOOTER:
            args = with_footer(args, ORIGIN_FOOTER)
        if refs:
            args = with_footer(args, f"Nó no grafo: {', '.join(ref for ref, *_ in plan[0][:len(refs)])}")

        def after(data):
            if SECURITY_REASON:
                log_declared(opt_value(args, "--title")[1], args)
            return close_replaced(cn, provider, kind, exe, REPLACED, data) if REPLACED else 0
        sys.exit(cn.create(provider, kind, exe, "item.create", args, plan, after))
    except cn.Fail as exc:
        cn.say(f"{exc} (nada foi criado)")
        sys.exit(exc.rc)


if __name__ == "__main__":
    main()
