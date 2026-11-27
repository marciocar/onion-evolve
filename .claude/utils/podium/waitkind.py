"""O que a sessão espera do maestro, pelo fim do recap ou da última resposta (regras, sem modelo).

Pedido do maestro (2026-11-28): "vários estão aguardando para abrir o PR; quero identificar isso em vez de
'esperando resposta'". O Claude costuma terminar dizendo o que falta ("Falta você…", "Posso abrir o PR?").
É uma dica: a página mostra o rótulo, e o texto inteiro continua no cartão.
"""
from __future__ import annotations

import re

TAIL_CHARS = 700
RULES = [
    ("deploy", "Aguardando deploy", re.compile(
        r"(pipeline|deploy|build|produção)[^.]{0,90}(termin|acompanh|aguard|rodando|em andamento)"
        r"|(acompanh|aguard)[^.]{0,60}(pipeline|deploy|build)|aviso quando terminar", re.I)),
    ("pr", "Abrir PR", re.compile(
        r"\b(abr(o|ir|a|imos)|cri(o|ar)|sub(o|ir)|abertura d[oe]s?)\s+(o\s+|um\s+|os\s+|o\s+novo\s+)?(pr|prs|pull request)\b"
        r"|pronto para (abrir )?(o )?pr\b|\bpre-?pr\b[^.]{0,80}(pronto|ok|passou|limpo)", re.I)),
    ("test", "Testar ou conferir", re.compile(
        r"\bvocê (roda|rodar|testa|testar|executa|executar|valida|validar|confere|conferir|abre a tela)\b"
        r"|me (conta|diga) o que (deu|aconteceu)", re.I)),
    ("merge", "Merge ou revisão", re.compile(r"\b(fa(z|zer|ça) o merge|merge(ar)? (o|do|no)|aprovar o pr|revis(ar|ão) d[oe] pr|code review)\b", re.I)),
    ("none", "Sem pendência", re.compile(
        r"nada pendente|(não|nao) (há|ha|tem) (nada )?pendente|o que você quer que eu faça|próximo passo é você (mandar|enviar)", re.I)),
    ("decision", "Decisão", re.compile(
        r"\b(decid\w*|escolh\w*|prefere|qual (das|opção|caminho|delas)|aprova(r|ção)?|confirm\w*|posso seguir|sigo com|seu ok|o seu ok)\b", re.I)),
]
ASK_RE = re.compile(r"(falta|só falta|preciso que você|aguardo|fico esperando)[^.?!]*[.?!]?|[^.?!]*\?", re.I)


def _focus(tail: str) -> str:
    """A frase do pedido ("Falta você…", "Falta o seu OK…" ou uma pergunta): é ela que diz o que se espera."""
    asks = [m.group(0) for m in ASK_RE.finditer(tail) if m.group(0).strip()]
    return asks[-1] if asks else ""


def classify(text: str | None) -> dict:
    tail = (text or "").strip()[-TAIL_CHARS:]
    if not tail:
        return {"key": "reply", "label": "Resposta"}
    for scope in (_focus(tail), tail):
        if not scope:
            continue
        for key, label, rx in RULES:
            if rx.search(scope):
                return {"key": key, "label": label}
    if tail.rstrip(" .*_`)").endswith("?"):
        return {"key": "question", "label": "Pergunta"}
    return {"key": "reply", "label": "Resposta"}
