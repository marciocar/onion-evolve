#!/usr/bin/env bash
# ===========================================================================
# cycle-classify.sh — o CRITÉRIO MECÂNICO da trava do ciclo (SAC-577, peça A = SAC-589, 2026-11-29).
#
# Por que existe: a autonomia das sessões e a superação do I3 nasceram fora do ciclo, indo do selo direto para a
# construção, sem sessão de feature nem card. O maestro decidiu que frente IMPORTANTE não pula
# collect → refine → start → task → validate-task → work → task-check → pre-pr → pr (a etapa work desde o SAC-709),
# e que o trivial tem caminho leve.
# Este script é a ÚNICA fonte de «importante × trivial». O aviso do pulso (baton-pulse.sh), a regra do lint (peça C)
# e a viagem aos adotantes (peça D) o chamam; nenhum deles reescreve o critério.
#
# ── O CRITÉRIO ──────────────────────────────────────────────────────────────────────────────────
#   trivial     TODO caminho tocado é documento ou projeção: docs/**, *.md fora de .claude/, .claude/diary/*.md,
#               .kg-ssot/gate/graphs/**. Exceções (são maquinaria): o registro docs/evolution/federation/members.yaml,
#               CLAUDE.md/AGENTS.md/GEMINI.md na raiz, .github/ .codex/ .agents/ .cursor/ .gemini/, e código (.sh .py .js …)
#               mesmo dentro de docs/. A renomeação conta a origem e o destino.
#   important   qualquer outro caminho (.claude/ inteiro — comandos, agentes, validação, hooks, utils —, ops/, .github/,
#               código). O caminho desconhecido cai do lado importante: o aviso é barato e a peça C mede antes de barrar.
#   light       o marcador `Trivial: <motivo>` numa linha do corpo DO PR (motivo não vazio) rebaixa para trivial; no modo
#               worktree não há PR e a mensagem de commit não rebaixa. É o único
#               caminho leve: o prefixo `docs:`/`chore:` do assunto é DECLARAÇÃO e não rebaixa diff que toca maquinaria
#               (sai na razão, para a divergência ficar visível).
#   empty       nenhum caminho: não há trabalho a classificar.
#   lista       (SAC-1719) no repo com ops/cycle-full-paths.txt (core-only), important é SÓ o caminho que casa com ela ou com a
#               lista de guardas do ops/review/guard-paths.sh (core-only); o resto é trivial. Lista ilegível, vazia ou com
#               padrão inválido, ou guardas que não se leram: tudo important. Sem o arquivo, vale o critério acima.
#
# ── A EVIDÊNCIA DO CICLO ────────────────────────────────────────────────────────────────────────
#   card        id de card (`[A-Z]{2,6}-N`) no assunto, no corpo ou na branch; com provider clickup, também o id nativo na branch.
#   session     no `classify`: o corpo cita `.claude/sessions/<slug>`. No `worktree`: há pasta .claude/sessions/<slug>/
#               com STATE.md ou context.md na worktree, ou no checkout principal citando a branch.
#
# Uso:
#   cycle-classify.sh classify [--subject S] [--body-file F] [--branch B]   (caminhos no stdin, um por linha)
#       → TSV: class  reason  card  session  light
#   cycle-classify.sh worktree <dir> [--base <ref>]                         (padrão do base: origin/<integração>, senão origin/main)
#       → TSV: verdict  dir  branch  class  card  session  head_epoch  dirty  upstream  reason
#       upstream: in-base (o conteúdo commitado já é o do base, ou o patch da branch aplica ao contrário sobre ele: mergeada) | gone (branch remota apagada)
#                 | tracked | none
#       verdict: CYCLE_OK | CYCLE_IMPORTANT_NO_SESSION | CYCLE_TRIVIAL | CYCLE_NO_WORK | CYCLE_DEFAULT_BRANCH | CYCLE_UNMEASURED
#       (no worktree, o sujo do status não conta a pasta .claude/sessions/ nem a telemetria .claude/*.jsonl; o commitado conta)
# rc 0 ok (inclusive CYCLE_IMPORTANT_NO_SESSION: é AVISO, nunca bloqueio) · rc 2 uso ou dir ilegível.
# Não usa rede. Não lê .env. Só lê caminhos, assunto, corpo e a existência de arquivos de sessão.
# ===========================================================================
set -uo pipefail

mode="${1:-}"; shift || true
case "${mode}" in
  classify|worktree) ;;
  *) echo "uso: cycle-classify.sh classify [--subject S] [--body-file F] [--branch B] < caminhos | worktree <dir> [--base <ref>]" >&2; exit 2 ;;
esac
command -v python3 >/dev/null 2>&1 || { echo "cycle-classify: python3 ausente" >&2; exit 2; }

PYSRC="$(cat <<'PY'
import os, re, subprocess, sys

CARD = re.compile(r'\b[A-Z]{2,6}-[0-9]+\b')
# siglas de padrão que têm a forma de id de card e não são card (medido no 1º pulso: «UTF-8» saía como card)
# id nativo do ClickUp na branch (ex.: feature/wdqp10u2t9-login): só onde o provider é clickup, porque a forma sozinha
# casa sha curto e palavra com dígito (SAC-765)
CLICKUP_TOK = re.compile(r'^(?=(?:[a-z]*[0-9]){2})(?=[a-z0-9]*[a-z])[a-z0-9]{9,10}$')
def _provider():
    v = os.environ.get('TASK_MANAGER_PROVIDER', '').strip().lower()
    if v: return v
    try:
        top = subprocess.run(['git', 'rev-parse', '--show-toplevel'], capture_output=True, text=True, timeout=3).stdout.strip()
        ec = os.path.join(top, '.claude/utils/task-manager/env-check.sh')
        if not top or not os.path.isfile(ec): return ''
        r = subprocess.run(['bash', ec, '--provider'], cwd=top, capture_output=True, text=True, timeout=3)
        return r.stdout.strip().lower() if r.returncode == 0 else ''
    except Exception:
        return ''
NOT_CARD = {'UTF', 'ISO', 'SHA', 'RFC', 'CVE', 'SOC', 'TLS', 'AES', 'RSA', 'MD', 'ADR', 'HTTP', 'IEC', 'NBR', 'ABNT', 'WCAG', 'GPT',
            'CHANGE', 'HMAC', 'PR'}
# espaço e tab, nunca \s: com ele «Trivial:» sem motivo casava a linha SEGUINTE do corpo como motivo
LIGHT = re.compile(r'^[ \t]*Trivial:[ \t]*(\S.*)$', re.M)
SESS_REF = re.compile(r'\.claude/sessions/[A-Za-z0-9._-]+')
RUNTIME = re.compile(r'^\.claude/[^/]+\.jsonl$')
PREFIX = re.compile(r'^\s*(docs|chore)(\([^)]*\))?!?:', re.I)

# registro em docs/ que é maquinaria (o PR que o toca é de guarda): o caminho decide, não a pasta. Medido no dogfood dos
# 50 PRs: o #1749 (registro de membro) saía trivial por morar em docs/.
NOT_DOC = ('docs/evolution/federation/members.yaml',)
# .md que é instrução ou contrato de máquina, não texto (achado do refutador isolado, 2026-11-29): o arquivo de
# instrução do agente na raiz e as pastas de configuração de forge e de harness
INSTR_ROOT = ('CLAUDE.md', 'AGENTS.md', 'GEMINI.md')
CONFIG_DIRS = ('.github/', '.codex/', '.agents/', '.cursor/', '.gemini/')
# código dentro de docs/ (harness de pesquisa, spike) é código: a extensão decide
CODE_EXT = ('.sh', '.py', '.js', '.mjs', '.cjs', '.ts', '.tsx', '.rb', '.go', '.rs', '.bash')

def is_doc(p):
    p = p.strip().strip('"')
    while p.startswith('./'): p = p[2:]   # «./.claude/x.md» não escapa do teste de .claude/
    if p in NOT_DOC or p in INSTR_ROOT or p.startswith(CONFIG_DIRS) or p.lower().endswith(CODE_EXT): return False
    if p.startswith('.claude/diary/') and p.endswith('.md'): return True   # migalha do diário é texto, não maquinaria
    if p.startswith('.claude/'): return False
    if p.startswith('docs/'): return True
    if p.startswith('.kg-ssot/gate/graphs/'): return True
    return p.lower().endswith('.md')

# a lista e quem a lê são sempre important: o PR que as encolhe não se julga por elas (SAC-1719)
FULL_LIST = 'ops/cycle-full-paths.txt'   # (core-only)
FULL_SELF = (FULL_LIST, 'ops/review/guard-paths.sh', 'ops/moat-targets.tsv', '.claude/validation/cycle-classify.sh')   # (core-only)

def full_list(root):
    """(None, '') sem a lista: o critério de sempre · (padrões, '') · ([], motivo) quando não se leu: tudo important."""
    fp = os.path.join(root, FULL_LIST) if root else ''
    if not fp or not os.path.lexists(fp): return None, ''
    try: pats = [l.strip() for l in open(fp, encoding='utf-8') if l.strip() and not l.lstrip().startswith('#')]
    except (OSError, ValueError) as e: return [], f'{FULL_LIST} ilegível ({type(e).__name__})'
    if not pats: return [], f'{FULL_LIST} vazio'
    bad = [p for p in pats if not re.fullmatch(r'[\w.*-][\w./*-]*', p) or '..' in p or not p.strip('*/')]
    if bad: return [], f'{FULL_LIST} com padrão inválido: {bad[0][:60]}'
    guard = os.path.join(root, 'ops/review/guard-paths.sh')   # (core-only)
    try: r = subprocess.run(['bash', guard, '--print-patterns'], capture_output=True, text=True, timeout=20)
    except (OSError, subprocess.TimeoutExpired) as e: return [], f'a lista de guardas não se leu ({type(e).__name__})'
    if r.returncode != 0 or not r.stdout.strip(): return [], f'a lista de guardas não se leu (guard-paths rc {r.returncode})'
    return pats + r.stdout.split('\n') + list(FULL_SELF), ''

def in_full(p, pats):   # a forma do guard-paths: «/» no fim é prefixo, «*» casa até «/», o resto é exato
    p = p.strip().strip('"')
    while p.startswith('./'): p = p[2:]
    return any(re.fullmatch('.*'.join(map(re.escape, q.split('*'))) + ('.*' if q.endswith('/') else ''), p, re.S) for q in pats if q)

def classify(paths, subject='', body='', branch='', root=''):
    paths = [p.strip() for p in paths if p.strip()]
    m = LIGHT.search(body or '')
    # a branch vai em maiúsculas: «feat/sac-589-x» carrega o card SAC-589
    cards = {c for c in CARD.findall(' '.join((subject or '', body or '', (branch or '').upper()))) if c.split('-')[0] not in NOT_CARD}
    if branch and _provider() == 'clickup':
        # só o 1º segmento depois do tipo (feature/<id>-...), na forma estreita: oauth2, utf8mb4 e base64 não
        _seg = branch.split('/', 1)[1] if '/' in branch else branch
        _t = re.split(r'[_.-]', _seg)[0]
        if CLICKUP_TOK.match(_t): cards.add(_t)
    card = '|'.join(sorted(cards)) or '-'
    session = 'yes' if SESS_REF.search(body or '') else 'no'
    light = m.group(1).strip()[:120] if m else '-'
    if not paths: return ('empty', 'nenhum caminho tocado', card, session, light)
    full, broken = full_list(root)
    if broken: return ('important', f'{broken}: tudo é importante', card, session, light)
    hard = [p for p in paths if (not is_doc(p) if full is None else in_full(p, full))]
    if not hard: return ('trivial', f'{len(paths)} caminho(s), ' + ('todos doc/projeção' if full is None else f'nenhum em {FULL_LIST} nem na lista de guardas'), card, session, light)
    if m: return ('trivial', f'caminho leve declarado (Trivial: {light}); {len(hard)} caminho(s) de maquinaria/código', card, session, light)
    why = f'{len(hard)} de {len(paths)} caminho(s) ' + ('fora de doc/projeção' if full is None else 'na lista do ciclo completo') + f' (ex.: {hard[0]})'
    if PREFIX.match(subject or ''): why += '; o prefixo docs:/chore: é declaração e não rebaixa'
    return ('important', why, card, session, light)

def tsv(*xs): return '\t'.join(str(x).replace('\t', ' ').replace('\n', ' ') for x in xs)

# --no-optional-locks: o status não reescreve o índice da worktree alheia (o pulso passa por todas a cada batida e
# disputaria o index.lock com a sessão que está commitando); core.quotePath=false: caminho não-ASCII sai cru
GITC = ['git', '--no-optional-locks', '-c', 'core.quotePath=false']

def git(d, *a):
    r = subprocess.run([*GITC, '-C', d, *a], capture_output=True, text=True)
    return r.returncode, r.stdout

def sessions_in(root, branch):
    sd = os.path.join(root, '.claude', 'sessions')
    try: names = sorted(os.listdir(sd))
    except OSError: return []
    hits = []
    for n in names:
        p = os.path.join(sd, n)
        if not os.path.isdir(p): continue
        for f in ('STATE.md', 'context.md'):
            fp = os.path.join(p, f)
            if not os.path.isfile(fp): continue
            if branch is None: hits.append(n); break
            try: txt = open(fp, encoding='utf-8', errors='replace').read(65536)
            except OSError: continue
            # fronteira: «feat/m» não casa com «feat/mx» (achado do refutador)
            if branch and re.search(r'(?<![\w/.-])' + re.escape(branch) + r'(?![\w/.-])', txt): hits.append(n); break
    return hits

def default_base(top):
    """origin/<branch de integração> da casa, se a ref existe; senão origin/main. Com a base fixa em origin/main, o aviso
    saía «não medido» no adotante que integra em master ou develop (SAC-592)."""
    sc = os.path.join(top, '.claude', 'validation', 'resolve-integration-branch.sh')
    if os.path.isfile(sc):
        r = subprocess.run(['bash', sc, top], capture_output=True, text=True)
        ib = r.stdout.strip()
        if r.returncode == 0 and re.fullmatch(r'\w[\w./-]*', ib) and git(top, 'rev-parse', '--verify', '--quiet', 'refs/remotes/origin/' + ib)[0] == 0:
            return 'origin/' + ib
    return 'origin/main'

mode, args = sys.argv[1], sys.argv[2:]
opt = {}
pos = []
i = 0
while i < len(args):
    a = args[i]
    if a in ('--subject', '--body-file', '--branch', '--base') and i + 1 < len(args):
        opt[a] = args[i + 1]; i += 2; continue
    if a.startswith('--'): print(f'cycle-classify: opção desconhecida {a}', file=sys.stderr); sys.exit(2)
    pos.append(a); i += 1

if mode == 'classify':
    body = ''
    if '--body-file' in opt:
        try: body = open(opt['--body-file'], encoding='utf-8', errors='replace').read()
        except OSError as e: print(f'cycle-classify: corpo ilegível: {e}', file=sys.stderr); sys.exit(2)
    print(tsv(*classify(sys.stdin.read().splitlines(), opt.get('--subject', ''), body, opt.get('--branch', ''), git('.', 'rev-parse', '--show-toplevel')[1].strip())))
    sys.exit(0)

# worktree
if len(pos) != 1: print('uso: cycle-classify.sh worktree <dir> [--base <ref>]', file=sys.stderr); sys.exit(2)
d = pos[0]
rc, top = git(d, 'rev-parse', '--show-toplevel')
if rc != 0 or not top.strip(): print(f'cycle-classify: {d} não é worktree git legível', file=sys.stderr); sys.exit(2)
top = top.strip()
_, br = git(top, 'rev-parse', '--abbrev-ref', 'HEAD'); br = br.strip()
if br in ('main', 'master', 'HEAD'):
    # o checkout na branch padrão (ou destacado) não se classifica: o trabalho nasce em branch própria, e a guarda de
    # commit na branch padrão já barra o commit lá. Sem este corte, a telemetria do checkout principal viraria aviso.
    print(tsv('CYCLE_DEFAULT_BRANCH', top, br, '-', '-', '-', '-', '-', '-', 'branch padrão ou destacada: o ciclo se mede na branch de feature')); sys.exit(0)
base = opt.get('--base') or default_base(top)
rc, mb = git(top, 'merge-base', 'HEAD', base)
if rc != 0:
    print(tsv('CYCLE_UNMEASURED', top, br, '-', '-', '-', '-', '-', '-', f'sem merge-base com {base}: não medido, não é «sem trabalho»')); sys.exit(0)
mb = mb.strip()
paths = set()
# --no-renames: a renomeação conta a ORIGEM e o destino (mover uma guarda para docs/ não vira trivial); -z: o caminho
# vem cru, sem aspas nem escape; --ignore-submodules=none: o «ignore = all» do .gitmodules não esconde o gitlink trocado
rc1, out = git(top, 'diff', '--name-only', '--no-renames', '--ignore-submodules=none', '-z', f'{mb}..HEAD')
rc2, st = git(top, 'status', '--porcelain', '--no-renames', '-z', '--untracked-files=all')
if rc1 != 0 or rc2 != 0:
    print(tsv('CYCLE_UNMEASURED', top, br, '-', '-', '-', '-', '-', '-', f'git diff rc {rc1} / status rc {rc2}')); sys.exit(0)
_committed = [l for l in out.split('\0') if l]
paths.update(_committed)
dirty = 'no'
for l in st.split('\0'):
    p = l[3:]
    # fora do trabalho: a pasta de sessões (gitignored) e a telemetria de runtime que os hooks reescrevem no topo de .claude/
    if p and not p.startswith('.claude/sessions/') and not RUNTIME.match(p): paths.add(p); dirty = 'yes'
_, subj = git(top, 'log', '-1', '--format=%s', f'{mb}..HEAD')
_, msgs = git(top, 'log', '--format=%B', f'{mb}..HEAD')
# o caminho leve é declaração NO PR (o corpo que a peça C lê); na worktree não há PR, então a mensagem de commit só
# serve para achar o card, nunca para rebaixar (achado do refutador: um «Trivial: nada» num commit calava a branch)
cls, why, _, _, light = classify(sorted(paths), subj.strip(), '', br, top)
_, _, card, _, _ = classify([], subj.strip(), msgs, br)
# sessão: na própria worktree (qualquer sessão com STATE/context) ou no checkout principal citando a branch
own = sessions_in(top, None)
_, common = git(top, 'rev-parse', '--path-format=absolute', '--git-common-dir')
main_root = os.path.dirname(common.strip()) if common.strip() else ''
main_hits = sessions_in(main_root, br) if main_root and os.path.realpath(main_root) != os.path.realpath(top) and br not in ('HEAD', 'main', 'master') else []
sess = ','.join(own + main_hits) or 'no'
if cls == 'empty': v = 'CYCLE_NO_WORK'
elif cls == 'trivial': v = 'CYCLE_TRIVIAL'
elif sess != 'no': v = 'CYCLE_OK'
else: v = 'CYCLE_IMPORTANT_NO_SESSION'
_, he = git(top, 'log', '-1', '--format=%ct', 'HEAD')
_, up = git(top, 'for-each-ref', '--format=%(upstream)|%(upstream:track)', f'refs/heads/{br}')
up = up.strip()
ups = 'none' if not up or up.startswith('|') else ('gone' if '[gone]' in up else 'tracked')
# já na base: o conteúdo de TODO caminho commitado é igual ao do base (o merge por squash não deixa ancestral; o
# --delete-branch não roda nesta casa, então o [gone] quase nunca aparece — medido no 1º pulso: 0 de 68)
if _committed and dirty == 'no':
    _rq = subprocess.run([*GITC, '-C', top, 'diff', '--quiet', '--ignore-submodules=none', 'HEAD', base, '--', *(':(literal)' + c for c in _committed)], capture_output=True)
    if _rq.returncode == 0: ups = 'in-base'
    else:
        # a base andou nos mesmos arquivos depois do merge: o patch da branch APLICA AO CONTRÁRIO sobre a base num
        # índice temporário (nada toca o índice nem a árvore da worktree) = a mudança já está lá
        import tempfile
        _pr = subprocess.run([*GITC, '-C', top, 'diff', '--binary', '--no-renames', '--ignore-submodules=none', f'{mb}..HEAD'], capture_output=True)
        with tempfile.TemporaryDirectory() as _td:
            _env = dict(os.environ, GIT_INDEX_FILE=os.path.join(_td, 'idx'))
            _ok = subprocess.run([*GITC, '-C', top, 'read-tree', base], env=_env, capture_output=True).returncode == 0
            if _ok and _pr.returncode == 0 and _pr.stdout:
                _ap = subprocess.run([*GITC, '-C', top, 'apply', '--cached', '--check', '-R'], input=_pr.stdout, env=_env, capture_output=True)
                if _ap.returncode == 0: ups = 'in-base'
print(tsv(v, top, br, cls, card, sess, he.strip() or '-', dirty, ups, why))
PY
)"
# o stdin é dos caminhos (modo classify): o programa vai por -c, nunca por heredoc no stdin
exec python3 -c "${PYSRC}" "${mode}" "$@"
