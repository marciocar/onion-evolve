#!/usr/bin/env python3
"""Leitor de referência NEUTRO do .kg.yaml: valida grafos contra um JSON Schema.

Depende só de Python 3, PyYAML e jsonschema, e não depende de nenhum harness de agente. Também é o instrumento
da medição que deu origem ao contrato (o "spike", opções --spike e --json).

Camadas medidas por arquivo:
  1. parse   — YAML válido, um documento só, raiz é mapa;
  2. schema  — o JSON canônico (datas em ISO, chaves em string) cumpre o schema;
  3. integrity — ids únicos, arestas sem ponta órfã e nenhum nó de grau 0 (o que JSON Schema não alcança).

Também é o leitor de referência da suíte spec/conformance/: codes(text, validator) devolve os
códigos MUST estáveis (parse.*, form.*, integrity.*) que tools/kg_conformance.py compara.

Saída humana (o CLI): por arquivo, o veredito e os códigos com o MESMO vocabulário do gate (kg_gate.py) e
da suíte, os de codes() e warnings() (parse.*, form.*, integrity.*, yaml.*), com a contagem de ocorrências:
  REPROVA <arquivo>   MUST  form.required.node.provenance ×33 · yaml.forbidden-key-on ×7
                      SHOULD form.required.node.verified_at ×33
  PASSA   <arquivo>   (SHOULD só avisa, não reprova)
Sem --schema, o contrato é o vigente (CONTRACT_MUST) e os avisos são do SHOULD dele (CONTRACT_SHOULD). Com
--schema S, o SHOULD é --should-schema, ou o vizinho S.should.schema.json quando existe, ou nenhum.

O .kg.json (o mesmo modelo de dados em JSON) é lido pelo parser JSON no perfil do contrato (RFC 8259 e I-JSON): um
arquivo *.json vira JsonText (as_source), e '-' segue --stdin-format yaml|json. No .kg.json, inteiro fora de
±(2^53−1) reprova como form.type; surrogate solto, mais de 128 coleções aninhadas, espaço fora da RFC e BOM que não é o
inicial reprovam como parse.yaml-error. No .kg.yaml, os três primeiros são os avisos yaml.unsafe-integer,
yaml.lone-surrogate e yaml.depth-over-128.

--corpus DIR liga a conferência da ponta externa das external_edges (v4.3) contra os .kg.yaml e .kg.json sob DIR.
--due AAAA-MM-DD troca o veredito pelo relatório de vencimento (v4.8): o nó com reverify_every cujo verified_at
somado à cadência já passou na data, o que tem cadência e não tem carimbo, e o que só tem reverify_on (por evento,
sem data). Vence o que vence na data ou antes. Nunca muda o veredito nem julga o grafo: o rc é 0, ou 2 com entrada
quebrada; um arquivo que não parseia sai no relatório (NÃO LIDO, broken no JSON). Com --format json, o relatório sai no
formato kg-ssot.due/1 (spec/due.schema.json). Desde o v4.23, o relatório lista também o prazo de expurgo do grafo
inteiro (meta.x_dispose_by): o vencido, o suspenso por um x_hold vigente e, num grafo com x_dispose_by, todo nó com
retain_for como conflito a decidir pelo dono, sem calcular vigência. O vencimento abre o procedimento; nada é apagado.
--rituals QUANDO troca o veredito pelo relatório do ritmo (kg_rituals.py): por dono, o ritual (o nó com x_ritual) com
falha aberta, nunca executado, atrasado (pela cadência ou pelo calendário), só por evento ou em dia. QUANDO é uma data
AAAA-MM-DD (o fim do dia, no fuso de cada ritual) ou um instante RFC 3339 com fuso. --runs ARQ (repetível) lê o
registro de execuções do executor (CloudEvents 1.0, um por execução), e --grace PT30M dá a folga do executor. O
calendário só se expande com o extra rituals (python-dateutil). Nunca muda o veredito: o rc é 0, ou 2 com entrada
quebrada. Com --format json, o relatório sai no formato kg-ssot.rituals/1 (spec/rituals.schema.json).
--where acrescenta, por arquivo, uma linha por ocorrência com o nó ou a aresta (where()); a saída padrão não muda.
--spike troca a saída humana e o rc pelos do spike (check() e classify(), perfil Yaml12BoolLoader), para
reproduzir a medição do spike. --json OUT grava SEMPRE o formato do spike ({summary, results}),
congelado, para as medições gravadas seguirem reproduzíveis.

rc: 0 todo arquivo passa no MUST (com --spike: em schema + integridade) · 1 algum reprova · 2 entrada
quebrada (schema ou arquivo ilegível, git show que falha).

Uso:
  kg_validate.py [--schema S [--should-schema S2]] [--stdin-format yaml|json] FILE...
  kg_validate.py --schema S --git REPO --rev SHA --list LISTFILE [--json OUT] [--spike]
  kg_validate.py --due AAAA-MM-DD [--format json] FILE...
  kg_validate.py --rituals AAAA-MM-DD|INSTANTE [--runs ARQ]... [--grace PT30M] [--format json] FILE...
"""
import argparse
import bisect
import calendar
import ast
import collections
import datetime
import functools
import hashlib
import json
import math
import os
import pathlib
import subprocess
import sys
import threading

import re

import yaml
from jsonschema import Draft202012Validator, FormatChecker, validators
from jsonschema.exceptions import ValidationError

if __package__:  # no pacote kg_ssot
    from . import kg_i18n
else:  # como script, no repo e no vendor
    # sem .pyc do kg_i18n dentro do vendor, que o kg_vendor check acusaria como arquivo a mais
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
    import kg_i18n  # noqa: E402
_ = kg_i18n._


def _home():
    """A raiz que tem o spec/: ao lado do módulo no pacote instalado (kg_ssot/spec), no pai no repo e no vendor
    (tools/ ao lado de spec/)."""
    here = pathlib.Path(__file__).resolve().parent
    return here if (here / "spec" / "release.json").is_file() else here.parent


_ROOT = _home()
# O contrato VIGENTE, num lugar só: a suíte, o gate e as outras ferramentas leem daqui.
CONTRACT_MUST = _ROOT / "spec" / "kg-contract-v4.schema.json"
CONTRACT_SHOULD = _ROOT / "spec" / "kg-contract-v4.should.schema.json"
# A versão do contrato que este leitor julga. Uma regra que só o leitor vê (o perfil YAML, a quebra de linha) não muda
# os bytes dos schemas sozinha: a higiene cobra que a descrição de um deles declare "No v<versão>", e é isso que
# move o sha256 que o gate guarda como identidade.
CONTRACT_VERSION = "4.37"


class Yaml12BoolLoader(yaml.SafeLoader):
    """SafeLoader com booleanos do YAML 1.2: só true/false.

    O PyYAML segue o YAML 1.1, em que on/off/yes/no viram booleano. O spike mediu o dano: a chave
    `on:` das arestas TRANSITIONS virava True, o evento referenciado parecia órfão e este leitor
    discordava do radar no MESMO arquivo. O perfil de YAML é parte do contrato, não detalhe.
    """


Yaml12BoolLoader.yaml_implicit_resolvers = {
    ch: [(tag, rx) for tag, rx in rs if tag != "tag:yaml.org,2002:bool"]
    for ch, rs in yaml.SafeLoader.yaml_implicit_resolvers.items()
}
Yaml12BoolLoader.add_implicit_resolver(
    "tag:yaml.org,2002:bool", re.compile(r"^(?:true|True|TRUE|false|False|FALSE)$"), list("tTfF"))


def _bool_loader_timestamp(loader, node):
    """O !!timestamp explícito com texto que não é data: o construtor do PyYAML quebrava com AttributeError (match None),
    e o check() saía com traceback. Vira erro de parse; a data válida segue o construtor de sempre."""
    if not yaml.constructor.SafeConstructor.timestamp_regexp.match(loader.construct_scalar(node)):
        raise yaml.constructor.ConstructorError(None, None, "!!timestamp sem data", node.start_mark)
    return yaml.constructor.SafeConstructor.construct_yaml_timestamp(loader, node)


Yaml12BoolLoader.add_constructor("tag:yaml.org,2002:timestamp", _bool_loader_timestamp)


class DuplicateKeyError(yaml.constructor.ConstructorError):
    """Chave repetida num mapa: o YAML 1.2 exige chaves únicas, e o PyYAML ficaria com a última."""


class Yaml12CoreLoader(Yaml12BoolLoader):
    """O perfil YAML do contrato (desde o v1): YAML 1.2 core.

    Além dos booleanos, inteiros e floats seguem o core schema do 1.2 (sem sexagesimal 1:30, sem
    octal 017 nem binário do 1.1), data sem aspas é string, `<<` é chave comum (o 1.2 não tem merge)
    e chave repetida é erro. O Yaml12BoolLoader fica como está: é o
    perfil com que o spike mediu, e a medição tem de continuar reproduzível.
    """

    def construct_mapping(self, node, deep=False):
        """Chaves na forma JSON (true, null, 1.0) e únicas nessa forma.

        Construir com a chave Python perderia dado antes de qualquer checagem: 1 e 1.0 (e True e 1)
        são a mesma chave num dict. Na forma JSON, 1 e 1.0 são distintas e 1 e "1" colidem, que é
        o que um leitor JS vê.
        """
        if not isinstance(node, yaml.MappingNode):
            raise yaml.constructor.ConstructorError(None, None, f"esperava um mapa, achei {node.id}", node.start_mark)
        mapping = {}
        for key_node, value_node in node.value:
            key = self.construct_object(key_node, deep=True)
            if isinstance(key, (dict, list)):
                raise yaml.constructor.ConstructorError(None, None, "chave composta (mapa ou lista)", key_node.start_mark)
            jk = json_key(key)
            if jk in mapping:
                raise DuplicateKeyError(None, None, f"chave repetida: {jk!r}", key_node.start_mark)
            mapping[jk] = self.construct_object(value_node, deep=deep)
        return mapping

    def compose_node(self, parent, index):
        """Duas construções raras que o perfil recusa (decisão de contrato de 2026-10-19, «o mais estrito nos três»): a tag
        ! sem nome (também !<!>), em escalar ou coleção, e o !!timestamp explícito cujo texto não é data na forma
        estrita (STRICT_TIMESTAMP). Só no parser puro: o loader_for manda para cá todo texto em que elas podem estar."""
        event = self.peek_event()
        tag = getattr(event, "tag", None)
        if tag == "!":
            raise yaml.composer.ComposerError(None, None, "tag ! sem nome", event.start_mark)
        if (tag == "tag:yaml.org,2002:timestamp" and isinstance(event, yaml.ScalarEvent)
                and not STRICT_TIMESTAMP.fullmatch(event.value)):
            raise yaml.composer.ComposerError(None, None, f"!!timestamp sem data: {event.value!r}", event.start_mark)
        if (isinstance(event, yaml.ScalarEvent) and event.style in ("'", '"')
                and event.start_mark.line != event.end_mark.line):
            if QUOTED_TAB_INDENT(event):
                raise yaml.composer.ComposerError(None, None, "tab no começo de uma continuação entre aspas", event.start_mark)
            cols = getattr(self, "_block_cols", [])
            if QUOTED_SHORT_INDENT(event, cols[-1] if cols else -1):
                raise yaml.composer.ComposerError(None, None, "continuação entre aspas menos indentada que a coleção dona",
                                                  event.start_mark)
        if isinstance(event, (yaml.MappingStartEvent, yaml.SequenceStartEvent)) and not event.flow_style:
            # a coluna da coleção em bloco que contém o que vem dentro dela (para a indentação da continuação)
            if not hasattr(self, "_block_cols"):
                self._block_cols = []
            # a coluna do bloco vem do end_mark: o start_mark aponta a âncora ou a tag, quando há (achado da revisão)
            end = event.end_mark
            col = end.column
            if isinstance(event, yaml.SequenceStartEvent) and end.buffer[end.pointer:end.pointer + 1] != "-":
                col -= 1
            self._block_cols.append(col)
            try:
                return super().compose_node(parent, index)
            finally:
                self._block_cols.pop()
        return super().compose_node(parent, index)


# O !!timestamp explícito aceito pelo perfil: a interseção do construtor do PyYAML com o do leitor JS, sem tab. Mês e dia
# com 1 ou 2 dígitos, hora com 1 ou 2, minuto e segundo com 2, fração com pelo menos um dígito, fuso Z, ±H, ±HH ou ±HH:MM
# (hora do fuso até 29) e só espaço entre a data e a hora. A data sem tag segue o resolvedor implícito (yaml.unquoted-date).
STRICT_TIMESTAMP = re.compile(
    r"[0-9]{4}-[0-9]{1,2}-[0-9]{1,2}(?:(?:[Tt]| +)[0-9]{1,2}:[0-9]{2}:[0-9]{2}(?:\.[0-9]+)?(?: *(?:Z|[-+][012]?[0-9](?::[0-9]{2})?))?)?")


def QUOTED_TAB_INDENT(event):
    """O texto entre aspas de várias linhas tem tab no espaço inicial de alguma linha de continuação? O perfil a recusa nos
    dois leitores (decisão de contrato de 2026-10-20, v4.5): o yaml do JS já recusava parte dos casos pela coluna, e a
    regra explícita, mais estrita, é a mesma nos dois. Lê o texto cru do escalar pelas marcas do parser puro, e só
    \r e \n quebram linha, como no leitor JS."""
    buf = getattr(event.start_mark, "buffer", None)
    if not isinstance(buf, str):  # só o parser puro tem o texto nas marcas; sem ele, falha fechado
        raise yaml.composer.ComposerError(None, None, "texto entre aspas sem o texto cru para conferir o tab", event.start_mark)
    raw = buf[event.start_mark.pointer:event.end_mark.pointer]
    return any("\t" in re.match(r"[ \t]*", line).group() for line in re.split(r"\r\n|\r|\n", raw)[1:])


def QUOTED_SHORT_INDENT(event, column):
    """A linha de continuação do texto entre aspas tem indentação menor ou igual à coluna da coleção em bloco que o
    contém (column; -1 na raiz)? A especificação do YAML 1.2 pede a continuação mais indentada que o bloco, o yaml do
    JS a recusa, e o perfil recusa nos dois (decisão de contrato de 2026-10-20, v4.6). Linha só de espaço não conta (é
    linha vazia). Lê o texto cru pelas marcas do parser puro; sem ele, falha fechado."""
    buf = getattr(event.start_mark, "buffer", None)
    if not isinstance(buf, str):
        raise yaml.composer.ComposerError(None, None, "texto entre aspas sem o texto cru para conferir a indentação",
                                          event.start_mark)
    raw = buf[event.start_mark.pointer:event.end_mark.pointer]
    for line in re.split(r"\r\n|\r|\n", raw)[1:]:
        if line.strip(" \t") and len(line) - len(line.lstrip(" ")) <= column:
            return True
    return False


class UnquotedDate(str):
    """Data escrita sem aspas. No YAML 1.2 core ela é string, e é string que o leitor devolve (sem
    quebrar em 2026-02-30); a subclasse só marca que um leitor YAML 1.1 a leria como data."""


Yaml12CoreLoader.yaml_implicit_resolvers = {
    ch: [(tag, rx) for tag, rx in rs
         if tag not in ("tag:yaml.org,2002:int", "tag:yaml.org,2002:float", "tag:yaml.org,2002:merge")]
    for ch, rs in Yaml12BoolLoader.yaml_implicit_resolvers.items()
}
Yaml12CoreLoader.add_implicit_resolver(
    "tag:yaml.org,2002:int", re.compile(r"^(?:[-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+)$"), list("-+0123456789"))
Yaml12CoreLoader.add_implicit_resolver(
    "tag:yaml.org,2002:float",
    re.compile(r"^(?:[-+]?(?:\.[0-9]+|[0-9]+(?:\.[0-9]*)?)(?:[eE][-+]?[0-9]+)?|[-+]?\.(?:inf|Inf|INF)|\.(?:nan|NaN|NAN))$"),
    list("-+.0123456789"))


def _core_int(loader, node):
    v = loader.construct_scalar(node)
    try:
        return int(v[2:], 8) if v.startswith("0o") else int(v[2:], 16) if v.startswith("0x") else int(v)
    except ValueError:  # !!int explícito num valor que o 1.2 core não lê como inteiro (0b11): é erro de parse, não crash
        raise yaml.constructor.ConstructorError(None, None, f"inteiro inválido no YAML 1.2: {v!r}", node.start_mark)


Yaml12CoreLoader.add_constructor("tag:yaml.org,2002:int", _core_int)
Yaml12CoreLoader.add_constructor("tag:yaml.org,2002:timestamp",
                                 lambda loader, node: UnquotedDate(loader.construct_scalar(node)))


_CPARSER = getattr(getattr(yaml, "cyaml", None), "CParser", None)
if _CPARSER is not None:
    class Yaml12CoreCLoader(_CPARSER, Yaml12CoreLoader):
        """O mesmo perfil YAML 1.2 com o parser em C da libyaml (cerca de 10x mais rápido num grafo grande).

        Só o scanner e o parser mudam: o resolvedor (booleanos, inteiros e floats do 1.2, data como string) e o
        construtor (chave repetida, chave na forma JSON) são os do Yaml12CoreLoader. O teste
        test_parser_em_c_e_igual_ao_puro exige o mesmo resultado nos dois sobre toda a suíte de conformidade."""

        def __init__(self, stream):
            _CPARSER.__init__(self, stream)
            yaml.constructor.SafeConstructor.__init__(self)
            yaml.resolver.Resolver.__init__(self)

    FAST_LOADER = Yaml12CoreCLoader
else:  # sem libyaml, o perfil é o mesmo, só mais lento
    FAST_LOADER = Yaml12CoreLoader


def _ecma_pattern(validator, pattern, instance, schema):
    """pattern com a semântica do ECMA-262, que o JSON Schema adota.

    Em Python, `$` casa também antes de um `\n` final; em ECMA-262 (e num leitor JS), não. Sem isto,
    o id "A\n" passava aqui e reprovava num port JS: divergência medida pela revisão da suíte.
    """
    if not validator.is_type(instance, "string"):
        return
    m = re.search(pattern, instance)
    if m is None or (pattern.endswith("$") and not pattern.endswith("\\$") and m.end() != len(instance)):
        yield ValidationError(f"{instance!r} does not match {pattern!r}")


def make_validator(schema):
    """O validador do leitor de referência: Draft 2020-12 com pattern em semântica ECMA-262.

    propertyNames guarda os nomes de chave que já passaram por subschema: o resultado depende só do nome e do
    subschema, e as chaves se repetem em cada nó (medido em 2026-10-13: 4,5 s de 10 s num grafo de 3.123 nós)."""
    passed = set()

    def property_names(validator, names_schema, instance, schema):
        if not validator.is_type(instance, "object"):
            return
        key = id(names_schema)  # o subschema vive enquanto o validador vive (o schema é dele)
        for name in instance:
            if (key, name) in passed:
                continue
            errors = list(validator.descend(instance=name, schema=names_schema))
            if errors:
                yield from errors
            else:
                passed.add((key, name))
    cls = validators.extend(Draft202012Validator, {"pattern": _ecma_pattern, "propertyNames": property_names})
    return cls(schema, format_checker=FormatChecker(formats=["date"]))


class NonFinite:
    """.nan ou .inf no lugar de um valor: não é número, texto, objeto nem lista para o schema."""
    __slots__ = ("text",)

    def __init__(self, text):
        self.text = text

    def __repr__(self):
        return f"NonFinite({self.text})"


def _contains(value, hit):
    """Algum valor sob `value` (ele incluído) satisfaz hit? Sem recursão: a profundidade do documento não pesa na
    pilha (O2 da medição da opção b)."""
    stack = [value]
    while stack:
        v = stack.pop()
        if hit(v):
            return True
        if isinstance(v, dict):
            stack.extend(v.values())
        elif isinstance(v, list):
            stack.extend(v)
    return False


def _is_non_finite(v):
    return isinstance(v, NonFinite)


MAX_SAFE_INTEGER = 2 ** 53 - 1  # o I-JSON (RFC 7493): acima disto, um double não guarda o inteiro exato


def is_unsafe_integer(v):
    """Número de valor inteiro com módulo acima de 2^53−1, escrito como inteiro ou como float (9007199254740993,
    1e20): o perfil JSON o recusa, porque um leitor JS (double) perde o valor exato. O .nan e o .inf ficam com o
    NonFinite; o bool não é número aqui."""
    if isinstance(v, bool):
        return False
    if isinstance(v, int):
        return abs(v) > MAX_SAFE_INTEGER
    return isinstance(v, float) and math.isfinite(v) and v.is_integer() and abs(v) > MAX_SAFE_INTEGER


NESTED = {"node": ("provenance",)}  # objetos aninhados que o contrato define: o código desce neles


def _scoped_type_codes(doc, hit):
    """form.type.<escopo>.<campo> para cada campo do documento sob o qual algum valor satisfaz hit (um valor fora
    do modelo JSON): o mesmo caminho de códigos do .nan/.inf, também onde o schema não tem tipo (x_, chave
    desconhecida, dentro de lista). Um item de nodes ou edges que é ele mesmo o valor vira o campo item."""
    def contains(v):
        return _contains(v, hit)
    out = set()
    for key, value in doc.items():
        if key in ("nodes", "edges") and isinstance(value, list):
            scope = "node" if key == "nodes" else "edge"
            for item in value:
                if hit(item):
                    out.add(f"form.type.{scope}.item")
                elif isinstance(item, dict):
                    for k, v in item.items():
                        if k in NESTED.get(scope, ()) and isinstance(v, dict):  # objeto que o schema define
                            out |= {f"form.type.{scope}.{k}.{kk}" for kk, vv in v.items() if contains(vv)}
                        elif contains(v):
                            out.add(f"form.type.{scope}.{k}")
        elif key == "meta" and isinstance(value, dict):
            out |= {f"form.type.meta.{k}" for k, v in value.items() if contains(v)}
        elif contains(value):
            out.add(f"form.type.top.{key}")
    return out


def non_finite_codes(doc):
    """form.type para .nan/.inf em QUALQUER posição, também onde o schema não tem tipo (x_, chave
    desconhecida, dentro de lista): o JSON não os representa, e um leitor JS perderia o dado."""
    return _scoped_type_codes(doc, _is_non_finite)


def unsafe_integer_codes(doc):
    """form.type para o inteiro fora de ±(2^53−1) (is_unsafe_integer), com o caminho de non_finite_codes. É MUST no
    .kg.json; no .kg.yaml o mesmo achado é o aviso yaml.unsafe-integer (a rampa do CRITERIA.md do v2)."""
    return _scoped_type_codes(doc, is_unsafe_integer)


def json_key(k):
    """A chave como um leitor JSON/JS a veria: true, null, 1.0, e não True, None."""
    return k if isinstance(k, str) else json.dumps(k) if isinstance(k, (bool, int, float)) or k is None else str(k)


def canonical(value, json_keys=False):
    """YAML -> JSON canônico: datas viram ISO e chaves viram string.

    json_keys=True (contrato v1) usa a forma JSON das chaves e acusa colisão (1 e '1' viram a mesma
    chave): DuplicateKeyError. O default é o do spike, que precisa seguir reproduzível.
    """
    if isinstance(value, dict):
        if not json_keys:
            return {str(k): canonical(v) for k, v in value.items()}
        out = {}
        for k, v in value.items():
            jk = json_key(k)
            if jk in out:
                raise DuplicateKeyError(None, None, f"chave repetida no modelo JSON: {jk!r}", None)
            out[jk] = canonical(v, True)
        return out
    if json_keys and isinstance(value, float) and not math.isfinite(value):
        # .nan e .inf existem no YAML 1.2 core e não no JSON: viram um valor opaco que nenhum tipo do
        # schema aceita (nem objeto), e o campo reprova como form.type (o vão entre o YAML e o JSON).
        return NonFinite(repr(value))
    if isinstance(value, list):
        return [canonical(v, json_keys) for v in value]
    if isinstance(value, (datetime.date, datetime.datetime)):
        return value.isoformat()
    return value


def scope_of(path):
    head = path[0] if path else None
    return {"meta": "meta", "nodes": "node", "edges": "edge"}.get(head, "top")


def classify(error):
    """Uma chave estável por regra violada, para contar e simular relaxamentos."""
    scope = scope_of(list(error.absolute_path))
    v = error.validator
    if v == "additionalProperties":
        allowed = set(error.schema.get("properties", {}))
        extra = sorted(set(error.instance) - allowed)
        return [f"{scope}.unknown-key:{k}" for k in extra]
    if v == "required":
        field = error.message.split("'")[1]
        suffix = "(PROD)" if "then" in error.schema_path else ""
        return [f"{scope}.missing:{field}{suffix}"]
    field = error.absolute_path[-1] if error.absolute_path else "?"
    if isinstance(field, int):
        field = "item"
    return [f"{scope}.{field}:{v}"]


# fullmatch nos três (EXTERNAL_REF, SLUG, ISO_PREFIX): o $ do Python casa antes de um \n final, e o do ECMA-262, o dos
# patterns do contrato e do leitor JS, não; com match, "a.kg.yaml#ID\n" passava aqui e virava dangling-external.
EXTERNAL_REF = re.compile(r"^(?:\.?[A-Za-z0-9_][A-Za-z0-9_.-]*/)*\.?[A-Za-z0-9_][A-Za-z0-9_.-]*\.kg\.(?:yaml|json)#[A-Za-z][A-Za-z0-9_]*$")


def is_external(ref):
    return isinstance(ref, str) and EXTERNAL_REF.fullmatch(ref) is not None


def item_place(key, index, item):
    """O lugar legível de um item: o nó pelo id (ou pela posição, contando de 1), a aresta pela posição e pelas pontas."""
    if key == "external_edges":
        if isinstance(item, dict):
            return f"aresta externa #{index + 1} ({item.get('from', '(o grafo)')} -> {item.get('to')})"
        return f"aresta externa #{index + 1}"
    if key == "nodes":
        nid = item.get("id") if isinstance(item, dict) else None
        return f"nó {nid}" if isinstance(nid, str) and nid else f"nó #{index + 1}"
    if isinstance(item, dict):
        return f"aresta #{index + 1} ({item.get('from')} -> {item.get('to')})"
    return f"aresta #{index + 1}"


def _located(doc, key):
    """Os mapas sob a chave com o lugar de cada um; a posição conta a lista inteira, como o autor a vê."""
    raw = doc.get(key)
    return [(x, item_place(key, i, x)) for i, x in enumerate(raw) if isinstance(x, dict)] if isinstance(raw, list) else []


def index_texts(items, cache=None):
    """[(caminho, texto)] → {caminho: {ids}}: o corpus montado de textos já lidos (por exemplo, por git show).
    cache (JudgeCache): os ids de um texto já visto vêm dele, sem parse."""
    index = {}
    for name, text in items:
        source = text if isinstance(text, JsonText) else as_source(name, text)  # o .kg.json pelo perfil JSON
        index[name] = set((cache.facts(source) if cache is not None else text_facts(source))[0])
    return index


def text_facts(text):
    """(ids, pontas externas) de um texto já na forma do leitor (as_source): os ids dos nós, como o corpus os indexa,
    e as pontas externas bem formadas das external_edges, [(caminho, id)], que são tudo o que o veredito lê do corpus
    (integrity_located). Texto que não parseia não tem nenhum dos dois."""
    _, doc, err = parse_v1(text)
    if not doc or err:
        return frozenset(), ()
    nodes = doc.get("nodes") if isinstance(doc.get("nodes"), list) else []
    ids = frozenset(str(n["id"]) for n in nodes if isinstance(n, dict) and n.get("id") is not None)
    ends = {tuple(ref.rsplit("#", 1)) for e, _ in _located(doc, "external_edges") for end in ("from", "to")
            for ref in (e.get(end),) if isinstance(ref, str) and "#" in ref and is_external(ref)}
    return ids, tuple(sorted(ends))


def external_info(text):
    """(usa external_edges?, {caminhos citados}), tirados do documento PARSEADO (o mesmo valor que is_external
    confere): escape YAML, chave entre aspas e continuação de linha não enganam, ao contrário de ler o texto cru
    (achado de revisão em 2026-10-10). O parse é o mesmo, guardado, que o gate já faz para medir."""
    if "external_edges" not in text and "\\" not in text:  # sem nenhuma das duas, nem a chave escapada existe
        return False, set()
    _, doc, err = parse_v1(text)  # o mesmo parse que codes() e warnings() reaproveitam
    if not doc or err or "external_edges" not in doc:
        return False, set()
    edges = doc["external_edges"] if isinstance(doc["external_edges"], list) else []
    return True, {ref.rsplit("#", 1)[0] for e in edges if isinstance(e, dict) for ref in (e.get("from"), e.get("to"))
                  if is_external(ref)}


def external_targets(text):
    """Os caminhos que as external_edges de um texto citam (external_info)."""
    return external_info(text)[1]


def uses_external(text):
    """O documento tem external_edges no topo, inclusive com a chave entre aspas (external_info)?"""
    return external_info(text)[0]


VENDOR_STAMP = ".kg-ssot-version"  # o carimbo que o kg_vendor.py grava na raiz do vendor


def vendor_dirs(paths):
    """As pastas do vendor do KG-SSOT entre caminhos relativos (com /): cada pasta abaixo da raiz que tem o carimbo
    VENDOR_STAMP, com a barra final. É a regra pública desde a 4.20.0: uma pasta com o carimbo é o vendor, e nada dentro
    dela é grafo do adotante, onde quer que ela esteja. O carimbo na própria raiz não conta: quem lê uma raiz que é o
    vendor quer ler os grafos dela, e o corpus não fica vazio em silêncio."""
    return tuple(sorted({p[: -len(VENDOR_STAMP)] for p in paths if p.endswith("/" + VENDOR_STAMP)}))


def in_vendor(name, dirs):
    """O caminho relativo name está dentro de uma das pastas de vendor_dirs()?"""
    return any(name.startswith(d) for d in dirs)


def find_vendor_dirs(root):
    """vendor_dirs() de uma raiz: os carimbos rastreados, se root está num repo git; senão, os do disco sob root. A lista
    do git vem sem pathspec e é filtrada aqui, como no gate: GIT_GLOB_PATHSPECS e GIT_LITERAL_PATHSPECS mudariam o que
    um pathspec casa."""
    out = subprocess.run(["git", "-C", str(root), "ls-files", "-z"], capture_output=True)
    if out.returncode == 0:
        paths = [n for n in out.stdout.decode("utf-8", "surrogateescape").split("\0") if n]
    else:
        base = pathlib.Path(root)
        paths = [p.relative_to(base).as_posix() for p in base.rglob(VENDOR_STAMP)
                 if ".git" not in p.relative_to(base).parts]
    return vendor_dirs(paths)


def untracked_note(root, env=None):
    """O aviso de um corpus que sai vazio só porque o git não rastreia os grafos de root (uma pasta ignorada, uma cópia
    ainda sem git add), ou None. A regra não muda: contam os rastreados. Fora de um repositório git, ou sem o git, None: um
    aviso nunca derruba quem o pede. env: o ambiente do git de quem lê (None herda o do processo), para o aviso olhar o
    mesmo repositório que a leitura olhou. As variáveis GIT_*_PATHSPECS saem: mudam o que um pathspec casa, e o aviso
    diria que nenhum grafo é rastreado com um rastreado numa subpasta."""
    globs = ("*.kg.yaml", "*.kg.json")
    env = {k: v for k, v in (os.environ if env is None else env).items()
           if not (k.startswith("GIT_") and k.endswith("_PATHSPECS"))}
    try:
        seen = subprocess.run(["git", "-C", str(root), "ls-files", "-z", "--", *globs], capture_output=True, env=env)
        if seen.returncode != 0 or seen.stdout:
            return None
        out = subprocess.run(["git", "-C", str(root), "ls-files", "-z", "--others", "--", *globs], capture_output=True,
                             env=env)
    except OSError:  # sem git no PATH: a leitura já diz o que tem a dizer
        return None
    n = out.stdout.count(b"\0")
    return _("git tracks no graph under {root}, so none was read; the folder has {n} untracked graph file(s) (git add "
             "them, or use a copy outside the repository)").format(root=root, n=n) if n else None


def corpus_index(root, files=None):
    """O corpus para conferir a ponta externa (v4.3): {caminho relativo a root: {ids}}. files: os caminhos a ler (o gate
    passa os grafos rastreados); sem files, os .kg.yaml e .kg.json rastreados se root é repo git, senão todo grafo sob
    root (desde o v4.7, a ponta externa pode ser um .kg.json).
    Arquivo ilegível entra sem ids. root que não é diretório é entrada quebrada (ValueError)."""
    root = pathlib.Path(root)
    if not root.is_dir():
        raise ValueError(_("corpus {root} is not a directory").format(root=root))
    if files is None:  # num repo git, os rastreados (como o gate); fora dele, todo arquivo regular sob root
        out = subprocess.run(["git", "-C", str(root), "ls-files", "-z", "--", "*.kg.yaml", "*.kg.json"],
                             capture_output=True)
        if out.returncode == 0:
            files = [n for n in out.stdout.decode("utf-8").split("\0") if n]
        else:
            files = sorted(p.relative_to(root).as_posix() for g in ("*.kg.yaml", "*.kg.json") for p in root.rglob(g)
                           if ".git" not in p.relative_to(root).parts)
    names = [n for n in files if (root / n).is_file()]  # FIFO, diretório e apagado ficam fora
    items = []
    for name in names:
        try:
            items.append((name, (root / name).read_text(encoding="utf-8")))
        except (OSError, UnicodeDecodeError):
            items.append((name, ""))
    return index_texts(items)


def integrity_located(doc, refs=("on",), corpus=None):
    """Os códigos de integridade com o lugar de cada ocorrência: lista de (código, lugar). corpus (corpus_index) liga
    a conferência da ponta externa das external_edges; sem ele, só a ponta local é conferida."""
    out = []
    nodes = _located(doc, "nodes")
    # Só ids presentes entram no conjunto: um sentinela como str(None) casaria com um nó de id "None".
    ids = collections.Counter(str(n["id"]) for n, _ in nodes if n.get("id") is not None)
    seen = collections.Counter()
    raw = doc.get("nodes") if isinstance(doc.get("nodes"), list) else []
    for n, place in nodes:
        if n.get("id") is not None:
            seen[str(n["id"])] += 1
            if seen[str(n["id"])] > 1:  # qual das repetições: a posição, contando de 1
                pos = next(i for i, x in enumerate(raw) if x is n) + 1
                out.append(("integrity.duplicate-id", f"{place} (#{pos})"))
    touched = set()
    for e, place in _located(doc, "edges"):
        for end in ("from", "to"):
            ref = e.get(end)
            if ref is None or str(ref) not in ids:
                out.append((f"integrity.dangling-{end}", place))
            else:
                touched.add(str(ref))
        for key in refs:  # o gatilho de TRANSITIONS é referência ao evento
            if key in e:
                if e[key] is None or str(e[key]) not in ids:
                    out.append((f"integrity.dangling-{key}", place))
                else:
                    touched.add(str(e[key]))
    for e, place in _located(doc, "external_edges"):  # v4.3: a ponta local existe; a externa, com o corpus
        for end in ("from", "to"):
            ref = e.get(end)
            if ref is None:
                continue  # from ausente: o grafo inteiro
            if isinstance(ref, str) and "#" in ref:  # externa; a malformada já reprova na forma, e só a bem formada vai ao corpus
                path, nid = ref.rsplit("#", 1)
                if corpus is not None and is_external(ref) and nid not in corpus.get(path, ()):
                    out.append(("integrity.dangling-external", place))
            elif str(ref) in ids:
                touched.add(str(ref))
            else:
                out.append(("integrity.dangling-external-local", place))
    # Nó de grau 0 o radar reprova (achado do próprio spike: o leitor neutro não checava). Nó sem id
    # não pode ser ponta de aresta, então também tem grau 0.
    first = {}
    for n, place in nodes:
        if n.get("id") is not None:
            first.setdefault(str(n["id"]), place)
    out += [("integrity.orphan-node", first[i]) for i in ids if i not in touched]
    out += [("integrity.orphan-node", place) for n, place in nodes if n.get("id") is None]
    return out


def integrity(doc, refs=("on",), corpus=None):
    """refs: as chaves de aresta que também são referência a nó. O spike usa só on (o legado que o
    radar lia); o contrato v1 usa trigger, e on segue como referência para não acusar o evento duas vezes."""
    return [code for code, _ in integrity_located(doc, refs, corpus)]


def check(text, validator):
    if isinstance(text, JsonText):  # o .kg.json: o parse é o do perfil JSON, e o resto segue o formato do spike
        _, doc, code = parse_v1(text)
        if code:
            return {"parse": code, "schema": [], "integrity": []}
        return {"parse": None, "schema": [c for err in validator.iter_errors(doc) for c in classify(err)],
                "integrity": integrity(doc)}
    if _too_deep(text):  # o mesmo teto do parse_v1: parsear isto derruba o processo
        return {"parse": "yaml-error: aninhamento além do teto", "schema": [], "integrity": []}
    try:
        docs = [d for d in yaml.load_all(text, Loader=Yaml12BoolLoader) if d is not None]
        if docs and _expands_beyond(docs, 2 * len(text) + 1000):
            return {"parse": "yaml-error: aliases além do teto", "schema": [], "integrity": []}
    except (yaml.YAMLError, RecursionError, ValueError) as exc:  # ValueError: data sem aspas fora do calendário
        return {"parse": f"yaml-error: {str(exc).splitlines()[0] if str(exc) else type(exc).__name__}",
                "schema": [], "integrity": []}
    if len(docs) != 1 or not isinstance(docs[0], dict):
        return {"parse": f"documents={len(docs)}", "schema": [], "integrity": []}
    doc = canonical(docs[0])
    schema = [c for err in validator.iter_errors(doc) for c in classify(err)]
    return {"parse": None, "schema": schema, "integrity": integrity(doc)}


FORM_TYPE = {"required": "required", "enum": "enum", "type": "type", "pattern": "pattern",
             "minimum": "range", "maximum": "range", "minLength": "range", "maxLength": "range",
             "const": "const", "additionalProperties": "unknown-key", "format": "pattern",
             "minItems": "range"}


def inner_names(path):
    """Os nomes do caminho DENTRO do objeto de escopo (o meta, um nó, uma aresta): campo aninhado
    vira caminho com ponto (provenance.locator). Índices de lista não entram."""
    if path and path[0] == "meta":
        rest = path[1:]
    elif path and path[0] in ("nodes", "edges") and len(path) >= 2 and isinstance(path[1], int):
        rest = path[2:]
    else:
        rest = path
    return [p for p in rest if not isinstance(p, int)]


_REQUIRED_MESSAGE = re.compile(r"^('(?:[^'\\]|\\.)*'|\"(?:[^\"\\]|\\.)*\") is a required property$", re.S)


def _required_name(message):
    """O campo de um erro required do jsonschema, tirado da mensagem (o repr do nome); None quando ela não tem a forma."""
    m = _REQUIRED_MESSAGE.match(message)
    if not m:
        return None
    try:
        name = ast.literal_eval(m.group(1))
    except (ValueError, SyntaxError):
        return None
    return name if isinstance(name, str) else None


def form_codes(error):
    """Erro do jsonschema -> códigos da suíte de conformidade: form.<tipo>.<escopo>.<campo>.

    <campo> é o nome do campo no objeto de escopo; num objeto aninhado (provenance) é o caminho com
    ponto (provenance.locator).
    """
    path = list(error.absolute_path)
    scope = scope_of(path) if path else "top"
    # no topo, um objeto dentro de uma lista do topo (external_edges) leva o nome da lista no código
    prefix = inner_names(path) if scope != "top" else [p for p in path if not isinstance(p, int)]
    if "propertyNames" in error.schema_path:  # nível SHOULD: o nome da chave
        if error.validator == "pattern":  # nome que não é slug (<<, 1.0, chave com espaço)
            return [f"form.pattern.{scope}.{'.'.join(prefix + ['key'])}"]
        if not SLUG.fullmatch(str(error.instance)):
            return []  # nome não-slug já alerta como form.pattern.<escopo>.key; não repete como unknown-key
        return [f"form.unknown-key.{scope}.{'.'.join(prefix + [str(error.instance)])}"]  # fora da gramática e sem x_
    kind = FORM_TYPE.get(error.validator, error.validator)
    if error.validator == "not" and isinstance(error.validator_value, dict) and "pattern" in error.validator_value:
        kind = "pattern"  # o v4 diz "não pode casar com placeholder" por not+pattern, sem lookahead (portável a RE2)
    if error.validator == "not" and isinstance(error.validator_value, dict) and "required" in error.validator_value:
        kind = "exclusive"  # v4.12: campos que se excluem (ref e text no x_criterion), por not+required
    if error.validator == "not" and error.validator_value == {}:
        kind = "misplaced"  # v4.20: a chave fora do lugar (x_classification no nó), por not com o schema vazio
    if (error.validator == "not" and isinstance(error.validator_value, dict)
            and error.validator_value.get("deprecated") is True):
        kind = "deprecated"  # v4.21: a forma aceita e em retirada (o apelido em português do method), por not+deprecated
    if error.validator in ("additionalProperties", "required"):
        # O erro é do OBJETO (o topo, o meta, um nó, uma aresta ou um objeto dentro deles).
        if error.validator == "required":
            # o jsonschema dá um erro por campo ausente, com o nome só na mensagem ('x' is a required property): listar
            # todos os ausentes em cada erro contava N vezes cada um, num objeto com N campos faltando
            missing = [p for p in error.validator_value if p not in error.instance]
            named = _required_name(error.message)
            return [f"form.{kind}.{scope}.{'.'.join(prefix + [p])}" for p in ([named] if named in missing else missing)]
        extra = sorted(set(error.instance) - set(error.schema.get("properties", {})))
        return [f"form.{kind}.{scope}.{'.'.join(prefix + [k])}" for k in extra]
    # O erro é de um VALOR. Um item de lista que não é mapa (nodes: [a]) vira o campo `item`.
    scope = scope_of(path) if len(path) >= 2 else "top"
    if path and isinstance(path[-1], int):
        # Num item de lista DENTRO do nó (x_term.labels, v4.11), o código leva o caminho até a lista; o item da lista
        # nodes (ou edges) segue form.<tipo>.node.item, porque o caminho dentro do escopo é vazio.
        lead = ([p for p in path[:-1] if not isinstance(p, int)] if scope == "top"
                else inner_names(path[:-1]) if len(path) > 2 else [])
        return [f"form.{kind}.{scope}.{'.'.join(lead + ['item'])}"]
    names = inner_names(path) if scope != "top" else [p for p in path if not isinstance(p, int)]
    return [f"form.{kind}.{scope}.{'.'.join(names) if names else 'root'}"]


# Onde o parser em C (libyaml) e o puro divergem, medido pela revisão de 2026-10-13 em 63 entradas estranhas: tab
# como separador ou no fim da linha, a diretiva %YAML, escape de surrogate, BOM fora do início e aninhamento
# muito profundo. O puro é a referência do perfil; o C é só um atalho, usado quando o texto não tem nenhuma dessas
# construções. O tab fora de aspas, de bloco e de comentário reprova: o puro o recusa, e o contrato ficou com o mais
# estrito (decisão de contrato de 2026-10-19), que o leitor JS segue. Pelo mesmo selo, a tag ! sem nome e o !!timestamp
# explícito são julgados só pelo puro (Yaml12CoreLoader.compose_node): o texto que tem tag ! isolada, !!timestamp, a
# forma longa ...2002:timestamp, uma diretiva %TAG ou uma tag com escape %xx (que o parser decodifica: !<%21> é a
# tag !) cai nele. O : entra no que pode vir antes da tag, por causa da chave JSON no flow ({"a":! b}).
# O escape \u só diverge na faixa dos surrogates (D800 a DFFF): medido em 2026-10-13 nos 65.536 valores, em 6 contextos
# de aspas duplas. O \ufeff de texto extraído de PDF caía no puro e custava ao SGE mais que o dobro do tempo. O \U
# segue arriscado inteiro (é raro, e acima de 10FFFF os dois erram por motivos diferentes).
RISKY = re.compile(r"\t|%YAML|%TAG|!!timestamp|2002:timestamp|\\u[dD][89a-fA-F]|\\U|.\ufeff"
                   r"|(?:^|(?<=[\s\[{,:\ufeff]))!(?:<!>)?(?=[\s,\[\]{}]|$)|!(?:<[^>\s]*|[^\s\[\]{},]*)%[0-9A-Fa-f]{2}", re.S)
SAFE_DEPTH = 200
MAX_DEPTH = 1000  # coleções abertas de uma vez: acima disto o parser estoura a pilha (segfault medido)
_DEEP_HINT = re.compile(r"(?m)^[ \t]*(?:[-?][ \t]+){2,}|^ {%d,}" % (MAX_DEPTH // 2))
_YAML_BREAK = re.compile("\r\n?|[\x85\u2028\u2029]")  # as outras quebras de linha do YAML, que o ^ da regex não vê


def _too_deep(text):
    """O documento abre mais de MAX_DEPTH coleções de uma vez? Contado no stream de eventos do YAML (iterativo), que
    pega flow ([ {), bloco (- - -), chave complexa (? ?) e indentação, e não conta colchete dentro de escalar. O
    stream só roda quando um indício barato aponta risco: um grafo de verdade fica em 3 ou 4 níveis. Medido na revisão
    do servidor MCP: 30.000 níveis de [ ou de - derrubavam o processo com segfault."""
    if text.count("[") + text.count("{") <= MAX_DEPTH and not _DEEP_HINT.search(_YAML_BREAK.sub("\n", text)):
        return False
    # com os DOIS parsers quando eles podem divergir (um tab, um BOM no meio, um escape de surrogate ou \U, ou a
    # libyaml que erra antes do fim): um recusa cedo e o outro segue até o fundo, e quem compõe depois (yaml_lines)
    # pode ser qualquer um.
    # No caso comum, a libyaml lê tudo sem erro e basta: o puro custaria 3 a 4 vezes mais (medido na revisão).
    fast = getattr(yaml, "CSafeLoader", None)
    loaders = ([fast] if fast is not None else []) + [yaml.SafeLoader]
    for loader in loaders:
        depth, failed = 0, False
        try:
            for ev in yaml.parse(text, Loader=loader):
                if isinstance(ev, (yaml.SequenceStartEvent, yaml.MappingStartEvent)):
                    depth += 1
                    if depth > MAX_DEPTH:
                        return True
                elif isinstance(ev, (yaml.SequenceEndEvent, yaml.MappingEndEvent)):
                    depth -= 1
        except (yaml.YAMLError, UnicodeEncodeError, ValueError):
            failed = True  # o erro de sintaxe é do parse de verdade, que o reporta com o código dele
        if loader is fast and not failed and not RISKY.search(text):
            return False
    return False


def _expands_beyond(value, budget):
    """O documento construído, contando cada alias pelo que ele repete, passa de `budget` valores? Sem recursão e
    parando no teto: a bomba de aliases (&a [*a, *a, ...] aninhada) tem tamanho exponencial e travava o leitor."""
    seen, stack = 0, [value]
    while stack:
        v = stack.pop()
        seen += 1
        if seen > budget:
            return True
        if isinstance(v, dict):
            stack.extend(v.values())
            seen += len(v)
        elif isinstance(v, list):
            stack.extend(v)
    return False



class _AnchorRedefLoader(Yaml12CoreLoader):
    """Só para ordenar os erros (v4.10): a âncora repetida e o alias sem âncora seguem recusados pelo perfil, mas a chave
    repetida que vem antes deles no documento dá parse.duplicate-key, como no leitor JS, que confere a chave antes de
    descer no valor dela. Aqui a âncora pode ser redefinida e o alias sem âncora vale null, só para achar a chave."""

    def compose_node(self, parent, index):
        event = self.peek_event()
        if isinstance(event, yaml.AliasEvent) and event.anchor not in self.anchors:
            m = event.end_mark
            if m.buffer[m.pointer:m.pointer + 1] == ":":  # *x: é um alias de nome "x:" no YAML 1.2 (erro de sintaxe no JS)
                raise yaml.composer.ComposerError(None, None, "alias seguido de :", event.start_mark)
            self.get_event()
            return yaml.ScalarNode("tag:yaml.org,2002:null", "", event.start_mark, event.end_mark)
        anchor = getattr(event, "anchor", None)
        if anchor is not None and not isinstance(event, yaml.AliasEvent) and anchor in self.anchors:
            del self.anchors[anchor]
        return super().compose_node(parent, index)


def _duplicate_key_first(text, exc):
    """A âncora repetida ou o alias sem âncora (exc) tem antes dele, na ordem do documento, uma chave repetida?"""
    why = f"{exc.context} {exc.problem}"
    if ("duplicate anchor" not in why and "undefined alias" not in why) or exc.problem_mark is None:
        return False
    loader = _AnchorRedefLoader(text)
    try:
        roots = []
        while loader.check_node():  # o stream inteiro antes: o erro de sintaxe em qualquer documento vence, como no JS
            roots.append(loader.get_node())
        for root in roots:
            idx = _first_dup(loader, root, set())
            if idx is not None:
                return idx < exc.problem_mark.index
    except Exception:  # noqa: BLE001 — qualquer outro erro deixa o parse.yaml-error da âncora
        return False
    return False


def _first_dup(loader, node, seen):
    """O índice da primeira chave repetida dentro de node, na ordem do documento; None se não há."""
    stack = [node]
    while stack:
        n = stack.pop()
        if id(n) in seen:
            continue
        seen.add(id(n))
        if isinstance(n, yaml.SequenceNode):
            stack.extend(reversed(n.value))
        elif isinstance(n, yaml.MappingNode):
            keys = set()
            for key_node, value_node in n.value:
                if not isinstance(key_node, yaml.ScalarNode):
                    raise ValueError("chave composta")
                jk = json_key(loader.construct_object(key_node, deep=True))
                if jk in keys:
                    return key_node.start_mark.index
                keys.add(jk)
                sub = _first_dup(loader, value_node, seen)
                if sub is not None:
                    return sub
    return None

def loader_for(text):
    return Yaml12CoreLoader if FAST_LOADER is Yaml12CoreLoader or RISKY.search(text) else FAST_LOADER


def _depth(value):
    """A profundidade de aninhamento do documento construído, sem recursão (ela mesma estouraria a pilha)."""
    best, stack = 0, [(value, 1)]
    while stack:
        v, d = stack.pop()
        best = max(best, d)
        if best > SAFE_DEPTH:
            return best
        if isinstance(v, dict):
            stack += [(x, d + 1) for x in v.values()]
        elif isinstance(v, list):
            stack += [(x, d + 1) for x in v]
    return best


def parse_error_line(text):
    """A linha (contando de 1) em que o parse falha, pela marca do erro do parser de referência; None sem marca. No
    .kg.json, a linha é a do JSONDecodeError; a chave repetida, a profundidade e o surrogate solto não têm marca."""
    if isinstance(text, JsonText):
        try:
            _load_json(text)
        except json.JSONDecodeError as exc:
            return exc.lineno
        except (ValueError, RecursionError):
            return None
        return None
    if _too_deep(text):  # recusado antes do parser (parse_v1): não há marca, e parsear derruba
        return None
    try:
        list(yaml.load_all(text, Loader=Yaml12CoreLoader))
    except yaml.MarkedYAMLError as exc:
        mark = exc.problem_mark or exc.context_mark
        return mark.line + 1 if mark is not None else None
    except Exception:  # noqa: BLE001 — só a linha interessa aqui; o código já veio do parse_v1
        return None
    return None


def _parse(text, loader):
    try:
        raw = list(yaml.load_all(text, Loader=loader))
    except DuplicateKeyError:
        return None, None, "parse.duplicate-key", None
    except yaml.composer.ComposerError as exc:  # âncora repetida ou alias sem âncora depois de chave repetida (v4.10)
        return None, None, "parse.duplicate-key" if _duplicate_key_first(text, exc) else "parse.yaml-error", None
    except (yaml.YAMLError, UnicodeEncodeError, RecursionError):
        # UnicodeEncodeError: texto com surrogate que o parser em C recusa; RecursionError: aninhamento além da pilha
        return None, None, "parse.yaml-error", None
    if _expands_beyond(raw, 2 * len(text) + 1000):  # antes de canonical(), que percorreria a expansão inteira
        return None, None, "parse.yaml-error", None
    docs = [d for d in raw if d is not None]
    if not docs:
        return None, None, "parse.empty-document", raw  # vazio, só comentário, `---` ou `~`
    if len(raw) != 1:
        return None, None, "parse.not-single-document", raw  # conta os nulos: um `---` a mais é outro documento
    if not isinstance(docs[0], dict):
        return None, None, "parse.root-not-mapping", raw
    try:
        return docs[0], canonical(docs[0], json_keys=True), None, raw
    except DuplicateKeyError:
        return None, None, "parse.duplicate-key", raw
    except RecursionError:  # âncora recursiva (a: &x [*x]): não há documento finito para validar
        return None, None, "parse.yaml-error", raw


PROFILE_DEPTH = 128  # coleções aninhadas que o perfil do modelo admite: MUST no .kg.json, aviso no .kg.yaml
_LONE_SURROGATE = re.compile("[\ud800-\udbff](?![\udc00-\udfff])|(?<![\ud800-\udbff])[\udc00-\udfff]")


def collection_depth(value, limit=PROFILE_DEPTH):
    """Quantas coleções (mapas e listas) o documento construído aninha, a raiz contando 1; para assim que passa de
    limit. Sem recursão: mede antes de canonical() e de non_finite_codes() (O2 da medição da opção b)."""
    best, stack = 0, [(value, 1)]
    while stack:
        v, d = stack.pop()
        if isinstance(v, dict):
            stack += [(x, d + 1) for x in v.values()]
        elif isinstance(v, list):
            stack += [(x, d + 1) for x in v]
        else:
            continue
        best = max(best, d)
        if best > limit:
            return best
    return best


def has_lone_surrogate(value):
    """Alguma chave ou texto do documento tem um surrogate solto (U+D800 a U+DFFF sem o par)? O I-JSON o proíbe, e o
    texto não é Unicode válido. Um par alto+baixo adjacente conta como o caractere que ele forma (o parser JSON já o
    junta; o YAML puro do PyYAML o deixa em dois), como num leitor JS. Sem recursão."""
    stack = [value]
    while stack:
        v = stack.pop()
        if isinstance(v, str):
            if _LONE_SURROGATE.search(v):
                return True
        elif isinstance(v, dict):
            stack.extend(k for k in v if isinstance(k, str))
            stack.extend(v.values())
        elif isinstance(v, list):
            stack.extend(v)
    return False


class JsonText(str):
    """Texto de um .kg.json: o mesmo modelo de dados, lido por um parser JSON e não pelo loader YAML (o JSON é
    quase um subconjunto do YAML 1.2, e o quase é o que diverge: tab, chave longa, NaN, aspas simples)."""


def as_source(name, text):
    """O texto como o leitor deve lê-lo: JsonText para *.json, str para o resto (o YAML, como sempre)."""
    return JsonText(text) if str(name).endswith(".json") else text  # sensível a maiúsculas, como o run.mjs e o NAME do kg_store


def _json_pairs(dups):
    """O object_pairs_hook que anota a chave repetida em `dups` em vez de interromper o parse: a repetição só decide
    depois da sintaxe, da profundidade e do surrogate, na mesma ordem do leitor JS (parseJson)."""
    def pairs(items):
        out = {}
        for k, v in items:
            if k in out:  # o decodificador já resolveu os escapes: "\u0069d" e "id" são a mesma chave
                dups.append(k)
            out[k] = v
        return out
    return pairs


def _json_constant(name):
    raise ValueError(f"{name} não é JSON")  # NaN, Infinity e -Infinity (RFC 8259, seção 6)


def _json_int(digits):
    """O inteiro do JSON: exato até 20 dígitos (2^64 cabe), e daí em diante o float, que já passa de 2^53 ou estoura
    o double (inf, o NonFinite). Assim o int() do Python não recusa o inteiro de 5.000 dígitos (o teto de 4.300) e o
    veredito não depende da forma escrita: 1 seguido de 400 zeros e 1e400 dão o mesmo form.type."""
    return int(digits) if len(digits) <= 21 else float(digits)


_JSON_WS = " \t\n\r"  # o espaço em branco da RFC 8259, e só ele (o str.strip() do Python tira também \x1c e NBSP)


def _json_body(text):
    """O texto sem UM BOM inicial (aceito e descartado); um segundo BOM fica no texto e o json.loads o recusa."""
    return text[1:] if text.startswith("\ufeff") else text


def _load_json(text, dups=None):
    return json.loads(_json_body(text), object_pairs_hook=_json_pairs([] if dups is None else dups),
                      parse_constant=_json_constant, parse_int=_json_int)


def _parse_json(text):
    """O parse de um .kg.json no perfil JSON do contrato, com os mesmos códigos do caminho YAML (o vocabulário não tem
    parse.json-error). Recusa com parse.yaml-error: sintaxe fora da RFC 8259, NaN e Infinity, BOM fora do início,
    surrogate solto (I-JSON) e mais de 128 coleções aninhadas. A profundidade é medida antes de canonical(), e o
    RecursionError do próprio json.loads (um texto de milhares de níveis) também é parse.yaml-error. A ordem é a do
    leitor JS: vazio, sintaxe, profundidade e surrogate, chave repetida, null, raiz."""
    if not _json_body(text).strip(_JSON_WS):
        return None, None, "parse.empty-document"
    dups = []
    try:
        value = _load_json(text, dups)
    except (ValueError, RecursionError):
        return None, None, "parse.yaml-error"
    if collection_depth(value) > PROFILE_DEPTH or has_lone_surrogate(value):
        return None, None, "parse.yaml-error"
    if dups:
        return None, None, "parse.duplicate-key"
    if value is None:
        return None, None, "parse.empty-document"
    if not isinstance(value, dict):
        return None, None, "parse.root-not-mapping"
    return value, canonical(value, json_keys=True), None  # 1e400 vira inf e daí NonFinite, como o .inf do YAML


class JcsError(ValueError):
    """O valor não tem forma JCS (RFC 8785): o surrogate solto, o inteiro fora de ±(2^53−1), o não finito, o que não é JSON."""


JCS_MAX_SAFE = 2 ** 53 - 1


def es_number(x):
    """O número na forma do Number.prototype.toString do ECMAScript, que o JCS pede (RFC 8785, 3.2.2.3). Um só JCS no
    produto: este, que o kg_criterion e o node_digest usam."""
    if isinstance(x, int):
        if abs(x) > JCS_MAX_SAFE:
            raise JcsError(_("the integer {n} is outside ±(2^53−1): JCS cannot represent it exactly").format(n=x))
        return str(x)
    if not math.isfinite(x):
        raise JcsError(_("NaN and Infinity have no JCS form"))
    if x == 0:
        return "0"
    sign = "-" if x < 0 else ""
    mant, _e, exp = repr(abs(x)).partition("e")
    whole, _dot, frac = mant.partition(".")
    digits = (whole + frac).lstrip("0")
    n = len(whole) + (int(exp) if exp else 0) - (len(whole + frac) - len((whole + frac).lstrip("0")))
    digits = digits.rstrip("0")
    k = len(digits)
    if k <= n <= 21:
        out = digits + "0" * (n - k)
    elif 0 < n <= 21:
        out = digits[:n] + "." + digits[n:]
    elif -6 < n <= 0:
        out = "0." + "0" * (-n) + digits
    else:
        e = n - 1
        out = digits[0] + ("." + digits[1:] if k > 1 else "") + "e" + ("+" if e > 0 else "-") + str(abs(e))
    return sign + out


def _jcs_pairs(s):
    """O texto com os pares de surrogates combinados (o par escrito com escape no YAML, \\ud83d\\ude00, vira o code point
    que ele codifica, como o leitor JS já faz); o surrogate que sobra sozinho não tem forma JCS."""
    if not any(0xD800 <= ord(ch) <= 0xDFFF for ch in s):
        return s
    try:
        return s.encode("utf-16-le", "surrogatepass").decode("utf-16-le")
    except UnicodeDecodeError:
        raise JcsError(_("a lone surrogate has no JCS form")) from None


def _jcs_string(s):
    out = ['"']
    for ch in _jcs_pairs(s):
        o = ord(ch)
        if 0xD800 <= o <= 0xDFFF:
            raise JcsError(_("a lone surrogate has no JCS form"))
        if ch == '"':
            out.append('\\"')
        elif ch == "\\":
            out.append("\\\\")
        elif o < 0x20:
            out.append({"\b": "\\b", "\t": "\\t", "\n": "\\n", "\f": "\\f", "\r": "\\r"}.get(ch, f"\\u{o:04x}"))
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def jcs(value):
    """A forma canônica JCS (RFC 8785) de um valor JSON: chaves em ordem de unidade UTF-16, número do ECMAScript, sem
    espaços. JcsError para o que não tem forma JCS."""
    if value is None:
        return "null"
    if value is True:
        return "true"
    if value is False:
        return "false"
    if isinstance(value, (int, float)):
        return es_number(value)
    if isinstance(value, str):
        return _jcs_string(value)
    if isinstance(value, NonFinite):
        raise JcsError(_("NaN and Infinity have no JCS form"))
    if isinstance(value, list):
        return "[" + ",".join(jcs(v) for v in value) + "]"
    if isinstance(value, dict):
        if not all(isinstance(k, str) for k in value):
            raise JcsError(_("a map key that is not text has no JSON form"))
        pairs = {}
        for k, v in value.items():
            key = _jcs_pairs(k)
            if key in pairs:
                raise JcsError(_("two map keys are the same text once their surrogate pairs are combined"))
            pairs[key] = v
        keys = sorted(pairs, key=lambda k: k.encode("utf-16-be"))
        return "{" + ",".join(_jcs_string(k) + ":" + jcs(pairs[k]) for k in keys) + "}"
    raise JcsError(_("a value of type {type} has no JSON form").format(type=type(value).__name__))


def node_digest(doc, node_id):
    """O provenance.node_sha256 de um nó (contrato v4.18): o SHA-256, em hex minúsculo, do JCS do nó no modelo canônico
    do grafo. None quando o nó não existe, quando se repete (é defeito do grafo, integrity.duplicate-id) ou quando ele não
    tem forma JCS (um inteiro fora de ±(2^53−1), um surrogate solto): nesses casos não há hash a conferir."""
    import hashlib
    nodes = [n for n in (doc.get("nodes") if isinstance(doc, dict) and isinstance(doc.get("nodes"), list) else [])
             if isinstance(n, dict) and n.get("id") == node_id]
    if len(nodes) != 1 or _unsafe_number(nodes[0]):
        return None
    try:
        return hashlib.sha256(jcs(nodes[0]).encode("utf-8")).hexdigest()
    except (ValueError, OverflowError):
        return None


def _unsafe_number(value):
    """Algum número de valor inteiro fora de ±(2^53−1) sob value, escrito como inteiro ou como decimal (1e300)? O leitor JS
    não distingue os dois depois do parse, então a regra é a que os dois leitores conseguem aplicar igual: esse número não
    tem forma canônica, e o nó fica sem node_sha256."""
    stack = [value]
    while stack:
        v = stack.pop()
        if isinstance(v, bool):
            continue
        if isinstance(v, int) and abs(v) > 2 ** 53 - 1:
            return True
        if isinstance(v, float) and v == v and abs(v) > 2 ** 53 - 1 and v.is_integer():
            return True
        if isinstance(v, list):
            stack.extend(v)
        elif isinstance(v, dict):
            stack.extend(v.values())
    return False


@functools.lru_cache(maxsize=1024, typed=True)
def parse_v1(text):
    """O parse do contrato v1, um só para codes(), warnings() e external_info(): (documento cru, canônico, código).
    Guardado por texto (lru_cache): o mesmo arquivo é parseado uma vez por processo, e nenhum chamador altera o
    documento devolvido, que é compartilhado. O parser em C entra só como atalho (loader_for); quando o documento
    é fundo demais, refaz com o puro, cujo veredito é o de referência. Um JsonText vai ao parser JSON (_parse_json);
    o cache é typed, para o mesmo texto lido como YAML e como JSON não se misturar."""
    if isinstance(text, JsonText):
        return _parse_json(text)
    if _too_deep(text):
        return None, None, "parse.yaml-error"
    loader = loader_for(text)
    raw_doc, doc, code, raw = _parse(text, loader)
    if loader is not Yaml12CoreLoader and (raw is not None or code == "parse.duplicate-key") and (
            (raw is not None and _depth(raw) > SAFE_DEPTH) or _multiline_quoted(text)):
        raw_doc, doc, code, raw = _parse(text, Yaml12CoreLoader)
    return raw_doc, doc, code


def _multiline_quoted(text):
    """O texto tem algum escalar entre aspas de várias linhas? As regras da continuação entre aspas (o tab e a
    indentação) são conferidas só no parser puro; este teste, feito pelos tokens do scanner em C, manda ao puro só
    o texto que as precisa. Medido em 2026-10-20 no maior grafo do SGE (454 KB): 0,03 s, contra 0,7 s do puro."""
    if "'" not in text and '"' not in text:
        return False
    try:
        for tok in yaml.scan(text, Loader=FAST_LOADER):
            if isinstance(tok, yaml.ScalarToken) and tok.style in ("'", '"') and tok.start_mark.line != tok.end_mark.line:
                return True
    except yaml.YAMLError:
        return True  # o C não leu: o puro decide
    return False


def code_counts(text, validator, corpus=None):
    """Os códigos MUST de codes() com a contagem de ocorrências: Counter código → quantas vezes.

    As chaves são exatamente as de codes(); a contagem é o que a saída humana mostra (33 nós sem
    provenance, 7 arestas com on). Um código de parse conta 1: o arquivo não chega ao schema.
    """
    raw, doc, parse_code = parse_v1(text)
    if parse_code:
        return collections.Counter([parse_code])
    out = collections.Counter(c for err in validator.iter_errors(doc) for c in form_codes(err))
    out.update(non_finite_codes(doc) | (unsafe_integer_codes(doc) if isinstance(text, JsonText) else set()))
    out.update(integrity(doc, refs=("trigger", "on"), corpus=corpus))
    edges = doc.get("edges") if isinstance(doc.get("edges"), list) else []
    with_on = sum(1 for e in edges if isinstance(e, dict) and "on" in e)
    if with_on:
        out["yaml.forbidden-key-on"] += with_on  # o perfil proíbe on (em YAML 1.1 ela vira o booleano True)
    return out


def codes(text, validator, corpus=None):
    """Os códigos MUST que este leitor emite para um arquivo: lista ordenada, sem repetição.

    É a interface da suíte de conformidade (spec/conformance/). Mede as mesmas três camadas de
    check() (parse, schema, integridade), mas com a taxonomia estável da suíte (form_codes) em vez
    das chaves de classify(), e conta documentos nulos no parse.
    """
    return sorted(code_counts(text, validator, corpus))


def _has_unquoted_date(value):
    if isinstance(value, dict):
        return any(_has_unquoted_date(k) or _has_unquoted_date(v) for k, v in value.items())
    if isinstance(value, list):
        return any(_has_unquoted_date(v) for v in value)
    return isinstance(value, UnquotedDate)


SLUG = re.compile(r"^[A-Za-z_][A-Za-z0-9_-]*$")


ISO_PREFIX = re.compile(r"^[0-9]{4}(-[0-9]{2}(-[0-9]{2})?)?$")
TESTIMONY_METHOD = re.compile(r"^(?:testimony|testemunho): ")  # a canônica e o alias (v4.16)
# O apelido em português de cada classe canônica de provenance.method (v4.16). Fonte única do mapa: o kg_migrate.py
# methods troca por ele e o kg_gate.py --touched não conta a troca como toque. Mora aqui porque o validador viaja em todo
# perfil da release, inclusive no do gate, e o migrador não.
METHOD_ALIASES = {"medição": "measurement", "leitura": "reading", "juízes": "judges", "derivado": "derived",
                  "testemunho": "testimony"}


# v4.30, o candidato 7 da decisão da v5: os tipos de afirmação que não apoiam uma evidence. É o conjunto da medição
# pré-registrada (o ASSERT do v5_measure.py), sem o hypothesis, que não está no enum de node_type do contrato.
INVERTED_SUPPORTS_FROM = ("claim", "decision", "rule", "policy")


def coherence_located(doc, corpus=None):
    """Os avisos SHOULD que o schema não exprime, porque cruzam campos ou arestas:

    - integrity.testimony-in-prod: nó PROD cuja base é testemunho (evidence_class: testimony ou method da classe
      testimony, ou testemunho, o alias): relato não é artefato vivo, e o plane pede DEV;
    - integrity.verified-before-fact: verified_at anterior a valid_from, comparados na granularidade do mais curto
      (AAAA, AAAA-MM ou AAAA-MM-DD); data que não está nessa forma não é comparada;
    - integrity.untraced-decision: decision viva (não superseded nem refuted) sem origem: nem trace com texto, nem
      provenance, nem aresta TRACES_TO saindo dela.
    - integrity.refutes-unreconciled: nó que recebe REFUTES e segue vivo (nem superseded nem refuted; uma question
      done já está respondida): o grafo afirma e refuta a mesma coisa. É a contradição do radar, como aviso no v4.4.
      Desde o v4.5, com o corpus (corpus_index), conta também a REFUTES que chega de outro grafo pelas external_edges
      (from externo, to local); sem ele, a ponta externa não foi conferida e a aresta não conta.
    - desde o v4.12, os avisos do critério pré-registrado entre nós do mesmo grafo (criterion_located);
    - desde o v4.14, a notation repetida no mesmo esquema do vocabulário (term_located);
    - desde o v4.27, o field repetido no scope.when de um sinônimo condicional (term_condition_located);
    - desde o v4.28, a data do fato (valid_from_located): integrity.web-evidence-without-valid-from (evidence de impacto 4
      ou mais, com provenance.locality web, sem valid_from e sem x_valid_from_status), integrity.valid-from-status-conflict
      (x_valid_from_status unknown ou none junto com valid_from) e integrity.valid-from-status-none-on-evidence (none
      numa evidence: um fato quase sempre tem data);
    - desde o v4.19, integrity.bare-decision: decision done sem narrative com texto e sem SUPPORTS chegando a ela (a
      fechada que não diz por que nem no que se apoia);
    - desde o v4.19, integrity.superseded-without-successor: nó superseded sem SUPERSEDES chegando a ele (o substituto
      não está dito). Nas duas, conta a aresta declarada neste grafo: a local (to = o nó) e a external_edges com from
      externo e to = o nó, com ou sem o corpus, porque é a declaração que falta que o aviso aponta; uma aresta que só
      outro grafo declara não é lida aqui.
    - desde o v4.29, integrity.answered-question-open (o candidato 8 da decisão da v5): question pendente (nem done, nem
      superseded, nem refuted) que um nó deste grafo já respondeu, por uma de duas formas: a do radar, SUPERSEDES de um
      nó assentado (nem open, nem refuted, nem superseded), que é a mesma regra do aviso «pergunta RESPONDIDA» dele; ou
      SUPPORTS ou TRACES_TO de uma decision done. Só a aresta da lista edges conta: o nó de outro grafo não tem o status
      lido aqui. Não há tipo de aresta novo (o enum de edge_type é fechado): o conserto é a forma de hoje.
    - desde o v4.29, integrity.trace-not-a-path (o candidato 14): trace que não é âncora (trace_is_anchor).
    - desde o v4.30, integrity.inverted-supports (o candidato 7): aresta SUPPORTS da lista edges que sai de uma
      afirmação (node_type em INVERTED_SUPPORTS_FROM: claim, decision, rule ou policy) e chega a uma evidence deste
      grafo. A direção do contrato é a evidência apoiar a afirmação (evidence SUPPORTS claim). O aviso sai uma vez por
      aresta, no lugar da aresta, porque é ela que se conserta (trocar from e to). Limite declarado: a aresta entre
      grafos (external_edges, ou o alvo em outro arquivo) não é julgada, porque o validador lê um arquivo só e não
      conhece o node_type do nó em outro grafo.
    - desde o v4.31, os avisos do nó de medição (measurement_located).
    - desde o v4.32, integrity.decision-theme-without-supersedes (decision_theme_located).
    - desde o v4.33, os avisos do perfil de verificação (verification_located); desde o v4.34, mais um deles.
    Um campo de tipo errado (from ou id em lista ou mapa) já reprova no MUST: aqui ele é ignorado, nunca quebra.
    """
    out = []
    edges = doc.get("edges") if isinstance(doc.get("edges"), list) else []
    # só texto entra no conjunto: um from ou id em lista ou mapa já reprova no MUST, e aqui não pode quebrar o leitor
    traced = {e.get("from") for e in edges
              if isinstance(e, dict) and e.get("edge_type") == "TRACES_TO" and isinstance(e.get("from"), str)}
    refuted = {e.get("to") for e in edges
               if isinstance(e, dict) and e.get("edge_type") == "REFUTES" and isinstance(e.get("to"), str)}
    ext_all = doc.get("external_edges") if isinstance(doc.get("external_edges"), list) else []

    def incoming(kind):  # v4.19: a aresta declarada aqui que chega a um nó local, da lista edges ou das external_edges
        got = {e.get("to") for e in edges
               if isinstance(e, dict) and e.get("edge_type") == kind and isinstance(e.get("to"), str)}
        got |= {e.get("to") for e in ext_all
                if isinstance(e, dict) and e.get("edge_type") == kind and is_external(e.get("from"))
                and isinstance(e.get("to"), str) and not is_external(e.get("to"))}
        return got

    supported, superseded_in = incoming("SUPPORTS"), incoming("SUPERSEDES")
    node_list = [n for n, _place in _located(doc, "nodes")]
    status_of = {}
    for n in node_list:  # o id repetido já reprova no MUST; aqui vale o primeiro, como no kg.mjs
        if isinstance(n.get("id"), str):
            status_of.setdefault(n["id"], n)

    def answers(e):  # v4.29: a aresta deste grafo pela qual um nó já respondeu a pergunta
        a = status_of.get(e.get("from")) if isinstance(e.get("from"), str) else None
        if a is None or not isinstance(e.get("to"), str):
            return False
        if e.get("edge_type") == "SUPERSEDES":  # a forma do radar: o superseder assentado
            return a.get("status") not in ("open", "refuted", "superseded")
        return (e.get("edge_type") in ("SUPPORTS", "TRACES_TO") and a.get("node_type") == "decision"
                and a.get("status") == "done")

    answered = {e["to"] for e in edges if isinstance(e, dict) and answers(e)}
    if corpus is not None:
        ext = doc.get("external_edges") if isinstance(doc.get("external_edges"), list) else []
        refuted |= {e.get("to") for e in ext
                    if isinstance(e, dict) and e.get("edge_type") == "REFUTES" and is_external(e.get("from"))
                    and isinstance(e.get("to"), str) and not is_external(e.get("to"))}
    for n, place in _located(doc, "nodes"):
        prov = n.get("provenance") if isinstance(n.get("provenance"), dict) else {}
        method = prov.get("method")
        if n.get("plane") == "PROD" and (n.get("evidence_class") == "testimony"
                                         or (isinstance(method, str) and TESTIMONY_METHOD.match(method))):
            out.append(("integrity.testimony-in-prod", place))
        vf, va = n.get("valid_from"), n.get("verified_at")
        if isinstance(vf, str) and isinstance(va, str) and ISO_PREFIX.fullmatch(vf) and ISO_PREFIX.fullmatch(va):
            k = min(len(vf), len(va))
            if va[:k] < vf[:k]:
                out.append(("integrity.verified-before-fact", place))
        trace = n.get("trace")
        if (n.get("node_type") == "decision" and n.get("status") not in ("superseded", "refuted")
                and not (isinstance(trace, str) and trace.strip()) and not prov
                and not (isinstance(n.get("id"), str) and n["id"] in traced)):
            out.append(("integrity.untraced-decision", place))
        status = n.get("status")
        if (isinstance(n.get("id"), str) and n["id"] in refuted and status not in ("superseded", "refuted")
                and not (status == "done" and n.get("node_type") == "question")):
            out.append(("integrity.refutes-unreconciled", place))
        nid = n.get("id") if isinstance(n.get("id"), str) else None
        narrative = n.get("narrative")
        if (n.get("node_type") == "decision" and status == "done"
                and not (isinstance(narrative, str) and narrative.strip()) and nid not in supported):
            out.append(("integrity.bare-decision", place))
        if status == "superseded" and nid not in superseded_in:
            out.append(("integrity.superseded-without-successor", place))
        if (n.get("node_type") == "question" and status not in ("done", "superseded", "refuted")
                and nid in answered):
            out.append(("integrity.answered-question-open", place))
        if isinstance(trace, str) and trace.strip() and not trace_is_anchor(trace):
            out.append(("integrity.trace-not-a-path", place))
    for e, place in _located(doc, "edges"):  # v4.30: a seta invertida, só entre nós deste grafo
        a = status_of.get(e.get("from")) if isinstance(e.get("from"), str) else None
        b = status_of.get(e.get("to")) if isinstance(e.get("to"), str) else None
        if (e.get("edge_type") == "SUPPORTS" and a is not None and b is not None
                and a.get("node_type") in INVERTED_SUPPORTS_FROM and b.get("node_type") == "evidence"):
            out.append(("integrity.inverted-supports", place))
    return (out + criterion_located(doc) + term_located(doc) + term_condition_located(doc) + valid_from_located(doc)
            + measurement_located(doc) + decision_theme_located(doc) + verification_located(doc))


# v4.29, o candidato 14 da decisão da v5: o trace é âncora, e o como-foi-medido vai em provenance (method e locator)
TRACE_SHELL_MARK = re.compile(r"[|`]|\$\(")  # o cano, a crase e a substituição de comando, fora de URL, antes do #
TRACE_SHELL_WORD = re.compile(r"(?:^|\s)(?:grep|rg|bash|python3?|curl|jq|sed|awk|WebFetch|WebSearch)\s")
TRACE_SEPARATOR = re.compile(r"\s*\u00b7\s*|\s+")  # a lista de âncoras: · ou espaço; vírgula e ; dentro do pedaço
TRACE_SUBLIST = re.compile(r"[,;]")  # a lista sem espaço (a.md,b.md) e a vírgula ou o ; que fecham um pedaço
TRACE_PATH_PUNCT = "_./@+-"
TRACE_URL = re.compile(r"[A-Za-z][A-Za-z0-9+.-]*://")


def _trace_unwrap(piece):
    p = piece.strip().strip("\"'<>").strip()
    if p[:10].casefold() == "kg-node://":
        p = p[10:].lstrip("/")
    return p


TRACE_HTTP = re.compile(r"[Hh][Tt][Tt][Pp][Ss]?://")  # sem IGNORECASE: o re do Python e o /i do JS dobram caixa diferente


def _trace_is_url(piece):
    """Só a URL http(s) fica isenta da marca de comando: o caminho absoluto e o private-cite: não (/var/log/x|sort)."""
    return bool(TRACE_HTTP.match(_trace_unwrap(piece)))


def _trace_path_ok(p):
    """A parte antes de #, : ou ? (a linha, a lista de linhas e faixas, a seção, a âncora e a query ficam fora, como no
    cut_ref do kg_trace.py), com letra ou dígito de qualquer escrita (str.isalnum; no kg.mjs, as classes L e N do Unicode) ou um de
    TRACE_PATH_PUNCT, e com barra ou ponto."""
    if not p:
        return False
    if p.startswith(("private-cite:", "/")) or TRACE_URL.match(p):
        return True  # a citação privada, o caminho absoluto e a URL: âncoras que o kg_trace conta à parte
    path = re.split(r"[#:?]", p, maxsplit=1)[0].strip().strip("\"'<>").strip()
    if not path or not all(c.isalnum() or c in TRACE_PATH_PUNCT for c in path):
        return False
    return "/" in path or "." in path


def _trace_piece_is_anchor(piece):
    if _trace_path_ok(_trace_unwrap(piece)):
        return True  # caminho:257,330 e caminho:232-233,310-314 entram aqui, inteiros
    subs = [s for s in TRACE_SUBLIST.split(piece) if s.strip()]
    return len(subs) > 1 and all(_trace_path_ok(_trace_unwrap(s)) for s in subs) or (
        len(subs) == 1 and piece.rstrip().endswith((",", ";")) and _trace_path_ok(_trace_unwrap(subs[0])))


def trace_is_anchor(trace):
    """O trace é âncora (v4.29): um caminho, uma URL, um nó (kg-node://<caminho>#<id>) ou uma lista deles, separada por
    espaço ou ·, ou por vírgula ou ponto e vírgula. Cada pedaço é julgado inteiro primeiro, pela parte antes de #, : ou ?
    (então caminho:257,330 é um caminho com uma lista de linhas), e só se não passar é partido na vírgula e no ponto e
    vírgula. Não é âncora o trace com comando (cano, crase ou $( antes do primeiro # num pedaço que não é URL, ou um dos
    comandos de TRACE_SHELL_WORD entre espaços) nem o que tem prosa (uma palavra fora da forma). A URL com | na query é
    URL. Sem disco: o kg_trace.py é quem confere se o caminho existe. Só lê o próprio trace (um id solto não é conferido
    contra os nós do grafo), para o código ser local ao nó, como a dívida herdada do kg_gate pede. Limites declarados: o
    arquivo sem ponto na raiz (LICENSE), o id solto, a expansão de chaves (docs/x-{a,b}.md), o prefixo de repositório
    (repo:docs/x.md, lido como caminho «repo»), o til da pasta pessoal, o caminho do Windows (C: e barra invertida) e o nome com parêntese são lidos como
    palavra; o caminho com espaço passa por acaso, quando os dois pedaços têm barra ou ponto. Depois do primeiro : de um
    pedaço nada é julgado, como no cut_ref (docs/a.md:qualquer-coisa passa). O acento decomposto (NFD, a letra seguida da
    marca combinante) é lido como prosa: a marca não é letra nem dígito. A vírgula ou o ponto e vírgula soltos entre
    espaços (docs/a.md , docs/b.md) são separador da lista, e o pedaço feito só deles é descartado."""
    text = trace.strip()
    pieces = [x for x in TRACE_SEPARATOR.split(text) if x and not all(c in ",;" for c in x)]
    if TRACE_SHELL_WORD.search(" " + text + " "):
        return False
    if any(TRACE_SHELL_MARK.search(x.split("#", 1)[0]) for x in pieces if not _trace_is_url(x)):
        return False
    return bool(pieces) and all(_trace_piece_is_anchor(x) for x in pieces)


VALID_FROM_STATUS = ("unknown", "none")


def valid_from_located(doc):
    """A data do fato (v4.28, candidato 13 da decisão da v5). Três avisos, em qualquer nó:
    - integrity.web-evidence-without-valid-from: evidence com impact 4 ou mais e provenance.locality web, sem valid_from
      e sem x_valid_from_status em unknown ou none. É a regra 4b da medição da v5 (v5_measure.py): web é a locality, não a
      forma do source. O x_valid_from_status declarado cala o aviso no nó: a ausência fica dita, em vez de calada.
    - integrity.valid-from-status-conflict: x_valid_from_status em unknown ou none junto com valid_from: ou a data é
      conhecida, ou não é. É a guarda (a) do selo, e o kg_gate.py --touched a cobra como erro no nó tocado.
    - integrity.valid-from-status-none-on-evidence: x_valid_from_status none numa evidence: um fato observado quase
      sempre tem data; none é para regra, definição ou política. Guarda (c) do selo.
    O valor fora de unknown e none já alerta pelo schema (form.enum.node.x_valid_from_status) e não cala nada aqui. O
    impact que não é número não conta como 4 ou mais."""
    out = []
    for n, place in _located(doc, "nodes"):
        status = n.get("x_valid_from_status")
        declared = status in VALID_FROM_STATUS
        has_date = "valid_from" in n and n.get("valid_from") is not None
        prov = n.get("provenance") if isinstance(n.get("provenance"), dict) else {}
        impact = n.get("impact")
        high = isinstance(impact, (int, float)) and not isinstance(impact, bool) and impact >= 4
        if (n.get("node_type") == "evidence" and prov.get("locality") == "web" and high and not has_date
                and not declared):
            out.append(("integrity.web-evidence-without-valid-from", place))
        if declared and has_date:
            out.append(("integrity.valid-from-status-conflict", place))
        if status == "none" and n.get("node_type") == "evidence":
            out.append(("integrity.valid-from-status-none-on-evidence", place))
    return out


def measurement_located(doc):
    """O nó de medição (v4.31, pedido do primeiro adotante para a aderência medida da esteira dele): o perfil x_measurement torna a
    medida um fato datado e refazível por um refutador. Três avisos, em qualquer nó com x_measurement em mapa:
    - integrity.measurement-without-rule: sem x_measured_under com ao menos um critério (a lista criteria com um item
      ou mais): a medida sem a régua versionada sob a qual foi feita. A régua e a citação seguem as do v4.12; a
      citação quebrada já alerta pelos avisos do critério, e aqui só conta que ela existe;
    - integrity.measurement-window-inverted: window.from depois de window.to, só quando a ordem é certa, pela regra do
      measured_order (o to medido como o measured_at e o from como o registered_at): as duas com hora, o instante; as
      duas só data, o dia escrito; uma só data, o fuso desconhecido dá um dia de folga e nada é acusado. O mesmo dia
      não é janela invertida. Fora da forma, ou num dia que não existe, nada é comparado (o schema já alerta);
    - integrity.measurement-fp-exceeds-sample: fp_sample.false_positives maior que fp_sample.n, os dois inteiros (o
      booleano não é número aqui, como no schema); a amostra não tem mais falsos positivos que itens.
    Valor de tipo errado já alerta no perfil e aqui é ignorado."""
    out = []
    for n, place in _located(doc, "nodes"):
        meas = n.get("x_measurement")
        if not isinstance(meas, dict):
            continue
        under = n.get("x_measured_under")
        crit = under.get("criteria") if isinstance(under, dict) else None
        if not (isinstance(crit, list) and crit):
            out.append(("integrity.measurement-without-rule", place))
        window = meas.get("window")
        if isinstance(window, dict) and measured_order(window.get("to"), window.get("from")) == "post-hoc":
            out.append(("integrity.measurement-window-inverted", place))
        sample = meas.get("fp_sample")
        if isinstance(sample, dict):
            size, fps = sample.get("n"), sample.get("false_positives")
            if _whole(size) and _whole(fps) and fps > size:
                out.append(("integrity.measurement-fp-exceeds-sample", place))
    return out


# v4.32: o tema do x_decision, na forma de slug do meta.slug e do x_classification (fullmatch: o $ do re aceitaria a
# quebra de linha no fim)
DECISION_THEME = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*")


def decision_theme_located(doc):
    """integrity.decision-theme-without-supersedes (v4.32, o ledger de decisões, pedido do primeiro adotante): duas
    decisions done do mesmo grafo com o mesmo x_decision.theme e sem caminho de SUPERSEDES entre elas, num sentido ou no
    outro. A troca de uma regra que não deixa a aresta no grafo é a decisão nova que não diz qual substituiu.
    - Entram só a decision com status done, x_decision em mapa, theme na forma de slug (comparado exato) e id em
      texto. A superseded ou refuted já saiu de cena, e a open ainda não decidiu; o theme fora da forma já alerta no
      perfil e não é comparado.
    - O caminho é contado só na lista edges, como o v4.29 e o v4.30, e é transitivo: A SUPERSEDES B e B SUPERSEDES C
      cobrem o par A e C, por qualquer nó do grafo no meio. Duas setas que chegam ao mesmo nó (A -> B <- C) não cobrem:
      são duas decisões que trocaram a mesma, e não uma a outra.
    - Um aviso por par, no nó mais novo: o de verified_at posterior quando a ordem é certa, pela regra do
      measured_order (as duas com hora, o instante; as duas só data, o dia escrito; uma só data, um dia de folga); sem
      ordem certa (sem verified_at, fora da forma, o mesmo dia, a dúvida do fuso), o declarado depois na lista nodes.
      Três decisões do mesmo tema sem aresta dão três pares e três avisos.
    Limite declarado: a aresta das external_edges não conta, e o leitor lê um arquivo só (o mesmo tema em dois grafos
    do mesmo mês não é comparado)."""
    cands = []
    for n, place in _located(doc, "nodes"):
        dec, nid = n.get("x_decision"), n.get("id")
        theme = dec.get("theme") if isinstance(dec, dict) else None
        if (n.get("node_type") == "decision" and n.get("status") == "done" and isinstance(nid, str) and nid
                and isinstance(theme, str) and DECISION_THEME.fullmatch(theme)):
            cands.append((n, place, nid, theme))
    if len(cands) < 2:
        return []
    succ = {}
    for e, _ in _located(doc, "edges"):
        a, b = e.get("from"), e.get("to")
        if e.get("edge_type") == "SUPERSEDES" and isinstance(a, str) and isinstance(b, str):
            succ.setdefault(a, set()).add(b)

    def reaches(src, dst):
        seen, stack = {src}, [src]
        while stack:
            for nxt in succ.get(stack.pop(), ()):
                if nxt == dst:
                    return True
                if nxt not in seen:
                    seen.add(nxt)
                    stack.append(nxt)
        return False

    out = []
    for i, (na, pa, ida, ta) in enumerate(cands):
        for nb, pb, idb, tb in cands[i + 1:]:
            if ta != tb or ida == idb or reaches(ida, idb) or reaches(idb, ida):
                continue
            # b foi declarado depois; a é o mais novo só quando o verified_at de b é certamente anterior ao de a
            newer = pa if measured_order(nb.get("verified_at"), na.get("verified_at")) == "post-hoc" else pb
            out.append(("integrity.decision-theme-without-supersedes", newer))
    return out


# v4.33: o perfil de verificação. A aresta da verificação para a entrega, pelo verdict: SUPPORTS com confirmed, REFUTES
# com diverged e TRACES_TO com unverifiable (tipos que o contrato já tem)
VERIFICATION_DELIVERY = ("SUPPORTS", "REFUTES", "TRACES_TO")
# v4.34: o texto não vazio do perfil, a mesma classe do pattern do schema SHOULD (v4.23)
VERIFICATION_TEXT = re.compile("[^\t\n\u000b\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]")


def verification_located(doc):
    """O perfil de verificação (v4.33, a pedido de um adotante que confere por um caminho independente toda inferência
    sobre um conjunto de dados): dois avisos, num nó evidence vivo (nem superseded nem refuted) com x_verification em
    mapa e id em texto, pelas arestas que saem dele (from = o id) na lista edges e nas external_edges:
    - integrity.verification-without-delivery: nenhuma SUPPORTS, REFUTES ou TRACES_TO sai dele; a conferência que não
      diz o que conferiu. O alvo não é procurado: a aresta para outro grafo ou para um nó que falta conta, e a ponta
      solta já é dos avisos de integridade;
    - integrity.verification-verdict-edge-mismatch: com alguma dessas arestas, a seta contradiz o verdict: confirmed
      com REFUTES saindo, diverged sem REFUTES ou com SUPPORTS saindo, unverifiable com SUPPORTS ou REFUTES saindo. O
      verdict fora do enum já alerta no perfil e não é comparado.
    Um aviso de aresta por nó, no nó (o de refutação sem terceiro, desde o v4.34, pode vir junto). O nó que não é evidence já alerta como form.misplaced e fica fora. A entrega errada que a
    REFUTES deixa viva já é do integrity.refutes-unreconciled, até a correção que a SUPERSEDES.
    Desde o v4.34, um terceiro aviso, que olha só o nó e independe das arestas:
    - integrity.verification-diverged-without-third-party: verdict diverged, external_truth em texto não vazio e
      external_relation self ou organization. A verdade externa só refuta SOZINHA quando é de terceiro (third_party) e
      conhece o assunto; a interna à organização ou do próprio autor não basta sozinha, e o aviso pede que a divergence
      diga o que sustenta a refutação (o caminho independente, por exemplo). Sem external_truth válido o
      external_relation não descreve nada e não é comparado; sem external_relation, nada alerta (rampa); fora do enum,
      já alerta no perfil."""
    nodes = [(n, place) for n, place in _located(doc, "nodes")
             if n.get("node_type") == "evidence" and isinstance(n.get("x_verification"), dict)
             and n.get("status") not in ("superseded", "refuted") and isinstance(n.get("id"), str) and n["id"]]
    if not nodes:
        return []
    leaving = {}
    for key in ("edges", "external_edges"):
        for e, _ in _located(doc, key):
            a, kind = e.get("from"), e.get("edge_type")
            if isinstance(a, str) and kind in VERIFICATION_DELIVERY:
                leaving.setdefault(a, set()).add(kind)
    out = []
    for n, place in nodes:
        kinds = leaving.get(n["id"], set())
        verdict = n["x_verification"].get("verdict")
        if not kinds:
            out.append(("integrity.verification-without-delivery", place))
        elif ((verdict == "confirmed" and "REFUTES" in kinds)
              or (verdict == "diverged" and ("REFUTES" not in kinds or "SUPPORTS" in kinds))
              or (verdict == "unverifiable" and kinds & {"SUPPORTS", "REFUTES"})):
            out.append(("integrity.verification-verdict-edge-mismatch", place))
        truth = n["x_verification"].get("external_truth")
        if (verdict == "diverged" and isinstance(truth, str) and VERIFICATION_TEXT.search(truth)
                and n["x_verification"].get("external_relation") in ("self", "organization")):
            out.append(("integrity.verification-diverged-without-third-party", place))
    return out


def _whole(x):
    """Inteiro do JSON Schema (o 3.0 também é), sem o booleano: o integer do perfil, no Python e no ajv."""
    return (isinstance(x, int) and not isinstance(x, bool)) or (isinstance(x, float) and x.is_integer())


def term_condition_located(doc):
    """integrity.term-condition-field-duplicate (v4.27): o mesmo field duas vezes no scope.when de um sinônimo do x_term.
    O uniqueItems do JSON Schema compara a condição inteira e não vê {field: a, equals: 1} com {field: a, equals: 2}, que
    é um sinônimo morto (as condições valem todas juntas). Em qualquer nó, vivo ou não, e em qualquer level: é forma, não
    vigência. O aviso cai uma vez por field repetido, a cada repetição depois da primeira. Só conta o field em texto; a
    condição fora da forma já alerta pelo schema."""
    out = []
    for n, place in _located(doc, "nodes"):
        term = n.get("x_term")
        labels = term.get("labels") if isinstance(term, dict) else None
        for lab in labels if isinstance(labels, list) else []:
            scope = lab.get("scope") if isinstance(lab, dict) else None
            when = scope.get("when") if isinstance(scope, dict) else None
            seen = set()
            for cond in when if isinstance(when, list) else []:
                field = cond.get("field") if isinstance(cond, dict) else None
                if not isinstance(field, str):
                    continue
                if field in seen:
                    out.append(("integrity.term-condition-field-duplicate", place))
                seen.add(field)
    return out


def term_located(doc):
    """integrity.term-notation-duplicate (v4.14): dois nós vivos (status que não é superseded nem refuted) com x_term, no
    mesmo esquema e com a mesma notation, só entre nós do mesmo grafo; o aviso cai em cada nó depois do primeiro. É a
    convenção do SKOS (§6.5.3): a notation identifica o conceito dentro do esquema. O esquema é o x_term.scheme ou, sem
    ele, o próprio grafo, cujo nome é o meta.id: o esquema declarado igual ao meta.id é o mesmo esquema. A notation se
    compara exata, porque código é código. O corpus inteiro é do kg_vocab.py lint."""
    out, seen = [], set()
    meta = doc.get("meta") if isinstance(doc.get("meta"), dict) else {}
    graph = meta.get("id") if isinstance(meta.get("id"), str) and meta.get("id") else None
    for n, place in _located(doc, "nodes"):
        term = n.get("x_term")
        if not isinstance(term, dict) or n.get("status") in ("superseded", "refuted"):
            continue
        notation, scheme = term.get("notation"), term.get("scheme")
        if not isinstance(notation, str) or not notation:
            continue
        key = (scheme if isinstance(scheme, str) and scheme else graph, notation)
        if key in seen:
            out.append(("integrity.term-notation-duplicate", place))
        seen.add(key)
    return out


# A data ou a data-hora RFC 3339 dos perfis do critério (v4.12), a mesma regex do schema SHOULD.
STAMP = re.compile(r"([0-9]{4})-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])"
                   r"(?:[Tt]([01][0-9]|2[0-3]):([0-5][0-9]):([0-5][0-9]|60)(?:\.([0-9]+))?([Zz]|([+-])([01][0-9]|2[0-3]):([0-5][0-9])))?")


def _days(y, m, d):
    """Os dias desde 1970-01-01 no calendário gregoriano proléptico (days_from_civil), só com inteiros."""
    y -= m <= 2
    era = (y if y >= 0 else y - 399) // 400
    yoe = y - era * 400
    doy = (153 * (m + (-3 if m > 2 else 9)) + 2) // 5 + d - 1
    return era * 146097 + yoe * 365 + yoe // 4 - yoe // 100 + doy - 719468


def _stamp(value):
    """O match de STAMP de uma data ou data-hora com o dia que existe no calendário; None fora da forma ou no dia que
    não existe (2026-02-30), que não é comparado."""
    mt = STAMP.fullmatch(value) if isinstance(value, str) else None
    if not mt:
        return None
    y, m, d = int(mt.group(1)), int(mt.group(2)), int(mt.group(3))
    leap = y % 4 == 0 and (y % 100 != 0 or y % 400 == 0)
    return mt if d <= (31, 29 if leap else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31)[m - 1] else None


def _instant(mt):
    """(segundos desde 1970 em UTC, fração em dígitos sem zero à direita) de uma data-hora de STAMP."""
    y, mo, d, h, mi, sec = (int(mt.group(i)) for i in range(1, 7))
    off = 0 if mt.group(9) is None else (1 if mt.group(9) == "+" else -1) * (int(mt.group(10)) * 60 + int(mt.group(11)))
    return _days(y, mo, d) * 86400 + h * 3600 + mi * 60 + sec - off * 60, (mt.group(7) or "").rstrip("0")


def measured_order(measured, registered):
    """"post-hoc", "unknown" ou None entre o measured_at de um resultado e o registered_at da versão que ele cita.

    - As duas com hora: o instante em UTC (a fração como dígitos, sem float); antes do registro é post-hoc.
    - As duas só data: o dia escrito; antes é post-hoc, o mesmo dia é indecidível.
    - Uma só data: o fuso dela é desconhecido (até ±14 h), então a data-hora vale pelo dia em UTC e a diferença de até
      um dia é indecidível; post-hoc só a dois dias ou mais.
    Fora da forma, ou num dia que não existe, nada é comparado (None)."""
    mm, mr = _stamp(measured), _stamp(registered)
    if not mm or not mr:
        return None
    if mm.group(4) is not None and mr.group(4) is not None:
        im, ir = _instant(mm), _instant(mr)
        if im[0] != ir[0]:
            return "post-hoc" if im[0] < ir[0] else None
        fm, fr = im[1].ljust(len(ir[1]), "0"), ir[1].ljust(len(im[1]), "0")
        return "post-hoc" if fm < fr else None

    def day(mt):
        return _instant(mt)[0] // 86400 if mt.group(4) is not None else _days(*(int(mt.group(i)) for i in (1, 2, 3)))
    gap = day(mm) - day(mr)
    if mm.group(4) is None and mr.group(4) is None:
        return "post-hoc" if gap < 0 else "unknown" if gap == 0 else None
    return "post-hoc" if gap <= -2 else "unknown" if gap <= 1 else None


def criterion_located(doc):
    """Os avisos do critério pré-registrado (v4.12), só entre nós do mesmo grafo: o leitor não calcula hash nem lê o
    corpus (a citação <caminho>#<id> e o sha256 contra o texto são do kg_criterion.py).

    - integrity.criterion-unknown: o criterion de um x_measured_under, ou o amends de um x_criterion, não é o id de um
      nó deste grafo com x_criterion;
    - integrity.criterion-amends-mismatch: o nó do amends tem outro x_criterion.id (a emenda aponta outro critério), ou
      a cadeia de amends volta ao próprio nó;
    - integrity.criterion-sha-mismatch: o sha256 citado difere do x_criterion.sha256 do nó citado;
    - integrity.measured-post-hoc: medido antes do registro da versão citada (measured_order), ou no mesmo round dela
      (a rodada que motivou a emenda);
    - integrity.measured-order-unknown: a ordem entre a medição e o registro é indecidível (measured_order).
    Um aviso por citação. Valor de tipo errado já alerta no perfil e aqui é ignorado.
    """
    out = []
    criteria = {}
    for n, _ in _located(doc, "nodes"):
        if isinstance(n.get("id"), str) and isinstance(n.get("x_criterion"), dict):
            criteria.setdefault(n["id"], n["x_criterion"])
    cycles = _amends_cycles(criteria)
    for n, place in _located(doc, "nodes"):
        crit = n.get("x_criterion")
        if isinstance(crit, dict) and isinstance(crit.get("amends"), str):
            prior = criteria.get(crit["amends"])
            if prior is None:
                out.append(("integrity.criterion-unknown", place))
            elif (isinstance(crit.get("id"), str) and isinstance(prior.get("id"), str) and crit["id"] != prior["id"]) \
                    or n.get("id") in cycles:
                out.append(("integrity.criterion-amends-mismatch", place))
        under = n.get("x_measured_under")
        if not isinstance(under, dict) or not isinstance(under.get("criteria"), list):
            continue
        for item in under["criteria"]:
            ref = item.get("criterion") if isinstance(item, dict) else None
            if not isinstance(ref, str) or is_external(ref):
                continue  # a citação externa é do kg_criterion.py
            target = criteria.get(ref)
            if target is None:
                out.append(("integrity.criterion-unknown", place))
                continue
            out += [(code, place) for code in citation_codes(under, item, target)]
    return out


def _amends_cycles(criteria):
    """Os ids das versões que estão num ciclo de amends (a emenda de si mesma é um ciclo de um). Cada versão tem no
    máximo um amends, então um passeio por versão, sem repetir as já vistas, acha todos os ciclos em tempo linear (a
    busca por versão era quadrática numa cadeia longa)."""
    seen, cycles = set(), set()
    for start in criteria:
        path, pos, cur = [], {}, start
        while isinstance(cur, str) and cur in criteria and cur not in seen:
            seen.add(cur)
            pos[cur] = len(path)
            path.append(cur)
            cur = criteria[cur].get("amends")
        if isinstance(cur, str) and cur in pos:
            cycles.update(path[pos[cur]:])
    return cycles


def citation_codes(under, item, target):
    """Os avisos de uma citação já resolvida: under é o x_measured_under, item a citação ({criterion, sha256}) e target
    o x_criterion citado. A mesma regra no leitor (citação local) e no kg_criterion.py (citação externa)."""
    out = []
    if isinstance(item.get("sha256"), str) and isinstance(target.get("sha256"), str) and item["sha256"] != target["sha256"]:
        out.append("integrity.criterion-sha-mismatch")
    same_round = isinstance(under.get("round"), str) and under.get("round") == target.get("round")
    order = measured_order(under.get("measured_at"), target.get("registered_at"))
    if same_round or order == "post-hoc":  # o round só decide quando é o mesmo: rounds diferentes não têm ordem
        out.append("integrity.measured-post-hoc")
    elif order == "unknown":
        out.append("integrity.measured-order-unknown")
    return out


def yaml_profile_warnings(text, raw):
    """Os pontos 1 a 3 do perfil JSON no .kg.yaml, como aviso SHOULD (a rampa do CRITERIA.md do v2; no .kg.json eles
    são MUST e reprovam antes daqui): yaml.unsafe-integer (inteiro fora de ±(2^53−1)), yaml.lone-surrogate (surrogate
    solto em chave ou valor) e yaml.depth-over-128 (mais de 128 coleções aninhadas). Um por arquivo, como a data sem
    aspas. O teto de parse do YAML (MAX_DEPTH) continua como está."""
    if isinstance(text, JsonText):
        return []
    out = []
    if _contains(raw, is_unsafe_integer):
        out.append("yaml.unsafe-integer")
    if has_lone_surrogate(raw):
        out.append("yaml.lone-surrogate")
    if collection_depth(raw) > PROFILE_DEPTH:
        out.append("yaml.depth-over-128")
    return out


def coherence_warnings(doc, corpus=None):
    """Os avisos de coherence_located() contados por código (Counter)."""
    return collections.Counter(code for code, _ in coherence_located(doc, corpus))


UNKNOWN_DATE_METRIC = "ratchet.valid-from-status-unknown"


def unknown_date_count(text):
    """Quantos nós declaram x_valid_from_status: unknown (v4.28, guarda (b) do selo da decisão da v5). Não é aviso: é a
    contagem que as catracas (a do gate do adotante e a do kg_ratchet) somam à dívida, com a chave UNKNOWN_DATE_METRIC,
    para o unknown não crescer em silêncio, nem virar mordaça escrita por script. 0 para o que não parseia."""
    _, doc, parse_code = parse_v1(text)
    if parse_code:
        return 0
    return sum(1 for n, _place in _located(doc, "nodes") if n.get("x_valid_from_status") == "unknown")


def warning_counts(text, validator, should_validator, corpus=None):
    """Os códigos SHOULD de warnings() com a contagem de ocorrências (as chaves são as de warnings())."""
    raw, doc, parse_code = parse_v1(text)
    if parse_code:
        return collections.Counter()
    # por ocorrência (código e caminho), não por documento: o aviso que o MUST acusa em OUTRO nó segue contado, senão a
    # base gravaria 0 e quem paga a dívida MUST levaria uma piora SHOULD
    must = {(c, tuple(err.absolute_path)) for err in validator.iter_errors(doc) for c in form_codes(err)}
    out = collections.Counter(c for err in should_validator.iter_errors(doc) for c in form_codes(err)
                              if (c, tuple(err.absolute_path)) not in must)
    if _has_unquoted_date(raw):
        out["yaml.unquoted-date"] += 1
    out.update(yaml_profile_warnings(text, raw))
    out.update(coherence_warnings(doc, corpus))
    return out


def schema_place(doc, path):
    """O lugar de um erro do schema a partir do caminho: o nó ou a aresta, o meta, ou o topo."""
    if path and path[0] in ("nodes", "edges", "external_edges") and len(path) >= 2 and isinstance(path[1], int):
        items = doc.get(path[0]) if isinstance(doc.get(path[0]), list) else []
        return item_place(path[0], path[1], items[path[1]] if path[1] < len(items) else None)
    return "meta" if path and path[0] == "meta" else "topo"


def where(text, validator, should_validator=None, corpus=None):
    """Cada ocorrência com o lugar: lista de (nível, código, lugar), nível MUST ou SHOULD.

    Os códigos são exatamente os que code_counts() e warning_counts() contam, ocorrência por ocorrência (o teste
    test_where_tem_os_mesmos_codigos_que_a_contagem guarda isso). O que não tem lugar mais fino sai como 'arquivo':
    o parse, o .nan/.inf e a data sem aspas. Deriva de occurrences(), que acrescenta o caminho no documento."""
    return [(level, code, place) for level, code, place, _ in occurrences(text, validator, should_validator, corpus)]


def warnings(text, validator, should_validator, corpus=None):
    """Os códigos SHOULD: o que o schema SHOULD acusa e o MUST não, mais data sem aspas e os avisos de coerência
    (coherence_warnings).

    Arquivo que já reprova no parse não recebe alerta de forma. Chave desconhecida cujo nome não é
    slug (<<, 1.0) alerta como form.pattern.<escopo>.key, o código que o schema SHOULD emite para ela.
    """
    return sorted(warning_counts(text, validator, should_validator, corpus))


VERDICT_SCHEMA_VERSION = "kg-ssot.verdict/1"
PLACE_NODE = re.compile(r"^nó (?:#(\d+)|(.+?))(?: \(#(\d+)\))?$")  # 'nó A (#3)': a repetição de um id
PLACE_ITEM = re.compile(r"^aresta (externa )?#(\d+)")


def place_path(doc, place):
    """O caminho no documento ['nodes', 7] a partir do lugar legível de where() ('nó X', 'aresta #3 (...)', 'meta')."""
    if place == "meta":
        return ["meta"]
    m = PLACE_ITEM.match(place)
    if m:
        return ["external_edges" if m.group(1) else "edges", int(m.group(2)) - 1]
    m = PLACE_NODE.match(place)
    if m:
        if m.group(3):  # a posição explícita da repetição vence o id, que é ambíguo
            return ["nodes", int(m.group(3)) - 1]
        if m.group(1):
            return ["nodes", int(m.group(1)) - 1]
        nodes = doc.get("nodes") if isinstance(doc.get("nodes"), list) else []
        for i, n in enumerate(nodes):
            if isinstance(n, dict) and str(n.get("id")) == m.group(2):
                return ["nodes", i]
    return []


def path_text(path):
    """['nodes', 7, 'provenance', 'method'] → 'nodes[7].provenance.method' (o índice conta de 0, como no JSON)."""
    out = ""
    for p in path:
        out += f"[{p}]" if isinstance(p, int) else (f".{p}" if out else str(p))
    return out


def yaml_lines(text):
    """A árvore de nós do YAML (compose, sem construir valores), para achar a linha de um caminho; None se não compõe.
    Um JsonText não passa pelo compose (a libyaml só aceita str exato, e o JSON não é lido como YAML): None; a linha
    do .kg.json vem de json_lines."""
    if isinstance(text, JsonText) or _too_deep(text):  # o mesmo teto do parse: compor isto derruba o processo
        return None
    try:
        return yaml.compose(text, Loader=getattr(yaml, "CSafeLoader", yaml.SafeLoader))
    except (yaml.YAMLError, RecursionError, UnicodeEncodeError, ValueError):
        return None


def json_lines(text):
    """{caminho (tupla): linha} de um .kg.json, com a semântica de line_of no YAML: num objeto, a linha da CHAVE; numa
    lista, a do início do item; a raiz, a do início do documento. A linha conta \\n, como o JSONDecodeError (um CR solto,
    sem \\n, não abre linha; pelo CLI o arquivo é lido com quebras universais e o caso não aparece). A chave
    entra decodificada (os escapes resolvidos), como o caminho do schema a vê. None se o texto não varre."""
    s = _json_body(text)
    breaks = [i for i, c in enumerate(s) if c == "\n"]
    n, out = len(s), {}

    def line(i):
        return bisect.bisect_left(breaks, i) + 1

    def skip(i):
        while i < n and s[i] in _JSON_WS:
            i += 1
        return i

    def string_end(i):
        j = i + 1
        while s[j] != '"':
            j += 2 if s[j] == "\\" else 1
        return j + 1

    def value(i, path):  # a profundidade já foi limitada a 128 pelo parse do perfil
        i = skip(i)
        out.setdefault(path, line(i))
        if s[i] in "{[":
            close, idx = ("}", None) if s[i] == "{" else ("]", 0)
            i = skip(i + 1)
            if s[i] == close:
                return i + 1
            while True:
                i = skip(i)
                if idx is None:
                    end = string_end(i)
                    key = json.loads(s[i:end])
                    out[path + (key,)] = line(i)
                    i = skip(end) + 1  # o ':'
                    i = value(i, path + (key,))
                else:
                    i = value(i, path + (idx,))
                    idx += 1
                i = skip(i)
                if s[i] == close:
                    return i + 1
                i += 1  # a vírgula
        if s[i] == '"':
            return string_end(i)
        j = i
        while j < n and s[j] not in ",]}" and s[j] not in _JSON_WS:
            j += 1
        return j

    try:
        value(0, ())
    except (IndexError, ValueError, RecursionError):
        return None
    return out


def line_of(tree, path):
    """A linha (contando de 1) do ponto mais fundo do caminho que existe no documento; None sem árvore. A árvore é a
    do YAML (yaml_lines) ou o mapa de caminho para linha do .kg.json (json_lines)."""
    if isinstance(tree, dict):
        line = tree.get(())
        for k in range(1, len(path) + 1):
            if tuple(path[:k]) not in tree:
                break
            line = tree[tuple(path[:k])]
        return line
    node, line = tree, (tree.start_mark.line + 1 if tree is not None else None)
    for p in path:
        if isinstance(node, yaml.MappingNode):
            pair = next(((k, v) for k, v in node.value if isinstance(k, yaml.ScalarNode) and k.value == str(p)), None)
            if pair is None:
                break
            line, node = pair[0].start_mark.line + 1, pair[1]  # a linha da CHAVE: um alias divide o nó do valor
        elif isinstance(node, yaml.SequenceNode) and isinstance(p, int) and 0 <= p < len(node.value):
            node = node.value[p]
            line = node.start_mark.line + 1
        else:
            break
    return line


# O texto em inglês é a fonte (o msgid); a tradução pt-BR está em locale/pt_BR/LC_MESSAGES/kg-ssot.po.
# message_of() e hint_of() devolvem o texto já traduzido para a língua do ambiente (kg_i18n).
MESSAGES = {
    "parse.yaml-error": "The file is not valid YAML.",
    "parse.duplicate-key": "A key repeats in the same map.",
    "parse.empty-document": "The file is empty or has only comments.",
    "parse.not-single-document": "The file has more than one YAML document; it must have exactly one.",
    "parse.root-not-mapping": "The root of the file is not a map (meta, nodes, edges).",
    "integrity.duplicate-id": "Two nodes have the same id.",
    "integrity.orphan-node": "The node has no edge: it stands alone in the graph.",
    "integrity.dangling-from": "The edge starts at an id (from) that is not a node of this file.",
    "integrity.dangling-to": "The edge ends at an id (to) that is not a node of this file.",
    "integrity.dangling-trigger": "The trigger of the TRANSITIONS edge is an id that is not a node of this file.",
    "integrity.dangling-on": "The legacy on key of the edge is an id that is not a node of this file.",
    "integrity.dangling-external": "The external end points to a file or an id that does not exist in the corpus.",
    "integrity.dangling-external-local": "The local end of the external edge does not exist in this file.",
    "integrity.testimony-in-prod": "The node is in PROD, but its only basis is testimony.",
    "integrity.verified-before-fact": "The verification date (verified_at) is earlier than the date of the fact "
                                      "(valid_from): either the fact takes effect in the future, or the dates are swapped.",
    "integrity.untraced-decision": "The decision does not say where it came from: it lacks trace, provenance, or a "
                                   "TRACES_TO edge.",
    "integrity.refutes-unreconciled": "The node receives REFUTES and still stands: the graph asserts and refutes the "
                                      "same thing.",
    "integrity.bare-decision": "The decision is done but does not say why nor what it rests on: it has no narrative "
                               "and no SUPPORTS edge reaching it.",
    "integrity.superseded-without-successor": "The node is superseded, but no SUPERSEDES edge reaches it: the graph "
                                              "does not say what replaced it.",
    "integrity.answered-question-open": "The question is still pending, but a node in this graph already answers it: "
                                        "a settled node SUPERSEDES it, or a decision that is done SUPPORTS it or "
                                        "TRACES_TO it.",
    "integrity.inverted-supports": "The SUPPORTS edge goes from an assertion (claim, decision, rule or policy) to an "
                                   "evidence node: the arrow is inverted, since the evidence is what supports the "
                                   "assertion.",
    "integrity.trace-not-a-path": "The node's trace: is not an anchor: it holds a command or prose instead of a path, "
                                  "a URL or a node.",
    "integrity.measurement-without-rule": "The node records a measurement (x_measurement) but cites no criterion it "
                                          "was measured under: it has no x_measured_under with at least one "
                                          "criterion.",
    "integrity.measurement-window-inverted": "The window of the measurement ends before it starts: window.from is "
                                             "after window.to.",
    "integrity.measurement-fp-exceeds-sample": "The false-positive sample of the measurement has more false "
                                               "positives than items: fp_sample.false_positives is greater than "
                                               "fp_sample.n.",
    "integrity.decision-theme-without-supersedes": "Two closed decisions of this graph share the same "
                                                   "x_decision.theme, and no SUPERSEDES edge links one to the other.",
    "integrity.verification-without-delivery": "The verification does not say what it checked: no SUPPORTS, REFUTES "
                                               "or TRACES_TO edge leaves it.",
    "integrity.verification-verdict-edge-mismatch": "The edge that leaves the verification contradicts its verdict.",
    "integrity.verification-diverged-without-third-party": "The verification is diverged, and its external truth is "
                                                           "not a third party's (external_relation is self or "
                                                           "organization): that source does not refute on its own.",
    "integrity.criterion-unknown": "The cited criterion is not a node with x_criterion in the graph it names.",
    "integrity.criterion-amends-mismatch": "The amendment points to a version of another criterion (a different "
                                           "x_criterion.id), or its chain of amends comes back to itself.",
    "integrity.criterion-sha-mismatch": "The cited sha256 differs from the sha256 of the criterion version: the "
                                        "criterion changed after the measurement, or the result cites another text.",
    "integrity.measured-post-hoc": "The result was measured before the criterion version it cites was registered, or "
                                   "in the round that motivated that version.",
    "integrity.measured-order-unknown": "The dates cannot tell whether the result was measured before or after its "
                                        "criterion version was registered: the same day, or a day apart with a time "
                                        "zone that a date alone does not give.",
    "integrity.term-notation-duplicate": "Two live terms have the same notation in the same scheme: a code names one "
                                         "concept per scheme.",
    "integrity.term-condition-field-duplicate": "A conditional synonym names the same field twice in scope.when: with "
                                                "two values it never resolves, and with one the second is noise.",
    "integrity.web-evidence-without-valid-from": "The web evidence has impact 4 or more but does not say when the fact "
                                                 "holds: no valid_from and no x_valid_from_status.",
    "integrity.valid-from-status-conflict": "The node declares x_valid_from_status (unknown or none) and also has a "
                                            "valid_from: the date is either known or it is not.",
    "integrity.valid-from-status-none-on-evidence": "The evidence declares x_valid_from_status: none, but an observed "
                                                    "fact almost always has a date.",
    "integrity.trace-target-missing": "The node's trace: points to a path that does not exist in the repository.",
    "integrity.trace-locator-missing": "The node's provenance.locator is a JSON Pointer that does not resolve inside "
                                       "the JSON file it names.",
    "integrity.trace-locator-unreadable": "The JSON file that the node's provenance.locator points into does not "
                                          "read as JSON.",
    "integrity.trace-locator-out-of-range": "The node's provenance.locator, read by its scheme, points to a line, a "
                                            "character, a row, a column or a node that the file it names does not have.",
    "integrity.trace-quote-missing": "The exact text of the node's provenance.locator (scheme quote) does not appear in "
                                     "the file it names.",
    "integrity.trace-sha256-mismatch": "The provenance.sha256 of the node differs from the hash of the file it names: "
                                       "the source changed after it was read.",
    "integrity.trace-node-sha256-mismatch": "The provenance.node_sha256 of the node differs from the canonical hash of "
                                            "the node it cites: that node changed after it was read.",
    "integrity.projection-id-missing": "A context page cites a node id that no graph of its projection_of has.",
    "integrity.projection-unanchored": "A page that declares projection_faithful has a prose block that cites no "
                                       "node id, and the heading of its section cites none either.",
    "integrity.criterion-digest": "The sha256 of the criterion version does not match its text or its file.",
    "integrity.criterion-ref-unreadable": "The ref of the criterion version does not read: the file, the fragment, or "
                                          "a value with no JSON form.",
    "integrity.criterion-malformed": "The criterion version, or a result's citation of it, cannot be checked: the "
                                     "version is not a map, its sha256 is not text, or it lacks exactly one of ref and "
                                     "text in text; or x_measured_under is not a map with a list of citation maps, or "
                                     "a citation of another graph has a sha256 that is not text.",
    "yaml.unquoted-date": "A date has no quotes; different YAML readers read it in different ways.",
    "yaml.forbidden-key-on": "The edge uses the key on, which is forbidden (in YAML 1.1 it becomes the boolean True).",
    "yaml.unsafe-integer": "An integer is outside ±(2^53−1); a JS reader (double) loses its exact value.",
    "yaml.lone-surrogate": "A key or a text has a lone surrogate (U+D800 to U+DFFF without its pair).",
    "yaml.depth-over-128": "The document nests more than 128 collections (maps and lists).",
}
# No .kg.json, os códigos de parse são os mesmos do YAML (o vocabulário não tem parse.json-error), e a frase diz o
# formato em que o texto foi lido (O7 da medição da opção b).
JSON_MESSAGES = {
    "parse.yaml-error": "The file is not valid JSON in the .kg.json profile: RFC 8259 syntax (no comments, trailing "
                        "commas, single quotes, NaN, or Infinity), a BOM only at the start, no lone surrogate, and at "
                        "most 128 nested collections.",
    "parse.duplicate-key": "A key repeats in the same JSON object (compared after escapes are resolved).",
    "parse.empty-document": "The JSON file is empty, has only whitespace, or is null.",
    "parse.root-not-mapping": "The root of the JSON file is not an object (meta, nodes, edges).",
}
HINTS = {
    # v4.67 (SAC-970): o parse e as pontas soltas também dizem o conserto
    "parse.yaml-error": "Fix the syntax at the line shown. In YAML, indent with spaces (never tabs), put a space after "
                        "each colon, and quote text that has : or #. In JSON, drop comments, trailing commas, and "
                        "single quotes.",
    "parse.duplicate-key": "Keep the key once in that map: merge the two values, or rename one of them (an extension "
                           "takes the x_ prefix).",
    "parse.empty-document": "Write the graph: a map with meta (schema_version: \"1\" and id), nodes, and edges. The "
                            "shape is in the kg-ssot manual, Format chapter (docs/manual/03-format.md in the full "
                            "release).",
    "parse.not-single-document": "Keep one graph per file: remove the extra --- separator, or move each document to a "
                                 "file of its own.",
    "parse.root-not-mapping": "Make the root a map with the keys meta, nodes, and edges, starting at column 0, not a "
                              "list or a text.",
    # os códigos cuja regra é condicional (if/then/else) ou negada (not): a dica por família não os cobre
    "form.pattern.top.external_edges.from": (
        "An external edge has exactly one end in this graph: when from is present, one of from and to is an "
        "id of this file and the other is <path>#<id> of another graph (the path from the repository root, "
        "ending in .kg.yaml or .kg.json). Without from, to is the external end, <path>#<id>, and the edge "
        "stands for the whole graph."),
    "form.pattern.top.external_edges.to": (
        "An external edge has exactly one end in this graph: when from is present, one of from and to is an "
        "id of this file and the other is <path>#<id> of another graph (the path from the repository root, "
        "ending in .kg.yaml or .kg.json). Without from, to is the external end, <path>#<id>, and the edge "
        "stands for the whole graph."),
    "form.required.top.external_edges.to": "Add to. On an external edge, exactly one end is <path>#<id> of another "
                                           "graph and the other is an id of this file; without from, to is the "
                                           "external end.",
    "form.pattern.node.provenance.locator": "The form of the locator depends on provenance.scheme: json-pointer /a/b; "
                                            "text line=10 or char=5,9; csv row=4, col=2 or cell=4,2; pdf page=3; media "
                                            "t=10,20; quote the exact text; html #id; kg-node #ID; receipt "
                                            "receipt:<repo>/<session>/<file>. Fix the locator or the scheme. The table "
                                            "is in the kg-ssot manual, Contract chapter, «Where in the source» "
                                            "(docs/manual/04-contract.md in the full release).",
    "form.const.node.provenance.scheme": "A provenance with node_sha256 cites a node of another graph: write scheme: "
                                         "kg-node, or drop node_sha256.",
    "form.pattern.node.reverify_every": 'Write reverify_every as an ISO 8601 duration greater than zero, in quotes, '
                                        'such as "P30D", "P1W" or "P1Y"; a zero duration such as P0D is no cadence.',
    "form.pattern.node.retain_for": 'Write retain_for as an ISO 8601 duration greater than zero, in quotes, such as '
                                    '"P90D" or "P5Y"; a zero duration such as P0D keeps nothing.',
    "integrity.dangling-from": "Point from to the id of a node in this file (ids are case-sensitive) or add that "
                               "node; if the node lives in another graph, move the edge to external_edges, with from: "
                               "<path>#<id>.",
    "integrity.dangling-to": "Point to to the id of a node in this file (ids are case-sensitive) or add that node; "
                             "if the node lives in another graph, move the edge to external_edges, with to: "
                             "<path>#<id>.",
    "integrity.dangling-trigger": "Point trigger to the id of the event node in this file that fires the transition, "
                                  "add that node, or remove trigger.",
    "integrity.dangling-external-local": "Point the local end (the one without #) to the id of a node in this file, "
                                         "or add that node; the other end is the external one, <path>#<id>.",
    "integrity.dangling-external": "Fix the path or the id of the external end (<path>#<id>, the path relative to the "
                                   "repository root), or remove the edge if the target node is gone.",
    "yaml.unquoted-date": 'Put the date in quotes, for example verified_at: "2026-10-13".',
    "yaml.forbidden-key-on": "Replace on: with trigger:.",
    "yaml.unsafe-integer": "Write the number in quotes, as text, or use a value within ±9007199254740991.",
    "yaml.lone-surrogate": "Replace the lone escape with the whole character (the high and low pair) or remove it.",
    "yaml.depth-over-128": "Flatten the structure: a real graph stays within 3 or 4 levels.",
    "integrity.orphan-node": "Every node needs at least one edge. Link it to another node in edges (from: its id, "
                             "to: the other id, edge_type: TRACES_TO, SUPPORTS, or DEPENDS_ON, whichever states the "
                             "relation), or remove the node.",
    "integrity.verified-before-fact": "If the fact takes effect in the future (a rule read before it comes into force), "
                                      "the warning is expected and can stay in the gate baseline. If not, the dates are "
                                      "swapped: valid_from is when the fact started to hold, and verified_at is when "
                                      "it was verified.",
    "integrity.duplicate-id": "Give each node a unique id.",
    "integrity.untraced-decision": "Add trace, provenance, or a TRACES_TO edge leaving the decision.",
    "integrity.refutes-unreconciled": "If the refutation holds, change the status of the target to refuted or superseded; if "
                                      "not, remove the edge or use CONSTRAINS (the dissent that limits without "
                                      "overturning).",
    "integrity.testimony-in-prod": "Keep the node in DEV, or back it with a verified measurement or reading.",
    "integrity.bare-decision": "Write the reason in narrative, or add a SUPPORTS edge from what the decision rests on.",
    "integrity.superseded-without-successor": "Add a SUPERSEDES edge from the node that replaced it; if the successor "
                                              "lives in another graph, declare it here in external_edges "
                                              "(from: <path>#<id>, to: this node).",
    "integrity.answered-question-open": "Close the question (status: done; answered is not superseded). If it really "
                                        "stays open, the edge does not answer it: say why in the narrative and use "
                                        "the edge that says what it is (the question TRACES_TO the decision it came "
                                        "from, or CONSTRAINS when it only refines).",
    "integrity.inverted-supports": "Swap from and to, so the evidence SUPPORTS the assertion. When the evidence "
                                   "aggregates or restates the assertion (a round summary, a restated finding), do "
                                   "not swap: the edge that fits is the evidence TRACES_TO the assertion. If the "
                                   "assertion only led to the measurement, say so with the same edge (the evidence "
                                   "TRACES_TO the assertion).",
    "integrity.trace-not-a-path": "Leave in trace: only where to go back to (a path, a URL, a node), and move how it "
                                  "was measured to provenance.method and the place inside the source to "
                                  "provenance.locator.",
    "integrity.measurement-without-rule": "Add x_measured_under with measured_at and criteria, citing the node of "
                                          "the criterion version (x_criterion) and its sha256: a measurement that a "
                                          "refuter can redo needs the rule it was measured under.",
    "integrity.measurement-window-inverted": "Swap window.from and window.to, or fix the date that is wrong; give "
                                             "both a time with a time zone when the window is shorter than a day.",
    "integrity.measurement-fp-exceeds-sample": "Fix n (the number of items checked) or false_positives (how many of "
                                               "them were false positives), which cannot exceed n.",
    "integrity.decision-theme-without-supersedes": "If the newer decision replaces the older one, add the edge "
                                                   "newer SUPERSEDES older and set the older one to superseded. If both "
                                                   "stand, give them different themes: the theme names one rule that "
                                                   "changes over time.",
    "integrity.verification-without-delivery": "Add the edge from the verification to the delivery it checked: "
                                               "SUPPORTS when the verdict is confirmed, REFUTES when it is diverged, "
                                               "TRACES_TO when it is unverifiable.",
    "integrity.verification-verdict-edge-mismatch": "Make the edge match the verdict: SUPPORTS for confirmed, REFUTES "
                                                    "for diverged, TRACES_TO for unverifiable. When the delivery was "
                                                    "wrong, the correction is a new delivery that SUPERSEDES it.",
    "integrity.verification-diverged-without-third-party": "An external truth refutes on its own only when it comes "
                                                           "from a knowledgeable third party (v4.34). If the "
                                                           "refutation stands on something else, such as the "
                                                           "independent path, say so in divergence and keep the "
                                                           "verdict. If it stands only on a source of your own "
                                                           "organization or of the author, lower the confidence or "
                                                           "investigate the gap before refuting.",
    "integrity.criterion-unknown": "Cite the id of the node that holds the criterion version (x_criterion); a "
                                   "criterion in another graph is <path>#<id>, which kg_criterion.py check verifies.",
    "integrity.criterion-amends-mismatch": "Point amends to the previous version of the same criterion (never to itself "
                                           "or to a later one), with the same x_criterion.id.",
    "integrity.criterion-sha-mismatch": "Do not edit a criterion in place: register an amendment (a new node with "
                                        "amends, reason, and SUPERSEDES to the old one) and keep the old result tied "
                                        "to the old sha256.",
    "integrity.measured-post-hoc": "The criterion was set after seeing the data. Measure again under it, or keep the "
                                   "result and say so in the narrative.",
    "integrity.criterion-digest": "If the criterion changed, register an amendment (a new node with amends and "
                                  "reason) instead of editing it in place; if not, write the sha256 that "
                                  "kg_criterion.py digest prints.",
    "integrity.criterion-ref-unreadable": "Point ref to a file under the root; a fragment is a JSON Pointer (/a/0) or "
                                          "the id of a list item, in a .json, .yaml, or .yml file.",
    "integrity.criterion-malformed": "Quote the sha256 (a hash of digits alone reads as a number) and give exactly one of "
                                     "ref and text, in text.",
    "integrity.term-notation-duplicate": "Give one of them another notation, put them in different schemes "
                                         "(x_term.scheme), or retire the old term (status superseded, with SUPERSEDES "
                                         "from the new one).",
    "integrity.term-condition-field-duplicate": "Keep one condition per field; for either of two values (OR), write "
                                                "two synonyms with the same literal, one per value.",
    "integrity.web-evidence-without-valid-from": "Write valid_from with the date of the fact (not the date you read "
                                                 "it); if the source gives none, write x_valid_from_status: unknown.",
    "integrity.valid-from-status-conflict": "Keep valid_from and remove x_valid_from_status if the date is known; if "
                                            "not, remove valid_from (a date of access is not the date of the fact).",
    "integrity.valid-from-status-none-on-evidence": "If the fact has a date nobody knows, write unknown; keep none for a "
                                                    "rule, a definition, or a policy that has no date of fact.",
    "integrity.trace-target-missing": "Point trace: to where the file is now (it was moved or renamed?), or to the "
                                      "commit that had it.",
    "integrity.trace-locator-missing": "Point the locator to where the value is now (was the key renamed or moved?), "
                                       "or retire the node if the value is gone.",
    "integrity.trace-locator-unreadable": "Fix the JSON file, or point the node to the file that holds the value.",
    "integrity.trace-locator-out-of-range": "Point the locator to where the passage is now (lines from 0 as boundaries "
                                            "in text, rows and columns from 1 in csv), or fix the scheme.",
    "integrity.trace-quote-missing": "Copy the passage again as it is in the file, or retire the node if the passage "
                                     "is gone.",
    "integrity.trace-sha256-mismatch": "Read the source again and record the new hash, or cite the commit that has the "
                                       "version that was read.",
    "integrity.trace-node-sha256-mismatch": "Read the cited node again and record its new hash (kg_trace.py digest "
                                            "FILE#ID), or cite the commit that has the version that was read.",
    "integrity.projection-unanchored": "Cite the node the block rests on, between backticks, or move the block under a "
                                       "heading that cites it; if the page is not meant to be faithful, drop "
                                       "projection_faithful.",
    "integrity.projection-id-missing": "Fix the id, add the graph that has it to projection_of (a URL pinned to the "
                                       "commit for another repository), or list the name in projection_ignore if it "
                                       "is not a node id.",
    "integrity.measured-order-unknown": "Give registered_at and measured_at a time with a time zone (RFC 3339).",
    "form.required.node.provenance": "Add provenance with source, locator, and method; with no recoverable source, "
                                     "change the status to unverifiable (on a decision, cite who decided, as "
                                     "testimony).",
    "form.required.node.label": "Add label: the node's short claim, up to 280 characters.",
    "form.range.node.label": "Shorten the label to 280 characters and move the rest to narrative.",
    "form.pattern.node.provenance.method": "Use the form '<class>: <detail>', with class measurement, reading, judges, "
                                           "derived, or testimony.",
    "form.deprecated.node.provenance.method": "Write the class in English: measurement, reading, judges, derived, or "
                                              "testimony (v4.21). The Portuguese alias still passes; the strict-1 profile fails "
                                              "it on a touched node.",
    "form.pattern.node.provenance.source": "Write the source of truth (URL, path, command); with no recoverable source, "
                                           "remove provenance and change the status to unverifiable.",
    # v4.25: o ritual do agente; as dicas do calendário e da cadência dizem a regra exata, e a do perfil (PROFILE_HINTS)
    # ensina a forma inteira
    "form.misplaced.node.x_ritual": "x_ritual goes on a rule or policy node (v4.25): the ritual is a recurring "
                                    "obligation. A run is an evidence node with a TRACES_TO edge to the ritual, and "
                                    "the script or agent that runs it is an artifact the ritual traces to.",
    # v4.32: o ledger de decisões; a substituição é a aresta SUPERSEDES, não um campo
    "form.misplaced.node.x_decision": "x_decision goes on a decision node (v4.32): it records who decided, where it "
                                      "came from, what was rejected and the theme of a decision.",
    # v4.33: o perfil de verificação; a verificação é uma evidence, e a entrega é o nó para o qual a aresta dela vai
    "form.misplaced.node.x_verification": "x_verification goes on an evidence node (v4.33): the verification is a "
                                          "fact observed by an independent path. The delivery it checks is another "
                                          "node, linked by an edge from the verification.",
    # v4.34: o aviso form.exclusive.node.x_verification saiu; com a verdade externa e unverifiable, pede-se o motivo
    "form.required.node.x_verification.unresolved_reason": "Add unresolved_reason (v4.34): with an external truth "
                                                           "and the verdict unverifiable, say why the check did not "
                                                           "settle, such as a gap not yet reconciled (cut-off, timing "
                                                           "or scope), a source that is not reachable or not "
                                                           "knowledgeable, or a doubtful channel.",
    # v4.36: sem external_relation, o aviso da refutação sem terceiro não dispara; com a verdade externa, pede-se o campo
    "form.required.node.x_verification.external_relation": "Add external_relation (v4.36): with an external truth, "
                                                           "say whose it is: third_party, organization (a source of "
                                                           "your own organization) or self (the author of the "
                                                           "delivery). Without it, a refutation on a source that is "
                                                           "not a third party's goes unnoticed.",
    "form.required.node.owner": "Add owner: the role that answers for the node, never a person's name.",
    "form.required.node.x_ritual.cadence": "Give the ritual a cadence the contract judges (v4.25): reverify_every (the "
                                           "longest gap between two runs, such as P1D, which kg_validate.py --due "
                                           "checks) or reverify_on (the CloudEvents type of the triggering event). "
                                           "calendar alone is not enough: it is not judged yet. cadence is not a key.",
    "form.pattern.node.x_ritual.calendar.rrule": "Write the RFC 5545 RRULE value without the RRULE: prefix, in "
                                                 "uppercase (v4.25): FREQ first and once, then NAME=VALUE parts "
                                                 "separated by ; with no part repeated, never COUNT with UNTIL, "
                                                 "values in range, a numbered BYDAY only in MONTHLY or YEARLY (and "
                                                 "not with BYWEEKNO), BYWEEKNO only in YEARLY, BYMONTHDAY not in "
                                                 "WEEKLY, BYYEARDAY not in DAILY, WEEKLY, or MONTHLY, BYSETPOS only "
                                                 "with another BYxxx part, and UNTIL as a date-time in UTC (ending in "
                                                 "Z) when dtstart has tz or is in UTC.",
    "form.pattern.node.x_ritual.calendar.dtstart": "Write dtstart in the basic RFC 5545 form, in quotes: "
                                                   "\"20261116T080000\" (local time, with tz) or \"20261116T110000Z\" "
                                                   "(UTC, without tz), a real calendar date and time (v4.25).",
    "form.pattern.node.x_ritual.calendar.tz": "Write tz as a name of the IANA time zone database, such as "
                                              "America/Sao_Paulo or Etc/UTC (v4.25): parts of up to 14 ASCII letters, "
                                              "digits, ., -, _, or + separated by /, each starting with a letter or _. "
                                              "Only the form is judged.",
    "form.required.node.x_ritual.calendar.tz": "Add tz, the IANA time zone of dtstart, such as America/Sao_Paulo "
                                               "(v4.25): a local time without a time zone floats with the machine "
                                               "that reads it. For UTC, end dtstart in Z.",
    "form.exclusive.node.x_ritual.calendar": "Drop tz or the Z of dtstart (v4.25): a UTC time takes no time zone "
                                             "(RFC 5545, §3.2.19).",
}
# v4.21: a dica de form.required.node.provenance pelo tipo do nó. Mandar uma decision done para unverifiable sugeriria
# desfazer a decisão; o que falta nela é dizer em que se apoiou.
PROVENANCE_HINTS = {
    "decision": "Add provenance with source, locator, and method: what this decision rests on. With no document to "
                "cite, the source is who decided, with method testimony. Keep the status: a closed decision stays "
                "closed.",
    "evidence": "Add provenance with source, locator, and method: where this evidence was read or measured; with no "
                "recoverable source, change the status to unverifiable.",
}
# v4.25: a dica de form.required.node.owner pelo contexto do nó, como a do provenance pelo tipo: no ritual, o dono é quem
# aprova a mudança dele
RITUAL_OWNER_HINT = ("Add owner: the role that approves a change to the ritual, never a person's name (v4.25, a node "
                     "with x_ritual).")
# v4.22: o mesmo código, no SHOULD, para o marcador de citação a nó privado fora da forma; a dica do placeholder ali
# mandaria apagar a fonte
PRIVATE_CITE_HINT = ("Write the marker as private-cite: followed by a random id of 22 to 43 base64url characters "
                     "(A-Z, a-z, 0-9, - and _), one per citation, such as the output of kg_trace.py private-cite-id "
                     "(v4.22). The repository, commit, and path go in the resolution table of the private repository, "
                     "never in the graph.")
# A frase montada de form.<tipo>.<escopo>.<campo>: {field} é o campo e {scope} vem de SCOPE_TEXT.
KIND_TEXT = {"required": 'Missing required field "{field}" {scope}.',
             "enum": 'Value outside the allowed list in "{field}" {scope}.',
             "type": 'Wrong type in "{field}" {scope}.',
             "pattern": 'Value does not match the expected form in "{field}" {scope}.',
             "range": 'Value out of bounds in "{field}" {scope}.',
             "const": 'Value differs from the required one in "{field}" {scope}.',
             "unknown-key": 'Key outside the grammar (no x_ prefix): "{field}" {scope}.',
             "exclusive": 'Fields that exclude each other in "{field}" {scope}.',
             "misplaced": 'Key out of place: "{field}" {scope}.',
             "deprecated": 'Accepted form on its way out in "{field}" {scope}.'}
SCOPE_TEXT = {"node": "in the node", "edge": "in the edge", "meta": "in meta", "top": "at the top level"}


# A dica por perfil canônico (v4.11): o perfil é SHOULD, e o aviso de qualquer campo dele ensina a forma inteira.
PROFILE_HINTS = {
    ("node", "x_term"): "x_term is the vocabulary profile (v4.11): pref is required; each item of labels needs literal, "
                        "kind (alt or hidden), and source, and a label with reverify_every needs verified_at; scope.level "
                        "is domain, case (with case), or condition (v4.27), and only condition takes when, a list that is "
                        "not empty of {field, equals} that must all hold, with equals as quoted text (the issuing body "
                        "is field: issuer).",
    ("node", "x_mirror"): "x_mirror copies a record of another system (v4.11): system, ref, state, and synced_at are "
                          "required; resync_every is the cadence that the due report checks.",
    ("node", "x_doc_cycle"): "x_doc_cycle is the life cycle of an external document (v4.11): issuer and state are "
                             "required; state is draft, enacted, in_force, suspended, revoked, expired, or "
                             "superseded, and recheck_every needs checked_at.",
    ("node", "x_questionnaire"): "x_questionnaire links the node to an external questionnaire (v4.11): name and questions "
                                 "(a list that is not empty) are required; verdict is meets, partial, does_not_meet, "
                                 "not_applicable, or unknown; role (v4.13) is item, evidence_request, or "
                                 "evidence_requirement.",
    ("node", "x_severity"): "x_severity is critical, high, medium, low, or info (v4.11).",
    ("node", "x_criterion"): "x_criterion is a version of a pre-registered criterion (v4.12): id, version, "
                             "registered_at (a date or an RFC 3339 date-time), sha256, and either ref or text are "
                             "required; amends (the node of the previous version) needs reason.",
    ("node", "x_measured_under"): "x_measured_under ties a result to the criteria it was measured under (v4.12): "
                                  "measured_at and criteria (a list of {criterion, sha256} that is not empty) are "
                                  "required; subject, verdict, and round are optional.",
    # v4.31: o nó de medição, julgado só pela forma; a regra sob a qual se mediu segue no x_measured_under
    ("node", "x_measurement"): "x_measurement records a measurement as a dated fact that a refuter can redo (v4.31): "
                               "metric ({name, unit}, name required), window ({from, to}, dates or RFC 3339 date-times, "
                               "both required), source (the command or file the refuter runs again), and "
                               "contestable_by (the role that can contest it, never a person) are required; fp_sample "
                               "({n, false_positives, method}, n an integer from 1 and false_positives from 0) is "
                               "optional. The rule it was measured under goes in x_measured_under.",
    # v4.32: o ledger de decisões, julgado só pela forma e só no nó decision
    ("node", "x_decision"): "x_decision records a decision of the ledger, on a decision node (v4.32): decided_by (the "
                            "role or person with the authority to decide), source_url (the thread it came from), "
                            "rejected (a list of the options left out, one text per item, which can be empty), and "
                            "theme (a slug, such as auth-token-ttl, the stable name of the rule) are all required. "
                            "There is no field for what it replaces: that is the edge newer SUPERSEDES older.",
    # v4.33: o perfil de verificação, julgado só pela forma e só no nó evidence
    ("node", "x_verification"): "x_verification records a check of a delivery by an independent path, on an evidence "
                                "node (v4.33): method (how it was checked), independent_path (the other query, source "
                                "or clean-context verifier) and verdict (confirmed, diverged or unverifiable) are "
                                "required; external_truth (what it was reconciled against) is optional, and divergence "
                                "(the gap found) is required when the verdict is diverged. All are non-empty text. "
                                "Since v4.34, external_relation (third_party, organization or self) says whose the "
                                "external truth is, and unresolved_reason (non-empty text) says why the check stayed "
                                "unverifiable; it is required with an external truth and the verdict unverifiable. "
                                "Since v4.36, external_relation is required whenever external_truth is given.",
    # v4.35: o núcleo do item de tabela de preço, julgado só pela forma de quatro campos; o resto do perfil é livre
    ("node", "x_price_item"): "x_price_item is an item of a price table (v4.35): price, unit_amount and flat_amount "
                              "(also inside each item of tiers) are decimal text in quotes, in the major unit of the "
                              "currency, such as \"0.10\" or \"1250.5\", never a bare number: YAML reads 0.10 as a "
                              "binary float. The item has no ceiling of decimal places and is not rounded; rounding "
                              "belongs to billing. price_currency is the ISO 4217 code in capitals, such as BRL.",
    # v4.37: o evento externo com os nomes do núcleo do CloudEvents 1.0, julgado só quando presente (opção B da
    # decisão do perfil de evento)
    ("node", "x_event"): "x_event is an external event with the CloudEvents 1.0 core names (v4.37): id, source, "
                         "specversion and type are required, non-empty text; time (an RFC 3339 date-time in quotes, "
                         "such as \"2026-10-30T12:00:00Z\"), subject, datacontenttype and dataschema are optional, "
                         "non-empty text. Leave an absent attribute out instead of writing null. The payload (data, "
                         "data_base64) stays out of the node: point to it and hash it if needed. source is any "
                         "URI-reference, never a machine path.",
    ("edge", "x_confidence"): "x_confidence on an edge is a number from 0 to 1 (v4.11).",
    ("edge", "x_provisional"): "x_provisional on an edge is true or false (v4.11).",
    ("meta", "slug"): "slug is lowercase words joined by hyphens, like my-graph (v4.11).",
    ("meta", "x_classification"): "x_classification is the sensitivity level of the whole graph (v4.20): one slug "
                                  "(lowercase, digits, hyphen), like confidential; the levels and their order are the "
                                  "organization's, in the policy of the server that serves the graph.",
    ("node", "x_classification"): "x_classification belongs in meta (v4.20): the unit is the graph, not the node. Move "
                                  "the node to a graph of its own and declare the level in that graph's meta.",
    # v4.23: o prazo de expurgo do grafo inteiro, julgado só pela forma; o vencimento é do --due
    ("meta", "x_dispose_by"): "x_dispose_by is the date by which the whole graph is to be disposed of (v4.23): a "
                              "calendar date YYYY-MM-DD in quotes. Only its form is judged; the date coming due opens "
                              "the disposal procedure, listed by kg_validate.py --due, and no tool deletes anything.",
    ("meta", "x_dispose_basis"): "x_dispose_basis is the basis of the disposal deadline (v4.23): text that is not "
                                 "empty, such as the law, the contract, or the decision.",
    ("meta", "x_hold"): "x_hold suspends the disposal (v4.23): a map with reason (text that is not empty) and until "
                        "(the date YYYY-MM-DD when the suspension lapses).",
    ("node", "x_dispose_by"): "x_dispose_by belongs in meta (v4.23): the unit of disposal is the graph, not the node. "
                              "Move the node to a graph of its own and declare the deadline in that graph's meta.",
    ("node", "x_dispose_basis"): "x_dispose_basis belongs in meta (v4.23), next to x_dispose_by: the unit of disposal is "
                                 "the graph, not the node.",
    ("node", "x_hold"): "x_hold belongs in meta (v4.23), next to x_dispose_by: the unit of disposal is the graph, not "
                        "the node.",
    # v4.24: a trilha do rebaixamento de nível, julgada só pela forma; a queda e o aprovador são do gate
    ("meta", "x_downgrade"): "x_downgrade is the trail of the level downgrades of the whole graph (v4.24): a list that "
                             "is not empty, from the oldest to the newest, each entry a map with from and to (levels, "
                             "as slugs), reason, approved_by and ref (text that is not empty) and date (YYYY-MM-DD in "
                             "quotes). kg_gate.py --classification-downgrade asks for the entry when the level drops.",
    ("node", "x_downgrade"): "x_downgrade belongs in meta (v4.24), next to x_classification: the unit is the graph, not "
                             "the node.",
    # v4.25: o ritual do agente, julgado só pela forma; a cadência é o reverify_every e o reverify_on do nó
    ("node", "x_ritual"): "x_ritual is the agent ritual profile, on a rule or policy node (v4.25): purpose (text that is "
                          "not empty), kind (deterministic or judgment), autonomy (notify or act), and emits (the "
                          "CloudEvents type of each run, with a reverse-DNS prefix, such as "
                          "com.example.ritual.briefing.completed) are required; sources and delivery are lists of "
                          "{channel, ref} and {channel, to}, with channel a slug; promote is on_failure, on_change, or "
                          "every_run; calendar is {rrule, dtstart, tz}.",
    # v4.26: a finalidade do tratamento como ponteiro para vocabulário com versão fixada, julgada só pela forma
    ("meta", "x_processing_purpose"): "x_processing_purpose is the purpose of processing of the data the graph holds "
                                      "(v4.26): a list that is not empty of maps with ref (an https:// IRI, or the "
                                      "<path>.kg.yaml#<id> form of a node in your own vocabulary) and scheme (a slug); "
                                      "release (the https:// IRI of the dated release of the vocabulary) is required "
                                      "when ref is an IRI; label is optional text, never personal data.",
    ("node", "x_processing_purpose"): "x_processing_purpose belongs in meta (v4.26): the unit is the graph, not the "
                                      "node.",
}

# v4.67 (SAC-970): a dica por família de form.<tipo>.<escopo>.<campo>, o último passo do hint_of(), depois dos mapas
# escritos à mão. Ela lê do schema do contrato o que o campo espera (a lista do enum, o const, o tipo, os limites, o
# pattern), para não envelhecer quando o contrato muda. FAMILY_KINDS são os tipos que o passo cobre.
FAMILY_KINDS = ("required", "enum", "type", "pattern", "range", "const")
# O valor esperado de um tipo do JSON Schema, como complemento das frases abaixo.
TYPE_TEXT = {"string": "text", "integer": "a whole number", "number": "a finite number", "boolean": "true or false",
             "object": "a map (key: value)", "array": "a list", "null": "null"}
# A forma humana de um $defs do contrato com pattern: o nome do $defs é o do schema, e o texto diz a forma que o
# pattern dele cobra. Um pattern sem entrada aqui sai cru na dica.
REF_FORM = {"date": 'a real calendar date YYYY-MM-DD in quotes, such as "2026-12-08"',
            "partialDate": 'a date in quotes: YYYY, YYYY-MM, or a real calendar date YYYY-MM-DD',
            "nodeId": "a node id: a letter, then letters, digits, or _ (such as C_LOGIN_OK)",
            "externalRef": "a reference to a node of another graph, <path>.kg.yaml#<id> (or .kg.json), with the path "
                           "relative to the repository root"}
# O capítulo do manual que explica os campos de cada escopo; external_edges é a seção da aresta externa.
# O perfil gate do vendor não traz docs/ nem spec/examples/: a referência nomeia o capítulo e o caminho na release
# completa.
MANUAL_REF = {"node": "The node fields are in the kg-ssot manual, Format chapter, section Node "
                      "(docs/manual/03-format.md in the full release).",
              "edge": "The edge fields are in the kg-ssot manual, Format chapter, section Edge "
                      "(docs/manual/03-format.md in the full release).",
              "meta": "The meta fields are in the kg-ssot manual, Format chapter, section meta "
                      "(docs/manual/03-format.md in the full release).",
              "top": "The top-level keys are in the kg-ssot manual, Format chapter, section Top level "
                     "(docs/manual/03-format.md in the full release).",
              "external_edges": "The external edge fields are in the kg-ssot manual, Format chapter, section External "
                                "edge (docs/manual/03-format.md in the full release)."}


def message_of(code, json_text=False):
    """A frase humana de um código, na língua do ambiente: a específica, ou a montada da forma
    form.<tipo>.<escopo>.<campo>. json_text: o texto foi lido como .kg.json, e a frase de parse diz isso
    (JSON_MESSAGES)."""
    if json_text and code in JSON_MESSAGES:
        return _(JSON_MESSAGES[code])
    if code in MESSAGES:
        return _(MESSAGES[code])
    parts = code.split(".")
    if parts[0] == "form" and len(parts) >= 4 and parts[1] in KIND_TEXT:
        field = ".".join(parts[3:])
        scope = _(SCOPE_TEXT[parts[2]]) if parts[2] in SCOPE_TEXT else parts[2]
        return _(KIND_TEXT[parts[1]]).format(field=field, scope=scope)
    return _("Violation {code}.").format(code=code)


def _private_source_at(doc, path):
    """O provenance.source do nó em nodes[i] começa pelo marcador private-cite: (v4.22)?"""
    nodes = doc.get("nodes") if isinstance(doc, dict) and isinstance(doc.get("nodes"), list) else []
    if (isinstance(path, (list, tuple)) and len(path) >= 2 and path[0] == "nodes" and isinstance(path[1], int)
            and 0 <= path[1] < len(nodes) and isinstance(nodes[path[1]], dict)):
        prov = nodes[path[1]].get("provenance")
        source = prov.get("source") if isinstance(prov, dict) else None
        return isinstance(source, str) and source.startswith("private-cite:")
    return False


def _ritual_at(doc, path):
    """O nó em nodes[i] leva x_ritual (v4.25)?"""
    nodes = doc.get("nodes") if isinstance(doc, dict) and isinstance(doc.get("nodes"), list) else []
    return (isinstance(path, (list, tuple)) and len(path) >= 2 and path[0] == "nodes" and isinstance(path[1], int)
            and 0 <= path[1] < len(nodes) and isinstance(nodes[path[1]], dict) and "x_ritual" in nodes[path[1]])


def _node_type_at(doc, path):
    """O node_type do nó em nodes[i] (o caminho da ocorrência), ou None."""
    nodes = doc.get("nodes") if isinstance(doc, dict) and isinstance(doc.get("nodes"), list) else []
    if (isinstance(path, (list, tuple)) and len(path) >= 2 and path[0] == "nodes" and isinstance(path[1], int)
            and 0 <= path[1] < len(nodes) and isinstance(nodes[path[1]], dict)):
        node_type = nodes[path[1]].get("node_type")
        return node_type if isinstance(node_type, str) else None
    return None


@functools.lru_cache(maxsize=1)
def _contract_schemas():
    """Os schemas do contrato vigente (MUST e SHOULD), para a dica por família quando quem chama não passa os seus."""
    out = []
    for path in (CONTRACT_MUST, CONTRACT_SHOULD):
        try:
            out.append(json.loads(path.read_text(encoding="utf-8")))
        except (OSError, ValueError):
            pass
    return tuple(out)


def _schema_branches(schema, root):
    """O subschema e os que valem junto com ele: o $ref local resolvido e os ramos allOf, anyOf e oneOf. Ficam de fora
    o if, o then e o else, cuja condição a dica não avalia (juntá-los dava ao external_edges.to a forma do ramo que não
    vale), e o not, que diz o que o valor NÃO pode ser. Devolve (ramos, nomes dos $defs alcançados)."""
    out, refs, seen, stack = [], [], set(), [schema]
    while stack:
        s = stack.pop()
        if not isinstance(s, dict) or id(s) in seen:
            continue
        seen.add(id(s))
        out.append(s)
        ref = s.get("$ref")
        if isinstance(ref, str) and ref.startswith("#/"):
            target = root
            for part in ref[2:].split("/"):
                target = target.get(part) if isinstance(target, dict) else None
            if ref.startswith("#/$defs/"):
                refs.append(ref[len("#/$defs/"):])
            stack.append(target)
        for key in ("allOf", "anyOf", "oneOf"):
            if isinstance(s.get(key), list):
                stack.extend(reversed(s[key]))
    return out, refs


def _field_schemas(root, scope, names):
    """Os ramos do schema que julgam o campo names (o caminho do código, sem o escopo) e os $defs alcançados. 'item' é
    o item da lista anterior (ou o próprio nó, a aresta); 'key' é o nome de uma chave (o propertyNames)."""
    props = root.get("properties") if isinstance(root.get("properties"), dict) else {}
    lists = {"node": "nodes", "edge": "edges"}
    if scope == "top":
        current = [root]
    elif scope == "meta":
        current = [props.get("meta")]
    elif scope in lists:
        holder = props.get(lists[scope])
        current = [holder.get("items")] if isinstance(holder, dict) else []
        if names[:1] == ["item"]:  # form.type.node.item: o item da lista nodes é o próprio nó
            names = names[1:]
    else:
        return [], []
    if names == ["root"]:
        names = []
    refs = []
    for name in names:
        nxt = []
        for s in current:
            branches, _refs = _schema_branches(s, root)
            for b in branches:
                if name == "item":
                    nxt.append(b.get("items"))
                elif name == "key":
                    nxt.append(b.get("propertyNames"))
                else:
                    # o caminho do código pula os índices: um campo de item de lista (x_term.labels.literal,
                    # external_edges.to) vem dos ramos dos items
                    holders = [b] + (_schema_branches(b["items"], root)[0] if isinstance(b.get("items"), dict) else [])
                    for holder in holders:
                        sub = holder.get("properties")
                        if isinstance(sub, dict) and name in sub:
                            nxt.append(sub[name])
        current = [s for s in nxt if isinstance(s, dict)]
    out = []
    for s in current:
        branches, got = _schema_branches(s, root)
        out += branches
        refs += got
    return out, refs


def _form_text(branches, refs, root):
    """A forma que um pattern cobra: a de um $defs conhecido (REF_FORM) ou o pattern cru. Só os ramos com pattern ou
    $defs conhecido contam; None quando nenhum diz a forma."""
    defs = root.get("$defs") if isinstance(root.get("$defs"), dict) else {}
    named = [r for r in REF_FORM if r in refs]
    # um pattern escrito por extenso que é o de um $defs conhecido (o if do externalEdge) conta como o $defs; o que está
    # dentro de um $defs já nomeado (o if do partialDate, que repete o pattern do date) não conta
    inside = {id(x) for n in named if isinstance(defs.get(n), dict) for x in _schema_branches(defs[n], root)[0]}
    for b in branches:
        for name in REF_FORM:
            d = defs.get(name)
            if isinstance(d, dict) and b.get("pattern") is not None and b.get("pattern") == d.get("pattern") \
                    and name not in named and id(b) not in inside:
                named.append(name)
    if named:
        named.sort(key=list(REF_FORM).index)
        return _(", or ").join(_(REF_FORM[n]) for n in named)
    patterns = [b["pattern"] for b in branches if isinstance(b.get("pattern"), str)]
    if patterns:
        return _("text that matches the pattern {pattern}").format(pattern=patterns[0])
    return None


def _bounded_text(branches):
    """O tipo com os limites, lidos só dos ramos que têm min ou max (o range); None quando nenhum ramo tem limite ou a
    combinação de tipo e limite não tem frase."""
    bounded = [b for b in branches
               if any(isinstance(b.get(k), int) for k in ("minimum", "maximum", "minLength", "maxLength", "minItems",
                                                           "maxItems"))]
    if not bounded:
        return None
    types = [b.get("type") for b in bounded if isinstance(b.get("type"), str)] + \
            [b.get("type") for b in branches if isinstance(b.get("type"), str)]
    kind = types[0] if types else None
    lo = next((b[k] for b in bounded for k in ("minimum", "minLength", "minItems") if isinstance(b.get(k), int)), None)
    hi = next((b[k] for b in bounded for k in ("maximum", "maxLength", "maxItems") if isinstance(b.get(k), int)), None)
    if kind in ("integer", "number") and lo is not None and hi is not None:
        text = _("a whole number from {min} to {max}") if kind == "integer" else _("a number from {min} to {max}")
        return text.format(min=lo, max=hi)
    if kind == "string" and hi is not None:
        return _("text of up to {max} characters").format(max=hi)
    if kind == "string" and lo:
        return _("text that is not empty")
    if kind == "array" and lo:
        return _("a list with at least {min} item(s)").format(min=lo)
    return None


def _typed_text(branches):
    """O tipo esperado, com os limites quando o schema os dá; None sem ramo com type."""
    types = [b.get("type") for b in branches if isinstance(b.get("type"), str)]
    if not types:
        return None
    return _bounded_text(branches) or (_(TYPE_TEXT[types[0]]) if types[0] in TYPE_TEXT else None)


def _expected_text(branches, refs, root, kind="required"):
    """O que o campo espera, numa frase curta já traduzida, lida só dos ramos que julgam o tipo de regra violada
    (kind): pattern, a forma; range, os limites; type, o tipo; required, o que houver (a forma, o enum, o const, o tipo).
    None quando o schema não diz, e quem chama consulta o próximo schema."""
    if kind == "pattern":
        return _form_text(branches, refs, root)
    if kind == "range":
        return _bounded_text(branches)
    if kind == "type":
        return _typed_text(branches)
    if any(r in REF_FORM for r in refs):  # um $defs conhecido diz a forma inteira (a data, o id)
        return _form_text(branches, refs, root)
    for b in branches:
        if isinstance(b.get("enum"), list) and b["enum"]:
            return _("one of: {values}").format(values=", ".join(str(v) for v in b["enum"]))
    for b in branches:
        if "const" in b and "properties" not in b:
            return json.dumps(b["const"], ensure_ascii=False)
    return _typed_text(branches) or _form_text(branches, refs, root)


EXAMPLES_DIR = _ROOT / "spec" / "examples"


@functools.lru_cache(maxsize=32)
def _example_node(node_type):
    """O nó do tipo node_type no exemplo mínimo dele (spec/examples/<tipo>.kg.yaml), ou None sem o arquivo (o perfil
    gate do vendor não o traz) ou sem o nó."""
    try:
        text = (EXAMPLES_DIR / f"{node_type}.kg.yaml").read_text(encoding="utf-8")
    except OSError:
        return None
    _raw, doc, err = parse_v1(text)
    if err or not isinstance(doc, dict) or not isinstance(doc.get("nodes"), list):
        return None
    return next((n for n in doc["nodes"] if isinstance(n, dict) and n.get("node_type") == node_type), None)


def _example_ref(scope, node_type, names=()):
    """A frase que aponta o exemplo mínimo do tipo do nó (spec/examples/<tipo>.kg.yaml, v4.67), com o espaço que a
    separa da dica; vazia fora do escopo de nó, sem tipo conhecido, sem o arquivo do exemplo, ou quando o nó do exemplo
    não tem o campo da ocorrência (o exemplo não ensinaria o conserto)."""
    if scope != "node" or not isinstance(node_type, str) or not re.fullmatch(r"[a-z]+", node_type):
        return ""
    node = _example_node(node_type)
    if node is None:
        return ""
    cur = node
    for name in names:
        if not isinstance(cur, dict) or name not in cur:
            return ""
        cur = cur[name]
    return " " + _("A minimal valid {type} node is in spec/examples/{type}.kg.yaml in the full kg-ssot "
                   "release.").format(type=node_type)


def family_hint(code, schemas=None, node_type=None):
    """A dica gerada pela família do código form.<tipo>.<escopo>.<campo> (v4.67), lida do schema: do primeiro dos
    schemas (o MUST, depois o SHOULD) que conhece o campo. None quando o código não é da família ou o schema não diz o
    bastante (um enum sem lista, um campo que nenhum schema tem). node_type: o tipo do nó da ocorrência, quando se
    sabe; a dica de um campo de nó aponta o exemplo mínimo dele."""
    parts = code.split(".")
    if parts[0] != "form" or len(parts) < 4 or parts[1] not in FAMILY_KINDS:
        return None
    kind, scope, names = parts[1], parts[2], parts[3:]
    field = ".".join(names)
    for root in (_contract_schemas() if schemas is None else schemas):
        if not isinstance(root, dict):
            continue
        if kind == "pattern" and names[-1] == "key":  # o nome de uma chave fora da forma (o propertyNames)
            branches, _refs = _field_schemas(root, scope, names)
            forms = [b["pattern"] for b in branches if isinstance(b.get("pattern"), str) and b["pattern"] != "^x_"]
            if not forms:
                continue
            text = _("Rename the key so that its name matches {pattern}, or remove it.").format(pattern=forms[0])
        else:
            branches, refs = _field_schemas(root, scope, names)
            if not branches:
                continue
            if kind == "pattern" and any(isinstance(b.get("not"), dict) and "pattern" in b["not"] for b in branches):
                # o campo tem um pattern negado (a duração zero, o placeholder): o código não diz qual das regras
                # falhou, e a dica do pattern positivo seria cumprida pelo próprio valor; a dica é escrita à mão
                return None
            expected = _expected_text(branches, refs, root, kind)
            if kind == "required":
                if expected is None:
                    continue  # o próximo schema pode dizer o que o campo espera
                text = _('Add the field "{field}": {expected}.').format(field=field, expected=expected)
            elif kind == "enum":
                values = next((b["enum"] for b in branches if isinstance(b.get("enum"), list) and b["enum"]), None)
                if not values:
                    continue
                text = _("Use one of: {values}.").format(values=", ".join(str(v) for v in values))
            elif kind == "const":
                consts = [b["const"] for b in branches if "const" in b and "properties" not in b]
                if not consts:
                    continue
                text = _("Write {field}: {value}.").format(field=names[-1],
                                                           value=json.dumps(consts[0], ensure_ascii=False))
            elif expected is None:
                continue
            elif names[-1] == "item":
                holder = names[-2] if len(names) > 1 else {"node": "nodes", "edge": "edges"}.get(scope, scope)
                text = _('Write each item of "{list}" as {expected}.').format(list=holder, expected=expected)
            else:
                text = _('Write "{field}" as {expected}.').format(field=field, expected=expected)
                container = {b.get("type") for b in branches} & {"array", "object"}
                if kind == "type" and container and _scoped_type_shape(scope, names):
                    # o mesmo código sai de um .nan, .inf ou inteiro grande DENTRO da lista ou do mapa
                    text += " " + _("If it already is one, a value inside it is outside the JSON model: write each "
                                    "number finite and within ±9007199254740991, or as text in quotes.")
        return text + _example_ref(scope, node_type, names) + _manual_ref(scope, names)
    if kind == "required":
        return (_('Add the field "{field}".').format(field=field) + _example_ref(scope, node_type, names)
                + _manual_ref(scope, names))
    if kind == "type" and _scoped_type_shape(scope, names) and names[-1] != "item":
        # o campo sem tipo no schema (uma extensão x_, uma chave desconhecida): o form.type dele só sai do
        # _scoped_type_codes, o .nan, o .inf ou o inteiro grande
        return _('Write "{field}" as a finite number within ±9007199254740991, or as text in quotes: JSON has no '
                 '.nan or .inf, and a JS reader loses a larger integer.').format(field=field)
    return None


def _scoped_type_shape(scope, names):
    """O código form.type.<escopo>.<campo> tem a forma que o _scoped_type_codes emite (o valor fora do modelo JSON):
    um campo do topo, do meta, do nó ou da aresta, ou um campo de um objeto aninhado que o contrato define (NESTED)."""
    if len(names) == 1:
        return True
    return len(names) == 2 and names[0] in NESTED.get(scope, ())


def _manual_ref(scope, names):
    """A frase que aponta a seção do manual do escopo do código, com o espaço que a separa da dica; vazia sem seção."""
    section = "external_edges" if scope == "top" and names[:1] == ["external_edges"] else scope
    return " " + _(MANUAL_REF[section]) if section in MANUAL_REF else ""


def hint_of(code, place=None, doc=None, path=None, schemas=None):
    """A correção do código, na língua do ambiente; no integrity.orphan-node com o lugar 'nó X', a dica traz o id do
    nó. Um nó sem id ('nó #2', o índice) fica com a dica genérica: não há id para citar. O lugar segue em pt-BR (é
    vocabulário de dados). Com o documento e o caminho da ocorrência (nodes[i]), form.required.node.provenance ganha a
    dica do tipo do nó (v4.21). O nó é o do caminho, nunca o do id: com id repetido, o lugar 'nó X' é ambíguo.
    Os mapas escritos à mão valem primeiro; o último passo é a dica por família (family_hint, v4.67), lida dos schemas
    que julgaram o texto (schemas: MUST e SHOULD) ou, sem eles, dos do contrato vigente."""
    if code == "form.required.node.provenance" and doc is not None:
        node_type = _node_type_at(doc, path)
        if node_type in PROVENANCE_HINTS:
            return _(PROVENANCE_HINTS[node_type])
    if code == "form.pattern.node.provenance.source" and doc is not None and _private_source_at(doc, path):
        return _(PRIVATE_CITE_HINT)
    if code == "form.required.node.owner" and doc is not None and _ritual_at(doc, path):
        return _(RITUAL_OWNER_HINT)
    if (code == "integrity.orphan-node" and isinstance(place, str) and place.startswith("nó ")
            and not place.startswith("nó #")):
        nid = place[3:]
        return _("Every node needs at least one edge. Link {id} to another node in edges (from: {id}, to: the other "
                 "id, edge_type: TRACES_TO, SUPPORTS, or DEPENDS_ON, whichever states the relation), or remove the "
                 "node.").format(id=nid)
    if code in HINTS:
        return _(HINTS[code])
    parts = code.split(".")
    if parts[0] == "form" and len(parts) >= 4 and (parts[2], parts[3]) in PROFILE_HINTS:
        return _(PROFILE_HINTS[(parts[2], parts[3])])
    if code.startswith("form.unknown-key."):
        return _("Rename the key with the x_ prefix (an extension that readers ignore) or remove it.")
    return family_hint(code, schemas, _node_type_at(doc, path) if doc is not None else None)


# ── o --explain (4.69, SAC-1043): o código explicado sem ler arquivo ─────────────────────────────────────────────────
# A severidade de um código vem de quem o emite, a mesma separação da saída: o parse, a integridade estrutural
# (integrity_located) e a chave on reprovam (MUST); a coerência (coherence_located) e os pontos do perfil YAML avisam
# (SHOULD); o form.* vale pelo schema que tem a regra (o MUST, o SHOULD, ou os dois, quando a mesma forma reprova num
# caso e avisa noutro). Alguns códigos de integridade não saem do leitor, que não toca o disco: saem de uma ferramenta
# de corpus (CORPUS_CHECK_CODES), com o rc 1 dela.

INTEGRITY_MUST_CODES = frozenset({  # os códigos de integrity_located(), a integridade que reprova
    "integrity.duplicate-id", "integrity.dangling-from", "integrity.dangling-to", "integrity.dangling-trigger",
    "integrity.dangling-on", "integrity.dangling-external", "integrity.dangling-external-local",
    "integrity.orphan-node"})
MUST_PROFILE_CODES = frozenset({"yaml.forbidden-key-on"})  # a chave on, cobrada em code_counts()
SHOULD_PROFILE_CODES = frozenset({"yaml.unquoted-date", "yaml.unsafe-integer", "yaml.lone-surrogate",
                                  "yaml.depth-over-128"})  # warning_counts() e yaml_profile_warnings()
CORPUS_CHECK_CODES = {  # o que só uma ferramenta de corpus emite: o leitor não lê o disco
    "integrity.trace-target-missing": "kg_trace.py check",
    "integrity.trace-locator-missing": "kg_trace.py check",
    "integrity.trace-locator-unreadable": "kg_trace.py check",
    "integrity.trace-locator-out-of-range": "kg_trace.py check",
    "integrity.trace-quote-missing": "kg_trace.py check",
    "integrity.trace-sha256-mismatch": "kg_trace.py check",
    "integrity.trace-node-sha256-mismatch": "kg_trace.py check",
    "integrity.projection-id-missing": "kg_trace.py projection",
    "integrity.projection-unanchored": "kg_trace.py projection",
    "integrity.criterion-digest": "kg_criterion.py check",
    "integrity.criterion-ref-unreadable": "kg_criterion.py check",
    "integrity.criterion-malformed": "kg_criterion.py check",
}
# o exemplo de spec/examples que mostra o conserto do código; o código fora do mapa aponta o exemplo mínimo. Um mapa
# escrito à mão: derivado do schema, ele erraria em silêncio, e o teste confere que todo caminho existe
EXPLAIN_DEFAULT_EXAMPLE = "spec/examples/minimal.kg.yaml"
EXPLAIN_EXAMPLES = {
    "form.required.node.provenance": "spec/examples/evidence.kg.yaml",
    "form.pattern.node.provenance.source": "spec/examples/evidence.kg.yaml",
    "form.pattern.node.provenance.locator": "spec/examples/evidence.kg.yaml",
    "form.pattern.node.provenance.method": "spec/examples/evidence.kg.yaml",
    "form.deprecated.node.provenance.method": "spec/examples/evidence.kg.yaml",
    "integrity.testimony-in-prod": "spec/examples/evidence.kg.yaml",
    "integrity.refutes-unreconciled": "spec/examples/evidence.kg.yaml",
    "integrity.inverted-supports": "spec/examples/claim.kg.yaml",
    "form.required.node.owner": "spec/examples/policy.kg.yaml",
    "integrity.untraced-decision": "spec/examples/decision.kg.yaml",
    "integrity.bare-decision": "spec/examples/decision.kg.yaml",
    "integrity.dangling-trigger": "spec/examples/event.kg.yaml",
}
EXPLAIN_MANUAL = {"MUST": "docs/manual/09-troubleshooting.md#common-must-codes",
                  "SHOULD": "docs/manual/09-troubleshooting.md#common-should-warnings",
                  "CHECK": "docs/manual/09-troubleshooting.md#codes-from-the-corpus-checks"}
EXPLAIN_SCHEMA_VERSION = "kg-ssot.explain/1"
_FORM_VALUE_KW = {"enum": "enum", "type": "type", "pattern": "pattern", "format": "pattern", "const": "const",
                  "minimum": "range", "maximum": "range", "minLength": "range", "maxLength": "range",
                  "minItems": "range"}  # o FORM_TYPE, sem o required e o additionalProperties, que são do objeto


def _schema_form_codes(root):
    """Os códigos form.* que um schema pode emitir, no mesmo nome que form_codes() dá ao erro: (regras, objetos
    fechados). regras: código → conjunto de (condicional, assinatura), em que condicional diz se a regra mora sob um
    anyOf, oneOf, if, then, else ou not, e a assinatura é a palavra-chave com o valor dela (em JSON). Desce em
    properties, items, $ref local, allOf e nos ramos condicionais, fora o if, que é condição (o not+pattern, not+required, not {} e not+deprecated
    viram pattern, exclusive, misplaced e deprecated, como em form_codes). O objeto fechado (additionalProperties: false
    ou propertyNames) dá o prefixo form.unknown-key.<escopo>.<caminho> da chave sem x_."""
    rules, closed, seen = collections.defaultdict(set), set(), set()

    def add(kind, scope, names, cond, kw, value):
        code = f"form.{kind}.{scope}.{'.'.join(names) if names else 'root'}"
        rules[code].add((cond, kw + ":" + json.dumps(value, sort_keys=True, ensure_ascii=False)))

    def resolve(s):
        ref = s.get("$ref")
        if not (isinstance(ref, str) and ref.startswith("#/")):
            return None
        target = root
        for part in ref[2:].split("/"):
            target = target.get(part) if isinstance(target, dict) else None
        return target

    def own_values(s, scope, names, cond):
        for kw, kind in _FORM_VALUE_KW.items():
            if kw in s:
                add(kind, scope, names, cond, kw, s[kw])

    def branches(s):
        return [(resolve(s), False)] + [(b, kw != "allOf") for kw in ("allOf", "anyOf", "oneOf")
                                         for b in (s.get(kw) if isinstance(s.get(kw), list) else ())]

    def deep_values(s, scope, names, cond, depth=0):  # as palavras de valor, também atrás do $ref e do allOf
        if not isinstance(s, dict) or depth > 32:
            return
        own_values(s, scope, names, cond)
        for sub, c in branches(s):
            deep_values(sub, scope, names, cond or c, depth + 1)

    def item_values(s, scope, names, cond):  # o próprio item de lista: o campo item
        deep_values(s, scope, names + ["item"], cond)

    def walk(s, scope, names, cond=False, negated=False):
        if not isinstance(s, dict) or (id(s), scope, tuple(names), cond, negated) in seen:
            return
        seen.add((id(s), scope, tuple(names), cond, negated))
        walk(resolve(s), scope, names, cond, negated)
        if negated:
            sig = ("not", s)
            if "pattern" in s:
                add("pattern", scope, names, True, *sig)
            if "required" in s:
                add("exclusive", scope, names, True, *sig)
            if not s:
                add("misplaced", scope, names, True, *sig)
            if s.get("deprecated") is True:
                add("deprecated", scope, names, True, *sig)
            return
        own_values(s, scope, names, cond)
        if isinstance(s.get("required"), list):
            for p in s["required"]:
                if isinstance(p, str):
                    add("required", scope, names + [p], cond, "required", True)
        if isinstance(s.get("propertyNames"), dict):  # o nome fora da forma, e a chave sem x_ (a gramática fechada)
            add("pattern", scope, names + ["key"], cond, "propertyNames", s["propertyNames"])
            closed.add(f"form.unknown-key.{scope}" + "".join("." + n for n in names))
        if s.get("additionalProperties") is False:
            closed.add(f"form.unknown-key.{scope}" + "".join("." + n for n in names))
        for sub, c in branches(s)[1:]:
            walk(sub, scope, names, cond or c)
        for kw in ("then", "else"):  # o if é a condição: o erro dele nunca sai
            walk(s.get(kw), scope, names, True)
        walk(s.get("not"), scope, names, True, True)
        props = s.get("properties") if isinstance(s.get("properties"), dict) else {}
        for p, sub in props.items():
            if scope == "top" and not names and p in ("meta", "nodes", "edges"):
                deep_values(sub, "top", [p], cond)  # o tipo da própria chave do topo, e o escopo dela dentro
                if p == "meta":
                    walk(sub, "meta", [], cond)
                else:
                    scope_items(sub, "node" if p == "nodes" else "edge", cond)
                continue
            walk(sub, scope, names + [p], cond)
        if isinstance(s.get("items"), dict):
            item_values(s["items"], scope, names, cond)
            walk(s["items"], scope, names, cond)

    def scope_items(s, scope, cond, depth=0):  # a lista nodes (ou edges): o item dela é o objeto do escopo
        if not isinstance(s, dict) or depth > 32:
            return
        if isinstance(s.get("items"), dict):
            item_values(s["items"], scope, [], cond)
            walk(s["items"], scope, [], cond)
        for sub, c in branches(s):
            scope_items(sub, scope, cond or c, depth + 1)

    walk(root, "top", [])
    return {k: frozenset(v) for k, v in rules.items()}, frozenset(closed)


@functools.lru_cache(maxsize=1)
def _contract_form_codes():
    """As regras form.* do MUST e do SHOULD do contrato vigente: ((regras, fechados) do MUST, idem do SHOULD)."""
    out = []
    for path in (CONTRACT_MUST, CONTRACT_SHOULD):
        try:
            out.append(_schema_form_codes(json.loads(path.read_text(encoding="utf-8"))))
        except (OSError, ValueError):
            out.append(({}, frozenset()))
    return tuple(out)


def code_levels(code):
    """Os níveis em que este leitor emite o código: ('MUST',), ('SHOULD',), ('MUST', 'SHOULD') quando a mesma forma
    reprova num caso e avisa noutro, ('CHECK',) quando só uma ferramenta de corpus o emite, ou () para o código que
    nenhuma camada conhece."""
    if code in CORPUS_CHECK_CODES:
        return ("CHECK",)
    if code.startswith("parse."):
        return ("MUST",) if code in MESSAGES else ()
    if code in MUST_PROFILE_CODES:
        return ("MUST",)
    if code in SHOULD_PROFILE_CODES:
        return ("SHOULD",)
    if code.startswith("integrity."):
        if code in INTEGRITY_MUST_CODES:
            return ("MUST",)
        return ("SHOULD",) if code in MESSAGES else ()
    if not code.startswith("form."):
        return ()
    (must_rules, must_closed), (should_rules, should_closed) = _contract_form_codes()
    parts = code.split(".")
    levels = []
    if parts[1] == "unknown-key" and len(parts) >= 4:
        # a chave sem x_ num objeto fechado; fechado no MUST, o aviso do SHOULD no mesmo caminho é descartado
        # (warning_counts), e o código só reprova
        container = ".".join(parts[:-1])
        return ("MUST",) if container in must_closed else ("SHOULD",) if container in should_closed else ()
    must = must_rules.get(code, frozenset())
    should = should_rules.get(code, frozenset())
    if must or (parts[1] == "type" and len(parts) >= 4 and parts[2] in ("top", "meta", "node", "edge")
                and _scoped_type_shape(parts[2], parts[3:])):
        levels.append("MUST")  # a regra do MUST, ou o .nan, o .inf e o inteiro grande do .kg.json (non_finite_codes)
    # a regra do SHOULD que repete uma regra incondicional do MUST nunca sai: o aviso no mesmo caminho é descartado
    unconditional = {sig for cond, sig in must if not cond}
    if any(sig not in unconditional for _cond, sig in should):
        levels.append("SHOULD")
    return tuple(levels)


def explain(code):
    """A explicação de um código, sem ler arquivo: {code, severity, emitted_by, message, hint, example_path, manual},
    ou None para o código desconhecido. severity é 'MUST', 'SHOULD', 'MUST or SHOULD' ou 'CHECK' (só uma ferramenta de
    corpus o emite, com o rc 1 dela, e emitted_by a nomeia)."""
    levels = code_levels(code)
    if not levels:
        return None
    severity = " or ".join(levels)
    tool = CORPUS_CHECK_CODES.get(code)
    manual = EXPLAIN_MANUAL["CHECK" if tool else "MUST" if "MUST" in levels else "SHOULD"]
    return {"code": code, "severity": severity, "emitted_by": tool or "kg_validate.py",
            "message": message_of(code), "hint": hint_of(code),
            "example_path": EXPLAIN_EXAMPLES.get(code, EXPLAIN_DEFAULT_EXAMPLE), "manual": manual}


def explain_lines(info):
    """A forma humana do --explain."""
    out = [info["code"], "  " + _("severity: {severity}").format(severity=info["severity"])]
    if info["severity"] == "MUST or SHOULD":
        out.append("  " + _("(the same form fails in one case and warns in another: the --where output says which)"))
    out.append("  " + _("emitted by: {tool}").format(tool=info["emitted_by"]))
    out.append("  " + _("what it means: {message}").format(message=info["message"]))
    if info["hint"]:
        out.append("  " + _("how to fix: {hint}").format(hint=info["hint"]))
    out.append("  " + _("example: {path}").format(path=info["example_path"]))
    out.append("  " + _("manual: {path}").format(path=info["manual"]))
    return out


def occurrences(text, validator, should_validator=None, corpus=None):
    """As ocorrências de where() com o caminho no documento e a linha do YAML: [(nível, código, lugar, caminho)].

    O caminho vem do erro do schema quando existe (aponta o campo: nodes[7].provenance.method); senão, do lugar
    legível ('nó X' → nodes[i]). Os códigos são exatamente os de where()."""
    raw, doc, parse_code = parse_v1(text)
    if parse_code:
        return [("MUST", parse_code, "arquivo", [])]
    out, must = [], set()
    for err in validator.iter_errors(doc):
        path = list(err.absolute_path)
        for code in form_codes(err):
            out.append(("MUST", code, schema_place(doc, path), path))
            must.add((code, tuple(path)))
    typed = non_finite_codes(doc) | (unsafe_integer_codes(doc) if isinstance(text, JsonText) else set())
    out += [("MUST", code, "arquivo", []) for code in sorted(typed)]
    out += [("MUST", code, place, place_path(doc, place))
            for code, place in integrity_located(doc, refs=("trigger", "on"), corpus=corpus)]
    out += [("MUST", "yaml.forbidden-key-on", place, place_path(doc, place) + ["on"])
            for e, place in _located(doc, "edges") if "on" in e]
    if should_validator is not None:
        for err in should_validator.iter_errors(doc):
            path = list(err.absolute_path)
            out += [("SHOULD", code, schema_place(doc, path), path) for code in form_codes(err)
                    if (code, tuple(path)) not in must]
        if _has_unquoted_date(raw):
            out.append(("SHOULD", "yaml.unquoted-date", "arquivo", []))
        out += [("SHOULD", code, "arquivo", []) for code in yaml_profile_warnings(text, raw)]
        out += [("SHOULD", code, place, place_path(doc, place)) for code, place in coherence_located(doc, corpus)]
    return out


STRICT_PROFILES = _ROOT / "spec" / "kg-strict-profiles.json"


@functools.lru_cache(maxsize=1)
def strict_profile_codes():
    """Os códigos SHOULD que algum perfil estrito cobra (spec/kg-strict-profiles.json, os touched_codes de cada perfil):
    a saída humana mostra a dica deles também no SHOULD (v4.67). Um mapa que não se lê dá o conjunto vazio: a dica é
    ajuda, e o julgamento do perfil é do kg_gate.py, que recusa o mapa quebrado."""
    try:
        data = json.loads(STRICT_PROFILES.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return frozenset()
    profiles = data.get("profiles") if isinstance(data, dict) else None
    return frozenset(c for prof in (profiles.values() if isinstance(profiles, dict) else ())
                     if isinstance(prof, dict) and isinstance(prof.get("touched_codes"), list)
                     for c in prof["touched_codes"] if isinstance(c, str))


def _schemas_of(*validators):
    """Os schemas dos validadores que julgaram o texto, na ordem (o MUST, depois o SHOULD), para a dica por família."""
    return tuple(v.schema for v in validators if v is not None and isinstance(getattr(v, "schema", None), dict))


def _is_node_form(code):
    """O código é form.<tipo>.node.<campo>, a forma de um campo de nó?"""
    parts = code.split(".")
    return len(parts) >= 4 and parts[0] == "form" and parts[2] == "node"


def _hint_doc(text, found):
    """O documento para a dica que depende do nó: a do tipo (form.required.node.provenance), a do marcador privado
    (form.pattern.node.provenance.source, v4.22) e a do dono do ritual (form.required.node.owner, v4.25). Só quando
    uma delas ocorre, porque o parse custa."""
    # v4.67: também a de um campo de nó, que aponta o exemplo mínimo do tipo do nó
    if not any(item[1] in ("form.required.node.provenance", "form.pattern.node.provenance.source",
                           "form.required.node.owner") or _is_node_form(item[1]) for item in found):
        return None
    _raw, doc, parse_code = parse_v1(text)
    return None if parse_code or not isinstance(doc, dict) else doc


def verdict(text, validator, should_validator=None, corpus=None, source=None, limit=50):
    """O veredito estruturado de um grafo (formato kg-ssot.verdict/1, JSON Schema em spec/verdict.schema.json).

    verdict é PASS sem MUST e FAIL com qualquer MUST (um arquivo que não parseia reprova com parse.*, como na suíte).
    summary conta TODAS as ocorrências por nível e código; occurrences traz até `limit`, com truncated e total."""
    occ = occurrences(text, validator, should_validator, corpus)
    tree = (json_lines(text) if isinstance(text, JsonText) else yaml_lines(text)) if occ else None
    parse_line = parse_error_line(text) if occ and occ[0][1].startswith("parse.") else None
    summary = {"MUST": collections.Counter(), "SHOULD": collections.Counter()}
    for level, code, _, _ in occ:
        summary[level][code] += 1
    items = []
    doc = _hint_doc(text, occ)
    schemas = _schemas_of(validator, should_validator)
    for level, code, place, path in occ[:limit]:
        item = {"level": level, "code": code, "place": place, "path": path_text(path),
                "line": (parse_line if code.startswith("parse.") else line_of(tree, path) if tree is not None and path
                         else None),
                "message": message_of(code, isinstance(text, JsonText))}
        hint = hint_of(code, place, doc, path, schemas)
        if hint:
            item["hint"] = hint
        items.append(item)
    return {"source": source, "verdict": "FAIL" if summary["MUST"] else "PASS",
            "summary": {k: dict(sorted(v.items())) for k, v in summary.items()},
            "occurrences": items, "total": len(occ), "truncated": len(occ) > limit}


def contract_info(must_path, should_path):
    """De onde veio o julgamento: os caminhos do contrato, o sha256 de cada um e a release que o leitor carrega."""
    def sha(p):
        return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest() if p else None
    home = _ROOT
    release = None
    try:
        release = json.loads((home / "spec" / "release.json").read_text(encoding="utf-8")).get("tag")
    except (OSError, ValueError):
        pass

    def rel(p):
        if not p:
            return None
        try:
            return pathlib.Path(p).resolve().relative_to(home).as_posix()
        except ValueError:
            return pathlib.Path(p).name
    return {"must": rel(must_path), "should": rel(should_path), "release": release,
            "sha256": {"must": sha(must_path), "should": sha(should_path)}}


@functools.lru_cache(maxsize=8)
def _validator_at(path):
    with open(path, encoding="utf-8") as fh:
        return make_validator(json.load(fh))


class JudgeCache:
    """O que judge() já calculou num processo, para não julgar de novo o mesmo texto contra o mesmo corpus.

    Duas tabelas LRU com até maxsize entradas cada:
      - os fatos de um texto (text_facts), pelo tipo e pelo sha256 do texto: os ids que o corpus indexa e as pontas
        externas que o veredito confere;
      - o relatório de um texto, por tudo de que o veredito depende: o sha256 e o tipo do texto, o sha256 dos dois
        schemas, o limit, a língua das mensagens, se há corpus e, para cada ponta externa, se o id existe nele.
    Trocar o contrato, a língua ou o alvo de uma ponta muda a chave, e o texto é julgado de novo. O relatório guardado
    é copiado na saída, e quem o recebe pode alterá-lo. hits e misses contam os relatórios. As tabelas têm trava
    própria: o servidor MCP compartilha o armazém, e o cache dele, entre as threads."""

    def __init__(self, maxsize=4096):
        self.maxsize = maxsize
        self._guard = threading.Lock()
        self._facts = collections.OrderedDict()
        self._reports = collections.OrderedDict()
        self.hits = self.misses = 0

    def _get(self, table, key):
        with self._guard:
            value = table.get(key)
            if value is not None:
                table.move_to_end(key)
            return value

    def _put(self, table, key, value):
        with self._guard:
            table[key] = value
            table.move_to_end(key)
            while len(table) > self.maxsize:
                table.popitem(last=False)

    @staticmethod
    def _text_key(text):
        return isinstance(text, JsonText), hashlib.sha256(text.encode("utf-8", "surrogatepass")).hexdigest()

    def facts(self, text):
        """text_facts(text), guardado."""
        key = self._text_key(text)
        value = self._get(self._facts, key)
        if value is None:
            value = text_facts(text)
            self._put(self._facts, key, value)
        return value

    def report_key(self, text, contract, corpus, limit):
        ends = self.facts(text)[1]
        resolved = None if corpus is None else tuple(nid in corpus.get(path, ()) for path, nid in ends)
        return (self._text_key(text), contract["sha256"]["must"], contract["sha256"]["should"], limit,
                kg_i18n.language(), kg_i18n.machine_active(), resolved)

    def report(self, key):
        value = self._get(self._reports, key)
        with self._guard:
            if value is None:
                self.misses += 1
                return None
            self.hits += 1
        return json.loads(value)

    def keep(self, key, report):
        self._put(self._reports, key, json.dumps(report))


def judge(sources, schema=CONTRACT_MUST, should_schema=None, corpus=None, limit=50, cache=None):
    """O documento kg-ssot.verdict/1 inteiro para [(source, text), ...]: o que o CLI imprime com --format json, como
    biblioteca (o armazém em kg_store.py e quem adota chamam isto em vez de raspar o stdout). corpus é o índice de
    corpus_index()/index_texts(), ou None. cache (JudgeCache) reaproveita o relatório de um texto já julgado com as
    mesmas dependências; o resultado é o mesmo sem ele. Schema ilegível sobe OSError/ValueError: é entrada quebrada
    de quem chama."""
    should_schema = should_schema or should_for(schema)
    validator = _validator_at(str(schema))
    should_v = _validator_at(str(should_schema)) if should_schema else None
    contract = contract_info(schema, should_schema)
    reports = []
    for name, text in sources:
        key = cache.report_key(text, contract, corpus, limit) if cache is not None else None
        r = cache.report(key) if key is not None else None
        if r is None:
            r = verdict(text, validator, should_v, corpus, source=None, limit=limit)
            r["external_checked"] = corpus is not None or not uses_external(text)
            if key is not None:
                cache.keep(key, r)
        r["source"] = name
        reports.append(r)
    return {"schema_version": VERDICT_SCHEMA_VERSION, "contract": contract, "results": reports}


def load_sources(args):
    if args.git:
        names = [l.strip() for l in open(args.list) if l.strip()]
        for name in names:
            text = subprocess.run(["git", "-C", args.git, "show", f"{args.rev}:{name}"],
                                  capture_output=True, text=True, check=True).stdout
            yield name, as_source(name, text)
    else:
        for name in args.files:
            if name == "-":
                stream = getattr(sys.stdin, "buffer", None)  # UTF-8 inválido é UnicodeDecodeError: rc 2
                text = stream.read().decode("utf-8") if stream is not None else sys.stdin.read()
                yield "-", JsonText(text) if args.stdin_format == "json" else text  # o stdin não tem extensão
                continue
            with open(name, encoding="utf-8") as fh:
                yield name, as_source(name, fh.read())


DURATION = re.compile(r"^P(?:([0-9]+)Y)?(?:([0-9]+)M)?(?:([0-9]+)W)?(?:([0-9]+)D)?$")  # o pattern do SHOULD, sem hora
ISO_DATE = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}")  # só AAAA-MM-DD: o fromisoformat aceitaria também 2026-W43-1


def parse_duration(value):
    """(anos, meses, semanas, dias) de uma duração ISO 8601 só com data (P3M, P1Y2W), ou None fora da forma ou
    zerada (P0D venceria no próprio dia do carimbo, para sempre; o SHOULD também a alerta)."""
    m = DURATION.fullmatch(value) if isinstance(value, str) else None
    if not m or not any(m.groups()):
        return None
    out = tuple(int(g or 0) for g in m.groups())
    return out if any(out) else None


def iso_date(value):
    """A data de um texto AAAA-MM-DD, ou None."""
    try:
        return datetime.date.fromisoformat(value) if isinstance(value, str) and ISO_DATE.fullmatch(value) else None
    except ValueError:
        return None


def add_duration(day, duration):
    """day somado à duração: anos e meses pelo calendário (o dia passa para o último do mês quando não existe, como
    31 de janeiro + P1M = 28 ou 29 de fevereiro), depois semanas e dias."""
    years, months, weeks, days = duration
    total = day.month - 1 + months + 12 * years
    year, month = day.year + total // 12, total % 12 + 1
    if year > datetime.MAXYEAR:
        raise OverflowError("a data passa do ano 9999")
    last = calendar.monthrange(year, month)[1]
    return datetime.date(year, month, min(day.day, last)) + datetime.timedelta(weeks=weeks, days=days)


def _as_date(value):
    if isinstance(value, datetime.datetime):
        return value.date()
    if isinstance(value, datetime.date):
        return value
    return iso_date(value)


# o error do broken quando a raiz não é mapa: dado do kg-ssot.due/1 (fica em pt-BR); due_lines o traduz na linha humana
ROOT_NOT_MAP = "a raiz não é um mapa"


def cadence_subjects(n):
    """O que tem cadência num nó: o próprio nó (verified_at + reverify_every) e, desde o v4.11, os perfis canônicos:
    cada sinônimo do x_term que não está aposentado (verified_at + reverify_every), o x_mirror (synced_at +
    resync_every) e o x_doc_cycle (checked_at + recheck_every). Itens (subject, detail, carimbo, cadência); o subject do
    nó é None, para a entrada dele ficar exatamente como no kg-ssot.due/1 de antes."""
    yield None, None, n.get("verified_at"), n.get("reverify_every")
    term = n.get("x_term")
    labels = term.get("labels") if isinstance(term, dict) else None
    for lab in labels if isinstance(labels, list) else []:
        if (isinstance(lab, dict) and "reverify_every" in lab and lab.get("retired", False) is False
                and lab.get("status", "current") == "current"):
            detail = lab.get("literal") if isinstance(lab.get("literal"), str) else ""
            yield "x_term.label", detail, lab.get("verified_at"), lab.get("reverify_every")
    for key, subject, stamp, every, ref in (("x_mirror", "x_mirror", "synced_at", "resync_every", "ref"),
                                            ("x_doc_cycle", "x_doc_cycle", "checked_at", "recheck_every", "ref")):
        obj = n.get(key)
        if isinstance(obj, dict) and every in obj:
            detail = obj.get(ref) if isinstance(obj.get(ref), str) else ""
            yield subject, detail, obj.get(stamp), obj.get(every)


def due_report(sources, as_of):
    """O relatório de vencimento (v4.8), fora do veredito: {as_of, due, unstamped, event, broken}. due: o nó com
    reverify_every válido cujo verified_at + a cadência é igual ou anterior a as_of; unstamped: cadência válida sem
    verified_at legível; event: só reverify_on; broken: o arquivo que não parseia. A cadência fora da forma não entra
    (o SHOULD já alerta form.pattern.node.reverify_every). Desde o v4.11 entram também os perfis com cadência
    (cadence_subjects): a entrada deles leva subject e detail, e a do nó segue sem essas chaves. Desde o v4.23, o
    prazo de expurgo do grafo inteiro (_dispose_entries): dispose, dispose_held, dispose_malformed e dispose_conflict,
    só com conteúdo."""
    out = {"as_of": as_of.isoformat(), "due": [], "unstamped": [], "event": [], "broken": []}
    for name, text in sources:
        _, doc, err = parse_v1(text)
        if err or not isinstance(doc, dict):
            out["broken"].append({"file": name, "error": str(err or ROOT_NOT_MAP)})
            continue
        nodes = doc.get("nodes") if isinstance(doc.get("nodes"), list) else []
        for n in nodes:
            if not isinstance(n, dict) or n.get("id") is None:
                continue
            nid = str(n["id"])
            for subject, detail, stamp, every in cadence_subjects(n):
                extra = {} if subject is None else {"subject": subject, "detail": detail}
                duration = parse_duration(every)
                if duration is None:
                    if subject is None and isinstance(n.get("reverify_on"), str) and n["reverify_on"].strip():
                        out["event"].append({"file": name, "id": nid, "reverify_on": n["reverify_on"]})
                    continue
                stamped = _as_date(stamp)
                if stamped is None:
                    out["unstamped"].append({"file": name, "id": nid, "reverify_every": every, **extra})
                    continue
                try:
                    due_on = add_duration(stamped, duration)
                except (OverflowError, ValueError):
                    continue  # vence depois do ano 9999: não vence na data pedida
                if due_on <= as_of:
                    on = n.get("reverify_on") if subject is None and isinstance(n.get("reverify_on"), str) else None
                    out["due"].append({"file": name, "id": nid, "verified_at": stamped.isoformat(),
                                       "reverify_every": every, "due_on": due_on.isoformat(),
                                       "days_late": (as_of - due_on).days, "reverify_on": on, **extra})
        _dispose_entries(out, name, doc, nodes, as_of)
    return out


# o espaço do \s do ECMA-262, o mesmo da classe do SHOULD no x_dispose_basis e no x_hold.reason (v4.23)
BLANK = re.compile("[\t\n\u000b\f\r \u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]*")


def _declared(value):
    """O texto declarado, ou None quando falta, não é texto ou é só espaço (inclusive o Unicode): a saída humana diz
    "não declarada" em vez de imprimir um branco."""
    return value if isinstance(value, str) and not BLANK.fullmatch(value) else None


def _report_text(value):
    """O valor como texto para o relatório: o próprio texto, ou o JSON do valor que não é texto."""
    return value if isinstance(value, str) else json.dumps(value, ensure_ascii=False, default=str)


def _dispose_entries(out, name, doc, nodes, as_of):
    """O prazo de expurgo do grafo inteiro (v4.23), fora do veredito. Com meta.x_dispose_by numa data válida igual ou
    anterior a as_of, o grafo entra em dispose; com um x_hold cujo until é válido e igual ou posterior a as_of (a
    suspensão vigente), entra em dispose_held. O x_hold vencido, ou sem until legível, não suspende: a entrada vai a
    dispose (com hold_expired_on quando o until era legível, e hold_unreadable quando o x_hold existe e o until não se
    lê, para a suspensão quebrada não sumir). O x_dispose_by fora da forma entra em dispose_malformed, com o valor como
    texto: o prazo não é medido, e o relatório o diz em vez de calar (o SHOULD também alerta). Com a chave x_dispose_by no meta, todo nó com retain_for entra em dispose_conflict, a decidir pelo dono:
    o relatório não calcula vigência, porque o retain_for não diz de onde conta. As listas só saem com conteúdo, para
    o relatório de um grafo sem o perfil ficar igual ao de antes. O relatório nunca apaga nada."""
    meta = doc.get("meta")
    if not isinstance(meta, dict) or "x_dispose_by" not in meta:
        return
    raw = meta["x_dispose_by"]
    for n in nodes:
        if isinstance(n, dict) and n.get("id") is not None and "retain_for" in n:
            out.setdefault("dispose_conflict", []).append({"file": name, "id": str(n["id"]),
                                                           "retain_for": _report_text(n["retain_for"]),
                                                           "dispose_by": _report_text(raw)})
    dispose_by = _as_date(raw)
    if dispose_by is None:
        out.setdefault("dispose_malformed", []).append({"file": name, "dispose_by": _report_text(raw)})
        return
    if dispose_by > as_of:
        return
    basis = meta.get("x_dispose_basis")
    entry = {"file": name, "dispose_by": dispose_by.isoformat(), "days_late": (as_of - dispose_by).days,
             "basis": basis if isinstance(basis, str) else None}
    hold = meta.get("x_hold")
    until = _as_date(hold.get("until")) if isinstance(hold, dict) else None
    if until is not None and until >= as_of:
        reason = hold.get("reason")
        out.setdefault("dispose_held", []).append({**entry, "hold_reason": reason if isinstance(reason, str) else None,
                                                   "hold_until": until.isoformat()})
        return
    if until is not None:
        entry["hold_expired_on"] = until.isoformat()
    elif "x_hold" in meta:
        entry["hold_unreadable"] = True
    out.setdefault("dispose", []).append(entry)


def _subject(d):
    """O id do nó, e o perfil com o detalhe quando a entrada é de um perfil (v4.11): T_GTIN x_term.label "EAN"."""
    return d["id"] if "subject" not in d else f'{d["id"]} {d["subject"]} "{d["detail"]}"'


def due_lines(rep):
    lines = []
    # os rótulos da primeira coluna alinhados pelo mais largo na língua do ambiente
    labels = {"due": _("DUE"), "unstamped": _("UNSTAMPED"), "event": _("BY EVENT"), "broken": _("UNREADABLE")}
    w = max(len(v) for v in labels.values()) + 1
    for d in rep["due"]:
        late = (_(" ({n} days late)").format(n=d["days_late"]) if d["days_late"] else _(" (on the date)"))
        if d.get("subject") == "x_mirror":
            when = _("synced on {verified_at}, every {every}, due on {due_on}")
        elif d.get("subject") == "x_doc_cycle":
            when = _("checked on {verified_at}, every {every}, due on {due_on}")
        else:
            when = _("verified on {verified_at}, every {every}, due on {due_on}")
        lines.append(f"{labels['due']:<{w}} {d['file']}  {_subject(d)}: "
                     + when.format(verified_at=d["verified_at"], every=d["reverify_every"], due_on=d["due_on"]) + late)
    for d in rep["unstamped"]:
        lines.append(f"{labels['unstamped']:<{w}} {d['file']}  {_subject(d)}: "
                     + {"x_mirror": _("cadence {every} without synced_at"),
                        "x_doc_cycle": _("cadence {every} without checked_at")}.get(
                         d.get("subject"), _("cadence {every} without verified_at")).format(every=d["reverify_every"]))
    for d in rep["event"]:
        lines.append(f"{labels['event']:<{w}} {d['file']}  {d['id']}: {d['reverify_on']}")
    for d in rep["broken"]:
        error = _("the root is not a map") if d["error"] == ROOT_NOT_MAP else d["error"]
        lines.append(f"{labels['broken']:<{w}} {d['file']}: {error}")
    lines.append(_("· on {as_of}: {due} due, {unstamped} unstamped, {event} by event; the report does not change the "
                   "verdict").format(as_of=rep["as_of"], due=len(rep["due"]), unstamped=len(rep["unstamped"]),
                                     event=len(rep["event"])))
    lines.extend(dispose_lines(rep))
    return lines


def dispose_lines(rep):
    """As linhas do prazo de expurgo (v4.23), só quando o relatório tem alguma: o grafo de antes sai igual."""
    disp, held, conflict = rep.get("dispose", []), rep.get("dispose_held", []), rep.get("dispose_conflict", [])
    malformed = rep.get("dispose_malformed", [])
    if not (disp or held or conflict or malformed):
        return []
    labels = {"dispose": _("DISPOSAL DUE"), "held": _("DISPOSAL HELD"), "conflict": _("CONFLICT"),
              "malformed": _("DISPOSAL UNREADABLE")}
    w = max(len(v) for v in labels.values()) + 1
    lines = []
    for d in disp:
        late = (_(" ({n} days late)").format(n=d["days_late"]) if d["days_late"] else _(" (on the date)"))
        text = _("dispose by {date}, basis: {basis}").format(
            date=d["dispose_by"], basis=_declared(d["basis"]) or _("not declared")) + late
        if "hold_expired_on" in d:
            text += _("; the hold lapsed on {date}").format(date=d["hold_expired_on"])
        if d.get("hold_unreadable"):
            text += _("; x_hold cannot be read (its until is not a YYYY-MM-DD date), so it does not suspend")
        lines.append(f"{labels['dispose']:<{w}} {d['file']}: {text}")
    for d in held:
        lines.append(f"{labels['held']:<{w}} {d['file']}: " + _("dispose by {date}, held until {until}: {reason}").format(
            date=d["dispose_by"], until=d["hold_until"],
            reason=_declared(d["hold_reason"]) or _("not declared")))
    for d in malformed:
        lines.append(f"{labels['malformed']:<{w}} {d['file']}: " + _(
            "x_dispose_by {value} is not a YYYY-MM-DD date: the deadline is not measured").format(value=d["dispose_by"]))
    for d in conflict:
        lines.append(f"{labels['conflict']:<{w}} {d['file']}  {d['id']}: " + _(
            "retain_for {retain_for} in a graph with x_dispose_by {dispose_by}: the owner decides, the report does not "
            "compute which one prevails").format(retain_for=d["retain_for"], dispose_by=d["dispose_by"]))
    lines.append(_("· disposal: {due} due, {held} held, {malformed} unreadable, {conflict} conflict(s) with retain_for; "
                   "the date opens the disposal procedure, and no tool deletes anything").format(
                       due=len(disp), held=len(held), malformed=len(malformed), conflict=len(conflict)))
    return lines


def summarize(results):
    total = len(results)
    parse_ok = [r for r in results if r["parse"] is None]
    schema_ok = [r for r in parse_ok if not r["schema"]]
    full_ok = [r for r in schema_ok if not r["integrity"]]
    occurrences, files_hit, sole = collections.Counter(), collections.Counter(), collections.Counter()
    for r in parse_ok:
        classes = set(r["schema"])
        occurrences.update(r["schema"])
        files_hit.update(classes)
        if len(classes) == 1:
            sole[next(iter(classes))] += 1
    return {
        "files": total,
        "parse_pass": len(parse_ok),
        "schema_pass": len(schema_ok),
        "schema_and_integrity_pass": len(full_ok),
        "classes": [{"class": c, "files": files_hit[c], "occurrences": occurrences[c],
                     "unlocks_if_relaxed_alone": sole[c]}
                    for c, _ in sorted(files_hit.items(), key=lambda kv: (-kv[1], kv[0]))],
        "integrity": collections.Counter(i for r in results for i in r["integrity"]),
    }


def should_for(schema_path):
    """O SHOULD que acompanha um MUST: o vizinho <nome>.should.schema.json, se existe; senão, nenhum."""
    path = pathlib.Path(schema_path)
    if path.resolve() == CONTRACT_MUST.resolve():
        return CONTRACT_SHOULD
    if path.name.endswith(".schema.json") and not path.name.endswith(".should.schema.json"):
        sibling = path.with_name(path.name[:-len(".schema.json")] + ".should.schema.json")
        if sibling.is_file():
            return sibling
    return None


def fmt_counts(counter):
    return " · ".join(f"{c} ×{n}" for c, n in sorted(counter.items()))


def report(name, must, should, json_text=False):
    """As linhas humanas de um arquivo: veredito, códigos MUST e avisos SHOULD com contagem. Num .kg.json que não
    parseia, uma linha a mais diz que o texto foi lido como JSON (o código de parse é o mesmo do YAML)."""
    fail, ok = _("FAIL"), _("PASS")
    lines = [f"{fail if must else ok:<{max(len(fail), len(ok))}} {name}"]
    if must:
        lines.append(f"  MUST   {fmt_counts(must)}")
        parse = [c for c in must if c.startswith("parse.")]
        if json_text and parse:
            lines.append(f"  JSON   {message_of(parse[0], True)}")
    if should:
        lines.append(f"  SHOULD {fmt_counts(should)}")
    return lines


def spike_summary(s):
    lines = [_("files: {files}  parse: {parse}  schema: {schema}  schema+integrity: {full}").format(
        files=s["files"], parse=s["parse_pass"], schema=s["schema_pass"], full=s["schema_and_integrity_pass"])]
    for c in s["classes"][:25]:
        lines.append("  " + _("{files} files  {occurrences} occurrences  +{alone} alone  {cls}").format(
            files=f"{c['files']:4d}", occurrences=f"{c['occurrences']:6d}", alone=f"{c['unlocks_if_relaxed_alone']:<3d}",
            cls=c["class"]))
    for k, v in s["integrity"].items():
        lines.append("  " + _("integrity {code}: {n}").format(code=k, n=v))
    return lines


def _utf8_stdio():
    """A saída que vai para pipe ou arquivo sai em UTF-8 (no Windows, o padrão seria cp1252, que derruba o ✓ e entrega
    a quem consome o JSON outra codificação); no terminal, fica a do console, trocando o caractere que ela não tem."""
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            try:
                tty = stream.isatty()
            except ValueError:
                continue
            if tty:
                stream.reconfigure(errors="replace")
            else:
                stream.reconfigure(encoding="utf-8", errors="replace")


# O texto do --help (o docstring do módulo fica em pt-BR, regra do repo; este é a fonte em inglês da saída humana).
DESCRIPTION = """NEUTRAL reference reader of the .kg.yaml: validates graphs against a JSON Schema.

It depends only on Python 3, PyYAML, and jsonschema, and on no agent harness. It is also the instrument of the
measurement that gave rise to the contract (the "spike", options --spike and --json).

Layers measured per file:
  1. parse     — valid YAML, a single document, the root is a map;
  2. schema    — the canonical JSON (dates in ISO, keys as strings) meets the schema;
  3. integrity — unique ids, edges with no orphan end, and no node of degree 0 (what JSON Schema cannot reach).

Human output: per file, the verdict and the codes, in the SAME vocabulary as the gate (kg_gate.py) and the
conformance suite (parse.*, form.*, integrity.*, yaml.*), with the occurrence count:
  FAIL <file>   MUST  form.required.node.provenance ×33 · yaml.forbidden-key-on ×7
                SHOULD form.required.node.verified_at ×33
  PASS <file>   (SHOULD only warns, it does not fail)
Without --schema, the contract is the current one and the warnings come from its SHOULD schema. With --schema S, the
SHOULD schema is --should-schema, or the sibling S.should.schema.json when it exists, or none.

A .kg.json (the same data model in JSON) is read by the JSON parser in the contract profile (RFC 8259 and I-JSON): a
*.json file is read as JSON, and '-' follows --stdin-format yaml|json.

--corpus DIR enables the check of the external end of external_edges against the graphs under DIR.
--due YYYY-MM-DD replaces the verdict with the due report: nodes whose verified_at plus the reverify_every cadence
has passed on the date, nodes with a cadence and no stamp, and nodes with only reverify_on. It never changes the
verdict: rc is 0, or 2 on broken input. With --format json, the report uses the kg-ssot.due/1 format. Since v4.23,
it also lists the disposal deadline of the whole graph (meta.x_dispose_by): the one that came due, the one held by an
x_hold in force and, in a graph with x_dispose_by, every node with retain_for as a conflict for the owner to decide,
without computing which one prevails. The date opens the disposal procedure; nothing is deleted.
--rituals WHEN replaces the verdict with the rhythm report: per owner, each ritual (a node with x_ritual) with an
open failure, never run, late (by the cadence or by the calendar), by event only, or on time. WHEN is a date
YYYY-MM-DD (the end of the day, in the time zone of each ritual) or an RFC 3339 date-time with an offset. --runs FILE
(repeatable) reads the executor's run log (CloudEvents 1.0, one per run), and --grace PT30M gives the executor's
slack. The calendar is expanded only with the rituals extra (python-dateutil). It never changes the verdict: rc is 0,
or 2 on broken input. With --format json, the report uses the kg-ssot.rituals/1 format.
--where adds, per file, one line per occurrence with the node or edge.
--explain CODE explains one code without reading any file: the severity (MUST, SHOULD, both, or CHECK when only a
corpus tool emits it), the fix, the example in spec/examples, and the manual section; with --format json, the
kg-ssot.explain/1 object. It takes no file and no other mode: mixed, or with an unknown code, rc is 2.
--spike replaces the human output and the rc with those of the spike; --json OUT ALWAYS writes the frozen spike format.
OUT is the file to write: a path ending in .kg.yaml or .kg.json, or one of the files read, is refused (rc 2).

rc: 0 every file passes the MUST · 1 some file fails · 2 broken input (unreadable schema or file, failing git show).

Usage:
  kg_validate.py [--schema S [--should-schema S2]] [--stdin-format yaml|json] FILE...
  kg_validate.py --schema S --git REPO --rev SHA --list LISTFILE [--json OUT] [--spike]
  kg_validate.py --due YYYY-MM-DD [--format json] FILE...
  kg_validate.py --explain CODE [--format json]
  kg_validate.py --rituals YYYY-MM-DD|DATE-TIME [--runs FILE]... [--grace PT30M] [--format json] FILE...
"""


def json_out_problem(out, files):
    """O motivo de recusar o destino do --json, ou None. O --json recebe o arquivo de SAÍDA: quem o tomava por uma chave
    (kg_validate.py --json grafo.kg.yaml) perdia o grafo para o relatório do spike, sem aviso. Recusa o destino que
    termina em .kg.yaml ou .kg.json (em qualquer caixa) e o que é um dos arquivos de entrada: o mesmo caminho resolvido
    (symlink, '..') ou o mesmo arquivo (hardlink)."""
    if str(out).lower().endswith((".kg.yaml", ".kg.json")):
        return _("--json {path}: the output of --json is a report file, never a graph (.kg.yaml or .kg.json); it "
                 "takes the path to write, not a switch").format(path=out)
    target = pathlib.Path(out)
    for name in files:
        if name == "-":
            continue
        try:
            same = target.resolve() == pathlib.Path(name).resolve() or (target.exists() and os.path.samefile(out, name))
        except OSError:
            same = False
        if same:
            return _("--json {path}: the output is one of the files read").format(path=out)
    return None


def main(argv=None):
    ap = argparse.ArgumentParser(description=_(DESCRIPTION), formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--schema", default=str(CONTRACT_MUST), help=_("the MUST schema (default: the current contract)"))
    ap.add_argument("--should-schema", help=_("the SHOULD schema for warnings (default: the one that goes with --schema)"))
    ap.add_argument("--git")
    ap.add_argument("--rev")
    ap.add_argument("--list")
    ap.add_argument("--json", help=_("writes the spike format ({summary, results})"))
    ap.add_argument("--spike", action="store_true", help=_("human output and rc of the spike (check/classify)"))
    ap.add_argument("--where", action="store_true", help=_("lists each occurrence with the node or edge where it appears"))
    ap.add_argument("--corpus", metavar="DIR", help=_("repository root: verifies the external end of external_edges "
                                                       "against the .kg.yaml and .kg.json files under DIR (without it, "
                                                       "only the form and the local end)"))
    ap.add_argument("--due", metavar=_("YYYY-MM-DD"), help=_("the due report on the date (v4.8), instead of the verdict"))
    ap.add_argument("--rituals", metavar=_("WHEN"),
                    help=_("the rhythm report at WHEN (a date YYYY-MM-DD or an RFC 3339 date-time), instead of the "
                           "verdict"))
    ap.add_argument("--runs", action="append", default=[], metavar="FILE",
                    help=_("with --rituals: the executor's run log, CloudEvents 1.0 (JSON Lines, an object, or an "
                           "array); repeatable"))
    ap.add_argument("--grace", metavar="PT30M",
                    help=_("with --rituals: the executor's slack, an ISO 8601 duration with time only"))
    ap.add_argument("--format", choices=("human", "json"), default="human",
                    help=_("json: the structured verdict kg-ssot.verdict/1 (spec/verdict.schema.json) on stdout"))
    ap.add_argument("--limit", type=int, default=50, help=_("with --format json, occurrences per file (default 50)"))
    ap.add_argument("--stdin-format", choices=("yaml", "json"), default="yaml",
                    help=_("the format of the graph read from '-' (default yaml); a file follows its extension (.json is JSON)"))
    ap.add_argument("--explain", metavar=_("CODE"),
                    help=_("explains a code (severity, fix, example, manual) without reading any file; with "
                           "--format json, the object kg-ssot.explain/1"))
    ap.add_argument("files", nargs="*", help=_(".kg.yaml or .kg.json files; '-' reads the graph from stdin"))
    args = ap.parse_args(argv)
    _utf8_stdio()
    # no modo json o stdout é só JSON: a mensagem de entrada quebrada (rc 2) vai para o stderr
    say = (lambda msg: print(msg, file=sys.stderr)) if args.format == "json" else print
    if args.explain is not None:  # 4.69: responde antes de ler arquivo, e não se mistura com o julgamento
        if (args.files or args.spike or args.json or args.where or args.corpus or args.due is not None
                or args.rituals is not None or args.runs or args.grace is not None or args.git or args.rev
                or args.list or args.schema != str(CONTRACT_MUST) or args.should_schema is not None
                or args.limit != 50 or args.stdin_format != "yaml"):
            say(_("BROKEN INPUT") + "  " + _("--explain takes only a code (and --format): it does not combine with "
                                             "files or with another mode"))
            return 2
        info = explain(args.explain.strip())
        if info is None:
            say(_("BROKEN INPUT") + "  " + _("--explain {code}: unknown code (the codes are in the kg-ssot manual, "
                                             "Troubleshooting chapter)").format(code=repr(args.explain)))
            return 2
        if args.format == "json":
            print(json.dumps({"schema_version": EXPLAIN_SCHEMA_VERSION, **info}, ensure_ascii=False, indent=1))
        else:
            print("\n".join(explain_lines(info)))
        return 0
    if args.format == "json" and (args.spike or args.json or args.where):
        say(_("BROKEN INPUT") + "  " + _("--format json does not combine with --spike, --json, or --where"))
        return 2
    if args.json and json_out_problem(args.json, args.files):  # 4.69: o destino nunca é um grafo
        say(_("BROKEN INPUT") + "  " + json_out_problem(args.json, args.files))
        return 2
    if args.limit < 1:
        say(_("BROKEN INPUT") + "  " + _("--limit must be 1 or more"))
        return 2
    if args.where and args.spike:
        say(_("BROKEN INPUT") + "  " + _("--where does not work with --spike (the spike has its own frozen output)"))
        return 2
    if (args.runs or args.grace is not None) and args.rituals is None:
        say(_("BROKEN INPUT") + "  " + _("--runs and --grace only go with --rituals"))
        return 2
    if args.rituals is not None:
        if args.spike or args.json or args.where or args.corpus or args.due is not None:
            say(_("BROKEN INPUT") + "  " + _("--rituals does not combine with --due, --spike, --json, --where, or "
                                             "--corpus"))
            return 2
        if __package__:
            from . import kg_rituals  # noqa: PLC0415
        else:
            import kg_rituals  # noqa: PLC0415
        try:
            grace = kg_rituals.parse_grace(args.grace) if args.grace is not None else None
            rep = kg_rituals.rituals_report(list(load_sources(args)), args.rituals, args.runs, grace,
                                            kg=sys.modules[__name__])
        except kg_rituals.Broken as exc:
            say(_("BROKEN INPUT") + f"  {exc}")
            return 2
        except (OSError, ValueError, UnicodeDecodeError, subprocess.CalledProcessError) as exc:
            say(_("BROKEN INPUT") + f"  {exc}")
            return 2
        if args.format == "json":
            print(json.dumps({"schema_version": kg_rituals.SCHEMA_VERSION, **rep}, ensure_ascii=False, indent=1))
        else:
            print("\n".join(kg_rituals.lines(rep)))
        return 0
    if args.due is not None:
        if args.spike or args.json or args.where or args.corpus:
            say(_("BROKEN INPUT") + "  " + _("--due does not combine with --spike, --json, --where, or --corpus"))
            return 2
        as_of = iso_date(args.due)
        if as_of is None:
            say(_("BROKEN INPUT") + "  " + _("--due {value}: the date is YYYY-MM-DD").format(value=repr(args.due)))
            return 2
        try:
            rep = due_report(list(load_sources(args)), as_of)
        except (OSError, ValueError, UnicodeDecodeError, subprocess.CalledProcessError) as exc:
            say(_("BROKEN INPUT") + f"  {exc}")
            return 2
        if args.format == "json":
            print(json.dumps({"schema_version": "kg-ssot.due/1", **rep}, ensure_ascii=False, indent=1))
        else:
            print("\n".join(due_lines(rep)))
        return 0
    should_path = args.should_schema or should_for(args.schema)
    try:
        with open(args.schema, encoding="utf-8") as fh:
            validator = make_validator(json.load(fh))
        should_v = None
        if should_path:
            with open(should_path, encoding="utf-8") as fh:
                should_v = make_validator(json.load(fh))
        sources = list(load_sources(args))
    except (OSError, ValueError, UnicodeDecodeError, subprocess.CalledProcessError) as exc:
        say(_("BROKEN INPUT") + f"  {exc}")
        return 2
    try:
        corpus = corpus_index(args.corpus) if args.corpus else None
    except ValueError as exc:
        say(_("BROKEN INPUT") + f"  {exc}")
        return 2
    note = untracked_note(args.corpus) if args.corpus and not corpus else None
    if note:
        print(f"{_('WARNING')}  {note}", file=sys.stderr)
    if args.format == "json":
        doc = judge(sources, args.schema, should_path, corpus, args.limit)
        print(json.dumps(doc, ensure_ascii=False, indent=1))
        return 1 if any(r["verdict"] == "FAIL" for r in doc["results"]) else 0
    results, lines, failed, warned, unchecked = [], [], 0, 0, 0
    for name, text in sources:
        r = check(text, validator)
        r["file"] = name
        results.append(r)
        if args.spike:
            continue
        must = code_counts(text, validator, corpus)
        unchecked += corpus is None and uses_external(text)
        should = warning_counts(text, validator, should_v, corpus) if should_v is not None else collections.Counter()
        failed += bool(must)
        warned += bool(should)
        lines += report(name, must, should, isinstance(text, JsonText))
        if args.where:  # a mesma ocorrência repetida (os ramos if/then do schema) vira uma linha com ×n
            occ = occurrences(text, validator, should_v, corpus)
            found = collections.Counter((level, code, place) for level, code, place, _ in occ)
            hint_doc = _hint_doc(text, found)
            # os nós de cada linha, pelo caminho: com id repetido, uma linha 'nó X' junta nós de tipos diferentes, e aí
            # a dica é a genérica
            paths = collections.defaultdict(list)
            for level, code, place, path in occ:
                paths[(level, code, place)].append(path)
            for (level, code, place), n in sorted(found.items(), key=lambda x: (x[0][0] != "MUST", x[0][1:])):
                lines.append(f"    {level:<6} {code}  {place}" + (f" ×{n}" if n > 1 else ""))
                same = paths[(level, code, place)]
                one = {_node_type_at(hint_doc, x) for x in same} if hint_doc is not None else {None}
                path = same[0] if len(one) == 1 else None
                # no MUST, a correção ao lado do lugar; no SHOULD, a do marcador privado fora da forma (v4.22), que
                # sem ela ficaria sem conserto na saída, e a dos códigos de um perfil estrito (v4.67: o strict-1 os
                # cobra no nó tocado, e a dica tem de aparecer antes de o perfil reprovar). O resto do SHOULD fica sem a
                # dica longa, para a saída não pesar; o --format json traz a dica de todos.
                private = (code == "form.pattern.node.provenance.source" and hint_doc is not None
                           and all(_private_source_at(hint_doc, x) for x in same))
                hint = (hint_of(code, place, hint_doc, same[0] if private else path, _schemas_of(validator, should_v))
                        if level == "MUST" or private or code in strict_profile_codes() else None)
                if hint:
                    lines.append(f"           → {hint}")
    summary = summarize(results)
    if args.json:
        try:
            with open(args.json, "w", encoding="utf-8") as fh:
                json.dump({"summary": summary, "results": results}, fh, ensure_ascii=False, indent=1)
        except OSError as exc:  # a pasta que não existe, o destino sem permissão: entrada quebrada, sem traceback
            say(_("BROKEN INPUT") + "  " + _("--json {path}: cannot write: {error}").format(
                path=args.json, error=exc.strerror or exc))
            return 2
    if args.spike:
        print("\n".join(spike_summary(summary)))
        return 0 if summary["schema_and_integrity_pass"] == summary["files"] else 1
    contract = pathlib.Path(args.schema).name + (f" + {pathlib.Path(should_path).name}" if should_path else "")
    lines.append(_("· {files} files; {passed} pass the MUST; {warned} with a SHOULD warning ({contract})").format(
        files=len(sources), passed=len(sources) - failed, warned=warned, contract=contract))
    if unchecked:
        lines.append(_("· {n} file(s) with external_edges: the external end was NOT verified (run with --corpus "
                       "<repository root>)").format(n=unchecked))
    print("\n".join(lines))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
