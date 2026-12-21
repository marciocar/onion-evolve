# transcript-tail.py — lê só a CAUDA do transcript JSONL, de trás para frente, com teto e fail-safe.
# Carregado por importlib a partir do caminho pelos hooks Stop (rule-title-in-prose, stop-superacao-guard,
# stop-merge-command-precheck, stop-baton-dispatch-guard, house-code-gloss); não roda sozinho. (O antigo
# background-state-needs-evidence.sh foi APOSENTADO em 2026-10-14 — D_VETO_DE_PROSA_APOSENTADO_PELA_SONDA.)
#
# ── POR QUE (SAC-137, rodada r11 do radar E3, medido em 2026-10-14) ──────────────────────────────────
# Os dois hooks Stop liam e parseavam o transcript INTEIRO com json.loads linha a linha, a cada turno:
# ~1,0 s e ~0,55 s num transcript de 44,7 MB, sem timeout. A 2.1.300 do Claude Code faz o transcript
# crescer ~63 KB por resposta (registros api-request, api-request-shape, api-request-blob com system
# prompt, tools e parâmetros de cada requisição) — o custo cresce com a vida da sessão, não com o turno.
# Os dois hooks só precisavam do FIM: o último turno (background-state, hoje aposentado) ou a última
# resposta com texto (rule-title).
#
# ── O CONTRATO: o mesmo veredito por três caminhos ──────────────────────────────────────────────────
# tail_until(path, pred) devolve as linhas parseadas desde a ÚLTIMA linha em que pred(row) é verdade
# até o fim do arquivo, em ordem. Se nenhuma linha satisfaz pred, devolve TODAS (é o que a leitura
# inteira de antes fazia: start = 0). Três caminhos, mesma resposta:
#   · "tail" — achou a linha dentro do teto lendo de trás para frente (o caso comum);
#   · "bof"  — chegou ao início do arquivo dentro do teto sem achar: devolve tudo;
#   · "full" — estourou o TETO sem achar (turno autônomo LONGO: o último pedido humano ficou longe do
#              fim). Aí relê o arquivo inteiro para frente, EXATAMENTE como antes. É o fail-safe: falta
#              de leitura nunca vira silêncio — vira a leitura lenta de sempre.
# Linha que não parseia é pulada nos três caminhos (a escrita parcial do harness no fim do arquivo,
# por exemplo), igual à leitura de antes.
#
# TETO DECLARADO: ONION_STOP_HOOK_TAIL_MAX_BYTES (padrão 16 MiB). Com ~63 KB por resposta, 16 MiB
# cobre ~260 respostas no mesmo turno antes de cair no caminho lento. A bancada força um teto baixo
# para exercitar o "full". ONION_TRANSCRIPT_TAIL_TRACE=<arquivo> faz o lib anotar o caminho e os bytes
# lidos (só a bancada usa).
import json
import os

DEFAULT_MAX_BYTES = 16 * 1024 * 1024
BLOCK = 1 << 20


def max_bytes():
    try:
        v = int(os.environ.get("ONION_STOP_HOOK_TAIL_MAX_BYTES", ""))
        return v if v >= 0 else DEFAULT_MAX_BYTES
    except ValueError:
        return DEFAULT_MAX_BYTES


def _parse(raw):
    try:
        return json.loads(raw.decode("utf-8", errors="replace"))
    except Exception:
        return None


def _trace(mode, nbytes):
    tf = os.environ.get("ONION_TRANSCRIPT_TAIL_TRACE")
    if not tf:
        return
    try:
        with open(tf, "a", encoding="utf-8") as fh:
            fh.write("mode=%s bytes=%d\n" % (mode, nbytes))
    except Exception:
        pass


def _full(path, pred):
    rows = []
    for line in open(path, encoding="utf-8", errors="replace"):
        try:
            rows.append(json.loads(line))
        except Exception:
            continue
    start = 0
    for i, j in enumerate(rows):
        if pred(j):
            start = i
    return rows[start:]


def tail_until(path, pred, cap=None, full_on_cap=True):
    cap = max_bytes() if cap is None else cap
    size = os.path.getsize(path)
    got = []                 # linhas parseadas, do FIM para o começo
    pos = size
    carry = b""              # pedaço de linha que começou antes do bloco já lido
    read = 0
    with open(path, "rb") as fh:
        while pos > 0:
            if read >= cap:
                if not full_on_cap:      # quem pede o teto duro recebe o que leu, sem a linha pedida no início
                    _trace("cap", read)
                    got.reverse()
                    return got
                _trace("full", size)
                return _full(path, pred)
            n = min(BLOCK, pos, cap - read)   # o teto é em bytes, não em blocos
            pos -= n
            fh.seek(pos)
            buf = fh.read(n) + carry
            read += n
            parts = buf.split(b"\n")
            # a 1ª parte pode ser linha cortada pelo início do bloco: só é inteira no início do arquivo
            carry = parts[0] if pos > 0 else b""
            whole = parts[1:] if pos > 0 else parts
            for raw in reversed(whole):
                if not raw.strip():
                    continue
                j = _parse(raw)
                if j is None:
                    continue
                got.append(j)
                if pred(j):
                    _trace("tail", read)
                    got.reverse()
                    return got
    _trace("bof", read)
    got.reverse()
    return got


def is_tool_result(j):
    c = (j.get("message") or {}).get("content")
    return isinstance(c, list) and any(
        isinstance(x, dict) and x.get("type") == "tool_result" for x in c)


def is_turn_start(j):
    # `type == "user"` NÃO é "mensagem humana": tool_result também é row `user` (85% delas, medido).
    return j.get("type") == "user" and not is_tool_result(j)


def is_prompt(j):
    # O PEDIDO que abre o turno (SAC-987): row `user` que não é tool_result, não é isMeta (skill expandida, lembrete do
    # sistema no meio do turno) salvo a mensagem de outra sessão, não é o resumo da compactação e não é o «Stop hook
    # feedback» que o próprio Stop devolve. Parte do critério dos Stop hooks irmãos (stop-merge-command-precheck,
    # stop-baton-dispatch-guard), que ainda não tratam a compactação nem a mensagem de outra sessão; is_turn_start é
    # mais largo e cortaria o turno no meio quando uma skill entra como row `user`.
    # o resumo da compactação automática (isCompactSummary) também é row user não-meta e pode cair NO MEIO do turno
    # (medido pelo refutador do SAC-987 em transcripts reais): não abre turno, senão o texto anterior a ele fica sem juiz
    if j.get("type") != "user" or j.get("isCompactSummary") or is_tool_result(j):
        return False
    # a mensagem de OUTRA SESSÃO abre turno e chega como isMeta com origin.kind == "peer" (16 de 16 no transcript medido
    # em 08/12, refutador do delta do SAC-987); as demais isMeta (skill expandida, lembrete) têm origin vazio e ficam fora
    if j.get("isMeta"):
        o = j.get("origin")
        if not (isinstance(o, dict) and o.get("kind") in ("peer", "channel")):
            return False
    c = (j.get("message") or {}).get("content")
    if isinstance(c, list):
        c = "\n".join(x.get("text", "") for x in c if isinstance(x, dict) and x.get("type") == "text")
    return not str(c or "").lstrip().startswith("Stop hook feedback")


def turn_text(path, cap=None):
    # O texto da ÚLTIMA resposta com texto DO TURNO CORRENTE, ou "" se o turno não tem texto (SAC-987). Antes os dois
    # Stop hooks que julgam prosa liam tail_until(path, has_text): num turno só de ferramentas, a busca atravessava o
    # pedido e julgava o texto do turno ANTERIOR (barrava um turno pelo que outro escreveu). Agora a busca para no
    # que vier primeiro, de trás para frente: a resposta com texto ou o pedido que abriu o turno.
    rows = tail_until(path, lambda j: has_text(j) or is_prompt(j), cap)
    return assistant_text(rows[0]) if rows and has_text(rows[0]) else ""


def _text_parts(j):
    if j.get("type") != "assistant":
        return []
    return [c.get("text", "") for c in (j.get("message") or {}).get("content") or []
            if isinstance(c, dict) and c.get("type") == "text"]


def has_text(j):
    # resposta do assistente com ao menos um bloco de texto (mesmo vazio: era o critério de antes)
    return bool(_text_parts(j))


def assistant_text(j):
    return "\n".join(_text_parts(j))
