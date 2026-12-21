#!/usr/bin/env -S python3 -I
# baton_grant.py — a CONCESSÃO DE BATUTA digitada pelo maestro (SAC-671, MVP do SAC-630).
#
# ── A DOR (2026-12-02) ───────────────────────────────────────────────────────────────────────────────────────────
# Ordem do maestro, verbatim: «tem que ter alguma confirmação que eu faça (ligue ou informe) e libere para você
# automaticamente, quando eu quero e eu passo a batuta ou a batuta dourada tudo tem que ser seu, faze e arrumar».
# Até aqui o merge de guarda que só ele roda (o --maestro do ops/pr-merge-verified.sh, que o veto do MOAT barra na (core-only)
# linha da sessão) exigia a mão dele a cada PR, e o «pode rodar» vale para UM ato por 10 min. A batuta é a janela.
#
# ── O FLUXO ──────────────────────────────────────────────────────────────────────────────────────────────────────
#   1. CONCESSÃO: o maestro digita no prompt DAQUELA sessão, como mensagem inteira, «batuta dourada até 18h»,
#      «batuta até amanhã 9h», «batuta dourada por 4h» (hora de Brasília; ONION_MAESTRO_TZ troca). O hook
#      UserPromptSubmit (subcomando `hook`) grava <estado>/grant com início, fim, escopo, a sessão, o prompt_id e o
#      transcript. Teto de 24 h; sem prazo não concede. UMA CONCESSÃO POR SESSÃO (SAC-721): o arquivo é
#      <estado>/grants/<session_id>.json; a concessão nova da MESMA sessão substitui a dela, e nunca a de outra.
#   2. USO: o veto do MOAT (lib/moat-judge.py) chama `check` e deixa passar o --maestro do merge verificado, na forma
#      do escopo, enquanto a concessão vale PARA AQUELA SESSÃO e o transcript prova que a frase foi digitada por
#      humano (origin.kind=human, promptSource typed|queued). Cada uso vai ao diário <estado>/acts.tsv (`use`).
#   3. REVOGAÇÃO: «solta a batuta» apaga SÓ a concessão da sessão que digitou (e o legado dela), ou o prazo vencido.
#
# ── POR SESSÃO (SAC-721, 2026-12-03) ─────────────────────────────────────────────────────────────────────────────
# Até aqui a concessão morava num arquivo único da máquina (<estado>/grant). Em 03/12, às 19:11 UTC, a frase digitada
# na sessão do hub (outro repo, outra conta do Claude, mesmo usuário Unix e mesmo estado) sobrescreveu a do core, e o
# merge do #1828 foi negado com «a batuta está com outra sessão»; digitada de novo no core, o hub perdeu. O padrão de
# mercado é o registro por sessão: o sudo guarda um timestamp por sessão de terminal (timestamp_type=tty, o padrão do
# sudoers_timestamp(5)), e o Kubernetes tem um Lease por nó. Aqui, a chave é o session_id (já validado como nome seguro).
# LEGADO: o <estado>/grant antigo segue LIDO como a concessão da sessão que ele mesmo nomeia (session_id dentro dele),
# sem cópia: adotante com o motor antigo ainda revoga apagando esse arquivo, e uma cópia sobreviveria à revogação dele.
# Ele se dissolve quando a sessão dona concede de novo ou solta a batuta, ou quando vence (o hook poda os vencidos).
# CONVIVÊNCIA COM O MOTOR ANTIGO (até o adotante atualizar; refutador isolado de 2026-12-04, item 3): (a) o motor
# antigo de OUTRA sessão ainda grava e apaga o grant legado, então ele pode tirar a concessão LEGADA de uma sessão
# (falha fechada: perde quem não reconcedeu no motor novo; a concessão em grants/ ele não enxerga); (b) «solta a batuta»
# digitada numa sessão que roda o motor ANTIGO não apaga o grants/<sid>.json que o motor novo gravou para ela, e isso
# NÃO tem cura em código sem um marcador que o motor antigo respeite: é RESÍDUO CONHECIDO até não haver motor antigo no
# checkout do core (2ª passada do refutador, 2026-12-04). Enquanto o checkout roda o motor antigo, o veto do MOAT fecha
# (ele só consulta o motor byte a byte igual ao da main); o risco é o checkout voltar ao motor novo dentro do prazo, e
# a concessão «solta» voltar a valer. O hook novo cobre só o caso VIZINHO: a sessão RECONCEDEU no motor antigo (legado
# da mesma sessão mais novo que o grants/<sid>.json), e então o arquivo novo cai e vale o legado.
#   4. PROTEÇÃO: a sessão não escreve no <estado>: Bash pelo MOAT (linha `deploy path` do ops/moat-targets.tsv) (core-only)
#      e Write/Edit/NotebookEdit pelo pretooluse-baton-grant-guard.sh. Mensagem de par, sinal de campainha e saída de
#      ferramenta não passam pelo UserPromptSubmit; o que chega com moldura de outra sessão é recusado no texto, e o
#      transcript é a segunda conferência.
#
# ── HONESTIDADE (o teto, no topo de propósito) ───────────────────────────────────────────────────────────────────
# Camada de CONFORMIDADE, NÃO fronteira de segurança: no mesmo usuário Unix o agente pode, por caminho que os vetos não
# leem (python, script em arquivo), escrever a concessão E forjar a entrada do transcript. O que a camada impede é a
# sessão se autoconceder por engano ou por mensagem de outra sessão. A fronteira real é a porta F0 da cadeia de
# delegação (D_DELEGATION_CHAIN_AUTONOMY_1202): a sessão sai do uid do maestro (conta onion-agent), e o estado da
# concessão fica numa conta que ela não escreve. Também é teto o TMUX: a sessão que DIGITA a frase no próprio painel
# (send-keys, e dezenas de outras formas: new-window com comando, set-hook, bind-key, -C) produz uma entrada
# origin.kind=human igual à do maestro; o veto do MOAT pega as formas óbvias, não todas. Antes da F0, o fator fora de
# banda (código de uso único no celular, SAC-630) é a fronteira para isso.
# Este MVP é o degrau ANTERIOR à F0.
#
# Uso:
#   baton_grant.py hook                  < payload UserPromptSubmit (stdout: JSON additionalContext; exit 0 sempre)
#   baton_grant.py check --session SID   exit 0 viva (imprime o resumo) · 1 não há ou não vale (imprime o porquê)
#   baton_grant.py use --session SID --cmd TEXTO   grava o uso no diário; exit 1 se não gravou (o veto fecha)
#   baton_grant.py parse "frase" [--now EPOCH]     a leitura da frase, para a bancada
# Estado: ${XDG_STATE_HOME:-~/.local/state}/onion/baton (modo 700): grants/<session_id>.json (0600), o legado grant
# (só lido, apagado pela sessão dona) e acts.tsv (o diário).
import hashlib
import json
import os
import re
import sys
import time
import unicodedata

SCHEMA = "onion.baton-grant/1"
MAX_S = 24 * 3600
SCOPE = ["merge-guard-core-verified"]
SCOPE_TEXT = ("merge de guarda nos PRs do core pelo caminho verificado (bash ops/pr-merge-verified.sh <N> --maestro --baton), "  # (core-only)
              "fora o PR que muda a catraca ou a própria batuta")
HUMAN_PROMPT_SOURCES = {"typed", "queued"}
FOREIGN_MARKERS = ("<cross-session-message", "<system-reminder", "<task-notification", "<teammate-message", "<channel",
                   "<<<untrusted")
MIDTURN_SKEW_S = 30
TOP_SKEW_S = 120      # a entrada de topo nasce no envio, segundos antes do hook: uma frase ANTIGA não sustenta concessão nova
REVOKE = {"solta a batuta"}
_H = r"([01]?[0-9]|2[0-3])(?:h|:|h(?=[0-5][0-9]))([0-5][0-9])?(?:h|min)?"
_UNTIL_RE = re.compile(r"batuta( dourada)? at[eé] (?:(hoje|amanh[aã]) )?(?:[aà]s )?%s" % _H)
_FOR_RE = re.compile(r"batuta( dourada)? por ([1-9][0-9]?) ?(h|hora|horas|min|minutos)")


def state_dir():
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.path.join(base, "onion", "baton")


def legacy_path():
    """o arquivo único de antes do SAC-721: lido como a concessão da sessão que ele nomeia, nunca mais escrito."""
    return os.path.join(state_dir(), "grant")


def grants_dir():
    return os.path.join(state_dir(), "grants")


def grant_file(sid):
    return os.path.join(grants_dir(), sid + ".json")


def _read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def legacy_of(sid):
    """-> a concessão legada se ela é DESTA sessão; None se não há ou é de outra."""
    g = _read_json(legacy_path())
    return g if isinstance(g, dict) and g.get("session_id") == sid else None


def _unlink(path):
    try:
        os.unlink(path)
        return True
    except FileNotFoundError:
        return False


def prune_expired(now):
    """apaga concessões VENCIDAS (de qualquer sessão: vencida não vale para ninguém); a viva de outra sessão fica."""
    paths = [legacy_path()]
    try:
        paths += [os.path.join(grants_dir(), n) for n in os.listdir(grants_dir()) if n.endswith(".json")]
    except OSError:
        pass
    for p in paths:
        # o arquivo lido tem de ser o MESMO na hora de apagar (inode e mtime): a outra sessão que reconcede no meio
        # troca o arquivo por os.replace, e a poda não leva a concessão nova (refutador isolado de 2026-12-04, item 1)
        try:
            st = os.lstat(p)
            g = _read_json(p)
            if isinstance(g, dict) and parse_utc(g["end"]) <= now:
                st2 = os.lstat(p)
                if (st2.st_ino, st2.st_mtime_ns) == (st.st_ino, st.st_mtime_ns):
                    _unlink(p)
        except (KeyError, TypeError, ValueError, OSError):
            continue


def diary_path():
    return os.path.join(state_dir(), "acts.tsv")


def projects_root():
    base = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.join(os.path.expanduser("~"), ".claude")
    return os.path.realpath(os.path.join(base, "projects"))


def utc(ts):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(ts))


def parse_utc(s):
    import calendar
    return calendar.timegm(time.strptime(s, "%Y-%m-%dT%H:%M:%SZ"))


def norm_phrase(s):
    return re.sub(r"\s+", " ", unicodedata.normalize("NFC", s or "")).strip().casefold().rstrip(".!").strip()


def digest(obj):
    body = {k: v for k, v in obj.items() if k != "hash"}
    return hashlib.sha256(json.dumps(body, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()).hexdigest()


def _tz():
    from zoneinfo import ZoneInfo
    return ZoneInfo(os.environ.get("ONION_MAESTRO_TZ") or "America/Sao_Paulo")


def parse(text, now):
    """-> ("grant", kind, end_epoch) · ("revoke",) · ("refuse", porquê) · None (a frase não é de batuta: silêncio)."""
    if any(m in (text or "").casefold() for m in FOREIGN_MARKERS):
        return ("refuse", "mensagem com moldura de outra sessão, de sinal ou do sistema nunca concede batuta") \
            if "batuta" in (text or "").casefold() else None
    t = norm_phrase(text)
    if t in REVOKE:
        return ("revoke",)
    if not (t.startswith("batuta") and len(t) <= 60):
        return None                                   # «a batuta está com quem?» no meio da conversa: silêncio
    m = _FOR_RE.fullmatch(t)
    if m:
        n = int(m.group(2))
        secs = n * 3600 if m.group(3).startswith("h") else n * 60
        if secs > MAX_S:
            return ("refuse", "prazo acima do teto de 24 h")
        return ("grant", "batuta dourada" if m.group(1) else "batuta", now + secs)
    m = _UNTIL_RE.fullmatch(t)
    if m:
        import datetime
        try:
            tz = _tz()
        except Exception:
            return ("refuse", "não li o fuso do maestro (%s): use a forma «por Nh»" % (os.environ.get("ONION_MAESTRO_TZ") or "America/Sao_Paulo"))
        loc = datetime.datetime.fromtimestamp(now, tz)
        day, hh, mm = m.group(2), int(m.group(3)), int(m.group(4) or 0)
        end = loc.replace(hour=hh, minute=mm, second=0, microsecond=0)
        if day and day.startswith("amanh"):
            end = end + datetime.timedelta(days=1)
        elif not day and end.timestamp() <= now:
            end = end + datetime.timedelta(days=1)    # «até 9h» dito às 22h é amanhã às 9h
        e = int(end.timestamp())
        if e <= now:
            return ("refuse", "o prazo (%s) já passou" % end.strftime("%d/%m %H:%M"))
        if e - now > MAX_S:
            return ("refuse", "prazo acima do teto de 24 h (%s)" % end.strftime("%d/%m %H:%M"))
        return ("grant", "batuta dourada" if m.group(1) else "batuta", e)
    return ("refuse", "sem prazo reconhecido, a batuta não se concede. Formas: «batuta dourada até 18h», "
                      "«batuta até amanhã 9h», «batuta dourada por 4h» (teto de 24 h), como mensagem inteira")


def local_hm(ts):
    try:
        import datetime
        return datetime.datetime.fromtimestamp(ts, _tz()).strftime("%d/%m %H:%M")
    except Exception:
        return utc(ts)


def diary(event, sid, ghash, until, detail):
    """Uma linha por evento: utc · evento · sessão · concessão · até · detalhe. Devolve False se não gravou."""
    try:
        os.makedirs(state_dir(), mode=0o700, exist_ok=True)
        os.chmod(state_dir(), 0o700)
        clean = lambda s: " ".join(str(s).split())[:400]
        fd = os.open(diary_path(), os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
        with os.fdopen(fd, "a", encoding="utf-8") as f:
            f.write("\t".join(clean(x) for x in (utc(time.time()), event, sid or "-", (ghash or "-")[:12], until or "-", detail)) + "\n")
        return True
    except OSError:
        return False


def say(msg):
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": msg}}, ensure_ascii=True))


def pulse_state_dir():
    """O estado do pulso e do hook de fim de turno (BATON_STATE_DIR, senão o mesmo da batuta)."""
    return os.environ.get("BATON_STATE_DIR") or state_dir()


def mark_grant_pulse(sid, now):
    """SAC-1580: a concessão exige o pulso completo. Medido em 21/12: 6 gates pesados juntos na VPS, a carga entre 17 e 37,
    o notebook livre, e ninguém mediu na concessão. Este motor SÓ grava o marcador grant-pulse-<sessão>.tsv (epoch, pid «-»,
    saída) no estado do pulso; quem dispara o pulso em fundo é o hook UserPromptSubmit pelo .claude/hooks/lib/grant_pulse_kick.py
    (fora daqui de propósito: o que este motor executa é fecho do veto do MOAT, REGRA 117, e o pulso não precisa ser guarda).
    A barra (7) do hook de fim de turno lê o marcador: turno com concessão e sem carimbo do pulso não encerra. Devolve a
    frase para a additionalContext; falha ao gravar é dita e não desfaz a concessão."""
    sd = pulse_state_dir()
    out, marker = os.path.join(sd, "grant-pulse-%s.out" % sid), os.path.join(sd, "grant-pulse-%s.tsv" % sid)
    try:
        os.makedirs(sd, mode=0o700, exist_ok=True)
        fd = os.open(marker, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write("%d\t-\t%s\n" % (now, out))
    except OSError as e:
        return "pulso da concessão: marcador NÃO gravado (%s); rode o /meta:baton neste turno." % e
    return ("a concessão dispara o pulso completo em fundo (saída %s): leia a saída ao terminar e cumpra as linhas de ação "
            "(DESPACHAR, DRENAR, OFFLOAD, REALOCAR) neste turno; o fim do turno cobra o carimbo do pulso." % out)


def cmd_hook(_argv):
    try:
        payload = json.loads(sys.stdin.read() or "{}")
    except (ValueError, OSError):
        return 0
    prompt = payload.get("prompt") if isinstance(payload, dict) else None
    if not isinstance(prompt, str):
        return 0
    now = int(time.time())
    p = parse(prompt, now)
    if p is None:
        return 0
    sid = str(payload.get("session_id") or "")
    if not re.fullmatch(r"[A-Za-z0-9_-]{8,128}", sid):
        say("✗ batuta não concedida: o payload do hook não trouxe a sessão.")
        return 0
    lg = legacy_of(sid)
    if lg is not None:
        try:
            if os.lstat(legacy_path()).st_mtime_ns > os.lstat(grant_file(sid)).st_mtime_ns:
                _unlink(grant_file(sid))                 # a sessão voltou ao motor antigo depois: a concessão nova é velha
        except OSError:
            pass
    if p[0] == "revoke":
        # SÓ a desta sessão (SAC-721): a concessão nova e, se o legado for dela, o legado; a de outra sessão fica
        g = _read_json(grant_file(sid))
        _unlink(grant_file(sid))
        lg = legacy_of(sid)
        if lg is not None:
            _unlink(legacy_path())
        g = g if isinstance(g, dict) else lg
        diary("revoke", sid, (g or {}).get("hash"), (g or {}).get("end"), "solta a batuta")
        say("✓ batuta solta: o --maestro volta a ser só do maestro." if g else "batuta solta (não havia concessão viva).")
        return 0
    if p[0] == "refuse":
        diary("refused", sid, None, None, p[1])
        say("✗ batuta não concedida: %s." % p[1])
        return 0
    _, kind, end = p
    g = {"schema": SCHEMA, "kind": kind, "scope": SCOPE, "session_id": sid, "start": utc(now), "end": utc(end),
         "prompt_id": str(payload.get("prompt_id") or ""), "transcript_path": str(payload.get("transcript_path") or ""),
         "phrase": norm_phrase(prompt)}
    if not g["prompt_id"] or not g["transcript_path"]:
        say("✗ batuta não concedida (falha fechada): o payload não trouxe prompt_id e transcript_path.")
        return 0
    g["hash"] = digest(g)
    try:
        os.makedirs(state_dir(), mode=0o700, exist_ok=True)
        os.chmod(state_dir(), 0o700)
        if os.path.islink(grants_dir()):
            raise OSError("a pasta das concessões é symlink")
        os.makedirs(grants_dir(), mode=0o700, exist_ok=True)
        os.chmod(grants_dir(), 0o700)
        tmp = "%s.%d.tmp" % (grant_file(sid), os.getpid())
        _unlink(tmp)                                     # sobra de um hook morto com o mesmo pid
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(g, f, ensure_ascii=False, sort_keys=True, indent=1)
        os.replace(tmp, grant_file(sid))
    except OSError as e:
        say("✗ batuta não concedida (falha fechada): %s." % e)
        return 0
    if legacy_of(sid) is not None:
        _unlink(legacy_path())                           # o legado DESTA sessão se dissolve na concessão nova
    prune_expired(now)
    diary("grant", sid, g["hash"], g["end"], "%s · %s" % (kind, g["phrase"]))
    say("✓ %s concedida a ESTA sessão até %s (hora do maestro; %s UTC). Escopo: %s. Cada uso vai ao diário %s. "
        "Revoga: «solta a batuta», ou o prazo. Vale se o maestro DIGITOU a frase: o veto confere no transcript a cada uso. %s"
        % (kind, local_hm(end), g["end"][11:16], SCOPE_TEXT, diary_path(), mark_grant_pulse(sid, now)))
    return 0


def _text(c):
    if isinstance(c, str):
        return c
    return "".join(x.get("text", "") for x in (c or []) if isinstance(x, dict) and x.get("type") == "text")


def transcript_human(g):
    """Acha a frase da concessão no transcript (topo ou meio do turno, como o one_touch.py) e julga a origem."""
    tp = os.path.realpath(g.get("transcript_path", ""))
    root = projects_root()
    if not tp.startswith(root + os.sep) or os.path.basename(tp) != g["session_id"] + ".jsonl":
        raise LookupError("o transcript da concessão não é o desta sessão em %s" % root)
    pid, phrase = g.get("prompt_id", ""), g.get("phrase", "")
    granted = parse_utc(g["start"])
    cands, cur = [], None
    with open(tp, encoding="utf-8", errors="replace") as f:
        for line in f:
            if pid not in line and '"queued_command"' not in line and '"promptId"' not in line:
                continue
            try:
                e = json.loads(line)
            except (ValueError, RecursionError):
                continue
            if not isinstance(e, dict) or e.get("isSidechain"):
                continue
            if e.get("type") == "user" and e.get("promptId"):
                m = e.get("message")
                c = m.get("content") if isinstance(m, dict) else None
                if isinstance(c, list) and c and all(isinstance(x, dict) and x.get("type") == "tool_result" for x in c):
                    continue
                cur = e.get("promptId")
                if cur == pid and norm_phrase(_text(c)) == phrase:
                    try:
                        when = parse_utc(str(e.get("timestamp", ""))[:19] + "Z")
                    except ValueError:
                        continue
                    if abs(when - granted) > TOP_SKEW_S:
                        continue                          # a frase de outra hora (batuta antiga, já solta) não vale de novo
                    cands.append({"origin": e.get("origin"), "promptSource": e.get("promptSource"), "isMeta": e.get("isMeta"), "form": "topo"})
                continue
            if e.get("type") != "attachment" or cur != pid:
                continue
            a = e.get("attachment")
            if not isinstance(a, dict) or a.get("type") != "queued_command" or norm_phrase(a.get("prompt") if isinstance(a.get("prompt"), str) else "") != phrase:
                continue
            try:
                when = parse_utc(str(e.get("timestamp", ""))[:19] + "Z")
            except ValueError:
                continue
            if abs(when - granted) > MIDTURN_SKEW_S:
                continue
            ps = a.get("promptSource", e.get("promptSource"))
            human_turn = a.get("humanTurn") is True and a.get("commandMode") == "prompt"
            cands.append({"origin": a.get("origin"), "promptSource": (("queued" if ps is None else ps) if human_turn else None),
                          "isMeta": e.get("isMeta") or a.get("isMeta"), "form": "meio do turno"})
    if not cands:
        raise LookupError("a frase da concessão (prompt_id %s) não está no transcript" % pid[:8])
    for found in cands:
        o = found.get("origin") or {}
        if isinstance(o, dict) and o.get("kind") == "human" and found.get("promptSource") in HUMAN_PROMPT_SOURCES and not found.get("isMeta"):
            return found["form"]
    f0 = cands[0]
    o = f0.get("origin") or {}
    raise LookupError("a frase da concessão não é humano digitado (origin.kind=%s, promptSource=%s): mensagem de par ou sugestão aceita nunca concede"
                      % (o.get("kind") if isinstance(o, dict) else "?", f0.get("promptSource")))


def single_link(path):
    """Hardlink do estado é outro nome escrevível do mesmo arquivo (refutador isolado de 2026-12-02): recusa."""
    try:
        return os.lstat(path).st_nlink <= 1 and not os.path.islink(path)
    except FileNotFoundError:
        return True


def live(sid):
    """-> (concessão, '') se vale para a sessão `sid` agora; (None, porquê) se não."""
    if not re.fullmatch(r"[A-Za-z0-9_-]{8,128}", sid or ""):
        return None, "sem a sessão (ONION_SESSION_ID) não há batuta a conferir"
    if not single_link(grant_file(sid)) or not single_link(legacy_path()) or not single_link(diary_path()) \
            or os.path.islink(state_dir()) or os.path.islink(grants_dir()):
        return None, "o estado da batuta tem link (hardlink ou symlink): fechado até o maestro conferir"
    path = grant_file(sid)
    if not os.path.exists(path) and legacy_of(sid) is not None:
        path = legacy_path()                             # o legado desta sessão, lido como a concessão dela (SAC-721)
    try:
        with open(path, encoding="utf-8") as f:
            g = json.load(f)
    except FileNotFoundError:
        return None, "não há batuta concedida a esta sessão (o maestro digita nela, por exemplo, «batuta dourada por 4h»)"
    except (OSError, ValueError) as e:
        return None, "concessão ilegível (%s)" % type(e).__name__
    try:
        if not isinstance(g, dict) or g.get("schema") != SCHEMA or g.get("hash") != digest(g):
            return None, "a concessão não confere (esquema ou hash)"
        if g.get("scope") != SCOPE:
            return None, "a concessão traz escopo que este veto não conhece"
        if g.get("session_id") != sid:
            return None, "a batuta está com outra sessão"
        now = time.time()
        start, end = parse_utc(g["start"]), parse_utc(g["end"])
        if end - start > MAX_S or start > now + 60:
            return None, "a concessão passa do teto de 24 h ou começa no futuro"
        if now >= end:
            return None, "a batuta venceu em %s UTC" % g["end"][11:16]
        transcript_human(g)
    except (LookupError, KeyError, TypeError, ValueError, OSError) as e:
        return None, str(e)
    return g, ""


def _arg(argv, name):
    return argv[argv.index(name) + 1] if name in argv and argv.index(name) + 1 < len(argv) else ""


def cmd_check(argv):
    g, why = live(_arg(argv, "--session"))
    if not g:
        print(why)
        return 1
    print("%s até %s UTC (%s)" % (g["kind"], g["end"], g["hash"][:12]))
    return 0


def cmd_use(argv):
    sid = _arg(argv, "--session")
    g, why = live(sid)
    if not g:
        print(why)
        return 1
    return 0 if diary("use", sid, g["hash"], g["end"], _arg(argv, "--cmd")) else 1


def cmd_parse(argv):
    now = int(_arg(argv, "--now") or time.time())
    print(json.dumps(parse(argv[0] if argv else "", now), ensure_ascii=False))
    return 0


def main(argv):
    cmds = {"hook": cmd_hook, "check": cmd_check, "use": cmd_use, "parse": cmd_parse}
    if len(argv) < 2 or argv[1] not in cmds:
        print("uso: baton_grant.py {hook|check|use|parse} …", file=sys.stderr)
        return 2
    if argv[1] == "hook":
        try:
            return cmd_hook(argv[2:]) or 0
        except Exception as e:  # o hook nunca derruba o turno; falha fechada = não concede
            say("✗ batuta não concedida (falha fechada do hook): %s" % type(e).__name__)
            return 0
    return cmds[argv[1]](argv[2:])


if __name__ == "__main__":
    sys.exit(main(sys.argv))
