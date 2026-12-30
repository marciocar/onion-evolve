#!/usr/bin/env python3
"""O gate do adotante: os grafos de um repo contra o contrato, com catraca POR GRAFO.

A ponta externa das external_edges (v4.3) é conferida contra TODOS os .kg.yaml e .kg.json rastreados, inclusive os
excluídos do corpus: alvo inexistente ou apagado reprova quem aponta (integrity.dangling-external). O .kg.json é alvo
desde o v4.7.

O .kg.json rastreado é medido como o .kg.yaml, em todos os modos: lido pelo leitor do kg_validate no perfil JSON do
contrato, entra no corpus, na linha de base, no --touched, na saída e nas conferências opcionais. Até a 4.56.0 o gate
media só os .kg.yaml, e um grafo novo em .kg.json entrava sem gate nenhum ver (achado de campo).

Mede os .kg.yaml e .kg.json rastreados por git no repo (árvore de trabalho; fora */fixtures/*, docs/materials/* e o vendor
do KG-SSOT, qualquer pasta com o carimbo .kg-ssot-version: os excluídos padrão; ou o que --exclude disser) contra o MUST e o SHOULD do contrato vigente, e compara com a linha de base:
  failing — grafo → códigos MUST que ele carrega hoje (a dívida herdada, nomeada por caminho);
  debt    — código SHOULD → quantos grafos o carregam (granularity graph, o padrão) ou quantas ocorrências, somadas
            em todos os grafos (granularity node). A base guarda a granularidade; --granularity a troca num --update.
            Desde o v4.28 a dívida conta também ratchet.valid-from-status-unknown, os nós que declaram
            x_valid_from_status: unknown: não é aviso, é uma contagem que não pode crescer (guarda do selo da v5).

Reprova (rc 1): grafo fora de failing que falha no MUST (grafo NOVO inclusive); grafo de failing com código MUST
que não tinha; dívida de um código que sobe ou código de dívida novo. O contrato diferente do da base (nome do
schema MUST ou sha256 dos schemas) é acusado numa linha "· identidade" e não decide o rc desde a 4.16.0: a
comparação já é feita com o contrato de agora, e a regra nova que piora um grafo reprova por ela.
--strict-identity volta a reprovar toda troca de identidade.

Dívida trazida pelo contrato (a melhoria (d), decidida pelo maestro em 2026-11-28 depois de um Delphi com as sessões):
um código SHOULD que o contrato passou a emitir depois da versão da base (a tabela INHERIT_SINCE), num nó cujo hash
(o nó na forma do --touched mais as arestas que saem dele ou chegam a ele) é igual ao que a base gravou, não é piora:
sai numa linha própria, o --update a grava no registro do grafo (inherited), e ela só pode cair (o --update seguinte
grava o mínimo entre a gravada e a contagem de agora). Grafo novo, nó novo ou mudado, código fora da tabela ou já
conhecido pela versão da base comparam como antes. A base precisa da versão do contrato (contract_version, no
contract.json) e do hash por nó (nodes, no registro), gravados desde o contrato v4.28. A base mais antiga na pasta
é completada pelo commit que a gravou por último (git log da pasta): os grafos daquele commit dão o hash por nó, e a
tabela das identidades publicadas (spec/kg-contract-identities.json, gerada das tags pelo tools/kg_identities.py) dá
a versão, pela identidade que a base gravou. Falha fechada, com o motivo numa linha: clone raso, base fora do git ou
mudada desde o commit, nenhum commit, identidade fora da tabela; aí, e no arquivo único de --baseline X.json, compara
como antes. Só herda o código que a base nunca gravou, e no máximo o aumento. O conteúdo do arquivo citado em trace não
entra no hash.

A base (desde a 4.16.0) é a pasta .kg-ssot/gate/: contract.json (a identidade), graphs/<meta.id>.json (um registro
por grafo, com os códigos MUST e a contagem SHOULD) e accepted/ (uma regressão aceita por arquivo). Nada agregado é
gravado, e o merge de duas branches que mexem em grafos diferentes não conflita. O .kg-ssot/gate.json de antes é
lido, e o --update o troca pela pasta; --baseline <arquivo>.json segue lendo e gravando o arquivo único.

Rodando de um vendor, o gate confere os dois schemas contra o carimbo (.kg-ssot-version) e reprova o schema editado
ou o carimbo apagado. A base guarda a versão do kit (kit, no contract.json), e medir com um kit mais antigo que o da
base reprova. Consertar um grafo não compensa quebrar outro no MUST: a comparação é por
grafo. A dívida SHOULD é por código: por grafo, tirar um aviso de A e pôr o mesmo em B empata; por nó, consertar três
ocorrências num grafo e criar uma noutro é ganho (por grafo, uma melhora líquida espalhada aparecia
como piora). Trocar a granularidade não é piora: na passada que troca, a dívida é comparada na granularidade da base, e
só uma piora de verdade pede --accept-regression. Ocorrência é por nó ou aresta na maioria dos códigos; os que são do
arquivo inteiro (yaml.unquoted-date, form.range.top.nodes) contam 1 por grafo.
Ganho (grafo que sai de failing, código que some, dívida que cai): passa, com aviso "trave com --update".

Depois da comparação, o detalhe da medição (os mesmos códigos de kg_validate.py, sem mudar o rc):
  MUST   <grafo> (novo|regredido|herdado): <código> · <código>   — um por grafo que reprova no MUST;
  SHOULD <código>: N grafos                                        — a dívida, por código.
  RATCHET ratchet.valid-from-status-unknown: N nós               — desde o v4.28, a contagem do unknown (não é
                                                                    aviso do kg_validate.py; por nó, em qualquer granularidade).
Para ver as ocorrências de um grafo: kg_validate.py <grafo> (sem --schema, o mesmo contrato do gate).

--update mostra a comparação antes de gravar; se algo piorou, só grava com --accept-regression "<motivo>", e o
motivo fica na base. rc 2: entrada quebrada (não é repo git, base ilegível, fora do formato ou ausente sem
--update, grafo ilegível).

Rodando de um vendor trazido pelo kg_vendor.py update --ref (a bancada antes da tag; o carimbo diz unreleased), o gate
reprova (rc 1) sem --allow-unreleased, e nunca grava a base a partir de um.

Uso:
  kg_gate.py [--repo DIR] [--baseline PASTA|ARQ.json] [--exclude GLOB ...] [--no-default-excludes]
             [--strict-identity] [--allow-unreleased] [--sources] [--private-repos ARQ]
             [--classification-floor NÍVEL] [--classification-cites] [--classification-downgrade --base REF]
             [--area-policy ARQ [--area-policy-digest D]]
             [--update [--accept-regression MOTIVO] [--granularity graph|node]]
       kg_gate.py --touched BASE [--profile NOME] [--repo DIR] [--exclude GLOB ...] [--no-default-excludes] [--allow-unreleased] [--sources]
                  [--private-repos ARQ] [--classification-floor NÍVEL] [--classification-cites] [--classification-downgrade]
                  [--area-policy ARQ [--area-policy-digest D]]
       kg_gate.py --profile-report NOME [--repo DIR] [--exclude GLOB ...] [--no-default-excludes]

--touched BASE é outro modo, sem base de catraca: reprova (rc 1) só se um nó tocado desde o ancestral comum de BASE e
HEAD carrega integrity.bare-decision, integrity.superseded-without-successor ou integrity.valid-from-status-conflict. Tocado é o nó novo, o nó com qualquer
campo diferente (verified_at e verified_against sozinhos não contam, nem a classe de provenance.method trocada entre o apelido em português e a classe canônica em inglês, nos dois sentidos, com o detalhe idêntico, a troca do kg_migrate.py methods) e o nó que ganhou a dívida no diff (por exemplo, perdeu a aresta SUPPORTS ou SUPERSEDES que chegava a
ele). Compara a árvore de trabalho, nó a nó; reformatar o YAML não toca. O grafo renomeado pareia pelo meta.id. O nó
movido para outro grafo conta como novo no destino. rc 0: nenhum; rc 2: BASE que não resolve (clone raso) ou grafo
alterado que não parseia. A conferência do carimbo do vendor vale como no modo da catraca.

--profile NOME, só com --touched, cobra também no nó tocado os códigos SHOULD de um perfil estrito opcional, lidos do
mapa spec/kg-strict-profiles.json (strict-1: form.deprecated.node.provenance.method, yaml.unquoted-date,
integrity.bare-decision, integrity.untraced-decision e integrity.superseded-without-successor). O form.* sai do caminho
do erro no nó; o yaml.unquoted-date, que o leitor dá por arquivo, cai no nó cuja subárvore tem a data sem aspas, e a data
sem aspas fora de um nó (meta, aresta) não é cobrada pelo perfil. Pôr aspas numa data não toca o nó. Trocar só verified_at ou verified_against também não toca o nó, então a data sem aspas gravada só no
carimbo não é cobrada. Perfil publicado é
congelado: regra nova só num perfil novo. Perfil que o mapa não tem, ou --profile sem --touched, dá rc 2.

--profile-report NOME é outro modo, que nunca reprova: mede o corpus inteiro e lista, por grafo e por código, a dívida
do perfil estrito em todos os nós (não só nos tocados), pela mesma regra de lugar do --profile. Serve para rodar a
cada tag e para ver o tamanho da dívida antes de ligar o perfil. rc 0, salvo perfil que o mapa não tem, mapa
ilegível, --repo que não é repositório git, ou opção que não seja --repo, --exclude e --no-default-excludes (rc 2);
o grafo que não parseia sai como não lido. Quais grafos ligaram o perfil não sai daqui: o perfil é
ligado no CI de quem adota, não no grafo, e isso fica para uma decisão de desenho.

--sources, nos dois modos, confere também cada fonte citada dos grafos medidos, como o kg_trace check --strict-sources,
com os excludes do gate: o provenance.sha256 ou node_sha256 que não confere, o locator lido pelo esquema que não acha o
trecho, ou a fonte rastreada que sumiu do git reprova (rc 1). Com --touched, só os grafos alterados e os nós cuja fonte
citada mudou desde o ancestral são conferidos. Só o arquivo que o git rastreia é lido, pelo blob do índice e nunca
pelo disco (a edição local conta depois do git add); a fonte que não está no índice é ausente, e o submódulo não
baixado, o link rastreado que não se segue, o segmento .git e o segmento . ou .. contam como não conferidos, como a URL:
o gate não vai à rede. Desligado por padrão; não combina com --update.

--private-repos ARQ (4.51.0), nos dois modos: o repositório privado citado sem o marcador private-cite:<id> (contrato
v4.22). O grafo não sabe que um repositório é privado; quem sabe é o dono, que lista os padrões num arquivo privado, um
por linha (o prefixo de URL, owner/repo ou repo@; o espaço das pontas sai, e a linha vazia e a que começa por # ficam de
fora: o # só começa um comentário no início da linha, e o padrão com espaço ou # no meio é entrada quebrada, rc 2, com o
número da linha e nunca o conteúdo). Cada padrão é procurado, sem distinguir maiúscula, em todo valor de texto e em toda
chave de mapeamento dos grafos medidos (o meta, cada campo de cada nó em qualquer profundidade e as arestas), com o %xx
decodificado e o Unicode em NFC, no texto e no padrão; a ponta do padrão que é letra, dígito, _ ou - não pode encostar
em outra dessas (acme/core não casa acme/core-public). Largura cheia, espaço de largura zero, barra invertida, o nome
quebrado num bloco dobrado, a dupla codificação (o %xx é decodificado uma vez só) e os sósias de caractere não são
cobertos, o padrão com caractere de formatação invisível (Cf do Unicode) é entrada quebrada, rc 2, e o comentário YAML
de um grafo que parseia não é lido. O grafo que não
parseia é lido como texto, linha a linha. Cada achado reprova (rc 1) e sai como grafo, nó e campo, com a linha do padrão
no arquivo, nunca o padrão nem o valor: a chave, o id de nó e o caminho do grafo que contêm um padrão saem mascarados
(<key #i>, <node #i>, <graph #i>). O arquivo ilegível ou sem nenhum padrão é entrada quebrada (rc 2): uma lista vazia
não confere nada. Lê só os grafos que o gate mede (o .kg.yaml e o .kg.json): nunca, por padrão, as fixtures,
docs/materials e o vendor, nem o que o --exclude tira. Não combina com --update.

--classification-floor NÍVEL --area-policy ARQ (contrato v4.23), juntos, nos dois modos: reprova (rc 1) o grafo cujo
meta.x_classification está em NÍVEL ou acima, pela ordem de levels do arquivo de política do kg-mcp (o mesmo do
--area-policy dele, lido pelo mesmo leitor estrito). Mede todo .kg.yaml e .kg.json que o git rastreia, sem os excludes
padrão da catraca (as fixtures, docs/materials e o vendor entram) e só com o --exclude explícito. O grafo sem a chave tem
o default_level da política; o que não parseia, não é UTF-8, cujo meta não é mapa ou cujo nível a lista não tem também
reprova (a falha fecha). Com --touched, só os grafos alterados desde o ancestral comum (o caminho novo conta), lidos
do índice do git e nunca do disco, porque é o índice que o commit leva. Política
ausente, ilegível, fora do formato ou sem levels, NÍVEL que levels não tem, uma opção sem a outra e um valor vazio são
entrada quebrada (rc 2). No CI, o gate barra o merge, não a entrada do dado: o
commit com o grafo já existe na branch; para barrar antes do commit, o mesmo gate com --touched num hook de pre-commit
(manual, capítulo 5). Não combina com --update.

--classification-cites --area-policy ARQ, nos dois modos, com ou sem o --classification-floor: reprova (rc 1) o grafo
que cita, num campo estruturado, um grafo rastreado de nível MAIOR que o dele, pela mesma ordem de levels (o grafo sem a
chave tem o default_level). Os campos lidos são as duas pontas das external_edges, o trace, o provenance.source e o
provenance.locator (texto, lista ou mapa, qualquer scheme) e o criterion do x_measured_under. O valor que menciona
.kg.yaml, .kg.yml ou .kg.json, em qualquer caixa, é resolvido pelo resolvedor do kg_trace (as mesmas regras do kg_trace
check: locate para o trace, locate_source para o resto, a partir da raiz, da pasta do grafo e da pasta pai dela), mais
uma regra: o valor que é exatamente o caminho de um grafo do índice do git resolve para ele. A citação que resolve em
mais de um lugar é julgada pelo maior nível entre eles. A falha fecha, negar por padrão: o valor com a forma de caminho
relativo que não resolve para um grafo rastreado reprova, e também o nível desconhecido e o grafo que cita e não
parseia. Além disso, todo valor lido é varrido atrás do caminho de cada grafo do índice (a partir da raiz, da pasta
do grafo e da pasta pai dela, sem distinção de caixa), com fronteira de caminho, e cada grafo achado é julgado pelo
nível (a prosa, o rev:caminho, o caminho depois de uma URL). A varredura nunca tira a falha fechada, salvo quando o
valor inteiro, sem a pontuação de fronteira das pontas, é exatamente um grafo do índice (o caminho com ponto final). A
prosa que não nomeia grafo, o valor que nomeia só o próprio grafo, toda URL, o caminho absoluto e o marcador
private-cite são contados e não julgados. O texto livre (label, narrative, verified_against, outros campos x_) não é
lido. O sentido do maior para o menor e o mesmo nível passam. A saída nomeia os arquivos e os níveis, nunca o id
citado. O --exclude tira o grafo que cita, nunca o citado. Com --touched, só o par em que uma das pontas mudou, lido do
índice; a troca só da política não é mudança. Não combina com --update.

--classification-downgrade --area-policy ARQ (contrato v4.24), nos dois modos, com ou sem os outros dois: reprova (rc
1) o grafo cujo nível caiu frente à base sem o registro da queda. A base é o ancestral comum do --touched, comparado
com o índice do git; no modo da catraca, --base REF a dá (o ancestral comum de REF e HEAD), comparada com a árvore do
checkout, e sem --base a opção é entrada quebrada (rc 2). Cada .kg.yaml e .kg.json rastreado que mudou (sem os excludes
padrão, só o --exclude) é pareado com a base pelo caminho, pelo meta.id e pelo rename que o git detecta (com a quebra
de reescrita, -B -M, que conta também o caminho que já existia); o nível da base é o maior entre os pares, o nível
desconhecido na base conta como o mais alto de levels, e o grafo sem par é novo e não é julgado aqui. O nível de cada
ponta é lido como no piso (o grafo sem a chave tem o default_level). Na queda, o último registro de meta.x_downgrade
tem de ter from e to iguais aos dois níveis, reason, approved_by e ref não vazios e date AAAA-MM-DD, e tem de vir
depois da trilha da base, que fica como era (a trilha da base é prefixo da de agora); o approved_by não pode nomear
(pelo e-mail ou pelo nome, sem distinguir caixa) o autor ou o committer de commit desde a base que mudou o nível, nem
quem vai commitar, como autor ou committer, quando o índice ou a árvore difere de HEAD. O nível desconhecido agora
reprova. A saída nomeia o arquivo e os níveis, nunca o motivo, o aprovador ou a referência. O gate não autentica o
aprovador: a trava real é o review do pull request com a branch protection (manual, capítulo 6). Não combina com
--update.

--area-policy-digest D, só com --area-policy: D é sha256:<hex> (o que kg_policy.py digest ARQ imprime) ou @ARQ, um
arquivo commitado que o guarda. A política lida tem de ter esse digest, ou o gate para com rc 2 antes de julgar
qualquer grafo; fixe o mesmo valor no kg-mcp (o --area-policy-digest dele), e as duas pontas leem a mesma política.
"""
import argparse
import collections
import datetime
import fnmatch
import hashlib
import json
import os
import pathlib
import posixpath
import re
import subprocess
import sys
import unicodedata

sys.dont_write_bytecode = True  # num vendor, rodar o gate não pode sujar o diretório carimbado
if __package__:  # no pacote kg_ssot, o vizinho vem pelo pacote, sem mexer no sys.path de quem importa
    from . import kg_i18n, kg_validate
else:  # script ou vendor
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
    import kg_i18n  # noqa: E402
    import kg_validate  # noqa: E402
_ = kg_i18n._
N_ = kg_i18n.N_  # marca para o catálogo; traduz depois, no _(msgid) do worse()

DEFAULT_BASELINE = ".kg-ssot/gate"  # a pasta, desde a 4.16.0: um registro por grafo
LEGACY_BASELINE = ".kg-ssot/gate.json"  # o arquivo único de antes da 4.16.0, ainda lido; o --update troca pela pasta
DEFAULT_EXCLUDE = ("*/fixtures/*", "docs/materials/*")
GRAPH_SUFFIXES = (".kg.yaml", ".kg.json")  # o que o gate mede (o .kg.json depois da 4.56.0) e o que a ponta externa cita


class Broken(Exception):
    """Entrada quebrada: rc 2."""


def validators():
    load = lambda p: kg_validate.make_validator(json.loads(p.read_text(encoding="utf-8")))
    return load(kg_validate.CONTRACT_MUST), load(kg_validate.CONTRACT_SHOULD)


def measure_texts(items, corpus=None):
    """[(caminho, texto)] → {caminho: {"must": [códigos], "should": [códigos]}}: a medição de um corpus.

    É a mesma lógica que o mantenedor usa para medir corpora de terceiros.
    """
    must, should = validators()
    out = {}
    for name, text in items:
        text = text if isinstance(text, kg_validate.JsonText) else kg_validate.as_source(name, text)  # *.json: perfil JSON
        counts = kg_validate.warning_counts(text, must, should, corpus)
        unknown = kg_validate.unknown_date_count(text)  # v4.28: a contagem do unknown entra na catraca, sem poder crescer
        if unknown:
            counts[kg_validate.UNKNOWN_DATE_METRIC] = unknown
        out[name] = {"must": kg_validate.codes(text, must, corpus), "should": sorted(counts), "should_counts": dict(counts),
                     "id": graph_id(text)}
    return out


def graph_id(text):
    """O meta.id do grafo, ou None (parse que falha, meta.id ausente ou fora de texto): é a chave do registro na base."""
    _, doc, err = kg_validate.parse_v1(text)
    meta = doc.get("meta") if isinstance(doc, dict) and not err else None
    gid = meta.get("id") if isinstance(meta, dict) else None
    return gid if isinstance(gid, str) and gid else None


def selected(name, exclude):
    return name.endswith(GRAPH_SUFFIXES) and not any(fnmatch.fnmatchcase(name, g) for g in exclude)


VENDOR_STAMP = kg_validate.VENDOR_STAMP  # o carimbo que o kg_vendor.py grava na raiz do vendor


def corpus(repo, exclude=DEFAULT_EXCLUDE, skip_vendor=True):
    """Os .kg.yaml e .kg.json do adotante, cada texto na forma do leitor (kg_validate.as_source: o .kg.json vira
    JsonText e é lido no perfil JSON). Com skip_vendor (o padrão, que o --no-default-excludes desliga), fica de fora tudo o que
    está numa pasta com o carimbo do vendor do KG-SSOT, onde quer que ela esteja: desde a 4.19.0 a release leva um
    exemplo real (spec/vocab-examples/), que não é grafo do adotante e entraria na base num --update (achado de campo
    do brain na 4.19.0)."""
    out = subprocess.run(["git", "-C", str(repo), "ls-files", "-z"], capture_output=True)
    if out.returncode != 0:
        raise Broken(_("{repo} is not a git repository: {err}").format(
            repo=repo, err=out.stderr.decode("utf-8", "replace").strip()[:200]))
    listed = [n for n in out.stdout.decode("utf-8").split("\0") if n]
    vendors = kg_validate.vendor_dirs(listed)
    names = sorted(n for n in listed if selected(n, exclude) and not (skip_vendor and kg_validate.in_vendor(n, vendors)))
    items = []
    for n in names:
        path = pathlib.Path(repo) / n
        if path.is_file():  # rastreado mas apagado na árvore de trabalho: saiu do corpus
            items.append((n, kg_validate.as_source(n, path.read_text(encoding="utf-8"))))
    return items


def tracked_graphs(repo):
    """Todos os .kg.yaml e .kg.json rastreados, sem os filtros do corpus: é contra eles que a ponta externa é conferida
    (um alvo num grafo excluído do gate continua sendo alvo válido; desde o v4.7, o alvo pode ser um .kg.json)."""
    out = subprocess.run(["git", "-C", str(repo), "ls-files", "-z", "--", "*.kg.yaml", "*.kg.json"], capture_output=True)
    if out.returncode != 0:
        raise Broken(_("{repo} is not a git repository: {err}").format(
            repo=repo, err=out.stderr.decode("utf-8", "replace").strip()[:200]))
    return [n for n in out.stdout.decode("utf-8").split("\0") if n and (pathlib.Path(repo) / n).is_file()]


def source_check(repo, items, changed=None):
    """O --sources (opt-in): a conferência de fonte do kg_trace (check_schemes, a mesma do kg_trace check
    --strict-sources) sobre os grafos que o gate mede, com os excludes e o skip do vendor dele. Devolve (linhas,
    reprovou). Reprova o sha256 ou o node_sha256 que não confere, o locator lido pelo esquema que não acha o trecho, e a
    fonte que não está no índice do git. Sem rede: não há --with, e a URL (ou o caminho absoluto) fica fora, contada como
    não conferida, como o esquema só de forma, o locator fora da forma, a fonte que não é caminho e a que o git não
    rastreia como não seguível (o submódulo, o link para fora; 4.49.0: nunca é lida). O conteúdo julgado é o blob do
    índice, não o disco, e a fonte fora do índice é ausente. changed (o --touched): os caminhos alterados desde o
    ancestral; só entram os nós dos grafos alterados e os nós, de qualquer grafo, cuja fonte citada está entre eles."""
    if __package__:
        from . import kg_query, kg_trace
    else:
        import kg_query  # noqa: E402
        import kg_trace  # noqa: E402
    graphs = kg_query.Corpus()
    graphs.root = str(repo)
    for name, text in items:
        graphs.add(name, text)
    if changed is not None:
        tracked = kg_trace.tracked_index(repo)
        graphs.order = [k for k in graphs.order
                        if k[0] in changed or _source_paths(kg_trace, graphs.nodes[k], k[0], repo, tracked) & changed]
    res, _located = kg_trace.check_schemes(graphs, pathlib.Path(repo))
    lines = []
    for f in res["failures"]:
        lines.append(_("✗ cited source does not match: {graph}#{node} {code} → {target}").format(
            graph=f["file"], node=f["id"], code=f["code"], target=f["target"]))
    for m in res["missing_sources"]:
        lines.append(_("✗ cited source not found in the repository: {graph}#{node} → {target}").format(
            graph=m["file"], node=m["id"], target=m["target"]))
    sk = res["skipped"]
    shown = ("absolute", "missing_source", "untracked", "form_only", "malformed")
    lines.append(_("· --sources: {judged} source(s) checked ({sha} sha256, {node_sha} node_sha256): {ok} ok, {failed} "
                   "failed, {missing} not found; not checked (counted): {url} URL (the gate does not go to the "
                   "network), {abspath} absolute path, {untracked} not readable from git (submodule or link), "
                   "{form} form-only scheme, "
                   "{malformed} out of form (scheme, locator or hash), {other} other").format(
                       judged=res["judged"], sha=res["sha256_checked"], node_sha=res["node_sha256_checked"],
                       ok=res["ok"], failed=len(res["failures"]), missing=len(res["missing_sources"]),
                       url=res["absolute_urls"], abspath=sk["absolute"] - res["absolute_urls"],
                       untracked=sk["untracked"], form=sk["form_only"], malformed=sk["malformed"],
                       other=sum(v for k, v in sk.items() if k not in shown)))
    if res["private_cite"]:
        lines.append(_("· --sources: {n} source(s) as private-cite: (a node in a private repository, declared not "
                       "checkable): not read, not missing").format(n=res["private_cite"]))
    return lines, bool(res["failures"] or res["missing_sources"])


# --private-repos (4.51.0): o repositório privado citado sem o marcador private-cite:<id> (contrato v4.22)
_WORD = "A-Za-z0-9_-"


def _private_norm(text):
    """O texto como é comparado: o %xx decodificado (a URL com %2F) e a forma NFC do Unicode (o acento composto e o
    decomposto). Largura cheia, espaço de largura zero, barra invertida e o nome quebrado num bloco dobrado não são
    cobertos."""
    import unicodedata
    import urllib.parse
    return unicodedata.normalize("NFC", urllib.parse.unquote(unicodedata.normalize("NFC", text), errors="replace"))


def read_private_repos(path):
    """[(linha, padrão)] do arquivo de padrões: um por linha, sem as vazias e as que começam por #, com o espaço das
    pontas tirado. Levanta Broken no arquivo ilegível, sem padrão (uma lista vazia não confere nada) ou com um padrão que
    tem espaço ou # no meio (o comentário no fim da linha viraria parte do padrão, e o gate passaria em silêncio). A
    mensagem cita o caminho dado e o número da linha, nunca o conteúdo."""
    try:
        text = pathlib.Path(path).read_text(encoding="utf-8-sig")
    except (OSError, UnicodeDecodeError) as exc:
        raise Broken(_("--private-repos {path} cannot be read ({error})").format(path=path,
                                                                                   error=type(exc).__name__)) from None
    patterns = []
    for n, line in enumerate(text.splitlines(), 1):
        pattern = line.strip()
        if not pattern or pattern.startswith("#"):
            continue
        if "#" in pattern or any(c.isspace() for c in pattern):
            raise Broken(_("--private-repos {path}: the pattern on line {line} has a space or a #; a comment only "
                           "starts at the beginning of a line").format(path=path, line=n))
        if any(unicodedata.category(c) == "Cf" for c in pattern):  # o espaço de largura zero e outros invisíveis
            raise Broken(_("--private-repos {path}: the pattern on line {line} has an invisible format character "
                           "(Unicode category Cf)").format(path=path, line=n))
        patterns.append((n, _private_norm(pattern)))
    if not patterns:
        raise Broken(_("--private-repos {path} has no pattern: an empty list checks nothing").format(path=path))
    return patterns


def _private_regex(pattern):
    """O padrão como texto literal, sem distinguir maiúscula; a ponta que é letra, dígito, _ ou - não encosta em outra
    dessas, para owner/repo não casar owner/repo-public nem xowner/repo."""
    lead = f"(?<![{_WORD}])" if re.match(f"[{_WORD}]", pattern[0]) else ""
    tail = f"(?![{_WORD}])" if re.match(f"[{_WORD}]", pattern[-1]) else ""
    return re.compile(lead + re.escape(pattern) + tail, re.I)


def _text_values(doc):
    """(caminho, texto, é chave) de cada valor de texto do documento e de cada chave de mapeamento, em ordem."""
    stack = [(doc, [])]
    while stack:
        value, path = stack.pop()
        if isinstance(value, str):
            yield path, value, False
        elif isinstance(value, dict):
            items = list(value.items())
            for k, v in reversed(items):
                stack.append((v, path + [str(k)]))
                stack.append((_KeyMark(str(k)), path + [str(k)]))
        elif isinstance(value, list):
            stack.extend((v, path + [i]) for i, v in reversed(list(enumerate(value))))
        elif isinstance(value, _KeyMark):
            yield path, value.text, True


class _KeyMark:
    """Uma chave de mapeamento, que o _text_values também procura (L2 da revisão), antes do valor dela."""
    __slots__ = ("text",)

    def __init__(self, text):
        self.text = text


def _place(doc, path, hits):
    """(lugar, campo) de um caminho no documento, com a máscara: o segmento de chave e o id de nó que casam um padrão
    saem como <key #i> (i, a posição no caminho do campo) e <node #i> (i, o índice do nó), nunca o texto. hits é o
    teste da máscara (contém um padrão)."""
    if len(path) >= 2 and path[0] in ("nodes", "edges") and isinstance(path[1], int):
        if path[0] == "nodes":
            item = doc["nodes"][path[1]]
            nid = item.get("id") if isinstance(item, dict) else None
            where = (f"<node #{path[1]}>" if isinstance(nid, str) and hits(nid)
                     else nid if isinstance(nid, str) and nid else f"#{path[1]}")
        else:
            where = f"edge #{path[1]}"
        rest = path[2:]
    elif path:
        where, rest = ("<key #0>" if hits(str(path[0])) else str(path[0])), path[1:]
    else:
        where, rest = "root", []
    field = ""
    for i, part in enumerate(rest):
        if isinstance(part, int):
            field += f"[{part}]"
        else:
            seg = f"<key #{i}>" if hits(part) else part
            field += f".{seg}" if field else seg
    return where, field or "(value)"


def private_repo_check(items, patterns):
    """(linhas, achou): cada valor de texto e cada chave dos grafos medidos que cita um padrão do --private-repos, como
    grafo, lugar e campo, com as linhas dos padrões no arquivo. Nunca o padrão nem o valor: a chave, o id de nó e o
    caminho do grafo que casam um padrão saem mascarados."""
    compiled = [(n, _private_regex(p)) for n, p in patterns]

    folded = [p.casefold() for _n, p in patterns]

    def lines_of(text):
        norm = _private_norm(text)
        return [n for n, rx in compiled if rx.search(norm)]

    def masked(text):
        """A máscara é mais larga que o achado: qualquer chave, id ou caminho que CONTÉM um padrão, sem a fronteira
        (x_acme/plans leva acme/plans), sai mascarado, e tudo o que a busca acusa também (o re.I iguala ı e İ a i, e o
        casefold não)."""
        norm = _private_norm(text).casefold()
        return any(p in norm for p in folded) or bool(lines_of(text))  # o mesmo critério da busca (re.I), no mínimo

    hits = []
    for gi, (name, text) in enumerate(items):
        graph = f"<graph #{gi}>" if masked(name) else name
        _raw, doc, err = kg_validate.parse_v1(text if isinstance(text, kg_validate.JsonText)
                                              else kg_validate.as_source(name, text))
        if err or doc is None:  # o grafo que não parseia é lido como texto, linha a linha: nunca fica de fora
            values = [(f"line {i}", "(text)", line) for i, line in enumerate(text.splitlines(), 1)]
        else:
            values = []
            for path, value, is_key in _text_values(doc):
                where, field = _place(doc, path, masked)
                if is_key:
                    field = "(key)" if field == "(value)" else field + " (key)"
                values.append((where, field, value))
        for where, field, value in values:
            found = lines_of(value)
            if found:
                hits.append((graph, where, field, found))
    out = [_("✗ private repository cited without the private-cite: marker: {graph}#{where} {field} (pattern on line "
             "{lines} of --private-repos)").format(graph=g, where=w, field=f, lines=", ".join(map(str, ls)))
           for g, w, f, ls in hits]
    out.append(_("· --private-repos: {patterns} pattern(s) in {graphs} graph(s): {hits} field(s) cite a private "
                 "repository without the marker").format(patterns=len(patterns), graphs=len(items), hits=len(hits)))
    return out, bool(hits)


# --classification-floor (contrato v4.23): o grafo medido no nível dado ou acima, pela ordem de levels da política
def read_floor(level, policy_path, pin=None):
    """O teto (kg_policy.Ceiling) do --classification-floor (level None: só a ordem, para o --classification-cites
    sem piso): a ordem dos níveis vem de levels, no arquivo de política do
    kg-mcp (--area-policy), lido pelo mesmo leitor estrito (kg_policy.py, o que o kg_mcp.py usa). Política ausente,
    ilegível, fora do formato ou sem levels, e nível que levels não tem, são entrada quebrada (Broken, rc 2): a falha
    fecha. Com pin (--area-policy-digest: sha256:<hex> ou @ARQ), o digest da política lida tem de ser o fixado: o
    valor malformado e o digest que não bate também são entrada quebrada, antes de julgar qualquer grafo."""
    if __package__:
        from . import kg_policy
    else:
        import kg_policy  # noqa: E402
    if pin is not None:
        try:
            pin = kg_policy.read_pin(pin)
        except ValueError as exc:
            raise Broken(_("--area-policy-digest: {error}").format(error=exc)) from None
    try:
        with open(policy_path, encoding="utf-8") as fh:
            text = fh.read()
    except (OSError, UnicodeDecodeError) as exc:
        raise Broken(_("--area-policy {path} cannot be read ({error})").format(
            path=policy_path, error=getattr(exc, "strerror", None) or type(exc).__name__))
    try:
        policy = kg_policy.parse(text)
    except (ValueError, RecursionError) as exc:  # JSONDecodeError é ValueError; aninhamento fundo, RecursionError
        raise Broken(_("--area-policy {path} is not a valid policy: {error}").format(path=policy_path, error=exc))
    # nem o digest lido nem o fixado vão para a saída: no log de um CI público, com o pin numa variável, o lido seria
    # um oráculo (quem tenta uma política vê o digest dela) e o fixado vazaria o valor; quem tem a política o calcula
    if pin is not None and kg_policy.digest(policy) != pin:
        raise Broken(_("--area-policy {path} does not have the digest that --area-policy-digest pins: the gate and the "
                       "server would not read the same policy (kg_policy.py digest FILE prints the digest of a policy, "
                       "to compare locally)").format(path=policy_path))
    if not policy.levels:
        raise Broken(_("--area-policy {path} has no levels: the order of the levels comes from the policy, and without "
                       "it the floor cannot be judged").format(path=policy_path))
    if level is None:  # só o --classification-cites: a ordem dos níveis, sem piso (o teto é o nível mais alto)
        return kg_policy.Ceiling(policy.levels, policy.levels[-1], policy.default)
    if level not in policy.levels:
        raise Broken(_("--classification-floor {level} is not one of the levels of {path} ({levels})").format(
            level=level, path=policy_path, levels=", ".join(policy.levels)))
    return kg_policy.Ceiling(policy.levels, level, policy.default)


def _decoded(data):
    """O texto UTF-8 de bytes, com o fim de linha normalizado, ou None quando não é UTF-8 (nível desconhecido)."""
    try:
        return data.decode("utf-8").replace("\r\n", "\n").replace("\r", "\n")
    except UnicodeDecodeError:
        return None


def _index_graphs(repo):
    """Os .kg.yaml e .kg.json do índice do git, inclusive o que foi apagado do disco depois do git add."""
    out = _git_out(repo, "ls-files", "-z", "--", "*.kg.yaml", "*.kg.json")
    if out.returncode != 0:
        raise Broken(_("{repo} is not a git repository: {err}").format(
            repo=repo, err=out.stderr.decode("utf-8", "replace").strip()[:200]))
    return [n for n in out.stdout.decode("utf-8").split("\0") if n]


def _blob(repo, rev, name):
    """Os bytes de name na revisão rev (\"\" é o índice), ou None quando ele não existe lá."""
    out = _git_out(repo, "show", f"{rev}:./{name}")
    return out.stdout if out.returncode == 0 else None


def level_graphs(repo, base=None):
    """[(caminho, texto ou None, alterado)]: todo .kg.yaml e .kg.json rastreado, sem exclude nenhum. Sem base (a
    catraca), lido do disco, que no CI é o checkout, e todo grafo conta como alterado. Com base (o sha do ancestral, no
    --touched), lido do índice do git, pelo blob e nunca pelo disco, porque é o índice que o commit leva (o pre-commit):
    alterado é o grafo cujos bytes no índice diferem dos da base, e o caminho novo conta; o que foi apagado do disco
    depois do git add ainda conta. Os bytes são comparados antes de decodificar: o grafo que não é UTF-8 e não mudou não
    é alterado. O que não é UTF-8 vem com texto None (nível desconhecido)."""
    out = []
    names = tracked_graphs(repo) if base is None else _index_graphs(repo)
    for name in names:
        if base is None:
            out.append((name, _decoded((pathlib.Path(repo) / name).read_bytes()), True))
            continue
        data = _blob(repo, "", name)
        if data is None:
            continue
        out.append((name, _decoded(data), data != _blob(repo, base, name)))
    return out


def floor_graphs(repo, exclude, base=None, graphs=None):
    """[(caminho, texto ou None)]: os grafos que o --classification-floor mede, sem os excludes padrão da catraca e sem
    pular o vendor: as fixtures, docs/materials e o vendor também guardam dado, e o piso existe para barrar o grafo
    sensível em qualquer lugar do repositório. Só o --exclude explícito tira um caminho. Sem base, todo grafo de
    level_graphs; com base (o --touched), só o alterado. graphs: o level_graphs já lido, para não ler duas vezes."""
    graphs = level_graphs(repo, base) if graphs is None else graphs
    return [(name, text) for name, text, changed in graphs
            if changed and not any(fnmatch.fnmatchcase(name, g) for g in exclude)]


# --classification-cites: o grafo de nível menor não cita id de um grafo de nível maior (a lacuna 3, decidida em
# 2026-11-16: o nó sensível vai para um grafo próprio de nível maior, e o grafo menor não pode apontar para ele)
CITE_FIELDS = ("external_edges", "trace", "provenance.source", "provenance.locator", "x_measured_under.criteria")
# o valor que menciona um grafo, em qualquer caixa: só ele vai ao resolvedor, e nunca some em silêncio
GRAPH_MENTION = re.compile(r"\.kg\.(?:yaml|yml|json)", re.IGNORECASE)
# a varredura do valor (named_in): o caminho de um grafo do índice dentro do texto, com fronteira de caminho. Antes dele,
# nada que continue um caminho (letra ou dígito ASCII, _, - ou /; o ./ do começo é aceito); depois, nada que continue um
# nome (letra ou dígito ASCII, / ou -): o ponto final, !, ?, aspas de qualquer tipo, ), ], *, _, |, } e o espaço de
# largura zero são fronteira
PATH_BEFORE = frozenset("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-/")
PATH_AFTER = frozenset("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789/-")
KG_NODE_IN_TEXT = re.compile(r"kg-node:/{2,}", re.IGNORECASE)
# a pontuação de fronteira tirada das pontas do valor inteiro (a exceção da falha fechada: o caminho com ponto final)
EDGE_PUNCT = "\"'`“”‘’«»„‚‹›.,;:!?)]}*_|\u200b \t"
WINDOWS_DRIVE = re.compile(r"[A-Za-z]:/")


def _kg_trace():
    if __package__:
        from . import kg_trace
    else:
        import kg_trace  # noqa: E402
    return kg_trace


class CiteResolver:
    """A resolução de uma citação a outro grafo pelo resolvedor do kg_trace (uma fonte só): locate para o trace e
    locate_source para os outros campos, com a limpeza que ele faz (aspas, <>, kg-node://, a âncora, a linha e a
    query) e as três raízes (a do repositório, a pasta do grafo e a pasta pai dela). Num repositório git, quem decide é
    o índice."""

    def __init__(self, repo, graphs):
        self.kg_trace = _kg_trace()
        self.root = pathlib.Path(repo)
        self.graphs = set(graphs)
        self.tracked = self.kg_trace.tracked_index(repo)
        self.root_files = self.kg_trace.tracked_root_files(repo)
        # o mapa NFC dos grafos, uma vez por conjunto: o caminho como o índice o guarda, pela forma NFC dele
        self.nfc = {unicodedata.normalize("NFC", g): g for g in self.graphs}
        self._needles = {}  # pasta do grafo que cita → [(caminho em caixa dobrada, grafo)], uma vez por pasta

    def needles(self, gdir):
        """Os caminhos que a varredura procura para um grafo na pasta gdir: o de cada grafo do índice a partir da raiz
        e, como no candidate_paths, a partir da pasta do grafo e da pasta pai dela; em NFC e em caixa dobrada."""
        if gdir not in self._needles:
            bases = [b for b in (gdir, posixpath.dirname(gdir)) if b and b != "."][:2] if gdir != "." else []
            out = []
            for path, graph in self.nfc.items():
                out.append((path.casefold(), graph))
                for base in bases:
                    if path.startswith(base + "/"):
                        out.append((path[len(base) + 1:].casefold(), graph))
            self._needles[gdir] = out
        return self._needles[gdir]

    def named_in(self, value, gdir="."):
        """Os grafos do índice cujo caminho aparece no valor, a mesma regra da varredura de segredos (procurar valores
        conhecidos no texto): o valor em NFC, com o prefixo kg-node:// tirado (ele não é um caminho), e cada caminho
        rastreado procurado como substring, com fronteira de caminho antes e depois (PATH_BEFORE, PATH_AFTER). Pega a
        prosa, o caminho com ponto final, entre aspas tipográficas ou em markdown, o rev:caminho do git, o caminho
        depois de uma URL ou de um caminho absoluto, e o que se esconde depois de um caminho que resolve. Sem distinção
        de caixa, com a barra invertida lida como barra, e com o caminho relativo à pasta do grafo e à pasta pai dela
        (needles)."""
        text = KG_NODE_IN_TEXT.sub(" ", unicodedata.normalize("NFC", value).replace("\\", "/")).casefold()
        out = set()
        for needle, graph in self.needles(gdir):
            if graph in out:
                continue
            start = text.find(needle)
            while start != -1:
                end, before = start + len(needle), start
                while before >= 2 and text[before - 2:before] == "./":  # o ./ do começo do caminho
                    before -= 2
                if (before == 0 or text[before - 1] not in PATH_BEFORE) and (end == len(text) or text[end] not in PATH_AFTER):
                    out.add(graph)
                    break
                start = text.find(needle, start + 1)
        return sorted(out)

    def resolve(self, graph, field, value):
        """None quando o valor não cita grafo; senão (classe, candidatos, nomeados). nomeados: os grafos do índice que
        a varredura do valor acha nele (named_in), sempre, além da resolução, cada um julgado pelo nível. counted: o
        caminho absoluto, toda URL e o marcador private-cite (outro repositório), contados e não julgados. prose: o texto
        que o resolvedor não lê como caminho (not_path), contado quando a varredura não acha grafo nele. graphs: os
        grafos rastreados
        que o alvo pode nomear (o homônimo inteiro, a partir das três raízes, para o maior nível decidir), inclusive o
        caminho exato de um grafo do índice com acento, espaço, + ou @ (exact_graph). failed: o caminho relativo que
        não resolve para um grafo rastreado (o que não existe, o que sai da raiz, o que está num submódulo; fora do
        trace, que o locate resolve pelo disco, também todo segmento . ou .. e a barra repetida): a falha fecha, negar
        por padrão."""
        kg_trace = self.kg_trace
        if not isinstance(value, str):
            return None
        if kg_trace.is_private_cite(value.strip()) or kg_trace.is_private_cite_trace(value.strip()):
            return "counted", [], []  # a citação declarada a outro repositório (v4.22): contada, nunca lida
        if not GRAPH_MENTION.search(value):
            return None  # sem .kg.yaml, .kg.yml nem .kg.json, nenhum caminho de grafo cabe no valor
        gdir = pathlib.PurePosixPath(graph).parent.as_posix()
        named = self.named_in(value, gdir)
        value = value.replace("\\", "/")  # a barra invertida do Windows é barra
        if WINDOWS_DRIVE.match(value.strip().strip(EDGE_PUNCT)):
            return "counted", [], named  # C:\\...: um caminho absoluto de outra máquina
        if field == "trace":
            kind, target, found = kg_trace.locate(value, gdir, self.root, self.root_files, graphs=self.graphs)
        else:
            kind, target, found = kg_trace.locate_source(value, gdir, self.root, self.tracked, graphs=self.graphs)
        if kind == "absolute":
            return "counted", [], named
        if kind == "not_path":
            return "prose", [], named
        if kind != "resolved":
            # a falha fecha sempre, salvo quando o valor inteiro, sem a pontuação de fronteira das pontas, é exatamente
            # um grafo do índice (o caminho com ponto final)
            exact = kg_trace.exact_graph(unicodedata.normalize("NFC", value).strip(EDGE_PUNCT), gdir, self.nfc)
            return ("graphs", [self.nfc[exact]], named) if exact is not None else ("failed", [], named)
        cands = [c for c in kg_trace.candidate_paths(target, gdir) if c in self.graphs]
        if found and found[0] in self.graphs and found[0] not in cands:
            cands.append(found[0])  # o link do índice seguido até um grafo
        if not cands and not named:
            return None  # resolveu para um arquivo que não é grafo: não cita grafo
        return "graphs", cands, named


def _texts_of(value):
    """Os textos de um valor: ele mesmo, ou os de cada item de lista e de cada valor de mapa, em qualquer profundidade."""
    if isinstance(value, str):
        return [value]
    if isinstance(value, list):
        return [s for v in value for s in _texts_of(v)]
    if isinstance(value, dict):
        return [s for v in value.values() for s in _texts_of(v)]
    return []


def structured_cites(name, doc):
    """[(campo, valor)]: os textos dos campos estruturados de um documento parseado que podem citar outro grafo: as
    duas pontas de cada external_edges, o trace, o provenance.source e o provenance.locator de cada nó (texto, lista ou
    mapa, em qualquer profundidade) e o criterion de cada x_measured_under.criteria. Quem decide se o valor cita um
    grafo, e qual, é o CiteResolver. O texto livre (label, narrative, verified_against, campos x_ fora do criterion) não
    é lido: é a lacuna nomeada no guia."""
    out = []
    if not isinstance(doc, dict):
        return out
    edges = doc.get("external_edges")
    for e in edges if isinstance(edges, list) else []:
        if isinstance(e, dict):
            for end in ("from", "to"):
                out += [("external_edges", s) for s in _texts_of(e.get(end))]
    nodes = doc.get("nodes")
    for n in nodes if isinstance(nodes, list) else []:
        if not isinstance(n, dict):
            continue
        prov = n.get("provenance") if isinstance(n.get("provenance"), dict) else {}
        for field, value in (("trace", n.get("trace")), ("provenance.source", prov.get("source")),
                             ("provenance.locator", prov.get("locator"))):
            out += [(field, s) for s in _texts_of(value)]
        under = n.get("x_measured_under")
        criteria = under.get("criteria") if isinstance(under, dict) else None
        for item in criteria if isinstance(criteria, list) else []:
            if isinstance(item, dict):
                out += [("x_measured_under.criteria", s) for s in _texts_of(item.get("criterion"))]
    return out


def cite_check(graphs, floor, exclude, repo="."):
    """(linhas, achou): cada grafo (level_graphs) cujas citações estruturadas (structured_cites, resolvidas pelo
    CiteResolver, o resolvedor do kg_trace) nomeiam um grafo de nível MAIOR que o dele, pela ordem de levels, reprova;
    o sentido do maior para o menor e o mesmo nível passam. A citação que pode nomear mais de um grafo (o homônimo nas
    três raízes) é julgada pelo maior nível entre eles, e o nível desconhecido de qualquer um reprova. A falha fecha
    (negar por padrão): o valor relativo que menciona um grafo e não resolve para um grafo rastreado reprova, e o grafo
    que cita e não é UTF-8 ou não parseia também (as citações dele não se sabem). Só o caminho absoluto, a URL de outro
    host e o marcador private-cite (outro repositório) são contados e não julgados. O grafo que cita é o que o --exclude
    não tira; o citado é qualquer grafo rastreado. Com o --touched, só o par em que uma das pontas mudou; o grafo parado
    que não se lê não é julgado de novo. A saída nomeia os arquivos e os níveis, e nunca o id citado nem conteúdo nenhum:
    o log do CI pode ser público."""
    texts = {name: text for name, text, _changed in graphs}
    changed = {name for name, _text, ch in graphs if ch}
    resolver = CiteResolver(repo, texts)
    levels, out, pairs, failed, checked, counted, prose, selfs, broken = {}, [], {}, {}, 0, 0, 0, 0, 0

    def level(name):
        if name not in levels:
            text = texts.get(name)
            levels[name] = None if text is None else floor.level_of(name, text)
        return levels[name]

    def worst(cands):
        """O candidato que decide: o de nível desconhecido, se houver; senão, o de maior nível."""
        unknown = [c for c in cands if level(c) is None]
        return unknown[0] if unknown else max(cands, key=lambda c: (floor.rank[level(c)], c))

    for name, text, _ch in graphs:
        if any(fnmatch.fnmatchcase(name, g) for g in exclude):
            continue
        doc = None
        if text is not None:
            _tree, doc, err = kg_validate.parse_v1(text if isinstance(text, kg_validate.JsonText)
                                                   else kg_validate.as_source(name, text))
            doc = doc if not err and isinstance(doc, dict) else None
        if doc is None:
            if name in changed:
                broken += 1
                out.append(_("✗ classification cites: {graph} cannot be read (it is not UTF-8 or it does not parse), "
                             "so its citations are unknown").format(graph=name))
            continue
        checked += 1
        for field, value in structured_cites(name, doc):
            got = resolver.resolve(name, field, value)
            if got is None:
                continue
            kind, cands, named = got
            if kind == "counted":
                counted += 1
            elif kind == "prose" and not named:
                prose += 1
            elif kind == "failed" and name in changed:  # a falha fecha, mesmo quando a varredura acha um grafo
                failed.setdefault(name, collections.Counter())[field] += 1
            if kind in ("graphs", "prose") and {*(cands if kind == "graphs" else []), *named} == {name}:
                selfs += 1  # o valor que nomeia só o próprio grafo: contado
            # cada citação: a resolução (o homônimo, julgado pelo maior nível) e cada grafo que a varredura achou
            resolved = set(cands) if kind == "graphs" else set()
            # o grafo que a resolução já achou não conta de novo: um valor, uma citação por grafo
            for group in ([cands] if kind == "graphs" else []) + [[g] for g in named if g not in resolved]:
                others = [c for c in group if c != name]
                if not others or (name not in changed and not any(c in changed for c in others)):
                    continue
                pairs.setdefault((name, worst(others)), collections.Counter())[field] += 1
    hits = broken + len(failed)
    for name, fields in sorted(failed.items()):
        out.append(_("✗ classification cites: {graph} names a graph that does not resolve to a tracked one in {count} "
                     "place(s) ({fields}); a relative citation of a graph has to resolve (it fails closed)").format(
                         graph=name, count=sum(fields.values()), fields=", ".join(f for f in CITE_FIELDS if f in fields)))
    for (name, target), fields in sorted(pairs.items()):
        low, high = level(name), level(target)
        where = ", ".join(f for f in CITE_FIELDS if f in fields)
        if low is None or high is None:
            hits += 1
            out.append(_("✗ classification cites: {graph} cites {target} in {count} place(s) ({fields}), and the level "
                         "of {unknown} is unknown").format(graph=name, target=target, count=sum(fields.values()),
                                                           fields=where, unknown=name if low is None else target))
        elif floor.rank[high] > floor.rank[low]:
            hits += 1
            out.append(_("✗ classification cites: {graph} ({low}) cites {target} ({high}), a higher level, in {count} "
                         "place(s) ({fields})").format(graph=name, low=low, target=target, high=high,
                                                       count=sum(fields.values()), fields=where))
    out.append(_("· --classification-cites: {checked} graph(s) checked, {pairs} pair(s) of graphs cited, {hits} "
                 "failing; not judged: {counted} citation(s) to an absolute path, a URL or a private-cite, {prose} in "
                 "prose and {selfs} to the citing graph itself").format(checked=checked, pairs=len(pairs), hits=hits,
                                                                        counted=counted, prose=prose, selfs=selfs))
    return out, hits > 0


def classification_check(items, floor, level):
    """(linhas, achou): cada grafo de items (floor_graphs) cujo meta.x_classification está no nível do
    --classification-floor ou acima, pela ordem de levels; o grafo sem a chave tem o default_level da política, e o
    que não parseia, não é UTF-8, cujo meta não é mapa ou cujo nível a lista não tem, reprova (a falha fecha)."""
    out, checked, hits = [], 0, 0
    for name, text in items:
        checked += 1
        got = None if text is None else floor.level_of(name, text)
        if got is None:
            hits += 1
            out.append(_("✗ classification floor: {graph} has an unknown level (it is not UTF-8, it does not parse, "
                         "its meta is not a map, or its x_classification is not one of the levels)").format(graph=name))
        elif floor.rank[got] >= floor.ceiling:
            hits += 1
            out.append(_("✗ classification floor: {graph} is at {got}, at or above {level}").format(
                graph=name, got=got, level=level))
    out.append(_("· --classification-floor {level}: {checked} graph(s) checked, {hits} at or above the floor or with "
                 "an unknown level").format(level=level, checked=checked, hits=hits))
    return out, hits > 0


# --classification-downgrade (contrato v4.24): a queda do nível frente à base exige o registro em meta.x_downgrade, com o
# aprovador diferente de quem mudou o nível (a lacuna "The level is declared, not checked", decidida em 2026-11-16)
DOWNGRADE_KEYS = ("from", "to", "reason", "approved_by", "ref", "date")
_DATE = re.compile(r"[0-9]{4}-[0-9]{2}-[0-9]{2}")
_IDENT = re.compile(r"^(.*) <([^<>]*)> \d+ [+-]\d{4}$")


def _meta_of(name, text):
    """O meta (dict) do grafo, ou None quando o texto falta, não parseia ou o meta não é mapa."""
    if text is None:
        return None
    _tree, doc, code = kg_validate.parse_v1(kg_validate.as_source(name, text))
    meta = doc.get("meta") if isinstance(doc, dict) and not code else None
    return meta if isinstance(meta, dict) else None


def _gid_of(name, text):
    meta = _meta_of(name, text)
    gid = meta.get("id") if meta else None
    return gid if isinstance(gid, str) and gid else None


def _filled(value):
    """Texto com algo além de espaço (o Unicode inclusive, a mesma classe do SHOULD)."""
    return isinstance(value, str) and not kg_validate.BLANK.fullmatch(value)


def _is_date(value):
    if not (isinstance(value, str) and _DATE.fullmatch(value)):
        return False
    try:
        datetime.date.fromisoformat(value)
    except ValueError:
        return False
    return True


def _trail(meta):
    trail = meta.get("x_downgrade") if isinstance(meta, dict) else None
    return trail if isinstance(trail, list) else []


def _canon_json(value):
    return json.dumps(value, sort_keys=True, ensure_ascii=False, default=str)


def _record_state(meta, base_metas, old, new):
    """"ok", "missing" (sem trilha), "mismatch" (o último registro não é esta queda ou está fora da forma), "pruned" (a
    trilha da base não é prefixo da de agora: um registro de antes foi apagado ou mudado) ou "reused" (o último
    registro não foi acrescentado depois da trilha da base, ou já estava na trilha de um candidato da base).

    base_metas: os metas dos candidatos da base no nível da base; a trilha que tem de ficar é a mais longa entre eles.
    O registro novo é comparado inteiro com cada registro da base, e a trilha da base, registro a registro: trocar só a
    date de um registro velho não o faz novo, porque a trilha da base deixa de ser prefixo."""
    trail = _trail(meta)
    if not trail:
        return "missing", None
    last = trail[-1]
    if (not isinstance(last, dict) or last.get("from") != old or last.get("to") != new
            or not all(_filled(last.get(k)) for k in ("reason", "approved_by", "ref")) or not _is_date(last.get("date"))):
        return "mismatch", None
    kept = max((_trail(m) for m in base_metas), key=len, default=[])
    if [_canon_json(r) for r in trail[:len(kept)]] != [_canon_json(r) for r in kept]:
        return "pruned", None
    seen = {_canon_json(r) for m in base_metas for r in _trail(m)}
    if len(trail) <= len(kept) or _canon_json(last) in seen:
        return "reused", None
    return "ok", last


def _identities(value):
    """As formas comparáveis de um approved_by: o texto inteiro e, de "Nome <e-mail>", o e-mail; sem caixa."""
    value = value.strip().casefold()
    out = {value}
    m = re.search(r"<([^<>]+)>", value)
    if m:
        out.add(m.group(1).strip())
    return out - {""}


def _now_author(repo):
    """{nome, e-mail} de quem vai commitar, como autor e como committer (git var GIT_AUTHOR_IDENT e
    GIT_COMMITTER_IDENT, com as variáveis do ambiente), ou vazio."""
    who = set()
    for var in ("GIT_AUTHOR_IDENT", "GIT_COMMITTER_IDENT"):
        out = _git_out(repo, "var", var)
        m = _IDENT.match(out.stdout.decode("utf-8", "replace").strip()) if out.returncode == 0 else None
        if m:
            who |= {m.group(1).strip().casefold(), m.group(2).strip().casefold()} - {""}
    return who


class Downgrade:
    """A leitura da base para o --classification-downgrade: os grafos da árvore do ancestral, por caminho, por meta.id e
    pelo rename que o git detecta, com a quebra de reescrita (-B -M)."""

    def __init__(self, repo, sha, floor, from_index):
        self.repo, self.sha, self.floor, self.from_index = repo, sha, floor, from_index
        out = _git_out(repo, "ls-tree", "-r", "-z", "--name-only", sha)
        if out.returncode != 0:
            raise Broken(_("{repo} is not a git repository: {err}").format(
                repo=repo, err=out.stderr.decode("utf-8", "replace").strip()[:200]))
        self.base = {n: None for n in out.stdout.decode("utf-8").split("\0") if n.endswith(GRAPH_SUFFIXES)}
        self._ids = self._renames = None

    def data(self, name):
        if self.base.get(name) is None:
            self.base[name] = _blob(self.repo, self.sha, name) or b""
        return self.base[name]

    def text(self, name):
        return _decoded(self.data(name))

    def by_id(self, gid):
        if self._ids is None:
            self._ids = collections.defaultdict(list)
            for name in self.base:
                found = _gid_of(name, self.text(name))
                if found:
                    self._ids[found].append(name)
        return self._ids.get(gid, [])

    def renamed_from(self, name):
        if self._renames is None:
            # -B quebra a reescrita: o caminho que já existia e recebeu outro conteúdo também pareia pelo rename
            args = ["diff", "-B", "-M", "--name-status", "-z", "--relative"] + (["--cached"] if self.from_index else [])
            out = _git_out(self.repo, *args, self.sha, "--")
            if out.returncode != 0:
                raise Broken(_("{repo} is not a git repository: {err}").format(
                    repo=self.repo, err=out.stderr.decode("utf-8", "replace").strip()[:200]))
            parts, self._renames, i = out.stdout.decode("utf-8").split("\0"), {}, 0
            while i < len(parts) and parts[i]:
                status = parts[i]
                if status[:1] in ("R", "C"):
                    self._renames[parts[i + 2]] = parts[i + 1]
                    i += 3
                else:
                    i += 2
        old = self._renames.get(name)
        return [old] if old in self.base and old != name else []

    def candidates(self, name, text):
        """Os grafos da base que podem ser este: o mesmo caminho, o mesmo meta.id e a origem do rename que o git dá
        (também para o caminho que já existia, pela quebra de reescrita). A falha fecha: o nível da base é o maior
        entre eles. Apagar e recriar com outro caminho, outro meta.id e o conteúdo diluído abaixo da semelhança do git
        não pareia: é lacuna declarada, para o detector de conteúdo."""
        out = [name] if name in self.base else []
        gid = _gid_of(name, text)
        for other in self.renamed_from(name) + (self.by_id(gid) if gid else []):
            if other not in out:
                out.append(other)
        return out

    def rank(self, name, text):
        """O posto do nível (o desconhecido é None), pela ordem de levels."""
        level = None if text is None else self.floor.level_of(name, text)
        return None if level is None else self.floor.rank[level]

    def changers(self, name, paths, base_rank, now_rank):
        """{nome, e-mail} de quem fez as mudanças de nível no intervalo: o autor e o committer de cada commit de
        base..HEAD que tocou um dos caminhos e deixou o nível diferente do anterior, e quem vai commitar, quando o lado
        de agora difere de HEAD."""
        out = _git_out(self.repo, "log", "--reverse", "--topo-order", "-z",
                       "--format=%H%x00%an%x00%ae%x00%cn%x00%ce", f"{self.sha}..HEAD", "--", *paths)
        if out.returncode != 0:
            raise Broken(_("{repo} is not a git repository: {err}").format(
                repo=self.repo, err=out.stderr.decode("utf-8", "replace").strip()[:200]))
        fields = [f for f in out.stdout.decode("utf-8", "replace").split("\0")]
        who, prev, commits = set(), base_rank, 0

        def rank_at(rev):
            for path in paths:
                data = _blob(self.repo, rev, path)
                if data is not None:
                    return True, self.rank(path, _decoded(data))
            return False, None

        for i in range(0, len(fields) - 4, 5):
            sha, people = fields[i].strip(), fields[i + 1:i + 5]
            present, rank = rank_at(sha)
            if present and rank != prev:
                who |= {p.strip().casefold() for p in people} - {""}
                commits += 1
                prev = rank
        present, head = rank_at("HEAD")
        if (head if present else base_rank) != now_rank:
            who |= _now_author(self.repo)
            commits += 1
        return who, commits


def downgrade_check(repo, sha, floor, exclude, from_index):
    """(linhas, achou): cada grafo rastreado de agora (o índice no --touched, a árvore na catraca), fora do --exclude
    explícito, cujo nível caiu frente à base sem o registro da queda em meta.x_downgrade, ou com o approved_by de um
    autor da mudança de nível. A saída nomeia o arquivo e os níveis, nunca o conteúdo."""
    names = _index_graphs(repo) if from_index else tracked_graphs(repo)
    base = Downgrade(repo, sha, floor, from_index)
    levels = sorted(floor.rank, key=floor.rank.get)
    out, checked, drops, hits = [], 0, 0, 0
    for name in names:
        if any(fnmatch.fnmatchcase(name, g) for g in exclude):
            continue
        data = _blob(repo, "", name) if from_index else (pathlib.Path(repo) / name).read_bytes()
        if data is None or (name in base.base and base.data(name) == data):
            continue
        text = _decoded(data)
        cands = base.candidates(name, text)
        if not cands:
            continue  # o grafo novo: não há queda (o piso o julga)
        checked += 1
        now_rank = base.rank(name, text)
        if now_rank is None:
            hits += 1
            out.append(_("✗ classification downgrade: {graph} has an unknown level now (it is not UTF-8, it does not "
                         "parse, its meta is not a map, or its x_classification is not one of the levels)").format(
                             graph=name))
            continue
        ranks = [base.rank(c, base.text(c)) for c in cands]
        # o nível desconhecido na base conta como o mais alto de levels: a falha fecha, e o registro a partir dele cura
        base_rank = max(len(levels) - 1 if r is None else r for r in ranks)
        if now_rank >= base_rank:
            continue
        drops += 1
        old, new = levels[base_rank], levels[now_rank]
        at_base = [c for c, r in zip(cands, ranks) if (len(levels) - 1 if r is None else r) == base_rank]
        state, record = _record_state(_meta_of(name, text), [_meta_of(c, base.text(c)) for c in at_base], old, new)
        if state == "missing":
            hits += 1
            out.append(_("✗ classification downgrade: {graph} went from {old} to {new} without a downgrade record (the "
                         "last entry of meta.x_downgrade, from {old} to {new}, with reason, approved_by, ref and "
                         "date)").format(graph=name, old=old, new=new))
            continue
        if state == "mismatch":
            hits += 1
            out.append(_("✗ classification downgrade: {graph} went from {old} to {new}, and the last entry of "
                         "meta.x_downgrade does not record this drop (from {old} to {new}, with reason, approved_by "
                         "and ref not empty and date YYYY-MM-DD)").format(graph=name, old=old, new=new))
            continue
        if state == "pruned":
            hits += 1
            out.append(_("✗ classification downgrade: {graph} went from {old} to {new}, and meta.x_downgrade does not "
                         "keep the trail of the base: the entries already there stay as they were, and the new one is "
                         "appended after them").format(graph=name, old=old, new=new))
            continue
        if state == "reused":
            hits += 1
            out.append(_("✗ classification downgrade: {graph} went from {old} to {new}, and the last entry of "
                         "meta.x_downgrade was already in the base: a new drop takes a new entry").format(
                             graph=name, old=old, new=new))
            continue
        paths = [name] + [c for c in cands if c != name]
        who, commits = base.changers(name, paths, base_rank, now_rank)
        if _identities(record["approved_by"]) & who:
            hits += 1
            out.append(_("✗ classification downgrade: {graph} went from {old} to {new}, and approved_by names an author "
                         "or committer of a change of the level since {base} ({count} change(s)): the approver is "
                         "another person").format(graph=name, old=old, new=new, base=sha[:12], count=commits))
    out.append(_("· --classification-downgrade: {checked} changed graph(s) compared with {base}, {drops} downgrade(s), "
                 "{hits} failed").format(checked=checked, base=sha[:12], drops=drops, hits=hits))
    return out, hits > 0


def _source_paths(kg_trace, node, graph, repo, tracked):
    """Os caminhos do repo que o provenance.source de um nó pode nomear: o resolvido e, para a fonte que sumiu, os três
    candidatos (a raiz, a pasta do grafo e a pasta pai dela), para casar com o git diff."""
    prov = node.get("provenance")
    if not isinstance(prov, dict) or not isinstance(prov.get("source"), str):
        return set()
    gdir = pathlib.PurePosixPath(graph).parent
    kind, target, found = kg_trace.locate_source(prov["source"], gdir.as_posix(), pathlib.Path(repo), tracked)
    if kind == "resolved":
        return {found[0]}
    if kind not in ("missing", "untracked"):
        return set()
    return {pathlib.PurePosixPath(target).as_posix(), (gdir / target).as_posix(), (gdir.parent / target).as_posix()}


def changed_paths(repo, sha):
    """Os caminhos (relativos a --repo) que mudaram entre o ancestral e a árvore de trabalho, os apagados inclusive."""
    out = _git_out(repo, "diff", "--name-only", "--relative", "--no-renames", "-z", sha, "--")
    if out.returncode != 0:
        raise Broken(_("{repo} is not a git repository: {err}").format(
            repo=repo, err=out.stderr.decode("utf-8", "replace").strip()[:200]))
    return {n for n in out.stdout.decode("utf-8").split("\0") if n}


def contract_identity():
    """O nome do schema MUST e o sha256 dos dois schemas: um patch que muda o contrato sem renomear muda a identidade."""
    digest = hashlib.sha256()
    for p in (kg_validate.CONTRACT_MUST, kg_validate.CONTRACT_SHOULD):
        digest.update(p.read_bytes())
    return kg_validate.CONTRACT_MUST.name, digest.hexdigest()


def kit_version():
    """A versão da release do kit que mede (spec/release.json ao lado do contrato: no repo, no vendor e no pacote), ou
    None quando não há como ler."""
    try:
        version = json.loads((kg_validate.CONTRACT_MUST.parent / "release.json").read_text(encoding="utf-8"))["version"]
        return tuple(int(x) for x in version.split(".")) and version
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        return None


def _vtuple(v):
    try:
        return tuple(int(x) for x in str(v).split("."))
    except ValueError:
        return None


def is_bench_vendor():
    """O kit roda de um vendor de bancada (o carimbo diz unreleased)."""
    stamp = kg_validate.CONTRACT_MUST.resolve().parent.parent / ".kg-ssot-version"
    try:
        data = json.loads(stamp.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return False
    return isinstance(data, dict) and bool(data.get("unreleased") or data.get("tag") == "unreleased")


def stamp_problems(allow_unreleased=False):
    """Quando o gate roda de um vendor (a raiz do kit tem o carimbo .kg-ssot-version), o sha256 dos dois schemas tem
    de ser o carimbado. É a defesa da identidade composta: a troca de identidade deixou de reprovar sozinha, e um
    schema do vendor afrouxado à mão não pode passar como contrato novo. Fora de um vendor (o repo do produto, o
    pacote instalado), não há carimbo e não há o que conferir."""
    root = kg_validate.CONTRACT_MUST.resolve().parent.parent
    stamp = root / ".kg-ssot-version"
    if not stamp.is_file():
        if root.parent.name == "vendor":  # um vendor sem o carimbo: apagado, e com ele a conferência
            return [_("✗ vendor without a stamp: {stamp} is missing (run kg_vendor.py check; the gate has nothing to"
                      " verify the contract against)").format(stamp=stamp)]
        return []
    try:
        data = json.loads(stamp.read_text(encoding="utf-8"))
        files = data.get("files")
    except (OSError, json.JSONDecodeError, AttributeError) as exc:
        raise Broken(_("unreadable vendor stamp ({stamp}): {exc}").format(stamp=stamp, exc=exc)) from exc
    if not isinstance(files, dict):
        raise Broken(_("vendor stamp out of format ({stamp}): files").format(stamp=stamp))
    out = []
    if (data.get("unreleased") or data.get("tag") == "unreleased") and not allow_unreleased:
        # o vendor de bancada (kg_vendor update --ref) mede um commit que ainda não é release: o gate não o aceita
        # como release, como o check (desde a 4.24, achado do Elenxo da SAC-236)
        out.append(_("✗ bench vendor: {stamp} says unreleased (commit {commit}); a release comes from update --tag, "
                     "and the bench passes --allow-unreleased").format(stamp=stamp,
                                                                        commit=str(data.get("commit"))[:12]))
    for schema in (kg_validate.CONTRACT_MUST, kg_validate.CONTRACT_SHOULD):
        rel = schema.resolve().relative_to(root).as_posix()
        if files.get(rel) != hashlib.sha256(schema.read_bytes()).hexdigest():
            out.append(_("✗ vendor contract differs from the stamp: {rel} (run kg_vendor.py check; the schema is not"
                         " the one from the stamped release)").format(rel=rel))
    return out


TOUCHED_CODES = ("integrity.bare-decision", "integrity.superseded-without-successor", "integrity.valid-from-status-conflict")
STRICT_PROFILES = kg_validate._ROOT / "spec" / "kg-strict-profiles.json"


def profile_codes(name, path=None):
    """Os códigos que o perfil estrito cobra no nó tocado, lidos do mapa (spec/kg-strict-profiles.json): Broken (rc 2)
    para o perfil que o mapa não tem, ou para o mapa que não se lê."""
    path = pathlib.Path(path) if path is not None else STRICT_PROFILES
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise Broken(_("the strict profiles map does not read: {path} ({error})").format(path=path, error=exc)) from exc
    profiles = data.get("profiles") if isinstance(data, dict) else None
    profile = profiles.get(name) if isinstance(profiles, dict) else None
    codes = profile.get("touched_codes") if isinstance(profile, dict) else None
    if not isinstance(codes, list) or not codes or not all(isinstance(c, str) and c for c in codes):
        known = ", ".join(sorted(profiles)) if isinstance(profiles, dict) else ""
        raise Broken(_("unknown strict profile: {name} (the map has: {known})").format(name=repr(name), known=known))
    return tuple(codes)


def _node_debt(text, codes=TOUCHED_CODES, counted=False):
    """(nós por id, {(id, código)} da dívida do --touched) de um grafo, ou (None, None) se ele não parseia.

    codes: os códigos cobrados, TOUCHED_CODES ou os de um perfil estrito. Os de coerência saem do lugar que o leitor dá;
    o form.* do SHOULD, do caminho do erro no nó (nodes[i]); o yaml.unquoted-date, que o leitor dá por arquivo, cai no
    nó cuja subárvore tem a data sem aspas (o parse a guarda como UnquotedDate). A data sem aspas fora de um nó (no meta,
    numa aresta) não é de nó nenhum e não é cobrada por perfil: fica com o aviso do arquivo.
    counted (v4.35): a dívida sai como Counter de (id, código) → ocorrências, para a herança comparar com a contagem
    do grafo; o mesmo código repetido num nó (o preço sem aspas em cada faixa do x_price_item) conta cada vez."""
    _head, doc, err = kg_validate.parse_v1(text)
    if err or not isinstance(doc, dict):
        return None, None
    listed = doc.get("nodes") if isinstance(doc.get("nodes"), list) else []
    by_id, by_place, by_index = {}, {}, {}
    for i, n in enumerate(listed):
        if isinstance(n, dict) and isinstance(n.get("id"), str) and n["id"]:
            by_id[n["id"]] = n
            by_place[kg_validate.item_place("nodes", i, n)] = n["id"]
            by_index[i] = n["id"]
    debt = collections.Counter((by_place[place], code) for code, place in kg_validate.coherence_located(doc)
                               if code in codes and place in by_place)
    if "yaml.unquoted-date" in codes:
        debt.update((nid, "yaml.unquoted-date") for nid, n in by_id.items() if kg_validate._has_unquoted_date(n))
    if any(c.startswith("form.") for c in codes):
        should = kg_validate._validator_at(str(kg_validate.CONTRACT_SHOULD))
        for e in should.iter_errors(doc):
            path = list(e.absolute_path)
            if len(path) >= 2 and path[0] == "nodes" and path[1] in by_index:
                debt.update((by_index[path[1]], c) for c in kg_validate.form_codes(e) if c in codes)
    return by_id, (debt if counted else set(debt))


STAMP_FIELDS = ("verified_at", "verified_against")  # uma rodada de frescor carimba em massa e não paga a dívida do nó


def _method_canon(node):
    """O nó com a classe de provenance.method em português trocada pela canônica em inglês, pelo mapa do validador.

    O kg_migrate.py methods apply troca em massa só esse prefixo e não paga a dívida do nó, como o carimbo de frescor.
    Só a classe que é exatamente um apelido, seguida de ': ', é trocada; o detalhe fica byte a byte. Outra classe, outra
    caixa, o acento decomposto, outro detalhe ou a provenance que some continuam diferentes."""
    prov = node.get("provenance")
    method = prov.get("method") if isinstance(prov, dict) else None
    if isinstance(method, str):
        head, sep, tail = method.partition(": ")
        if sep and head in kg_validate.METHOD_ALIASES:
            return {**node, "provenance": {**prov, "method": kg_validate.METHOD_ALIASES[head] + sep + tail}}
    return node


def _canon(node):
    """A forma de comparar dois nós, sem o carimbo e com a classe do method canônica: 1 e true são campos diferentes, e
    .nan é igual a si mesmo, o que o == não dá."""
    body = {k: v for k, v in _method_canon(node).items() if k not in STAMP_FIELDS}
    try:
        return json.dumps(body, sort_keys=True, ensure_ascii=False, default=str)
    except TypeError:  # chave de tipos misturados, que já reprova no MUST
        return repr(body)


# A dívida herdada (a melhoria (d), decidida pelo maestro em 2026-11-28 depois de um Delphi com as sessões): o código
# SHOULD que o contrato passou a emitir numa versão, com a versão em que entrou. Só um código desta tabela pode ser
# herdado, e só quando a base foi gravada com um contrato anterior a ela: o código fora da tabela compara como antes
# (PIOROU com aceite). A tabela cresce a cada contrato que acrescenta aviso SHOULD; o que já está nela não muda.
# Critério de entrada: só código LOCAL AO NÓ, decidido pelos campos do próprio nó fora de STAMP_FIELDS (o hash do nó não
# vê o carimbo, o meta, as arestas declaradas em outro grafo nem o conteúdo do trace: um código que dependa deles seria
# herdado sem o nó estar intacto de fato). A versão de contrato sem código SHOULD novo vai em INHERIT_NONE, para que o
# teste de cobertura lembre de toda versão nova (test_toda_versao_do_contrato_esta_numa_das_duas_tabelas).
# v4.30: o integrity.inverted-supports fica de fora pelo critério, como o answered-question-open do v4.29: depende do
# node_type dos DOIS nós da aresta, e o hash do nó vê a aresta, mas não o tipo do nó do outro lado. A claim intacta
# cuja SUPPORTS passa a avisar porque o alvo virou evidence compara como antes (PIOROU com aceite). Sem código novo na
# tabela, a versão vai aqui.
INHERIT_NONE = ("4.30",)
INHERIT_SINCE = {
    "form.enum.node.x_valid_from_status": "4.28",
    "integrity.web-evidence-without-valid-from": "4.28",
    "integrity.valid-from-status-conflict": "4.28",
    "integrity.valid-from-status-none-on-evidence": "4.28",
    # v4.29: o trace é campo do próprio nó, e entra. O integrity.answered-question-open (também do v4.29) fica de fora
    # pelo critério: depende do status de OUTRA decisão, que o hash da pergunta não vê. A pergunta intacta que passa a
    # avisar porque a decisão fechou compara como antes (PIOROU com aceite).
    "integrity.trace-not-a-path": "4.29",
    # v4.31: o nó de medição. Os três avisos de coerência olham só o x_measurement e o x_measured_under do próprio nó, e
    # entram; os da forma do perfil também (a tabela _MEASUREMENT_FORM, abaixo). Fica de fora, por não ter nome fixo, a
    # chave desconhecida dentro do perfil (form.unknown-key.node.x_measurement.<nome>), que compara como antes (PIOROU
    # com aceite), e o form.pattern.node.provenance.locator do scheme receipt, código que já existia para os outros
    # schemes e que esta tabela não pode passar a herdar.
    "integrity.measurement-without-rule": "4.31",
    "integrity.measurement-window-inverted": "4.31",
    "integrity.measurement-fp-exceeds-sample": "4.31",
}
# v4.31: os códigos da forma do x_measurement, por tipo de regra e campo (o form.<tipo>.node.x_measurement.<campo> que o
# schema SHOULD emite); "" é o próprio perfil, e key é o nome de chave que não é slug.
_MEASUREMENT_FORM = {
    "required": ("metric", "window", "source", "contestable_by", "metric.name", "window.from", "window.to",
                 "fp_sample.n", "fp_sample.false_positives", "fp_sample.method"),
    "type": ("", "metric", "window", "source", "contestable_by", "fp_sample", "metric.name", "metric.unit",
             "window.from", "window.to", "fp_sample.n", "fp_sample.false_positives", "fp_sample.method"),
    "range": ("metric.name", "metric.unit", "source", "contestable_by", "fp_sample.n", "fp_sample.false_positives",
              "fp_sample.method"),
    "pattern": ("window.from", "window.to", "key", "metric.key", "window.key", "fp_sample.key"),
}
INHERIT_SINCE.update({f"form.{kind}.node.x_measurement{'.' + field if field else ''}": "4.31"
                      for kind, fields in _MEASUREMENT_FORM.items() for field in fields})
# v4.32: o ledger de decisões. Os códigos da forma do x_decision olham só o próprio nó (o perfil e o node_type, no caso
# do form.misplaced.node.x_decision), e entram, menos a chave desconhecida dentro do perfil, que não tem nome fixo. O
# integrity.decision-theme-without-supersedes fica de fora pelo critério, como o answered-question-open do v4.29:
# depende do theme, do status e das arestas SUPERSEDES de OUTRA decisão, que o hash do nó não vê. A decisão intacta
# que passa a avisar porque outra do mesmo tema fechou compara como antes (PIOROU com aceite).
_DECISION_FORM = {
    "required": ("decided_by", "source_url", "rejected", "theme"),
    "type": ("", "decided_by", "source_url", "rejected", "theme", "rejected.item"),
    "pattern": ("decided_by", "source_url", "theme", "rejected.item", "key"),
    "misplaced": ("",),
}
INHERIT_SINCE.update({f"form.{kind}.node.x_decision{'.' + field if field else ''}": "4.32"
                      for kind, fields in _DECISION_FORM.items() for field in fields})
# v4.33: o perfil de verificação. Os códigos da forma do x_verification olham só o próprio nó (o perfil e o node_type,
# no caso do form.misplaced.node.x_verification), e entram, menos a chave desconhecida dentro do perfil, que não tem nome
# fixo. Os dois avisos de coerência também entram: olham o verdict do próprio nó e o edge_type das arestas que SAEM
# dele (edges e external_edges com from = o id), que o hash do nó vê (node_hashes), e não procuram o nó do outro lado.
# A verificação intacta, com as mesmas arestas, é dívida herdada.
_VERIFICATION_FORM = {
    "required": ("method", "independent_path", "verdict", "divergence"),
    "type": ("", "method", "independent_path", "external_truth", "divergence"),
    "pattern": ("method", "independent_path", "external_truth", "divergence", "key"),
    "enum": ("verdict",),
    "misplaced": ("",),
}
INHERIT_SINCE.update({f"form.{kind}.node.x_verification{'.' + field if field else ''}": "4.33"
                      for kind, fields in _VERIFICATION_FORM.items() for field in fields})
INHERIT_SINCE.update({"integrity.verification-without-delivery": "4.33",
                      "integrity.verification-verdict-edge-mismatch": "4.33"})
# v4.34: a relação da verdade externa com o autor e o motivo do unverifiable. O form.exclusive.node.x_verification saiu
# do contrato (ninguém mais o emite, e a dívida que o citava cai); os códigos novos olham só o próprio nó, inclusive o
# aviso de refutação sem terceiro, que lê o verdict e o external_relation do nó e nenhuma aresta.
_VERIFICATION_FORM_434 = {
    "required": ("unresolved_reason",),
    "type": ("unresolved_reason",),
    "pattern": ("unresolved_reason",),
    "enum": ("external_relation",),
}
INHERIT_SINCE.update({f"form.{kind}.node.x_verification.{field}": "4.34"
                      for kind, fields in _VERIFICATION_FORM_434.items() for field in fields})
INHERIT_SINCE["integrity.verification-diverged-without-third-party"] = "4.34"
# v4.35: o núcleo do item de tabela de preço (o perfil x_price_item), julgado só pela forma de campos do próprio nó: o
# preço fora de texto decimal (o número sem aspas, form.type, ou o texto que não é decimal, form.pattern) e a moeda fora
# da ISO 4217 em maiúsculas. O nó intacto que já levava o perfil herda o aviso; o tocado é cobrado.
_PRICE_ITEM_FIELDS_435 = ("price", "unit_amount", "flat_amount", "price_currency", "tiers.unit_amount",
                          "tiers.flat_amount")
INHERIT_SINCE.update({f"form.{kind}.node.x_price_item.{field}": "4.35"
                      for kind in ("type", "pattern") for field in _PRICE_ITEM_FIELDS_435})
# v4.36: a verdade externa sem a relação (external_truth em texto não vazio e sem external_relation), julgada só pelo
# próprio nó. O nó intacto que já trazia a verdade externa sem a relação herda o aviso; o tocado é cobrado.
INHERIT_SINCE["form.required.node.x_verification.external_relation"] = "4.36"
# v4.37: o evento externo (o perfil x_event, com os nomes do núcleo do CloudEvents 1.0), julgado só pela forma do próprio
# nó: o perfil fora de mapa, o atributo obrigatório ausente, o null ou o tipo errado, o texto vazio e o time fora do RFC
# 3339. O nó intacto que já levava o perfil herda o aviso; o tocado é cobrado. O time sem aspas é o yaml.unquoted-date,
# que já existia e segue como antes.
_EVENT_FORM_437 = {
    "type": ("", "id", "source", "specversion", "type", "time", "subject", "datacontenttype", "dataschema"),
    "required": ("id", "source", "specversion", "type"),
    "range": ("id", "source", "specversion", "type", "subject", "datacontenttype", "dataschema"),
    "pattern": ("time",),
}
INHERIT_SINCE.update({f"form.{kind}.node.x_event{'.' + field if field else ''}": "4.37"
                      for kind, fields in _EVENT_FORM_437.items() for field in fields})


def _canon_edge(edge):
    try:
        return json.dumps(edge, sort_keys=True, ensure_ascii=False, default=str)
    except TypeError:
        return repr(edge)


def node_hashes(text):
    """{id: hash} de cada nó com id único, ou None se o grafo não parseia. O hash é do nó na forma do --touched (sem o
    carimbo, com a classe do method canônica) e das arestas que saem dele ou chegam a ele, em edges e external_edges:
    o nó cujo contexto mudou (perdeu ou ganhou aresta, ou a aresta mudou de tipo ou de ponta) não é intacto, mesmo com
    o texto igual. O conteúdo do arquivo citado em trace não entra (limite declarado)."""
    _head, doc, err = kg_validate.parse_v1(text)
    if err or not isinstance(doc, dict):
        return None
    listed = doc.get("nodes") if isinstance(doc.get("nodes"), list) else []
    nodes = [n for n in listed if isinstance(n, dict) and isinstance(n.get("id"), str) and n["id"]]
    seen = collections.Counter(n["id"] for n in nodes)
    edges = [e for key in ("edges", "external_edges") if isinstance(doc.get(key), list)
             for e in doc[key] if isinstance(e, dict)]
    out = {}
    for n in nodes:
        nid = n["id"]
        if seen[nid] > 1:  # id repetido não identifica nó: fica sem hash, e a dívida dele nunca é herdada
            continue
        ctx = sorted(_canon_edge(e) for e in edges if e.get("from") == nid or e.get("to") == nid)
        body = _canon(n) + "\n" + "\n".join(ctx)
        out[nid] = hashlib.sha256(body.encode("utf-8")).hexdigest()[:32]
    return out


IDENTITIES = kg_validate.CONTRACT_MUST.parent / "kg-contract-identities.json"  # gerada das tags (tools/kg_identities.py)


def published_identities(path=None):
    """{(nome do schema MUST, sha256 dos dois schemas): versão do contrato} das releases publicadas, da tabela embarcada
    no kit; {} quando ela falta ou não se lê (aí a leitura pelo commit falha fechado)."""
    try:
        data = json.loads(pathlib.Path(path or IDENTITIES).read_text(encoding="utf-8"))
        return {(r["contract"], r["contract_sha256"]): r["contract_version"] for r in data["identities"]
                if isinstance(r, dict) and isinstance(r.get("contract_version"), str) and _vtuple(r["contract_version"])}
    except (OSError, ValueError, KeyError, TypeError):
        return {}


def legacy_reference(repo, base_path, base):
    """(None, motivo) ou (commit, versão): para a base gravada antes da dívida trazida pelo contrato (sem a versão do
    contrato nem o hash por nó), o commit que a gravou pela última vez, de onde saem os grafos como estavam, e a versão do
    contrato que a gravou, lida da tabela das identidades publicadas (spec/kg-contract-identities.json, gerada das tags)
    pela identidade que a base gravou: não depende do kit estar no histórico (o pacote, a imagem) nem da linha
    CONTRACT_VERSION de um kit que poderia estar adulterado.

    Falha fechada, com o motivo: base fora do repo ou fora do git, clone raso, base com mudança desde o commit, commit
    não achado, ou identidade fora da tabela."""
    repo = pathlib.Path(repo)
    try:
        rel = pathlib.Path(base_path).resolve().relative_to(repo.resolve()).as_posix()
    except ValueError:
        return None, _("the baseline is outside the repository")
    if _git_out(repo, "rev-parse", "--is-inside-work-tree").returncode != 0:
        return None, _("the repository is not git")
    shallow = _git_out(repo, "rev-parse", "--is-shallow-repository")
    if shallow.returncode != 0 or shallow.stdout.decode("ascii", "replace").strip() != "false":
        return None, _("shallow clone: the history that wrote the baseline may be missing (fetch-depth: 0)")
    status = _git_out(repo, "status", "--porcelain", "--", rel)
    if status.returncode != 0 or status.stdout.strip():
        return None, _("the baseline changed since its last commit")
    out = _git_out(repo, "log", "-1", "--format=%H", "--", rel)
    sha = out.stdout.decode("ascii", "replace").strip() if out.returncode == 0 else ""
    if not sha:
        return None, _("no commit wrote the baseline")
    version = published_identities().get((base.get("contract"), base.get("contract_sha256")))
    if version is None:
        return None, _("the contract identity the baseline recorded is not one of a published release")
    return sha, version


def fill_from_commit(repo, base, sha, version):
    """Completa a base antiga com a versão do contrato e o hash por nó de cada grafo como estava no commit sha."""
    for rec in (base.get("_records") or {}).values():
        if isinstance(rec.get("nodes"), dict):
            continue
        before = _base_text(repo, sha, rec["graph"])
        hashes = node_hashes(before) if before is not None else None
        if hashes is not None:
            rec["nodes"] = hashes
    base["contract_version"] = version


def inherited_debt(base, measured, texts, hashes):
    """(None, None) quando a dívida herdada não se aplica (base sem hash por nó ou sem a versão do contrato: gravada antes
    da melhoria, ou o arquivo único); senão ({código: n}, {grafo: {código: n}}): as ocorrências de um código NOVO do
    contrato (INHERIT_SINCE, posterior à versão da base) em nós intactos (o hash da base igual ao de agora) de grafos que
    a base já tinha. Na granularidade graph, o grafo só é herdado quando toda ocorrência do código está em nó intacto."""
    recs, version = base.get("_records"), base.get("contract_version")
    if recs is None or version is None or not _vtuple(version):
        return None, None
    new_codes = {c for c, v in INHERIT_SINCE.items() if _vtuple(v) > _vtuple(version)}
    total, per_graph = collections.Counter(), {}
    if not new_codes:
        return total, per_graph
    node_gran = base.get("granularity", "graph") == "node"
    for name, r in sorted(measured.items()):
        here = new_codes & set(r["should"])
        rec = recs.get(name)
        if not here or rec is None or not isinstance(rec.get("nodes"), dict):
            continue  # grafo novo, ou registro sem hash: cobra como antes
        _nodes, debt = _node_debt(texts[name], here, counted=True)
        if debt is None:
            continue
        now_hash, old_hash = hashes.get(name) or {}, rec["nodes"]
        intact = collections.Counter()  # ocorrências em nó intacto (v4.35: o código repetido no nó conta cada vez)
        for (nid, code), k in debt.items():
            if nid in old_hash and old_hash[nid] == now_hash.get(nid):
                intact[code] += k
        counts = r.get("should_counts") or {c: 1 for c in r["should"]}
        for code in sorted(here):
            if node_gran:
                n = min(intact[code], counts.get(code, 0))
            else:
                n = 1 if intact[code] and intact[code] == counts.get(code, 0) else 0
            if n:
                total[code] += n
                per_graph.setdefault(name, {})[code] = n
    return total, per_graph


def _git_out(repo, *args):
    return subprocess.run(["git", "-C", str(repo), *args], capture_output=True)


def _common_ancestor(repo, rev):
    """O ancestral comum de rev e HEAD: comparar com a ponta de rev poria na conta os nós que a main ganhou depois."""
    if not rev or rev.startswith("-"):
        raise Broken(_("invalid revision {rev}: it cannot be empty or start with '-'").format(rev=repr(rev)))
    hint = _("if this is a shallow clone, it needs the history (fetch-depth: 0)")
    if _git_out(repo, "rev-parse", "--verify", "-q", "--end-of-options", rev + "^{commit}").returncode != 0:
        raise Broken(_("revision {rev} not found in {repo}: {hint}").format(rev=rev, repo=repo, hint=hint))
    out = _git_out(repo, "merge-base", "--end-of-options", rev, "HEAD")
    if out.returncode != 0:
        raise Broken(_("no common ancestor between {rev} and HEAD: {hint}").format(rev=rev, hint=hint))
    return out.stdout.decode("ascii").strip()


def _base_text(repo, rev, name):
    # ./ porque o caminho vem relativo a --repo, e o git show sem ele resolve a partir da raiz do repositório; o fim de
    # linha normalizado é o que o read_text da árvore de trabalho faz
    out = _git_out(repo, "show", f"{rev}:./{name}")
    if out.returncode != 0:
        return None
    # na forma do leitor, como o corpus: o .kg.json da base é lido no perfil JSON, nunca pelo loader YAML
    return kg_validate.as_source(name, out.stdout.decode("utf-8", "replace").replace("\r\n", "\n").replace("\r", "\n"))


def touched_debt(repo, rev, items, exclude, skip_vendor=True, codes=TOUCHED_CODES, gone=None):
    """(sha do ancestral, [(grafo, id, código)], grafos alterados): a dívida nos nós tocados desde o ancestral comum.
    codes: TOUCHED_CODES, ou os do perfil estrito pedido com --profile. gone: os caminhos da base que sumiram, dados por
    quem chama (o --staged os tira do índice); sem ele, o que não está no disco (o --touched, que julga a árvore)."""
    sha = _common_ancestor(repo, rev)
    out = _git_out(repo, "ls-tree", "-r", "-z", "--name-only", sha)
    if out.returncode != 0:
        raise Broken(_("{repo} is not a git repository: {err}").format(
            repo=repo, err=out.stderr.decode("utf-8", "replace").strip()[:200]))
    listed = [n for n in out.stdout.decode("utf-8").split("\0") if n]
    vendors = kg_validate.vendor_dirs(listed)
    names = {n for n in listed if selected(n, exclude) and not (skip_vendor and kg_validate.in_vendor(n, vendors))}
    renamed = None  # meta.id → [caminhos da base que sumiram], lido só quando aparece um caminho novo
    found, changed = [], 0
    for name, text in items:
        before = _base_text(repo, sha, name) if name in names else None
        if before is None:
            if renamed is None:
                renamed = collections.defaultdict(list)
                for old in names:
                    if (old in gone) if gone is not None else not (pathlib.Path(repo) / old).is_file():
                        renamed[graph_id(_base_text(repo, sha, old) or "")].append(old)
            twins = renamed.get(graph_id(text), []) if graph_id(text) else []
            before = _base_text(repo, sha, twins[0]) if len(twins) == 1 else None
        if before == text:
            continue
        changed += 1
        now_nodes, now_debt = _node_debt(text, codes)
        if now_nodes is None:
            raise Broken(_("changed graph does not parse: {name}").format(name=name))
        old_nodes, old_debt = _node_debt(before, codes) if before is not None else ({}, set())
        old_nodes, old_debt = old_nodes or {}, old_debt or set()
        for nid, code in sorted(now_debt):
            if nid not in old_nodes or _canon(old_nodes[nid]) != _canon(now_nodes[nid]) or (nid, code) not in old_debt:
                found.append((name, nid, code))
    return sha, found, changed


GRANULARITIES = ("graph", "node")


def numbers(measured, granularity="graph"):
    failing = {n: r["must"] for n, r in sorted(measured.items()) if r["must"]}
    if granularity == "node":
        debt = collections.Counter()
        for r in measured.values():
            debt.update(r.get("should_counts") or {c: 1 for c in r["should"]})
    else:
        debt = collections.Counter(c for r in measured.values() for c in set(r["should"]))
        for r in measured.values():  # v4.28: a contagem do unknown é por nó em qualquer granularidade
            n = (r.get("should_counts") or {}).get(kg_validate.UNKNOWN_DATE_METRIC)
            if n:
                debt[kg_validate.UNKNOWN_DATE_METRIC] += n - 1
    name, digest = contract_identity()
    out = {"contract": name, "contract_sha256": digest, "graphs": len(measured), "failing": failing,
           "debt": dict(sorted(debt.items()))}
    version = kit_version()
    if version:
        out["kit"] = version
    if granularity != "graph":
        out["granularity"] = granularity
    return out


# A piora fica gravada na base (accepted_regressions[].worse) sempre em pt-BR, a língua de antes da 4.18.0: o conteúdo
# da base é dado, não saída humana, e não pode mudar com a língua de quem roda o --update.
_RECORDED = {
    "{name} fails MUST: {codes}": "{name} falha no MUST: {codes}",
    "{name} gained a MUST code: {codes}": "{name} ganhou código MUST: {codes}",
    "debt.{code}: {want} → {got}": "debt.{code}: {want} → {got}",
    "kit {kit} is older than the baseline's ({base_kit}): a rule only the new release had would stop being measured"
    " (roll the kit back, or accept with --update --accept-regression)":
        "kit {kit} é mais antigo que o da base ({base_kit}): uma regra que só a release nova tinha deixaria de ser"
        " medida (volte o kit, ou aceite com --update --accept-regression)",
}


def compare(base, now, present=None, debt_now=None, strict_identity=False, recorded=None, inherited=None):
    """(rc, linhas, piorou), por grafo em failing e por código em debt. present: os grafos medidos agora. debt_now: a
    dívida de agora medida na granularidade da BASE, para a passada que troca a granularidade comparar maçã com maçã.
    recorded: uma lista que recebe cada piora no texto que a base grava (pt-BR, independente da língua da saída).

    A identidade do contrato (nome do schema MUST e sha256 dos schemas) é composta desde a 4.16.0: ela segue gravada e
    acusada quando muda, mas quem decide o rc é a comparação, feita com o contrato de agora. A troca sem veredito
    trocado passa com aviso, e a regra nova que piora um grafo reprova pela comparação. strict_identity volta ao rc 1
    de antes em toda troca de identidade. inherited: {código: n}, a dívida herdada desta passada (inherited_debt),
    que sai da conta antes de comparar e aparece numa linha própria."""
    rc, lines, worse_any = 0, [], False
    inherited = inherited or {}

    def worse(msgid, **kw):
        nonlocal rc, worse_any
        rc, worse_any = 1, True
        lines.append(_("✗ WORSE  {what}").format(what=_(msgid).format(**kw)))
        if recorded is not None:
            recorded.append("✗ PIOROU  " + _RECORDED[msgid].format(**kw))

    for key in ("contract", "contract_sha256"):
        if base.get(key) != now[key]:
            if strict_identity:
                rc = 1
                lines.append(_("✗ identity {key}: the baseline is from {old}, the measurement is from {new} — the"
                               " comparison below is against the old baseline; write the new baseline with --update in"
                               " the same PR").format(key=key, old=repr(base.get(key)), new=repr(now[key])))
            else:
                lines.append(_("· identity {key}: the baseline is from {old}, the measurement is from {new} — the"
                               " comparison below decides the verdict, measured with the current contract; write the"
                               " new identity with --update whenever you want").format(
                                   key=key, old=repr(base.get(key)), new=repr(now[key])))
    old_kit, new_kit = _vtuple(base.get("kit")), _vtuple(now.get("kit"))
    if old_kit and new_kit and new_kit < old_kit:
        worse(N_("kit {kit} is older than the baseline's ({base_kit}): a rule only the new release had would stop "
                 "being measured (roll the kit back, or accept with --update --accept-regression)"),
              kit=now["kit"], base_kit=base["kit"])
    for old, new, gid in base.get("moved", ()):
        lines.append(_("· {old} → {new}: the baseline record followed meta.id {gid} (git mv); if {new} is a new graph"
                       " with the same meta.id, its inherited debt came from the deleted graph — check it in the PR")
                     .format(old=old, new=new, gid=repr(gid)))
    want_f, got_f = base.get("failing", {}), now["failing"]
    for name in sorted(set(want_f) | set(got_f)):
        want, got = set(want_f.get(name, ())), set(got_f.get(name, ()))
        if name not in want_f:
            worse(N_("{name} fails MUST: {codes}"), name=name, codes=", ".join(sorted(got)))
        elif got - want:
            worse(N_("{name} gained a MUST code: {codes}"), name=name, codes=", ".join(sorted(got - want)))
        elif present is not None and name not in present:
            lines.append(_("· {name} left the corpus (it was in the inherited debt; lock it in with kg_gate.py --update)")
                         .format(name=name))
        elif got < want:
            if got:
                lines.append(_("↑ improved {name}: {codes} gone (lock in the gain: kg_gate.py --update)")
                             .format(name=name, codes=", ".join(sorted(want - got))))
            else:
                lines.append(_("↑ improved {name}: passes MUST (lock in the gain: kg_gate.py --update)").format(name=name))
    want_d, got_d = base.get("debt", {}), now["debt"]
    g_base, g_now = base.get("granularity", "graph"), now.get("granularity", "graph")
    if g_base != g_now:
        if debt_now is None:
            raise ValueError(_("granularity changed without the debt measured at the baseline's granularity"))
        got_d = debt_now  # compara na unidade da base: trocar não é piora, mas a piora que vier junto aparece
        lines.append(_("· debt granularity changed: baseline by {old}, new by {new} — the debt is compared by {old},"
                       " and the new baseline is written by {new}").format(old=g_base, new=g_now))
    for code, n in sorted((base.get("inherited") or {}).items()):
        lines.append(_("· contract-carried debt in the baseline {code}: {n} (it may only fall)").format(code=code, n=n))
    inherited = {c: min(n, max(0, got_d.get(c, 0) - want_d.get(c, 0)))
                 for c, n in inherited.items() if want_d.get(c, 0) == 0}  # defesa: a base que já gravou o código não herda
    inherited = {c: n for c, n in inherited.items() if n > 0}
    for code in sorted(inherited):
        lines.append(_("· contract-carried debt {code}: {n} (a SHOULD code new in the contract, on nodes unchanged since "
                       "the baseline: no worsening; --update records it, and it may only fall)").format(
                           code=code, n=inherited[code]))
    for code in sorted(set(want_d) | set(got_d)):
        want, got = want_d.get(code, 0), got_d.get(code, 0) - inherited.get(code, 0)
        if got > want:
            worse(N_("debt.{code}: {want} → {got}"), code=code, want=want, got=got)
        elif got < want:
            lines.append(_("↑ improved debt.{code}: {want} → {got} (lock in the gain: kg_gate.py --update)")
                         .format(code=code, want=want, got=got))
    if isinstance(base.get("graphs"), int) and now["graphs"] < base["graphs"]:
        lines.append(_("· the corpus shrank: {old} → {new} graphs (deleted or excluded; check it in the PR)")
                     .format(old=base["graphs"], new=now["graphs"]))
    held = len(want_f.keys() & got_f.keys())
    lines.append(_("· {graphs} graphs; {passing} pass MUST; {held} in the inherited debt").format(
        graphs=now["graphs"], passing=now["graphs"] - len(got_f), held=held))
    return rc, lines, worse_any


def detail(base, now):
    """As linhas do que o gate está carregando: cada grafo que reprova no MUST, com os códigos, e a dívida
    SHOULD por código. Não mudam o rc; dizem o que consertar sem rodar o leitor à parte.

    O rótulo do grafo: novo (fora da base), regredido (na base, com código que não tinha) ou herdado.
    Sem base (o primeiro --update), tudo o que reprova entra como herdado.
    """
    want_f = (base or {}).get("failing", {})
    lines = []
    for name, got in now["failing"].items():
        if base is not None and name not in want_f:
            kind = _("new")
        elif set(got) - set(want_f.get(name, got)):
            kind = _("regressed")
        else:
            kind = _("inherited")
        lines.append(_("  MUST   {name} ({kind}): {codes}").format(name=name, kind=kind, codes=" · ".join(got)))
    node = now.get("granularity") == "node"
    for code, count in now["debt"].items():
        if code == kg_validate.UNKNOWN_DATE_METRIC:  # v4.28: não é aviso do kg_validate, é a contagem da catraca, por nó
            text = (_("  RATCHET {code}: {count} node marked unknown (not a warning; it cannot grow)") if count == 1
                    else _("  RATCHET {code}: {count} nodes marked unknown (not a warning; it cannot grow)"))
        elif node:
            text = _("  SHOULD {code}: {count} occurrence") if count == 1 else _("  SHOULD {code}: {count} occurrences")
        else:
            text = _("  SHOULD {code}: {count} graph") if count == 1 else _("  SHOULD {code}: {count} graphs")
        lines.append(text.format(code=code, count=count))
    return lines


def _strings(v):
    return isinstance(v, list) and all(isinstance(c, str) for c in v)


def read_base(path, measured=None):
    """A linha de base no formato de comparação (contract, contract_sha256, failing caminho → códigos, debt código →
    inteiro, graphs, granularity, accepted_regressions), lida da pasta (desde a 4.16.0) ou do arquivo único de antes.
    measured: a medição de agora, para achar pelo meta.id o grafo que mudou de caminho desde a base."""
    path = pathlib.Path(path)
    return read_dir(path, measured) if path.is_dir() else read_file(path)


def read_file(path):
    try:
        base = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise Broken(_("unreadable baseline ({path}): {exc}").format(path=path, exc=exc)) from exc
    ok = (isinstance(base, dict) and isinstance(base.get("contract"), str)
          and isinstance(base.get("failing"), dict) and all(_strings(v) for v in base["failing"].values())
          and isinstance(base.get("debt"), dict)
          and all(type(v) is int and v >= 0 for v in base["debt"].values())
          and isinstance(base.get("accepted_regressions", []), list)
          and all(isinstance(i, dict) for i in base.get("accepted_regressions", []))
          and base.get("granularity", "graph") in GRANULARITIES)
    if not ok:
        raise Broken(_("baseline out of format ({path}): contract text, failing path → [codes], debt code →"
                       " integer ≥ 0, accepted_regressions list, granularity graph or node").format(path=path))
    return base


def _read_json(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise Broken(_("unreadable baseline ({path}): {exc}").format(path=path, exc=exc)) from exc


def _record_ok(rec):
    return (isinstance(rec, dict) and isinstance(rec.get("graph"), str) and rec["graph"]
            and (rec.get("id") is None or isinstance(rec["id"], str)) and _strings(rec.get("must"))
            and isinstance(rec.get("should"), dict)
            and all(isinstance(c, str) and type(n) is int and n > 0 for c, n in rec["should"].items()))


def read_dir(path, measured=None):
    head = _read_json(path / "contract.json")
    if not (isinstance(head, dict) and isinstance(head.get("contract"), str)
            and isinstance(head.get("contract_sha256", ""), str) and head.get("granularity", "graph") in GRANULARITIES):
        raise Broken(_("baseline out of format ({path}): contract text, contract_sha256 text, granularity graph or"
                       " node").format(path=path / "contract.json"))
    records = []
    for f in sorted((path / "graphs").glob("*.json")):
        rec = _read_json(f)
        if not _record_ok(rec):
            raise Broken(_("baseline out of format ({path}): graph path, id text or null, must [codes], should code"
                           " → integer > 0").format(path=f))
        rec["_by_id"] = f.name == f"{rec['id']}.json"  # gravado pelo meta.id: o id era único quando a base foi gravada
        records.append(rec)
    accepted = []
    for f in sorted((path / "accepted").glob("*.json")):
        item = _read_json(f)
        if not isinstance(item, dict):
            raise Broken(_("baseline out of format ({path}): an accepted regression is an object").format(path=f))
        accepted.append(item)
    measured = measured or {}
    by_id = _paths_by_id(measured)
    stored = {rec["graph"] for rec in records}
    in_base = collections.Counter(rec["id"] for rec in records if rec["id"])
    granularity = head.get("granularity", "graph")
    failing, debt, moved = {}, collections.Counter(), []
    by_name, inherited = {}, collections.Counter()
    for rec in records:
        name = rec["graph"]
        # o git mv: o caminho da base sumiu, o registro foi gravado pelo meta.id (único na base), e o mesmo id, único
        # agora, está num caminho que nenhum registro tem. O gate não distingue o git mv de "apaga e cria com o mesmo
        # meta.id": por isso a tradução sai numa linha própria, para quem revisa o PR ver de onde veio a dívida.
        if (measured and name not in measured and rec["_by_id"] and in_base[rec["id"]] == 1 and rec["id"] in by_id
                and by_id[rec["id"]] not in stored):
            name = by_id[rec["id"]]
            moved.append((rec["graph"], name, rec["id"]))
        if rec["must"]:
            failing[name] = sorted(rec["must"])
        debt.update(rec["should"] if granularity == "node" else
                    {c: (n if c == kg_validate.UNKNOWN_DATE_METRIC else 1) for c, n in rec["should"].items()})
        by_name[name] = rec
        if isinstance(rec.get("inherited"), dict):
            inherited.update({c: n for c, n in rec["inherited"].items() if type(n) is int and n > 0})
    base = {"contract": head["contract"], "graphs": len(records), "failing": dict(sorted(failing.items())),
            "debt": dict(sorted(debt.items()))}
    if "contract_sha256" in head:
        base["contract_sha256"] = head["contract_sha256"]
    if isinstance(head.get("kit"), str):
        base["kit"] = head["kit"]
    if granularity != "graph":
        base["granularity"] = granularity
    if accepted:
        base["accepted_regressions"] = accepted
    if moved:
        base["moved"] = moved
    if isinstance(head.get("contract_version"), str):
        base["contract_version"] = head["contract_version"]
    base["_records"] = by_name  # a dívida trazida pelo contrato pede a versão (gravada ou lida do commit); o registro
    # sem nodes, de um grafo que não parseava, cobra como antes
    if inherited:
        base["inherited"] = dict(sorted(inherited.items()))
    return base


def _paths_by_id(measured):
    """meta.id → caminho, só para os ids que aparecem uma vez na medição (id repetido não identifica grafo)."""
    seen = collections.Counter(r.get("id") for r in measured.values() if r.get("id"))
    return {r["id"]: name for name, r in measured.items() if r.get("id") and seen[r["id"]] == 1}


SAFE_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,119}")
RESERVED = re.compile(r"(con|prn|aux|nul|com[0-9¹²³]|lpt[0-9¹²³])", re.IGNORECASE)  # dispositivos do Windows


def record_name(name, gid, unique_ids):
    """O nome do arquivo do registro: o meta.id, quando é único na medição sem distinguir maiúsculas (o macOS e o
    Windows não distinguem), cabe num nome de arquivo e não é dispositivo do Windows (assim um git mv não troca o
    registro); senão o hash do caminho. unique_ids: os ids que podem virar nome."""
    if (gid and gid in unique_ids and SAFE_NAME.fullmatch(gid) and not gid.endswith(".")
            and not RESERVED.fullmatch(gid.split(".")[0])):
        return gid + ".json"
    return "path-" + hashlib.sha256(name.encode("utf-8")).hexdigest()[:16] + ".json"


def _nameable_ids(measured):
    """Os ids únicos na medição cuja forma minúscula também é única: Foo e foo não viram Foo.json e foo.json."""
    unique = _paths_by_id(measured)
    lower = collections.Counter(i.lower() for i in unique)
    return {i for i in unique if lower[i.lower()] == 1}


def _write(target, text):
    """Grava por temporário e os.replace: um processo que cai no meio não deixa registro pela metade."""
    tmp = target.with_name(target.name + ".tmp")
    tmp.write_text(text, encoding="utf-8")
    os.replace(tmp, target)


def _dump(value):
    return json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n"


def write_dir(path, measured, now, accepted, new_accepted=None, hashes=None, inherited=None):
    """Grava a base na pasta: contract.json (a identidade e a granularidade), graphs/<registro>.json (um por grafo,
    com os códigos MUST e a contagem SHOULD dele) e accepted/<hash>.json (uma regressão aceita por arquivo).
    Nada agregado é gravado: a contagem de grafos e a dívida por código saem dos registros na leitura. Assim, duas
    branches que mexem em grafos diferentes mexem em arquivos diferentes, e o merge do git não conflita.

    A ordem protege a base: primeiro as regressões aceitas (o motivo existe antes da piora que ele explica), depois os
    registros e a identidade, cada um por temporário, e só no fim a limpeza dos registros que saíram.

    hashes: {grafo: {id: hash}} (node_hashes), gravado como nodes no registro. inherited: {grafo: {código: n}}, a dívida
    herdada do registro, já com o mínimo entre a anterior e a contagem de agora (só cai)."""
    items = list(accepted) + ([new_accepted] if new_accepted else [])
    if any(not isinstance(i, dict) for i in items):
        raise Broken(_("accepted regression out of format: each one is an object"))
    head = {"contract": now["contract"], "contract_sha256": now["contract_sha256"],
            "contract_version": kg_validate.CONTRACT_VERSION}
    if now.get("kit"):
        head["kit"] = now["kit"]
    if now.get("granularity", "graph") != "graph":
        head["granularity"] = now["granularity"]
    for f in path.rglob("*.json.tmp"):  # sobra de uma gravação que caiu
        f.unlink()
    names = set()
    if items:
        (path / "accepted").mkdir(parents=True, exist_ok=True)
        for item in items:
            text = _dump(item)
            name = hashlib.sha256(text.encode("utf-8")).hexdigest()[:16] + ".json"
            names.add(name)
            if not (path / "accepted" / name).is_file():
                _write(path / "accepted" / name, text)
    for f in (path / "accepted").glob("*.json"):  # o item já regravado pelo hash: o arquivo de outro nome sai
        if f.name not in names:
            f.unlink()
    nameable = _nameable_ids(measured)
    graphs = path / "graphs"
    graphs.mkdir(parents=True, exist_ok=True)
    plan = {}
    for name, r in sorted(measured.items()):
        file = record_name(name, r.get("id"), nameable)
        if file.lower() in {k.lower() for k in plan}:  # dois caminhos com o mesmo hash curto: vai o hash inteiro
            file = "path-" + hashlib.sha256(name.encode("utf-8")).hexdigest() + ".json"
        rec = {"graph": name, "id": r.get("id"), "must": sorted(r["must"]),
               "should": dict(sorted((r.get("should_counts") or {c: 1 for c in r["should"]}).items()))}
        if hashes is not None and hashes.get(name) is not None:
            rec["nodes"] = dict(sorted(hashes[name].items()))
        if inherited and inherited.get(name):
            rec["inherited"] = dict(sorted(inherited[name].items()))
        plan[file] = _dump(rec)
    keep = {k.lower() for k in plan}
    # a limpeza vem antes da escrita: se o processo cair entre as duas, falta registro (o gate reprova como grafo
    # novo, com barulho), em vez de sobrar um registro de grafo apagado cuja dívida esconderia uma piora
    for f in graphs.glob("*.json"):
        if f.name.lower() not in keep or (f.name not in plan and f.name.lower() in keep):
            f.unlink()  # o grafo saiu, ou o mesmo id com outra caixa (num sistema sem caixa, é o mesmo arquivo)
    for file, text in plan.items():
        target = graphs / file
        if not target.is_file() or target.read_text(encoding="utf-8") != text:
            _write(target, text)
    _write(path / "contract.json", _dump(head))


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


HELP = """The adopter's gate: a repository's graphs against the contract, with a per-graph ratchet.

It measures the git-tracked .kg.yaml and .kg.json files (a .kg.json is read by the kg_validate reader in the JSON
profile of the contract, in every mode, after 4.56.0; outside */fixtures/*, docs/materials/* and the KG-SSOT vendor, any folder
with the .kg-ssot-version stamp: the default excludes; or what --exclude says) against the MUST and the SHOULD of the current contract, and compares them with the baseline:
  failing - graph → MUST codes it carries today (the inherited debt, named by path);
  debt    - SHOULD code → how many graphs carry it (granularity graph, the default) or how many occurrences
            (granularity node). Since v4.28 the debt also counts ratchet.valid-from-status-unknown, the nodes
            that declare x_valid_from_status: unknown: not a warning, a count that cannot grow.

It fails (rc 1) when a graph outside failing fails MUST (a new graph included), when a graph in failing gains a MUST
code, or when a debt code rises or appears. A contract identity different from the baseline's is reported on a
"· identity" line and does not decide the rc (--strict-identity makes it fail). A gain passes, with a hint to lock it
in with --update.
A SHOULD code that a newer contract started to emit, on a node whose content and edges are unchanged since the
baseline, is contract-carried debt: it is not a worsening, --update records it, and it may only fall. It needs a
baseline written with the contract version and per-node hashes (from contract v4.28 on). An older baseline in the
.kg-ssot/gate/ folder is completed from the commit that last wrote it (the graphs as they were there, and the
contract version from the table of published identities, by the identity it recorded), and unchanged then means
since that commit; without that history (a shallow clone, no commit, the baseline changed since it), with an
identity outside the table, or with the single file --baseline X.json, it compares as before.

The baseline is the .kg-ssot/gate/ folder: contract.json, graphs/<meta.id>.json (one record per graph) and accepted/
(one accepted regression per file). --update shows the comparison before writing; if something got worse, it only
writes with --accept-regression "<reason>", and the reason stays in the baseline. rc 2: broken input (not a git
repository, unreadable or out-of-format baseline, missing baseline without --update, unreadable graph).

Run from a vendor brought by kg_vendor.py update --ref (the bench before a tag; the stamp says unreleased), the gate
fails (rc 1) unless --allow-unreleased is given, and it never writes the baseline from one.

Usage:
  kg_gate.py [--repo DIR] [--baseline FOLDER|FILE.json] [--exclude GLOB ...] [--no-default-excludes]
             [--strict-identity] [--allow-unreleased] [--sources] [--private-repos FILE]
             [--classification-floor LEVEL] [--classification-cites] [--classification-downgrade --base REF]
             [--area-policy FILE [--area-policy-digest D]]
             [--update [--accept-regression REASON] [--granularity graph|node]]
       kg_gate.py --touched BASE [--profile NAME] [--repo DIR] [--exclude GLOB ...] [--no-default-excludes] [--allow-unreleased] [--sources]
                  [--private-repos FILE] [--classification-floor LEVEL] [--classification-cites] [--classification-downgrade]
                  [--area-policy FILE [--area-policy-digest D]]
       kg_gate.py --profile-report NAME [--repo DIR] [--exclude GLOB ...] [--no-default-excludes]

--touched BASE is another mode, with no ratchet baseline: it fails (rc 1) only when a node touched since the common
ancestor of BASE and HEAD carries integrity.bare-decision, integrity.superseded-without-successor or integrity.valid-from-status-conflict. Touched means a new
node, a node with any field changed (verified_at and verified_against alone do not count, nor does a provenance.method class swapped between the Portuguese alias and the canonical English class, in both directions, with the detail identical, the kg_migrate.py methods swap), and a node that gained the debt in the diff (it lost the SUPPORTS or SUPERSEDES
edge reaching it, for example). It compares the working tree node by node; reformatting the YAML touches nothing. A
renamed graph is paired by meta.id. A node moved to another graph counts as new there. rc 0: none; rc 2: a BASE that
does not resolve (shallow clone) or a changed graph that does not parse. The vendor stamp check works as in the ratchet.

--profile NAME, only with --touched, also charges on a touched node the SHOULD codes of an opt-in strict profile, read
from the map spec/kg-strict-profiles.json (strict-1: form.deprecated.node.provenance.method, yaml.unquoted-date,
integrity.bare-decision, integrity.untraced-decision and integrity.superseded-without-successor). A form.* code comes
from the error path in the node; yaml.unquoted-date, which the reader gives per file, falls on the node whose subtree has
the unquoted date, and an unquoted date outside a node (meta, an edge) is not charged by the profile. Quoting a date does
not touch the node. A published profile is frozen: a new rule goes only into a new profile. A profile the map does not
have, or --profile without --touched, is rc 2.

--profile-report NAME is another mode, which never fails: it measures the whole corpus and lists, per graph and per
code, the strict profile's debt on every node (not only the touched ones), by the same placement rule as --profile.
It is meant to run at every tag, and to show the size of the debt before turning the profile on. rc 0, except for a
profile the map does not have, an unreadable map, a --repo that is not a git repository, or any option other than
--repo, --exclude and --no-default-excludes (rc 2); a graph that does not parse is listed as not read. Which
graphs turned the profile on does not come out here: the profile is turned on in the adopter's CI, not in the graph,
and that is left to a design decision.

--sources, in both modes, also checks each cited source of the measured graphs, as kg_trace check --strict-sources
does, with the gate's excludes: a provenance.sha256 or node_sha256 that does not match, a locator read by its scheme
that is not found, or a tracked source that is gone from git fails (rc 1). With --touched, only the changed graphs and
the nodes whose cited source changed since the ancestor are checked. Only files that git tracks are read, from the
index blob and never from the disk (a local edit counts after git add); a source that is not in the index is missing,
and a submodule that is not checked out, a tracked link that cannot be followed, a .git segment, and a . or .. segment
are counted as not checked, as is a URL: the gate does not go to the network. Off by default; it does not go with
--update.

--private-repos FILE (4.51.0), in both modes: a private repository cited without the private-cite:<id> marker
(contract v4.22). The graph does not know that a repository is private; its owner does, and lists the patterns in a
private file, one per line (a URL prefix, owner/repo, or repo@; the spaces at the ends are trimmed, and blank lines and
lines starting with # are skipped: # starts a comment only at the beginning of a line, and a pattern with a space or a #
inside is broken input, rc 2, with the line number and never the content). Each pattern is searched, case-insensitively,
in every text value and every mapping key of the measured graphs (meta, every field of every node at any depth, and the
edges), with %xx decoded and Unicode in NFC, in the text and in the pattern; an end of the pattern that is a letter,
digit, _ or - must not touch another one (acme/core does not match acme/core-public). Fullwidth characters, zero-width
spaces, backslashes, a name broken across a folded block, double percent-encoding (%xx is decoded once), and look-alike
characters are not covered, a pattern with an invisible format character (Unicode Cf) is broken input, rc 2, and a YAML
comment in a graph that parses is not read. A graph that does not parse is read as text, line by line. Each hit fails (rc 1) and is printed as graph,
node and field, with the line of the pattern in the file, never the pattern or the value: a key, a node id, or a graph
path that contains a pattern is masked (<key #i>, <node #i>, <graph #i>). A file that cannot be read or has no pattern is
broken input (rc 2): an empty list checks nothing. It reads only the graphs the gate measures (.kg.yaml and .kg.json):
never, by default, the fixtures, docs/materials, and the vendor, nor what --exclude leaves out. It does not go with --update.

--classification-floor LEVEL --area-policy FILE (contract v4.23), together, in both modes: fails (rc 1) when a graph has
its meta.x_classification at LEVEL or above, in the order of levels in the kg-mcp policy file (the same file as its
--area-policy, read by the same strict reader). It reads every .kg.yaml and .kg.json that git tracks, without the
ratchet's default excludes (the fixtures, docs/materials and the vendor are read) and only with an explicit --exclude.
A graph without the key has the policy's default_level; a graph that does not parse, is not UTF-8, whose meta is not a
map, or whose level the list does not have also fails (it fails closed). With --touched, only the graphs changed since
the common ancestor (a new path counts), read from the git index and never from the disk, because the index is what
the commit takes. A missing, unreadable, invalid policy, or one without levels, a LEVEL that
levels does not have, one option without the other, and an empty value are broken input (rc 2). In CI, the
gate blocks the merge, not the entry of the data: the commit with the graph already exists on the branch; to block it
before the commit, run the same gate with --touched in a pre-commit hook (manual, chapter 5). It does not go with
--update.

--classification-cites --area-policy FILE, in both modes, with or without --classification-floor: fails (rc 1) when a
graph cites, in a structured field, a tracked graph of a HIGHER level than its own, in the same order of levels (a graph
without the key has the default_level). The fields read are both ends of external_edges, trace, provenance.source and
provenance.locator (text, list or map, any scheme) and the criterion of x_measured_under. A value that mentions
.kg.yaml, .kg.yml or .kg.json, in any case, is resolved by the resolver of kg_trace (the same rules as kg_trace check:
locate for the trace, locate_source for the rest, from the root, the graph's folder and its parent), plus one rule: a
value that is exactly the path of a graph in the git index resolves to it. A citation that resolves in more than one
place is judged by the highest level among them. It fails closed, deny by default: a value with the form of a relative
path that does not resolve to a tracked graph fails, and so do an unknown level and a citing graph that does not parse.
Besides, every value read is scanned for the path of each graph of the index (from the root, the graph's folder and
its parent, without case), with a path boundary, and each graph found is judged by its level (prose, a rev:path, a
path after a URL). The scan never lifts the fail-closed rule, except when the whole value, without the boundary
punctuation at its ends, is exactly a graph of the index (a path with a full stop). Prose that names no graph, a value
that names only the citing graph, every URL, an absolute path and a private-cite marker are counted and not judged.
Free text (label, narrative, verified_against, other x_ fields) is not read. The direction
from higher to lower and the same level pass. The output names the files and levels, never the cited id. --exclude
leaves out the citing graph, never the cited one. With --touched, only a pair with a changed end, read from the index; a
change of the policy alone is not a change. It does not go with --update.

--classification-downgrade --area-policy FILE (contract v4.24), in both modes, with or without the other two: fails (rc
1) when the level of a graph dropped against the base without the record of the drop. The base is the common ancestor
of --touched, compared with the git index; in the ratchet mode, --base REF gives it (the common ancestor of REF and
HEAD), compared with the tree of the checkout, and without --base the option is broken input (rc 2). Each changed
.kg.yaml and .kg.json that git tracks (without the default excludes, only --exclude) is paired with the base by path,
by meta.id and by the rename git detects (with rewrites broken, -B -M, so a path that already existed counts too); the
level at the base is the highest among the pairs, a level unknown at the base counts as the highest of levels, and a
graph with no pair is new and not judged here. The level of each end is read as by the floor (a graph without the key
has the default_level). On a drop, the last entry of meta.x_downgrade must have from and to equal to the two levels,
reason, approved_by and ref not empty, and date YYYY-MM-DD, and it must be appended after the trail of the base, which
stays as it was (the trail of the base is a prefix of the trail now); its approved_by must not name (by e-mail or by
name, without case) the author or the committer of a commit since the base that changed the level, nor the identity
about to commit, as author or committer, when the index or the tree differs from HEAD. An unknown level now fails. The
output names the file and the levels, never the reason, the approver, or the reference. The gate does not authenticate
the approver: the review of the pull request, with branch protection, is the real lock (manual, chapter 6). It does not
go with --update.

--area-policy-digest D, only with --area-policy: D is sha256:<hex> (what kg_policy.py digest FILE prints) or @FILE, a
committed file that holds it. The policy read must have that digest, or the gate stops with rc 2 before it judges any
graph; pin the same value in the kg-mcp (its --area-policy-digest), and both ends read the same policy.
"""


def run_touched(args):
    """O modo --touched: rc 0 sem dívida em nó tocado, 1 com ela (ou vendor fora do carimbo), 2 entrada quebrada."""
    if args.update or args.baseline or args.granularity or args.accept_regression or args.strict_identity:
        print(_("GATE BROKEN  --touched does not go with --update, --baseline, --granularity, --accept-regression or"
                " --strict-identity"))
        return 2
    exclude = (() if args.no_default_excludes else DEFAULT_EXCLUDE) + tuple(args.exclude)
    try:
        codes = TOUCHED_CODES if args.profile is None else tuple(dict.fromkeys(
            TOUCHED_CODES + profile_codes(args.profile)))
        floor = (read_floor(args.classification_floor, args.area_policy, args.area_policy_digest)
                 if args.area_policy is not None else None)
        items = corpus(args.repo, exclude, skip_vendor=not args.no_default_excludes)
        sha, found, changed = touched_debt(args.repo, args.touched, items, exclude,
                                           skip_vendor=not args.no_default_excludes, codes=codes)
        tampered = stamp_problems(args.allow_unreleased)
        sources, sources_failed = (source_check(args.repo, items, changed_paths(args.repo, sha)) if args.sources
                                   else ([], False))
        private, private_failed = (private_repo_check(items, read_private_repos(args.private_repos))
                                   if args.private_repos else ([], False))
        graphs = level_graphs(args.repo, sha) if floor else None
        classified, classified_failed = (classification_check(floor_graphs(args.repo, tuple(args.exclude), sha, graphs),
                                                              floor, args.classification_floor)
                                         if args.classification_floor is not None else ([], False))
        cited, cited_failed = (cite_check(graphs, floor, tuple(args.exclude), args.repo) if args.classification_cites
                               else ([], False))
        lowered, lowered_failed = (downgrade_check(args.repo, sha, floor, tuple(args.exclude), from_index=True)
                                   if args.classification_downgrade else ([], False))
    except (Broken, OSError, ValueError) as exc:
        print(_("GATE BROKEN  {error}").format(error=exc))
        return 2
    for line in tampered:
        print(line)
    if args.profile is not None:
        pcodes = profile_codes(args.profile)  # os do perfil; os de sempre do --touched seguem cobrados à parte
        print(_("· --touched: strict profile {profile} applied ({count} codes: {codes})").format(
            profile=args.profile, count=len(pcodes), codes=", ".join(pcodes)))
    for name, nid, code in found:
        print(_("✗ touched node carries the debt: {graph}#{node} {code}").format(graph=name, node=nid, code=code))
        hint = kg_validate.hint_of(code)  # v4.67: a cura ao lado da dívida, a mesma dica do leitor
        if hint:
            print(f"    → {hint}")
    if found:
        print(_("✗ --touched: occurrences on nodes touched since {base}: {count}. Cure each one, or leave the node as it was").format(
            count=len(found), base=sha[:12]))
    else:
        print(_("· --touched: no touched node carries the debt since {base} (changed graphs: {graphs})").format(
            base=sha[:12], graphs=changed))
    for line in sources + private + classified + cited + lowered:
        print(line)
    return 1 if (found or tampered or sources_failed or private_failed or classified_failed or cited_failed
                 or lowered_failed) else 0


def _index_blobs(repo):
    """{caminho: bytes} de todo .kg.yaml e .kg.json do índice, lidos num processo só (git ls-files -s e git cat-file
    --batch), nunca do disco: um git show por grafo custava um processo por arquivo no corpus grande."""
    # sem pathspec (GIT_GLOB_PATHSPECS e GIT_LITERAL_PATHSPECS mudam o que um pathspec casa): filtro no Python
    out = _git_out(repo, "ls-files", "-s", "-z")
    if out.returncode != 0:
        raise Broken(_("{repo} is not a git repository: {err}").format(
            repo=repo, err=out.stderr.decode("utf-8", "replace").strip()[:200]))
    entries = []
    for rec in out.stdout.decode("utf-8").split("\0"):
        if not rec:
            continue
        meta, _tab, name = rec.partition("\t")
        mode, sha, stage = meta.split()
        if not name.endswith(GRAPH_SUFFIXES) or mode == "160000":  # só grafo; um submódulo não é blob
            continue
        if stage in ("0", "2"):  # num conflito, o lado nosso (2); fora dele, o único (0)
            entries.append((name, sha))
    if not entries:
        return {}
    proc = subprocess.run(["git", "-C", str(repo), "cat-file", "--batch"], input="".join(f"{sha}\n" for _, sha in entries).encode(),
                          capture_output=True)
    if proc.returncode != 0:
        raise Broken(_("{repo} is not a git repository: {err}").format(
            repo=repo, err=proc.stderr.decode("utf-8", "replace").strip()[:200]))
    data, pos, blobs = proc.stdout, 0, {}
    for name, sha in entries:
        nl = data.index(b"\n", pos)
        header = data[pos:nl].split()
        if len(header) != 3:
            raise Broken(_("graph in the git index is not readable as UTF-8: {name}").format(name=name))
        size = int(header[2])
        blobs[name] = data[nl + 1:nl + 1 + size]
        pos = nl + 1 + size + 1
    return blobs


def _staged_changes(repo, head):
    """(staged, removidos): os grafos que o índice muda contra HEAD, lidos pelo git diff --cached sem rename (o
    caminho antigo de um rename conta como removido, o novo como staged). Sem HEAD (o primeiro commit), todo grafo do
    índice é staged e nada foi removido."""
    if head is None:
        return set(_index_blobs(repo)), set()
    # --relative: os caminhos relativos ao --repo, como os do ls-files (com --repo numa subpasta, sem ele nada casava e
    # o modo dava verde); sem pathspec, pelo mesmo motivo do _index_blobs
    out = _git_out(repo, "diff", "--cached", "--name-status", "-z", "--no-renames", "--relative", head)
    if out.returncode != 0:
        raise Broken(_("{repo} is not a git repository: {err}").format(
            repo=repo, err=out.stderr.decode("utf-8", "replace").strip()[:200]))
    parts = [x for x in out.stdout.decode("utf-8").split("\0") if x]
    staged, removed = set(), set()
    for status, name in zip(parts[0::2], parts[1::2]):
        if name.endswith(GRAPH_SUFFIXES):
            (removed if status.startswith("D") else staged).add(name)
    return staged, removed


# o efeito à distância que o --staged cobra no dependente reverso (o grafo NÃO staged que cita um staged por
# external_edges): só a ponta externa quebrada; a dívida antiga dele não é do commit (v4.70)
REVERSE_CODES = ("integrity.dangling-external",)


def staged_check(repo, exclude, skip_vendor=True, codes=TOUCHED_CODES):
    """O veredito do --staged, tudo lido do ÍNDICE do git e nunca do disco: (head, [(grafo, códigos MUST)],
    [(grafo, id, código)] da dívida nos nós tocados, julgados, dependentes reversos). Julga o MUST de cada grafo staged
    contra o corpus do índice (a ponta externa resolvida nos blobs do índice), o código da ponta externa quebrada em
    cada dependente reverso, e a dívida dos nós tocados contra HEAD, como o --touched."""
    head_out = _git_out(repo, "rev-parse", "--verify", "-q", "HEAD")
    head = head_out.stdout.decode("utf-8").strip() if head_out.returncode == 0 else None
    staged, removed = _staged_changes(repo, head)
    if not staged and not removed:  # nada de grafo muda: sai sem ler o corpus (o hook roda em todo commit)
        return head, [], [], [], [], []
    listed = [n for n in _git_out(repo, "ls-files", "-z").stdout.decode("utf-8").split("\0") if n]
    vendors = kg_validate.vendor_dirs(listed)
    texts, unreadable = {}, set()
    for name, data in _index_blobs(repo).items():
        text = _decoded(data)
        if text is None:
            # SAC-1115: o grafo excluído (os excludes, como */fixtures/*) ou de vendor não é julgado, como no modo
            # completo, que nem o lê; ilegível, fica fora do corpus do índice em vez de derrubar todo commit. O julgado
            # ilegível segue quebrado.
            if not selected(name, exclude) or (skip_vendor and kg_validate.in_vendor(name, vendors)):
                unreadable.add(name)  # fora do corpus, mas ainda conta como mudado para os dependentes reversos
                continue
            raise Broken(_("graph in the git index is not readable as UTF-8: {name}").format(name=name))
        texts[name] = kg_validate.as_source(name, text)
    names = sorted(texts)
    judged_pool = {n for n in names if selected(n, exclude) and not (skip_vendor and kg_validate.in_vendor(n, vendors))}
    moved = {n for n in staged if n in texts or n in unreadable} | removed
    staged = {n for n in staged if n in texts}
    mine = sorted(staged & judged_pool)
    reverse = sorted(n for n in judged_pool - staged if kg_validate.external_targets(texts[n]) & moved)
    # o corpus visto pelo índice, só com os grafos que os julgados citam (como o modo da catraca): parsear o corpus
    # inteiro para montar os ids custava o mesmo que validar tudo (medido: 20 s no corpus do core)
    wanted = set().union(*(kg_validate.external_targets(texts[n]) for n in mine + reverse)) if mine or reverse else set()
    index = kg_validate.index_texts([(n, texts[n]) for n in sorted(wanted) if n in texts])
    measured = measure_texts([(n, texts[n]) for n in mine], index)
    failing = []
    for n in mine:
        if measured[n]["must"]:
            failing.append((n, list(measured[n]["must"])))
    broken_now = {}  # o dependente reverso paga só a ponta externa que o commit quebrou: resolvia no HEAD e não resolve no índice
    if reverse:
        head_ids = {}
        for path in moved:
            data = _blob(repo, head, path) if head is not None else None
            text = _decoded(data) if data is not None else None
            head_ids[path] = (set(kg_validate.text_facts(kg_validate.as_source(path, text))[0]) if text is not None
                              else set())
        for n in reverse:
            ends = kg_validate.text_facts(texts[n])[1]
            lost = sorted(f"{path}#{nid}" for path, nid in ends if path in moved and nid in head_ids.get(path, set())
                          and nid not in index.get(path, set()))
            if lost:
                broken_now[n] = lost
    reverse_broken = sorted(broken_now.items())
    found = []
    if mine:
        items = [(n, texts[n]) for n in mine]
        if head is None:
            for n, text in items:
                nodes, debt = _node_debt(text, codes)
                if nodes is None:
                    raise Broken(_("changed graph does not parse: {name}").format(name=n))
                found += [(n, nid, code) for nid, code in sorted(debt)]
        else:
            _sha, found, _changed = touched_debt(repo, head, items, exclude, skip_vendor=skip_vendor, codes=codes,
                                                 gone=removed)
    return head, failing, reverse_broken, found, mine, reverse


STAGED_UNSUPPORTED = ("sources", "private_repos", "classification_floor", "classification_cites",
                      "classification_downgrade", "area_policy", "area_policy_digest", "rituals_overdue", "as_of", "runs",
                      "grace")


def run_staged(args):
    """O modo --staged (4.70): rc 0 quando o índice passa, 1 quando um grafo staged falha no MUST, um dependente
    reverso fica com a ponta externa quebrada ou um nó tocado carrega a dívida, 2 entrada quebrada."""
    if (args.update or args.baseline or args.granularity or args.accept_regression or args.strict_identity
            or args.touched is not None or args.base is not None):
        print(_("GATE BROKEN  --staged does not go with --touched, --base, --update, --baseline, --granularity,"
                " --accept-regression or --strict-identity"))
        return 2
    # o que o --staged ainda não aplica sai rc 2, nunca ignorado em silêncio
    unsupported = [k for k in STAGED_UNSUPPORTED if getattr(args, k, None) not in (None, False, [], ())]
    if unsupported:
        print(_("GATE BROKEN  --staged does not apply {options} yet: run them in their own invocation").format(
            options=", ".join("--" + k.replace("_", "-") for k in unsupported)))
        return 2
    exclude = (() if args.no_default_excludes else DEFAULT_EXCLUDE) + tuple(args.exclude)
    try:
        # o índice é do repositório inteiro, e a ponta externa é relativa à raiz: o --staged julga a partir da raiz do
        # git, onde quer que o --repo aponte (de uma subpasta, ele perdia grafo staged fora dela e via ponta quebrada)
        top = _git_out(args.repo, "rev-parse", "--show-toplevel")
        if top.returncode != 0:
            raise Broken(_("{repo} is not a git repository: {err}").format(
                repo=args.repo, err=top.stderr.decode("utf-8", "replace").strip()[:200]))
        root = top.stdout.decode("utf-8").strip()
        codes = TOUCHED_CODES if args.profile is None else tuple(dict.fromkeys(
            TOUCHED_CODES + profile_codes(args.profile)))
        head, failing, reverse_broken, found, mine, reverse = staged_check(root, exclude, skip_vendor=not args.no_default_excludes,
                                                           codes=codes)
        tampered = stamp_problems(args.allow_unreleased)
    except (Broken, OSError, ValueError) as exc:
        print(_("GATE BROKEN  {error}").format(error=exc))
        return 2
    for line in tampered:
        print(line)
    if args.profile is not None:
        pcodes = profile_codes(args.profile)
        print(_("· --staged: strict profile {profile} applied ({count} codes: {codes})").format(
            profile=args.profile, count=len(pcodes), codes=", ".join(pcodes)))
    for name, codes_hit in failing:
        print(_("✗ staged check fails MUST: {graph}: {codes}").format(graph=name, codes=", ".join(codes_hit)))
        for code in codes_hit:
            hint = kg_validate.hint_of(code)
            if hint:
                print(f"    → {hint}")
    for name, lost in reverse_broken:
        print(_("✗ reverse dependent left with integrity.dangling-external: {graph} cites {ends}, which the commit "
                "removes").format(graph=name, ends=", ".join(lost)))
        hint = kg_validate.hint_of("integrity.dangling-external")
        if hint:
            print(f"    → {hint}")
    for name, nid, code in found:
        print(_("✗ touched node carries the debt: {graph}#{node} {code}").format(graph=name, node=nid, code=code))
        hint = kg_validate.hint_of(code)
        if hint:
            print(f"    → {hint}")
    print(_("· --staged: {staged} staged graph(s) and {reverse} reverse dependent(s) judged from the git index"
            " (base {base})").format(staged=len(mine), reverse=len(reverse), base=(head or _("no commit yet"))[:12]))
    return 1 if (failing or reverse_broken or found or tampered) else 0


# o que o --profile-report aceita junto: o resto julga, e ele só reporta
REPORT_ALONE = ("baseline", "update", "allow_unreleased", "strict_identity", "accept_regression", "profile", "touched", "staged",
                "granularity", "sources", "private_repos", "classification_floor", "classification_cites",
                "classification_downgrade", "base", "area_policy", "area_policy_digest", "rituals_overdue", "as_of",
                "runs", "grace")


def profile_report(items, codes):
    """({grafo: Counter(código)}, [grafos que não parseiam]): a dívida do perfil em todos os nós do corpus, pela regra de
    lugar do --touched (_node_debt). A data sem aspas fora de um nó não é contada, como no --profile."""
    debt, unread = {}, []
    for name, text in items:
        nodes, found = _node_debt(text, codes)
        if nodes is None:
            unread.append(name)
            continue
        counts = collections.Counter(code for _nid, code in found)
        if counts:
            debt[name] = counts
    return debt, unread


def run_profile_report(args):
    """O modo --profile-report: lista a dívida do perfil no corpus inteiro e nunca reprova (rc 0); rc 2 para perfil que o
    mapa não tem, mapa ilegível, repo que não é git, ou outra opção que julga junto."""
    given = [k for k in REPORT_ALONE if getattr(args, k, None) not in (None, False, [], ())]
    if given:
        print(_("GATE BROKEN  --profile-report goes alone, with --repo, --exclude and --no-default-excludes only (it "
                "reports and does not judge)"))
        return 2
    exclude = (() if args.no_default_excludes else DEFAULT_EXCLUDE) + tuple(args.exclude)
    try:
        codes = profile_codes(args.profile_report)
        items = corpus(args.repo, exclude, skip_vendor=not args.no_default_excludes)
    except (Broken, OSError, ValueError) as exc:
        print(_("GATE BROKEN  {error}").format(error=exc))
        return 2
    debt, unread = profile_report(items, codes)
    per_code = collections.Counter()
    graphs_per_code = collections.Counter()
    for counts in debt.values():
        per_code.update(counts)
        graphs_per_code.update(counts.keys())
    print(_("· profile report {profile} ({count} codes: {codes}): {graphs} graphs measured, {debtors} with debt, "
            "{total} occurrences on nodes").format(profile=args.profile_report, count=len(codes), codes=", ".join(codes),
                                                  graphs=len(items) - len(unread), debtors=len(debt),
                                                  total=sum(per_code.values())))
    for code in codes:
        print(_("  {code}: {count} occurrence(s) in {graphs} graph(s)").format(
            code=code, count=per_code[code], graphs=graphs_per_code[code]))
    for name in sorted(debt):
        print(_("  {graph}: {codes}").format(graph=name, codes=", ".join(
            f"{c} ×{n}" for c, n in sorted(debt[name].items()))))
    for name in unread:
        print(_("· not read (does not parse): {graph}").format(graph=name))
    print(_("· which graphs turned the profile on is not measured: the profile is turned on in the adopter's CI, not in "
            "the graph (an open design decision)"))
    print(_("· the report never fails (rc 0); an unquoted date outside a node (meta, an edge) is not counted, as in "
            "--profile"))
    return 0


def rituals_check(items, as_of, runs, grace):
    """O gate opcional do ritmo (--rituals-overdue): reprova quando algum ritual passou do prazo, pela cadência ou pelo
    calendário (o atrasado, e o nunca executado cuja primeira ocorrência já passou). A falha aberta e o só por evento
    saem no relatório, não no gate. Sem --as-of, o instante é o relógio da máquina, em UTC."""
    if __package__:
        from . import kg_rituals  # noqa: PLC0415
    else:
        import kg_rituals  # noqa: PLC0415
    when = as_of or datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat()
    try:
        rep = kg_rituals.rituals_report(list(items), when, runs, kg_rituals.parse_grace(grace) if grace else None,
                                        kg=kg_validate)
    except kg_rituals.Broken as exc:
        raise Broken(str(exc)) from None
    late = [e for g in rep["owners"] for e in g["rituals"] if kg_rituals.is_overdue(e)]
    out = [_("· rituals at {when}: {late} overdue of {total}").format(
        when=when, late=len(late), total=sum(len(g["rituals"]) for g in rep["owners"]))]
    for e in late:
        out.append(_("✗ ritual overdue: {file} {id} (owner {owner})").format(
            file=e["file"], id=e["id"], owner=e["owner"] or "-"))
    if rep["expander"] is None:
        out.append(_("· the calendars were not expanded: without the rituals extra (python-dateutil), lateness is "
                     "measured by the cadence only, per day"))
    return out, bool(late)


def main(argv=None):
    ap = argparse.ArgumentParser(description=_(HELP), formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--repo", default=".", help=_("the repository whose graphs are measured (default: .)"))
    ap.add_argument("--baseline", help=_("the baseline (default: the folder <repo>/{folder}; the file <repo>/{legacy},"
                                         " from before 4.16.0, is read and replaced by the folder on --update). A path"
                                         " ending in .json reads and writes the single file").format(
                                             folder=DEFAULT_BASELINE, legacy=LEGACY_BASELINE))
    ap.add_argument("--exclude", action="append", default=[], metavar="GLOB",
                    help=_("path glob left out of the corpus, added to the defaults ({defaults}); repeatable; fnmatch"
                           " on the relative path, * crosses /").format(defaults=", ".join(DEFAULT_EXCLUDE)))
    ap.add_argument("--no-default-excludes", action="store_true",
                    help=_("does not apply the defaults (careful: the vendor's fixtures enter the corpus)"))
    ap.add_argument("--update", action="store_true", help=_("writes the baseline (shows the comparison first)"))
    ap.add_argument("--allow-unreleased", action="store_true",
                    help=_("the bench before a tag: accepts a vendor brought by kg_vendor.py update --ref (never "
                           "with --update)"))
    ap.add_argument("--strict-identity", action="store_true",
                    help=_("fails (rc 1) on every change of contract identity, even without a changed verdict, as"
                           " before 4.16.0"))
    ap.add_argument("--accept-regression", metavar="REASON",
                    help=_("with --update: accepts a regression, with the reason in the baseline"))
    ap.add_argument("--profile", metavar="NAME",
                    help=_("only with --touched: also charge, on the touched nodes, the SHOULD codes of an opt-in strict "
                           "profile from spec/kg-strict-profiles.json (for example strict-1); an unknown profile is rc 2"))
    ap.add_argument("--profile-report", metavar="NAME",
                    help=_("another mode, which never fails: lists, per graph and per code, the debt of an opt-in strict "
                           "profile on every node of the corpus (for example strict-1); rc 2 for an unknown profile, an "
                           "unreadable map, a --repo that is not git, or an option other than --repo, --exclude and "
                           "--no-default-excludes"))
    ap.add_argument("--touched", metavar="BASE",
                    help=_("another mode: fails only when a node touched since the common ancestor of BASE and HEAD "
                           "carries integrity.bare-decision, integrity.superseded-without-successor or "
                           "integrity.valid-from-status-conflict (v4.28)"))
    ap.add_argument("--staged", action="store_true",
                    help=_("another mode, for the pre-commit: judges what the git index carries, never the disk; fails "
                           "when a staged graph fails the MUST against the corpus of the index, when a graph that cites a "
                           "staged one by external_edges is left with integrity.dangling-external, or when a node touched "
                           "since HEAD carries the debt of --touched (v4.70)"))
    ap.add_argument("--granularity", choices=GRANULARITIES,
                    help=_("with --update: changes the granularity of the SHOULD debt (graph, the default, or node);"
                           " without it, the baseline's applies"))
    ap.add_argument("--sources", action="store_true",
                    help=_("also checks each cited source of the measured graphs, as kg_trace check --strict-sources "
                           "does: a provenance.sha256 or node_sha256 that does not match, a locator read by its scheme "
                           "that is not found, or a source that is not in the git index fails (rc 1); with --touched, "
                           "only what the change touches; a URL is not read and is counted as not checked; off by "
                           "default"))
    ap.add_argument("--private-repos", metavar="FILE",
                    help=_("fails (rc 1) when a text value of a measured graph cites a private repository without the "
                           "private-cite: marker; FILE lists one pattern per line (a URL prefix, owner/repo, or repo@; a "
                           "line starting with # is a comment), and a hit names graph, node and field, never the "
                           "pattern"))
    ap.add_argument("--classification-floor", metavar="LEVEL",
                    help=_("fails (rc 1) when a tracked .kg.yaml or .kg.json (with --touched, a changed one) has its "
                           "meta.x_classification at LEVEL or above, in the order of levels in the kg-mcp policy given by "
                           "--area-policy; the default excludes do not apply, only --exclude; a graph without the key has "
                           "the policy's default_level; contract v4.23"))
    ap.add_argument("--classification-cites", action="store_true",
                    help=_("fails (rc 1) when a tracked graph cites, in a structured field (external_edges, trace, "
                           "provenance.source, provenance.locator, the criterion of x_measured_under), resolved "
                           "as kg_trace resolves it, a tracked graph of a higher level, in the order "
                           "of levels in the policy given by --area-policy; with --touched, a pair with a changed end; "
                           "the output names both files and levels, never the cited id; not with --update"))
    ap.add_argument("--classification-downgrade", action="store_true",
                    help=_("fails (rc 1) when the level of a tracked graph dropped against the base (paired by path, "
                           "meta.id and the rename git detects) without the record of "
                           "the drop appended to the trail of meta.x_downgrade, or with an approved_by that names an "
                           "author or committer of the change of the level; "
                           "the base is that of --touched, or --base REF in the ratchet mode; the order of the levels "
                           "comes from --area-policy; contract v4.24; not with --update"))
    ap.add_argument("--base", metavar="REF",
                    help=_("only with --classification-downgrade, in the ratchet mode: the levels are compared with "
                           "the common ancestor of REF and HEAD (with --touched, the base is that of --touched)"))
    ap.add_argument("--area-policy", metavar="FILE",
                    help=_("the kg-mcp policy file whose levels order the --classification-floor and the "
                           "--classification-cites; a missing, unreadable "
                           "or invalid policy, a policy without levels, or a level it does not have is broken input "
                           "(rc 2)"))
    ap.add_argument("--area-policy-digest", metavar="sha256:HEX|@FILE",
                    help=_("only with --area-policy: the digest that the policy must have (kg_policy.py digest FILE), as "
                           "a value or as @FILE, a committed file that holds it; a policy with another digest, or a "
                           "malformed value, is broken input (rc 2). Pin the same value in the kg-mcp"))
    ap.add_argument("--rituals-overdue", action="store_true",
                    help=_("fails (rc 1) when a ritual (a node with x_ritual) is overdue, by the cadence or by the "
                           "calendar. Off by default: the clock makes the same commit pass today and fail tomorrow, so "
                           "it stays out of the verdict and the baseline"))
    ap.add_argument("--as-of", metavar=_("WHEN"),
                    help=_("only with --rituals-overdue: the date YYYY-MM-DD or RFC 3339 date-time to measure at "
                           "(default: now, from the machine clock)"))
    ap.add_argument("--runs", action="append", default=[], metavar="FILE",
                    help=_("only with --rituals-overdue: the executor's run log, CloudEvents 1.0; repeatable"))
    ap.add_argument("--grace", metavar="PT30M",
                    help=_("only with --rituals-overdue: the executor's slack, an ISO 8601 duration with time only"))
    args = ap.parse_args(argv)
    _utf8_stdio()
    if args.profile_report is not None:  # vai sozinho: antes das outras conferências, que julgam
        return run_profile_report(args)
    if (args.as_of is not None or args.runs or args.grace is not None) and not args.rituals_overdue:
        print(_("GATE BROKEN  --as-of, --runs, and --grace only go with --rituals-overdue"))
        return 2
    if args.rituals_overdue and args.update:
        print(_("GATE BROKEN  --rituals-overdue does not go with --update (the check is not part of the baseline)"))
        return 2
    if args.rituals_overdue and args.touched is not None:
        print(_("GATE BROKEN  --rituals-overdue does not go with --touched (an overdue ritual is not a change)"))
        return 2
    if args.area_policy_digest is not None and args.area_policy is None:
        print(_("GATE BROKEN  --area-policy-digest only goes with --area-policy"))
        return 2
    if args.classification_cites and args.area_policy is None:
        print(_("GATE BROKEN  --classification-cites needs --area-policy (the order of the levels comes from the "
                "policy)"))
        return 2
    if args.classification_downgrade and args.area_policy is None:
        print(_("GATE BROKEN  --classification-downgrade needs --area-policy (the order of the levels comes from the "
                "policy)"))
        return 2
    if args.base is not None and not args.classification_downgrade:
        print(_("GATE BROKEN  --base only goes with --classification-downgrade"))
        return 2
    if args.base is not None and args.touched is not None:
        print(_("GATE BROKEN  --base does not go with --touched (the base is that of --touched)"))
        return 2
    if args.classification_downgrade and args.touched is None and args.base is None:
        print(_("GATE BROKEN  --classification-downgrade needs a base: --touched BASE, or --base REF in the ratchet "
                "mode"))
        return 2
    if args.classification_downgrade and args.update:
        print(_("GATE BROKEN  --classification-downgrade does not go with --update (the check is not part of the "
                "baseline)"))
        return 2
    if ((args.classification_floor is None) != (args.area_policy is None) and not args.classification_cites
            and not args.classification_downgrade):
        print(_("GATE BROKEN  --classification-floor and --area-policy go together (the order of the levels comes from "
                "the policy)"))
        return 2
    floor_arg, policy_arg = args.classification_floor, args.area_policy
    empty = floor_arg is not None and not (floor_arg.strip() and policy_arg.strip())
    if empty:
        print(_("GATE BROKEN  --classification-floor and --area-policy cannot be empty (an empty value would switch the "
                "floor off in silence)"))
        return 2
    if policy_arg is not None and not policy_arg.strip():
        print(_("GATE BROKEN  --area-policy cannot be empty (an empty value would switch the check off in silence)"))
        return 2
    if args.classification_floor is not None and args.update:
        print(_("GATE BROKEN  --classification-floor does not go with --update (the check is not part of the "
                "baseline)"))
        return 2
    if args.classification_cites and args.update:
        print(_("GATE BROKEN  --classification-cites does not go with --update (the check is not part of the "
                "baseline)"))
        return 2
    if args.sources and args.update:
        print(_("GATE BROKEN  --sources does not go with --update (the sources are not part of the baseline)"))
        return 2
    if args.private_repos and args.update:
        print(_("GATE BROKEN  --private-repos does not go with --update (the check is not part of the baseline)"))
        return 2
    note = kg_validate.untracked_note(args.repo)
    if note:
        print(f"{_('WARNING')}  {note}", file=sys.stderr)
    if args.staged:
        return run_staged(args)
    if args.profile is not None and args.touched is None:
        print(_("GATE BROKEN  --profile only goes with --touched (a strict profile charges only the touched nodes)"))
        return 2
    if args.touched is not None:
        return run_touched(args)
    if args.granularity and not args.update:
        print(_("GATE BROKEN  --granularity only works with --update (the baseline remembers the granularity)"))
        return 2
    if args.baseline:
        path = pathlib.Path(args.baseline)
        read_from, single = path, path.suffix == ".json"
    else:
        path = pathlib.Path(args.repo) / DEFAULT_BASELINE
        legacy = pathlib.Path(args.repo) / LEGACY_BASELINE
        read_from, single = (legacy if not path.exists() and legacy.is_file() else path), False
    try:
        items = corpus(args.repo, (() if args.no_default_excludes else DEFAULT_EXCLUDE) + tuple(args.exclude),
                       skip_vendor=not args.no_default_excludes)
        # o índice só lê os grafos que alguma referência externa cita (rastreados, inclusive fora do corpus do gate):
        # o alvo que não está lá fica fora do índice e reprova como dangling-external, igual a antes
        info = [kg_validate.external_info(t) for _, t in items]  # um parse por texto que pode citar, e só esses
        wanted = set().union(*(targets for _, targets in info)) if info else set()
        index = (kg_validate.corpus_index(args.repo, [n for n in tracked_graphs(args.repo) if n in wanted])
                 if any(uses for uses, _ in info) else None)
        measured = measure_texts(items, index)
        if read_from.is_file() or (read_from.is_dir() and not single):
            base = read_base(read_from, measured)
        elif args.update:
            base = None
        else:
            raise Broken(_("missing baseline ({path}): write the first one with --update").format(path=path))
        g_base = (base or {}).get("granularity", "graph")
        now = numbers(measured, args.granularity or g_base)
        debt_now = numbers(measured, g_base)["debt"] if base is not None and args.granularity not in (None, g_base) else None
        sources, sources_failed = source_check(args.repo, items) if args.sources else ([], False)
        private, private_failed = (private_repo_check(items, read_private_repos(args.private_repos))
                                   if args.private_repos else ([], False))
        floor = (read_floor(args.classification_floor, args.area_policy, args.area_policy_digest)
                 if args.area_policy is not None else None)
        graphs = level_graphs(args.repo) if floor else None
        classified, classified_failed = (classification_check(floor_graphs(args.repo, tuple(args.exclude), None,
                                                                           graphs), floor, args.classification_floor)
                                         if args.classification_floor is not None else ([], False))
        cited, cited_failed = (cite_check(graphs, floor, tuple(args.exclude), args.repo) if args.classification_cites
                               else ([], False))
        lowered, lowered_failed = (downgrade_check(args.repo, _common_ancestor(args.repo, args.base), floor,
                                                   tuple(args.exclude), from_index=False)
                                   if args.classification_downgrade else ([], False))
        overdue, overdue_failed = (rituals_check(items, args.as_of, args.runs, args.grace)
                                   if args.rituals_overdue else ([], False))
    except (Broken, OSError, ValueError) as exc:
        print(_("GATE BROKEN  {error}").format(error=exc))
        return 2
    recorded = []  # as pioras no texto que a base grava (pt-BR), independente da língua da saída
    texts = dict(items)
    hashes = {name: node_hashes(text) for name, text in items} if (args.update or base is not None) and not single else {}
    legacy_note = None
    if base is not None and not single and "_records" in base and "contract_version" not in base:
        sha, why = legacy_reference(args.repo, read_from, base)
        if sha is None:
            legacy_note = _("· the baseline has no contract version and no per-node hashes, and they could not be read "
                            "from the commit that wrote it ({why}): a SHOULD code new in the contract is compared as "
                            "before; once the baseline is written with --update, the next new code on an unchanged node "
                            "will be contract-carried debt").format(why=why)
        else:
            fill_from_commit(args.repo, base, sha, why)
            legacy_note = _("· old baseline: the contract version ({version}) and the per-node hashes were read from "
                            "commit {sha}, which last wrote it").format(version=why, sha=sha[:12])
    inh_total, inh_graph = (inherited_debt(base, measured, texts, hashes) if base is not None and not single
                            else (None, None))
    rc, lines, worse = (compare(base, now, set(measured), debt_now, args.strict_identity, recorded, inh_total)
                        if base is not None else (0, [], False))
    changed_contract = base is not None and any(base.get(k) != now[k] for k in ("contract", "contract_sha256"))
    if changed_contract and single:
        lines.insert(0, _("· the single-file baseline (--baseline X.json) records neither the contract version nor "
                          "per-node hashes: contract-carried debt needs the {folder}/ folder; a SHOULD code new in the "
                          "contract is compared as before").format(folder=DEFAULT_BASELINE))
    elif changed_contract and inh_total is None:
        lines.insert(0, legacy_note or _("· the baseline has no contract version and no per-node hashes (written before "
                                         "the contract-carried debt): a SHOULD code new in the contract is compared as "
                                         "before; once the baseline is written with --update, the next new code on an "
                                         "unchanged node will be contract-carried debt"))
    elif changed_contract and legacy_note:
        lines.insert(0, legacy_note)
    try:
        tampered = stamp_problems(args.allow_unreleased)
        if args.allow_unreleased and args.update and is_bench_vendor():
            print(_("✗ --update refused: a bench vendor (unreleased) never writes the baseline; compare without "
                    "--update"))
            return 1
    except Broken as exc:
        print(_("GATE BROKEN  {error}").format(error=exc))
        return 2
    if tampered:
        rc, worse, lines = 1, True, tampered + lines
        if args.update:  # contrato adulterado não vira base, nem com --accept-regression
            print("\n".join(lines + [_("✗ --update refused: the vendor does not pass its stamp (see above)")]))
            return 1
    print("\n".join(lines + detail(base, now) + sources + private + classified + cited + lowered + overdue))
    if not args.update:
        return 1 if (sources_failed or private_failed or classified_failed or cited_failed or lowered_failed
                     or overdue_failed) else rc
    if worse and not args.accept_regression:
        print(_("✗ --update refused: something got worse. Fix it, or accept it with --accept-regression \"<reason>\""
                " (it stays in the baseline)"))
        return 1
    accepted = list((base or {}).get("accepted_regressions", []))
    added = ({"date": datetime.date.today().isoformat(), "reason": args.accept_regression,
              "worse": recorded} if worse else None)
    try:
        if single:
            new = dict(now)
            new["accepted_regressions"] = accepted + ([added] if added else [])
            if not new["accepted_regressions"]:
                del new["accepted_regressions"]
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(json.dumps(new, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        else:
            if path.exists() and not path.is_dir():
                raise Broken(_("{path} exists and is not a folder: the 4.16.0 baseline is a folder").format(path=path))
            keep = {}
            for name, r in measured.items():  # a dívida herdada só cai: o mínimo entre a gravada e a contagem de agora
                counts = r.get("should_counts") or {c: 1 for c in r["should"]}
                prev = ((base or {}).get("_records") or {}).get(name, {}).get("inherited") or {}
                merged = {c: min(n, counts.get(c, 0)) for c, n in prev.items() if type(n) is int and n > 0}
                for c, n in ((inh_graph or {}).get(name) or {}).items():
                    merged[c] = merged.get(c, 0) + n
                merged = {c: n for c, n in merged.items() if n > 0}
                if merged:
                    keep[name] = merged
            write_dir(path, measured, now, accepted, added, hashes, keep)
            if read_from != path and read_from.is_file():
                read_from.unlink()  # a migração: o arquivo único sai, e a pasta passa a ser a base
                print(_("· baseline migrated: {old} → {new}/ (one record per graph; the verdict does not change)")
                      .format(old=read_from, new=path))
    except (Broken, OSError) as exc:
        print(_("GATE BROKEN  {error}").format(error=exc))
        return 2
    print(_("baseline written: {path} ({graphs} graphs, {held} in the inherited debt)").format(
        path=path, graphs=now["graphs"], held=len(now["failing"])))
    return 0


if __name__ == "__main__":
    sys.exit(main())
