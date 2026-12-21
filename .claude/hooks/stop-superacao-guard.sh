#!/usr/bin/env bash
# =============================================================================
# stop-superacao-guard.sh — hook Stop: defeito nomeado na prosa vem com proposta de superação
#
# POR QUÊ : 2026-12-03 (SAC-760). A sessão do core escreveu ao maestro «O ponto fraco é o que acabei de
#           gerar: cada nó tem só o título, uma casca» e parou no diagnóstico, embora a regra de trazer a
#           cura já estivesse em duas memórias. Palavra do maestro, verbatim: «quando acha uma questão
#           assim voce deve SEMPRE trazer uma proposta de superação, se voce viu algo errado tem que
#           conferir e trazer opções par superação, isso não pode ficar só na memoria». Memória é ponte;
#           este hook é o mecanismo.
#
# BARRA (exit 2) o fim do turno quando a ÚLTIMA resposta com texto nomeia um defeito ABERTO («ponto
#           fraco», «está errado», «está quebrado», «defeito», «quebrou», «casca», «não funciona», «furo»,
#           «buraco») e nem a resposta traz um bloco de superação («superação», «proponho», «recomendo»,
#           cabeçalho «Opções» ou «Proposta»), nem o parágrafo do defeito e os dois seguintes trazem a saída:
#           opção, proposta, cura, correção, conserto, solução, fechei/removi/reenviei/fix/entreguei, card SAC-N, PR/#N,
#           um «rode …» ao maestro, ou o colega a quem foi entregue.
#
# VOCABULÁRIO MEDIDO (o defeito dominante em guarda de lista), sobre 1348 turnos finais de 34
#           transcripts do core da semana até 2026-12-03:
#           · 1ª regra (qualquer «falha», qualquer marca de superação na mensagem): barrava 9,6% dos turnos,
#             quase todos «falha» como estado de CI e «falhou» de teste. «falha»/«falhou» saíram;
#           · «bug» saiu: o único uso era o canal «#bugs»;
#           · marca de superação na mensagem INTEIRA deixou passar o próprio caso do SAC-760 (citava cards e
#             o SAC-709 noutro assunto): a marca local vale só perto do defeito;
#           · negações e artefato de teste não contam: «sem defeito», «zero defeitos», «não existe defeito»,
#             «nada está quebrado», «defeito plantado de propósito», «não funciona mais», «versão com defeito»;
#             «houve defeito» AFIRMA (só «não houve» nega); nome de arquivo («defeito-classes.md») não conta;
#           · o refutador isolado (2026-12-04) achou cura contada com verbo fora da lista («já fechei»,
#             «reenviei», «fix») e o cabeçalho «**Proposta:**» valendo só como marca local: entraram.
#           · a 2ª passada achou que «fix\w*», «fechado», «removido» e «por isso:» abriam falso negativo
#             («fixture está quebrada», «o card segue fechado»): ficou só a 1ª pessoa e o inglês.
#           Final: barra 6 de 1348 (0,45%); 3 acertos (o caso do SAC-760 entre eles) e 3 falsos positivos
#           (0,22% dos turnos, cura descrita sem nenhuma das palavras-marca).
#
# COMO    : Stop recebe JSON com transcript_path e stop_hook_active. Com stop_hook_active=true sai 0: barra
#           UMA vez por turno, como o rule-title-in-prose.sh. Isenção: blocos de código, crases, citação
#           (linhas «>») e trechos entre «aspas angulares» não são prosa do assistente.
#           FALHA ABERTA e dita: sem python3, transcript ilegível ou entrada torta, sai 0 — um Stop que falha
#           fechado prende a sessão. Sem `onFailure: block` de propósito: a REGRA 101 (Veto PreToolUse por
#           exit 2 declara onFailure block) mede só PreToolUse e PreModelSwitch, e num Stop o block prenderia
#           a sessão no hook quebrado. ONION_SUPERACAO_GUARD=off desliga (escape declarado).
#
# TETO    : guarda LÉXICA. Não vê defeito dito com outras palavras («o problema é», «não presta»); aceita
#           qualquer marca local, mesmo uma citação de PR que não é a cura; não julga se as opções foram
#           MEDIDAS — só que existem. Olha a última resposta com texto, não o turno inteiro.
#
# USO     : registrado em .claude/settings.json → hooks.Stop.
#           --judge  lê um texto no stdin e diz o veredito (rc 2 = barraria; usado pela medição do corpus).
#           Bancada: lint-selftest.sh (run_stop_superacao_guard_selftests), caso e mutante por cláusula.
# =============================================================================
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ "${ONION_SUPERACAO_GUARD:-on}" = "off" ] && exit 0
command -v python3 >/dev/null 2>&1 || exit 0
MODE="hook"; [ "${1:-}" = "--judge" ] && MODE="judge"
tf="$(mktemp)" || exit 0
trap 'rm -f "${tf}"' EXIT
cat > "${tf}"
python3 -I - "${MODE}" "${tf}" "${HERE}/lib/transcript-tail.py" <<'PY'
import json, os, re, sys
mode, inp, lib = sys.argv[1], sys.argv[2], sys.argv[3]

DEFECT = re.compile(r"""(?ix)
   \bpontos?\s+fracos?\b | \best[áa]\s+errad[oa]s?\b | \best[áa]\s+quebrad[oa]s?\b | \bdefeitos?\b(?![-./]\w)
 | \bquebr(?:ou|aram)\b | \bcasca\b(?![-./]\w) | \bn[ãa]o\s+funciona\b | \bfuros?\b(?![-./]\w) | \bburacos?\b
""")
NEG = re.compile(r"""(?ix)
   \b(?:sem|nenhum|nenhuma|zero|não\s+(?:tinha|tem|há|houve|existe|é|era|havia|achou|acharam|encontrou|encontraram|achei)(?:\s+\w+)?)\s+(?:defeitos?|furos?|buracos?)\b
 | \bnada\s+est[áa]\s+(?:errad|quebrad)\w* | \bfuros?\s+de\s+cart\w+ | \bcasca\s+de\s+(?:cebola|ovo|banana|laranja|árvore)\b
 | \b(?:defeitos?|furos?)\s+(?:(?:que\s+)?plant\w+|de\s+prop[óo]sito|semead[oa]s?)\b | \bpeg(?:a|am)\s+(?:os?\s+)?defeitos?\b
 | \bvers[ãa]o\s+com\s+defeito\b | \bquebr\w*\s+de\s+prop[óo]sito\b | \bn[ãa]o\s+funciona\s+mais\b | \bn[ãa]o\s+(?:é\s+)?defeito\b
""")
GLOBAL = re.compile(r"(?ix) \bsupera[çc][ãa]o\b | \bproponho\b | \brecomend(?:o|a[çc][ãa]o)\b | (?m:^\s*(?:\#{1,4}\s*|\*\*)(?:op[çc][õo]es|propostas?)\b)")
LOCAL = re.compile(r"""(?ix)
   \bop[çc](?:ão|ao|ões|oes)\b | \bpropost[ao]s?\b | \bcorri[gj]\w* | \bresolv(?:i|id[oa]s?)\b | \bajustei\b | \batualizei\b
 | \btroquei\b | \bfechei\b | \bremovi\b | \breenviei\b | \bfix(?:ed|es|ei)?\b | \bentreguei\b | \brode\b | \bcolega\b | \bcorre[çc][ãa]o\b | \bconsert\w* | \bsolu[çc][ãa]o\b
 | \bcur(?:ei|ad[oa]s?|ando|ar|a)\b | \bSAC-\d+\b | \bPR\s*\#?\d+\b | \#\d{2,}\b
 | (?m:^\s*(?:[-*]\s*)?\|?\s*\(?\*{0,2}[A-C]\*{0,2}[)\.:|]\s)
""")

def clean(t):
    t = re.sub(r"```.*?```", " ", t, flags=re.S)   # código não é prosa
    t = re.sub(r"`[^`\n]*`", " ", t)
    t = re.sub(r"(?m)^>.*$", " ", t)                 # citação
    t = re.sub(r"«[^»\n]*»", " ", t)                 # fala de outro, entre aspas angulares
    return t

def offenders(t):
    c = NEG.sub(" ", clean(t))
    paras = re.split(r"\n\s*\n", c)
    hits = [(k, m.group(0)) for k, p in enumerate(paras) for m in DEFECT.finditer(p)]
    if not hits or GLOBAL.search(c):
        return []
    return [h for k, h in hits if not LOCAL.search("\n".join(paras[k:k + 3]))]

def report(bad):
    seen = []
    for w in bad:
        if w.lower() not in seen: seen.append(w.lower())
    print('🧭 Defeito nomeado sem proposta de superação (SAC-760; «se você viu algo errado tem que conferir e trazer '
          'opções para superação, isso não pode ficar só na memória»).', file=sys.stderr)
    print('  · termos sem saída por perto: ' + ', '.join(f'«{w}»' for w in seen), file=sys.stderr)
    print('  · Antes de encerrar, confira o defeito e traga as opções de superação MEDIDAS: A/B (custo, ganho) com a '
          'sua recomendação, ou a cura já feita, ou o card SAC-N que a carrega.', file=sys.stderr)

txt = open(inp, encoding='utf-8', errors='replace').read()
if mode == 'judge':
    bad = offenders(txt)
    if bad: report(bad); sys.exit(2)
    sys.exit(0)

try:
    d = json.loads(txt)
except Exception:
    sys.exit(0)
if not isinstance(d, dict):
    sys.exit(0)
if d.get('stop_hook_active'):
    sys.exit(0)   # barra uma vez por turno
tp = d.get('transcript_path') or ''
if not tp or not os.path.isfile(tp):
    sys.exit(0)
last = ''
try:
    import importlib.util
    spec = importlib.util.spec_from_file_location('transcript_tail', lib)
    tt = importlib.util.module_from_spec(spec); spec.loader.exec_module(tt)
    last = tt.turn_text(tp)   # só o turno corrente: turno sem texto não julga o anterior (SAC-987)
except Exception:
    try:
        for line in open(tp, encoding='utf-8', errors='replace'):
            try: j = json.loads(line)
            except Exception: continue
            if j.get('type') == 'user' and not j.get('isCompactSummary') and (not j.get('isMeta') or (j.get('origin') if isinstance(j.get('origin'), dict) else {}).get('kind') in ('peer', 'channel')):
                c = (j.get('message') or {}).get('content')
                if isinstance(c, list) and any(isinstance(x, dict) and x.get('type') == 'tool_result' for x in c): continue
                if isinstance(c, list): c = '\n'.join(x.get('text', '') for x in c if isinstance(x, dict) and x.get('type') == 'text')
                if not str(c or '').lstrip().startswith('Stop hook feedback'): last = ''   # o pedido abre turno novo (SAC-987)
                continue
            if j.get('type') != 'assistant': continue
            parts = [c.get('text', '') for c in (j.get('message') or {}).get('content') or []
                     if isinstance(c, dict) and c.get('type') == 'text']
            if parts: last = '\n'.join(parts)
    except OSError:
        sys.exit(0)
bad = offenders(last or '')
if not bad:
    sys.exit(0)
report(bad)
sys.exit(2)
PY
