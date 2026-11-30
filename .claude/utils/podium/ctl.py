"""`podium ctl`: os olhos e as mãos da Mestra (RFC-0006 §15, F10.1), também úteis à mão no terminal.

Fala com o servidor local do Pódio. Na sessão Mestra (PODIUM_SLOT=mestra) usa o token DELA, e o servidor
aplica as regras dela; fora dela, usa o token do maestro com o ator `terminal`. A saída é texto curto,
pensado para um modelo ler: o que espera quem, há quanto tempo e o que falta.
"""
from __future__ import annotations

import argparse
import json
import os
import sys
sys.dont_write_bytecode = True  # rodar o Pódio não suja a árvore do repositório com __pycache__
import time
import urllib.error
import urllib.request
from pathlib import Path

GROUPS = (("wait", "Esperando você"), ("watch", "Acompanhando em segundo plano"), ("work", "Trabalhando"),
          ("parked", "Estacionadas"))


class CtlError(Exception):
    pass


class Client:
    def __init__(self, repo: Path):
        state = Path(repo) / ".claude" / "podium"
        try:
            info = json.loads((state / "server.json").read_text())
        except (OSError, ValueError):
            raise CtlError("o Pódio não está no ar neste repositório (sem server.json)") from None
        self.port = int(info["port"])
        self.is_mestra = os.environ.get("PODIUM_SLOT", "").startswith("mestra")  # a Mestra e as ajudantes dela
        tok = state / ("mestra-token" if self.is_mestra else "token")
        try:
            self.token = tok.read_text().strip()
        except OSError:
            raise CtlError(f"sem o token em {tok}") from None

    def call(self, method: str, path: str, body: dict | None = None):
        url = f"http://127.0.0.1:{self.port}{path}"
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(url, data=data, method=method)
        req.add_header("Host", f"127.0.0.1:{self.port}")
        req.add_header("X-Podium-Token", self.token)
        if not self.is_mestra:
            req.add_header("X-Podium-Actor", "terminal")
        if method != "GET":
            req.add_header("Origin", f"http://127.0.0.1:{self.port}")
            req.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return json.loads(r.read() or b"{}")
        except urllib.error.HTTPError as e:
            try:
                msg = json.loads(e.read()).get("error")
            except ValueError:
                msg = None
            raise CtlError(msg or f"HTTP {e.code}") from None
        except urllib.error.URLError as e:
            raise CtlError(f"o Pódio não respondeu na porta {self.port} ({e.reason})") from None


# --- formatação ---------------------------------------------------------------------------------
def _ago(ts) -> str:
    if not ts:
        return ""
    m = int((time.time() - ts) // 60)
    return "agora" if m < 1 else f"{m} min" if m < 60 else f"{m // 60} h {m % 60} min"


def _clip(s, n: int) -> str:
    s = " ".join(str(s or "").split())
    return s if len(s) <= n else s[: n - 1] + "…"


def _group_of(s: dict) -> str | None:
    if s.get("state") == "ended":
        return None
    if s.get("parked"):
        return "parked"
    if s.get("state") in ("waiting_reply", "waiting_permission", "waiting_question"):
        return "watch" if s.get("state") == "waiting_reply" and s.get("background") else "wait"
    return "work"


def _kind(s: dict) -> str:
    st = s.get("state")
    if st == "waiting_permission":
        return "Permissão"
    if st == "waiting_question":
        return "Pergunta"
    if st == "waiting_reply":
        return (s.get("wait_kind") or {}).get("label") or "Resposta"
    return "Trabalhando" if st == "working" else st or "?"


def fmt_delegation(d: dict | None, sessions: list[dict]) -> str:
    if not d or not d.get("active"):
        return ""
    names = {s["session_id"]: s.get("slot") or s["session_id"][:8] for s in sessions}
    until = "sem prazo" if d.get("until") is None else "até " + time.strftime("%H:%M", time.localtime(d["until"]))
    who = "todas as sessões (inclusive as novas)" if d.get("all") else ", ".join(names.get(s, s[:8]) for s in d["sids"])
    return f"MERGES DELEGADOS pelo maestro, {until}: {who}"


def fmt_status(snap: dict, mview: dict) -> str:
    allsess = [s for s in snap.get("sessions", []) if not (s.get("slot") or "").startswith("mestra")]
    sessions = [s for s in allsess if s.get("state") != "ended"]
    ended = len(allsess) - len(sessions)
    blocked = {sid for sid, v in (mview.get("sessions") or {}).items() if v.get("blocked")}
    handsoff = {sid for sid, v in (mview.get("sessions") or {}).items() if v.get("hands_off_min")}
    out = [f"Pódio · {len(sessions)} sessões abertas" + (f" · {ended} encerradas" if ended else "")
           + (" · MESTRA PAUSADA" if mview.get("paused") else "")]
    h = snap.get("health") or {}
    if h:
        lv = h.get("level", 0)
        out.append(f"Máquina: nível {lv} ({'ok' if lv == 0 else 'APERTADA' if lv == 1 else 'CRÍTICA'})"
                   + (f" · memória {h.get('mem_pct')}%" if h.get("mem_pct") is not None else "")
                   + (f" · carga {h.get('load1')}" if h.get("load1") is not None else ""))
    props = mview.get("proposals") or []
    if props:
        out.append("Propostas de trabalho esperando o maestro: " + ", ".join(f"{p['task_id']} ({_clip(p['title'], 40)})" for p in props))
    deleg = fmt_delegation(snap.get("delegation"), allsess)
    if deleg:
        out.append(deleg)
    if not sessions:
        out.append("Nenhuma sessão aberta: nada esperando o maestro.")
    for key, title in GROUPS:
        rows = [s for s in sessions if _group_of(s) == key]
        if not rows:
            continue
        rows.sort(key=lambda s: s.get("state_since") or 0)
        out.append(f"\n{title} ({len(rows)})")
        for s in rows:
            tags = []
            if s["session_id"] in blocked:
                tags.append("FORA DA MESTRA")
            if s["session_id"] in handsoff:
                tags.append("maestro mexendo")
            mv = (mview.get("sessions") or {}).get(s["session_id"]) or {}
            if mv.get("ask"):
                tags.append("AJUDANTE CUIDANDO")
            if any(e.get("sid") == s["session_id"] for e in mview.get("escalations") or []):
                tags.append("escalada aberta")
            if s.get("readonly"):
                tags.append("só leitura")
            head = f"- [{s.get('slot') or s['session_id'][:8]}] {_kind(s)} · {_ago(s.get('state_since'))} · {_clip(s.get('title'), 60)}"
            out.append(head + (f" ({', '.join(tags)})" if tags else ""))
            if s.get("where"):
                out.append(f"    {_clip(s['where'], 220)}")
            for b in (s.get("background") or [])[:2]:
                out.append(f"    ⟳ {b.get('name') or ''} {_clip(b.get('summary'), 100)}")
    esc = mview.get("escalations") or []
    if esc:
        out.append(f"\nEscaladas ao maestro, ainda abertas ({len(esc)}): " +
                   ", ".join(_clip(e.get("summary"), 50) for e in esc))
    return "\n".join(out)


def fmt_card(c: dict, mstat: dict | None) -> str:
    out = [f"{c.get('title') or '(sem título)'} [{c.get('slot') or c.get('session_id')}]",
           f"estado: {_kind(c)} há {_ago(c.get('state_since'))}" + (" · só leitura" if c.get("readonly") else "")]
    wl = c.get("worklog") or {}
    g = c.get("git") or {}
    bits = []
    if g.get("branch"):
        bits.append(f"branch {g['branch']}")
    if (c.get("where_dir") or {}).get("worktree"):
        bits.append(f"worktree {c['where_dir']['worktree']}")
    if wl.get("clickup"):
        bits.append(f"task {wl['clickup'].get('id')}")
    if c.get("recent_prs"):
        bits.append("PRs " + " ".join("#" + str(p.get("number")) for p in c["recent_prs"]))
    if bits:
        out.append(" · ".join(bits))
    if mstat and mstat.get("blocked"):
        out.append(f"FORA DA MESTRA: {mstat['blocked'].get('reason')} (volta quando o maestro responder)")
    if mstat and mstat.get("hands_off_min"):
        out.append(f"O maestro mexeu nela: espere mais {mstat['hands_off_min']} min")
    if mstat and mstat.get("ask"):
        ask = mstat["ask"]
        out.append(f"PEDIDO DO MAESTRO EM ANDAMENTO ({ask.get('mode')}, {_ago(ask.get('ts'))})"
                   + (f": {ask['note']}" if ask.get("note") else ""))
    if mstat and mstat.get("last"):
        out.append(f"Sua última mensagem a ela ({_ago(mstat['last'].get('ts'))}): {_clip(mstat['last'].get('text'), 160)}")
    if (c.get("recap") or {}).get("text"):
        out.append(f"\nOnde estamos (recap): {_clip(c['recap']['text'], 600)}")
    if (c.get("first_prompt") or {}).get("text"):
        out.append(f"\nPedido original: {_clip(c['first_prompt']['text'], 500)}")
    if (c.get("last_prompt") or {}).get("text"):
        out.append(f"\nÚltimo pedido: {_clip(c['last_prompt']['text'], 500)}")
    texts = c.get("turn_texts") or []
    if texts:
        out.append("\nResposta (turno atual):\n" + "\n---\n".join(str(t.get("text") if isinstance(t, dict) else t)[:3000]
                                                         for t in texts[-3:]))
    elif (c.get("last_answer") or {}).get("text"):
        out.append("\nÚltima resposta:\n" + c["last_answer"]["text"][:6000])
    p = c.get("pending") or {}
    if p.get("kind") == "question":
        for qi, q in enumerate(((p.get("tool_input") or {}).get("questions")) or []):
            out.append(f"\nPERGUNTA ABERTA{' ' + str(qi + 1) if qi else ''}: {q.get('question')}")
            for i, o in enumerate(q.get("options") or [], 1):
                out.append(f"  {i}. {o.get('label')}: {_clip(o.get('description'), 200)}")
            out.append("  (uma parte: answer <sessão> <número> | answer <sessão> \"texto\"; várias partes ou múltipla escolha: "
                       "answer <sessão> '[{\"option\":1},{\"options\":[1,3]},{\"text\":\"…\"}]', na ordem das perguntas)")
    elif p.get("kind") == "permission":
        out.append(f"\nPEDIDO DE PERMISSÃO: {p.get('tool_name')} {_clip(json.dumps(p.get('tool_input'), ensure_ascii=False), 400)}"
                   "\n  (permissão é do maestro: escale com podium ctl escalate)")
    for b in c.get("background") or []:
        out.append(f"⟳ em segundo plano: {b.get('name') or ''} {_clip(b.get('summary'), 160)} (há {_ago(b.get('since'))})")
    return "\n".join(out)


STATE_PT = {"pending": "na fila", "merged": "mergeado", "waiting_report": "mergeado; sessão acompanhando a pipeline",
            "done": "em produção e finalizado", "failed": "FALHOU"}


def fmt_esteira(b: dict | None) -> str:
    if not b:
        return "Nenhum lote."
    st = {"proposed": "PROPOSTO, esperando a aprovação do maestro", "running": "RODANDO", "halted": "PAROU",
          "done": "CONCLUÍDO", "cancelled": "CANCELADO"}.get(b["status"], b["status"])
    out = [f"Lote {b['id']}: {st}"]
    if b.get("halt"):
        out.append(f"Motivo: {b['halt'].get('reason')}")
    for i, it in enumerate(b.get("items", []), 1):
        twin = f" + gêmea #{it['twin']['pr']} (develop, {STATE_PT.get(it['twin']['state'], it['twin']['state'])})" if it.get("twin") else ""
        out.append(f"{i}. #{it['pr']} {it['base']} {it['sha'][:7]} · {_clip(it.get('title'), 60)} · "
                   f"{STATE_PT.get(it['state'], it['state'])}{twin}" + (f" · {it['note']}" if it.get("note") else ""))
    return "\n".join(out)


def fmt_livro(s: dict, events: list[dict]) -> str:
    ag = s.get("agreement") or {}
    out = [f"Livro de decisões de {s.get('day')}",
           f"- Escaladas: {s.get('escalations', 0)}; decididas pelo maestro: {s.get('decisions', 0)}",
           f"- Sua recomendação bateu com a escolha dele: {ag.get('agreed', 0)} de {ag.get('judged', 0)}"
           + "".join(f"\n    · {k}: {v['agreed']} de {v['judged']}" for k, v in (ag.get("by_kind") or {}).items()),
           f"- Rotina resolvida sozinha: {s.get('routine', 0)}; recusas do servidor: {s.get('refused', 0)} (laços: {s.get('blocked', 0)})",
           f"- Esteira: {s['esteira']['merged']} mergeados, {s['esteira']['halted']} paradas" if s.get("esteira") else "",
           f"- Tempo de resposta do maestro (mediana): {round(s['median_response_s'] / 60, 1)} min" if s.get("median_response_s") else ""]
    if s.get("missed_routine"):
        out.append("\nRotina perdida (escaladas que o maestro respondeu com um simples 'pode seguir'):")
        out += [f"- {m.get('title')}: \"{m.get('chosen')}\"" for m in s["missed_routine"]]
    disagree = [e for e in events if e.get("kind") == "decision" and e.get("agreed") is False]
    if disagree:
        out.append("\nO maestro escolheu diferente da sua recomendação:")
        out += [f"- {e.get('title')}: você recomendou a opção {e['recommend'] + 1}, ele escolheu \"{e.get('chosen_text')}\"" for e in disagree]
    if s.get("corrections"):
        out.append("\nO que o maestro te disse direto (correções, ordens, regras novas):")
        out += [f"- {time.strftime('%H:%M', time.localtime(c['ts']))}: {_clip(c.get('text'), 400)}" for c in s["corrections"]]
    return "\n".join(x for x in out if x)


def fmt_log(rows: list[dict]) -> str:
    if not rows:
        return "Nada registrado ainda."
    out = []
    for r in rows:
        mark = "✓" if r.get("ok") else "✗ recusado:"
        when = time.strftime("%H:%M", time.localtime(r.get("ts") or 0))
        out.append(f"{when} {mark} {r.get('action')} · {_clip(r.get('title'), 40)} · {_clip(r.get('detail'), 140)}")
    return "\n".join(out)


# --- comandos -----------------------------------------------------------------------------------
def resolve(client: Client, ref: str) -> dict:
    sessions = [s for s in client.call("GET", "/api/sessions").get("sessions", [])]
    ref_l = ref.lower()
    for test in (lambda s: s["session_id"] == ref, lambda s: s.get("slot") == ref,
                 lambda s: s["session_id"].startswith(ref) and len(ref) >= 4,
                 lambda s: (s.get("slot") or "").startswith(ref_l),
                 lambda s: ref_l in (s.get("title") or "").lower()):
        hits = [s for s in sessions if test(s)]
        live = [s for s in hits if s.get("state") != "ended"] or hits
        if len(live) == 1:
            return live[0]
        if len(live) > 1:
            raise CtlError(f"'{ref}' casa com {len(live)} sessões: " + ", ".join(s.get("slot") or s["session_id"][:8] for s in live))
    raise CtlError(f"nenhuma sessão casa com '{ref}' (use o nome do tmux, o começo do id ou parte do título)")


def run(argv: list[str], repo: Path) -> int:
    p = argparse.ArgumentParser(prog="podium ctl", description="olhos e mãos da Mestra no Pódio")
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("status", help="a fila inteira, agrupada")
    for name in ("card", "park", "unpark", "restart"):
        sub.add_parser(name).add_argument("sessao")
    hp = sub.add_parser("history", help="turnos anteriores de uma sessão")
    hp.add_argument("sessao")
    pp = sub.add_parser("pane", help="o terminal da sessão agora (só leitura): menus abertos, erros, onde parou")
    pp.add_argument("sessao")
    rp = sub.add_parser("report", help="deixa uma nota no cartão da sessão (análise, resumo, o que você fez)")
    rp.add_argument("sessao")
    rp.add_argument("--mode", default="nota", help="analise | resumo | feito | nota")
    rp.add_argument("--text", required=True, help="o texto (markdown curto), ou - para ler da entrada")
    sp = sub.add_parser("send", help="manda uma mensagem (a Mestra assina '[Mestra]')")
    sp.add_argument("sessao")
    sp.add_argument("texto", help="o texto, ou - para ler da entrada")
    ap = sub.add_parser("answer", help="responde a pergunta aberta: número da opção ou texto livre")
    ap.add_argument("sessao")
    ap.add_argument("resposta")
    np = sub.add_parser("new", help="abre uma sessão nova")
    np.add_argument("nome")
    np.add_argument("--worktree", action="store_true")
    np.add_argument("--prompt", default="")
    ep = sub.add_parser("escalate", help="leva uma pendência ao maestro, com a sua recomendação")
    ep.add_argument("sessao")
    ep.add_argument("--summary", required=True, help="o que o maestro precisa decidir, em uma ou duas frases")
    ep.add_argument("--option", action="append", default=[], help="uma opção (repita para cada uma)")
    ep.add_argument("--recommend", type=int, help="número da opção que você recomenda (1, 2…)")
    ep.add_argument("--why", default="", help="por que você recomenda")
    tp = sub.add_parser("esteira", help="lote de merge: propose <PR>[:<sessão>] …, status, approve, cancel")
    tp.add_argument("acao", choices=("propose", "status", "approve", "cancel"))
    tp.add_argument("prs", nargs="*", help="na ordem: 2137 2149 (a gêmea da develop é achada pelo commit) ou 2137:relatorios")
    np2 = sub.add_parser("passagem", help="grava a nota de passagem do dia (para a Mestra de amanhã)")
    np2.add_argument("texto", help="o texto, ou - para ler da entrada")
    tk = sub.add_parser("propor-task", help="sugere ao maestro uma task do ClickUp para começar (ele abre a sessão)")
    tk.add_argument("task_id")
    tk.add_argument("titulo")
    tk.add_argument("--url", default="")
    tk.add_argument("--porque", required=True, help="por que esta e por que agora")
    bp = sub.add_parser("livro", help="o livro de decisões do dia (base do fechamento e das lições)")
    bp.add_argument("--dia", help="AAAA-MM-DD (padrão: hoje)")
    cp = sub.add_parser("caderno", help="as lições do caderno (aprovadas, propostas, aposentadas)")
    cp.add_argument("--todas", action="store_true")
    lip = sub.add_parser("licao", help="propõe uma lição ao maestro (ele aprova na tela inicial)")
    lip.add_argument("texto", help="a regra, curta e acionável")
    lip.add_argument("--evidencia", required=True, help="quando e como o maestro decidiu isso")
    lip.add_argument("--geral", action="store_true", help="vale além deste repositório (vira entrada do /meta:diary)")
    lp = sub.add_parser("log", help="o que a Mestra fez (e o que foi recusado)")
    lp.add_argument("-n", type=int, default=20)
    for name in ("pause", "resume"):
        sub.add_parser(name, help="só o maestro")
    a = p.parse_args(argv)
    c = Client(repo)
    try:
        if a.cmd == "status":
            print(fmt_status(c.call("GET", "/api/sessions"), c.call("GET", "/api/mestra")))
        elif a.cmd == "log":
            print(fmt_log(c.call("GET", "/api/mestra").get("history", [])[: a.n]))
        elif a.cmd == "esteira":
            if a.acao == "status":
                r = c.call("GET", "/api/esteira")
                print(fmt_esteira(r.get("esteira")))
                d = fmt_delegation(r.get("delegation"), c.call("GET", "/api/sessions").get("sessions", []))
                if d:
                    print(d)
                for name, why in (r.get("advisory") or {}).items():
                    print(f"Check só aviso (não para a esteira): {name}: {why}")
            elif a.acao == "propose":
                prs = []
                for ref in a.prs:
                    num, _, sess = ref.partition(":")
                    prs.append({"pr": int(num.lstrip("#")), "sid": resolve(c, sess)["session_id"] if sess else None})
                b = c.call("POST", "/api/esteira/propose", {"prs": prs})
                print(fmt_esteira(b))
                print("Aprovado pela delegação do maestro: a esteira já está rodando." if b.get("approved_by")
                      else "O maestro aprova na tela inicial do Pódio.")
            else:
                print(fmt_esteira(c.call("POST", f"/api/esteira/{a.acao}", {})))
        elif a.cmd == "propor-task":
            p = c.call("POST", "/api/propostas", {"task_id": a.task_id, "title": a.titulo, "url": a.url, "why": a.porque})
            print(f"Proposta {p['id']} feita; o maestro abre a sessão na tela inicial.")
        elif a.cmd == "passagem":
            text = sys.stdin.read() if a.texto == "-" else a.texto
            c.call("POST", "/api/dia/passagem", {"text": text})
            print("Nota de passagem gravada; a Mestra de amanhã começa por ela.")
        elif a.cmd == "livro":
            r = c.call("GET", "/api/livro" + (f"?dia={a.dia}" if a.dia else ""))
            print(fmt_livro(r.get("summary") or {}, r.get("events") or []))
        elif a.cmd == "caderno":
            items = c.call("GET", "/api/caderno").get("caderno", [])
            st = {"approved": "APROVADA", "proposed": "proposta", "retired": "aposentada", "discarded": "descartada"}
            shown = [i for i in items if a.todas or i["status"] in ("approved", "proposed")]
            print("\n".join(f"{i['id']} [{st.get(i['status'], i['status'])}{', geral' if i['scope'] == 'geral' else ''}] "
                            f"{i['text']}  (de onde veio: {i['evidence']})" for i in shown) or "Caderno vazio.")
        elif a.cmd == "licao":
            it = c.call("POST", "/api/caderno/propose", {"text": a.texto, "evidence": a.evidencia,
                                                         "scope": "geral" if a.geral else "repo"})
            print(f"Lição {it['id']} proposta; o maestro aprova na tela inicial.")
        elif a.cmd in ("pause", "resume"):
            c.call("POST", "/api/mestra", {"paused": a.cmd == "pause"})
            print("Mestra pausada." if a.cmd == "pause" else "Mestra retomada.")
        elif a.cmd == "new":
            out = c.call("POST", "/api/sessions", {"name": a.nome, "worktree": a.worktree, "prompt": a.prompt})
            print(f"Sessão criada: {out.get('slot')}" + (f" (worktree {out['worktree']})" if out.get("worktree") else ""))
        else:
            s = resolve(c, a.sessao)
            sid, base = s["session_id"], f"/api/sessions/{s['session_id']}"
            if a.cmd == "card":
                mstat = (c.call("GET", "/api/mestra").get("sessions") or {}).get(sid)
                print(fmt_card(c.call("GET", base), mstat))
            elif a.cmd == "history":
                h = c.call("GET", base + "/history")
                turns = h.get("turns", [])[-8:]
                if not turns:
                    print("Sem turnos anteriores.")
                for t in turns:  # o histórico traz texto puro (medido pela Mestra no laboratório: quebrava aqui)
                    when = time.strftime("%H:%M", time.localtime(t.get("prompt_ts") or 0))
                    print(f"• {when} maestro: {_clip(t.get('prompt'), 300)}\n  → {_clip(t.get('answer'), 600) or '(sem resposta)'}")
            elif a.cmd == "pane":
                print((c.call("GET", base + "/pane").get("text") or "(vazio)").rstrip()[-6000:])
            elif a.cmd == "report":
                text = sys.stdin.read() if a.text == "-" else a.text
                c.call("POST", base + "/report", {"mode": a.mode, "text": text})
                print(f"Nota deixada no cartão de {s.get('slot')}.")
            elif a.cmd == "send":
                text = sys.stdin.read() if a.texto == "-" else a.texto
                c.call("POST", base + "/reply", {"text": text})
                print(f"Enviado para {s.get('slot')}.")
            elif a.cmd == "answer":
                if a.resposta.lstrip().startswith("["):
                    # várias partes: [{"option":1},{"options":[1,3]},{"text":"…"}] com os números como no card (1, 2…)
                    raw = json.loads(a.resposta)
                    body = {"answers": [({"option": x["option"] - 1} if "option" in x else
                                         {"options": [i - 1 for i in x["options"]]} if "options" in x else {"text": x.get("text", "")})
                                        for x in raw]}
                else:
                    body = {"option": int(a.resposta) - 1} if a.resposta.isdigit() else {"option": "other", "text": a.resposta}
                c.call("POST", base + "/answer", body)
                print(f"Respondido em {s.get('slot')}.")
            elif a.cmd in ("park", "unpark"):
                c.call("POST", base + "/park", {"parked": a.cmd == "park"})
                print("Estacionada." if a.cmd == "park" else "De volta à fila.")
            elif a.cmd == "restart":
                c.call("POST", base + "/restart", {})
                print(f"Reiniciando {s.get('slot')}.")
            elif a.cmd == "escalate":
                rec = a.recommend - 1 if a.recommend else None
                c.call("POST", base + "/escalate", {"summary": a.summary, "options": a.option, "recommend": rec, "why": a.why})
                print("Levado ao maestro.")
    except CtlError as e:
        print(f"podium ctl: {e}", file=sys.stderr)
        return 1
    return 0
