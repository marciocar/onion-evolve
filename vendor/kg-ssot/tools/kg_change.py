#!/usr/bin/env python3
"""kg_change: o plano de mudança por id de um .kg.yaml, com check, apply e revert, e o add-node e o add-edge como
operações do plano. Viaja na release desde a 4.78.0 (em files, fora do perfil gate). A saída humana segue o kg_i18n:
inglês por padrão, pt-BR pelo catálogo.

O plano é um JSON com uma lista de operações por id ({"operations": [...]}, ou a lista sozinha). Cada operação traz
o "op" e o "file", o caminho do .kg.yaml relativo a --root:

  {"op": "set", "file": F, "id": ID, "field": CAMPO, "value": V [, "after": CAMPO2]}
      troca um campo ESCALAR do nó (texto, número, booleano ou null). O campo que não existe é acrescentado no fim do
      nó, ou, com "after", logo depois do CAMPO2 (e das linhas de comentário mais recuadas que moram nele); o campo
      que já existe nunca muda de posição. A ferramenta não conhece nenhuma ordem de campos da casa: quem quer uma
      ordem a diz no "after". O "after" que cita um campo que o nó não tem dá rc 1, mesmo com o campo já existindo.
      O campo de várias linhas (bloco |, > ou texto quebrado) é trocado inteiro por uma linha só. Recusa id e
      node_type, e recusa o campo cujo valor atual é mapa ou lista.
  {"op": "set", ..., "value_file": CAMINHO}  (no lugar de "value")
      o valor é o texto do arquivo, em UTF-8 e verbatim (a quebra de linha do fim, se houver, faz parte do valor).
      O caminho é relativo à pasta do plano, ou absoluto dentro da pasta do plano ou de --root; nenhum componente
      .. e nenhum link simbólico no caminho (rc 1). O check e o recibo gravam o sha256 dos bytes lidos, e o apply com --expect recusa se o arquivo mudou
      desde o check, como faz com o plano e os grafos.
  {"op": "append", "file": F, "id": ID, "field": CAMPO, "text": T}
      soma T ao fim do texto do campo, separado por um espaço (sem o espaço quando o texto atual é vazio); as
      quebras do fim do texto (o de um bloco | ou >) somem, e T entra antes delas. O campo
      ausente ou que não é texto é recusa (rc 1): o append nunca cria campo. As aspas e os blocos | e > saem como
      no set.
  {"op": "add-node", "file": F, "node": {...}}
      acrescenta o nó no fim de nodes: (antes de edges:, quando edges vem depois). O id que já existe sai com rc 1,
      o id na mensagem e nada gravado.
  {"op": "add-edge", "file": F, "from": ID1, "to": ID2, "edge_type": TIPO, ...campos extras}
      acrescenta a aresta no fim de edges: (ou cria edges:, ou troca edges: [] por edges:, com o comentário do fim
      da linha). As outras chaves da operação são campos da aresta (label, trigger, x_...), e o veredito MUST julga
      se o contrato as aceita. Recusa (rc 1, nada gravado) a ponta que não é nó do grafo, a aresta que já existe
      com o mesmo from, to e edge_type (com ou sem campos extras) e o edge_type fora do contrato, lido do esquema
      MUST vigente (nada fixado aqui). Cabe no mesmo plano que o add-node: o nó novo ganha a aresta e não sai órfão.
  {"op": "invalidate", "file": F, "id": ID, "status": "superseded" | "refuted", "successor": ID2, "reason": TEXTO}
      nunca apaga. Põe o status e cria a aresta do contrato: SUPERSEDES do sucessor para o nó (a que o
      integrity.superseded-without-successor procura) ou REFUTES de quem o refuta para o nó (a que o
      integrity.refutes-unreconciled lê). O sucessor tem de estar no mesmo grafo. Sem sucessor, recusa, a não ser com
      "no_successor": true, que fica gravado. O motivo vai sempre no campo x_invalidated: {reason, at, successor ou
      no_successor: true}; "at" é a data UTC de hoje, ou a que o plano der. Com superseded e no_successor, o nó fica
      sem SUPERSEDES chegando e o aviso SHOULD integrity.superseded-without-successor continua: é aviso no v4 e
      código cobrado no perfil strict-1 (kg_gate --profile strict-1).

Subcomandos:

  check <plano> --root R [--out ARQ]
      aplica em memória, mostra o diff unificado e o veredito MUST do kg_validate de cada arquivo resultante, sem
      gravar nada. rc 0 se tudo passa; rc 1 se uma operação é inválida ou um arquivo reprova. Imprime o sha256 de
      cada arquivo lido (antes e depois) e, com --out, grava o mesmo num JSON que o apply confere (--expect).
  apply <plano> --root R [--expect ARQ] [--receipt CAMINHO]
      refaz o check. Sai com rc 1, sem gravar nada, se o veredito reprova ou se um arquivo (ou o plano) mudou desde o
      check do --expect. Depois grava o RECIBO e só então troca cada arquivo, de forma atômica (tmp + replace). Se
      uma troca falha, desfaz as que já foram feitas e sai com rc 3.
  revert <recibo> --root R
      devolve cada arquivo aos bytes de antes, com o sha256 idêntico. Recusa (rc 1), sem gravar nada, se um arquivo
      tem um sha256 que não é nem o de antes nem o de depois: ele mudou depois do apply. O arquivo que ainda está no
      de antes conta como já revertido. Recusa também o recibo INCOERENTE (o texto de antes não bate com o sha256
      gravado nele). O recibo não é assinado: quem o grava pode reescrever o grafo, e um recibo forjado com o sha256
      recalculado passa. Depois de devolver, o revert julga o texto devolvido com o kg_validate e AVISA (sem vetar)
      se ele reprova no MUST.

O RECIBO, e a morte do processo no meio do caminho. O recibo traz, por arquivo, o sha256 de antes, o texto de
antes (inteiro, dentro do JSON) e o sha256 esperado depois; ele é gravado (e sincronizado no disco) ANTES da
primeira troca. Se o processo morre entre a primeira e a segunda troca, o disco fica com o primeiro arquivo no
depois e o segundo no antes: o grafo está pela metade, mas o recibo já existe, e o revert alcança esse meio do
caminho, porque aceita o arquivo que está no antes como já revertido e devolve o que está no depois. Cada troca é
atômica (o tmp na mesma pasta, fsync e os.replace), então nenhum arquivo fica com bytes pela metade. O que o revert
não faz é adivinhar: um arquivo que não está nem no antes nem no depois mudou por outra mão, e o revert o recusa.

ONDE FICA O RECIBO. Por padrão, em <root>/.kg-change/<data UTC>-<hash>.json; --receipt escolhe outro caminho .json.
Ao lado dos grafos porque o revert recebe o mesmo --root e o recibo viaja com a árvore que ele desfaz; numa pasta
com ponto e com a extensão .json (nunca .kg.yaml nem .kg.json) porque o corpus do gate só lê *.kg.yaml e *.kg.json:
o recibo, que carrega o texto inteiro de antes, nunca vira grafo, e com --root na raiz do repositório ele fica fora de
docs/. O --receipt recusa os nomes .kg.yaml e .kg.json pelo mesmo motivo, e a pasta .kg-change que é link simbólico
é recusada (o recibo não sai de --root). A pasta sem escrita é recusa (rc 1) antes de qualquer troca. Num repositório
git, quem adota decide se ignora a pasta (o repositório do produto a ignora no .gitignore).

A EDIÇÃO É CIRÚRGICA no texto: o bloco do nó se acha pela linha "- id: <ID>" e pela indentação, e só as linhas do
campo mudam; o YAML nunca é reserializado, e comentários, ordem e formato do resto ficam byte a byte. O comentário
que mora nas linhas do próprio campo volta (o de fim de linha, o do cabeçalho de um bloco | ou >, e a linha inteira
de comentário mais recuada depois do valor, com as linhas em branco que a separavam dele); onde a fatia não sabe
devolvê-lo, ela recusa com rc 1, e nunca o apaga em silêncio. Um set que não muda o valor não toca o texto, e o apply
que não muda nada não grava nem recibo; o mesmo valor escrito sem aspas que o YAML 1.1 lê com outro tipo
("label: yes" é booleano no PyYAML) conta como mudança, e o set põe as aspas. Toda
operação é conferida depois de feita: o documento parseado do texto novo tem de ser o documento de antes com
exatamente a mudança pedida, e nada mais; se não for (um leiaute que a fatia não sabe editar), a operação é inválida.

AS ASPAS. Todo texto que a ferramenta escreve sai entre aspas duplas, com o escape do YAML. Assim nenhum leitor lê
número, data, booleano ou null onde havia texto: 1234567890e12345, 0x1F, 1_000, 2026-12-16, yes, on, null, ~ e 1:30
(base 60 no YAML 1.1) saem todos como texto, no YAML 1.2 do contrato e no 1.1 do PyYAML. O número com expoente
sai sempre com ponto (1.0e+16), porque o YAML 1.1 lê 1e+16 como texto.

LIMITES DA FATIA: só campo escalar no topo do nó (nada de caminho com ponto, nada de mapa ou lista no set); a aresta
só entre nós do mesmo grafo (a external_edges fica fora); sem remover nó nem aresta; o value_file só no set; a
forma do plano NÃO está no contrato (não há esquema em spec/: a forma do plano e a do recibo não têm a garantia
de versão do contrato). O veredito
julga os arquivos mudados contra o corpus de --root com eles no lugar; como nenhuma operação tira id, nenhum outro
grafo perde a ponta que cita.

rc: 0 ok; 1 recusa (operação inválida, veredito que reprova, arquivo mudado, recibo que não confere, plano ou recibo
que não existe ou não se lê); 2 uso errado; 3 a gravação falhou no meio: a troca do apply falhou (as já feitas foram
desfeitas; se o desfazer também falhou, a mensagem manda rodar o revert), o sha256 final de um arquivo não bate depois
do apply (rode o revert), ou o revert não devolveu um arquivo ou o devolvido não tem o sha256 de antes (rode de novo).
"""
import argparse
import copy
import datetime
import difflib
import hashlib
import json
import math
import os
import pathlib
import re
import sys
import tempfile

import yaml

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import kg_i18n  # noqa: E402
import kg_validate  # noqa: E402

_ = kg_i18n._

RECEIPT_SCHEMA = "kg-change.receipt/1"
EXPECT_SCHEMA = "kg-change.check/1"
RECEIPT_DIR = ".kg-change"
STATUSES = ("superseded", "refuted")
EDGE_OF = {"superseded": "SUPERSEDES", "refuted": "REFUTES"}
LOCKED_FIELDS = ("id", "node_type")
FIELD = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
PLAIN_KEY = re.compile(r"[a-z_][a-z0-9_]*")
# a chave que o YAML 1.1 leria como booleano ou null sai entre aspas também
RISKY_KEYS = {"y", "n", "yes", "no", "on", "off", "true", "false", "null"}
# a linha de uma chave de mapa: indentação, chave (simples ou entre aspas) e o resto
KEY_LINE = re.compile(r"""^( *)(?:- +)?([A-Za-z_][A-Za-z0-9_]*|"[^"\\]*"|'[^']*') *:(?=\s|$)""")
TOP_KEY = re.compile(r"""^([A-Za-z_][A-Za-z0-9_]*|"[^"\\]*"|'[^']*') *:(?=\s|$)""")

# ganchos de teste: a falha forçada na troca N e a morte do processo depois da troca N
ENV_FAIL_SWAP = "KG_CHANGE_TEST_FAIL_SWAP"
ENV_EXIT_AFTER = "KG_CHANGE_TEST_EXIT_AFTER_SWAP"


class Refusal(Exception):
    """Recusa com rc 1: operação inválida, arquivo mudado, recibo que não confere."""


class SwapFailed(Exception):
    """A troca falhou no meio: rc 3."""


# --- serialização segura ------------------------------------------------------------------------------------------
def quote(text):
    """O texto entre aspas duplas, com o escape do YAML (o do JSON é um subconjunto dele). Controle, DEL, C1, os
    separadores de linha do Unicode e o BOM saem em \\uXXXX; o resto sai como está (UTF-8)."""
    out = ['"']
    for ch in text:
        o = ord(ch)
        if ch == '"':
            out.append('\\"')
        elif ch == "\\":
            out.append("\\\\")
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\t":
            out.append("\\t")
        elif ch == "\r":
            out.append("\\r")
        elif 0xD800 <= o <= 0xDFFF:
            raise Refusal(_("text with a lone surrogate is not valid UTF-8"))
        elif o < 0x20 or 0x7F <= o <= 0x9F or ch in "  ﻿":
            out.append("\\u%04x" % o)
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def scalar(value):
    """Um escalar do JSON do plano como YAML que todo leitor lê com o mesmo tipo."""
    if value is None:
        return "null"
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        if not math.isfinite(value):
            raise Refusal(_("a non-finite number does not fit the contract"))
        text = repr(value)
        mantissa, e, exp = text.partition("e")
        if e and "." not in mantissa:  # 1e+16 é texto no YAML 1.1; 1.0e+16 é número nos dois
            text = f"{mantissa}.0e{exp}"
        return text
    if isinstance(value, str):
        return quote(value)
    raise Refusal(_("value that is not a scalar: {kind}").format(kind=type(value).__name__))


def is_scalar(value):
    return value is None or isinstance(value, (bool, int, float, str))


def key_text(key):
    if not isinstance(key, str):
        raise Refusal(_("key that is not text: {key}").format(key=repr(key)))
    return key if PLAIN_KEY.fullmatch(key) and key.lower() not in RISKY_KEYS else quote(key)


def inline(value):
    if isinstance(value, dict) and not value:
        return "{}"
    if isinstance(value, list) and not value:
        return "[]"
    return scalar(value)


def emit_map(mapping, indent):
    lines = []
    for k, v in mapping.items():
        if is_scalar(v) or not v:
            lines.append(f"{' ' * indent}{key_text(k)}: {inline(v)}")
        else:
            lines.append(f"{' ' * indent}{key_text(k)}:")
            lines += emit_map(v, indent + 2) if isinstance(v, dict) else emit_list(v, indent + 2)
    return lines


def emit_list(items, indent):
    lines = []
    for item in items:
        if is_scalar(item) or not item:
            lines.append(f"{' ' * indent}- {inline(item)}")
            continue
        sub = emit_map(item, indent + 2) if isinstance(item, dict) else emit_list(item, indent + 2)
        sub[0] = f"{' ' * indent}- {sub[0][indent + 2:]}"
        lines += sub
    return lines


def field_lines(field, value, indent):
    """As linhas (sem fim de linha) de um campo com o valor, na indentação dada."""
    if is_scalar(value) or not value:
        return [f"{' ' * indent}{key_text(field)}: {inline(value)}"]
    if isinstance(value, dict):
        return [f"{' ' * indent}{key_text(field)}:"] + emit_map(value, indent + 2)
    if isinstance(value, list):
        return [f"{' ' * indent}{key_text(field)}:"] + emit_list(value, indent + 2)
    raise Refusal(_("value that cannot be written: {kind}").format(kind=type(value).__name__))


# --- o texto ------------------------------------------------------------------------------------------------------
def sha256(data):
    return hashlib.sha256(data).hexdigest()


def split_lines(text):
    """As linhas com o fim de cada uma. Só o \n quebra linha: o \x0c, o \x85 e o U+2028 dentro de um valor não quebram
    (o str.splitlines quebraria e desalinharia a edição)."""
    return re.split(r"(?<=\n)(?=.)", text, flags=re.S) if text else []


def eol_of(lines):
    for line in lines:
        if line.endswith("\r\n"):
            return "\r\n"
        if line.endswith("\n"):
            return "\n"
    return "\n"


def body(line):
    return line.rstrip("\r\n")


def indent_of(line):
    return len(line) - len(line.lstrip(" "))


def is_blank(line):
    return not body(line).strip()


def is_comment(line):
    return body(line).lstrip(" ").startswith("#")


def unquote_key(key):
    if key[:1] in ("'", '"'):
        return key[1:-1]
    return key


def sections(lines):
    """{chave do topo: (linha da chave, fim)}: o fim é a próxima chave do topo (coluna 0) ou o fim do arquivo. A linha
    "- " na coluna 0 é item de lista sem recuo, não chave."""
    starts = []
    for i, line in enumerate(lines):
        m = TOP_KEY.match(body(line))
        if m:
            starts.append((unquote_key(m.group(1)), i))
    out = {}
    for n, (key, i) in enumerate(starts):
        end = starts[n + 1][1] if n + 1 < len(starts) else len(lines)
        out.setdefault(key, (i, end))
    return out


def content_end(lines, start, end, floor):
    """O índice depois da última linha de conteúdo em [start, end): pula, de trás para frente, as linhas em branco e os
    comentários com indentação <= floor (o comentário que abre o item seguinte)."""
    j = end
    while j > start and (is_blank(lines[j - 1]) or (is_comment(lines[j - 1]) and indent_of(lines[j - 1]) <= floor)):
        j -= 1
    return j


class Item:
    """Um item de uma lista do topo (nodes ou edges): as linhas [start, end), a indentação do traço e a das chaves."""

    def __init__(self, lines, start, end, dash):
        self.start, self.end, self.dash = start, end, dash
        first = body(lines[start])
        after = first[dash + 1:]
        self.key_indent = dash + 1 + (len(after) - len(after.lstrip(" ")))
        self.content_end = content_end(lines, start + 1, end, dash) if end > start + 1 else start + 1
        self.content_end = max(self.content_end, start + 1)

    def keys(self, lines):
        """[(chave, índice da linha)] das chaves do item, na ordem."""
        out = []
        for i in range(self.start, self.content_end):
            line = body(lines[i])
            if i == self.start:  # a chave que mora na linha do traço
                m = KEY_LINE.match(line)
                if m:
                    out.append((unquote_key(m.group(2)), i))
                continue
            if indent_of(line) == self.key_indent and not is_comment(line):
                m = KEY_LINE.match(line)
                if m and not line.lstrip(" ").startswith("-"):
                    out.append((unquote_key(m.group(2)), i))
        return out

    def field_span(self, lines, field):
        """(início, fim) das linhas do campo, ou None. O fim pula as linhas em branco e os comentários do fim."""
        keys = self.keys(lines)
        for n, (key, i) in enumerate(keys):
            if key == field:
                nxt = keys[n + 1][1] if n + 1 < len(keys) else self.content_end
                return i, max(i + 1, content_end(lines, i + 1, nxt, self.key_indent))
        return None


def items_of(lines, span):
    """Os itens da seção (linha da chave, fim): os traços com a menor indentação dentro dela."""
    start, end = span
    dashes = [(i, indent_of(lines[i])) for i in range(start + 1, end)
              if body(lines[i]).lstrip(" ").startswith("- ") or body(lines[i]).strip() == "-"]
    if not dashes:
        return []
    dash = min(d for _, d in dashes)
    starts = [i for i, d in dashes if d == dash]
    out = []
    for n, i in enumerate(starts):
        e = starts[n + 1] if n + 1 < len(starts) else end
        out.append(Item(lines, i, e, dash))
    return out


def id_of(lines, item):
    for key, i in item.keys(lines):
        if key == "id":
            m = KEY_LINE.match(body(lines[i]))
            rest = body(lines[i])[m.end():]
            try:
                value = yaml.safe_load(rest) if rest.strip() else None
            except yaml.YAMLError:
                return None
            return value if isinstance(value, str) else None
    return None


# --- o documento ----------------------------------------------------------------------------------------------------
def parse(text, name):
    _raw, doc, code = kg_validate.parse_v1(text)
    if code or not isinstance(doc, dict):
        raise Refusal(_("{name}: the file does not parse as the contract reads it ({code})").format(
            name=name, code=code or _("not a mapping")))
    return copy.deepcopy(doc)


class Graph:
    """Um arquivo em edição: o texto em linhas e o documento parseado, conferidos um contra o outro."""

    def __init__(self, name, text):
        self.name, self.lines = name, split_lines(text)
        self.doc = parse(text, name)
        self.eol = eol_of(self.lines)

    @property
    def text(self):
        return "".join(self.lines)

    def node_items(self):
        secs = sections(self.lines)
        if "nodes" not in secs:
            raise Refusal(_("{name}: the file has no nodes key at the top").format(name=self.name))
        items = items_of(self.lines, secs["nodes"])
        nodes = self.doc.get("nodes") if isinstance(self.doc.get("nodes"), list) else []
        text_ids = [id_of(self.lines, it) for it in items]
        doc_ids = [n.get("id") if isinstance(n, dict) else None for n in nodes]
        if text_ids != doc_ids:  # leiaute que a fatia não sabe ler (nó em fluxo, id fora da forma): nunca adivinha
            raise Refusal(_("{name}: the layout of nodes is not the block layout the tool edits").format(
                name=self.name))
        return items

    def find(self, node_id):
        items = self.node_items()
        hits = [n for n, it in enumerate(items) if id_of(self.lines, it) == node_id]
        if not hits:
            raise Refusal(_("{name}: id does not exist: {id}").format(name=self.name, id=node_id))
        if len(hits) > 1:
            raise Refusal(_("{name}: repeated id, the operation would be ambiguous: {id}").format(
                name=self.name, id=node_id))
        return hits[0], items[hits[0]]

    def node(self, n):
        return self.doc["nodes"][n]

    def offset(self, i):
        """O índice, no texto, do começo da linha i."""
        return sum(len(line) for line in self.lines[:i])

    def value_marks(self, node_id, field):
        """(nó da chave, nó do valor) do campo, pelo compose do YAML: as marcas dizem onde o valor começa e acaba."""
        try:
            root = yaml.compose(self.text, Loader=yaml.SafeLoader)
        except yaml.YAMLError as exc:
            raise Refusal(_("{name}: the text does not compose ({error})").format(
                name=self.name, error=str(exc).splitlines()[0])) from None
        pairs = root.value if isinstance(root, yaml.MappingNode) else []
        nodes = next((v for k, v in pairs if isinstance(k, yaml.ScalarNode) and k.value == "nodes"), None)
        for item in nodes.value if isinstance(nodes, yaml.SequenceNode) else []:
            if not isinstance(item, yaml.MappingNode):
                continue
            keyed = [(k, v) for k, v in item.value if isinstance(k, yaml.ScalarNode)]
            if any(k.value == "id" and isinstance(v, yaml.ScalarNode) and v.value == node_id for k, v in keyed):
                for k, v in keyed:
                    if k.value == field:
                        return k, v
        raise Refusal(_("{name}: {id}.{field} cannot be located in the text").format(
            name=self.name, id=node_id, field=field))

    def replace_field(self, item, node_id, field, value, after=None):
        """Troca (ou acrescenta) as linhas de um campo; o resto do arquivo fica byte a byte.

        O campo que não existe entra no fim do nó, ou logo depois do campo `after` (depois das linhas dele, inclusive
        dos comentários mais recuados que moram nelas). O campo que já existe fica onde está.

        Os comentários que moram nas linhas do campo e fora do valor (o fim de linha depois do valor, o do cabeçalho
        de um bloco | ou >, e a linha inteira de comentário mais recuada que a chave depois do valor) voltam: o de fim
        de linha no fim da linha nova, o de linha inteira logo abaixo dela, como estava, com as linhas em branco que o
        separavam do valor. O fim real do valor vem do end_mark do compose. Onde a fatia não sabe devolver o comentário
        (entre a chave e o valor, ou dentro de um valor que é mapa ou lista), ela recusa, com rc 1: nunca apaga
        comentário em silêncio."""
        span = item.field_span(self.lines, field)
        if span is None:
            at = item.content_end
            if after is not None:
                anchor = item.field_span(self.lines, after)
                if anchor is None:
                    raise Refusal(_("{name}: {id} has no field {after}, which after cites").format(
                        name=self.name, id=node_id, after=after))
                at = anchor[1]
            self._insert(at, field_lines(field, value, item.key_indent))
            return
        start, end = span
        text, lo, hi = self.text, self.offset(start), self.offset(end)
        key, val = self.value_marks(node_id, field)
        if not lo <= key.start_mark.index < self.offset(start + 1):
            raise Refusal(_("{name}: {id}.{field} is not where the layout says; nothing is written").format(
                name=self.name, id=node_id, field=field))
        where = f"{self.name}: {node_id}.{field}"
        if "#" in text[key.end_mark.index:val.start_mark.index]:
            raise Refusal(_("{where} has a comment between the key and the value, which the tool cannot put back; "
                            "edit by hand").format(where=where))
        if not isinstance(val, yaml.ScalarNode) and "#" in text[val.start_mark.index:val.end_mark.index]:
            raise Refusal(_("{where} is a mapping or a list with a comment inside, which the tool cannot put back; "
                            "edit by hand").format(where=where))
        inline, full = [], []
        if isinstance(val, yaml.ScalarNode) and val.style in ("|", ">"):
            head = text[val.start_mark.index:].split("\n", 1)[0].rstrip("\r")
            m = re.fullmatch(r"[|>][0-9+-]*([ \t]+#.*)?[ \t]*", head)
            if not m:
                raise Refusal(_("{where}: the block header is not in the form the tool reads").format(where=where))
            if m.group(1):
                inline.append(m.group(1))
        tail_lo = min(max(val.end_mark.index, lo), hi)
        mid_line = tail_lo > 0 and text[tail_lo - 1] != "\n"
        # R1 da 2ª passada do PR #645: as linhas em branco entre o valor e um comentário mais recuado voltam com ele.
        # O bloco | ou > engole no end_mark as linhas em branco do fim; as que vêm antes do comentário contam aqui.
        blanks = []
        if isinstance(val, yaml.ScalarNode) and val.style in ("|", ">") and not mid_line:
            for piece in reversed(text[val.start_mark.index:tail_lo].split("\n")[1:-1]):
                if piece.strip(" \t\r"):
                    break
                blanks.insert(0, piece.rstrip("\r"))
        for n, piece in enumerate(text[tail_lo:hi].split("\n")):
            piece = piece.rstrip("\r")
            if not piece.strip():
                if not (n == 0 and mid_line):
                    blanks.append(piece)
                continue
            if not piece.strip().startswith("#"):
                raise Refusal(_("{where}: there is text outside the value that the tool cannot read; nothing is "
                                "written").format(where=where))
            if n == 0 and mid_line:
                inline.append(piece)
            else:
                full += blanks + [piece]
                blanks = []
        if len(inline) > 1:
            raise Refusal(_("{where} has two end-of-line comments, which the new line cannot hold; edit by "
                            "hand").format(where=where))
        line = self.lines[start]
        m = KEY_LINE.match(body(line))
        new = field_lines(field, value, 0)
        new[0] = body(line)[:m.start(2)] + new[0] + "".join(inline)
        new[1:] = [" " * item.key_indent + x for x in new[1:]]
        rows = [x + self.eol for x in new]
        rows += [c + self.eol for c in full]  # os comentários de linha inteira voltam, logo abaixo do campo
        ending = self.lines[end - 1][len(body(self.lines[end - 1])):]
        rows[-1] = body(rows[-1]) + ending
        self.lines[start:end] = rows

    def append_node(self, node):
        secs = sections(self.lines)
        if "nodes" not in secs:
            raise Refusal(_("{name}: the file has no nodes key at the top").format(name=self.name))
        items = self.node_items()
        start, end = secs["nodes"]
        if items:
            dash, at = items[-1].dash, items[-1].content_end
        else:
            if body(self.lines[start]).split(":", 1)[1].split("#", 1)[0].strip():
                raise Refusal(_("{name}: nodes in flow style ([] or {{}}) is not the layout the tool edits").format(
                    name=self.name))
            dash, at = 2, start + 1
        self._insert(at, emit_list([node], dash))

    def append_edge(self, edge):
        secs = sections(self.lines)
        if "edges" not in secs:
            if self.lines and not self.lines[-1].endswith(("\n", "\r")):
                self.lines[-1] += self.eol
            self.lines += [x + self.eol for x in ["edges:"] + emit_list([edge], 2)]
            return
        start, end = secs["edges"]
        items = items_of(self.lines, (start, end))
        if items:
            first = items[0]
            order = [k for k, _ in first.keys(self.lines) if k in edge]
            edge = {k: edge[k] for k in order + [k for k in edge if k not in order]}
            self._insert(items[-1].content_end, emit_list([edge], items[-1].dash))
            return
        rest = body(self.lines[start]).split(":", 1)[1]
        m = re.fullmatch(r"[ \t]*(\[\])?([ \t]+#.*)?[ \t]*", rest)
        if not m:
            what = _("edges: null (or ~)") if rest.split("#", 1)[0].strip() in ("null", "~", "Null", "NULL") else \
                _("edges in flow style")
            raise Refusal(_("{name}: {what} is not the layout the tool edits; write edges: [] or edges:").format(
                name=self.name, what=what))
        if m.group(1):  # edges: [] vira edges:, e o comentário do fim da linha fica
            ending = self.lines[start][len(body(self.lines[start])):] or self.eol
            self.lines[start] = "edges:" + (m.group(2) or "") + ending
        self._insert(start + 1, emit_list([edge], 2))

    def _insert(self, at, new):
        if at > 0 and not self.lines[at - 1].endswith(("\n", "\r")):
            self.lines[at - 1] += self.eol
        self.lines[at:at] = [x + self.eol for x in new]


# --- as operações ---------------------------------------------------------------------------------------------------
def need(op, key, kind=str):
    value = op.get(key)
    if not isinstance(value, kind) or (kind is str and not value):
        raise Refusal(_("operation {op} without a valid {key}").format(op=repr(op.get('op')), key=key))
    return value


def tag_of(value):
    """A etiqueta do YAML que o escalar do plano tem de ter, no leitor YAML 1.1 também."""
    kind = ("null" if value is None else "bool" if isinstance(value, bool) else "int" if isinstance(value, int)
            else "float" if isinstance(value, float) else "str")
    return "tag:yaml.org,2002:" + kind


def same_in_every_reader(graph, node_id, field, value):
    """R3 da 2ª passada do PR #645: o valor escrito só conta como igual se o leitor YAML 1.1 também o lê com o tipo do
    plano. "label: yes" é o texto "yes" no contrato e o booleano no PyYAML: o set de "yes" põe as aspas. Onde o compose
    não localiza o campo, vale o veredito do contrato (o comportamento da fatia 1)."""
    try:
        _key, val = graph.value_marks(node_id, field)
    except Refusal:
        return True
    return isinstance(val, yaml.ScalarNode) and val.tag == tag_of(value)


def field_name(op, key, verb):
    field = need(op, key)
    if field in LOCKED_FIELDS:
        raise Refusal(_("{verb} does not change {field}: {id}").format(verb=verb, field=field, id=op.get('id')))
    if not FIELD.fullmatch(field):
        raise Refusal(_("field outside the simple form (no dot, no quotes): {field}").format(field=repr(field)))
    return field


def write_scalar(graph, n, item, node_id, field, value, after=None):
    """Grava o escalar no campo e devolve o documento esperado. Sem mudança (o mesmo valor, lido igual em todo
    leitor), o texto fica como está, e o apply não grava nem recibo."""
    current = graph.node(n).get(field)
    expected = copy.deepcopy(graph.doc)
    if (field in graph.node(n) and type(current) is type(value) and current == value
            and same_in_every_reader(graph, node_id, field, value)):
        return expected
    expected["nodes"][n][field] = value
    graph.replace_field(item, node_id, field, value, after=after)
    return expected


def op_set(graph, op):
    node_id, field = need(op, "id"), field_name(op, "field", "set")
    if "value" not in op:
        raise Refusal(_("operation 'set' without value (nor value_file)"))
    value = op["value"]
    after = op.get("after")
    if after is not None and (not isinstance(after, str) or not FIELD.fullmatch(after)):
        raise Refusal(_("after outside the simple form (no dot, no quotes): {after}").format(after=repr(after)))
    if not is_scalar(value):
        raise Refusal(_("set only writes a scalar value: {id}.{field}").format(id=node_id, field=field))
    n, item = graph.find(node_id)
    if after is not None and after not in graph.node(n):
        raise Refusal(_("{name}: {id} has no field {after}, which after cites").format(
            name=graph.name, id=node_id, after=after))
    current = graph.node(n).get(field)
    if field in graph.node(n) and not is_scalar(current):
        raise Refusal(_("set only changes a scalar field, and {id}.{field} is {kind}").format(
            id=node_id, field=field, kind=type(current).__name__))
    return write_scalar(graph, n, item, node_id, field, value, after=after)


def op_append(graph, op):
    node_id, field = need(op, "id"), field_name(op, "field", "append")
    text = op.get("text")
    if not isinstance(text, str) or not text:
        raise Refusal(_("operation 'append' without a text in text: {id}.{field}").format(id=node_id, field=field))
    n, item = graph.find(node_id)
    if field not in graph.node(n):
        raise Refusal(_("{name}: {id} has no field {field}; append does not create a field (use set)").format(
            name=graph.name, id=node_id, field=field))
    current = graph.node(n)[field]
    if not isinstance(current, str):
        raise Refusal(_("append only adds to a text, and {id}.{field} is {kind}").format(
            id=node_id, field=field, kind=type(current).__name__))
    # N1 da passada do PR #647: o texto do bloco | ou > termina em quebra; o append entra antes dela, e a quebra do
    # fim some (o valor sai numa linha só, entre aspas, sem \n sobrando).
    base = current.rstrip("\n")
    return write_scalar(graph, n, item, node_id, field, base + (" " if base else "") + text)


def contract_edge_types():
    """Os tipos de aresta do contrato vigente, lidos do esquema MUST que o kg_validate usa: nada fixado aqui."""
    try:
        schema = json.loads(kg_validate.CONTRACT_MUST.read_text(encoding="utf-8"))
        types = schema["$defs"]["edge"]["properties"]["edge_type"]["enum"]
    except (OSError, ValueError, KeyError, TypeError) as exc:
        raise Refusal(_("the edge types of the contract cannot be read ({error})").format(error=exc)) from None
    if not isinstance(types, list) or not all(isinstance(t, str) for t in types):
        raise Refusal(_("the edge types of the contract are not a list of texts"))
    return types


def has_edge(edges, end_from, end_to, kind):
    """A aresta existe pela tripla (from, to, edge_type), com ou sem campo extra: a regra do add-edge e do invalidate."""
    return any(isinstance(e, dict) and (e.get("from"), e.get("to"), e.get("edge_type")) == (end_from, end_to, kind)
               for e in edges)


def op_add_edge(graph, op):
    end_from, end_to, kind = need(op, "from"), need(op, "to"), need(op, "edge_type")
    types = contract_edge_types()
    if kind not in types:
        raise Refusal(_("edge_type outside the contract: {kind} (the contract has {types})").format(
            kind=repr(kind), types=', '.join(types)))
    ids = {nd.get("id") for nd in graph.doc.get("nodes") or [] if isinstance(nd, dict)}
    for end in (end_from, end_to):
        if end not in ids:
            raise Refusal(_("{name}: the edge end is not in the graph: {end}").format(name=graph.name, end=end))
    edges = graph.doc.get("edges") if isinstance(graph.doc.get("edges"), list) else []
    if has_edge(edges, end_from, end_to, kind):
        raise Refusal(_("{name}: the edge already exists: {source} {kind} {target}").format(
            name=graph.name, source=end_from, kind=kind, target=end_to))
    edge = {"from": end_from, "to": end_to, "edge_type": kind}
    for key, value in op.items():
        if key in ("op", "file", "from", "to", "edge_type"):
            continue
        if not FIELD.fullmatch(key):
            raise Refusal(_("edge field outside the simple form: {key}").format(key=repr(key)))
        edge[key] = value
    expected = copy.deepcopy(graph.doc)
    if not isinstance(expected.get("edges"), list):
        expected["edges"] = []
    expected["edges"].append(copy.deepcopy(edge))
    graph.append_edge(edge)
    return expected


def op_add_node(graph, op):
    node = op.get("node")
    if not isinstance(node, dict) or not isinstance(node.get("id"), str) or not node["id"]:
        raise Refusal(_("operation 'add-node' without a node with a text id"))
    node_id = node["id"]
    ids = {n.get("id") for n in graph.doc.get("nodes") or [] if isinstance(n, dict)}
    if node_id in ids:
        raise Refusal(_("{name}: id already exists: {id}").format(name=graph.name, id=node_id))
    node = {"id": node_id, **{k: v for k, v in node.items() if k != "id"}}
    expected = copy.deepcopy(graph.doc)
    if not isinstance(expected.get("nodes"), list):
        expected["nodes"] = []
    expected["nodes"].append(copy.deepcopy(node))
    graph.append_node(node)
    return expected


def op_invalidate(graph, op, today):
    node_id, reason = need(op, "id"), need(op, "reason")
    status = op.get("status")
    if status not in STATUSES:
        raise Refusal(_("invalidate asks for status superseded or refuted: {id}").format(id=node_id))
    successor = op.get("successor")
    no_successor = op.get("no_successor") is True
    if successor is not None and (not isinstance(successor, str) or not successor):
        raise Refusal(_("successor that is not an id: {id}").format(id=node_id))
    if successor is None and not no_successor:
        raise Refusal(_("invalidate without a successor: {id} (give the successor, or \"no_successor\": true)").format(
            id=node_id))
    if successor is not None and no_successor:
        raise Refusal(_("invalidate with successor and no_successor at the same time: {id}").format(id=node_id))
    if successor == node_id:
        raise Refusal(_("a node does not succeed itself: {id}").format(id=node_id))
    at = op.get("at", today)
    if not isinstance(at, str) or not kg_validate.iso_date(at):
        raise Refusal(_("at that is not a YYYY-MM-DD date: {at}").format(at=repr(at)))
    n, item = graph.find(node_id)
    if graph.node(n).get("status") in STATUSES:
        raise Refusal(_("{id} is already {status}").format(id=node_id, status=graph.node(n).get('status')))
    if successor is not None:
        graph.find(successor)  # o sucessor no mesmo grafo; fora dele, a fatia recusa
    mark = {"reason": reason, "at": at}
    mark.update({"successor": successor} if successor is not None else {"no_successor": True})
    expected = copy.deepcopy(graph.doc)
    expected["nodes"][n]["status"] = status
    expected["nodes"][n]["x_invalidated"] = mark
    graph.replace_field(item, node_id, "status", status)
    _n, item = graph.find(node_id)
    graph.replace_field(item, node_id, "x_invalidated", mark)
    if successor is not None:
        edge = {"from": successor, "to": node_id, "edge_type": EDGE_OF[status]}
        edges = expected.get("edges") if isinstance(expected.get("edges"), list) else None
        if edges is None or not has_edge(edges, successor, node_id, EDGE_OF[status]):
            if edges is None:
                expected["edges"] = []
            expected["edges"].append(dict(edge))
            graph.append_edge(edge)
    return expected


def apply_op(graph, op, today):
    kind = op.get("op")
    if kind == "set":
        expected = op_set(graph, op)
    elif kind == "append":
        expected = op_append(graph, op)
    elif kind == "add-node":
        expected = op_add_node(graph, op)
    elif kind == "add-edge":
        expected = op_add_edge(graph, op)
    elif kind == "invalidate":
        expected = op_invalidate(graph, op, today)
    else:
        raise Refusal(_("unknown operation: {op}").format(op=repr(kind)))
    got = parse(graph.text, graph.name)
    if got != expected:  # a edição tem de ser exatamente a pedida: o leiaute que a fatia não sabe editar é recusado
        what = op.get("id") or (op.get("node") or {}).get("id") or f"{op.get('from')}->{op.get('to')}"
        raise Refusal(_("{name}: the edit of {what} does not come out as asked in this layout; nothing is "
                        "written").format(name=graph.name, what=what))
    graph.doc = got


# --- o plano, o check e o veredito --------------------------------------------------------------------------------
def load_plan(path):
    # N3 da passada do PR #649: o plano que não existe (ou não se lê) é recusa com rc 1, como o --expect e o recibo,
    # e não um traceback
    try:
        raw = pathlib.Path(path).read_bytes()
        plan = json.loads(raw.decode("utf-8"))
    except (OSError, UnicodeDecodeError, ValueError) as exc:
        raise Refusal(_("unreadable plan: {error}").format(error=exc)) from None
    ops = plan.get("operations") if isinstance(plan, dict) else plan
    if not isinstance(ops, list) or not ops or not all(isinstance(o, dict) for o in ops):
        raise Refusal(_("the plan is a non-empty list of operations ({\"operations\": [...]})"))
    return ops, sha256(raw)


def safe_file(root, rel):
    """O caminho relativo de um .kg.yaml dentro de root, sem .., sem link e arquivo regular."""
    if not isinstance(rel, str) or not rel or rel.startswith("/") or "\\" in rel:
        raise Refusal(_("file must be relative to --root: {file}").format(file=repr(rel)))
    parts = rel.split("/")
    if any(p in ("", ".", "..") for p in parts) or not rel.endswith(".kg.yaml"):
        raise Refusal(_("file outside the form (relative, no .., ending in .kg.yaml): {file}").format(file=repr(rel)))
    path = root
    for p in parts:
        path = path / p
        if path.is_symlink():
            raise Refusal(_("file goes through a symbolic link: {file}").format(file=rel))
    if not path.is_file():
        raise Refusal(_("file does not exist under --root: {file}").format(file=rel))
    return path


def read_value_file(plan_dir, rel, root=None):
    """O texto (UTF-8, verbatim) do value_file e o sha256 dos bytes lidos. O caminho é relativo à pasta do plano, ou
    absoluto DENTRO da pasta do plano ou de --root (N4 da passada do PR #647: nunca um arquivo qualquer da máquina);
    nenhum componente .. (nem o que ficaria dentro: a regra é uma só) e nenhum link simbólico no caminho."""
    if not isinstance(rel, str) or not rel or "\x00" in rel:
        raise Refusal(_("value_file that is not a path: {file}").format(file=repr(rel)))
    given = pathlib.PurePath(rel)
    if ".." in given.parts:
        raise Refusal(_("value_file with ..: {file} (the path does not leave the plan's folder)").format(
            file=repr(rel)))
    if given.is_absolute():
        path, walk = pathlib.Path(given), pathlib.Path(given.anchor)
        parts = given.parts[1:]
    else:
        if plan_dir is None:
            raise Refusal(_("relative value_file without the plan's folder: {file}").format(file=repr(rel)))
        path, walk, parts = pathlib.Path(plan_dir) / given, pathlib.Path(plan_dir), given.parts
    for p in parts:
        walk = walk / p
        if walk.is_symlink():
            raise Refusal(_("value_file goes through a symbolic link: {file}").format(file=rel))
    bases = [pathlib.Path(b).resolve() for b in (plan_dir, root) if b is not None]
    if not any(path.resolve().is_relative_to(b) for b in bases):
        raise Refusal(_("value_file outside the plan's folder and --root: {file}").format(file=rel))
    if not path.is_file():
        raise Refusal(_("value_file does not exist or is not a file: {file}").format(file=rel))
    data = path.read_bytes()
    try:
        return data.decode("utf-8"), sha256(data)
    except UnicodeDecodeError:
        raise Refusal(_("value_file is not UTF-8: {file}").format(file=rel)) from None


class Result:
    def __init__(self):
        self.order, self.before, self.after, self.verdicts, self.failed = [], {}, {}, {}, []
        self.value_files = {}  # o caminho como o plano o escreve: o sha256 dos bytes lidos


def run_check(root, ops, today, plan_dir=None):
    """Aplica o plano em memória: Result com os bytes de antes e de depois e o veredito de cada arquivo. Operação
    inválida sobe Refusal. O value_file de um set é lido aqui (relativo a plan_dir) e vira o value da operação."""
    res, graphs = Result(), {}
    for op in ops:
        if "value_file" in op:
            if op.get("op") != "set":
                raise Refusal(_("value_file only works in set, not in {op}").format(op=repr(op.get('op'))))
            if "value" in op:
                raise Refusal(_("set with value and value_file at the same time: {id}").format(id=op.get('id')))
            text, digest = read_value_file(plan_dir, op["value_file"], root)
            if res.value_files.setdefault(op["value_file"], digest) != digest:
                raise Refusal(_("value_file changed while the plan was read: {file}").format(file=op['value_file']))
            op = {**{k: v for k, v in op.items() if k != "value_file"}, "value": text}
        rel = op.get("file")
        if rel not in graphs:
            path = safe_file(root, rel)
            data = path.read_bytes()
            try:
                text = data.decode("utf-8")
            except UnicodeDecodeError:
                raise Refusal(_("{file} is not UTF-8").format(file=rel)) from None
            res.order.append(rel)
            res.before[rel] = data
            graphs[rel] = Graph(rel, text)
        apply_op(graphs[rel], op, today)
    for rel in res.order:
        res.after[rel] = graphs[rel].text.encode("utf-8")
    index = kg_validate.corpus_index(root)
    for rel in res.order:
        index[rel] = set(kg_validate.text_facts(kg_validate.as_source(rel, graphs[rel].text))[0])
    doc = kg_validate.judge([(rel, kg_validate.as_source(rel, graphs[rel].text)) for rel in res.order], corpus=index)
    for r in doc["results"]:
        res.verdicts[r["source"]] = r
        if r["verdict"] != "PASS":
            res.failed.append(r["source"])
    return res


def report(res, out):
    for rel in res.order:
        a = res.before[rel].decode("utf-8").splitlines(keepends=True)
        b = res.after[rel].decode("utf-8").splitlines(keepends=True)
        out.write("".join(difflib.unified_diff(a, b, f"a/{rel}", f"b/{rel}")))
        if b and not b[-1].endswith("\n"):
            out.write("\n")
    for rel in res.order:
        r = res.verdicts[rel]
        must, should = r["summary"]["MUST"], r["summary"]["SHOULD"]
        codes = ", ".join(f"{c}×{n}" for c, n in sorted(must.items())) or _("no MUST")
        out.write(_("verdict {file}: {verdict} ({codes}; {count} SHOULD warning(s))").format(
            file=rel, verdict=r['verdict'], codes=codes, count=sum(should.values())) + "\n")
    for rel in res.order:
        out.write(_("sha256 {file}: before {before} after {after}").format(
            file=rel, before=sha256(res.before[rel]), after=sha256(res.after[rel])) + "\n")
    for rel, digest in res.value_files.items():
        out.write(f"sha256 value_file {rel}: {digest}\n")


def expect_doc(res, plan_sha):
    return {"schema": EXPECT_SCHEMA, "plan_sha256": plan_sha,
            "files": {rel: {"before_sha256": sha256(res.before[rel]), "after_sha256": sha256(res.after[rel])}
                      for rel in res.order},
            "value_files": dict(res.value_files)}


def atomic_write(path, data):
    """Troca o arquivo de uma vez: o tmp na mesma pasta, fsync e os.replace; o modo do arquivo de antes fica."""
    mode = path.stat().st_mode & 0o7777 if path.exists() else None
    fd, tmp = tempfile.mkstemp(prefix="." + path.name + ".", suffix=".kg-change-tmp", dir=str(path.parent))
    try:
        with os.fdopen(fd, "wb") as fh:
            fh.write(data)
            fh.flush()
            os.fsync(fh.fileno())
        if mode is not None:
            os.chmod(tmp, mode)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise
    if hasattr(os, "O_DIRECTORY"):
        try:
            dfd = os.open(str(path.parent), os.O_RDONLY | os.O_DIRECTORY)
        except OSError:
            return
        try:
            os.fsync(dfd)
        except OSError:
            pass
        finally:
            os.close(dfd)


def receipt_path_for(root, receipt, plan_sha, res):
    if receipt:
        path = pathlib.Path(receipt)
        if path.name.endswith((".kg.yaml", ".kg.json")) or not path.name.endswith(".json"):
            raise Refusal(_("the receipt is a .json and never .kg.yaml nor .kg.json: it cannot become a graph"))
        return path
    if (root / RECEIPT_DIR).is_symlink():
        raise Refusal(_("{folder} is a symbolic link: the receipt does not leave --root; nothing written").format(
            folder=RECEIPT_DIR))
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")
    digest = sha256((plan_sha + "".join(sha256(res.before[r]) for r in res.order)).encode())[:12]
    return root / RECEIPT_DIR / f"{stamp}-{digest}.json"


def write_receipt(path, receipt):
    """Grava o recibo antes de qualquer troca: a falha aqui é recusa (rc 1), e nada foi trocado."""
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        if path.exists():
            raise Refusal(_("the receipt already exists: {path}").format(path=path))
        atomic_write(path, (json.dumps(receipt, ensure_ascii=False, indent=1) + "\n").encode("utf-8"))
    except OSError as exc:
        raise Refusal(_("the receipt cannot be written to {path} ({error}); nothing written").format(
            path=path, error=exc.strerror or exc)) from None


def _test_fail(i):
    if os.environ.get(ENV_FAIL_SWAP) == str(i):
        raise OSError(_("failure forced by the test at swap {n}").format(n=i))


def _test_exit_after(i):
    if os.environ.get(ENV_EXIT_AFTER) == str(i):
        os._exit(9)


def swap_all(root, res, receipt_path, receipt):
    """Grava o recibo e troca cada arquivo; na falha, desfaz as trocas feitas e sobe SwapFailed."""
    write_receipt(receipt_path, receipt)  # ANTES da 1ª troca: a morte no meio do caminho já tem o recibo
    done = []
    try:
        for i, rel in enumerate(res.order, 1):
            path = root / rel
            if sha256(path.read_bytes()) != sha256(res.before[rel]):
                raise OSError(_("{file} changed between the check and the swap").format(file=rel))
            _test_fail(i)
            atomic_write(path, res.after[rel])
            done.append(rel)
            _test_exit_after(i)
    except OSError as exc:
        undone = []
        for rel in reversed(done):
            try:
                atomic_write(root / rel, res.before[rel])
            except OSError:
                undone.append(rel)
        if undone:
            raise SwapFailed(_("the swap failed ({error}) and so did the undo, in {files}: run kg_change.py revert "
                               "{receipt} --root {root}").format(error=exc, files=', '.join(undone),
                                                                 receipt=receipt_path, root=root)) from None
        raise SwapFailed(_("the swap failed ({error}); the {count} swap(s) done were undone").format(
            error=exc, count=len(done))) from None


def cmd_check(args, out):
    root = pathlib.Path(args.root)
    ops, plan_sha = load_plan(args.plan)
    res = run_check(root, ops, args.today, plan_dir=pathlib.Path(args.plan).parent)
    report(res, out)
    if args.out:
        pathlib.Path(args.out).write_text(json.dumps(expect_doc(res, plan_sha), indent=1) + "\n", encoding="utf-8")
    if res.failed:
        out.write(_("FAIL: {files}; nothing would be written").format(files=', '.join(res.failed)) + "\n")
        return 1
    if all(res.after[r] == res.before[r] for r in res.order):
        out.write(_("NOTHING CHANGED: the plan changes no file") + "\n")
    out.write(_("PASS: the plan can be applied") + "\n")
    return 0


def cmd_apply(args, out):
    root = pathlib.Path(args.root)
    ops, plan_sha = load_plan(args.plan)
    res = run_check(root, ops, args.today, plan_dir=pathlib.Path(args.plan).parent)
    report(res, out)
    if args.expect:
        try:
            exp = json.loads(pathlib.Path(args.expect).read_text(encoding="utf-8"))
        except (OSError, UnicodeDecodeError, ValueError) as exc:
            raise Refusal(_("unreadable --expect: {error}").format(error=exc)) from None
        if not isinstance(exp, dict) or exp.get("schema") != EXPECT_SCHEMA:
            raise Refusal(_("--expect is not the output of check (kg-change.check/1)"))
        if exp.get("plan_sha256") != plan_sha:
            raise Refusal(_("the plan changed since the check; nothing written"))
        seen = exp.get("value_files") or {}
        for rel, digest in res.value_files.items():
            if seen.get(rel) != digest:
                raise Refusal(_("the value_file {file} changed since the check; nothing written").format(file=rel))
        now = expect_doc(res, plan_sha)["files"]
        if set(exp.get("files") or {}) != set(now):
            raise Refusal(_("the files of the plan are not those of the check; nothing written"))
        for rel, shas in now.items():
            if exp["files"][rel].get("before_sha256") != shas["before_sha256"]:
                raise Refusal(_("{file} changed since the check; nothing written").format(file=rel))
            if exp["files"][rel].get("after_sha256") != shas["after_sha256"]:
                raise Refusal(_("{file} would come out different from the check; nothing written").format(file=rel))
    if res.failed:
        raise Refusal(_("FAIL: {files}; nothing written").format(files=', '.join(res.failed)))
    res.order = [rel for rel in res.order if res.after[rel] != res.before[rel]]
    if not res.order:
        out.write(_("NOTHING CHANGED: the plan changes no file; nothing written, no receipt") + "\n")
        return 0
    receipt_path = receipt_path_for(root, args.receipt, plan_sha, res)
    receipt = {"schema": RECEIPT_SCHEMA,
               "created_at": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
               "plan_sha256": plan_sha, "operations": ops, "value_files": dict(res.value_files),
               "files": [{"file": rel, "before_sha256": sha256(res.before[rel]),
                          "after_sha256": sha256(res.after[rel]), "before_text": res.before[rel].decode("utf-8")}
                         for rel in res.order]}
    swap_all(root, res, receipt_path, receipt)
    for rel in res.order:
        if sha256((root / rel).read_bytes()) != sha256(res.after[rel]):
            raise SwapFailed(_("{file} did not end with the expected sha256; run revert with {receipt}").format(
                file=rel, receipt=receipt_path))
    out.write(_("APPLIED: {count} file(s); receipt at {receipt}").format(count=len(res.order), receipt=receipt_path)
              + "\n")
    return 0


def cmd_revert(args, out):
    root = pathlib.Path(args.root)
    try:
        receipt = json.loads(pathlib.Path(args.receipt).read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, ValueError) as exc:
        raise Refusal(_("unreadable receipt: {error}").format(error=exc)) from None
    if not isinstance(receipt, dict) or receipt.get("schema") != RECEIPT_SCHEMA or not isinstance(
            receipt.get("files"), list):
        raise Refusal(_("not a kg_change receipt (kg-change.receipt/1)"))
    todo = []
    for entry in receipt["files"]:
        rel, before = entry.get("file"), entry.get("before_text")
        if not isinstance(before, str) or sha256(before.encode("utf-8")) != entry.get("before_sha256"):
            raise Refusal(_("the receipt does not match: the before text of {file} does not have the recorded "
                            "sha256").format(file=rel))
        path = safe_file(root, rel)
        current = sha256(path.read_bytes())
        if current == entry["before_sha256"]:
            out.write(_("{file}: already at before").format(file=rel) + "\n")
        elif current == entry.get("after_sha256"):
            todo.append((rel, path, before.encode("utf-8"), entry["before_sha256"]))
        else:
            raise Refusal(_("{file} changed after the apply (sha256 {sha256}, neither the before nor the after "
                            "one); nothing reverted").format(file=rel, sha256=current))
    for rel, path, data, want in todo:
        try:
            atomic_write(path, data)
        except OSError as exc:
            raise SwapFailed(_("restoring {file} failed ({error}); run revert again").format(
                file=rel, error=exc)) from None
        if sha256(path.read_bytes()) != want:
            raise SwapFailed(_("{file} did not return to the before sha256").format(file=rel))
        out.write(_("{file}: reverted ({sha256})").format(file=rel, sha256=want) + "\n")
    if todo:  # o aviso, sem veto: o revert devolve os bytes de antes, mesmo que eles já reprovassem
        index = kg_validate.corpus_index(root)
        doc = kg_validate.judge([(rel, kg_validate.as_source(rel, data.decode("utf-8"))) for rel, _p, data, _w in todo],
                                corpus=index)
        for r in doc["results"]:
            if r["verdict"] != "PASS":
                codes = ", ".join(sorted(r["summary"]["MUST"]))
                out.write(_("WARNING: {file} is back at before and fails MUST ({codes}); revert does not veto").format(
                    file=r['source'], codes=codes) + "\n")
    out.write(_("REVERTED: {count} file(s) returned to before").format(count=len(todo)) + "\n")
    return 0


def main(argv=None, out=None):
    out = out or sys.stdout
    parser = argparse.ArgumentParser(prog="kg_change.py", description=_("The change plan by id of a .kg.yaml."))
    sub = parser.add_subparsers(dest="cmd", required=True)
    for name in ("check", "apply"):
        p = sub.add_parser(name)
        p.add_argument("plan")
        p.add_argument("--root", required=True)
        p.add_argument("--today", default=datetime.datetime.now(datetime.timezone.utc).date().isoformat(),
                       help=argparse.SUPPRESS)
        if name == "check":
            p.add_argument("--out", help=_("write the before and after sha256 to a JSON for apply --expect"))
        else:
            p.add_argument("--expect", help=_("the output of check --out: vetoes if anything changed since then"))
            p.add_argument("--receipt", help=_("the .json path of the receipt (default: <root>/.kg-change/...)"))
    p = sub.add_parser("revert")
    p.add_argument("receipt")
    p.add_argument("--root", required=True)
    args = parser.parse_args(argv)
    if not pathlib.Path(args.root).is_dir():
        parser.error(_("--root is not a folder: {root}").format(root=args.root))
    try:
        return {"check": cmd_check, "apply": cmd_apply, "revert": cmd_revert}[args.cmd](args, out)
    except Refusal as exc:
        out.write(_("REFUSED: {error}").format(error=exc) + "\n")
        return 1
    except SwapFailed as exc:
        out.write(_("FAILED: {error}").format(error=exc) + "\n")
        return 3


if __name__ == "__main__":
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")
    sys.exit(main())
