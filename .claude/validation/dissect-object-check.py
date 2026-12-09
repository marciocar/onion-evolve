#!/usr/bin/env python3
"""dissect-object-check — o checador de forma da dissecação de QUALQUER objeto (família, Etapa 0, veredito, destino).

Cobra, por comando, os itens do estudo (8 da §6, o registro de ideias, a candidata do parque da §1c, a síntese e os níveis de maturidade do N2), e o item 12 sobre o registro, da doutrina (.claude/commands/common/prompts/dissect-doctrine.md) sobre o grafo
de UM estudo e o git log. Determinístico, sem LLM e sem rede.

  item 1  x_dissect_tool, x_dissect_family e a aresta TRACES_TO para o registro existem e concordam
  item 2  o veredito pertence aos vereditos da família; `perseguir` declara x_dissect_pursue; o veredito e o nível
          são os que o refutador sustentou, quando quem conduz os passa (--expect-verdict, --max-level)
  item 3  x_study_destination pertence ao enum (core | panorama | projeto:<slug> | projeto-novo)
  item 4  x_who_pays e x_unverified presentes
  item 5  S_STAGE0 com x_criterion cujo sha256 bate com o plano COMMITADO, plano na pasta do estudo com os 8 elementos,
          nunca reescrito depois, e commit ancestral ESTRITO do primeiro commit que traz um nó de nível 0
  item 6  parque e rejeição com superação: nó com locality, ou x_dissect_overcoming_search com where: web
  item 7  parque com x_dissect_trigger na lista branca do kg_query, lendo o que persiste, e ainda NÃO disparado;
          no parque JÁ SELADO (done + x_dissect_sealed_by válido) o disparo não reprova: sai como AVISO, porque é o
          que o destino precisa ver para reabrir (achado da curadoria em 2026-10-25)
  item 8  app com N2 sem artefato aberto nem uso observado: nível máximo 1 e veredito parquear
  item 9  o REGISTRO DE IDEIAS, em toda dissecação (estudo, veredito positivo, negativo e a que o eliminatório
          encerra): nós com x_dissect_idea {kind, onion, why, source}, cobrindo funcionalidade, estratégia e decisão
          de desenho (ou a lacuna declarada em x_dissect_ideas_gap), e a ideia candidata com valor estimado. O
          eliminatório barra o USO do código, nunca a colheita (crítica do maestro de 2026-11-07: o quicue-kg saiu
          rejeitado pelo E1 com as lições medidas "fora da escada", e o imessage e o MCP Agent Mail saíram pelo E1/E2
          sem uma ideia registrada). Com peças, cada peça é um objeto e tem as SUAS ideias (x_dissect_idea.piece).
          Toda ideia declara o DESTINO que a consome (repo:caminho#ID, issue SAC-123 ou URL) ou `nenhum` com o porquê:
          o censo de 2026-11-07 achou o padrão "lida até o N2, citada no rótulo do veredito e nunca entregue".
  item 10 a candidata que o parque nomeia (x_dissect_candidate: [repo:]caminho#ID) existe e não foi rejeitada depois:
          rejeitada, o gatilho do parque ficou órfão (caso real: o parque do canal neutro da curadoria nomeia o MCP
          Agent Mail, rejeitado pela licença em 2026-11-06). No parque JÁ SELADO sai como AVISO, para o destino reabrir.
  item 11 o estudo final traz <pasta-do-grafo>/SYNTHESIS.md, e ela cita o grafo da mesma pasta (no kg: do frontmatter
          ou num link): a síntese é projeção do grafo, não documento solto. Sem ela o estudo passava na forma (caso
          medido em 2026-11-12: uma dissecação da curadoria só ganhou a síntese depois de cobrada). Stage plan não cobra.
          CATRACA: Etapa 0 anterior a SYNTHESIS_SINCE e estudo não tocado desde que a régua chegou ao repo saem como
          AVISO (o adotante que confere todos os estudos quando a régua muda; PR #339 da curadoria, 2026-11-18).

  item 12 o REGISTRO (modo --registry): toda família nascida depois do registro v1 traz a prova N2 do mecanismo em
          x_dissect_family_spec.n2_proof {source, decision, mechanism, limits}: source e decision são ponteiros
          <repo>:<caminho>#<ID> distintos (a evidência e o selo do maestro, este num nó D_ ou Q_), mechanism diz o que
          roda no N2 e limits lista o que ficou declarado sem provar (vazia vale, ausente não). O checador confere a
          FORMA do ponteiro, não resolve o alvo noutro repo. Repo privado entra pelo apelido do papel (curadoria:),
          nunca pelo id (REGRA 106). As seis famílias v1 (FAMILIES_V1, pelo par id → pref) nasceram antes da régua,
          pela decisão de 2026-10-24, e ficam fora; o conjunto só encolhe. Nasceu com a família «midia»
          (D_DISSECT_OBJECT_TAXONOMY_MAP da curadoria, 2026-11-27: forjar só o que tem prova N2).
  item 13 os NÍVEIS DE MATURIDADE do N2 (família com n2_ratchet no registro: padrao, decisão do maestro de 2026-11-27,
          Q_PATTERN_MATURITY_LEVELS da curadoria). O estudo que chega ao N2, ou que absorve ou costura, declara
          meta.x_dissect_maturity (proto | estabelecido | classico) e o checador confere: a ENTRADA é proto, com
          proto_min (2, o piso do GoF) usos conhecidos de fontes distintas no N2 (x_dissect_known_use {source},
          fonte normalizada; o pai do derivado não conta); estabelecido pede established_min (3) ou, com meta.x_dissect_derived: {from: <pai>},
          established_min_derived (2); clássico é estabelecido PROMOVIDO por longevidade (x_dissect_longevity
          {since, source}, data não futura), que nunca é porta de entrada. Os pisos vêm do REGISTRO. Nó refuted ou
          superseded não conta. Absorver e costurar exigem a maturidade; parquear ou rejeitar só a conferem se a
          declaram. Padrão de agente em construção entra como proto, declarado. A família de RATCHET_FAMILIES sem
          n2_ratchet reprova no item 12.

PEÇAS (achado da curadoria em 2026-10-26): um objeto pode ter peças de vereditos diferentes (costurar uma, parquear
outra). O meta declara `x_dissect_pieces: [ids]` (2 ou mais), e cada peça tem o SEU `x_dissect_verdict`, o mesmo campo
do veredito único, para o censo e o --context enxergarem. Aí o item 2 aceita um veredito por peça declarada (veredito
fora delas ou peça sem veredito reprova), e os itens 2, 6, 7 e 8 julgam CADA peça com as regras de sempre; o selo
(status done + x_dissect_sealed_by) é por peça, porque o destino sela cada uma no seu tempo. `x_piece_verdict` é lido
como apelido do 1º estudo que usou peças: sem ele, aquele parque saía calado, e é o caso que esta leitura existe para ver.
Sem `x_dissect_pieces`, tudo como antes: um veredito por estudo.

Modos:
  dissect-object-check.py <grafo> [--stage plan|final] [--allow-uncommitted] [--expect-verdict V] [--max-level N]
      --expect-verdict com peças: V vale para todas, ou ID=V,ID=V nomeando cada peça (peça fora do mapa reprova)
      rc 0 sem achado · 1 com achado · 3 não pôde medir; linhas `aviso item N <código>:` informam e não mudam o rc
      --allow-uncommitted: quem conduz confere ANTES de commitar; só stage0-nao-commitado e n0-nao-commitado deixam
      de ser achado. O gate do comando roda sem ela.
  dissect-object-check.py --context      projeção para a sessão (peça 3): famílias e estudos
  dissect-object-check.py --registry     o item 12 sobre o próprio registro; rc 0 · 1 · 3 (o lint o roda)

ORIGEM: protótipo de um adotante de curadoria (o checador e a bancada dele), absorvido no core por
decisão do maestro de 2026-10-24, com o registro de famílias em .claude/validation/dissect-families.kg.yaml.

TETO DECLARADO: o checador confere FORMA, PERTENÇA e ORDEM no git. Se a superação de fato entrega o valor, ou se o
gatilho mede a coisa certa, é trabalho do Elenxo. O que ele não faz é executar texto vindo de um .kg.yaml: o gatilho
só roda como argumentos de uma lista branca do kg_query, sem shell. E ele só julga quem o chama: o lint não o roda
sobre o corpus (só o --registry, sobre o registro), e o passo de GATE do /meta:dissect é quem o exige.
"""
import hashlib
import json
import os
import re
import subprocess
import sys

try:
    import yaml
except ImportError:  # sem PyYAML não há medição: 3, nunca 0
    print("dissect-object-check: PyYAML ausente no python3; não meço (rc 3)", file=sys.stderr)
    sys.exit(3)

REGISTRY = ".claude/validation/dissect-families.kg.yaml"
# as ferramentas do KG-SSOT pelo resolver único (utils/kg/kgssot_tools.py): KG_SSOT_TOOLS, senão o vendor, senão
# tools/ quando a raiz É o produto (no repo do kg-ssot o caminho fixo no vendor dava rc 3 em toda dissecação).
# Nada casou: o caminho de hoje, e a ausência segue medida como "não medi". A raiz é o cwd, como o kg_query --root .
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "utils", "kg"))
try:
    import kgssot_tools  # noqa: E402
except ImportError:  # o resolver não viajou: não há como achar as ferramentas, então não meço (rc 3, nunca 0)
    print("dissect-object-check: o resolver das ferramentas do KG-SSOT (utils/kg/kgssot_tools.py) ausente; não meço (rc 3)", file=sys.stderr)
    sys.exit(3)
KG_QUERY = kgssot_tools.tool(".", "kg_query.py")
KG_CRITERION = kgssot_tools.tool(".", "kg_criterion.py")
DEST_FIXED = {"core", "panorama", "projeto-novo"}
DEST_PROJECT = re.compile(r"^projeto:[a-z0-9][a-z0-9-]*$")
PURSUE = {"estudo", "projeto-novo"}
SEALED_BY = re.compile(r"^[A-Za-z0-9._-]+:[^\s#]+#[A-Z][A-Z0-9_]*$")
N2_EVIDENCE_OK = {"artefato-aberto", "uso-observado"}
SINCE = re.compile(r"^\d{4}(-\d{2}(-\d{2})?)?$")  # item 13: a longevidade se data por ano, mês ou dia
# item 12: as famílias do registro v1 (decisão de 2026-10-24) nasceram antes da régua da prova N2 e ficam fora dela;
# toda família forjada depois traz n2_proof. Conjunto congelado: família nova nunca entra aqui, só sai.
# A isenção vale pelo PAR id → pref: trocar o nome de uma família v1 não cria família nova isenta (refutador, 2026-11-27).
FAMILIES_V1 = {"T_FAMILY_FERRAMENTA": "ferramenta", "T_FAMILY_PRATICA": "pratica", "T_FAMILY_ATOR": "ator",
               "T_FAMILY_APP": "app", "T_FAMILY_CATEGORIA": "categoria", "T_FAMILY_IDEIA": "ideia"}
# o selo da prova N2 aponta um nó de decisão ou uma pergunta selada (D_ ou Q_)
SEAL_NODE = re.compile(r"#[DQ]_[A-Z0-9_]+$")
STAGE0_HEADINGS = re.compile(r"^## ([1-8])\.", re.M)
UNCOMMITTED_CODES = {"stage0-nao-commitado", "n0-nao-commitado"}
# a lista branca do gatilho: só flags de seleção do kg_query; nada que leia estado transitório
TRIGGER_FLAGS = {"--id", "--id-prefix", "--type", "--status", "--plane", "--layer", "--file", "--text",
                 "--around", "--depth", "--edge-type", "--direction"}
# a régua do item 9 vale para o estudo cuja Etapa 0 foi registrada a partir daqui; o anterior sai como AVISO (rc 0) com
# a mesma lista, para o update não pôr em vermelho o corpus de um adotante que roda o checador sobre TODOS os estudos
# no CI (a curadoria tem 22) e travar atualizações alheias à colheita. A dívida fica visível e a colheita, a cargo dele.
IDEAS_SINCE = "2026-11-07T00:00:00+00:00"
# o item 11 nasceu sem o corte que o item 9 tem, e o update ea93c767 da curadoria (PR #339, 2026-11-18) pôs em vermelho
# 14 estudos que o PR não tocava: a régua nova virava refém da dívida que ela mesma expõe. A catraca do item 11 tem duas
# condições, e as duas têm de valer para o achado sair como AVISO: a Etapa 0 é anterior ao corte, e o estudo não foi
# tocado desde que a régua chegou a ESTE repo (o 1º commit em que o checador traz RULE_MARKER). Estudo criado ou tocado
# depois disso é cobrado inteiro; e a tolerância só cobre o item 11: dívida em outro item reprova como sempre.
SYNTHESIS_SINCE = "2026-11-13T00:00:00+00:00"
RULE_MARKER = {11: "def synthesis_check("}
CHECKER_REL = ".claude/validation/dissect-object-check.py"
IDEA_KINDS = ("funcionalidade", "estrategia", "decisao-de-desenho")
IDEA_ONION = {"temos", "nao-temos", "diferente"}
# o destino que consome a ideia: o nó de um repo (o mesmo formato do selo), uma issue (SAC-123) ou a URL dela
IDEA_DESTINATION = re.compile(r"^([A-Za-z0-9._-]+:[^\s#]+#[A-Z][A-Z0-9_]*|[A-Z][A-Z0-9]+-\d+|https?://\S+)$")
CANDIDATE = re.compile(r"^(?:([A-Za-z0-9._-]+):)?([^\s#:]+\.kg\.ya?ml)#([A-Z][A-Z0-9_]*)$")
# a fonte da ideia: arquivo:linha (com pino ou caminho upstream, ex. repo@sha:src/x.py:42 ou core/decision.cue:14-17)
# ou o doc por URL; texto solto ("o README") não se reencontra
IDEA_SOURCE = re.compile(r"^(https?://\S+|\S+:\d+(-\d+)?)$")
TRIGGER_PERSISTENT_STATUS = {"superseded", "done"}  # medido no 1º estudo do adotante: contar estado transitório fazia o gatilho nunca valer


class NotMeasured(Exception):
    """o checador não conseguiu medir: rc 3, nunca aprovação."""


def git(*args):
    r = subprocess.run(["git", *args], capture_output=True, text=True)
    return r.returncode, r.stdout


def lf_sha(data):
    return hashlib.sha256(data.replace(b"\r\n", b"\n")).hexdigest()


def load(path):
    with open(path, encoding="utf-8") as fh:
        doc = yaml.safe_load(fh)
    if not isinstance(doc, dict):
        raise ValueError("não é um mapa YAML")
    return doc


def registry_families():
    """{pref: spec} lido do registro; o id do nó vai junto para conferir a ponta da aresta, e os labels `hidden` viram
    apelidos legados (A, B, C) lidos do PRÓPRIO registro, nunca de uma tabela paralela no código. Registro sem família
    viva não é registro: rc 3, porque com ele vazio todo estudo sairia fora do registro e o defeito seria do medidor."""
    doc = load(REGISTRY)
    out, legacy = {}, {}
    for n in doc.get("nodes") or []:
        if not isinstance(n, dict):
            continue
        term, spec = n.get("x_term"), n.get("x_dissect_family_spec")
        if isinstance(term, dict) and isinstance(spec, dict) and n.get("status") != "superseded":
            pref = str(term.get("pref"))
            out[pref] = {"id": n.get("id"), **spec}
            for lab in term.get("labels") or []:
                if isinstance(lab, dict) and lab.get("kind") == "hidden" and lab.get("literal"):
                    legacy[str(lab["literal"])] = pref
    if not out:
        raise NotMeasured("o registro %s não tem nenhuma família viva (x_term + x_dissect_family_spec)" % REGISTRY)
    return out, legacy


def nodes_of(doc):
    return [n for n in (doc.get("nodes") or []) if isinstance(n, dict)]


def level_of(n):
    """o nível do nó: inteiro 0..4; None sem a chave; 'invalido' com a chave e outro valor (string, N2, bool)."""
    if "x_dissect_level" not in n:
        return None
    v = n["x_dissect_level"]
    if isinstance(v, int) and not isinstance(v, bool) and 0 <= v <= 4:
        return v
    return "invalido"


def history(path):
    """[(commit, caminho naquele commit)] do mais antigo ao mais novo, seguindo renomes."""
    if subprocess.run(["git", "rev-parse", "--verify", "-q", "HEAD"], capture_output=True).returncode != 0:
        return []  # repo sem nenhum commit: não há história, e isso é medida (nada commitado), não falha
    # --follow não segue renome junto com --reverse (limitação do git, medida em 2026-10-23): inverte aqui
    rc, out = git("log", "--follow", "--format=%H", "--name-only", "--", path)
    if rc != 0:
        raise NotMeasured("git log --follow %s falhou" % path)
    hist, cur = [], None
    for line in out.splitlines():
        line = line.strip()
        if re.fullmatch(r"[0-9a-f]{40}", line):
            cur = line
        elif line and cur:
            hist.append((cur, line))
            cur = None
    return hist[::-1]


def first_n0_commit(path):
    """o primeiro commit em que o grafo (seguindo renomes) tem um nó de nível 0, lido pelo YAML, não por regex."""
    for commit, p in history(path):
        rc, blob = git("show", "%s:%s" % (commit, p))
        if rc != 0:
            continue
        try:
            doc = yaml.safe_load(blob)
        except yaml.YAMLError:
            continue
        if isinstance(doc, dict) and any(level_of(n) in (0, "invalido") for n in nodes_of(doc)):
            return commit
    return ""


NOTICES = []  # avisos do último check(): (item, código, detalhe); informam e não mudam o rc


def check(path, stage, allow_uncommitted=False, expect_verdict=None, max_level=None):
    findings = []
    add = lambda item, code, detail: findings.append((item, code, detail))
    del NOTICES[:]
    note = lambda item, code, detail: NOTICES.append((item, code, detail))
    doc = load(path)
    meta = doc.get("meta") or {}
    fams, legacy = registry_families()
    nodes = nodes_of(doc)
    by_id = {n.get("id"): n for n in nodes}
    study_dir = os.path.dirname(os.path.normpath(path))

    # item 1 — família declarada, no registro, e a aresta para o mesmo termo
    tool = meta.get("x_dissect_tool")
    if not (isinstance(tool, str) and tool.strip()):
        add(1, "sem-x_dissect_tool", "meta.x_dissect_tool ausente: o censo e o --check-verdict não enxergam o estudo")
    fam = meta.get("x_dissect_family")
    fam = legacy.get(fam, fam) if isinstance(fam, str) else fam
    spec = fams.get(fam) if isinstance(fam, str) else None
    if spec is None:
        add(1, "familia-fora-do-registro", "meta.x_dissect_family=%r não é pref de família viva em %s (proposta: a família entra no registro por PR antes do N0)" % (meta.get("x_dissect_family"), REGISTRY))
    else:
        want = "%s#%s" % (REGISTRY, spec["id"])
        edges = [e for e in (doc.get("external_edges") or []) if isinstance(e, dict)]
        hit = [e for e in edges if e.get("edge_type") == "TRACES_TO" and e.get("to") == want]
        if not hit:
            other = [e.get("to") for e in edges if str(e.get("to", "")).startswith(REGISTRY + "#")]
            if other:
                add(1, "aresta-familia-discorda", "esperada external_edges TRACES_TO para %s; achadas: %s" % (want, other))
            else:
                add(1, "aresta-familia-ausente", "esperada external_edges TRACES_TO para %s; nenhuma achada" % want)

    # item 3 — destino no enum
    dest = meta.get("x_study_destination")
    if not (isinstance(dest, str) and (dest in DEST_FIXED or DEST_PROJECT.match(dest))):
        add(3, "destino-fora-do-enum", "meta.x_study_destination=%r; enum: core | panorama | projeto:<slug> | projeto-novo" % dest)

    # item 5 — nível bem formado, e a Etapa 0 pré-registrada antes do N0, pelo conteúdo commitado
    bad_levels = [n.get("id") for n in nodes if level_of(n) == "invalido"]
    if bad_levels:
        add(5, "nivel-invalido", "x_dissect_level tem de ser inteiro de 0 a 4 (sem aspas); nós: %s" % bad_levels)
    s0 = by_id.get("S_STAGE0")
    crit = s0.get("x_criterion") if isinstance(s0, dict) else None
    if not isinstance(crit, dict):
        add(5, "sem-S_STAGE0", "nó S_STAGE0 com x_criterion ausente")
    else:
        ref = os.path.normpath(str(crit.get("ref") or "")) if crit.get("ref") else ""
        want_ref = os.path.join(study_dir, "STAGE0.md")
        if ref != want_ref:
            add(5, "stage0-ref-fora-do-estudo", "x_criterion.ref=%r; exigido %s (o plano mora na pasta do estudo)" % (crit.get("ref"), want_ref))
        elif not os.path.isfile(ref):
            add(5, "stage0-ref-ausente", "%s não existe na árvore" % ref)
        else:
            plan_check(add, path, ref, crit, allow_uncommitted, stage)

    if stage == "plan":
        return findings

    # item 11 — a SYNTHESIS.md do estudo final, projeção do grafo da mesma pasta (caso medido: uma dissecação da
    # curadoria passou na forma sem síntese, e só a ganhou depois de cobrada)
    # catraca: o estudo anterior à régua e não tocado desde que ela chegou recebe a mesma lista como aviso (rc 0)
    del CATRACA_WHY[:]
    synth_legacy = registered_before(by_id.get("S_STAGE0"), SYNTHESIS_SINCE) and untouched_since_rule(11, study_dir)
    why = (" (%s)" % CATRACA_WHY[0]) if CATRACA_WHY else ""
    synthesis_check((lambda item, code, detail: add(item, code, detail + why)) if not synth_legacy else (lambda item, code, detail: note(11, code, "estudo anterior a %s e não tocado desde que a régua chegou, aviso e não achado: %s" % (SYNTHESIS_SINCE[:10], detail))), path, study_dir)

    # item 4 — quem paga e o que não foi verificado
    if not (isinstance(meta.get("x_who_pays"), str) and meta["x_who_pays"].strip()):
        add(4, "sem-x_who_pays", "meta.x_who_pays ausente ou vazio (quem paga e se abre via de bilhetagem)")
    if not isinstance(meta.get("x_unverified"), list):
        add(4, "sem-x_unverified", "meta.x_unverified ausente: a lista do que não foi verificado (vazia vale, ausente não)")

    # item 9 — o registro de ideias vem ANTES do veredito: é obrigatório em toda dissecação, e os retornos cedo do item 2
    # (estudo, veredito ausente, peças mal formadas) não podem pulá-lo
    legacy = registered_before(by_id.get("S_STAGE0"), IDEAS_SINCE)
    ideas_check(add if not legacy else (lambda item, code, detail: note(9, code, "Etapa 0 anterior a %s, aviso e não achado: %s" % (IDEAS_SINCE[:10], detail))), meta, nodes, by_id)

    # item 2 — um veredito (ou um por peça declarada), do vocabulário da família, e o que o Elenxo sustentou
    for n in nodes:  # o apelido e o campo dizendo coisas diferentes: qual dos dois o destino sela?
        if n.get("x_dissect_verdict") is not None and n.get("x_piece_verdict") is not None and str(n["x_dissect_verdict"]) != str(n["x_piece_verdict"]):
            add(2, "veredito-de-peca-diverge", "%s: x_dissect_verdict=%s e x_piece_verdict=%s; fica o x_dissect_verdict, e o apelido sai" % (n.get("id"), n["x_dissect_verdict"], n["x_piece_verdict"]))
    vnodes = [n for n in nodes if verdict_of(n) is not None]
    # o modo estudo do core (§1b da doutrina) para no N2 SEM veredito: a família, a Etapa 0, o destino, quem paga e o
    # não verificado seguem cobrados; veredito ali é o estudo decidindo, e o censo já o chama de INCOERENTE
    if meta.get("x_dissect_mode") == "study":
        if vnodes:
            add(2, "estudo-com-veredito", "meta.x_dissect_mode: study não emite veredito; achado em %s" % [n.get("id") for n in vnodes])
        return findings
    pieces = meta.get("x_dissect_pieces")
    if pieces is None:
        if len(vnodes) != 1:
            if vnodes:
                add(2, "veredito-duplicado", "%d nós com veredito (%s); exigido 1, ou declare as peças em meta.x_dissect_pieces" % (len(vnodes), [n.get("id") for n in vnodes]))
            else:
                add(2, "veredito-ausente", "nenhum nó com x_dissect_verdict; exigido 1")
            return findings
        judged = vnodes
    else:
        well = (isinstance(pieces, list) and len(pieces) >= 2 and all(isinstance(p, str) for p in pieces)
                and len(set(pieces)) == len(pieces))
        if not well or any(p not in by_id for p in pieces):
            add(2, "pecas-mal-formadas", "meta.x_dissect_pieces=%r; exigida lista de 2 ou mais ids distintos de nós deste grafo" % (pieces,))
            return findings
        for n in vnodes:
            if n.get("id") not in pieces:
                add(2, "veredito-fora-das-pecas", "%s tem veredito e não está em meta.x_dissect_pieces %s" % (n.get("id"), pieces))
        for p in pieces:
            if verdict_of(by_id[p]) is None:
                add(2, "peca-sem-veredito", "a peça %s está em meta.x_dissect_pieces e não tem x_dissect_verdict" % p)
        judged = [by_id[p] for p in pieces if verdict_of(by_id[p]) is not None]
    expect_map = None
    if expect_verdict is not None and "=" in expect_verdict:
        expect_map = dict(kv.split("=", 1) for kv in expect_verdict.split(",") if "=" in kv)
        stray = sorted(set(expect_map) - {n.get("id") for n in judged})
        if stray:
            add(2, "veredito-diverge-do-elenxo", "o Elenxo sustentou vereditos para %s, que não são vereditos deste grafo" % stray)
        # peça fora do mapa não é peça conferida: sem isto, o mapa com uma peça só deixava as outras sem juiz
        unjudged = sorted(n.get("id") for n in judged if n.get("id") not in expect_map)
        if unjudged:
            add(2, "veredito-sem-elenxo", "o mapa do --expect-verdict não diz o que o Elenxo sustentou para %s" % unjudged)
    levels = [level_of(n) for n in nodes if isinstance(level_of(n), int)]
    if max_level is not None and levels and max(levels) > max_level:
        add(2, "nivel-acima-do-sustentado", "o grafo chega ao N%d; o Elenxo sustentou até o N%d" % (max(levels), max_level))
    verdicts = []
    for vn in judged:
        verdict = str(verdict_of(vn))
        verdicts.append(verdict)
        want = expect_map.get(vn.get("id")) if expect_map is not None else expect_verdict
        judge_verdict(add, note, vn, verdict, want, spec, fam, by_id, path)

    # item 8 — app sem artefato no N2 fica no nível 1 e só parqueia
    if fam == "app":
        with_art = []
        for n in nodes:
            if level_of(n) != 2 or n.get("x_dissect_n2_evidence") not in N2_EVIDENCE_OK:
                continue
            if n.get("x_dissect_n2_evidence") == "uso-observado":
                proto = os.path.normpath(str(n.get("trace") or ""))
                tracked = subprocess.run(["git", "ls-files", "--error-unmatch", proto], capture_output=True).returncode == 0
                if not (os.path.dirname(proto) == study_dir and os.path.basename(proto).startswith("PROTOCOL") and proto.endswith(".md") and tracked):
                    add(8, "uso-observado-sem-protocolo", "%s declara uso observado; o trace tem de ser um PROTOCOL*.md rastreado na pasta do estudo (achado: %r)" % (n.get("id"), n.get("trace")))
                    continue
            with_art.append(n)
        if not with_art:
            deep = sorted({lv for lv in levels if lv >= 2})
            if deep:
                add(8, "app-acima-do-nivel-1", "N2 sem artefato aberto nem uso observado; nós nos níveis %s" % deep)
            if any(v != "parquear" for v in verdicts):
                add(8, "app-sem-artefato-veredito", "N2 sem artefato limita o veredito a parquear; achado %s" % verdicts)

    # item 13 — os níveis de maturidade do N2, para a família que declara n2_ratchet no registro
    if isinstance(spec, dict) and "n2_ratchet" in spec:
        ratchet_check(add, meta, nodes, levels, verdicts, spec["n2_ratchet"])
    return findings


MATURITY = ("proto", "estabelecido", "classico")
# as famílias cuja catraca do N2 é obrigatória, pelo par id → pref: apagar o n2_ratchet do registro desligava o item 13
# inteiro com tudo verde (refutador, 2026-11-27). Conjunto que só cresce.
RATCHET_FAMILIES = {"T_FAMILY_PADRAO": "padrao"}


def ratchet_ok(r):
    """a forma do n2_ratchet: os três pisos inteiros ≥ 1 em ordem (proto ≤ derivado ≤ estabelecido) e a promoção a
    clássico por longevidade como booleano."""
    if not isinstance(r, dict):
        return False
    p, e, ed = r.get("proto_min"), r.get("established_min"), r.get("established_min_derived")
    ints = all(isinstance(x, int) and not isinstance(x, bool) and x >= 1 for x in (p, e, ed))
    return ints and p <= ed <= e and isinstance(r.get("classic_by_longevity"), bool)


def source_key(src):
    # a fonte normalizada: URL sem esquema, sem www., host em minúsculas, sem fragmento nem barra final, COM a query
    # (dois item?id= do HN são threads distintas); arquivo:linha vira o arquivo normalizado. Três linhas do mesmo
    # arquivo, ou a mesma URL por http/https, www ou #x, são UMA fonte (refutador, 2026-11-27).
    src = src.strip()
    m = re.match(r"^https?://(?:www\.)?([^/?#]+)([^#]*)", src, re.I)
    if m:
        path, _, q = m.group(2).partition("?")
        return m.group(1).lower() + path.rstrip("/") + ("?" + q if q else "")
    return os.path.normpath(re.sub(r":\d+(-\d+)?$", "", src))


def since_date(since):
    """AAAA[-MM[-DD]] como data real (o 1º dia que falta), ou None para data inválida (13º mês, ano 0000)."""
    import datetime
    try:
        parts = [int(x) for x in since.split("-")] + [1, 1]
        return datetime.date(parts[0], parts[1], parts[2])
    except ValueError:
        return None


def ratchet_check(add, meta, nodes, levels, verdicts, ratchet):
    """item 13: os níveis de maturidade. Entrada = proto com proto_min usos de fontes distintas; o nível é declarado
    (meta.x_dissect_maturity) e conferido; estabelecido pede established_min (ou o do derivado); clássico é estabelecido
    promovido por longevidade, que nunca substitui uso."""
    if not ratchet_ok(ratchet):
        raise NotMeasured("n2_ratchet fora da forma no registro (rode dissect-object-check.sh --registry)")
    import datetime
    today = datetime.date.today()
    uses, long_ok = set(), False
    for n in nodes:
        if n.get("status") in ("refuted", "superseded"):
            continue  # uso ou longevidade refutados não contam
        ku = n.get("x_dissect_known_use")
        if ku is not None:
            if isinstance(ku, dict) and isinstance(ku.get("source"), str) and IDEA_SOURCE.match(ku["source"].strip()):
                lv = level_of(n)
                if isinstance(lv, int) and lv >= 2:  # o uso conta no N2, onde a recorrência é conferida
                    uses.add(source_key(ku["source"]))
            else:
                add(13, "uso-conhecido-mal-formado", "%s: x_dissect_known_use exige {source} com URL ou arquivo:linha; achado %r" % (n.get("id"), ku))
        lg = n.get("x_dissect_longevity")
        if lg is not None:
            when = since_date(str(lg.get("since"))) if isinstance(lg, dict) and SINCE.match(str(lg.get("since") or "")) else None
            if (when is not None and when <= today and isinstance(lg.get("source"), str)
                    and IDEA_SOURCE.match(lg["source"].strip())):
                long_ok = True
            else:
                add(13, "longevidade-mal-formada", "%s: x_dissect_longevity exige {since: AAAA[-MM[-DD]] válida e não futura, source: URL ou arquivo:linha}; achado %r" % (n.get("id"), lg))
    der = meta.get("x_dissect_derived")
    derived = isinstance(der, dict) and isinstance(der.get("from"), str) and bool(IDEA_SOURCE.match(der["from"].strip()))
    if der is not None and not derived:
        add(13, "derivado-mal-formado", "meta.x_dissect_derived exige {from: URL ou arquivo:linha do padrão-pai}; achado %r" % (der,))
    if derived:
        uses.discard(source_key(der["from"]))  # o pai não é uso do derivado
    positive = any(v in ("absorver", "costurar") for v in verdicts)
    mat = meta.get("x_dissect_maturity")
    if (mat is not None or positive) and mat not in MATURITY:
        add(13, "maturidade-ausente", "meta.x_dissect_maturity exige um de %s (o nível é declarado e conferido; absorver e costurar o exigem); achado %r" % ("|".join(MATURITY), mat))
    if not positive and mat is None:
        return  # parquear ou rejeitar sem alegar maturidade: o N2 que refuta a recorrência fica registrado no N2
    if len(uses) < ratchet["proto_min"]:
        add(13, "catraca-n2-nao-cumprida", "%d uso(s) conhecido(s) de fontes distintas, abaixo da entrada proto (%d); a longevidade não substitui uso, e padrão sem recorrência fica no N1" % (len(uses), ratchet["proto_min"]))
        return
    if mat in ("estabelecido", "classico"):
        need = ratchet["established_min_derived"] if derived else ratchet["established_min"]
        if len(uses) < need:
            add(13, "maturidade-acima-da-prova", "%s pede %d uso(s) de fontes distintas%s; achados %d: declare proto" % (mat, need, " (derivado)" if derived else "", len(uses)))
    if mat == "classico" and not (long_ok and ratchet["classic_by_longevity"]):
        why = "a promoção por longevidade está desligada no registro" if long_ok else "sem longevidade provada (x_dissect_longevity)"
        add(13, "classico-sem-longevidade", "clássico é estabelecido promovido por longevidade: %s" % why)


def synthesis_check(add, path, study_dir):
    """o estudo final traz <pasta>/SYNTHESIS.md, e ela cita o grafo da pasta (no kg: do frontmatter ou num link)."""
    synth = os.path.join(study_dir, "SYNTHESIS.md")
    if not os.path.isfile(synth):
        add(11, "synthesis-ausente", "%s não existe: o estudo final traz a síntese, a projeção humana do grafo" % synth)
        return
    with open(synth, encoding="utf-8") as fh:
        text = fh.read()
    # o caminho, não o nome: o kg: resolve da raiz do repo e o link da pasta da síntese, e os dois têm de cair no
    # grafo medido (o ponteiro velho de um estudo movido ou renomeado tem o mesmo nome e outra pasta; refutador do #1638)
    cited = []
    fm = re.match(r"\A---\r?\n(.*?)\r?\n---[ \t]*\r?\n", text, re.S)
    if fm:
        try:
            front = yaml.safe_load(fm.group(1))
        except yaml.YAMLError:
            front = None
        kg = front.get("kg") if isinstance(front, dict) else None
        cited += [str(k).split("#", 1)[0].lstrip("/") for k in (kg if isinstance(kg, list) else [kg]) if k]
    for link in re.findall(r"\]\(\s*<?([^)\s>]+)", text):
        target = link.split("#", 1)[0]
        if not target or re.match(r"^[a-z][a-z0-9+.-]*:", target):  # âncora local ou URL não é o grafo do repo
            continue
        cited.append(target.lstrip("/") if target.startswith("/") else os.path.join(study_dir, target))
    graph = os.path.normpath(path)
    if not any(os.path.normpath(c) == graph for c in cited):
        add(11, "synthesis-nao-cita-o-grafo", "%s não cita %s no kg: do frontmatter (caminho da raiz) nem num link (caminho da pasta): a síntese é projeção do grafo, não documento solto" % (synth, graph))


def registered_before(s0, since):
    """True só quando o x_criterion.registered_at do S_STAGE0 é legível e anterior a `since`. Ilegível ou ausente não é
    anterior: a régua vale (o item 5 já acusa o S_STAGE0 que falta)."""
    import datetime
    crit = s0.get("x_criterion") if isinstance(s0, dict) else None
    raw = crit.get("registered_at") if isinstance(crit, dict) else None
    try:
        when = datetime.datetime.fromisoformat(str(raw))
    except (TypeError, ValueError):
        return False
    if when.tzinfo is None:
        when = when.replace(tzinfo=datetime.timezone.utc)
    return when < datetime.datetime.fromisoformat(since)


RULE_ARRIVAL = {}  # item → commit em que a régua chegou a este repo ("" = não chegou à história)


def rule_arrival(item):
    """o 1º commit deste repo em que o checador traz o marcador da régua do item (git log -S, do mais antigo)."""
    if item not in RULE_ARRIVAL:
        rc, out = git("log", "--reverse", "--format=%H", "-S", RULE_MARKER[item], "--", CHECKER_REL)
        RULE_ARRIVAL[item] = out.split()[0] if rc == 0 and out.split() else ""
    return RULE_ARRIVAL[item]


def authored(commit, parents, study_dir):
    """o commit MUDOU a pasta: difere de TODOS os pais (o merge que só traz a pasta de um dos lados não a tocou); no
    1º commit do repo, mudou se a pasta já estava nele."""
    if not parents:
        return bool(git("diff-tree", "--root", "--no-commit-id", "--name-only", "-r", commit, "--", study_dir)[1].strip())
    return all(git("diff", "--quiet", p, commit, "--", study_dir)[0] != 0 for p in parents)


CATRACA_WHY = []  # o porquê de a catraca não ter sido avaliada (vai junto do achado, nunca em silêncio)


def untouched_since_rule(item, study_dir):
    """True só quando a régua do item já está na história e a pasta do estudo não mudou desde ela. Três provas, todas
    têm de valer:
      · a árvore: nada não commitado na pasta;
      · a descendência: nenhum commit do arrival em diante (--ancestry-path) mudou a pasta. O commit da base que o PR
        ainda não tinha não conta;
      · o relógio: o último commit que MUDOU a pasta em TODA a história tem data de commit anterior à do arrival. Fecha
        o ramo lateral bifurcado antes da régua e mergeado depois (revisão de 2026-11-18, cenários S5 e S1): o commit
        dele não descende do arrival e o merge que o traz é idêntico ao pai lateral, então só a data o enxerga.
    Mudar é diferir de TODOS os pais. Medido no PR #339 da curadoria: o update nasce num commit sem os estudos e um merge
    junta a main; esse merge difere do pai do update em 989 arquivos dos estudos sem ter mexido em nenhum, e por isso a
    alternativa "o último commit da pasta é ancestral do arrival" foi descartada (ali o arrival não tem os estudos, e ela
    reprovaria todos). A régua fora da história, ou a história rasa, não tolera: cobra, e diz por quê.
    LIMITES DECLARADOS (2ª revisão, 2026-11-18): (1) a prova do relógio confia na data de commit, então um estudo
    novo criado num ramo bifurcado antes da régua com GIT_COMMITTER_DATE antedatado escapa POR DESENHO — a régua é
    conformidade, não fronteira (quem forja a data também pode editar o checador); (2) a mudança FEITA e datada antes
    da régua, num ramo mergeado depois, recebe aviso de propósito: quem a fez não conhecia a régua, e é o caso do #339."""
    del CATRACA_WHY[:]
    arrival = rule_arrival(item)
    if git("rev-parse", "--is-shallow-repository")[1].strip() == "true":
        CATRACA_WHY.append("história rasa, catraca não avaliada")
        return False
    if not arrival:
        return False
    if git("status", "--porcelain", "--", study_dir)[1].strip():
        return False
    rc_a, head_a = git("log", "-1", "--format=%H %ct %P", arrival)
    rc, out = git("log", "--ancestry-path", "--full-history", "--format=%H %ct %P", "%s..HEAD" % arrival, "--", study_dir)
    rc_h, hist = git("log", "--full-history", "--format=%H %ct %P", "--", study_dir)
    if rc != 0 or rc_a != 0 or rc_h != 0:
        return False
    when_arrival = int(head_a.split()[1])
    for line in [head_a.strip()] + out.splitlines():
        commit, _, *parents = line.split()
        if authored(commit, parents, study_dir):
            return False
    for line in hist.splitlines():  # do mais novo ao mais antigo: o 1º que mudou a pasta decide
        commit, ct, *parents = line.split()
        if authored(commit, parents, study_dir):
            return int(ct) < when_arrival
    return True


def ideas_check(add, meta, nodes, by_id):
    """item 9: a colheita de ideias. Forma, cobertura dos 3 tipos por objeto e valor da candidata; não a qualidade."""
    ideas = [n for n in nodes if "x_dissect_idea" in n]
    pieces = meta.get("x_dissect_pieces")
    piece_ids = [p for p in pieces if isinstance(p, str) and p in by_id] if isinstance(pieces, list) else []
    if not ideas:
        add(9, "sem-registro-de-ideias", "nenhum nó com x_dissect_idea: toda dissecação registra as funcionalidades, as estratégias e as decisões de desenho do objeto, com o comparativo ao Onion e a fonte, inclusive a que o eliminatório encerra (ele barra o uso do código, nunca a colheita)")
        return
    owners = {}  # objeto (None = o estudo inteiro; ou o id da peça) → tipos cobertos
    for n in ideas:
        nid, idea = n.get("id"), n.get("x_dissect_idea")
        if not isinstance(idea, dict):
            add(9, "ideia-mal-formada", "%s: x_dissect_idea tem de ser um mapa {kind, onion, why, source}" % nid)
            continue
        lab = n.get("label")
        if not (isinstance(lab, str) and lab.strip()):
            # o label é MUST do contrato do grafo, mas o radar só o mede no corpus inteiro; aqui o colhedor o vê na hora
            # (a curadoria completou 6 nós sem label à mão em 2026-11-24, no 2º lote fino)
            add(9, "ideia-sem-label", "%s: o nó da ideia exige label (a frase que diz a ideia); achado %r" % (nid, lab))
        kind = idea.get("kind")
        if kind not in IDEA_KINDS:
            add(9, "ideia-tipo-invalido", "%s: kind=%r; exigido %s" % (nid, kind, " | ".join(IDEA_KINDS)))
        onion, why = idea.get("onion"), idea.get("why")
        if onion not in IDEA_ONION or not (isinstance(why, str) and why.strip()):
            add(9, "ideia-sem-comparativo", "%s: o comparativo ao Onion exige onion: temos | nao-temos | diferente e why (o que a régua faz e por quê); achado onion=%r" % (nid, onion))
        src = idea.get("source")
        if not (isinstance(src, str) and IDEA_SOURCE.match(src.strip())):
            add(9, "ideia-sem-fonte", "%s: source=%r; exigido arquivo:linha (ex. core/decision.cue:14-17) ou a URL do doc" % (nid, src))
        dest = idea.get("destination")
        if dest == "nenhum":
            if not (isinstance(idea.get("destination_why"), str) and idea["destination_why"].strip()):
                add(9, "ideia-sem-destino", "%s: destination: nenhum exige destination_why (por que nenhum repo, nó ou issue consome a ideia)" % nid)
        elif not (isinstance(dest, str) and IDEA_DESTINATION.match(dest.strip())):
            add(9, "ideia-sem-destino", "%s: destination=%r; exigido o que consome a ideia (<repo>:<caminho>#<ID>, issue SAC-123 ou URL) ou nenhum + destination_why" % (nid, dest))
        if idea.get("candidate") is True:
            v = idea.get("value")
            if not (isinstance(v, int) and not isinstance(v, bool) and 1 <= v <= 5 and isinstance(idea.get("value_why"), str) and idea["value_why"].strip()):
                add(9, "ideia-candidata-sem-valor", "%s: ideia candidata exige value (inteiro 1 a 5) e value_why; achado value=%r" % (nid, v))
        owner = None
        if piece_ids:
            owner = idea.get("piece")
            if owner not in piece_ids:
                add(9, "ideia-sem-peca", "%s: com meta.x_dissect_pieces, a ideia declara piece: <id da peça>; achado %r" % (nid, owner))
                continue
        if kind in IDEA_KINDS:
            owners.setdefault(owner, set()).add(kind)
    for owner in (piece_ids or [None]):
        gap_host = by_id[owner] if owner else meta
        gap = gap_host.get("x_dissect_ideas_gap")
        gap = gap if isinstance(gap, dict) else {}
        got = owners.get(owner, set())
        where = "a peça %s" % owner if owner else "o objeto"
        if owner and not got:  # a lacuna declarada cobre um tipo, nunca o objeto inteiro: zero ideias reprova sempre
            add(9, "peca-sem-ideias", "%s não tem nenhuma ideia registrada: cada peça é um objeto, e o veredito dela (nem a lacuna declarada) não substitui a colheita" % where)
            continue
        missing = [k for k in IDEA_KINDS if k not in got and not (isinstance(gap.get(k), str) and gap[k].strip())]
        if missing:
            add(9, "ideias-tipo-descoberto", "%s sem ideia do(s) tipo(s) %s: registre, ou declare a lacuna com a razão em x_dissect_ideas_gap {%s: \"…\"}%s" % (where, missing, missing[0], " no nó da peça" if owner else " no meta"))


def verdict_of(n):
    """o veredito do nó: x_dissect_verdict, ou o apelido x_piece_verdict do 1º estudo com peças (2026-10-26)."""
    v = n.get("x_dissect_verdict")
    return v if v is not None else n.get("x_piece_verdict")


def judge_verdict(add, note, vn, verdict, expect, spec, fam, by_id, path):
    """os itens 2, 6 e 7 sobre UM veredito: o do estudo, ou o de cada peça declarada."""
    vid = vn.get("id")
    # o veredito mora no nó de decisão, e ele nasce open (o estudo não sela; ele registra o selo do destino)
    if vn.get("node_type") != "decision" or vid == "S_STAGE0":
        add(2, "veredito-fora-de-decisao", "x_dissect_verdict está em %s (node_type %s); exigido o nó D_ de decisão" % (vid, vn.get("node_type")))
    # o destino sela no repo DELE; o estudo só registra que selou: status done com x_dissect_sealed_by apontando o nó
    # do selo (<repo>:<caminho>#<ID>, ponteiro opaco: o checador não lê outro repo). Fechado sem ponteiro segue reprovado.
    sealed_by = vn.get("x_dissect_sealed_by")
    seal_ok = isinstance(sealed_by, str) and bool(SEALED_BY.match(sealed_by))
    if sealed_by is not None and not seal_ok:
        add(2, "selo-mal-formado", "%s: x_dissect_sealed_by=%r; exigido <repo>:<caminho>#<ID_DO_NO>" % (vid, sealed_by))
    if vn.get("status") != "open" and not (vn.get("status") == "done" and seal_ok):
        add(2, "veredito-selado", "o nó do veredito %s está %s; ele nasce open e só fecha com x_dissect_sealed_by apontando o selo do destino" % (vid, vn.get("status")))
    if spec is not None and verdict not in (spec.get("verdicts") or []):
        add(2, "veredito-fora-da-familia", "%s (%s) não está nos vereditos de %s: %s" % (verdict, vid, fam, spec.get("verdicts")))
    if verdict == "perseguir" and vn.get("x_dissect_pursue") not in PURSUE:
        add(2, "perseguir-sem-saida", "%s: x_dissect_pursue=%r; exigido estudo | projeto-novo" % (vid, vn.get("x_dissect_pursue")))
    if expect is not None and verdict != expect:
        add(2, "veredito-diverge-do-elenxo", "%s diz %s; o Elenxo sustentou %s (o escritor não troca o veredito)" % (vid, verdict, expect))

    # item 6 — negativo com superação; quando nenhuma, a busca saiu do repo
    if verdict in ("parquear", "rejeitar"):
        ov = vn.get("x_dissect_overcoming")
        if ov is None:
            add(6, "sem-x_dissect_overcoming", "%s: veredito %s sem x_dissect_overcoming (id de nó ou nenhuma)" % (vid, verdict))
        elif ov == "nenhuma":
            search = vn.get("x_dissect_overcoming_search")
            items = [s for s in search if isinstance(s, dict)] if isinstance(search, list) else []
            bad = [s for s in items if s.get("where") not in ("corpus", "web") or not (s.get("cmd") or s.get("source"))]
            if not items or bad:
                add(6, "busca-mal-formada", "%s: x_dissect_overcoming_search exige itens {where: corpus|web, cmd|source}" % vid)
            elif not any(s.get("where") == "web" for s in items):
                add(6, "busca-sem-web", "%s: superação nenhuma sem busca where: web (o 1º estudo do adotante não achou a alternativa por buscar só no repo)" % vid)
        else:
            target = by_id.get(ov)
            prov = (target or {}).get("provenance") if isinstance(target, dict) else None
            loc = prov.get("locality") if isinstance(prov, dict) else None
            if target is None:
                add(6, "superacao-id-invalido", "%s: x_dissect_overcoming=%r não é nó deste grafo" % (vid, ov))
            elif loc not in ("web", "repo"):
                add(6, "superacao-sem-locality", "%s: o nó %s não declara provenance.locality web|repo" % (vid, ov))

    # item 7 — o parque tem gatilho que lê o que persiste, e ele ainda não disparou
    if verdict == "parquear":
        # selado, o estudo já não "sustenta o parque ao selar": o disparo depois do selo é sinal para o destino
        # reabrir, e reprová-lo impediria o grafo de registrar a superação que o gatilho existe para enxergar.
        # Com peças, cada parque leva o prefixo da peça: o rdf-extra mostrou o parque de peça passando calado
        tag = lambda f: (lambda item, code, detail: f(item, code, "%s: %s" % (vid, detail)))
        trigger_check(tag(add), vn.get("x_dissect_trigger"), path, by_id,
                      fired=tag(note) if (vn.get("status") == "done" and seal_ok) else None)
        candidate_check(add, note, vn, path, by_id, sealed=(vn.get("status") == "done" and seal_ok))


def self_repo_names():
    """os nomes por que este repo se chama: o do remote origin e o da pasta raiz (o ponteiro <repo>: usa um deles)."""
    names = {os.path.basename(os.getcwd())}
    rc, url = git("remote", "get-url", "origin")
    if rc == 0 and url.strip():
        names.add(re.sub(r"\.git$", "", url.strip().rstrip("/").rsplit("/", 1)[-1].rsplit(":", 1)[-1]))
    return names


def candidate_check(add, note, vn, path, by_id, sealed):
    """item 10: a candidata que o parque nomeia como a que o superaria ainda existe e não foi rejeitada."""
    cand = vn.get("x_dissect_candidate")
    if cand is None:
        return
    vid = vn.get("id")
    m = CANDIDATE.match(cand) if isinstance(cand, str) else None
    # o caminho é relativo à raiz e fica nela: absoluto ou com ".." leria arquivo fora do repo que o ponteiro nomeia
    if m and (os.path.isabs(m.group(2)) or os.path.normpath(m.group(2)).startswith("..")):
        m = None
    if not m:
        add(10, "candidata-mal-formada", "%s: x_dissect_candidate=%r; exigido [<repo>:]<caminho>.kg.yaml#<ID> do veredito (ou da peça) da candidata" % (vid, cand))
        return
    repo, cpath, cid = m.groups()
    if repo and repo not in self_repo_names():
        note(10, "candidata-fora-do-repo", "%s: a candidata %s mora em outro repo; o checador não a lê, e o órfão ali não é medido" % (vid, cand))
        return
    if os.path.normpath(cpath) == os.path.normpath(path):
        target = by_id.get(cid)
    elif os.path.isfile(cpath):
        try:
            target = {n.get("id"): n for n in nodes_of(load(cpath))}.get(cid)
        except (OSError, ValueError, yaml.YAMLError) as exc:
            raise NotMeasured("a candidata %s não se lê: %s" % (cand, exc))
    else:
        target = None
    if target is None:
        add(10, "candidata-inexistente", "%s: x_dissect_candidate %s não é nó existente; o gatilho do parque espera por quem não existe" % (vid, cand))
        return
    rejected = str(verdict_of(target)) == "rejeitar" or target.get("status") in ("refuted", "superseded")
    if not rejected:
        return
    why = "%s: a candidata que superaria o parque (%s) foi rejeitada depois (veredito %s, status %s): o gatilho ficou órfão; nomeie outra candidata ou reabra o parque" % (vid, cand, verdict_of(target), target.get("status"))
    if sealed:
        note(10, "gatilho-orfao", why + " (parque selado: reabrir no destino)")
    else:
        add(10, "gatilho-orfao", why)


def plan_check(add, path, ref, crit, allow_uncommitted, stage):
    """item 5 pelo git: o plano commitado é o que o sha256 registra, ninguém o reescreveu, e veio antes do N0."""
    with open(ref, "rb") as fh:
        live = fh.read()
    r = subprocess.run([sys.executable, KG_CRITERION, "check", "--format", "json", path], capture_output=True, text=True)
    try:
        out = json.loads(r.stdout)
    except ValueError:
        raise NotMeasured("kg_criterion check não devolveu JSON (rc %s): %s" % (r.returncode, r.stderr.strip()[:200]))
    for f in out.get("findings") or []:
        if f.get("id") == "S_STAGE0":
            add(5, "stage0-" + str(f.get("code", "")).split(".")[-1], str(f.get("detail", ""))[:240])
    heads = set(STAGE0_HEADINGS.findall(live.decode("utf-8", "replace")))
    if len(heads) != 8:
        add(5, "stage0-sem-8-elementos", "%s tem os títulos ## 1. a ## 8. em %d de 8" % (ref, len(heads)))
    hist = history(ref)
    nodes_now = nodes_of(load(path))
    has_n0 = any(level_of(n) == 0 for n in nodes_now)
    if stage == "final" and not has_n0:
        add(5, "sem-n0", "estudo final sem nenhum nó x_dissect_level: 0: a escada não começou")
    if not hist:
        if not allow_uncommitted:
            add(5, "stage0-nao-commitado", "%s não tem commit: o plano tem de estar no git antes do N0" % ref)
        n0 = first_n0_commit(path)  # a flag perdoa o plano ainda não commitado, nunca um N0 que já entrou antes dele
        if n0:
            add(5, "stage0-depois-do-n0", "o N0 já está no commit %s e o plano ainda não tem commit" % n0[:12])
        return
    stage_commit, stage_path = hist[0]
    rc, blob = git("show", "%s:%s" % (stage_commit, stage_path))
    if lf_sha(blob.encode("utf-8")) != str(crit.get("sha256")):
        add(5, "stage0-sha-do-commit", "o sha256 registrado não é o do plano no commit %s (%s)" % (stage_commit[:12], stage_path))
    base = lf_sha(blob.encode("utf-8"))
    later = []
    for c, pth in hist[1:]:  # renome sem mudar o conteúdo não é reescrita; mudar o conteúdo é
        rc_c, b = git("show", "%s:%s" % (c, pth))
        if rc_c != 0 or lf_sha(b.encode("utf-8")) != base:
            later.append(c)
    if later:
        add(5, "stage0-reescrito", "o plano mudou em %d commit(s) depois de %s: emenda é versão nova do critério (amends), não reescrita" % (len(later), stage_commit[:12]))
    if git("status", "--porcelain", "--", ref)[1].strip():
        add(5, "stage0-editado", "%s mudou na árvore depois do commit %s" % (ref, stage_commit[:12]))
    n0 = first_n0_commit(path)
    if n0:
        if n0 == stage_commit:
            add(5, "stage0-mesmo-commit-do-n0", "o plano e o primeiro N0 entraram no mesmo commit %s: ancestral ESTRITO exigido" % n0[:12])
        elif subprocess.run(["git", "merge-base", "--is-ancestor", stage_commit, n0]).returncode != 0:
            add(5, "stage0-depois-do-n0", "o commit do plano %s não é ancestral do primeiro N0 %s" % (stage_commit[:12], n0[:12]))
    elif has_n0 and not allow_uncommitted:
        add(5, "n0-nao-commitado", "o grafo tem N0 na árvore e nenhum commit com ele: commite e rode de novo")


def trigger_check(add, trig, path, by_id, fired=None):
    args = trig.get("kg_query") if isinstance(trig, dict) else None
    mc = trig.get("min_count") if isinstance(trig, dict) else None
    if not (isinstance(args, list) and args and all(isinstance(a, str) for a in args)
            and isinstance(mc, int) and not isinstance(mc, bool) and mc >= 1):
        add(7, "gatilho-mal-formado", "x_dissect_trigger exige {kg_query: [flags…], min_count: inteiro ≥ 1}")
        return
    why = trigger_whitelist(args)
    if why:
        add(7, "gatilho-fora-da-lista-branca", why)
        return
    # a âncora do --around é um nó DESTE grafo, que existe; noutro grafo, o parque reabriria
    # por superação alheia, e um nó inexistente fazia o kg_query sair rc 2 (o checador lia "não mediu")
    if "--around" in args[0::2]:
        anchor = args[args[0::2].index("--around") * 2 + 1]
        apath, _, aid = anchor.rpartition("#")
        if (apath and os.path.normpath(apath) != os.path.normpath(path)) or aid not in by_id:
            add(7, "gatilho-ancora-fora-do-estudo", "--around %s: a âncora tem de ser um nó existente deste grafo (%s#<id>)" % (anchor, path))
            return
    # a seleção, sem o filtro de status, tem de casar ao menos um nó; senão o gatilho nunca dispararia
    sel = []
    for i in range(0, len(args), 2):
        if args[i] != "--status":
            sel += args[i:i + 2]
    if sel and not query_total(sel, allow_broken=True):
        add(7, "gatilho-selecao-vazia", "a seleção %s não casa nenhum nó do corpus: o gatilho nunca dispararia" % sel)
        return
    total = query_total(args)
    if total >= mc:
        if fired is not None:
            fired(7, "gatilho-disparou-depois-do-selo", "kg_query deu %d ≥ min_count %d: o parque selado tem o gatilho disparado; reabrir no destino" % (total, mc))
        else:
            add(7, "gatilho-ja-disparou", "kg_query deu %d ≥ min_count %d: o parque não se sustenta ao selar" % (total, mc))


def query_total(args, allow_broken=False):
    """o total da consulta. O kg_query lê os grafos RASTREADOS (git ls-files): o estudo tem de estar ao menos no índice
    (git add) para o gatilho ancorado nele casar; a doutrina manda commitar o grafo junto com o plano.
    Com allow_broken, entrada que o kg_query recusa (rc 2, BROKEN INPUT) conta como seleção vazia, não como 'não mediu'."""
    r = subprocess.run([sys.executable, KG_QUERY, "--root", ".", *args, "--format", "json"], capture_output=True, text=True)
    try:
        return int(json.loads(r.stdout).get("total"))
    except (ValueError, TypeError, AttributeError):
        if allow_broken and r.returncode == 2:
            return 0
        raise NotMeasured("kg_query rc %s sem total legível: %s" % (r.returncode, r.stderr.strip()[:200]))


def trigger_whitelist(args):
    if len(args) % 2:
        return "flags e valores em pares; achados %d itens" % len(args)
    persistent = False
    flags = args[0::2]
    for i in range(0, len(args), 2):
        flag, val = args[i], args[i + 1]
        if flag not in TRIGGER_FLAGS:
            return "flag %r fora da lista branca %s" % (flag, sorted(TRIGGER_FLAGS))
        if val.startswith("-"):
            return "valor %r de %s parece flag" % (val, flag)
        if flag == "--status":
            if val not in TRIGGER_PERSISTENT_STATUS:
                return "--status %s lê estado transitório; o gatilho lê o que persiste (%s)" % (val, ", ".join(sorted(TRIGGER_PERSISTENT_STATUS)))
            persistent = True
        # sem --around nenhuma aresta é percorrida, e o kg_query da kg-ssot 4.68.0 recusa o --edge-type (rc 2,
        # «--edge-type goes with --around, --chain or --edges»; antes ele o ignorava e o total não mudava)
        if flag == "--edge-type" and "--around" not in flags:
            return "--edge-type %s sem --around: nenhuma aresta é percorrida e o kg_query recusa (rc 2); use --around <id> --edge-type SUPERSEDES" % val
        # o kg_query 4.68 lê a minúscula e a lista com vírgula como o tipo; o gatilho fica na forma canônica,
        # um tipo por opção, em maiúsculas, para a lista branca julgar o que o kg_query vai percorrer
        if flag == "--edge-type" and val != val.upper() or flag == "--edge-type" and "," in val:
            return ("--edge-type %s: escreva um tipo por opção, em maiúsculas (%s); e no gatilho com --around só vale "
                    "SUPERSEDES" % (val, " ".join("--edge-type " + t.strip().upper() for t in val.split(",") if t.strip())
                                    or "--edge-type SUPERSEDES"))
        if flag == "--edge-type" and val == "SUPERSEDES":
            persistent = True
        # --depth e --direction são opções de percurso: sem --around o kg_query as ignora em silêncio (rc 0, o total
        # não muda), e o gatilho pareceria ler a vizinhança sem ler
        if flag in ("--depth", "--direction") and "--around" not in flags:
            return "%s sem --around: nenhuma aresta é percorrida e o kg_query ignora a opção; use --around <id>" % flag
        # com --around, o total só cresce pela superação se a vizinhança alcança quem supera
        # (profundidade ≥ 1, direção in ou both) e se nenhuma outra aresta conta (CONSTRAINS é a do refutador)
        if flag == "--edge-type" and "--around" in flags and val != "SUPERSEDES":
            return "--edge-type %s junto do --around conta o que não persiste; com --around, só SUPERSEDES" % val
        if flag == "--depth" and not (val.isdigit() and int(val) >= 1):
            return "--depth %s congela o total (a vizinhança não alcança quem supera); exigido inteiro ≥ 1" % val
        if flag == "--direction" and val not in ("in", "both"):
            return "--direction %s não vê quem supera a âncora (a aresta SUPERSEDES chega nela); exigido in ou both" % val
    if not persistent:
        return "o gatilho não lê o que persiste: exija --status superseded|done ou --around <id> --edge-type SUPERSEDES"
    return ""


def registry_check():
    """item 12: a família forjada depois do registro v1 traz a prova N2 do mecanismo, com a evidência e o selo por
    ponteiro e os limites declarados. Sem isso a família entrava por prosa, e o N2 dela era o que o texto dissesse."""
    findings = []

    def add(item, code, detail):
        findings.append((item, code, detail))
    registry_families()  # registro sem família viva: rc 3, como no estudo
    doc = load(REGISTRY)
    edges = [e for e in (doc.get("edges") or []) if isinstance(e, dict)]
    live = {m.get("id"): m.get("node_type") for m in (doc.get("nodes") or []) if isinstance(m, dict) and m.get("status") not in ("superseded", "refuted")}
    for n in doc.get("nodes") or []:
        if not isinstance(n, dict) or n.get("status") == "superseded":
            continue
        spec = n.get("x_dissect_family_spec")
        if not isinstance(spec, dict) or not isinstance(n.get("x_term"), dict):
            continue
        nid = n.get("id")
        if RATCHET_FAMILIES.get(nid) == str(n["x_term"].get("pref")) and "n2_ratchet" not in spec:
            add(12, "catraca-n2-ausente", "%s é família com catraca obrigatória (RATCHET_FAMILIES) e não declara n2_ratchet: sem ela o item 13 se desliga" % nid)
        if "n2_ratchet" in spec:  # a catraca do item 13: forma checável e a contestação do limiar no grafo
            if not ratchet_ok(spec["n2_ratchet"]):
                add(12, "catraca-n2-mal-formada", "%s: n2_ratchet exige {proto_min ≤ established_min_derived ≤ established_min, todos inteiros ≥ 1, classic_by_longevity: bool}; achado %r" % (nid, spec["n2_ratchet"]))
            if not any(e.get("edge_type") == "CONSTRAINS" and e.get("to") == nid and live.get(e.get("from")) in ("claim", "question") for e in edges):
                add(12, "catraca-sem-contestacao", "%s declara n2_ratchet sem aresta CONSTRAINS vinda de um claim ou question vivo do registro: a contestação do limiar fica registrada no grafo" % nid)
        if FAMILIES_V1.get(nid) == str(n["x_term"].get("pref")):
            continue
        proof = spec.get("n2_proof")
        if not isinstance(proof, dict):
            add(12, "familia-sem-prova-n2", "%s não declara x_dissect_family_spec.n2_proof {source, decision, mechanism, limits}: família nova só entra com o mecanismo do N2 provado" % nid)
            continue
        bad = [k for k in ("source", "decision") if not (isinstance(proof.get(k), str) and SEALED_BY.match(proof[k]))]
        if "decision" not in bad and not SEAL_NODE.search(proof["decision"]):
            bad.append("decision")
        if "source" not in bad and "decision" not in bad and proof["source"] == proof["decision"]:
            bad.append("source=decision")
        mech = proof.get("mechanism")
        if not (isinstance(mech, str) and mech.strip()):
            bad.append("mechanism")
        lim = proof.get("limits")
        if not (isinstance(lim, list) and all(isinstance(x, str) and x.strip() for x in lim)):
            bad.append("limits")
        if bad:
            add(12, "prova-n2-mal-formada", "%s: n2_proof com %s fora da forma (source e decision são <repo>:<caminho>#<ID> distintos, a decision num nó D_ ou Q_; mechanism é texto; limits é lista de textos, vazia vale)" % (nid, bad))
    return findings


def context():
    fams, legacy = registry_families()
    print("# famílias da dissecação (registro %s) · %d viva(s)" % (REGISTRY, len(fams)))
    print("família | vereditos | destino padrão | N2 prova")
    for pref, s in sorted(fams.items()):
        print("%s | %s | %s | %s" % (pref, " · ".join(s.get("verdicts") or []), s.get("default_destination") or "(Etapa 0)",
                                       str((s.get("levels") or {}).get("N2", ""))[:90]))
    rc, files = git("ls-files", "*.kg.yaml")
    rows = []
    for f in files.splitlines():
        if "/fixtures/" in f or f.startswith("vendor/") or f == REGISTRY:
            continue
        try:
            doc = load(f)
        except Exception:
            continue
        meta = doc.get("meta") or {}
        if not meta.get("x_dissect_tool"):
            continue
        # com peças, um veredito por peça (a+b+c); sem elas, o 1º, como sempre
        vs = [str(verdict_of(n)) for n in nodes_of(doc) if verdict_of(n) is not None]
        verdict = (" + ".join(vs) if meta.get("x_dissect_pieces") else vs[0]) if vs else "—"
        fam = meta.get("x_dissect_family")
        k3 = "anterior"
        if meta.get("x_study_destination") is not None:  # o marcador de estudo v4; família legada sem ele fica fora
            try:
                n = len(check(f, "final"))
                k3 = "ok" if n == 0 else "%d achado(s)" % n
            except Exception as exc:  # um grafo que o checador não lê não derruba a projeção inteira
                k3 = "não medido (%s)" % str(exc)[:60]
        idea_nodes = [n["x_dissect_idea"] for n in nodes_of(doc) if "x_dissect_idea" in n]
        routed = sum(1 for i in idea_nodes if isinstance(i, dict) and i.get("destination") not in (None, "nenhum"))
        ideas = "%d/%d" % (len(idea_nodes), routed)
        rows.append((f, meta.get("x_dissect_tool"), (legacy.get(fam, fam) if isinstance(fam, str) else fam) or "(sem família)", meta.get("x_study_destination") or "—", verdict, ideas, k3))
    print("\n# estudos de dissecação no corpus · %d" % len(rows))
    print("objeto | família | destino | veredito | ideias/com destino | forma | grafo")
    for f, tool, fam, dest, verdict, ideas, k3 in rows:
        print("%s | %s | %s | %s | %s | %s | %s" % (tool, fam, dest, verdict, ideas, k3, f))
    print("\n(o checador só julga estudo por família, o que declara x_study_destination: o anterior a 2026-10-24 fica fora por desenho, e o checador direto")
    print(" sobre ele lista o que falta para migrar. Presença, pertença e ordem no git, não qualidade.)")
    return 0


def main(argv):
    if not os.path.isfile(REGISTRY):
        print("dissect-object-check: registro %s ausente; rode na raiz do repo (rc 3)" % REGISTRY, file=sys.stderr)
        return 3
    if argv[:1] == ["--registry"]:
        try:
            findings = registry_check()
        except (NotMeasured, OSError, ValueError, yaml.YAMLError) as exc:
            print("dissect-object-check: não medi o registro: %s (rc 3)" % exc, file=sys.stderr)
            return 3
        for item, code, detail in findings:
            print("item %d %s: %s" % (item, code, detail))
        print("dissect-object-check: %s · registro · %d achado(s)" % (REGISTRY, len(findings)))
        return 1 if findings else 0
    if argv[:1] == ["--context"]:
        try:
            return context()
        except (NotMeasured, OSError, ValueError, yaml.YAMLError) as exc:
            print("dissect-object-check: não medi o contexto: %s (rc 3)" % exc, file=sys.stderr)
            return 3
    opts = {"stage": "final", "allow": False, "verdict": None, "level": None}
    rest = []
    i = 0
    try:
        while i < len(argv):
            a = argv[i]
            if a == "--stage":
                opts["stage"] = argv[i + 1]; i += 2
            elif a == "--allow-uncommitted":
                opts["allow"] = True; i += 1
            elif a == "--expect-verdict":
                opts["verdict"] = argv[i + 1]; i += 2
            elif a == "--max-level":
                opts["level"] = int(argv[i + 1]); i += 2
            else:
                rest.append(a); i += 1
    except (IndexError, ValueError):
        rest = []
    if opts["stage"] not in ("plan", "final") or len(rest) != 1:
        print("uso: dissect-object-check.py <grafo> [--stage plan|final] [--allow-uncommitted] [--expect-verdict V] [--max-level N] | --context | --registry", file=sys.stderr)
        return 3
    path = os.path.relpath(os.path.abspath(rest[0]))
    try:
        findings = check(path, opts["stage"], opts["allow"], opts["verdict"], opts["level"])
    except NotMeasured as exc:
        print("dissect-object-check: não medi: %s (rc 3)" % exc, file=sys.stderr)
        return 3
    except Exception as exc:  # grafo ilegível não é aprovação
        print("dissect-object-check: %s ilegível: %s (rc 3)" % (rest[0], exc), file=sys.stderr)
        return 3
    for item, code, detail in findings:
        print("item %d %s: %s" % (item, code, detail))
    for item, code, detail in NOTICES:
        print("aviso item %d %s: %s" % (item, code, detail))
    print("dissect-object-check: %s · stage %s · %d achado(s)" % (path, opts["stage"], len(findings)))
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
