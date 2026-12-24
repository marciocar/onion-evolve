#!/usr/bin/env bash
# =============================================================================
# gateway-message-check.sh — confere a forma do pedido ao gateway de execução e da resposta dele
#
# POR QUE EXISTE (SAC-1630, ordem do maestro em 2026-12-24): o gateway roda o pesado para as outras sessões. Pedido
#   sem commit testa outra coisa, e resposta sem rc ou sem contagens é «passou» sem prova.
#   Conceito e exemplos: docs/knowledge-base/concepts/execution-gateway.md.
#
# Uso : gateway-message-check.sh <mensagem.json>
# Exit: 0 aceita · 1 recusa, com as causas em UMA linha · 2 não mediu (arquivo ou python3 ausente, JSON ilegível, uso errado)
#
# kind "request" : id · from · repo · branch · commit (40 hex minúsculos) · command (uma linha) ·
#                  deadline (AAAA-MM-DDTHH:MM:SSZ) · priority (P1, P2 ou P3, as classes do lease de carga)
# kind "response": request_id · commit · rc (0 a 255) · counts {passed, failed, skipped} · seconds ·
#                  load_max (maior carga de 1 min na rodada) · ran_alone (true ou false) · failures e skips (listas de nomes) ·
#                  tree_clean_before e tree_clean_after (true ou false)
# Contradição também recusa: rc 0 com falha contada (rc-contradicts-counts) e rc 0 sem nenhum caso rodado (nothing-ran).
# A lista de nomes tem o tamanho da contagem (unnamed-failure, unnamed-skip), para mais e para menos: quem pediu precisa saber QUAL.
# TETO: confere a forma, não a verdade. Não vê se o commit existe, se o prazo já passou, se quem assina é quem diz ser
#   nem se as contagens são as da rodada. Árvore suja e rc diferente de 0 são respostas válidas: quem pediu as julga.
#   Campo a mais é ignorado.
# Determinístico, sem LLM. Exercitado por lint-selftest.sh (run_gateway_message_selftests).
# =============================================================================
set -uo pipefail
export LC_ALL=C

case "${1:-}" in -h|--help) sed -n '2,23p' "$0"; exit 0 ;; esac
[ $# -eq 1 ] && [ -n "$1" ] || { echo "uso: gateway-message-check.sh <mensagem.json>" >&2; exit 2; }
[ -f "$1" ] && [ -r "$1" ] || { echo "gateway-message: arquivo ausente ou ilegível, NÃO MEDIDO" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "gateway-message: python3 ausente, NÃO MEDIDO" >&2; exit 2; }

PYTHONIOENCODING=utf-8 python3 -I -X utf8 - "$1" <<'PY'
import datetime, json, re, sys

def unique(pairs):
    out = dict(pairs)
    if len(out) != len(pairs): raise ValueError("chave repetida")
    return out

def no_constant(name): raise ValueError("número não finito")

try:
    with open(sys.argv[1], encoding="utf-8") as fh:
        msg = json.load(fh, object_pairs_hook=unique, parse_constant=no_constant)
except (OSError, ValueError, RecursionError) as err:
    print(f"gateway-message: JSON ilegível ({type(err).__name__}), NÃO MEDIDO", file=sys.stderr); sys.exit(2)

causes = []
def bad(code, text): causes.append(f"{code}: {text}")
def text_ok(v): return isinstance(v, str) and v.strip() != "" and v.isprintable()
def names_ok(v): return isinstance(v, list) and all(text_ok(x) for x in v)
def number(v): return type(v) in (int, float) and 0 <= v < float("inf")
def whole(v): return type(v) is int and v >= 0
def commit_ok(v): return isinstance(v, str) and re.fullmatch(r"[0-9a-f]{40}", v) is not None
def deadline_ok(v):
    if not isinstance(v, str) or not re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", v, re.ASCII): return False
    try: datetime.datetime.strptime(v, "%Y-%m-%dT%H:%M:%SZ")
    except ValueError: return False
    return True

get = msg.get if isinstance(msg, dict) else lambda key: None
kind = get("kind")
if (kind not in ("request", "response")): bad("bad-kind", "kind tem de ser request ou response")
elif kind == "request":
    for field in ("id", "from", "repo", "branch"):
        if (not text_ok(get(field))): bad("missing-field", f"falta {field}")
    if (not commit_ok(get("commit"))): bad("bad-commit", "commit tem de ter 40 hex minúsculos")
    if (not text_ok(get("command"))): bad("bad-command", "falta o comando, em uma linha e sem TAB")
    if (not deadline_ok(get("deadline"))): bad("bad-deadline", "prazo tem de ser AAAA-MM-DDTHH:MM:SSZ")
    if (get("priority") not in ("P1", "P2", "P3")): bad("bad-priority", "prioridade tem de ser P1, P2 ou P3")
else:
    rc, counts, seconds = get("rc"), get("counts"), get("seconds")
    rc_ok = whole(rc) and rc <= 255
    counts_ok = isinstance(counts, dict) and all(whole(counts.get(k)) for k in ("passed", "failed", "skipped"))
    if (not text_ok(get("request_id"))): bad("missing-request-id", "falta o id do pedido")
    if (not commit_ok(get("commit"))): bad("bad-response-commit", "commit tem de ter 40 hex minúsculos")
    if (not rc_ok): bad("bad-rc", "falta o rc, inteiro de 0 a 255")
    if (not counts_ok): bad("bad-counts", "faltam as contagens passed, failed e skipped, inteiras")
    if (not number(seconds)): bad("bad-seconds", "faltam os segundos, número a partir de 0")
    if (not number(get("load_max"))): bad("bad-load", "falta load_max, a maior carga da rodada")
    if (type(get("ran_alone")) is not bool): bad("bad-alone", "ran_alone tem de ser true ou false")
    for field in ("failures", "skips"):
        if (not names_ok(get(field))): bad("bad-names", f"{field} tem de ser lista de nomes, vazia se não houve")
    if counts_ok:
        if (names_ok(get("failures")) and len(get("failures")) != counts["failed"]): bad("unnamed-failure", "a lista failures não tem um nome por falha contada")
        if (names_ok(get("skips")) and len(get("skips")) != counts["skipped"]): bad("unnamed-skip", "a lista skips não tem um nome por pulado contado")
    for field in ("tree_clean_before", "tree_clean_after"):
        if (type(get(field)) is not bool): bad("missing-tree-state", f"{field} tem de ser true ou false")
    if rc_ok and counts_ok and rc == 0:
        if (counts["failed"] > 0): bad("rc-contradicts-counts", "rc 0 com falha contada")
        elif (counts["passed"] == 0): bad("nothing-ran", "rc 0 sem nenhum caso rodado")

if causes:
    print("RECUSADO  " + " · ".join(causes)); sys.exit(1)
print(f"ACEITO  {kind}")
PY
