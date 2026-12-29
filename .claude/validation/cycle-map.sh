#!/usr/bin/env bash
# =============================================================================
# cycle-map.sh — o MAPA VIVO do ciclo e do task manager (SAC-821, 2026-12-05).
#
# Por que existe: o maestro pediu, em 05/12, uma visão «didática e interativa […] por conter elementos que tragam uma
# visão desta abstração de fácil compreensão humana», mantida atualizada. Linha de base medida antes: para responder
# «o que a etapa X exige e o que vira no card» era preciso ler 4 arquivos para um provedor (a doutrina do ciclo, o
# motor, o comando da etapa e o capabilities.tsv) e 8 para os cinco. Este gerador projeta a resposta numa página só.
#
# A PÁGINA É PROJEÇÃO, nunca texto à mão. Tudo o que ela afirma sai destas fontes, lidas a cada rodada:
#   .claude/validation/engineer-cycle.sh describe-json   as réguas, os comandos, o status no card, o recibo exigido,
#                                                         as recusas (da AST de measure/gate/transition) e o comentário
#   .claude/commands/common/prompts/cycle-doctrine.md     a tabela §1 (o que se mede) e as definições do glossário
#   .claude/commands/engineer/cycle.md                    a tabela de rc (RECUSADO, NÃO MEDI) e a «etapa devida»
#   .claude/commands/<cat>/<cmd>.md                       a description: do comando da casa (para que serve a etapa)
#   .claude/validation/cycle-classify.sh                  o critério importante × trivial (a chave de substrato)
#   .claude/utils/task-manager/adapters/*.capabilities.tsv e o executável <p>.py|.sh   o verbo por provedor
#   .claude/utils/task-manager/tm.sh                      o que acontece com o provedor sem executável
#   docs/evolution/cycle/*.json                           os cards reais (o carimbo do ciclo)
#   .claude/validation/lint-rules.md, docs/knowledge-base/concepts/onion-guardrails.md   duas entradas do glossário
# O que não sai delas aparece como «não declarado na fonte». Sem rede, sem CDN, sem data: duas rodadas dão o mesmo
# arquivo. A REGRA 126 do lint (Mapa vivo do ciclo em sincronia com as fontes da máquina) reprova a página defasada.
#
# Uso : cycle-map.sh [<repo>]   → HTML em stdout (o destino é docs/onion/cycle-map.html)
# rc 0 ok · 2 fonte obrigatória ausente ou ilegível (o motor, a doutrina) · 3 python3+yaml ausente.
# =============================================================================
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# GIT_DIR neutralizado pelo mesmo motivo do federation-console.sh: sob hook em worktree ele é absoluto
ROOT="${1:-$(env -u GIT_DIR -u GIT_WORK_TREE git -C "${HERE}" rev-parse --show-toplevel 2>/dev/null || (cd "${HERE}/../.." && pwd))}"
command -v python3 >/dev/null 2>&1 && python3 -c 'import yaml' >/dev/null 2>&1 \
  || { echo "cycle-map: python3+yaml ausente (exit 3)." >&2; exit 3; }
DESC="$(bash "${ROOT}/.claude/validation/engineer-cycle.sh" describe-json)" \
  || { echo "cycle-map: o describe-json do motor falhou" >&2; exit 2; }

CYCLE_MAP_DESC="${DESC}" python3 - "${ROOT}" <<'PY'
import glob, json, os, re, sys
import yaml

ROOT = sys.argv[1]
NA = 'não declarado na fonte'
D = json.loads(os.environ['CYCLE_MAP_DESC'])

def rd(rel):
    p = os.path.join(ROOT, rel)
    return open(p, encoding='utf-8').read() if os.path.isfile(p) else None

def die(msg):
    print(f'cycle-map: {msg}', file=sys.stderr); sys.exit(2)

DOCTRINE = '.claude/commands/common/prompts/cycle-doctrine.md'
CYCLE_MD = '.claude/commands/engineer/cycle.md'
CLASSIFY = '.claude/validation/cycle-classify.sh'
ENGINE = '.claude/validation/engineer-cycle.sh'
TM = '.claude/utils/task-manager/tm.sh'
doc = rd(DOCTRINE) or die(f'{DOCTRINE} ausente')

# ── a tabela §1 da doutrina: etapa | comando | o que se mede | status ──────────────────────────────
measured = {}
sec1 = re.search(r'^## 1\..*?(?=^## 2\.)', doc, re.S | re.M)
# a FORMA da tabela é conferida: coluna nova ou título mudado sairia plausível e errado (refutador do PR #1847), então
# o gerador sai 2 e a REGRA 126 acusa «o GERADOR falhou», em vez de projetar «não declarado» ou a coluna errada
_hdr = next((ln for ln in (sec1.group(0) if sec1 else '').splitlines() if re.match(r'^\|\s*etapa\s*\|', ln)), None)
_cols = [c.strip() for c in _hdr.strip().strip('|').split('|')] if _hdr else []
if len(_cols) != 4 or _cols[1] != 'comando da casa' or not _cols[2].startswith('o que se mede') or _cols[3] != 'status no TM':
    die(f'a tabela §1 de {DOCTRINE} mudou de forma (cabeçalho lido: {_cols}); ajuste o cycle-map.sh ao formato novo')
for ln in (sec1.group(0) if sec1 else '').splitlines():
    m = re.match(r'^\|\s*`([a-z-]+)`\s*\|(.*)\|\s*$', ln)
    if m:
        cells = [c.strip() for c in m.group(2).split('|')]
        if len(cells) >= 3: measured[m.group(1)] = {'command': cells[0], 'measures': cells[1], 'status': cells[2]}

# ── para que serve: a description: do comando da casa ───────────────────────────────────────────
def purpose(cmd):
    m = re.match(r'^/([a-z][\w-]*):([\w-]+)', cmd or '')
    if not m: return None, None
    rel = f'.claude/commands/{m.group(1)}/{m.group(2)}.md'
    txt = rd(rel)
    if not txt or not txt.startswith('---'): return None, rel
    try: fm = yaml.safe_load(txt.split('---', 2)[1]) or {}
    except yaml.YAMLError: return None, rel
    d = fm.get('description') if isinstance(fm, dict) else None
    return (' '.join(str(d).split()) if d else None), rel

# ── a chave de substrato: o critério do cycle-classify.sh ────────────────────────────────────────
crit = {}
cls = rd(CLASSIFY) or ''
blk = re.search(r'── O CRITÉRIO ─+\n(.*?)\n# ── ', cls, re.S)
cur = None
for ln in (blk.group(1) if blk else '').splitlines():
    m = re.match(r'^#\s{3}(\w+)\s{2,}(.*)$', ln)
    if m: cur = m.group(1); crit[cur] = m.group(2).strip(); continue
    m = re.match(r'^#\s{4,}(\S.*)$', ln)
    if m and cur: crit[cur] += ' ' + m.group(1).strip()

# ── o task manager: verbos por provedor e o executável ───────────────────────────────────────────
providers = {}
for p in sorted(glob.glob(os.path.join(ROOT, '.claude/utils/task-manager/adapters/*.capabilities.tsv'))):
    name = os.path.basename(p).split('.')[0]; caps = {}
    for ln in open(p, encoding='utf-8'):
        if ln.startswith('#') or not ln.strip(): continue
        f = ln.rstrip('\n').split('\t')
        if f[0] == 'capability' or len(f) < 3: continue
        caps[f[0]] = {'requirement': f[1], 'status': f[2], 'note': f[5] if len(f) > 5 else ''}
    exe = next((f'adapters/{name}.{x}' for x in ('py', 'sh')
                if os.path.isfile(os.path.join(ROOT, '.claude/utils/task-manager/adapters', f'{name}.{x}'))), None)
    providers[name] = {'executable': exe, 'caps': caps, 'source': os.path.relpath(p, ROOT)}
tm_txt = rd(TM) or ''
_ne = re.search(r'provider sem executável sai com exit 2[^.\n]*\.', tm_txt)
no_exe = _ne.group(0) if _ne else None

# ── o glossário: cada definição é um trecho extraído, com a fonte ────────────────────────────────
def para(text, anchor):
    """O parágrafo (ou item de lista com as linhas de continuação) que começa no anchor."""
    lines = text.splitlines()
    for i, ln in enumerate(lines):
        if re.search(anchor, ln):
            out = [ln]
            for l2 in lines[i + 1:]:
                if not l2.strip() or re.match(r'^\s*(?:[-*]|\d+\.)\s', l2) or l2.startswith('#') or l2.startswith('|'): break
                out.append(l2)
            return ' '.join(x.strip() for x in out)
    return None

def clean(s, n=2):
    if not s: return None
    s = re.sub(r'^\s*(?:[-*]|\d+\.)\s+', '', s).replace('**', '')
    parts = re.split(r'(?<=[.!?])\s+(?=[A-Z(`\u00c0-\u00dd\u00ab])', s.strip())
    return ' '.join(parts[:n])

def row(text, anchor, col):
    for ln in (text or '').splitlines():
        if re.search(anchor, ln):
            c = [x.strip() for x in ln.strip().strip('|').split('|')]
            return c[col] if len(c) > col else None
    return None

cyc = rd(CYCLE_MD) or ''
rules = rd('.claude/validation/lint-rules.md') or ''
guard = rd('docs/knowledge-base/concepts/onion-guardrails.md') or ''
gl = []
def term(t, src, val): gl.append({'term': t, 'source': src, 'text': val or NA})
term('Etapa devida', CYCLE_MD, (clean(para(cyc, r'engineer-cycle\.sh next <CARD>` diz a etapa devida'), 1) or '').rstrip(';') or None)
term('Recibo', DOCTRINE, clean(para(doc, r'\*\*O recibo prova a INVOCAÇÃO'), 2))
term('Caminho leve', DOCTRINE, clean(para(doc, r'^O trivial entra por'), 2))
term('Carimbo do ciclo', DOCTRINE, clean(para(doc, r'\*\*Carimbo versionado e a REGRA 125\.\*\*'), 3))
term('Rewind', DOCTRINE, clean(para(doc, r'\*\*O PR é o que o pre-pr mediu\*\*'), 3))
term('Legado', DOCTRINE, clean(para(doc, r'\*\*Legado declarado\.\*\*'), 2))
term('RECUSADO (rc 1)', CYCLE_MD, row(cyc, r'^\|\s*1\s*\|', 1))
term('NÃO MEDI (rc 2)', CYCLE_MD, row(cyc, r'^\|\s*2\s*\|', 1))
_c = re.search(r'^## 7\. A catraca — (.+)$', guard, re.M); _cp = re.search(r'com \*\*catraca\*\* \(([^)]*)\)', guard)
term('Catraca', 'docs/knowledge-base/concepts/onion-guardrails.md',
     (_c.group(1).strip() + (f" ({' '.join(_cp.group(1).split())})" if _cp else '')) if _c else None)
_r = [x.strip() for x in (re.search(r'^\|\s*56\s*\|(.*)\|\s*$', rules, re.M) or [None, ''])[1].split('|')] if re.search(r'^\|\s*56\s*\|', rules, re.M) else []
term('Resíduo (REGRA 56)', '.claude/validation/lint-rules.md', (f'{_r[0]}: previne {_r[2]}' if len(_r) >= 3 else None))
term('Importante', CLASSIFY, crit.get('important'))
term('Trivial', CLASSIFY, crit.get('trivial'))

# ── as etapas: tudo junto, por etapa ─────────────────────────────────────────────────────────────
allst = []
for k in ('full', 'legacy', 'light'):
    for s in D['paths'][k]:
        if s not in allst: allst.append(s)
stages = {}
for s in allst:
    cmd = D['commands'].get(s)
    pur, prel = purpose(cmd)
    ev = D['stages'].get(s, {})
    stages[s] = {
        'command': cmd, 'command_push': D['commands_push'].get(s),
        'purpose': pur, 'purpose_source': prel,
        'measures': ((measured.get(s) or {}).get('measures') or '').replace('**', '') or None, 'doctrine_status': (measured.get(s) or {}).get('status'),
        'receipt': s in D['receipt_stages'],
        'refusals': (ev.get('pr') or {}).get('refusals', []), 'refusals_push': (ev.get('push') or {}).get('refusals', []),
        'tm_verbs': (ev.get('pr') or {}).get('tm_verbs', []), 'tm_verbs_push': (ev.get('push') or {}).get('tm_verbs', []),
        'uses_gh': bool((ev.get('pr') or {}).get('uses_gh')), 'push_uses_git': bool((ev.get('push') or {}).get('uses_git')),
        'has_measure': s in D['stages'],
    }

_miss = [s for s in D['paths']['full'] + D['paths']['light'] if not stages[s]['measures']]
if _miss: die(f'a tabela §1 de {DOCTRINE} não tem a linha das etapas {sorted(set(_miss))}')
if not (crit.get('important') and crit.get('trivial')): die(f'o bloco «── O CRITÉRIO ──» de {CLASSIFY} mudou de forma (chaves lidas: {sorted(crit)})')
_gmiss = [g['term'] for g in gl if g['text'] == NA] + [k for k, a in (('light_para', r'^O trivial entra por'), ('receipt_para', r'\*\*Exigência\.\*\*')) if not para(doc, a)]
if _gmiss: die(f'a âncora destas entradas do glossário sumiu da fonte: {_gmiss}')
for _k in ('receipt_policy_required', 'receipt_exempt_push'):
    if D.get(_k) in (None, []): die(f'o describe-json do motor não trouxe {_k}')
if not D['stamp'].get('written_at'): die('o describe-json do motor não trouxe a etapa que escreve o carimbo')
stamps = []
for p in sorted(glob.glob(os.path.join(ROOT, D['stamp']['dir'], '*.json'))):
    try: d = json.load(open(p, encoding='utf-8'))
    except (OSError, ValueError): continue
    if not isinstance(d, dict) or not isinstance(d.get('stages'), dict): continue
    stamps.append({'card': d.get('card') or os.path.basename(p)[:-5], 'file': os.path.relpath(p, ROOT),
                   'path': d.get('path'), 'policy': d.get('receipt_policy'), 'delivery': d.get('delivery') or 'pr',
                   'target': d.get('target'), 'began_at': d.get('began_at'),
                   'stages': {k: {'done_at': (v or {}).get('done_at'), 'receipt': bool(isinstance((v or {}).get('receipt'), dict) and v['receipt'].get('at')),
                                  'receipt_cmd': ((v or {}).get('receipt') or {}).get('command') if isinstance((v or {}).get('receipt'), dict) else None,
                                  'phases': len((v or {}).get('phase_receipts') or [])}
                              for k, v in sorted(d['stages'].items())}})

DATA = {
    'na': NA,
    'paths': D['paths'], 'status': D['status'], 'receipt_stages': D['receipt_stages'],
    'receipt_exempt_push': D['receipt_exempt_push'], 'receipt_policy_required': D['receipt_policy_required'],
    'light_para': clean(para(doc, r'^O trivial entra por'), 3),
    'receipt_para': clean(para(doc, r'\*\*Exigência\.\*\*'), 1),
    'gate_refusals': D['gate_refusals'], 'transition': D['transition'], 'stamp': D['stamp'],
    'stages': stages, 'criterion': crit, 'providers': providers, 'no_executable': no_exe,
    'stamps': stamps, 'glossary': gl,
    'sources': [ENGINE + ' describe-json', DOCTRINE, CYCLE_MD, '.claude/commands/<categoria>/<comando>.md (description:)',
                CLASSIFY, '.claude/utils/task-manager/adapters/*.capabilities.tsv', TM, D['stamp']['dir'] + '/*.json',
                '.claude/validation/lint-rules.md', 'docs/knowledge-base/concepts/onion-guardrails.md'],
}
# todo «<» vira \u003c (JSON válido): nenhum «</script» nem «<!--» de uma fonte quebra o bloco de dados (revisor do pre-pr)
blob = json.dumps(DATA, ensure_ascii=False, sort_keys=True, separators=(',', ':')).replace('<', '\\u003c')

sys.stdout.write(r'''<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="generator" content=".claude/validation/cycle-map.sh">
<title>Mapa do ciclo</title>
<style>
:root{--bg:#fbfaf7;--fg:#1d1d1b;--muted:#5d5b55;--line:#dedad0;--card:#fff;--accent:#2f5d8a;--accent-bg:#e7eef6;
--ok:#2e6b3a;--ok-bg:#e5f1e6;--warn:#8a5a00;--warn-bg:#fbf0d9;--bad:#9b2c2c;--bad-bg:#f8e3e1;--na:#6b6b6b;--na-bg:#ecebe7;--code:#f1efe9}
@media (prefers-color-scheme:dark){:root:not([data-theme="light"]){--bg:#141412;--fg:#ecebe6;--muted:#a7a49b;--line:#34332e;--card:#1c1c19;
--accent:#8db6e0;--accent-bg:#1f2c3a;--ok:#8fd19c;--ok-bg:#1c2e20;--warn:#f0c46b;--warn-bg:#33291a;--bad:#f2a199;--bad-bg:#3a1f1d;--na:#a3a39e;--na-bg:#2a2a27;--code:#26261f}}
:root[data-theme="dark"]{--bg:#141412;--fg:#ecebe6;--muted:#a7a49b;--line:#34332e;--card:#1c1c19;--accent:#8db6e0;--accent-bg:#1f2c3a;
--ok:#8fd19c;--ok-bg:#1c2e20;--warn:#f0c46b;--warn-bg:#33291a;--bad:#f2a199;--bad-bg:#3a1f1d;--na:#a3a39e;--na-bg:#2a2a27;--code:#26261f}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--fg);font:16px/1.55 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif}
main{max-width:1100px;margin:0 auto;padding:24px 16px 64px}
h1{font-size:1.6rem;margin:0 0 4px}h2{font-size:1.15rem;margin:32px 0 10px}h3{font-size:1rem;margin:18px 0 6px}
p{margin:6px 0}.muted{color:var(--muted)}.small{font-size:.86rem}
code{background:var(--code);padding:1px 5px;border-radius:4px;font-size:.88em;overflow-wrap:anywhere}
.bar{display:flex;flex-wrap:wrap;gap:16px;align-items:flex-end;margin:18px 0;padding:14px;border:1px solid var(--line);border-radius:10px;background:var(--card)}
.bar fieldset{border:0;margin:0;padding:0}.bar legend,.bar label.t{font-weight:600;font-size:.9rem;display:block;margin-bottom:4px}
.seg{display:inline-flex;border:1px solid var(--line);border-radius:8px;overflow:hidden}
.seg input{position:absolute;opacity:0;pointer-events:none}.seg label{padding:6px 12px;cursor:pointer;font-size:.92rem}
.seg input:checked+label{background:var(--accent-bg);color:var(--accent);font-weight:600}
.seg input:focus-visible+label{outline:2px solid var(--accent)}
select{max-width:100%}select,button{font:inherit;color:inherit;background:var(--card);border:1px solid var(--line);border-radius:8px;padding:6px 10px}
button{cursor:pointer}
.note{padding:10px 12px;border-left:3px solid var(--accent);background:var(--accent-bg);border-radius:6px;margin:10px 0}
.tracks{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);border:1px solid var(--line);border-radius:10px;overflow:hidden;background:var(--card)}
.th{padding:8px 12px;font-weight:700;font-size:.9rem;background:var(--na-bg);border-bottom:1px solid var(--line)}
.cell{padding:10px 12px;border-bottom:1px solid var(--line);min-width:0}
.cell.tm{border-left:1px solid var(--line)}
.stage{display:flex;gap:10px;align-items:flex-start;width:100%;text-align:left;border:1px solid var(--line);border-radius:8px;padding:8px 10px;background:var(--bg)}
.stage[aria-pressed="true"]{border-color:var(--accent);box-shadow:0 0 0 2px var(--accent-bg)}
.num{flex:0 0 auto;width:26px;height:26px;border-radius:50%;display:grid;place-items:center;font-size:.8rem;font-weight:700;background:var(--na-bg)}
.stage .nm{font-weight:700}.stage .cm{font-size:.85rem;color:var(--muted);overflow-wrap:anywhere}
.done .num{background:var(--ok-bg);color:var(--ok)}.due .num{background:var(--warn-bg);color:var(--warn)}
.tag{display:inline-block;font-size:.75rem;padding:1px 7px;border-radius:999px;margin:2px 4px 0 0;background:var(--na-bg);color:var(--na)}
.tag.ok{background:var(--ok-bg);color:var(--ok)}.tag.warn{background:var(--warn-bg);color:var(--warn)}.tag.bad{background:var(--bad-bg);color:var(--bad)}
.verb{margin:2px 0 8px}.verb b{font-size:.88rem}
.chips{display:flex;flex-wrap:wrap;gap:4px;margin-top:3px}
.chip{font-size:.74rem;padding:1px 7px;border-radius:6px;border:1px solid var(--line)}
.chip.implemented{background:var(--ok-bg);color:var(--ok)}.chip.unverified{background:var(--warn-bg);color:var(--warn)}
.chip.not_implemented,.chip.absent{background:var(--bad-bg);color:var(--bad)}.chip.noexe{opacity:.55;text-decoration:line-through}
.cell.full{grid-column:1/-1;background:var(--bg)}
.detail{border:1px solid var(--accent);border-radius:10px;padding:16px;background:var(--card)}
.detail section{margin:0 0 14px}.detail h3{margin:0 0 4px;font-size:.95rem}
.src{font-size:.78rem;color:var(--muted)}
ul.ref{margin:4px 0;padding-left:20px}ul.ref li{margin:3px 0}
dl{margin:0}dt{font-weight:700;margin-top:12px}dd{margin:2px 0 0}
.legend{display:flex;flex-wrap:wrap;gap:6px;margin:8px 0}
@media (max-width:720px){.tracks{grid-template-columns:minmax(0,1fr)}.cell.tm{border-left:0;padding-top:0}.th.tm{display:none}
.cell.tm::before{content:"Task manager";display:block;font-size:.78rem;font-weight:700;color:var(--muted);margin:2px 0 4px}}
</style>
</head>
<body>
<main>
<header>
<h1>Mapa vivo do ciclo e do task manager</h1>
<p class="muted">Página gerada por <code>.claude/validation/cycle-map.sh</code> a partir das fontes da máquina. Não edite à mão: a REGRA 126 do lint reprova a página que diverge das fontes. Onde a fonte não diz, a página escreve «não declarado na fonte».</p>
<p><button type="button" id="theme" aria-label="Alternar tema claro e escuro">Tema: automático</button></p>
</header>

<div class="bar" role="group" aria-label="Escolhas">
<fieldset><legend>Substrato da mudança</legend><div class="seg" id="sub"></div></fieldset>
<div><label class="t" for="card">Card real (carimbo do ciclo)</label><select id="card"></select></div>
<div><label class="t" for="dlv">Entrega</label><select id="dlv"><option value="pr">por PR</option><option value="push">por push direto</option></select></div>
</div>
<div id="subnote" class="note"></div>
<div id="cardnote"></div>

<h2>As duas trilhas</h2>
<p class="muted small">À esquerda, a etapa do ciclo. À direita, o que ela faz no task manager, com o estado declarado de cada verbo em cada provedor. Clique numa etapa para ver o detalhe.</p>
<div class="legend small" id="legend"></div>
<div class="tracks" id="tracks"></div>

<h2>Glossário</h2>
<dl id="gloss"></dl>

<h2>Fontes desta página</h2>
<ul class="ref small" id="sources"></ul>
</main>
<script type="application/json" id="data">''' + blob + r'''</script>
<script>
(function(){
"use strict";
var D=JSON.parse(document.getElementById("data").textContent);var NA=D.na;
function el(t,a,k){var e=document.createElement(t);if(a)for(var x in a){if(x==="text")e.textContent=a[x];else e.setAttribute(x,a[x]);}
(k||[]).forEach(function(c){if(c!=null)e.appendChild(typeof c==="string"?document.createTextNode(c):c);});return e;}
// texto da fonte com `código` em <code>; nada vira HTML
function rich(s){var f=document.createDocumentFragment();if(s==null||s===""){f.appendChild(el("span",{class:"muted",text:NA}));return f;}
String(s).split("`").forEach(function(p,i){f.appendChild(i%2?el("code",{text:p}):document.createTextNode(p));});return f;}
function src(s){return el("div",{class:"src",text:"fonte: "+s});}
var st={sub:"codigo",card:"",dlv:"pr",sel:null};
try{var th=localStorage.getItem("cycle-map-theme");if(th)document.documentElement.setAttribute("data-theme",th);}catch(e){}
var tb=document.getElementById("theme");
function themeLabel(){var t=document.documentElement.getAttribute("data-theme");tb.textContent="Tema: "+(t==="dark"?"escuro":t==="light"?"claro":"automático");}
tb.addEventListener("click",function(){var t=document.documentElement.getAttribute("data-theme");var n=t==="dark"?"light":t==="light"?null:"dark";
if(n)document.documentElement.setAttribute("data-theme",n);else document.documentElement.removeAttribute("data-theme");
try{if(n)localStorage.setItem("cycle-map-theme",n);else localStorage.removeItem("cycle-map-theme");}catch(e){}themeLabel();});themeLabel();

var SUBS=[["codigo","Código"],["documento","Documento"],["ideia","Ideia"]];
var sub=document.getElementById("sub");
SUBS.forEach(function(s){var i=el("input",{type:"radio",name:"sub",id:"sub-"+s[0],value:s[0]});if(s[0]===st.sub)i.checked=true;
i.addEventListener("change",function(){st.sub=s[0];st.card="";cardSel.value="";render();});sub.appendChild(i);sub.appendChild(el("label",{for:"sub-"+s[0],text:s[1]}));});
// o ciclo que o «close» do motor encerrou: o carimbo leva a política «closed»
var ENDED="encerrado sem as etapas";
var cardSel=document.getElementById("card");cardSel.appendChild(el("option",{value:"",text:"nenhum"}));
D.stamps.forEach(function(c){cardSel.appendChild(el("option",{value:c.card,text:c.card+" · caminho "+c.path+" · "+(c.policy==="closed"?ENDED:c.policy==="legacy"?"legado":"recibo exigido")}));});
cardSel.addEventListener("change",function(){st.card=cardSel.value;var c=stamp();if(c){st.sub=c.path==="trivial"?"documento":"codigo";st.dlv=c.delivery==="push"?"push":"pr";
document.getElementById("sub-"+st.sub).checked=true;dlvSel.value=st.dlv;}render();});
var dlvSel=document.getElementById("dlv");dlvSel.addEventListener("change",function(){st.dlv=dlvSel.value;render();});
function stamp(){for(var i=0;i<D.stamps.length;i++)if(D.stamps[i].card===st.card)return D.stamps[i];return null;}
function seq(){var c=stamp();if(st.sub==="ideia")return[];if(st.sub==="documento")return D.paths.light;return c&&c.policy==="legacy"?D.paths.legacy:D.paths.full;}
function smap(){return st.sub==="documento"?D.status.light:D.status.full;}
// os verbos vêm da AST do motor: os da medida da etapa, os do bloco de status da transição e os do comentário
function tmVerbs(s){var S=D.stages[s],v=[];var push=st.dlv==="push"&&S.command_push;
(push?S.tm_verbs_push:S.tm_verbs).forEach(function(x){v.push([x,"na medida da etapa"]);});
if(smap()[s])D.transition.status_verbs.forEach(function(x){v.push([x,"na transição de status para «"+D.status.names[smap()[s]]+"»"]);});
D.transition.comment_verbs.forEach(function(x){v.push([x,"no comentário da etapa aceita"]);});return v;}
// a exigência de recibo vale no ciclo cuja política é a do motor (required); sem card, a página diz a condição
function receiptOn(){var c=stamp();return !c||c.policy===D.receipt_policy_required;}
function receiptHere(s){return D.receipt_stages.indexOf(s)>=0&&!(st.dlv==="push"&&D.receipt_exempt_push.indexOf(s)>=0);}
// a recusa vale nesta etapa e neste caminho? lê as condições do código (when) que a envolvem
function applies(r,s){var w=(r.when||[]).filter(function(c){return c.indexOf("not (")!==0;}).join(" && ").replace(/not \((?:[^()]|\([^()]*\))*\)/g,"");
if(/'trivial'/.test(w)&&st.sub!=="documento")return false;
if(/required\(st\)/.test(w)&&!receiptOn())return false;
var m=w.match(/stage == '([a-z-]+)'/);if(m&&m[1]!==s)return false;
if(/stage in RECEIPT_STAGES/.test(w)&&!receiptHere(s))return false;
if(/stage in RECEIPT_STAGES/.test(w)&&s==="work")return false;
if(/'work' in st\['stages'\]/.test(w)&&seq().indexOf("work")<0)return false;
return true;}
function chips(verb){var w=el("div",{class:"chips"});Object.keys(D.providers).forEach(function(p){var P=D.providers[p],c=P.caps[verb];
var stt=c?c.status:"absent";var sym={implemented:"✓",unverified:"?",not_implemented:"✗",absent:"✗"}[stt]||"?";
w.appendChild(el("span",{class:"chip "+stt+(P.executable?"":" noexe"),title:p+": "+(c?c.status+(c.note?" · "+c.note:""):"ausente no "+P.source)+(P.executable?"":" · sem executável"),text:p+" "+sym}));});return w;}
function fmt(t){var c=stamp();return t==null?t:String(t).split("{c}").join(st.card||"<CARD>").split("{t}").join((c&&c.target)||"<branch>");}

function render(){
var sn=document.getElementById("subnote");sn.textContent="";
if(st.sub==="codigo"){sn.appendChild(el("strong",{text:"Código → importante: "}));sn.appendChild(rich(D.criterion.important));}
else if(st.sub==="documento"){sn.appendChild(el("strong",{text:"Documento → trivial: "}));sn.appendChild(rich(D.criterion.trivial));}
else{sn.appendChild(el("strong",{text:"Ideia: "}));sn.appendChild(el("span",{text:NA+". As chaves do critério são: "+Object.keys(D.criterion).sort().join(", ")+"."}));}
sn.appendChild(src(".claude/validation/cycle-classify.sh (── O CRITÉRIO ──)"));
if(st.sub!=="ideia"){sn.appendChild(el("p",{class:"small"},[rich(D.light_para)]));sn.appendChild(src(".claude/commands/common/prompts/cycle-doctrine.md §2"));}
var cn=document.getElementById("cardnote");cn.textContent="";var c=stamp(),S=seq(),due=null;
if(c){var got=S.filter(function(s){return c.stages[s];});due=S.filter(function(s){return !c.stages[s];})[0]||null;
var n=el("div",{class:"note"});n.appendChild(el("strong",{text:c.card+": "}));
if(c.policy==="closed")n.appendChild(el("strong",{text:"ciclo "+ENDED+". "}));
n.appendChild(document.createTextNode(got.length+" de "+S.length+" etapas registradas no carimbo; a próxima etapa sem registro é «"+(due||"nenhuma")+"». "));
n.appendChild(document.createTextNode("O carimbo é escrito quando o "+D.stamp.written_at+" é aceito, então as etapas depois dele não ficam registradas nele: a página não sabe se o card já passou delas."));
if((c.delivery==="push"?"push":"pr")!==st.dlv)n.appendChild(el("p",{class:"small",text:"Atenção: o carimbo registra a entrega «"+c.delivery+"»; a página mostra agora a outra."}));
n.appendChild(src(c.file));cn.appendChild(n);}
var lg=document.getElementById("legend");lg.textContent="";
[["implemented","✓ implementado"],["unverified","? não verificado"],["not_implemented","✗ não implementado ou ausente no TSV"]].forEach(function(x){lg.appendChild(el("span",{class:"chip "+x[0],text:x[1]}));});
var ne=Object.keys(D.providers).filter(function(p){return !D.providers[p].executable;});
if(ne.length){var x=el("span",{class:"chip noexe",text:ne.join(", ")});lg.appendChild(el("span",{class:"small"},[x,document.createTextNode(" riscado = sem executável: "),rich(D.no_executable)]));}
var T=document.getElementById("tracks");T.textContent="";T.appendChild(el("div",{class:"th",text:"Ciclo"}));T.appendChild(el("div",{class:"th tm",text:"Task manager"}));
if(!S.length){T.appendChild(el("div",{class:"cell",text:NA}));T.appendChild(el("div",{class:"cell tm",text:NA}));}
if(st.sel&&S.indexOf(st.sel)<0)st.sel=null;if(c&&due)st.sel=st.sel||due;
S.forEach(function(s,i){var D2=D.stages[s];var cls="stage";var ex=[];
if(c&&c.stages[s]){cls+=" done";ex.push(el("span",{class:"tag ok",text:"aceita"}));if(receiptHere(s)&&receiptOn())ex.push(el("span",{class:"tag "+(c.stages[s].receipt?"ok":"warn"),text:c.stages[s].receipt?"recibo: sim":"recibo: não"}));}
else if(c&&s===due){cls+=" due";ex.push(el("span",{class:"tag warn",text:"próxima sem registro"}));}
if(receiptHere(s)&&receiptOn())ex.push(el("span",{class:"tag",text:stamp()?"exige recibo":"exige recibo (ciclo "+D.receipt_policy_required+")"}));
var cmd=fmt(st.dlv==="push"&&D2.command_push?D2.command_push:D2.command);
var b=el("button",{type:"button",class:cls,"aria-pressed":String(st.sel===s)},[el("span",{class:"num",text:String(i+1)}),
el("span",{},[el("div",{class:"nm",text:s}),el("div",{class:"cm",text:cmd||NA}),el("div",{},ex)])]);
b.addEventListener("click",function(){st.sel=st.sel===s?null:s;render();var dd=document.getElementById("detail");if(dd)dd.scrollIntoView({block:"nearest"});});
T.appendChild(el("div",{class:"cell"},[b]));
var tm=el("div",{class:"cell tm"});
if(D2.uses_gh&&!(st.dlv==="push"&&D2.command_push))tm.appendChild(el("p",{class:"small muted",text:"Mede o PR pelo gh (forge), fora do task manager."}));
if(st.dlv==="push"&&D2.command_push&&D2.push_uses_git)tm.appendChild(el("p",{class:"small muted",text:"Mede o push pelo git, fora do task manager."}));
var seen={};tmVerbs(s).forEach(function(v){var k=v[0]+v[1];if(seen[k])return;seen[k]=1;tm.appendChild(el("div",{class:"verb"},[el("b",{},[el("code",{text:v[0]})]),document.createTextNode(" · "+v[1]),chips(v[0])]));});
T.appendChild(tm);
if(st.sel===s){var cell=el("div",{class:"cell full"});var dv=el("div",{class:"detail",id:"detail","aria-live":"polite"});detail(dv,s);cell.appendChild(dv);T.appendChild(cell);}});
gloss();}

function detail(d,s){
var X=D.stages[s],push=st.dlv==="push"&&X.command_push;
d.appendChild(el("h3",{style:"margin-top:0;font-size:1.1rem",text:"Etapa "+s}));
var a=el("section");a.appendChild(el("h3",{text:"Para que serve"}));a.appendChild(el("p",{},[rich(push?null:X.purpose)]));
a.appendChild(src(push?"na entrega por push esta etapa não tem comando da casa (CMD_PUSH)":X.purpose_source?X.purpose_source+" (description: do comando da casa)":"sem comando da casa no motor"));d.appendChild(a);
var b=el("section");b.appendChild(el("h3",{text:"O comando"}));b.appendChild(el("p",{},[el("code",{text:fmt(push?X.command_push:X.command)||NA})]));
b.appendChild(src(".claude/validation/engineer-cycle.sh (CMD"+(push?"_PUSH":"")+")"));d.appendChild(b);
var c=el("section");c.appendChild(el("h3",{text:"O que precisa existir para avançar"}));c.appendChild(el("p",{},[rich(X.measures)]));
c.appendChild(src(".claude/commands/common/prompts/cycle-doctrine.md §1"));
var rq=receiptHere(s)&&receiptOn();
c.appendChild(el("p",{},[rq?rich(D.receipt_para):el("span",{text:stamp()&&stamp().policy==="closed"?"O ciclo deste card foi "+ENDED+": nenhuma etapa avança, e o carimbo não vale no PR.":receiptHere(s)?"O ciclo deste card não tem a política «"+D.receipt_policy_required+"»: o recibo não é exigido.":"Esta etapa não está em RECEIPT_STAGES"+(push?" (ou a entrega por push a dispensa)":"")+": não exige recibo."})]));
c.appendChild(src(rq?".claude/commands/common/prompts/cycle-doctrine.md §5":".claude/validation/engineer-cycle.sh (RECEIPT_STAGES, required, gate)"));d.appendChild(c);
var e=el("section");e.appendChild(el("h3",{text:"O reflexo no card"}));var sm=smap()[s];
e.appendChild(el("p",{text:sm?"O status vai para «"+D.status.names[sm]+"» (o nome muda com "+D.status.env_prefix+sm+").":"O status não muda nesta etapa."}));
e.appendChild(el("p",{text:"E fica um comentário com este molde:"}));e.appendChild(el("pre",{style:"white-space:pre-wrap;margin:4px 0"},[el("code",{text:D.transition.comment_template||NA})]));
e.appendChild(src(".claude/validation/engineer-cycle.sh (STATUS_"+(st.sub==="documento"?"LIGHT":"FULL")+", transition)"));d.appendChild(e);
var f=el("section");f.appendChild(el("h3",{text:"O que barra"}));var R=(push?X.refusals_push:X.refusals)||[];
var ul=el("ul",{class:"ref"});
R=R.filter(function(r){return applies(r,s);});
R.forEach(function(r){ul.appendChild(el("li",{},[el("span",{class:"tag "+(r.kind==="recusa"?"bad":"warn"),text:r.kind==="recusa"?"RECUSADO":"NÃO MEDI"}),rich(r.text)]));});
D.gate_refusals.filter(function(r){return applies(r,s);}).forEach(function(r){ul.appendChild(el("li",{},[el("span",{class:"tag bad",text:"RECUSADO"}),rich(r.text)]));});
(sm?D.transition.status_refusals:[]).concat(D.transition.refusals).forEach(function(r){ul.appendChild(el("li",{},[el("span",{class:"tag "+(r.kind==="recusa"?"bad":"warn"),text:r.kind==="recusa"?"RECUSADO":"NÃO MEDI"}),rich(r.text)]));});
if(!ul.childNodes.length)ul.appendChild(el("li",{class:"muted",text:NA}));f.appendChild(ul);
f.appendChild(el("p",{class:"small muted",text:"«…» marca um valor que só existe na hora (o card, o commit, a data)."}));
f.appendChild(src(".claude/validation/engineer-cycle.sh (measure, gate, transition, main), extraído da AST"));d.appendChild(f);
}

function gloss(){var g=document.getElementById("gloss");if(g.childNodes.length)return;
D.glossary.forEach(function(t){g.appendChild(el("dt",{text:t.term}));g.appendChild(el("dd",{},[rich(t.text),src(t.source)]));});
var s=document.getElementById("sources");D.sources.forEach(function(x){s.appendChild(el("li",{},[el("code",{text:x})]));});}
render();
})();
</script>
</body>
</html>
''')
PY
