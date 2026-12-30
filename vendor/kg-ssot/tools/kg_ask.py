#!/usr/bin/env python3
"""O «ask»: uma pergunta em linguagem natural vira uma resposta curta sobre o grafo, citando o nó de onde saiu.

Nasceu para a POC da central de conversa pelo WhatsApp (SAC-928): o roteador chama este CLI e devolve a resposta.
Não é serviço nem leitor novo. O corpus é o do kg_query.py (os mesmos arquivos de --root, os mesmos excludes e o
mesmo parse do leitor de referência, Corpus.add), e a dobra do texto é a fold() dele. O --with PREFIXO=PASTA, validado
pela with_spec() do kg_query, aqui soma ao corpus TODOS os grafos da outra pasta (no kg_query, o --with só resolve a
ponta externa de uma URL); o caminho do grafo de lá sai com o prefixo (curation:docs/...).

A pergunta passa por: dobra (minúsculas, sem acento, NFKD), corte em palavras (o sublinhado do id também corta; o
número de versão vira dois termos, o exato 4x65x0 e o colado 4650, como o id o escreve: ver VERSION), palavras vazias
pt-BR e en, plural simples (o «s» final) e um mapa mínimo de sinônimos pt↔en do domínio, aplicado aos dois lados
(pergunta e nó). As palavras de intenção (decidimos, decisão, decided, sabemos, what do we know...) saem dos termos e
viram intenção; a de decisão pesa no escore (abaixo), a de saber só sai no JSON.

Pontuação: BM25F, determinístico, sobre o corpus inteiro lido (desde 2026-12-17; antes era a cobertura de termos com
o corte de metade dos termos, que perdia a pergunta longa e parafraseada). Cada termo da pergunta soma
idf · tf~ · (k1 + 1) / (k1 + tf~), com idf = log(1 + (N - df + 0,5) / (df + 0,5)) e tf~ a soma, nos campos, do peso
do campo (label 3, id 2, narrative 1) vezes a frequência do termo no campo, normalizada pelo tamanho do campo
(b = 0,75 contra o tamanho médio do campo no corpus); k1 = 1,2. O escore do nó multiplica pelo peso do tipo (decision,
evidence e rule 1; claim 0,95; question 0,85; os demais 0,9) e por 0,7 quando o nó está superseded ou refuted. Com a
intenção de decisão, o nó decision multiplica por 1,4 (é peso, não data). O nó superseded ou refuted, e também o nó
que uma aresta SUPERSEDES do mesmo arquivo alcança, multiplica por 0,7: a aresta rebaixa a substituída, mas não
promove a nova, cuja posição segue o escore dela; as external_edges (entre arquivos) não são lidas. A data
não decide nada na ordem (desde 2026-12-17: a regra «a decisão mais nova do assunto é a vigente» saiu, porque escolhia
a decisão nova que só tocava o assunto). Basta um termo para o nó ser candidato. A ordem é o escore, e no empate o
grafo e o id. A data exibida é a do selo do maestro na provenance, quando há selo, e senão o verified_at. Os pesos e
o piso foram medidos na bancada ask-retrieval-1217 do repositório de trabalho (branch exp/kg-ask-retrieval-compare,
caminho a e a regra da intenção).

A confiança é o escore dividido pelo maior escore possível para a pergunta, (k1 + 1) vezes a soma do idf dos termos
(vezes 1,4 com a intenção de decisão): fica entre 0 e 1, sem corte, e sai do mesmo escore que ordena, então a
confiança nunca sobe ao descer na lista (a 1ª tem a maior, e cada alternativa tem a sua). Abaixo de CONFIDENCE_FLOOR,
rc 1. A escala mudou em 2026-12-17: um corte calibrado na escala anterior precisa ser recalibrado. A confiança exibida
tem 4 casas, arredondada para baixo.

A resposta: o label (cortado com reticências depois de 280 caracteres), o escolhido do selo quando a provenance traz
a decisão do maestro (o formato do selador do /meta:decide: method «testimony: decisão do maestro...» e «escolhida
«...»» no texto do nó), a data, o id e o grafo.

Cache: o parse estrito do corpus inteiro leva dezenas de segundos. O índice de cada arquivo (só os campos que o ask
lê e os termos já normalizados) fica num JSON próprio em $XDG_CACHE_HOME/kg-ssot/ask/ (padrão: .cache na pasta
pessoal; ou $KG_ASK_CACHE_DIR), chaveado pelo caminho absoluto, o tamanho, o mtime_ns e a versão do formato: só o
arquivo cuja chave mudou é relido, e a escrita é atômica (temporário + rename). --no-cache desliga. O cache não decide
nada: com ou sem ele, a resposta é a mesma. O arquivo é aberto antes de o cache valer: quem perdeu a permissão de ler o
grafo não recebe a resposta guardada.

O que não se leu: o grafo que não abre ou não parseia e a pasta sem permissão saem em "unreadable" ([{graph, code}],
aditivo, só quando há algum), com uma linha no formato human e o aviso na mensagem de quem não achou: a falta de permissão
não passa por falta de conhecimento. Quando nenhum nó foi lido por isso, rc 2. O grafo rastreado e apagado do disco não
conta. A ordem, a confiança e o piso não mudam.

Reordenação por um serviço residente (opcional, desde 2026-12-17): com --rerank-socket CAMINHO, ou a variável
KG_ASK_RERANK_SOCKET (a opção vence a variável; não há caminho padrão), o ask manda a pergunta e os até 100 primeiros
candidatos do BM25F (id, grafo e o texto do nó, label + narrative cortado em 1500 caracteres) a um serviço que escuta
num socket Unix local, e usa a ordem que ele devolve. O protocolo (v1) é uma linha de JSON UTF-8 terminada por «\n» em
cada sentido, uma troca por conexão:
  pedido   {"v":1,"op":"rerank","id":"<hex>","deadline_ms":2900,"question":"...","top":10,
            "candidates":[{"id":"D_X","graph":"...","text":"..."}]}   (até 256 KiB; o fim da lista sai se passar)
  resposta {"v":1,"id":"<o mesmo>","ok":true,"ranked":[{"id":"D_X","graph":"...","ce":-1.23}],"server":"..."}
           ou {"v":1,"id":"...","ok":false,"error":"busy|..."}   (até 64 KiB)
O teto é de 3 s de relógio (RERANK_TIMEOUT_S), do connect ao último byte. Qualquer falha cai no BM25F puro, com o
mesmo resultado e o mesmo rc, e uma linha no stderr («kg_ask: rerank unavailable (<status>); answered with BM25F»):
socket ausente (absent), recusa (refused), sem permissão (denied), 3 s sem a linha completa (timeout), resposta que não
é JSON, maior que 64 KiB, com v diferente de 1, id trocado, item fora do formato, ce não finito ou mais itens que o top
(malformed), ok false (busy ou server_error), nenhum id devolvido entre os candidatos do BM25F (stale), pedido que não
cabe em 256 KiB nem sem candidatos (too_large), e qualquer exceção imprevista (server_error). Sem AF_UNIX (o CPython no
Windows), a opção vira o BM25F com o aviso (unsupported). Id devolvido que não está no resultado do BM25F sai da lista
e conta em rerank.dropped; id repetido é malformed. Com o socket ligado, o JSON ganha dois campos: "retrieval"
("bm25f" ou "rerank", o caminho que respondeu) e "rerank" ({status, ms, server, dropped}; status "ok" no caminho
feliz e "skipped" quando o BM25F já se absteve, rc 1, e o serviço nem é chamado). No caminho rerank, node_id e
alternatives saem na ordem do serviço, seguida do resto da ordem do BM25F; cada item ganha "rerank_score" (o ce, ou
null para o que o serviço não pontuou), e a confidence e o score seguem os do BM25F do próprio nó. O rc segue o do
BM25F (o piso vale para o 1º do BM25F). Sem socket, a saída é a de antes, byte a byte, sem os dois campos. O formato
human não ganha campo; com o serviço, o nó mostrado segue a ordem reordenada.

Termos raros (opcional, desde 2026-12-19): com --rare-terms K, ou KG_ASK_RARE_TERMS=K (a opção vence), pontuam só
os K termos da pergunta de maior idf no corpus lido (no empate, a ordem da pergunta); a pergunta com até K termos fica
como antes. A candidata é o nó com um termo raro, e a confiança usa a soma do idf dos raros no denominador. O padrão
é 0, todos os termos, o kg_ask da 4.80.0: nas 120 de ajuste, K = 6 piorou o acerto e a precisão acima do piso
(a bancada ask-candidates-1219 do repositório de trabalho). Com K > 0, o piso não muda de valor, mas a escala da
confiança muda na pergunta com mais de K termos. Quando os raros não são todos os termos, o JSON ganha "rare_terms"
(aditivo).

Termo sem correspondência: a palavra da pergunta que nenhum nó lido tem no label, no id ou na narrative (os campos em
que o ask busca; ela pode existir em outro campo) pesa no divisor da confiança com o maior idf e nunca pontua, então baixa a
confiança mesmo quando o nó devolvido é o certo. O JSON a lista em "unmatched_terms" (aditivo, só quando há alguma, na
forma normalizada de "terms", com ou sem resposta) e o formato human ganha uma linha; com --rare-terms, só entram as
palavras que pontuam. A confiança e o rc não mudam: com o piso de hoje, tirar o termo do divisor, ou limitar o peso dele,
fez o ask responder mais perguntas que o corpus não responde; com o piso reescolhido, fez perder acerto (a bancada
ask-unmatched-1223 do repositório de trabalho).

Vizinhos por embedding (opcional): com --vectors, ou KG_ASK_VECTORS=1, a lista léxica (os 100 primeiros) se funde por
RRF (k = 60) com os 100 nós de maior cosseno no embedder do extra vector (o do kg_vector, paraphrase-multilingual-
MiniLM, modelo em $KG_SSOT_MODEL_DIR ou em .cache/kg-ssot/models na pasta pessoal). O texto embutido é o text do
digest. Os vetores
ficam no cache do ask, um .npz por arquivo de grafo, pelo sha do texto, e na memória do processo; com mais de
KG_ASK_EMBED_MAX (256) nós por embutir numa pergunta, o vetor sai dessa pergunta (status index_missing):
kg_ask.py --index-vectors [--root ...] [--with ...] embute tudo antes. Cross-encoder local (opcional): com
--local-rerank, ou KG_ASK_LOCAL_RERANK=1, as CE_DEPTH = 20 primeiras são reordenadas pelo cross-encoder
mmarco-mMiniLMv2-L12-H384-v1 (ONNX qint8, revisão e sha256 em CROSS_ENCODER, arquivos em
$KG_SSOT_MODEL_DIR/mmarco-mminilmv2-l12-h384-v1/<revisão>/; a pergunta não baixa nada, e desde a 4.81.0
kg_ask.py --fetch-cross-encoder baixa os dois arquivos fixados, conferindo o sha256). Nos dois, o rc e o piso seguem
o 1º da lista léxica, como no --rerank-socket; o JSON ganha "retrieval" ("bm25f", "rrf", "bm25f+ce" ou "rrf+ce"),
"gate_confidence" (a confiança que decidiu o rc), "vector" e/ou "local_rerank" ({status, ms, ...}; "skipped" quando o
léxico já se absteve), e, com o cross-encoder, "rerank_score" em cada item. A confidence de cada item é a léxica do
próprio nó (0 para o nó que só o vetor trouxe). Sem o extra, sem o modelo ou com qualquer falha, cai no passo anterior
com uma linha no stderr («kg_ask: vectors unavailable (<status>); answered without it»). Não combinam com
--rerank-socket (rc 2).

Uso (o -- antes da pergunta protege a mensagem que começa com «-», e o roteador deve sempre usá-lo):
  kg_ask.py [--root .] [--with PREFIXO=PASTA ...] [--limit N] [--format human|json] [--no-cache]
            [--rerank-socket CAMINHO] [--rare-terms K] [--vectors] [--local-rerank] -- "<pergunta>"
  kg_ask.py [--root .] [--with PREFIXO=PASTA ...] --index-vectors
  kg_ask.py --fetch-cross-encoder
rc: 0 respondeu · 1 a pergunta não tem termo, nenhum nó casa, ou o melhor fica abaixo do piso de confiança
(CONFIDENCE_FLOOR): answer vazio, nunca inventado · 2 uso errado (--with ruim, --root que não é pasta, opção
desconhecida); com --format json, o rc 2 também imprime {"error": "..."} no stdout, além do texto no stderr.
"""
import argparse
import contextlib
import hashlib
import json
import math
import os
import pathlib
import re
import socket
import stat
import sys
import tempfile
import time
import uuid
import zipfile

sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import kg_query  # noqa: E402
import kg_validate  # noqa: E402

SCHEMA_VERSION = "kg-ssot.ask/1"
LABEL_MAX = 280
ALT_LABEL_MAX = 140
WEIGHTS = {"label": 3, "id": 2, "narrative": 1}
K1, B = 1.2, 0.75
TYPE_WEIGHTS = {"decision": 1.0, "evidence": 1.0, "rule": 1.0, "claim": 0.95, "question": 0.85}
TYPE_OTHER = 0.9
DEAD_WEIGHT = 0.7  # superseded ou refuted, ou alcançado por uma aresta SUPERSEDES do mesmo arquivo
INTENT_DECISION_WEIGHT = 1.4  # o peso do nó decision quando a pergunta tem intenção de decisão (medido nas 60)

STOPWORDS = frozenset("""
o a os as um uma uns umas de do da dos das em no na nos nas num numa por pelo pela pelos pelas para pra pro com sem
sobre que qual quais quem como quando onde e ou se ao aos eu voce voces nossa nosso nossos nossas isso isto esse essa
este esta aquele aquela ja foi era ser sao tem ha mais muito me lhe ele ela eles elas entao ainda agora
ai aqui ali la ca quanto quantos quanta quantas status kg maestro
the an of on in to for about what which who whom how when where is are was were be been do does did we you i it its
this that these those and or with our us my your they them from at by as any some
""".split())

INTENT_DECISION = frozenset("""
decidimos decidiu decidiram decidido decidida decididos decidir decide decidem decisao decisoes
decided decides decision decisions
""".split())
INTENT_KNOW = frozenset("sabemos sabe sabem sabia sabiamos saber know known knows".split())

# o mapa mínimo de sinônimos do domínio: a forma dobrada (sem acento) -> a canônica (em inglês). Vale para os dois
# lados, a pergunta e o nó. O plural simples sai antes da consulta (rastreadores -> rastreadore? não: ver _canon).
SYNONYMS = {
    "rastreador": "tracker", "rastreadores": "tracker", "trackers": "tracker",
    "decisao": "decision", "decisoes": "decision", "decisions": "decision",
    "grafo": "graph", "grafos": "graph", "graphs": "graph",
    "contrato": "contract", "contratos": "contract", "contracts": "contract",
    "versao": "version", "versoes": "version", "versions": "version",
    "lancamento": "release", "lancamentos": "release", "releases": "release",
    "pergunta": "question", "perguntas": "question", "questions": "question",
    "evidencia": "evidence", "evidencias": "evidence",
    "tarefa": "task", "tarefas": "task", "tasks": "task",
    "catraca": "ratchet", "espelho": "mirror", "armazem": "store", "consulta": "query", "consultas": "query",
    "esquema": "schema", "selo": "seal", "selos": "seal",
}
# a versão do que vai ao cache: mudar a normalização invalida o cache inteiro
CACHE_VERSION = "kg-ask/6:" + hashlib.sha256(json.dumps(SYNONYMS, sort_keys=True).encode()).hexdigest()[:16]

WORD = re.compile(r"[a-z0-9]+")
# o número de versão vira dois termos: o exato, com as partes separadas por «x» (4.65.0 -> 4x65x0), que não colide
# com outra versão (4.6.50 -> 4x6x50), e o colado (4650), que é como o id o escreve (D_RELEASE_4650_CUT). Vale para
# três ou quatro partes, com ou sem «v» (v4.65.0, kg-ssot-v4.65.0), e para duas partes só com «v» (v4.36 -> v4x36 e
# v436, como V436 num id). O decimal (0.78) não vira versão.
VERSION = re.compile(r"(?<![0-9a-z.])v?(\d+)\.(\d+)\.(\d+)(?:\.(\d+))?(?![0-9]|\.[0-9])")
VERSION_V2 = re.compile(r"(?<![0-9a-z.])v(\d+)\.(\d+)(?![0-9]|\.[0-9])")


def _version_terms(m, prefix=""):
    parts = [g for g in m.groups() if g]
    return " {p}{x} {p}{j} ".format(p=prefix, x="x".join(parts), j="".join(parts))
DATE = re.compile(r"\d{4}-\d{2}-\d{2}")

# o cliente do serviço residente de reordenação (o protocolo v1 está no docstring)
RERANK_ENV = "KG_ASK_RERANK_SOCKET"
RERANK_PROTOCOL = 1
RERANK_TIMEOUT_S = 3.0  # o teto de relógio, do connect ao último byte: acima dele, o BM25F responde
RERANK_DEADLINE_MS = 2900  # o prazo que o serviço recebe, abaixo do teto do cliente
RERANK_TOP = 10
RERANK_MAX_CANDIDATES = 100
RERANK_TEXT_MAX = 1500
RERANK_REQUEST_MAX = 256 * 1024
RERANK_RESPONSE_MAX = 64 * 1024

# a geração de candidatas (desde 2026-12-19): os termos raros, o vizinho por embedding e o cross-encoder local
RARE_K = 0  # o padrão: todos os termos (a 4.80.0); K > 0 pontua só os K de maior idf. Medido nas 120 de ajuste
# (a bancada ask-candidates-1219 do repositório de trabalho): K = 6 piorou o acerto e a precisão, e por isso não é
# o padrão
RARE_K_MEASURED = 6
RARE_ENV = "KG_ASK_RARE_TERMS"
VECTORS_ENV = "KG_ASK_VECTORS"
LOCAL_RERANK_ENV = "KG_ASK_LOCAL_RERANK"
EMBED_MAX_ENV = "KG_ASK_EMBED_MAX"
EMBED_MAX = 256  # acima disto por embutir numa pergunta, o vetor sai (rode --index-vectors antes)
RRF_K, RRF_DEPTH = 60, 100
CE_DEPTH, CE_MAX_TOKENS = 20, 256
CROSS_ENCODER = {
    "name": "mmarco-mminilmv2-l12-h384-v1",
    "repo": "cross-encoder/mmarco-mMiniLMv2-L12-H384-v1",
    "revision": "1427fd652930e4ba29e8149678df786c240d8825",
    "files": {"onnx/model_qint8_avx512_vnni.onnx": "1825907d6c1a9001ff78124780bbde20a614a8c3df3b63409cf3c72c6fe5c8b4",
              "tokenizer.json": "62c24cdc13d4c9952d63718d6c9fa4c287974249e16b7ade6d5a85e7bbb75626"},
    "onnx": "onnx/model_qint8_avx512_vnni.onnx",
    "license": "apache-2.0",
}
CHOSEN = re.compile(r"escolhida «([^«»]*)»")
REJECTED = re.compile(r"descartadas?: ((?:«[^«»]*»(?: · )?)+)")


class UsageError(Exception):
    """Erro de uso: rc 2."""


def _canon(token):
    """A forma canônica de uma palavra já dobrada: o sinônimo, ou o plural cortado (e o sinônimo dele). -oes e -aes
    viram -ao (instrucoes -> instrucao); o «s» final sai de palavra com mais de 3 letras, menos as que terminam em -us
    ou -is (status, analysis, mais), que não são plural."""
    if token in SYNONYMS:
        return SYNONYMS[token]
    if len(token) > 4 and token.endswith(("oes", "aes")):
        token = token[:-3] + "ao"
    elif len(token) > 3 and token.endswith("s") and not token.endswith(("us", "is")):
        token = token[:-1]
    return SYNONYMS.get(token, token)


def words(text):
    """As palavras dobradas (kg_query.fold), cortadas em tudo que não é letra ou dígito (o «_» do id também); o
    número de versão vira o termo exato e o colado (VERSION)."""
    if not isinstance(text, str):
        return []
    folded = VERSION.sub(_version_terms, kg_query.fold(text))
    folded = VERSION_V2.sub(lambda m: _version_terms(m, "v"), folded)
    return WORD.findall(folded.replace("_", " "))


def field_terms(text):
    """{termo: frequência} de um campo do nó, sem palavras vazias: o que o BM25F conta."""
    out = {}
    for w in words(text):
        if w in STOPWORDS:
            continue
        t = _canon(w)
        out[t] = out.get(t, 0) + 1
    return out


def parse_question(question):
    """(termos, intenção): os termos canônicos na ordem da pergunta, sem repetição, sem palavra vazia nem de intenção;
    a intenção é "decision", "know" ou None (a de decisão vence quando as duas aparecem)."""
    raw = words(question)
    intent = "decision" if any(w in INTENT_DECISION for w in raw) else \
        "know" if any(w in INTENT_KNOW for w in raw) else None
    out = []
    for w in raw:
        if w in STOPWORDS or w in INTENT_DECISION or w in INTENT_KNOW:
            continue
        t = _canon(w)
        if t not in out:
            out.append(t)
    return out, intent


def _cut(text, limit):
    text = " ".join(text.split())
    if len(text) <= limit:
        return text
    head = text[:limit - 1]
    space = head.rfind(" ")
    return (head[:space] if space > limit // 2 else head).rstrip(" ,;:—-") + "…"


def seal_of(node):
    """O selo do maestro (o formato do selador do /meta:decide), ou None: {date, chosen, rejected}. A provenance tem
    de ser testemunho da decisão do maestro; o escolhido sai do último «escolhida «...»» da narrative (a linha
    «Selado por...») ou do verified_against."""
    prov = node.get("provenance")
    method = prov.get("method") if isinstance(prov, dict) else None
    if not isinstance(method, str):
        return None
    folded = kg_query.fold(method)
    if not (folded.startswith("testimony") and "decisao do maestro" in folded):
        return None
    dates = DATE.findall(method)
    chosen, rejected = None, []
    for field in ("narrative", "verified_against"):
        text = node.get(field)
        if isinstance(text, str):
            found = CHOSEN.findall(text)
            if found:
                chosen = found[-1].strip()
                rej = REJECTED.findall(text)
                rejected = re.findall(r"«([^«»]*)»", rej[-1]) if rej else []
                break
    return {"date": dates[-1] if dates else None, "chosen": chosen, "rejected": rejected}


def _date(value):
    if value is None:
        return None
    m = DATE.match(str(value))
    return m.group(0) if m else None


def _rerank_text(label, narrative):
    """O texto do nó que vai ao serviço de reordenação: label + narrative, cortado em RERANK_TEXT_MAX caracteres."""
    parts = [x.strip() for x in (label, narrative) if isinstance(x, str) and x.strip()]
    return "\n\n".join(parts)[:RERANK_TEXT_MAX]


def digest(node_id, node, superseded=False):
    """O que o ask guarda de um nó: os campos da resposta, a frequência dos termos de cada campo pesado e o texto que
    vai ao serviço de reordenação (que não entra no escore)."""
    seal = seal_of(node)
    verified = _date(node.get("verified_at"))
    label = node.get("label") if isinstance(node.get("label"), str) else ""
    return {
        "id": node_id,
        "node_type": node.get("node_type") if isinstance(node.get("node_type"), str) else None,
        "status": node.get("status") if isinstance(node.get("status"), str) else None,
        "label": label,
        "date": (seal["date"] if seal and seal["date"] else None) or verified,
        "seal": seal,
        "superseded": bool(superseded),
        "f_label": field_terms(label),
        "f_id": field_terms(node_id),
        "f_narrative": field_terms(node.get("narrative")),
        "text": _rerank_text(label, node.get("narrative")),
    }


def graph_names(root, unread=None):
    """Os grafos de --root com a mesma regra do kg_query.load: os rastreados pelo git (sem git, todos sob a pasta),
    menos os DEFAULT_EXCLUDE e as pastas com o carimbo do vendor. A lista unread, se dada, ganha (nome, código) do que a
    falta de permissão escondeu: o grafo, ou a pasta, com «/» no fim («./» é a própria raiz)."""
    unread = [] if unread is None else unread
    base, closed = pathlib.Path(root), []
    out = kg_query._git(str(base), "ls-files", "-z", "--", "*.kg.yaml", "*.kg.json")
    if out.returncode == 0:
        names = [n for n in out.stdout.decode("utf-8").split("\0") if n]
    else:
        names = sorted(p.relative_to(base).as_posix() for g in ("*.kg.yaml", "*.kg.json") for p in base.rglob(g)
                       if ".git" not in p.relative_to(base).parts)
    vendors = kg_validate.find_vendor_dirs(base)

    def kept(name):
        return kg_query.file_kept(name, kg_query.DEFAULT_EXCLUDE, vendors)

    if out.returncode != 0:  # o rglob pula calado a pasta que não abre
        for _folder in os.walk(base, onerror=lambda exc: closed.append(exc)):
            pass
        for exc in closed:
            folder = pathlib.Path(exc.filename).relative_to(base).as_posix()
            if ".git" not in folder.split("/") and kept(folder + "/x.kg.yaml"):
                unread.append((folder + "/", f"io.{type(exc).__name__}"))
    found = []
    for name in filter(kept, names):
        try:
            if stat.S_ISREG((base / name).stat().st_mode):
                found.append(name)
        except PermissionError as exc:
            unread.append((name, f"io.{type(exc).__name__}"))
        except OSError:
            pass  # rastreado e apagado do disco, ou atalho quebrado: não está aqui para ser lido
    return found


def cache_dir():
    """A pasta do índice: $KG_ASK_CACHE_DIR, ou $XDG_CACHE_HOME/kg-ssot/ask (padrão: .cache/kg-ssot/ask na pasta
    pessoal). Nunca no repo."""
    if os.environ.get("KG_ASK_CACHE_DIR"):
        return pathlib.Path(os.environ["KG_ASK_CACHE_DIR"])
    base = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    return pathlib.Path(base) / "kg-ssot" / "ask"


def _stamp(path):
    """A chave do índice de um arquivo: o caminho absoluto, o tamanho, o mtime_ns e a versão do formato."""
    st = path.stat()
    return {"version": CACHE_VERSION, "path": str(path.resolve()), "size": st.st_size, "mtime_ns": st.st_mtime_ns}


def _entry_file(folder, stamp):
    return folder / (hashlib.sha256(stamp["path"].encode("utf-8")).hexdigest() + ".json")


def read_index(folder, stamp):
    """(os digests do arquivo, o código de por que ele não parseia ou None), se o índice dele existe e a chave inteira
    bate; senão None (reconstruir)."""
    try:
        data = json.loads(_entry_file(folder, stamp).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict) or any(data.get(k) != v for k, v in stamp.items()) or \
            not isinstance(data.get("nodes"), list) or not isinstance(data.get("code"), (str, type(None))):
        return None
    return data["nodes"], data.get("code")


def write_index(folder, stamp, nodes, code=None):
    """Escrita atômica (temporário na mesma pasta + os.replace): duas perguntas ao mesmo tempo não corrompem."""
    try:
        for part in reversed([folder, *folder.parents]):  # toda pasta que o cache cria nasce só do dono
            if not part.exists():
                part.mkdir(mode=0o700)
        fd, tmp = tempfile.mkstemp(prefix=".ask-", suffix=".tmp", dir=str(folder))
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as fh:
                json.dump(dict(stamp, nodes=nodes, code=code), fh, ensure_ascii=False, separators=(",", ":"))
            os.replace(tmp, _entry_file(folder, stamp))
        except BaseException:
            with contextlib.suppress(OSError):
                os.unlink(tmp)
            raise
    except OSError:
        pass  # sem cache gravável, o ask responde do mesmo jeito


def parse_file(path, name):
    """(os digests dos nós de um arquivo, None), pelo parse do kg_query (Corpus.add); o que não parseia dá ([], código)."""
    corpus = kg_query.Corpus()
    try:
        corpus.add(name, path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError) as exc:
        return [], f"io.{type(exc).__name__}"
    if corpus.unreadable:
        return [], corpus.unreadable[0]["code"]
    gone = {e["to"] for e in corpus.edges if e["edge_type"] == "SUPERSEDES" and e["scope"] == "internal"}
    return [digest(k[1], corpus.nodes[k], k in gone) for k in corpus.order], None


def load_entries(sources, use_cache=True):
    """[(grafo exibido, digest do nó)] de todas as fontes [(prefixo ou None, pasta)], na ordem das fontes e do corpus.
    Com o cache, só o arquivo cuja chave (caminho, tamanho, mtime_ns, versão) mudou é relido."""
    return _load(sources, use_cache)[0]


def _load(sources, use_cache=True, unread=None):
    """(as entradas de load_entries, e os trechos [(caminho, início, fim)] de cada arquivo nelas): o cache de vetores
    é por arquivo, como o índice. A lista unread, se dada, ganha {graph, code} do que não se leu."""
    folder = cache_dir() if use_cache else None
    entries, spans = [], []
    for prefix, root in sources:
        base, missed = pathlib.Path(root), []
        for name in graph_names(root, missed):
            path = base / name
            try:
                path.open("rb").close()  # o cache não responde por um arquivo que esta pessoa não pode mais ler
                stamp = _stamp(path)
            except OSError as exc:
                missed.append((name, f"io.{type(exc).__name__}"))
                continue
            hit = read_index(folder, stamp) if folder is not None else None
            nodes, code = hit if hit is not None else parse_file(path, name)
            if hit is None and folder is not None and not (code or "").startswith("io."):
                write_index(folder, stamp, nodes, code)
            if code:
                missed.append((name, code))
            shown = f"{prefix}:{name}" if prefix else name
            spans.append((path, len(entries), len(entries) + len(nodes)))
            entries.extend((shown, d) for d in nodes)
        if unread is not None:
            for n, c in sorted(missed):  # o nome pode ter byte fora do UTF-8, que o print recusaria
                n = (f"{prefix}:{n}" if prefix else n).encode("utf-8", "backslashreplace").decode("utf-8")
                unread.append({"graph": n, "code": c})
    return entries, spans


FIELDS = ("label", "id", "narrative")


class Stats:
    """O que o BM25F precisa do corpus lido: N, o df de cada termo da pergunta e o tamanho médio de cada campo."""

    def __init__(self, entries, terms):
        self.n = len(entries)
        self.df = dict.fromkeys(terms, 0)
        total = dict.fromkeys(FIELDS, 0)
        for _graph, d in entries:
            seen = set()
            for f in FIELDS:
                tf = d["f_" + f]
                total[f] += sum(tf.values())
                seen.update(t for t in terms if t in tf)
            for t in seen:
                self.df[t] += 1
        self.avg = {f: (total[f] / self.n if self.n else 0.0) or 1.0 for f in FIELDS}

    def idf(self, t):
        df = self.df.get(t, 0)
        return math.log(1 + (self.n - df + 0.5) / (df + 0.5))


def rare_terms(terms, stats, k=RARE_K):
    """Os k termos de maior idf da pergunta, na ordem dela (no empate do idf, a ordem da pergunta decide). Com k 0,
    ou com até k termos, todos. O termo que nenhum nó tem conta como raro: ele pesa na confiança e não casa nada."""
    if not k or len(terms) <= k:
        return list(terms)
    keep = sorted(range(len(terms)), key=lambda i: (-stats.idf(terms[i]), i))[:k]
    return [terms[i] for i in sorted(keep)]


def bm25f(terms, d, stats):
    """O escore BM25F do nó (0 quando nenhum termo casa), já com o peso do tipo e do estado."""
    value = 0.0
    lens = {f: sum(d["f_" + f].values()) for f in FIELDS}
    for t in terms:
        tf = sum(WEIGHTS[f] * d["f_" + f].get(t, 0) / (1 - B + B * lens[f] / stats.avg[f]) for f in FIELDS)
        if tf:
            value += stats.idf(t) * tf * (K1 + 1) / (K1 + tf)
    if not value:
        return 0.0
    value *= TYPE_WEIGHTS.get(d["node_type"], TYPE_OTHER)
    if d["status"] in ("superseded", "refuted") or d.get("superseded"):
        value *= DEAD_WEIGHT
    return value


def rank(entries, terms, intent=None, stats=None):
    """Os candidatos ordenados, do melhor para o pior: [(escore, grafo, digest, confiança)].

    Com a intenção de decisão, o nó decision tem o escore multiplicado por INTENT_DECISION_WEIGHT. A confiança é o
    escore sobre o maior possível para a pergunta, (k1 + 1) vezes a soma do idf, vezes o peso da intenção quando ela
    vale: de 0 a 1, e sai do mesmo escore que ordena, então nunca sobe ao descer na lista."""
    stats = stats or Stats(entries, terms)
    mass = sum(stats.idf(t) for t in terms) or 1.0
    boost = INTENT_DECISION_WEIGHT if intent == "decision" else 1.0
    top = (K1 + 1) * mass * boost
    out = []
    for graph, d in entries:
        value = bm25f(terms, d, stats)
        if value > 0:
            if d["node_type"] == "decision":
                value *= boost
            out.append((value, graph, d, value / top))
    out.sort(key=lambda r: (-r[0], r[1], r[2]["id"]))
    return out


def answer_text(d, graph):
    lines = [_cut(d["label"], LABEL_MAX) or d["id"]]
    seal = d["seal"]
    if seal and seal.get("chosen"):
        lines.append("Maestro's seal ({date}), chosen: «{c}»".format(date=seal.get("date") or "no date",
                                                                   c=_cut(seal["chosen"], LABEL_MAX)))
    lines.append(" · ".join(x for x in (d["date"], d["id"], graph) if x))
    return "\n".join(lines)


# abaixo disto, rc 1 e answer vazio. Escolhido nas mesmas 60 perguntas de desenvolvimento em que é medido (2026-12-17),
# então é otimista: o piso que dá 18 de 20 abstenções certas nas perguntas sem resposta com o maior acerto entre os 3,
# no vão entre as confianças 0,2521 e 0,2690 observadas. Ele se abstém em 26 das 40 perguntas com resposta, e fica até
# existir um sinal de abstenção melhor
CONFIDENCE_FLOOR = 0.2606


def _shown(conf):
    """A confiança exibida: 4 casas, arredondada para baixo, para nunca aparecer acima do valor que decidiu (a
    resposta no piso não aparece abaixo dele, e a ordem não se inverte)."""
    return math.floor(conf * 10000) / 10000


def _fill(res, rows, limit, with_ce=False):
    """Preenche a resposta a partir das linhas [(escore, grafo, digest, confiança, ce)]; a 1ª é a resposta. Sem
    with_ce, a saída é a do BM25F de sempre; com ele, cada item ganha rerank_score (o ce, ou None)."""
    _value, graph, d, conf, ce = rows[0]
    res.update(answer=answer_text(d, graph), node_id=d["id"], graph=graph, node_type=d["node_type"],
               status=d["status"], date=d["date"], seal=d["seal"], confidence=_shown(conf))
    # cada alternativa traz a confiança dela, pela mesma fórmula e na mesma escala da 1ª; o score é o escore BM25F
    res["alternatives"] = [{"node_id": a["id"], "graph": g, "label": _cut(a["label"], ALT_LABEL_MAX),
                            "score": round(v, 3), "date": a["date"], "confidence": _shown(c)}
                           for v, g, a, c, _ce in rows[1:1 + limit]]
    if with_ce:
        res["rerank_score"] = ce
        for alt, row in zip(res["alternatives"], rows[1:1 + limit]):
            alt["rerank_score"] = row[4]


class RerankFailure(Exception):
    """A reordenação não serve: o status diz por quê, e o BM25F responde."""

    def __init__(self, status):
        super().__init__(status)
        self.status = status


def _has_af_unix():
    """O socket Unix existe neste Python? (no CPython do Windows, não)"""
    return hasattr(socket, "AF_UNIX")


def _rerank_request(question, ranked, req_id):
    """O pedido em bytes (uma linha): os até RERANK_MAX_CANDIDATES primeiros do BM25F, na ordem dele; o fim da lista
    sai até o pedido caber em RERANK_REQUEST_MAX."""
    cands = [{"id": d["id"], "graph": g, "text": d.get("text") or ""}
             for _v, g, d, _c in ranked[:RERANK_MAX_CANDIDATES]]
    while True:
        body = json.dumps({"v": RERANK_PROTOCOL, "op": "rerank", "id": req_id, "deadline_ms": RERANK_DEADLINE_MS,
                           "question": question, "top": RERANK_TOP, "candidates": cands},
                          ensure_ascii=False, separators=(",", ":")).encode("utf-8") + b"\n"
        if len(body) <= RERANK_REQUEST_MAX:
            return body
        if not cands:
            raise RerankFailure("too_large")
        cands.pop()


def _rerank_exchange(path, body, deadline):
    """Uma troca no socket Unix: manda o pedido e devolve a linha da resposta, sem o «\\n». Cada operação recebe só o
    tempo que falta até o deadline (time.monotonic), então o teto vale do connect ao último byte."""
    def left():
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise RerankFailure("timeout")
        return remaining

    sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        sock.settimeout(left())
        sock.connect(path)
        view = memoryview(body)
        while view:
            sock.settimeout(left())
            view = view[sock.send(view):]
        buf = bytearray()
        while True:
            sock.settimeout(left())
            chunk = sock.recv(65536)
            if not chunk:
                raise RerankFailure("malformed")  # fechou antes do fim da linha
            buf += chunk
            end = buf.find(b"\n")
            if end > RERANK_RESPONSE_MAX or (end < 0 and len(buf) > RERANK_RESPONSE_MAX):
                raise RerankFailure("malformed")
            if end >= 0:
                return bytes(buf[:end])
    finally:
        sock.close()


def _is_score(x):
    return isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(x)


def _rerank_parse(raw, req_id, ranked):
    """Valida a resposta e devolve (as linhas, o server, quantos ids saíram). As linhas são (escore, grafo, digest,
    confiança, ce) do resultado do BM25F, na ordem do serviço, e depois o resto do BM25F na ordem dele (ce None)."""
    try:
        msg = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, ValueError):
        raise RerankFailure("malformed") from None
    if not isinstance(msg, dict) or type(msg.get("v")) is not int or msg["v"] != RERANK_PROTOCOL \
            or msg.get("id") != req_id:
        raise RerankFailure("malformed")
    if msg.get("ok") is False:
        raise RerankFailure("busy" if msg.get("error") == "busy" else "server_error")
    items = msg.get("ranked")
    if msg.get("ok") is not True or not isinstance(items, list) or len(items) > RERANK_TOP:
        raise RerankFailure("malformed")
    where = {(g, d["id"]): i for i, (_v, g, d, _c) in enumerate(ranked)}
    picked, seen, dropped = [], set(), 0
    for it in items:
        if not isinstance(it, dict) or not isinstance(it.get("id"), str) or not isinstance(it.get("graph"), str) \
                or not _is_score(it.get("ce")):
            raise RerankFailure("malformed")
        key = (it["graph"], it["id"])
        if key in seen:
            raise RerankFailure("malformed")
        seen.add(key)
        if key not in where:  # fora do resultado do BM25F (o índice do serviço está velho, ou o id não existe)
            dropped += 1
            continue
        picked.append((where[key], float(it["ce"])))
    if not picked:
        raise RerankFailure("stale")
    used = {i for i, _ce in picked}
    rows = [ranked[i] + (ce,) for i, ce in picked] + [r + (None,) for i, r in enumerate(ranked) if i not in used]
    server = msg.get("server") if isinstance(msg.get("server"), str) else None
    return rows, server, dropped


def rerank(question, ranked, path):
    """(as linhas reordenadas, ou None, e o dicionário "rerank" do JSON). Nunca levanta: toda falha devolve None com
    o status, e o BM25F responde."""
    info = {"status": "ok", "ms": None, "server": None, "dropped": 0}
    if not _has_af_unix():
        info["status"] = "unsupported"
        return None, info
    start = time.monotonic()
    rows = None
    try:
        req_id = uuid.uuid4().hex
        body = _rerank_request(question, ranked, req_id)
        raw = _rerank_exchange(path, body, start + RERANK_TIMEOUT_S)
        rows, info["server"], info["dropped"] = _rerank_parse(raw, req_id, ranked)
    except RerankFailure as exc:
        info["status"] = exc.status
    except FileNotFoundError:
        info["status"] = "absent"
    except ConnectionRefusedError:
        info["status"] = "refused"
    except PermissionError:
        info["status"] = "denied"
    except (socket.timeout, TimeoutError):
        info["status"] = "timeout"
    except Exception:  # noqa: BLE001 -- o cliente nunca derruba o kg_ask
        info["status"] = "server_error"
    info["ms"] = int((time.monotonic() - start) * 1000)
    return rows, info


# ---------------------------------------------------------------- vetores, RRF e o cross-encoder local (opcionais)
_MEMO = {"embedder": None, "cross_encoder": None, "vectors": {}}
VECTOR_MEMO_MAX = 50000


def _kg_vector():
    import kg_vector  # o extra é opcional: só quem liga --vectors ou --local-rerank chega aqui
    return kg_vector


def _embedder():
    """O embedder do extra vector, carregado uma vez por processo. kg_vector.Unavailable sem o extra ou o modelo."""
    if _MEMO["embedder"] is None:
        _MEMO["embedder"] = _kg_vector().Embedder()
    return _MEMO["embedder"]


def _model_tag(kg_vector):
    sp = kg_vector.spec(kg_vector.DEFAULT_MODEL)
    raw = "|".join((kg_vector.DEFAULT_MODEL, sp["revision"], sp["files"][sp["onnx"]]))
    return hashlib.sha256(raw.encode()).hexdigest()[:12]


def _vector_file(folder, path, tag):
    return folder / (hashlib.sha256(str(path.resolve()).encode("utf-8")).hexdigest() + f".vec-{tag}.npz")


def _read_vectors(np, file, dim):
    """{sha do texto: vetor} de um arquivo do cache de vetores, ou {} se ele não existe ou não confere."""
    try:
        with np.load(file, allow_pickle=False) as z:
            shas, vecs = z["shas"], z["vectors"]
    except (OSError, ValueError, KeyError, EOFError, zipfile.BadZipFile):
        return {}
    if shas.ndim != 1 or shas.dtype.kind != "U" or vecs.dtype != np.float32 or vecs.shape != (len(shas), dim) \
            or not np.isfinite(vecs).all():
        return {}
    return dict(zip(shas.tolist(), vecs))


def _write_vectors(np, file, shas, vecs):
    """Escrita atômica, como o índice: temporário na mesma pasta e os.replace."""
    folder = file.parent
    try:
        for part in reversed([folder, *folder.parents]):
            if not part.exists():
                part.mkdir(mode=0o700)
        fd, tmp = tempfile.mkstemp(prefix=".ask-", suffix=".tmp", dir=str(folder))
        try:
            with os.fdopen(fd, "wb") as fh:
                np.savez(fh, shas=np.array(shas, dtype=str), vectors=vecs)
            os.replace(tmp, file)
        except BaseException:
            with contextlib.suppress(OSError):
                os.unlink(tmp)
            raise
    except OSError:
        pass  # sem cache gravável, o vetor é refeito na próxima


def node_vectors(entries, spans, use_cache=True, embed_max=None, build=False):
    """(a matriz dos vetores das entradas, a máscara de quem tem texto, quantos foram embutidos agora). O vetor vem da
    memória do processo, do cache por arquivo de grafo (pelo sha do texto) ou é embutido agora. Sem build, mais de
    embed_max por embutir levanta _VectorSkip("index_missing"), antes de embutir qualquer um."""
    kg_vector = _kg_vector()
    emb = _embedder()
    np = emb.np
    memo = _MEMO["vectors"]
    folder = cache_dir() if use_cache else None
    tag = _model_tag(kg_vector)
    limit = EMBED_MAX if embed_max is None else embed_max
    mat = np.zeros((len(entries), emb.dim), dtype=np.float32)
    has = np.zeros(len(entries), dtype=bool)
    plan = []  # (arquivo do cache, [(posição, sha, texto)], {sha: vetor} do arquivo)
    missing = 0
    for path, start, end in spans:
        items = []
        for i in range(start, end):
            text = entries[i][1].get("text") or ""
            if text:
                items.append((i, kg_vector.text_sha(text), text))
        if not items:
            continue
        file = _vector_file(folder, path, tag) if folder is not None else None
        stored = {}
        # Lê (e depois regrava) o arquivo quando algum texto falta na memória do processo, ou
        # quando o arquivo não existe (apagado com o processo quente, ou grafo novo cujos
        # textos já estão na memória). Com tudo na memória e o arquivo no disco, regravá-lo a
        # cada pergunta só custaria escrita (achados da revisão de 2026-12-19).
        checked = file is not None and (any(sha not in memo for _i, sha, _t in items)
                                        or not file.exists())
        if checked:
            stored = _read_vectors(np, file, emb.dim)
        missing += sum(1 for _i, sha, _t in items if sha not in memo and sha not in stored)
        plan.append((file, items, stored, checked))
    if missing > limit and not build:
        raise _VectorSkip("index_missing", missing)
    todo = sorted({(sha, t) for _f, items, stored, _c in plan for _i, sha, t in items
                   if sha not in memo and sha not in stored})
    fresh = dict(zip([sha for sha, _t in todo], emb.embed([t for _sha, t in todo]))) if todo else {}
    for file, items, stored, checked in plan:
        for i, sha, _t in items:
            v = memo.get(sha)
            if v is None:
                v = stored.get(sha)
                if v is None:
                    v = fresh[sha]
            mat[i] = v
            has[i] = True
        shas = [sha for _i, sha, _t in items]
        if checked and set(shas) != set(stored):
            _write_vectors(np, file, shas, mat[[i for i, _s, _t in items]])
    if len(memo) < VECTOR_MEMO_MAX:
        for _file, items, _stored, _c in plan:
            for i, sha, _t in items:
                memo.setdefault(sha, mat[i].copy())
    return mat, has, len(todo)


class _VectorSkip(Exception):
    def __init__(self, status, missing=0):
        super().__init__(status)
        self.status, self.missing = status, missing


def vector_order(question, entries, spans, use_cache=True, embed_max=None):
    """(as posições das entradas, do maior cosseno ao menor, até RRF_DEPTH, ou None, e o dicionário "vector" do JSON).
    Nunca levanta: sem o extra, sem o modelo ou com o índice por fazer, devolve None com o status."""
    info = {"status": "ok", "ms": None, "model": None, "embedded_now": 0}
    start = time.monotonic()
    order = None
    try:
        kg_vector = _kg_vector()
        info["model"] = kg_vector.DEFAULT_MODEL
        mat, has, info["embedded_now"] = node_vectors(entries, spans, use_cache, embed_max)
        np = _embedder().np
        q = _embedder().embed([question])[0]
        sims = np.where(has, mat @ q, -2.0)  # o nó sem texto vai para o fim, como no kg_vector
        order = [int(i) for i in np.argsort(-sims, kind="stable")[:RRF_DEPTH] if has[i]]
    except _VectorSkip as exc:
        info["status"] = exc.status
        info["missing"] = exc.missing
    except ImportError:
        info["status"] = "unavailable"
    except Exception as exc:  # noqa: BLE001 -- o vetor nunca derruba o kg_ask
        info["status"] = "unavailable" if type(exc).__name__ == "Unavailable" else "error"
    info["ms"] = int((time.monotonic() - start) * 1000)
    return order, info


def rrf_fuse(ranked, vec_positions, entries, k=RRF_K, depth=RRF_DEPTH):
    """A fusão por RRF das duas listas: os até depth primeiros do léxico (as linhas de rank) e as posições das entradas
    na ordem do cosseno. Cada lista soma 1/(k + posição) ao nó; a ordem é a soma, e no empate o grafo e o id. O nó que
    só o vetor trouxe entra com escore e confiança léxicos 0 (ou os dele, se está mais abaixo na lista léxica). Depois
    da fusão, vem o resto da lista léxica, na ordem dela."""
    lexical = {(g, d["id"]): (v, g, d, c) for v, g, d, c in ranked}
    fused, rows = {}, {}
    for r, row in enumerate(ranked[:depth]):
        key = (row[1], row[2]["id"])
        fused[key] = fused.get(key, 0.0) + 1.0 / (k + r + 1)
        rows[key] = row
    for r, i in enumerate(vec_positions[:depth]):
        graph, d = entries[i]
        key = (graph, d["id"])
        fused[key] = fused.get(key, 0.0) + 1.0 / (k + r + 1)
        rows.setdefault(key, lexical.get(key, (0.0, graph, d, 0.0)))
    order = sorted(fused, key=lambda key: (-fused[key], key[0], key[1]))
    return [rows[key] for key in order] + [row for row in ranked if (row[1], row[2]["id"]) not in fused]


def _ce_dir():
    base = os.environ.get("KG_SSOT_MODEL_DIR") or pathlib.Path.home() / ".cache" / "kg-ssot" / "models"
    return pathlib.Path(base) / CROSS_ENCODER["name"] / CROSS_ENCODER["revision"]


def fetch_cross_encoder(base=None, opener=None):
    """Baixa o que falta dos arquivos fixados de CROSS_ENCODER para _ce_dir() (ou base/<nome>/<revisão>), conferindo o
    sha256 antes de pôr no lugar, pela URL e pelo erro do kg_vector. Devolve (pasta, baixados). O kg_vector não muda:
    ele está no fecho do gate, e o download do cross-encoder não decide veredito."""
    import hashlib as _h
    import http.client
    import urllib.request
    kg_vector = _kg_vector()
    opener = opener or urllib.request.urlopen
    d = (pathlib.Path(base) / CROSS_ENCODER["name"] / CROSS_ENCODER["revision"]) if base else _ce_dir()
    got = []
    for file, digest in CROSS_ENCODER["files"].items():
        p = d / file
        if p.is_file() and kg_vector._sha256(p) == digest:
            continue
        url = kg_vector.URL.format(repo=CROSS_ENCODER["repo"], revision=CROSS_ENCODER["revision"], file=file)
        p.parent.mkdir(parents=True, exist_ok=True)  # o onnx mora numa subpasta (onnx/)
        fd, tmp = tempfile.mkstemp(dir=p.parent, prefix=f".{p.name}.")
        try:
            h = _h.sha256()
            with os.fdopen(fd, "wb") as out, opener(url, timeout=60) as resp:
                for block in iter(lambda: resp.read(1 << 20), b""):
                    h.update(block)
                    out.write(block)
            if h.hexdigest() != digest:
                raise kg_vector.Unavailable(f"{file} downloaded from {url} does not match the pinned sha256")
            os.replace(tmp, p)
            got.append(file)
        except (OSError, http.client.HTTPException) as exc:  # o IncompleteRead da resposta cortada não é OSError
            raise kg_vector.Unavailable(f"could not download {url}: {exc}") from None
        finally:
            if os.path.exists(tmp):
                os.unlink(tmp)
    return d, got


def _cross_encoder():
    """(o tokenizador, a sessão, os nomes das entradas, numpy) do cross-encoder, carregado uma vez por processo e com o
    sha256 de cada arquivo conferido. kg_vector.Unavailable sem o extra ou o modelo."""
    if _MEMO["cross_encoder"] is None:
        kg_vector = _kg_vector()
        np, ort, tokenizers = kg_vector._deps()
        d = _ce_dir()
        for file, digest in CROSS_ENCODER["files"].items():
            if not (d / file).is_file() or kg_vector._sha256(d / file) != digest:
                raise kg_vector.Unavailable(f"cross-encoder {CROSS_ENCODER['name']} is not in {d} with the pinned "
                                            f"sha256 ({file})")
        tok = tokenizers.Tokenizer.from_file(str(d / "tokenizer.json"))
        tok.enable_truncation(max_length=CE_MAX_TOKENS)
        tok.enable_padding()
        opts = ort.SessionOptions()
        opts.log_severity_level = 3
        sess = ort.InferenceSession(str(d / CROSS_ENCODER["onnx"]), opts, providers=["CPUExecutionProvider"])
        _MEMO["cross_encoder"] = (tok, sess, {i.name for i in sess.get_inputs()}, np)
    return _MEMO["cross_encoder"]


def ce_scores(question, texts):
    """O escore do cross-encoder (logit) de cada par (pergunta, texto)."""
    tok, sess, inputs, np = _cross_encoder()
    enc = tok.encode_batch([(question, t) for t in texts])
    feed = {"input_ids": np.array([e.ids for e in enc], dtype=np.int64),
            "attention_mask": np.array([e.attention_mask for e in enc], dtype=np.int64)}
    if "token_type_ids" in inputs:
        feed["token_type_ids"] = np.array([e.type_ids for e in enc], dtype=np.int64)
    return [float(x) for x in sess.run(None, feed)[0].reshape(-1).tolist()]


def local_rerank(question, rows, depth=CE_DEPTH):
    """(as linhas com as depth primeiras reordenadas pelo cross-encoder, ou None, e o dicionário "local_rerank"). As
    linhas são (escore, grafo, digest, confiança); as que saem ganham o ce (None da depth+1ª em diante). No empate do
    ce, vale a ordem que chegou. Nunca levanta."""
    info = {"status": "ok", "ms": None, "model": CROSS_ENCODER["name"], "depth": 0}
    start = time.monotonic()
    out = None
    try:
        head = rows[:depth]
        info["depth"] = len(head)
        ce = ce_scores(question, [r[2].get("text") or r[2].get("label") or r[2]["id"] for r in head])
        order = sorted(range(len(head)), key=lambda i: (-ce[i], i))
        out = [head[i][:4] + (ce[i],) for i in order] + [r[:4] + (None,) for r in rows[depth:]]
    except ImportError:
        info["status"] = "unavailable"
    except Exception as exc:  # noqa: BLE001 -- o reordenador nunca derruba o kg_ask
        info["status"] = "unavailable" if type(exc).__name__ == "Unavailable" else "error"
    info["ms"] = int((time.monotonic() - start) * 1000)
    return out, info


def index_vectors(sources):
    """Embute o que falta no cache de vetores de todos os grafos das fontes (sem teto). {nodes, embedded_now}."""
    unread = []
    entries, spans = _load(sources, True, unread)
    _mat, has, done = node_vectors(entries, spans, True, build=True)
    return dict({"nodes": int(has.sum()), "embedded_now": done}, **({"unreadable": unread} if unread else {}))


def _env_on(name):
    return os.environ.get(name, "").strip().lower() in ("1", "true", "yes", "on")


def retrieve(question, sources, use_cache=True, rare_k=RARE_K):
    """O léxico: {terms, intent, used (os termos que pontuam), unmatched (os de used sem correspondência), entries, spans,
    ranked, unreadable}. ranked são as linhas de rank sobre os termos raros."""
    terms, intent = parse_question(question)
    out = {"terms": terms, "intent": intent, "used": [], "unmatched": [], "entries": [], "spans": [], "ranked": [],
           "unreadable": []}
    if not terms:
        return out
    entries, spans = _load(sources, use_cache, out["unreadable"])
    stats = Stats(entries, terms)
    used = rare_terms(terms, stats, rare_k)
    out.update(used=used, unmatched=[t for t in used if not stats.df[t]], entries=entries, spans=spans, ranked=rank(entries, used, intent, stats))
    return out


def candidates(question, ctx, use_cache=True, vectors=False, rerank_local=False, embed_max=None):
    """A lista final, depois do léxico: (linhas (escore, grafo, digest, confiança, ce), o caminho, {vector,
    local_rerank}). Com vectors, a fusão RRF do léxico com o vizinho por embedding; com rerank_local, o cross-encoder
    nas CE_DEPTH primeiras. Toda falha cai no passo anterior, com o status no dicionário."""
    rows, path, infos = ctx["ranked"], "bm25f", {}
    if vectors:
        order, infos["vector"] = vector_order(question, ctx["entries"], ctx["spans"], use_cache, embed_max)
        if order is not None:
            rows, path = rrf_fuse(ctx["ranked"], order, ctx["entries"]), "rrf"
    out = [r + (None,) for r in rows]
    if rerank_local:
        reranked, infos["local_rerank"] = local_rerank(question, rows)
        if reranked is not None:
            out, path = reranked, path + "+ce"
    return out, path, infos


def ask(question, sources, limit=3, use_cache=True, rerank_socket=None, rare_k=RARE_K, vectors=False,
        rerank_local=False, embed_max=None):
    """A resposta (o dicionário do JSON) e o rc: 0 respondeu, 1 sem termo, sem nó ou abaixo do piso, 2 nenhum nó pôde
    ser lido. Sem as opções, é
    o BM25F sobre os termos raros, sem campo novo. Com rerank_socket, o serviço reordena. Com vectors e/ou
    rerank_local, a lista sai da fusão e/ou do cross-encoder local; o rc e o piso seguem o 1º do léxico. Toda falha
    cai no caminho anterior, com uma linha no stderr."""
    res, rc, ranked, ctx = _ask_bm25f(question, sources, limit, use_cache, rare_k)
    if vectors or rerank_local:
        res["retrieval"] = "bm25f"
        skipped = {"status": "skipped", "ms": None}
        if vectors:
            res["vector"] = dict(skipped)
        if rerank_local:
            res["local_rerank"] = dict(skipped)
        if rc != 0:
            return res, rc
        rows, path, infos = candidates(question, ctx, use_cache, vectors, rerank_local, embed_max)
        res.update(infos)
        for key, what in (("vector", "vectors"), ("local_rerank", "local rerank")):
            if key in infos and infos[key]["status"] != "ok":
                print(f"kg_ask: {what} unavailable ({infos[key]['status']}); answered without it", file=sys.stderr)
        _fill(res, rows, limit, with_ce=path.endswith("+ce"))
        res["retrieval"] = path
        res["gate_confidence"] = _shown(ranked[0][3])
        return res, rc
    if not rerank_socket:
        return res, rc
    info = {"status": "skipped", "ms": None, "server": None, "dropped": 0}
    retrieval = "bm25f"
    if rc == 0:
        rows, info = rerank(question, ranked, rerank_socket)
        if rows is not None:
            _fill(res, rows, limit, with_ce=True)
            retrieval = "rerank"
        else:
            print(f"kg_ask: rerank unavailable ({info['status']}); answered with BM25F", file=sys.stderr)
    res["retrieval"] = retrieval
    res["rerank"] = info
    return res, rc


def _ask_bm25f(question, sources, limit, use_cache, rare_k=RARE_K):
    """O BM25F puro sobre os termos raros: (a resposta, o rc, os candidatos ordenados, o contexto de retrieve)."""
    ctx = retrieve(question, sources, use_cache, rare_k)
    terms, intent, ranked = ctx["terms"], ctx["intent"], ctx["ranked"]
    res = {"schema_version": SCHEMA_VERSION, "question": question, "terms": terms, "intent": intent,
           "answer": "", "node_id": None, "graph": None, "node_type": None, "status": None, "date": None,
           "seal": None, "alternatives": [], "confidence": 0.0}
    if not terms:  # conversa sem assunto («o que é isso aí?»): não há o que buscar, e não é erro de quem chama
        res["message"] = "the question has no searchable term (only stopwords or intent words)"
        return res, 1, [], ctx
    if ctx["used"] != terms:  # campo novo só quando os termos raros não são todos: a saída curta fica a de antes
        res["rare_terms"] = ctx["used"]
    if ctx["unmatched"]:
        res["unmatched_terms"] = ctx["unmatched"]
    unread, missed = ctx["unreadable"], ""
    if unread:
        res["unreadable"] = unread
        missed = f"; {len(unread)} graph(s) or folder(s) could not be read"
        if not ctx["entries"]:  # nada foi lido: não dá para dizer que o corpus não tem a resposta
            res["message"] = res["error"] = "no node could be read" + missed
            return res, 2, ranked, ctx
    if not ranked:
        res["message"] = "no node matches the question" + missed
        return res, 1, ranked, ctx
    conf = ranked[0][3]
    if conf < CONFIDENCE_FLOOR:
        res["message"] = "no node matches the question with enough confidence (best {c} < {f})".format(
            c=_shown(conf), f=CONFIDENCE_FLOOR) + missed
        return res, 1, ranked, ctx
    _fill(res, [r + (None,) for r in ranked[:1 + limit]], limit)
    return res, 0, ranked, ctx


def unread_line(unread, most=5):
    names = [f"{u['graph']} ({u['code']})" for u in unread[:most]] + ([f"and {len(unread) - most} more"] if len(unread) > most else [])
    return "could not be read, so the answer may be incomplete: " + ", ".join(names)


def human(res):
    gone = ["not found in any node's label, id or narrative: " + ", ".join(res["unmatched_terms"])] if res.get("unmatched_terms") else []
    if res.get("unreadable"):
        gone.append(unread_line(res["unreadable"]))
    if not res["node_id"]:
        return "\n".join(["{msg} (terms: {t})".format(msg=res.get("message", "no node matches the question"),
                                                      t=", ".join(res["terms"]))] + gone)
    lines = [res["answer"], "confidence {c}".format(c=res["confidence"])] + gone
    if res["alternatives"]:
        lines.append("Also:")
        lines += ["  - {id} ({g}, {d}): {l}".format(id=a["node_id"], g=a["graph"], d=a["date"] or "no date",
                                                    l=a["label"]) for a in res["alternatives"]]
    return "\n".join(lines)


class _Parser(argparse.ArgumentParser):
    def error(self, message):
        raise UsageError(message)


def _wants_json(argv):
    """O --format json pedido antes do --: o erro de uso sai em JSON também, mesmo quando o argparse não terminou."""
    head = argv[:argv.index("--")] if "--" in argv else argv
    return "--format=json" in head or any(a == "--format" and b == "json" for a, b in zip(head, head[1:]))


def main(argv=None):
    argv = sys.argv[1:] if argv is None else list(argv)
    as_json = _wants_json(argv)
    ap = _Parser(prog="kg_ask.py", description="Short answer to a question about the graph, citing the node. "
                 "Put the question after -- when it may start with a dash: kg_ask.py [options] -- \"<question>\".")
    ap.add_argument("question", nargs="?")
    ap.add_argument("--root", default=".", help="folder whose graphs are read (the kg_query.py rule); default: .")
    ap.add_argument("--with", action="append", default=[], dest="withs", metavar="PREFIX=FOLDER",
                    help="also read every graph under FOLDER, shown as PREFIX:<path> (repeatable)")
    ap.add_argument("--limit", type=int, default=3, help="how many alternatives to list (0 to 50; default 3)")
    ap.add_argument("--format", choices=("human", "json"), default="human")
    ap.add_argument("--no-cache", action="store_true", help="parse every graph again and do not touch the cache")
    ap.add_argument("--rerank-socket", metavar="PATH", default=None,
                    help=f"local Unix socket of a rerank service (or ${RERANK_ENV}; the option wins; no default); "
                    f"any failure, or no answer within {RERANK_TIMEOUT_S:g} s, falls back to plain BM25F")
    ap.add_argument("--rare-terms", type=int, default=None, metavar="K",
                    help=f"score with only the K question terms of highest idf (or ${RARE_ENV}; default {RARE_K}, "
                    "every term, the scoring of 4.80.0)")
    ap.add_argument("--vectors", action="store_true",
                    help=f"also fuse (RRF) the nearest nodes by local embedding (or ${VECTORS_ENV}=1); needs the "
                    "vector extra and its model; any failure falls back to the lexical list")
    ap.add_argument("--local-rerank", action="store_true",
                    help=f"reorder the first {CE_DEPTH} with a local cross-encoder (or ${LOCAL_RERANK_ENV}=1); "
                    "needs the vector extra and the cross-encoder files; any failure falls back")
    ap.add_argument("--index-vectors", action="store_true",
                    help="embed every node of the graphs into the vector cache and exit (no question)")
    ap.add_argument("--fetch-cross-encoder", action="store_true",
                    help="download the pinned cross-encoder of --local-rerank into $KG_SSOT_MODEL_DIR (default "
                    ".cache/kg-ssot/models in the home folder), checking each sha256, and exit (no question)")
    try:
        args = ap.parse_args(argv)
        if not 0 <= args.limit <= 50:
            raise UsageError("--limit takes 0 to 50")
        rare_k = args.rare_terms
        if rare_k is None and os.environ.get(RARE_ENV, "").strip():
            try:
                rare_k = int(os.environ[RARE_ENV])
            except ValueError:
                raise UsageError(f"${RARE_ENV} takes a whole number") from None
        rare_k = RARE_K if rare_k is None else rare_k
        if not 0 <= rare_k <= 50:
            raise UsageError("--rare-terms takes 0 to 50")
        if args.fetch_cross_encoder:
            if args.question is not None or args.index_vectors:
                raise UsageError("--fetch-cross-encoder takes no question and no --index-vectors")
            try:
                d, got = fetch_cross_encoder()
            except Exception as exc:  # noqa: BLE001  # o disco que não deixa gravar também é rc 2, nunca o rc 1
                if type(exc).__name__ != "Unavailable" and not isinstance(exc, OSError):
                    raise
                raise UsageError(str(exc)) from None
            print(json.dumps({"dir": str(d), "downloaded": got}) if args.format == "json" else
                  f"cross-encoder {CROSS_ENCODER['name']} in {d}: {len(got)} file(s) downloaded now")
            return 0
        if args.question is None and not args.index_vectors:
            raise UsageError("the question is required (put it after --)")
        if not pathlib.Path(args.root).is_dir():
            raise UsageError(f"--root {args.root} is not a directory")
        sources = [(None, args.root)]
        for w in args.withs:
            try:
                sources.append(kg_query.with_spec(w))
            except ValueError as exc:
                raise UsageError(str(exc)) from None
        if args.index_vectors:
            try:
                stats = index_vectors(sources)
            except ImportError as exc:
                raise UsageError(f"the vectors need the vector extra ({exc.name or exc})") from None
            except Exception as exc:  # noqa: BLE001
                if type(exc).__name__ != "Unavailable":
                    raise
                raise UsageError(str(exc)) from None
            if stats.get("unreadable"):
                print("kg_ask: " + unread_line(stats["unreadable"]).replace(", so the answer may be incomplete", ""), file=sys.stderr)
            print(json.dumps(stats) if args.format == "json" else
                  "vector cache: {nodes} node(s), {embedded_now} embedded now".format(**stats))
            return 2 if stats.get("unreadable") and not stats["nodes"] else 0
        sock_path = args.rerank_socket if args.rerank_socket is not None else os.environ.get(RERANK_ENV)
        vectors = args.vectors or _env_on(VECTORS_ENV)
        rerank_local = args.local_rerank or _env_on(LOCAL_RERANK_ENV)
        if sock_path and (vectors or rerank_local):
            raise UsageError("--rerank-socket does not combine with --vectors or --local-rerank")
        embed_max = None
        if os.environ.get(EMBED_MAX_ENV, "").strip():
            try:
                embed_max = int(os.environ[EMBED_MAX_ENV])
            except ValueError:
                raise UsageError(f"${EMBED_MAX_ENV} takes a whole number") from None
        git_env = {k: v for k, v in os.environ.items() if k not in kg_query.GIT_ENV_DROP}  # o mesmo do graph_names
        for _prefix, root in sources:
            note = kg_validate.untracked_note(root, git_env)
            if note:
                print(f"kg_ask: {note}", file=sys.stderr)
        res, rc = ask(args.question, sources, limit=args.limit, use_cache=not args.no_cache,
                      rerank_socket=sock_path or None, rare_k=rare_k, vectors=vectors, rerank_local=rerank_local,
                      embed_max=embed_max)
    except UsageError as exc:
        print(f"kg_ask: {exc}", file=sys.stderr)
        if as_json:
            print(json.dumps({"error": str(exc)}, ensure_ascii=False))
        return 2
    if args.format == "json":
        print(json.dumps(res, ensure_ascii=False, indent=1))
    else:
        print(human(res))
    return rc


if __name__ == "__main__":
    sys.exit(main())
