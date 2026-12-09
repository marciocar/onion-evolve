#!/usr/bin/env python3
"""Bancada do checador de forma da dissecação de qualquer objeto (dissect-object-check.py).

Roda pela família run_dissect_object_selftests do lint-selftest.sh. Exercita o checador COMO A SESSÃO O INVOCA: pelo
wrapper .sh, num repo git temporário com o registro, o vendor do kg-ssot e commits de verdade (o item 5 lê o git log).
Três partes:
  1. COBERTURA: todo código que o checador emite (lido do fonte, nunca de uma lista paralela) tem ao menos um caso;
     código sem caso reprova a bancada. Foi o que a 1ª versão do protótipo não tinha: 5 checagens desligadas e a
     bancada verde.
  2. CASOS: cada caso ruim nasce de UMA mutação do grafo bom (ou da ordem dos commits) e exige o código dele; as
     variantes legítimas (plano movido de nome, stage plan antes do commit, família pelo apelido legado) exigem rc 0.
  3. MUTANTE POR CÓDIGO: uma cópia do checador com AQUELE código calado; o caso dele tem de deixar de acusá-lo. Com
     a cobertura do passo 1, desligar qualquer checagem derruba algum caso.
Origem: a bancada do protótipo de um adotante de curadoria (69 casos e 2 de rc 3 medidos; a proposta dizia 60), absorvida em 2026-10-24.
Saída: uma linha `ok   …` por caso verde e, no fim, `FALHA (n):` com uma linha `- …` por caso vermelho; rc 0 ou 1.
"""
import concurrent.futures
import copy
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

import yaml

# a raiz é a do checkout DESTE arquivo, nunca a do cwd: rodada de outro checkout, a bancada media o checador de lá
# (refutador isolado do SAC-1028, 3ª passada)
# O AMBIENTE DO GIT SAI DO PROCESSO INTEIRO, antes de qualquer git: um hook de worktree vinculada exporta GIT_DIR (e
# GIT_INDEX_FILE), e com ele herdado o sh() dos fixtures escrevia commits, config e ramos no repo do hook (refutador
# isolado do SAC-1028, 5ª passada, medido num repo vítima: 1 → 601 commits). O conjunto é o do unset do lint-selftest.sh
# mais GIT_COMMON_DIR e GIT_PREFIX.
for _var in ("GIT_DIR", "GIT_INDEX_FILE", "GIT_WORK_TREE", "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES",
             "GIT_COMMON_DIR", "GIT_PREFIX", "GIT_CONFIG", "GIT_CONFIG_PARAMETERS", "GIT_CONFIG_COUNT"):
    os.environ.pop(_var, None)
for _var in [k for k in os.environ if k.startswith(("GIT_CONFIG_KEY_", "GIT_CONFIG_VALUE_"))]:
    os.environ.pop(_var, None)
# a config do git é só a local dos fixtures (o setup() grava user.email e user.name nela): sem a global e a do sistema,
# um core.hooksPath ou init.templateDir de quem roda não executa hook alheio em cada fixture (6ª passada isolada:
# um «git -c core.hooksPath=…» externo chegava pelo GIT_CONFIG_PARAMETERS e rodava 792 vezes)
os.environ["GIT_CONFIG_GLOBAL"] = os.devnull
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"
# a raiz é a do checkout do alvo (realpath: pelo symlink também); raiz não resolvida é erro nomeado, nunca caminho
# relativo ao cwd. A mensagem começa com FALHA, que é o trecho que o lint-selftest.sh mostra.
_HERE = os.path.dirname(os.path.realpath(__file__))
try:
    SRC = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, cwd=_HERE).stdout.strip()
except OSError as e:
    SRC, _why = "", "git indisponível: %s" % e
else:
    _why = "o git rev-parse falhou"
if not SRC:
    sys.exit("FALHA: dissect-object-bench: a raiz do checkout não se resolve a partir de %s (%s)" % (_HERE, _why))
CHECK_PY = ".claude/validation/dissect-object-check.py"
CHECK_SH = ".claude/validation/dissect-object-check.sh"
REGISTRY = ".claude/validation/dissect-families.kg.yaml"
RESOLVER = ".claude/utils/kg/kgssot_tools.py"
STUDY = "docs/evolution/dissect/fixture-app-2026-10"
GRAPH = STUDY + "/fixture-app-2026-10.kg.yaml"
STAGE0 = STUDY + "/STAGE0.md"
STAGE0_TEXT = "# Etapa 0 — fixture\n\n" + "".join("## %d. elemento %d\n\ntexto.\n\n" % (i, i) for i in range(1, 9))
SYNTHESIS = STUDY + "/SYNTHESIS.md"
SYNTHESIS_TEXT = {
    "ok": "---\nkg: %s\n---\n\n# Síntese da fixture\n\ntexto.\n" % GRAPH,
    "synth-link": "# Síntese da fixture\n\nO grafo: [fixture-app](fixture-app-2026-10.kg.yaml#D_FIXTURE).\n",
    "synth-same-name": "---\nkg: docs/evolution/dissect/outra-2026-10/fixture-app-2026-10.kg.yaml\n---\n\n# Síntese com o ponteiro velho\n\n[g](../outra-2026-10/fixture-app-2026-10.kg.yaml).\n",
    "synth-unlinked": "---\nkg: docs/evolution/dissect/outro-2026-10/outro-2026-10.kg.yaml\n---\n\n# Síntese solta\n\ntexto sem o grafo.\n",
}
DYNAMIC = "stage0-criterion-digest"  # o código que vem do kg_criterion (add(5, "stage0-" + …))
# a catraca do item 11: cada caso tem, além do mutante do código, o mutante que tira UMA condição da tolerância, e o
# desfecho do caso tem de mudar contra ele (sem isso, a catraca podia sumir ou valer para todos com a bancada verde)
SYNTH_LEGACY = "estudo anterior à régua, não tocado pelo update, sem síntese: avisa, rc 0"
SYNTH_TOUCHED = "o mesmo estudo tocado depois da régua: reprova inteiro"
SYNTH_AFTER_CUT = "estudo não tocado com Etapa 0 depois do corte: reprova"
SYNTH_MERGE = "update num commit sem estudos + merge da main (o #339): avisa"
SYNTH_DIRTY = "estudo anterior à régua com edição não commitada: reprova"
SYNTH_SIDE = "ramo bifurcado antes da régua muda o estudo e é mergeado (S5): reprova"
SYNTH_FORGED = "estudo novo antedatado num ramo antes da régua, mergeado (S1): reprova"
CATRACA_MUTANTS = {
    SYNTH_DIRTY: ('git("status", "--porcelain", "--", study_dir)[1].strip()', "False", "aprova"),
    SYNTH_SIDE: ("return int(ct) < when_arrival", "return True", "aprova"),
    SYNTH_FORGED: ("return int(ct) < when_arrival", "return True", "aprova"),
    SYNTH_MERGE: ("return all(git(\"diff\", \"--quiet\", p, commit", "return any(git(\"diff\", \"--quiet\", p, commit", "reprova"),
    # (trecho do checador, troca, o que o mutante tem de produzir para o caso discriminar)
    SYNTH_LEGACY: ("synth_legacy = registered_before(", "synth_legacy = False and registered_before(", "reprova"),
    SYNTH_TOUCHED: ("and untouched_since_rule(11, study_dir)", "and True", "aprova"),
    SYNTH_AFTER_CUT: ('registered_before(by_id.get("S_STAGE0"), SYNTHESIS_SINCE) and ', "", "aprova"),
}


CLOCK = {}  # repo → minutos já usados: cada commit ganha a sua data, em ordem (a catraca do item 11 compara datas de commit)


def sh(cwd, *cmd):
    env = None
    if list(cmd[:2]) in (["git", "commit"], ["git", "merge"]):
        CLOCK[cwd] = CLOCK.get(cwd, 0) + 1
        stamp = "2026-11-10T00:%02d:00+00:00" % CLOCK[cwd]
        env = dict(os.environ, GIT_COMMITTER_DATE=stamp, GIT_AUTHOR_DATE=stamp)
    return subprocess.run(list(cmd), cwd=cwd, capture_output=True, text=True, env=env)


def good_graph(sha):
    return {
        "meta": {"id": "fixture-app-2026-10", "schema_version": "1", "baseline": "2026-10-23", "review_after": "2027-01-21",
                 "x_dissect_tool": "fixture-app", "x_dissect_family": "app", "x_study_destination": "core",
                 "x_who_pays": "ninguém paga hoje; não abre via de bilhetagem", "x_unverified": ["uso em produção"]},
        "external_edges": [{"from": "D_FIXTURE", "to": REGISTRY + "#T_FAMILY_APP", "edge_type": "TRACES_TO"}],
        "nodes": [
            {"id": "S_STAGE0", "node_type": "claim", "plane": "DEV", "status": "open", "impact": 3, "confidence": 0.5,
             "label": "Etapa 0 pré-registrada.", "trace": STAGE0,
             "x_criterion": {"id": "FIXTURE_STAGE0", "version": 1, "registered_at": "2026-11-07T00:00:00+00:00", "sha256": sha, "ref": STAGE0}},
            {"id": "E_N0", "node_type": "evidence", "plane": "DEV", "status": "open", "impact": 2, "confidence": 0.5, "label": "N0.", "x_dissect_level": 0},
            {"id": "E_N2", "node_type": "evidence", "plane": "DEV", "status": "open", "impact": 2, "confidence": 0.5, "label": "N2.",
             "x_dissect_level": 2, "x_dissect_n2_evidence": "artefato-aberto"},
            {"id": "E_PERSIST", "node_type": "evidence", "plane": "DEV", "status": "open", "impact": 1, "confidence": 0.5, "label": "o que o gatilho conta."},
            {"id": "E_OVER", "node_type": "evidence", "plane": "DEV", "status": "open", "impact": 1, "confidence": 0.5, "label": "superação."},
            *ideas_for(None),
            {"id": "D_FIXTURE", "node_type": "decision", "plane": "DEV", "status": "open", "impact": 3, "confidence": 0.5, "label": "parquear.",
             "trace": STAGE0, "x_dissect_level": 3, "x_dissect_verdict": "parquear", "x_dissect_overcoming": "nenhuma",
             "x_dissect_overcoming_search": [{"where": "corpus", "cmd": "kg_query --text fixture"}, {"where": "web", "source": "https://example.org/busca"}],
             "x_dissect_trigger": {"kg_query": ["--file", "fixture-app", "--status", "superseded"], "min_count": 1}},
        ],
        "edges": [{"from": "E_N0", "to": "D_FIXTURE", "edge_type": "SUPPORTS"}],
    }


IDEA_KINDS = ("funcionalidade", "estrategia", "decisao-de-desenho")


def ideas_for(piece):
    """o registro de ideias do objeto (item 9): uma por tipo, cada uma com o comparativo e a fonte; a 1ª é candidata."""
    out = []
    for i, kind in enumerate(IDEA_KINDS):
        idea = {"kind": kind, "onion": ("nao-temos", "temos", "diferente")[i], "why": "o Onion faz assim, e por quê.",
                "source": ("src/cli.py:42", "https://example.org/doc", "repo@abc1234:core/x.cue:14-17")[i],
                "destination": ("onion-evolve:docs/onion/graph/sinais-de-campo-2026-09.kg.yaml#D_IDEIA", "SAC-123", "nenhum")[i]}
        if i == 2:
            idea["destination_why"] = "o Onion já faz assim; a ideia confirma o desenho e ninguém precisa consumi-la."
        if i == 0:
            idea.update(candidate=True, value=3, value_why="cobre um buraco medido.")
        if piece:
            idea["piece"] = piece
        out.append({"id": "I_%s_%d" % (piece or "OBJ", i), "node_type": "claim", "plane": "DEV", "status": "open", "impact": 1,
                    "confidence": 0.5, "label": "ideia %s." % kind, "x_dissect_idea": idea})
    return out


def idea(g, i=0):
    return [n for n in g["nodes"] if "x_dissect_idea" in n][i]["x_dissect_idea"]


def drop_ideas(g, piece="*"):
    g["nodes"] = [n for n in g["nodes"] if not ("x_dissect_idea" in n and (piece == "*" or n["x_dissect_idea"].get("piece") == piece))]


def eliminated(g):
    """a dissecação que o eliminatório encerra no N0 (o caso do quicue-kg, E1: arquivado): ferramenta, rejeitar no nível 0,
    sem N2; o registro de ideias segue obrigatório, porque o eliminatório barra o uso do código, não a colheita."""
    g["meta"]["x_dissect_family"] = "ferramenta"
    g["external_edges"][0]["to"] = REGISTRY + "#T_FAMILY_FERRAMENTA"
    g["nodes"] = [n for n in g["nodes"] if n["id"] != "E_N2"]
    d = D(g)
    d.update(x_dissect_level=0, x_dissect_verdict="rejeitar", x_dissect_criterion="gh api repos/x/y --jq .archived")
    d.pop("x_dissect_trigger")


def node(g, nid):
    return next(n for n in g["nodes"] if n["id"] == nid)


def D(g):
    return node(g, "D_FIXTURE")


def no_art(g):
    del node(g, "E_N2")["x_dissect_n2_evidence"]


def flatten_to_1(g):
    for n in g["nodes"]:
        if isinstance(n.get("x_dissect_level"), int) and n["x_dissect_level"] >= 2:
            n["x_dissect_level"] = 1


def uso_observado(trace):
    def m(g):
        node(g, "E_N2")["x_dissect_n2_evidence"] = "uso-observado"
        node(g, "E_N2")["trace"] = trace
    return m


def seq(*fs):
    def m(g):
        for f in fs:
            f(g)
    return m


PIECES = ["D_FIXTURE", "D_PIECE_B", "D_PIECE_C"]


def pieces(g):
    """o objeto em 3 peças, na forma do 1º estudo que as pediu (2026-10-26): a 1ª costura, as outras duas parqueiam,
    cada uma com a sua superação e o seu gatilho. O gatilho da C lê só o E_PERSIST, para o caso do risco medido:
    o veredito da 1ª peça é positivo e o parque de outra peça já disparou."""
    g["meta"]["x_dissect_pieces"] = list(PIECES)
    d = D(g)
    d["x_dissect_verdict"] = "costurar"
    for k in ("x_dissect_overcoming", "x_dissect_overcoming_search", "x_dissect_trigger"):
        d.pop(k)
    park = lambda nid, trig: {"id": nid, "node_type": "decision", "plane": "DEV", "status": "open", "impact": 3, "confidence": 0.5,
                              "label": "parquear a peça.", "trace": STAGE0, "x_dissect_level": 3, "x_dissect_verdict": "parquear",
                              "x_dissect_overcoming": "nenhuma",
                              "x_dissect_overcoming_search": [{"where": "corpus", "cmd": "kg_query --text peca"}, {"where": "web", "source": "https://example.org/peca"}],
                              "x_dissect_trigger": {"kg_query": trig, "min_count": 1}}
    g["nodes"] += [park("D_PIECE_B", ["--id", "E_OVER", "--status", "superseded"]),
                   park("D_PIECE_C", ["--id", "E_PERSIST", "--status", "superseded"])]
    # cada peça é um objeto e tem as SUAS ideias (item 9): as do objeto passam à 1ª peça, e as outras ganham as delas
    for n in g["nodes"]:
        if "x_dissect_idea" in n:
            n["x_dissect_idea"]["piece"] = "D_FIXTURE"
    g["nodes"] += ideas_for("D_PIECE_B") + ideas_for("D_PIECE_C")


def piece_alias(g):
    """a forma literal do 1º estudo: o veredito da peça em x_piece_verdict (a 1ª com os dois campos iguais)."""
    node(g, "D_FIXTURE")["x_piece_verdict"] = "costurar"
    for nid in PIECES[1:]:
        node(g, nid)["x_piece_verdict"] = node(g, nid).pop("x_dissect_verdict")


SEAL = "onion-evolve:docs/onion/graph/sinais-de-campo-2026-09.kg.yaml#D_FIXTURE_SELADO"


# (nome, código esperado ou None para rc 0, mutação do grafo, ordem dos commits, args extras)
CASES = [
    ("grafo bom", None, None, "ok", []),
    ("stage plan antes do commit, com --allow-uncommitted", None, lambda g: g.update(nodes=[node(g, "S_STAGE0")]), "plan-uncommitted", ["--stage", "plan", "--allow-uncommitted"]),
    ("plano movido de nome antes do N0 (variante legítima)", None, None, "moved", []),
    ("caminho absoluto do grafo", None, None, "ok", ["@abs"]),
    ("expect-verdict e max-level que batem", None, None, "ok", ["--expect-verdict", "parquear", "--max-level", "3"]),
    ("família pelo apelido legado C, lido do registro (variante legítima)", None, lambda g: (g["meta"].update(x_dissect_family="C"), g["external_edges"][0].update(to=REGISTRY + "#T_FAMILY_ATOR")), "ok", []),
    # item 1
    ("sem x_dissect_tool", "sem-x_dissect_tool", lambda g: g["meta"].pop("x_dissect_tool"), "ok", []),
    ("família fora do registro", "familia-fora-do-registro", lambda g: g["meta"].update(x_dissect_family="brinquedo"), "ok", []),
    ("família proposta (válvula fechada sem PR do registro)", "familia-fora-do-registro", lambda g: g["meta"].update(x_dissect_family="proposta"), "ok", []),
    ("sem aresta para o registro", "aresta-familia-ausente", lambda g: g.update(external_edges=[]), "ok", []),
    ("aresta para outra família", "aresta-familia-discorda", lambda g: g["external_edges"][0].update(to=REGISTRY + "#T_FAMILY_ATOR"), "ok", []),
    # item 2
    ("veredito no S_STAGE0", "veredito-fora-de-decisao", lambda g: (node(g, "S_STAGE0").update(x_dissect_verdict="parquear", x_dissect_overcoming="nenhuma", x_dissect_overcoming_search=D(g)["x_dissect_overcoming_search"], x_dissect_trigger=D(g)["x_dissect_trigger"]), D(g).pop("x_dissect_verdict")), "ok", []),
    ("veredito selado no próprio estudo", "veredito-selado", lambda g: D(g).update(status="done"), "ok", []),
    ("veredito fechado com o selo do destino (variante legítima)", None, lambda g: D(g).update(status="done", x_dissect_sealed_by="onion-evolve:docs/onion/graph/sinais-de-campo-2026-09.kg.yaml#D_FIXTURE_SELADO"), "ok", []),
    ("selo do destino mal formado", "selo-mal-formado", lambda g: D(g).update(status="done", x_dissect_sealed_by="o core selou"), "ok", []),
    ("selo válido com o veredito refutado (só done fecha)", "veredito-selado", lambda g: D(g).update(status="refuted", x_dissect_sealed_by="onion-evolve:docs/onion/graph/sinais-de-campo-2026-09.kg.yaml#D_FIXTURE_SELADO"), "ok", []),
    ("sem veredito", "veredito-ausente", lambda g: D(g).pop("x_dissect_verdict"), "ok", []),
    ("estudo sem veredito (variante legítima do modo estudo)", None, lambda g: (g["meta"].update(x_dissect_mode="study"), D(g).pop("x_dissect_verdict")), "ok", []),
    ("estudo com veredito", "estudo-com-veredito", lambda g: g["meta"].update(x_dissect_mode="study"), "ok", []),
    ("dois vereditos", "veredito-duplicado", lambda g: node(g, "E_OVER").update(x_dissect_verdict="parquear"), "ok", []),
    ("veredito fora da família", "veredito-fora-da-familia", lambda g: D(g).update(x_dissect_verdict="perseguir"), "ok", []),
    ("perseguir sem saída", "perseguir-sem-saida", lambda g: (g["meta"].update(x_dissect_family="ideia"), g["external_edges"][0].update(to=REGISTRY + "#T_FAMILY_IDEIA"), D(g).update(x_dissect_verdict="perseguir")), "ok", []),
    ("escritor trocou o veredito do Elenxo", "veredito-diverge-do-elenxo", None, "ok", ["--expect-verdict", "rejeitar"]),
    ("grafo acima do nível que o Elenxo sustentou", "nivel-acima-do-sustentado", None, "ok", ["--max-level", "2"]),
    # itens 3 e 4
    ("destino fora do enum", "destino-fora-do-enum", lambda g: g["meta"].update(x_study_destination="algum-lugar"), "ok", []),
    ("sem x_who_pays", "sem-x_who_pays", lambda g: g["meta"].pop("x_who_pays"), "ok", []),
    ("sem x_unverified", "sem-x_unverified", lambda g: g["meta"].pop("x_unverified"), "ok", []),
    # item 5
    ("nível em string", "nivel-invalido", lambda g: node(g, "E_N0").update(x_dissect_level="0"), "ok", []),
    ("nível N2 em texto", "nivel-invalido", lambda g: node(g, "E_N2").update(x_dissect_level="N2"), "ok", []),
    ("nível 5", "nivel-invalido", lambda g: node(g, "E_N2").update(x_dissect_level=5), "ok", []),
    ("sem S_STAGE0", "sem-S_STAGE0", lambda g: g.update(nodes=[n for n in g["nodes"] if n["id"] != "S_STAGE0"]), "ok", []),
    ("ref do plano fora do estudo", "stage0-ref-fora-do-estudo", lambda g: node(g, "S_STAGE0")["x_criterion"].update(ref=REGISTRY), "ok", []),
    ("ref do plano ausente", "stage0-ref-ausente", None, "deleted", []),
    ("ref para outro arquivo da pasta do estudo", "stage0-ref-fora-do-estudo", lambda g: node(g, "S_STAGE0")["x_criterion"].update(ref=STUDY + "/README.md"), "ok", []),
    ("plano fora do git e N0 commitado, com a flag", "stage0-depois-do-n0", None, "n0-before-uncommitted-plan", ["--allow-uncommitted"]),
    ("plano sem os 8 elementos", "stage0-sem-8-elementos", None, "short", []),
    ("estudo final sem N0", "sem-n0", lambda g: node(g, "E_N0").pop("x_dissect_level"), "ok", []),
    ("plano não commitado", "stage0-nao-commitado", lambda g: g.update(nodes=[node(g, "S_STAGE0")]), "plan-uncommitted", ["--stage", "plan"]),
    ("sha256 registrado não é o do commit", "stage0-sha-do-commit", lambda g: node(g, "S_STAGE0")["x_criterion"].update(sha256="0" * 64), "ok", []),
    ("plano editado na árvore", "stage0-editado", None, "edited", []),
    ("plano editado muda o sha256 (kg_criterion)", DYNAMIC, None, "edited", []),
    ("plano reescrito e commitado depois do N0", "stage0-reescrito", None, "rewritten", []),
    ("plano apagado e recriado depois do N0", "stage0-reescrito", None, "recreated", []),
    ("plano no mesmo commit do N0", "stage0-mesmo-commit-do-n0", None, "same", []),
    ("plano depois do N0", "stage0-depois-do-n0", None, "after", []),
    ("N0 sob outro nome antes do plano, depois git mv", "stage0-depois-do-n0", None, "renamed-after", []),
    ("N0 em string commitado antes do plano", "stage0-depois-do-n0", lambda g: node(g, "E_N0").update(x_dissect_level="0"), "after", []),
    ("N0 só na árvore", "n0-nao-commitado", None, "n0-uncommitted", []),
    ("N0 no índice, sem commit, com a flag: o caminho de quem confere antes de commitar", None, None, "n0-staged", ["--allow-uncommitted"]),
    # item 6
    ("parquear sem x_dissect_overcoming", "sem-x_dissect_overcoming", lambda g: D(g).pop("x_dissect_overcoming"), "ok", []),
    ("busca mal formada", "busca-mal-formada", lambda g: D(g).update(x_dissect_overcoming_search=[{"where": "lua"}]), "ok", []),
    ("superação nenhuma sem web", "busca-sem-web", lambda g: D(g).update(x_dissect_overcoming_search=[{"where": "corpus", "cmd": "kg_query --text x"}]), "ok", []),
    ("superação aponta id inexistente", "superacao-id-invalido", lambda g: D(g).update(x_dissect_overcoming="E_NAO_EXISTE"), "ok", []),
    ("superação sem locality", "superacao-sem-locality", lambda g: D(g).update(x_dissect_overcoming="E_OVER"), "ok", []),
    # item 7
    ("gatilho mal formado", "gatilho-mal-formado", lambda g: D(g).update(x_dissect_trigger={"kg_query": "--status superseded"}), "ok", []),
    ("gatilho com flag fora da lista", "gatilho-fora-da-lista-branca", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--verified-before", "2026-10-01", "--status", "superseded"]), "ok", []),
    ("gatilho lendo drifted", "gatilho-fora-da-lista-branca", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--file", "fixture-app", "--status", "drifted"]), "ok", []),
    ("gatilho sem ler o que persiste", "gatilho-fora-da-lista-branca", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--file", "fixture-app"]), "ok", []),
    ("gatilho com --id inexistente", "gatilho-selecao-vazia", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--id", "NAO_EXISTE", "--status", "superseded"]), "ok", []),
    ("gatilho com --id-prefix que nada casa", "gatilho-selecao-vazia", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--id-prefix", "ZZZ_NUNCA_", "--status", "superseded"]), "ok", []),
    ("gatilho com --edge-type SUPERSEDES sem --around", "gatilho-fora-da-lista-branca", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--file", "fixture-app", "--edge-type", "SUPERSEDES"]), "ok", []),
    ("gatilho com --status superseded e --edge-type sem --around", "gatilho-fora-da-lista-branca", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--file", "fixture-app", "--status", "superseded", "--edge-type", "SUPERSEDES"]), "ok", []),
    ("gatilho --around com --edge-type em minúscula", "gatilho-fora-da-lista-branca", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--around", "E_N0", "--edge-type", "supersedes"]), "ok", []),
    ("gatilho --around com --edge-type em lista com vírgula", "gatilho-fora-da-lista-branca", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--around", "E_N0", "--edge-type", "SUPERSEDES,SUPERSEDES"]), "ok", []),
    ("gatilho com --depth sem --around", "gatilho-fora-da-lista-branca", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--file", "fixture-app", "--status", "superseded", "--depth", "2"]), "ok", []),
    ("gatilho com --direction sem --around", "gatilho-fora-da-lista-branca", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--file", "fixture-app", "--status", "superseded", "--direction", "in"]), "ok", []),
    ("gatilho com --edge-type CONSTRAINS", "gatilho-fora-da-lista-branca", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--around", "E_N0", "--edge-type", "CONSTRAINS"]), "ok", []),
    ("gatilho --around com --depth 0", "gatilho-fora-da-lista-branca", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--around", GRAPH + "#E_N0", "--edge-type", "SUPERSEDES", "--depth", "0"]), "ok", []),
    ("gatilho --around com --direction out", "gatilho-fora-da-lista-branca", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--around", GRAPH + "#E_N0", "--edge-type", "SUPERSEDES", "--direction", "out"]), "ok", []),
    ("gatilho --around com SUPERSEDES e CONSTRAINS", "gatilho-fora-da-lista-branca", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--around", GRAPH + "#E_N0", "--edge-type", "SUPERSEDES", "--edge-type", "CONSTRAINS"]), "ok", []),
    ("gatilho ancorado noutro grafo", "gatilho-ancora-fora-do-estudo", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--around", REGISTRY + "#T_FAMILY_APP", "--edge-type", "SUPERSEDES"]), "ok", []),
    ("gatilho ancorado em nó inexistente", "gatilho-ancora-fora-do-estudo", lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--around", GRAPH + "#E_NAO_EXISTE", "--edge-type", "SUPERSEDES"]), "ok", []),
    ("gatilho --around com caminho, depth 2 e direção in (variante legítima)", None, lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--around", GRAPH + "#E_N0", "--edge-type", "SUPERSEDES", "--depth", "2", "--direction", "in"], min_count=50), "ok", []),
    ("gatilho --around com SUPERSEDES (variante legítima)", None, lambda g: D(g)["x_dissect_trigger"].update(kg_query=["--around", "E_N0", "--edge-type", "SUPERSEDES"], min_count=50), "ok", []),
    ("gatilho já disparado", "gatilho-ja-disparou", lambda g: node(g, "E_PERSIST").update(status="superseded"), "ok", []),
    ("gatilho disparado num parque já selado", "gatilho-ja-disparou", lambda g: (node(g, "E_PERSIST").update(status="superseded"), D(g).update(status="done", x_dissect_sealed_by="o core selou")), "ok", []),
    ("gatilho disparado depois do selo válido (avisa, rc 0)", "aviso:gatilho-disparou-depois-do-selo", lambda g: (node(g, "E_PERSIST").update(status="superseded"), D(g).update(status="done", x_dissect_sealed_by="onion-evolve:docs/onion/graph/sinais-de-campo-2026-09.kg.yaml#D_FIXTURE_SELADO")), "ok", []),
    # item 8
    ("uso observado com trace fora do estudo", "uso-observado-sem-protocolo", uso_observado(CHECK_SH), "ok", []),
    ("uso observado com PROTOCOL.md não rastreado", "uso-observado-sem-protocolo", uso_observado(STUDY + "/PROTOCOL.md"), "protocol-untracked", []),
    ("uso observado com PROTOCOL.md rastreado (variante legítima)", None, uso_observado(STUDY + "/PROTOCOL.md"), "protocol-tracked", []),
    ("app N2 sem artefato acima do nível 1", "app-acima-do-nivel-1", no_art, "ok", []),
    ("app N2 sem artefato com veredito rejeitar", "app-sem-artefato-veredito", seq(no_art, flatten_to_1, lambda g: D(g).update(x_dissect_verdict="rejeitar")), "ok", []),
    # peças: um veredito por peça declarada, e os itens 2, 6, 7 e 8 em cada uma
    ("três peças com vereditos diferentes (variante legítima)", None, pieces, "ok", []),
    ("três peças pelo apelido x_piece_verdict (variante legítima)", None, seq(pieces, piece_alias), "ok", []),
    ("peças pelo apelido sem declarar as peças", "veredito-duplicado", seq(pieces, piece_alias, lambda g: g["meta"].pop("x_dissect_pieces")), "ok", []),
    ("peça parquear com gatilho disparado e a 1ª peça costurar", "gatilho-ja-disparou", seq(pieces, lambda g: node(g, "E_PERSIST").update(status="superseded")), "ok", []),
    ("o mesmo risco pelo apelido x_piece_verdict", "gatilho-ja-disparou", seq(pieces, piece_alias, lambda g: node(g, "E_PERSIST").update(status="superseded")), "ok", []),
    ("peça parquear sem superação", "sem-x_dissect_overcoming", seq(pieces, lambda g: node(g, "D_PIECE_B").pop("x_dissect_overcoming")), "ok", []),
    ("peça parquear com busca só no repo", "busca-sem-web", seq(pieces, lambda g: node(g, "D_PIECE_C").update(x_dissect_overcoming_search=[{"where": "corpus", "cmd": "kg_query --text x"}])), "ok", []),
    ("veredito fora das peças declaradas", "veredito-fora-das-pecas", seq(pieces, lambda g: g["meta"].update(x_dissect_pieces=PIECES[:2])), "ok", []),
    ("peça declarada sem veredito", "peca-sem-veredito", seq(pieces, lambda g: node(g, "D_PIECE_B").pop("x_dissect_verdict")), "ok", []),
    ("peças com uma só", "pecas-mal-formadas", seq(pieces, lambda g: (g["meta"].update(x_dissect_pieces=["D_FIXTURE"]), node(g, "D_PIECE_B").pop("x_dissect_verdict"), node(g, "D_PIECE_C").pop("x_dissect_verdict"))), "ok", []),
    ("peça que não é nó do grafo", "pecas-mal-formadas", seq(pieces, lambda g: g["meta"]["x_dissect_pieces"].append("D_NAO_EXISTE")), "ok", []),
    ("apelido e campo divergem na mesma peça", "veredito-de-peca-diverge", seq(pieces, lambda g: node(g, "D_PIECE_B").update(x_piece_verdict="rejeitar")), "ok", []),
    ("peça selada pelo destino, as outras abertas (variante legítima)", None, seq(pieces, lambda g: node(g, "D_PIECE_B").update(status="done", x_dissect_sealed_by=SEAL)), "ok", []),
    ("peça fechada sem o selo do destino", "veredito-selado", seq(pieces, lambda g: node(g, "D_PIECE_C").update(status="done")), "ok", []),
    ("peça de família alheia", "veredito-fora-da-familia", seq(pieces, lambda g: node(g, "D_PIECE_B").update(x_dissect_verdict="perseguir")), "ok", []),
    ("gatilho disparado na peça já selada (avisa, rc 0)", "aviso:gatilho-disparou-depois-do-selo", seq(pieces, lambda g: (node(g, "E_PERSIST").update(status="superseded"), node(g, "D_PIECE_C").update(status="done", x_dissect_sealed_by=SEAL))), "ok", []),
    ("expect-verdict por peça que bate (variante legítima)", None, pieces, "ok", ["--expect-verdict", "D_FIXTURE=costurar,D_PIECE_B=parquear,D_PIECE_C=parquear"]),
    ("expect-verdict por peça que diverge", "veredito-diverge-do-elenxo", pieces, "ok", ["--expect-verdict", "D_FIXTURE=costurar,D_PIECE_B=rejeitar,D_PIECE_C=parquear"]),
    ("expect-verdict para peça que não existe", "veredito-diverge-do-elenxo", pieces, "ok", ["--expect-verdict", "D_FIXTURE=costurar,D_PIECE_B=parquear,D_PIECE_C=parquear,D_OUTRA=parquear"]),
    ("expect-verdict por peça que deixa uma peça de fora", "veredito-sem-elenxo", pieces, "ok", ["--expect-verdict", "D_FIXTURE=costurar,D_PIECE_B=parquear"]),
    ("app N2 sem artefato com uma peça que costura", "app-sem-artefato-veredito", seq(pieces, no_art, flatten_to_1), "ok", []),
    # item 9 — o registro de ideias: obrigatório em toda dissecação, inclusive a que o eliminatório encerra
    ("rejeição no eliminatório do N0 sem registro de ideias (o caso do quicue-kg)", "sem-registro-de-ideias", seq(eliminated, drop_ideas), "ok", []),
    ("rejeição no eliminatório do N0 com as ideias registradas (variante legítima)", None, eliminated, "ok", []),
    ("estudo sem registro de ideias (o estudo também colhe)", "sem-registro-de-ideias", seq(lambda g: (g["meta"].update(x_dissect_mode="study"), D(g).pop("x_dissect_verdict")), drop_ideas), "ok", []),
    ("ideia que não é mapa", "ideia-mal-formada", lambda g: [n for n in g["nodes"] if "x_dissect_idea" in n][0].update(x_dissect_idea="uma ideia solta"), "ok", []),
    ("ideia sem label", "ideia-sem-label", lambda g: [n for n in g["nodes"] if "x_dissect_idea" in n][0].pop("label"), "ok", []),
    ("ideia com label em branco", "ideia-sem-label", lambda g: [n for n in g["nodes"] if "x_dissect_idea" in n][1].update(label="  "), "ok", []),
    ("ideia de tipo fora do enum", "ideia-tipo-invalido", lambda g: idea(g).update(kind="feature"), "ok", []),
    ("ideia sem o comparativo ao Onion", "ideia-sem-comparativo", lambda g: idea(g).pop("onion"), "ok", []),
    ("ideia com o porquê vazio", "ideia-sem-comparativo", lambda g: idea(g, 1).update(why="  "), "ok", []),
    ("ideia com fonte solta", "ideia-sem-fonte", lambda g: idea(g).update(source="o README"), "ok", []),
    ("ideia candidata sem valor estimado", "ideia-candidata-sem-valor", lambda g: idea(g).pop("value"), "ok", []),
    ("ideia candidata com valor fora de 1 a 5", "ideia-candidata-sem-valor", lambda g: idea(g).update(value=9), "ok", []),
    ("tipo de ideia sem registro nem lacuna", "ideias-tipo-descoberto", lambda g: idea(g, 1).update(kind="funcionalidade"), "ok", []),
    ("tipo de ideia com a lacuna declarada (variante legítima)", None, lambda g: (idea(g, 1).update(kind="funcionalidade"), g["meta"].update(x_dissect_ideas_gap={"estrategia": "o objeto não declara estratégia além do código."})), "ok", []),
    ("estudo anterior à régua sem ideias: avisa, rc 0 (o corpus de um adotante)", "aviso:sem-registro-de-ideias", seq(drop_ideas, lambda g: node(g, "S_STAGE0")["x_criterion"].update(registered_at="2026-11-06T23:59:59+00:00")), "ok", []),
    ("estudo com registered_at ilegível sem ideias: a régua vale", "sem-registro-de-ideias", seq(drop_ideas, lambda g: node(g, "S_STAGE0")["x_criterion"].update(registered_at="ontem")), "ok", []),
    ("peças com uma ideia sem a peça", "ideia-sem-peca", seq(pieces, lambda g: idea(g, 0).pop("piece")), "ok", []),
    ("peça rejeitada sem ideia, nem com a lacuna nos 3 tipos (imessage, Agent Mail)", "peca-sem-ideias", seq(pieces, lambda g: (node(g, "D_PIECE_B").update(x_dissect_verdict="rejeitar", x_dissect_criterion="E2: licença", x_dissect_ideas_gap={k: "sem." for k in IDEA_KINDS}), node(g, "D_PIECE_B").pop("x_dissect_trigger")), lambda g: drop_ideas(g, "D_PIECE_B")), "ok", []),
    # item 9 — o destino de cada ideia (censo de 2026-11-07: lida, citada no rótulo e nunca entregue)
    ("ideia sem destino", "ideia-sem-destino", lambda g: idea(g).pop("destination"), "ok", []),
    ("ideia com destino em texto solto", "ideia-sem-destino", lambda g: idea(g).update(destination="o vigia da curadoria"), "ok", []),
    ("ideia sem destino declarado sem o porquê", "ideia-sem-destino", lambda g: idea(g, 2).pop("destination_why"), "ok", []),
    # item 10 — a candidata que o parque nomeia não foi rejeitada depois (o gatilho órfão do canal neutro)
    ("parque com a candidata viva (variante legítima)", None, lambda g: D(g).update(x_dissect_candidate=GRAPH + "#E_OVER"), "ok", []),
    ("candidata mal formada", "candidata-mal-formada", lambda g: D(g).update(x_dissect_candidate="o MCP Agent Mail"), "ok", []),
    ("candidata com caminho que sai do repo", "candidata-mal-formada", lambda g: D(g).update(x_dissect_candidate="../outro/x.kg.yaml#D_X"), "ok", []),
    ("candidata que não existe", "candidata-inexistente", lambda g: D(g).update(x_dissect_candidate=GRAPH + "#E_NAO_EXISTE"), "ok", []),
    ("candidata refutada no mesmo grafo", "gatilho-orfao", lambda g: (D(g).update(x_dissect_candidate=GRAPH + "#E_OVER"), node(g, "E_OVER").update(status="refuted")), "ok", []),
    ("candidata rejeitada noutro estudo do repo (o caso do MCP Agent Mail)", "gatilho-orfao", lambda g: D(g).update(x_dissect_candidate="onion-evolve:" + CAND_GRAPH + "#D_CAND"), "cand-graph", []),
    ("candidata rejeitada com o parque já selado (avisa, rc 0)", "aviso:gatilho-orfao", lambda g: D(g).update(x_dissect_candidate=CAND_GRAPH + "#D_CAND", status="done", x_dissect_sealed_by=SEAL), "cand-graph", []),
    ("candidata noutro repo (avisa que não mede, rc 0)", "aviso:candidata-fora-do-repo", lambda g: D(g).update(x_dissect_candidate="outro-repo:docs/x/x.kg.yaml#D_X"), "ok", []),
    # item 11 — a síntese do estudo final (caso medido em 2026-11-12: uma dissecação passou na forma sem ela)
    ("estudo final sem a SYNTHESIS.md", "synthesis-ausente", None, "no-synth", []),
    ("stage plan sem a síntese (variante legítima)", None, None, "no-synth", ["--stage", "plan"]),
    ("síntese que cita o grafo por link (variante legítima)", None, None, "synth-link", []),
    ("síntese que não cita o grafo da pasta", "synthesis-nao-cita-o-grafo", None, "synth-unlinked", []),
    ("kg de outra pasta com o mesmo nome (o ponteiro velho)", "synthesis-nao-cita-o-grafo", None, "synth-same-name", []),
    # item 11 — a catraca (PR #339 da curadoria, 2026-11-18): a régua nova não reprova o estudo que o update não tocou
    (SYNTH_LEGACY, "aviso:synthesis-ausente", None, "synth-legacy", []),
    (SYNTH_TOUCHED, "synthesis-ausente", None, "synth-legacy-touched", []),
    (SYNTH_MERGE, "aviso:synthesis-ausente", None, "synth-legacy-merge", []),
    (SYNTH_DIRTY, "synthesis-ausente", None, "synth-legacy-dirty", []),
    (SYNTH_SIDE, "synthesis-ausente", None, "synth-side-legacy", []),
    (SYNTH_FORGED, "synthesis-ausente", None, "synth-side-forged", []),
    (SYNTH_AFTER_CUT, "synthesis-ausente", lambda g: node(g, "S_STAGE0")["x_criterion"].update(registered_at="2026-11-13T00:00:00+00:00"), "synth-legacy", []),
    ("estudo não tocado que piorou noutro item: reprova (a catraca só cobre o item 11)", "sem-x_who_pays", lambda g: g["meta"].pop("x_who_pays"), "synth-legacy", []),
]
CAND_GRAPH = "docs/evolution/dissect/fixture-cand-2026-11/fixture-cand-2026-11.kg.yaml"


def reg_family(doc, fid):
    return next(n for n in doc["nodes"] if n.get("id") == fid)["x_dissect_family_spec"]


# item 12: a mutação do REGISTRO (não do estudo), aplicada pelo build quando a ordem começa com "reg-"
REG_MUTS = {
    "reg-no-proof": lambda d: reg_family(d, "T_FAMILY_MIDIA").pop("n2_proof"),
    "reg-bad-source": lambda d: reg_family(d, "T_FAMILY_MIDIA")["n2_proof"].update(source="a pesquisa da curadoria"),
    "reg-no-decision": lambda d: reg_family(d, "T_FAMILY_MIDIA")["n2_proof"].pop("decision"),
    "reg-no-limits": lambda d: reg_family(d, "T_FAMILY_MIDIA")["n2_proof"].pop("limits"),
    "reg-empty-mechanism": lambda d: reg_family(d, "T_FAMILY_MIDIA")["n2_proof"].update(mechanism="  "),
    "reg-list-mechanism": lambda d: reg_family(d, "T_FAMILY_MIDIA")["n2_proof"].update(mechanism=["  "]),
    "reg-junk-limits": lambda d: reg_family(d, "T_FAMILY_MIDIA")["n2_proof"].update(limits=[None, "", {"a": 1}]),
    "reg-same-pointer": lambda d: reg_family(d, "T_FAMILY_MIDIA")["n2_proof"].update(decision=reg_family(d, "T_FAMILY_MIDIA")["n2_proof"]["source"]),
    "reg-decision-not-seal": lambda d: reg_family(d, "T_FAMILY_MIDIA")["n2_proof"].update(decision="curadoria:docs/x.kg.yaml#E_ALGO"),
    # trocar o nome de uma família v1 não herda a isenção: o par id → pref deixa de bater
    "reg-v1-renamed": lambda d: next(n for n in d["nodes"] if n.get("id") == "T_FAMILY_IDEIA")["x_term"].update(pref="nova"),
    "reg-midia-superseded": lambda d: (next(n for n in d["nodes"] if n.get("id") == "T_FAMILY_MIDIA").update(status="superseded"), reg_family(d, "T_FAMILY_MIDIA").pop("n2_proof")),
    # item 12 sobre a família padrao: a prova N2, a forma da catraca e a contestação do limiar como CONSTRAINS
    "reg-pattern-no-proof": lambda d: reg_family(d, "T_FAMILY_PADRAO").pop("n2_proof"),
    "reg-ratchet-bad": lambda d: reg_family(d, "T_FAMILY_PADRAO")["n2_ratchet"].update(proto_min="dois"),
    "reg-ratchet-derived-above": lambda d: reg_family(d, "T_FAMILY_PADRAO")["n2_ratchet"].update(established_min_derived=4),
    "reg-ratchet-proto-above": lambda d: reg_family(d, "T_FAMILY_PADRAO")["n2_ratchet"].update(proto_min=3),
    "reg-ratchet-zero": lambda d: reg_family(d, "T_FAMILY_PADRAO")["n2_ratchet"].update(proto_min=0, established_min_derived=0),
    "reg-ratchet-classic-str": lambda d: reg_family(d, "T_FAMILY_PADRAO")["n2_ratchet"].update(classic_by_longevity="sim"),
    "reg-no-contest": lambda d: d.update(edges=[e for e in d["edges"] if e.get("edge_type") != "CONSTRAINS"]),
    "reg-contest-ghost": lambda d: d.update(edges=[dict(e, **{"from": "NAO_EXISTE"}) if e.get("edge_type") == "CONSTRAINS" and e.get("to") == "T_FAMILY_PADRAO" else e for e in d["edges"]]),
    # item 13: os pisos saem do registro; com o proto em 3 (e o derivado junto), 2 usos deixam de entrar
    "reg-proto-3": lambda d: reg_family(d, "T_FAMILY_PADRAO")["n2_ratchet"].update(proto_min=3, established_min_derived=3),
    "reg-pattern-no-ratchet": lambda d: reg_family(d, "T_FAMILY_PADRAO").pop("n2_ratchet"),
    "reg-ratchet-bool": lambda d: reg_family(d, "T_FAMILY_PADRAO")["n2_ratchet"].update(proto_min=True),
    "reg-contest-refuted": lambda d: next(n for n in d["nodes"] if n.get("id") == "C_PATTERN_THRESHOLD_CONTESTED").update(status="refuted"),
    "reg-classic-off": lambda d: reg_family(d, "T_FAMILY_PADRAO")["n2_ratchet"].update(classic_by_longevity=False),
}


def pattern(n=3, same=False, maturity="estabelecido"):
    """o estudo da família padrao com n usos conhecidos no N2 (fontes distintas, ou a mesma com same) e a maturidade
    declarada (None tira a declaração)."""
    def m(g):
        g["meta"]["x_dissect_family"] = "padrao"
        g["external_edges"][0]["to"] = REGISTRY + "#T_FAMILY_PADRAO"
        if maturity is not None:
            g["meta"]["x_dissect_maturity"] = maturity
        for i in range(n):
            g["nodes"].append({"id": "E_USE_%d" % i, "node_type": "evidence", "plane": "DEV", "status": "open", "impact": 1,
                               "confidence": 0.5, "label": "uso conhecido %d." % i, "x_dissect_level": 2,
                               "x_dissect_known_use": {"source": "https://example.org/uso-%d" % (0 if same else i)}})
    return m


def costurar(g):
    D(g).update(x_dissect_verdict="costurar")
    for k in ("x_dissect_overcoming", "x_dissect_overcoming_search", "x_dissect_trigger"):
        D(g).pop(k)


def uses_from(*srcs):
    return lambda g: [node(g, "E_USE_%d" % i)["x_dissect_known_use"].update(source=u) for i, u in enumerate(srcs)]


def longevity(value):
    return lambda g: node(g, "E_N2").update(x_dissect_longevity=value)
CASES += [
    # item 12 — o registro: família forjada depois do v1 só entra com a prova N2 (D_DISSECT_OBJECT_TAXONOMY_MAP, 2026-11-27)
    ("registro real: a família nova traz a prova N2", None, None, "ok", ["--registry"]),
    ("família nova sem a prova N2", "familia-sem-prova-n2", None, "reg-no-proof", ["--registry"]),
    ("prova N2 com a fonte em texto solto", "prova-n2-mal-formada", None, "reg-bad-source", ["--registry"]),
    ("prova N2 sem o selo do maestro", "prova-n2-mal-formada", None, "reg-no-decision", ["--registry"]),
    ("prova N2 sem os limites declarados", "prova-n2-mal-formada", None, "reg-no-limits", ["--registry"]),
    ("prova N2 com o mecanismo em branco", "prova-n2-mal-formada", None, "reg-empty-mechanism", ["--registry"]),
    ("prova N2 com o mecanismo numa lista", "prova-n2-mal-formada", None, "reg-list-mechanism", ["--registry"]),
    ("prova N2 com limites que não são texto", "prova-n2-mal-formada", None, "reg-junk-limits", ["--registry"]),
    ("prova N2 com a mesma fonte e selo", "prova-n2-mal-formada", None, "reg-same-pointer", ["--registry"]),
    ("prova N2 com o selo fora de nó D_ ou Q_", "prova-n2-mal-formada", None, "reg-decision-not-seal", ["--registry"]),
    ("família v1 renomeada sem a prova N2 (não herda a isenção)", "familia-sem-prova-n2", None, "reg-v1-renamed", ["--registry"]),
    ("família aposentada sem a prova N2 (variante legítima)", None, None, "reg-midia-superseded", ["--registry"]),
    ("estudo da família midia (variante legítima)", None, lambda g: (g["meta"].update(x_dissect_family="midia"), g["external_edges"][0].update(to=REGISTRY + "#T_FAMILY_MIDIA")), "ok", []),
    # item 12 — a família padrao no registro: tirar a prova N2 reprova, e a catraca tem forma e contestação
    ("família padrao sem a prova N2", "familia-sem-prova-n2", None, "reg-pattern-no-proof", ["--registry"]),
    ("catraca com o piso proto fora da forma", "catraca-n2-mal-formada", None, "reg-ratchet-bad", ["--registry"]),
    ("catraca com o piso do derivado acima do estabelecido", "catraca-n2-mal-formada", None, "reg-ratchet-derived-above", ["--registry"]),
    ("catraca com o proto acima do derivado", "catraca-n2-mal-formada", None, "reg-ratchet-proto-above", ["--registry"]),
    ("catraca com piso zero", "catraca-n2-mal-formada", None, "reg-ratchet-zero", ["--registry"]),
    ("catraca com a promoção a clássico em texto", "catraca-n2-mal-formada", None, "reg-ratchet-classic-str", ["--registry"]),
    ("catraca sem a contestação dos pisos como CONSTRAINS", "catraca-sem-contestacao", None, "reg-no-contest", ["--registry"]),
    ("contestação vinda de nó que não existe", "catraca-sem-contestacao", None, "reg-contest-ghost", ["--registry"]),
    # item 13 — os níveis de maturidade (Q_PATTERN_MATURITY_LEVELS, 2026-11-27)
    ("padrao proto com 2 usos (variante legítima: o padrão de agente em construção)", None, pattern(2, maturity="proto"), "ok", []),
    ("padrao estabelecido com 3 usos (variante legítima)", None, pattern(3), "ok", []),
    ("padrao estabelecido derivado com 2 usos (variante legítima)", None, seq(pattern(2), lambda g: g["meta"].update(x_dissect_derived={"from": "https://example.org/pai"})), "ok", []),
    ("padrao clássico com 3 usos e longevidade (variante legítima)", None, seq(pattern(3, maturity="classico"), longevity({"since": "2006", "source": "https://example.org/pratica"})), "ok", []),
    ("padrao no N1 que parqueia sem usos nem maturidade (variante legítima)", None, seq(pattern(0, maturity=None), flatten_to_1), "ok", []),
    ("padrao com 1 uso só", "catraca-n2-nao-cumprida", pattern(1, maturity="proto"), "ok", []),
    ("padrao com 1 uso e longevidade (a longevidade não é porta)", "catraca-n2-nao-cumprida", seq(pattern(1, maturity="proto"), longevity({"since": "2006", "source": "https://example.org/pratica"})), "ok", []),
    ("padrao com 3 usos da mesma URL com fragmento e barra", "catraca-n2-nao-cumprida", seq(pattern(3, maturity="proto"), lambda g: [node(g, "E_USE_%d" % i)["x_dissect_known_use"].update(source=u) for i, u in enumerate(("https://Example.org/a", "https://example.org/a/", "https://example.org/a#x"))]), "ok", []),
    ("padrao com 3 linhas do mesmo arquivo", "catraca-n2-nao-cumprida", seq(pattern(3, maturity="proto"), lambda g: [node(g, "E_USE_%d" % i)["x_dissect_known_use"].update(source="docs/livro.md:%d" % (i + 1)) for i in range(3)]), "ok", []),
    ("padrao com os 3 usos refutados", "catraca-n2-nao-cumprida", seq(pattern(3, maturity="proto"), lambda g: [node(g, "E_USE_%d" % i).update(status="refuted") for i in range(3)]), "ok", []),
    ("padrao no N1 que costura sem usos", "catraca-n2-nao-cumprida", seq(pattern(0, maturity="proto"), flatten_to_1, lambda g: (D(g).update(x_dissect_verdict="costurar"), [D(g).pop(k) for k in ("x_dissect_overcoming", "x_dissect_overcoming_search", "x_dissect_trigger")])), "ok", []),
    ("proto com 2 usos e o piso proto em 3 no registro (o piso sai do registro)", "catraca-n2-nao-cumprida", pattern(2, maturity="proto"), "reg-proto-3", []),
    ("padrao que costura sem a maturidade declarada", "maturidade-ausente", seq(pattern(3, maturity=None), costurar), "ok", []),
    ("padrao que rejeita no N2 com 1 uso, sem alegar maturidade (variante legítima)", None, seq(pattern(1, maturity=None), lambda g: D(g).update(x_dissect_verdict="rejeitar", x_dissect_criterion="E1: recorrência não sustentada")), "ok", []),
    ("padrao com dois item?id= distintos do HN (variante legítima: a query distingue)", None, seq(pattern(2, maturity="proto"), uses_from("https://news.ycombinator.com/item?id=1", "https://news.ycombinator.com/item?id=2")), "ok", []),
    ("padrao com a mesma URL por http, https e www", "catraca-n2-nao-cumprida", seq(pattern(3, maturity="proto"), uses_from("http://example.org/a", "https://example.org/a", "https://www.example.org/a")), "ok", []),
    ("padrao com o mesmo arquivo por ./ e sem", "catraca-n2-nao-cumprida", seq(pattern(2, maturity="proto"), uses_from("./docs/a.md:1", "docs/a.md:2")), "ok", []),
    ("padrao que costura com os usos no N1", "catraca-n2-nao-cumprida", seq(pattern(3, maturity="proto"), flatten_to_1, costurar), "ok", []),
    ("derivado com o pai contado como uso (sobra 1 uso próprio)", "catraca-n2-nao-cumprida", seq(pattern(2), uses_from("https://example.org/pai", "https://example.org/uso-1"), lambda g: g["meta"].update(x_dissect_derived={"from": "https://example.org/pai"})), "ok", []),
    ("longevidade com data inválida", "longevidade-mal-formada", seq(pattern(3), longevity({"since": "2006-13-45", "source": "https://example.org/pratica"})), "ok", []),
    ("família padrao sem o n2_ratchet", "catraca-n2-ausente", None, "reg-pattern-no-ratchet", ["--registry"]),
    ("catraca com o piso proto booleano", "catraca-n2-mal-formada", None, "reg-ratchet-bool", ["--registry"]),
    ("contestação vinda de claim refutado", "catraca-sem-contestacao", None, "reg-contest-refuted", ["--registry"]),
    ("padrao com maturidade fora do enum", "maturidade-ausente", pattern(3, maturity="maduro"), "ok", []),
    ("estabelecido com 2 usos, não derivado", "maturidade-acima-da-prova", pattern(2), "ok", []),
    ("clássico sem longevidade", "classico-sem-longevidade", pattern(3, maturity="classico"), "ok", []),
    ("clássico com longevidade e a promoção desligada no registro", "classico-sem-longevidade", seq(pattern(3, maturity="classico"), longevity({"since": "2006", "source": "https://example.org/pratica"})), "reg-classic-off", []),
    ("uso conhecido sem fonte", "uso-conhecido-mal-formado", seq(pattern(3), lambda g: node(g, "E_USE_0").update(x_dissect_known_use={"source": "o livro do GoF"})), "ok", []),
    ("longevidade sem data", "longevidade-mal-formada", seq(pattern(3), longevity({"source": "https://example.org/pratica"})), "ok", []),
    ("longevidade no futuro", "longevidade-mal-formada", seq(pattern(3), longevity({"since": "2099", "source": "https://example.org/pratica"})), "ok", []),
    ("derivado declarado sem o pai", "derivado-mal-formado", seq(pattern(3), lambda g: g["meta"].update(x_dissect_derived=True)), "ok", []),
    ("estudo midia com veredito fora da família", "veredito-fora-da-familia", lambda g: (g["meta"].update(x_dissect_family="midia"), g["external_edges"][0].update(to=REGISTRY + "#T_FAMILY_MIDIA"), D(g).update(x_dissect_verdict="perseguir")), "ok", []),
]
RC3_CASES = [
    ("grafo ilegível", "rc3-yaml", ["@graph"]),
    ("argumento inválido", "rc3-args", ["@graph", "--stage", "meio"]),
    ("registro sem família viva", "rc3-registry", ["@graph"]),
    ("contexto com registro sem família viva", "rc3-registry", ["--context"]),
    ("--registry com registro sem família viva", "rc3-registry", ["--registry"]),
    ("estudo padrao com a catraca fora da forma no registro", "rc3-ratchet", ["@graph"]),
]


def setup(tmp, checker_src):
    for d in (STUDY, ".claude/validation", os.path.dirname(REGISTRY), os.path.dirname(RESOLVER)):
        os.makedirs(os.path.join(tmp, d), exist_ok=True)
    # o checador acha as ferramentas do KG-SSOT pelo resolver único ao lado dele (utils/kg, desde 2026-11-06)
    shutil.copy(os.path.join(SRC, RESOLVER), os.path.join(tmp, RESOLVER))
    shutil.copy(os.path.join(SRC, REGISTRY), os.path.join(tmp, REGISTRY))
    shutil.copy(os.path.join(SRC, CHECK_SH), os.path.join(tmp, CHECK_SH))
    with open(os.path.join(tmp, CHECK_PY), "w", encoding="utf-8") as fh:
        fh.write(checker_src)
    os.symlink(os.path.join(SRC, "vendor"), os.path.join(tmp, "vendor"))
    for c in (["git", "init", "-q"], ["git", "config", "user.email", "bench@local"], ["git", "config", "user.name", "bench"]):
        sh(tmp, *c)


def write(tmp, rel, text):
    os.makedirs(os.path.dirname(os.path.join(tmp, rel)), exist_ok=True)
    with open(os.path.join(tmp, rel), "w", encoding="utf-8") as fh:
        fh.write(text)


def write_yaml(tmp, rel, data):
    write(tmp, rel, yaml.safe_dump(data, allow_unicode=True, sort_keys=False))


def commit(tmp, msg):
    sh(tmp, "git", "add", "-A")
    sh(tmp, "git", "commit", "-q", "-m", msg)


def build(checker_src, mut, order):
    tmp = tempfile.mkdtemp(prefix="dissect-object-")
    setup(tmp, checker_src)
    text = STAGE0_TEXT if order != "short" else "# Etapa 0 curta\n\n## 1. só um\n"
    g = good_graph(hashlib.sha256(text.encode()).hexdigest())
    if order in REG_MUTS:
        with open(os.path.join(tmp, REGISTRY), encoding="utf-8") as fh:
            reg = yaml.safe_load(fh)
        REG_MUTS[order](reg)
        write_yaml(tmp, REGISTRY, reg)
    if mut:
        mut(g)
    plan = lambda: write(tmp, STAGE0, text)

    def graph():
        write_yaml(tmp, GRAPH, g)
        # o item 11: a síntese nasce com o grafo; sem ela, ou sem citar o grafo, nas ordens que o caso pede
        if order not in ("no-synth", "plan-uncommitted") and not order.startswith("synth-legacy") and not order.startswith("synth-side"):
            write(tmp, SYNTHESIS, SYNTHESIS_TEXT.get(order, SYNTHESIS_TEXT["ok"]))
    if order == "plan-uncommitted":
        plan(); graph()
    elif order == "same":
        plan(); graph(); commit(tmp, "plano e n0 juntos")
    elif order == "after":
        graph(); commit(tmp, "n0 antes"); plan(); commit(tmp, "plano")
    elif order == "renamed-after":
        old = STUDY + "/old-name.kg.yaml"
        write_yaml(tmp, old, g); commit(tmp, "n0 com outro nome"); plan(); commit(tmp, "plano")
        sh(tmp, "git", "mv", old, GRAPH); commit(tmp, "renomeia")
    elif order == "moved":
        write(tmp, STUDY + "/PLAN.md", text); commit(tmp, "plano com outro nome")
        sh(tmp, "git", "mv", STUDY + "/PLAN.md", STAGE0); commit(tmp, "renomeia o plano")
        graph(); commit(tmp, "n0")
    elif order == "n0-uncommitted":
        plan(); commit(tmp, "plano"); graph()
    elif order == "n0-staged":
        plan(); commit(tmp, "plano"); graph(); sh(tmp, "git", "add", "-A")
    elif order == "n0-before-uncommitted-plan":
        graph(); commit(tmp, "n0 antes"); plan()
    elif order == "cand-graph":
        # outro estudo do repo, onde a candidata que o parque nomeia saiu rejeitada (o claude-code-channels da curadoria)
        write_yaml(tmp, CAND_GRAPH, {"meta": {"id": "fixture-cand-2026-11", "schema_version": "1", "baseline": "2026-11-06", "review_after": "2026-12-06"},
                                     "nodes": [{"id": "D_CAND", "node_type": "decision", "plane": "DEV", "status": "open", "impact": 2, "confidence": 0.5,
                                                "label": "rejeitar a candidata pela licença.", "x_dissect_verdict": "rejeitar"}]})
        sh(tmp, "git", "remote", "add", "origin", "https://github.com/marciocar/onion-evolve.git")  # o <repo>: do ponteiro sai do origin
        plan(); commit(tmp, "plano"); graph(); commit(tmp, "n0")
    elif order in ("synth-legacy", "synth-legacy-touched"):
        # a catraca do item 11 (PR #339 da curadoria): o estudo entra com o checador ANTERIOR à régua, e o update traz a
        # régua depois, num commit que não toca o estudo; "touched" mexe no estudo depois que a régua chegou
        write(tmp, CHECK_PY, "# o checador antes da régua do item 11\n")
        plan(); commit(tmp, "plano com o checador velho"); graph(); commit(tmp, "n0 com o checador velho")
        write(tmp, CHECK_PY, checker_src); commit(tmp, "o update traz a régua do item 11")
        if order == "synth-legacy-touched":
            g["nodes"][-1]["label"] = "parquear, revisto."
            write_yaml(tmp, GRAPH, g); commit(tmp, "toca o estudo depois da régua")
    elif order == "synth-legacy-dirty":
        write(tmp, CHECK_PY, "# o checador antes da régua do item 11\n")
        plan(); commit(tmp, "plano com o checador velho"); graph(); commit(tmp, "n0 com o checador velho")
        write(tmp, CHECK_PY, checker_src); commit(tmp, "o update traz a régua do item 11")
        g["nodes"][-1]["label"] = "parquear, revisto sem commit."
        write_yaml(tmp, GRAPH, g)
    elif order in ("synth-side-legacy", "synth-side-forged"):
        # S5 e S1 da revisão de 2026-11-18: um ramo bifurcado ANTES da régua muda (S5) ou cria (S1, com a Etapa 0
        # antedatada) o estudo depois que ela chegou na main, e o merge --no-ff o traz; o commit do ramo não descende
        # do arrival e o merge é idêntico ao pai lateral, então só a data de commit o enxerga
        write(tmp, CHECK_PY, "# o checador antes da régua do item 11\n")
        if order == "synth-side-legacy":
            plan(); commit(tmp, "plano com o checador velho"); graph(); commit(tmp, "n0 com o checador velho")
        else:
            commit(tmp, "base sem estudos")
        sh(tmp, "git", "branch", "-M", "main"); sh(tmp, "git", "branch", "side")
        write(tmp, CHECK_PY, checker_src); commit(tmp, "a régua do item 11 chega na main")
        sh(tmp, "git", "checkout", "-q", "side")
        if order == "synth-side-legacy":
            g["nodes"][-1]["label"] = "parquear, revisto no ramo velho."
            write_yaml(tmp, GRAPH, g); commit(tmp, "o ramo velho muda o estudo")
        else:
            plan(); commit(tmp, "plano no ramo velho"); graph(); commit(tmp, "n0 no ramo velho")
        sh(tmp, "git", "checkout", "-q", "main")
        sh(tmp, "git", "merge", "-q", "--no-edit", "--no-ff", "side")
    elif order == "synth-legacy-merge":
        # a forma medida do PR #339: o update nasce num commit SEM os estudos e um merge junta a main; o merge difere
        # do pai do update em todos os estudos sem ter mexido em nenhum
        write(tmp, CHECK_PY, "# o checador antes da régua do item 11\n"); commit(tmp, "base sem estudos")
        sh(tmp, "git", "branch", "-M", "main"); sh(tmp, "git", "branch", "update")
        plan(); commit(tmp, "plano com o checador velho"); graph(); commit(tmp, "n0 com o checador velho")
        sh(tmp, "git", "checkout", "-q", "update")
        write(tmp, CHECK_PY, checker_src); commit(tmp, "o update traz a régua do item 11")
        sh(tmp, "git", "merge", "-q", "--no-edit", "--no-ff", "main")
    elif order in ("protocol-untracked", "protocol-tracked"):
        plan(); commit(tmp, "plano")
        if order == "protocol-tracked":
            write(tmp, STUDY + "/PROTOCOL.md", "# protocolo\n"); commit(tmp, "protocolo")
        graph(); commit(tmp, "n0")
        if order == "protocol-untracked":
            write(tmp, STUDY + "/PROTOCOL.md", "# protocolo\n")
    else:
        plan(); commit(tmp, "plano"); graph(); commit(tmp, "n0")
        if order == "edited":
            write(tmp, STAGE0, text + "emenda por cima\n")
        elif order == "rewritten":
            write(tmp, STAGE0, text + "reescrito\n"); commit(tmp, "reescreve o plano")
        elif order == "recreated":
            sh(tmp, "git", "rm", "-q", STAGE0); commit(tmp, "apaga")
            write(tmp, STAGE0, text); commit(tmp, "recria")
        elif order == "deleted":
            sh(tmp, "git", "rm", "-q", STAGE0); commit(tmp, "apaga")
    return tmp


def run(tmp, extra):
    target = GRAPH
    args = []
    if extra[:1] in (["--context"], ["--registry"]):
        r = sh(tmp, "bash", CHECK_SH, extra[0])
        return r.returncode, r.stdout + r.stderr
    for a in extra:
        if a == "@abs":
            target = os.path.join(tmp, GRAPH)
        elif a == "@graph":
            continue
        else:
            args.append(a)
    r = sh(tmp, "bash", CHECK_SH, target, *args)
    return r.returncode, r.stdout + r.stderr


def codes_in(src):
    """os códigos lidos do fonte. Toda chamada add( tem de render um código: se o regex perder alguma, a bancada
    reprova em vez de calar (a 1ª versão deste leitor perdia todo código com `_` e a cobertura saía verde)."""
    calls = re.findall(r'\badd\((\d+), ("[^"]*"[^,]*)', src)  # \d+: o item 10 tem dois dígitos
    found = set()
    for i, lit in calls:
        m = re.fullmatch(r'"([A-Za-z0-9_-]+)"', lit.strip())
        if m:
            found.add((int(i), m.group(1)))
        elif lit.strip() == '"stage0-" + str(f.get("code"':
            found.add((5, DYNAMIC))
        else:
            raise SystemExit("bancada: add(%s, %s…) sem código literal — o leitor de cobertura não o enxerga; escreva um add por código" % (i, lit[:40]))
    return found


def silence(src, code):
    if code == DYNAMIC:
        out = src.replace('add(5, "stage0-" + ', '(lambda *a: None)(5, "stage0-" + ')
    else:
        out = re.sub(r'\badd\((\d+), "%s"' % re.escape(code), r'(lambda *a: None)(\1, "%s"' % code, src)
    assert out != src, "mutante de %s não achou o add" % code
    return out


def catraca_mutant(src, name, mut, order, extra, made):
    """o mutante que tira uma condição da catraca do item 11; devolve a falha, ou "" quando o caso o mata."""
    if name not in CATRACA_MUTANTS:
        return ""
    old, new, want = CATRACA_MUTANTS[name]
    mutated = src.replace(old, new)
    assert mutated != src, "mutante da catraca não achou %r" % old
    t = build(mutated, mut, order); made.append(t)
    rc, out = run(t, extra)
    hard = rc == 1 and re.search(r"^item 11 synthesis-ausente:", out, re.M) is not None  # o aviso também traz o código
    if (want == "reprova") != hard:
        return "%s: o MUTANTE da catraca (%s → %s) não muda o desfecho (rc %d) — o caso não discrimina" % (name, old, new or "''", rc)
    return ""


def one_case(src, item_of, case):
    """um caso e, se ele acusa, o mutante do seu código; devolve (linha ok | None, falha | None). Cada caso tem os
    seus repos temporários, então os casos rodam em paralelo sem se ver."""
    name, code, mut, order, extra = case
    made = []
    try:
        t = build(src, mut, order); made.append(t)
        rc, out = run(t, extra)
        if code is None:
            if rc != 0:
                return None, "%s: esperado rc 0; veio rc %d:\n%s" % (name, rc, out)
            return "ok   %-58s rc 0" % name, None
        if code.startswith("aviso:"):
            # o aviso informa sem reprovar: rc 0 COM a linha; o mutante cala o note() e a linha tem de sumir
            acode = code[len("aviso:"):]
            # o aviso do item 7 sai pelo fired(); o do item 9 é o add do estudo anterior; o do item 10, um note() literal
            lit = re.search(r'\bnote\((\d+), "%s"' % re.escape(acode), src)
            item = int(lit.group(1)) if lit else item_of.get(acode, 7)
            tag = "aviso item %d %s:" % (item, acode)
            if rc != 0 or tag not in out:
                return None, "%s: esperado rc 0 com '%s'; veio rc %d:\n%s" % (name, tag, rc, out)
            if lit:
                muted = re.sub(r'\bnote\((\d+), "%s"' % re.escape(acode), r'(lambda *a: None)(\1, "%s"' % acode, src)
            elif item in (9, 11):
                muted = src.replace("note(%d, code, " % item, "(lambda *a: None)(%d, code, " % item)
                assert muted != src, "mutante do aviso do item %d não achou o note(%d" % (item, item)
            else:
                muted = re.sub(r'\bfired\(7, "%s"' % re.escape(acode), r'(lambda *a: None)(7, "%s"' % acode, src)
            assert muted != src, "mutante do aviso %s não achou o fired" % acode
            t2 = build(muted, mut, order); made.append(t2)
            rc_m, out_m = run(t2, extra)
            if tag in out_m:
                return None, "%s: o MUTANTE do aviso %s ainda avisa — o caso não discrimina" % (name, acode)
            why = catraca_mutant(src, name, mut, order, extra, made)
            if why:
                return None, why
            return "ok   %-58s %s (mutante calado: rc %d)" % (name, tag, rc_m), None
        tag = "item %d %s:" % (item_of.get(code, 0), code)
        if rc != 1 or tag not in out:
            return None, "%s: esperado rc 1 com '%s'; veio rc %d:\n%s" % (name, tag, rc, out)
        t2 = build(silence(src, code), mut, order); made.append(t2)
        rc_m, out_m = run(t2, extra)
        if tag in out_m:
            return None, "%s: o MUTANTE de %s ainda acusa — o caso não discrimina" % (name, code)
        why = catraca_mutant(src, name, mut, order, extra, made)
        if why:
            return None, why
        if order == "synth-same-name":
            # o defeito que o refutador do #1638 mediu: comparar só o nome do arquivo aceita o ponteiro velho
            based = src.replace("os.path.normpath(c) == graph for c in cited",
                                "os.path.basename(c) == os.path.basename(graph) for c in cited")
            assert based != src, "mutante do basename não achou a comparação de caminho"
            t3 = build(based, mut, order); made.append(t3)
            rc_b, out_b = run(t3, extra)
            if tag in out_b:
                return None, "%s: o MUTANTE que compara só o nome ainda acusa — o caso não discrimina" % name
            return "ok   %-58s %s (mutante calado: rc %d; mutante do nome: rc %d)" % (name, tag, rc_m, rc_b), None
        return "ok   %-58s %s (mutante calado: rc %d)" % (name, tag, rc_m), None
    finally:
        for t in made:
            shutil.rmtree(t, ignore_errors=True)


def one_rc3(src, case):
    name, kind, extra = case
    t = build(src, pattern(3), "reg-ratchet-bad") if kind == "rc3-ratchet" else build(src, None, "ok")
    try:
        if kind == "rc3-yaml":
            write(t, GRAPH, "meta: [isto não é\n")
        elif kind == "rc3-registry":
            write(t, REGISTRY, "meta:\n  id: dissect-families\nnodes: []\n")
        rc, out = run(t, extra)
        if rc != 3:
            return None, "%s: esperado rc 3 (não mediu); veio rc %d:\n%s" % (name, rc, out)
        return "ok   %-58s rc 3" % name, None
    finally:
        shutil.rmtree(t, ignore_errors=True)


# o MOTIVO da recusa do gatilho, conferido pelo texto: os casos acima conferem só o código, e duas linhas da lista branca
# recusam com o mesmo código por motivos diferentes (refutador isolado do SAC-1028: a linha da forma canônica do
# --edge-type ficava sem catraca, o mutante dela passava verde). Cada par: os args e um trecho exigido no motivo.
REASON_CASES = [
    (["--around", "E_N0", "--edge-type", "supersedes"], "escreva um tipo por opção, em maiúsculas (--edge-type SUPERSEDES)"),
    (["--around", "E_N0", "--edge-type", "constrains"], "(--edge-type CONSTRAINS); e no gatilho com --around só vale SUPERSEDES"),
    (["--around", "E_N0", "--edge-type", "SUPERSEDES,CONSTRAINS"], "(--edge-type SUPERSEDES --edge-type CONSTRAINS)"),
    (["--file", "f", "--status", "superseded", "--edge-type", "SUPERSEDES"], "--edge-type SUPERSEDES sem --around"),
    (["--file", "f", "--status", "superseded", "--depth", "2"], "--depth sem --around"),
    (["--file", "f", "--status", "superseded", "--direction", "in"], "--direction sem --around"),
    (["--around", "E_N0", "--edge-type", "CONSTRAINS"], "com --around, só SUPERSEDES"),
    (["--around", "E_N0", "--edge-type", ","], "em maiúsculas (--edge-type SUPERSEDES)"),
]
REASON_PROBE = """import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("dissect_check", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
print(json.dumps([m.trigger_whitelist(a) for a in json.loads(sys.argv[2])]))"""


def reason_failures():
    """confere o texto do motivo de cada REASON_CASES chamando trigger_whitelist num subprocesso (o import do checador
    resolve as ferramentas do KG-SSOT pela raiz do repo); devolve a lista de falhas"""
    try:
        r = subprocess.run([sys.executable, "-I", "-B", "-c", REASON_PROBE, os.path.join(SRC, CHECK_PY),
                            json.dumps([a for a, _ in REASON_CASES])], capture_output=True, text=True, cwd=SRC,
                           timeout=120)
    except subprocess.TimeoutExpired:
        return ["MOTIVO: a sonda da lista branca não respondeu em 120 s (o import do checador travou)"]
    try:
        got = json.loads(r.stdout)
    except ValueError:
        return ["MOTIVO: a sonda da lista branca não devolveu JSON (rc %s): %s" % (r.returncode, r.stderr.strip()[:200])]
    return ["MOTIVO: %s deu %r; exigido o trecho %r" % (a, w, want)
            for (a, want), w in zip(REASON_CASES, got) if want not in (w or "")]


def main():
    src = open(os.path.join(SRC, CHECK_PY), encoding="utf-8").read()
    fails = reason_failures()
    if not fails:
        print("ok   motivo: os %d motivos da lista branca do gatilho conferem pelo texto" % len(REASON_CASES))
    emitted = codes_in(src)
    covered = {c for _, c, _, _, _ in CASES if c}
    missing = sorted(c for _, c in emitted if c not in covered)
    if missing:
        fails.append("COBERTURA: código(s) que o checador emite sem caso: %s" % missing)
    else:
        print("ok   cobertura: os %d códigos do checador têm caso" % len(emitted))
    item_of = {c: i for i, c in emitted}
    # os casos são subprocessos (git, checador, kg_query): em fila custavam ~90 s, medido em 2026-10-24
    jobs = int(os.environ.get("DISSECT_OBJECT_BENCH_JOBS") or min(8, os.cpu_count() or 1))
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, jobs)) as pool:
        results = list(pool.map(lambda c: one_case(src, item_of, c), CASES))
        results += list(pool.map(lambda c: one_rc3(src, c), RC3_CASES))
    for ok, fail in results:
        if ok:
            print(ok)
        if fail:
            fails.append(fail)
    if fails:
        print("\nFALHA (%d):\n- %s" % (len(fails), "\n- ".join(fails)))
        return 1
    print("\ndissect-object-bench: %d caso(s) + %d de rc 3 verdes; cobertura de todos os códigos; cada caso reprova contra o mutante do seu código" % (len(CASES), len(RC3_CASES)))
    return 0

if __name__ == "__main__":
    sys.exit(main())
