#!/usr/bin/env bash
# =============================================================================
# stop-merge-command-precheck.sh — hook Stop: o comando de merge ao maestro só sai com o pr-ready PRONTO medido no turno
#
# POR QUÊ : 2026-12-02 ~12:40Z (SAC-670). A sessão do core entregou ao maestro «rode `ops/pr-merge-verified.sh 1818 (core-only)
#           --maestro`» sem medir antes se o PR estava pronto; o gate recusou porque o CI do head novo ainda nascia, e
#           a recusa gastou uma rodada do maestro. A regra existia só como memória (precheck-merge-gate-before-handing-
#           command, desde 16/11) e falhou de novo. Palavra do maestro: memória não segura, tem de virar maquinaria.
#
# BARRA (exit 2) o fim do turno quando o TEXTO do assistente neste turno traz um comando de merge do maestro —
#   `pr-merge-verified.sh <N> … --maestro` ou `merge-serial.sh … <N> … --maestro`, na mesma linha — e, para algum
#   desses N, o turno NÃO tem uma execução Bash de `pr-ready.sh <N>` cuja saída traz «PRONTO — PR #<N> @ <sha>».
#   Também barra quando o head medido agora (gh) não começa pelo <sha> desse PRONTO: o PR mudou depois da medição.
#   NÃO exige (é relato, não entrega): PR MERGED/CLOSED, dito pelo pr-ready do turno ou medido agora pelo gh;
#   «sem/nunca/não --maestro»; e a linha com --repo/-R de OUTRO repo (o pr-ready só mede o core, cujo slug vem da
#   constante _PMV_CORE_CONST do próprio verificado). As três isenções nasceram da passada adversarial de 02/12.
#
# COMO    : Stop recebe JSON com session_id, transcript_path e stop_hook_active. O turno é tudo depois da ÚLTIMA linha
#           de usuário que é prompt (nem isMeta, nem tool_result, nem «Stop hook feedback»), lido da cauda por
#           lib/transcript-tail.py — o mesmo recorte do stop-baton-dispatch-guard.sh. Só o texto do assistente conta
#           (blocos de código inclusive: é neles que o comando costuma ir); entrada de ferramenta não conta.
#           O veredito do pr-ready vem do tool_result do próprio Bash que o rodou (dado de máquina, não prosa), com o N
#           lido da SAÍDA (vale `pr-ready.sh $N` e o laço) e a ÚLTIMA execução vencendo (FALTA depois de PRONTO derruba).
#           HEAD ATUAL: `gh pr view <N> --json headRefOid,state`, orçamento TOTAL de 10 s. gh ausente ou falho = não barra
#           por head (o PRONTO do turno basta) — é a ambiguidade, e nela a guarda cala.
#           ANTI-LAÇO COM TETO: com stop_hook_active segue julgando, mas barra no máximo 3 vezes o MESMO turno
#           (contador em <estado>/merge-precheck-<sessão>.count); na 4ª deixa sair e DIZ no stderr.
#           FALHA ABERTA e dita: sem python3, transcript ilegível ou entrada torta, sai 0 com aviso no stderr (um Stop
#           que falha fechado prende toda resposta). ONION_MERGE_PRECHECK_GUARD=off desliga (escape declarado).
#
# TETO    : não vê a forma «pode rodar <N>» nem o `--one-touch-request` (só o comando com --maestro); não vê o comando
#           quebrado em duas linhas, o N em variável nem flag antes do N; o pr-ready em SEGUNDO PLANO não conta (o PRONTO chega noutro
#           turno); uma explicação que cita o comando de um PR ABERTO com --maestro afirmado é barrada (a cura custa
#           uma chamada: rodar o pr-ready); e um PRONTO forjado por echo passa (guarda de conformidade, não de mentira).
#
# USO     : registrado em .claude/settings.json → hooks.Stop. Bancada: lint-selftest.sh
#           (run_merge_precheck_stop_guard_selftests), com caso e mutante para cada desfecho.
# =============================================================================
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ "${ONION_MERGE_PRECHECK_GUARD:-on}" = "off" ] && exit 0
# SÓ NO CORE: o raio-x e o verificado moram na oficina do core, que não viaja. Fora dele (porta, adotante) a exigência
# não teria cura, então o hook nem julga.
ROOT="${CLAUDE_PROJECT_DIR:-${HERE}/../..}"
[ -f "${ROOT}/ops/pr-ready.sh" ] || exit 0
command -v python3 >/dev/null 2>&1 || { echo "⚠️ stop-merge-command-precheck: python3 ausente; não julguei o turno" >&2; exit 0; }
input="$(cat)"
tf="$(mktemp)" || exit 0
trap 'rm -f "${tf}"' EXIT
printf '%s' "${input}" > "${tf}"
ONION_MERGE_PRECHECK_ROOT="${ROOT}" \
python3 -I - "${tf}" "${HERE}/lib/transcript-tail.py" <<'PY'
import json, os, re, subprocess, sys
inp, lib = sys.argv[1], sys.argv[2]

def warn(msg):
    print(f'⚠️ stop-merge-command-precheck: {msg}; não julguei o turno', file=sys.stderr)
    sys.exit(0)

try:
    d = json.load(open(inp, encoding='utf-8'))
except Exception:
    warn('entrada do hook ilegível')
tp = d.get('transcript_path') or ''
sid = str(d.get('session_id') or '')
active = bool(d.get('stop_hook_active'))
if not tp or not os.path.isfile(tp):
    warn('transcript ausente')

def text_of(r):
    c = (r.get('message') or {}).get('content')
    if isinstance(c, str): return c
    if isinstance(c, list):
        return '\n'.join(x.get('text', '') for x in c if isinstance(x, dict) and x.get('type') == 'text')
    return ''

def is_prompt(r):
    if r.get('type') != 'user' or r.get('isMeta'): return False
    c = (r.get('message') or {}).get('content')
    if isinstance(c, list) and any(isinstance(x, dict) and x.get('type') == 'tool_result' for x in c): return False
    return not text_of(r).lstrip().startswith('Stop hook feedback')

try:
    import importlib.util
    spec = importlib.util.spec_from_file_location('transcript_tail', lib)
    tt = importlib.util.module_from_spec(spec); spec.loader.exec_module(tt)
    rows = tt.tail_until(tp, is_prompt)
except Exception:
    rows = []
    try:
        for line in open(tp, encoding='utf-8', errors='replace'):
            try: rows.append(json.loads(line))
            except Exception: continue
    except OSError:
        warn('transcript ilegível')
    idx = max([i for i, r in enumerate(rows) if is_prompt(r)], default=0)
    rows = rows[idx:]
if not rows or not is_prompt(rows[0]):
    sys.exit(0)
start = rows[0]

# ── o texto do assistente neste turno e os Bash com o seu resultado ──
said, bash, results = [], {}, {}
for r in rows[1:]:
    c = (r.get('message') or {}).get('content')
    if r.get('type') == 'assistant' and isinstance(c, list):
        for x in c:
            if not isinstance(x, dict): continue
            if x.get('type') == 'text': said.append(x.get('text', ''))
            elif x.get('type') == 'tool_use' and x.get('name') == 'Bash':
                i_ = x.get('input') or {}
                bash[x.get('id')] = str(i_.get('command') or '') if isinstance(i_, dict) else ''
    elif r.get('type') == 'user' and isinstance(c, list):
        for x in c:
            if isinstance(x, dict) and x.get('type') == 'tool_result':
                rc = x.get('content')
                if isinstance(rc, list):
                    rc = '\n'.join(y.get('text', '') for y in rc if isinstance(y, dict) and y.get('type') == 'text')
                results[x.get('tool_use_id')] = str(rc or '')
said = '\n'.join(said)

# ── o slug do core: a constante do próprio verificado (o pr-ready só mede o core) ──
root = os.environ.get('ONION_MERGE_PRECHECK_ROOT') or ''
core = ''
try:
    for l in open(os.path.join(root, 'ops', 'pr-merge-verified.sh'), encoding='utf-8', errors='replace'):
        if l.startswith('_PMV_CORE_CONST='):
            core = l.split('=', 1)[1].strip().strip('"\'').lower(); break
except OSError:
    pass

def foreign(line):
    """a linha mira outro repo (--repo/-R com slug que não é o do core, ou core ilegível): o pr-ready não a mede"""
    m = re.search(r'(?<![\w-])(?:--repo|-R)(?:=|\s+)["\']?([^\s"\'`]+)', line)
    if not m: return False
    slug = re.sub(r'^(?:git@[^:]+:|ssh://git@[^/]+/|https?://(?:[^@/]+@)?[^/]+/|github\.com/)', '', m.group(1).lower())
    slug = re.sub(r'\.git$', '', slug).rstrip('/')
    return not core or slug != core

# ── os N pedidos ao maestro: o comando de merge COM --maestro afirmado, na mesma linha ──
# «sem --maestro», «nunca --maestro», «não --maestro» é o contrário de entregar o comando (refutador isolado, 02/12)
NEG = re.compile(r'(?i)\b(?:sem|nunca|n[ãa]o|without|never)\s+[`"\'(]*--maestro')
Q = r'[`"\']*'
wanted = []
def segment(line, i):
    """o comando que começa em i, até o separador de shell: o --repo de OUTRO comando da linha não o isenta"""
    return re.split(r'[;|&]', line[i:], maxsplit=1)[0]
for line in said.splitlines():
    if '--maestro' not in NEG.sub('', line): continue
    for m in re.finditer(r'pr-merge-verified\.sh' + Q + r'\s+' + Q + r'#?(\d+)\b', line):
        if not foreign(segment(line, m.start())): wanted.append(m.group(1))
    # merge-serial: a série inteira (o --maestro dele chega com o PR da palavra por lote; até lá a linha não existe)
    for m in re.finditer(r'merge-serial\.sh' + Q + r'((?:\s+' + Q + r'(?:--[A-Za-z0-9-]+|#?\d+)' + Q + r')+)', line):
        if not foreign(segment(line, m.start())): wanted += re.findall(r'(?<![\w-])#?(\d+)\b', m.group(1))
wanted = list(dict.fromkeys(wanted))
if not wanted:
    sys.exit(0)

# o pr-ready INVOCADO (bash/sh/./caminho no início de um comando), nunca citado: `grep … pr-ready.sh` e `cat ops/pr-ready.sh` (core-only)
# não são a medição, mesmo que a saída traga uma linha PRONTO (2ª passada do refutador, 02/12)
INVOKE = re.compile(r'(?:^|[;&|(]|\bdo|\bthen)\s*(?:[A-Za-z_][A-Za-z0-9_]*=\S*\s+)*(?:(?:timeout\s+\S+|env|exec|bash|sh)\s+)*(?:\./|\S*/)?pr-ready\.sh\b')

def ready_for(n):
    """→ ('ok'|'closed'|None, sha): a ÚLTIMA execução do pr-ready que falou do PR <n> neste turno, pelo resultado dela.
    O N vem da SAÍDA (o pr-ready a imprime com o próprio N), então `pr-ready.sh $N` e o laço valem; a ordem é a do
    transcript, e uma FALTA depois de um PRONTO derruba o PRONTO (refutador isolado, 02/12)."""
    got, sha = None, ''
    en = re.escape(n)
    for tid, cmd in bash.items():
        if not INVOKE.search(cmd): continue
        out = results.get(tid, '')
        m = re.search(r'PRONTO — PR #' + en + r' @ ([0-9a-f]{7,40})', out)
        if m: got, sha = 'ok', m.group(1)
        elif re.search(r'PR #' + en + r' está (MERGED|CLOSED), não OPEN', out): got, sha = 'closed', ''
        elif re.search(r'pr-ready\.sh' + Q + r'\s+' + Q + en + r'(?!\d)', cmd): got, sha = None, ''
        # a linha FALTA não traz o N: sem N literal no comando ($N, laço), uma FALTA derruba o PRONTO (2ª passada, 02/12)
        elif re.search(r'^FALTA ', out, re.M) and not re.search(r'pr-ready\.sh' + Q + r'\s+' + Q + r'#?\d', cmd):
            got, sha = None, ''
    return got, sha

import time
GH_DEADLINE = time.monotonic() + 10   # orçamento TOTAL do gh no hook (o teto do registro é 20 s)
def live(n):
    """→ (head, estado) medidos agora pelo gh; ('', '') quando não deu para medir (a guarda cala sobre o head)."""
    if os.environ.get('ONION_MERGE_PRECHECK_GH', 'on') == 'off': return '', ''
    left = GH_DEADLINE - time.monotonic()
    if left < 1: return '', ''
    gh = os.environ.get('ONION_MERGE_PRECHECK_GH_BIN') or 'gh'
    try:
        p = subprocess.run([gh, 'pr', 'view', n, '--json', 'headRefOid,state', '-q', '.headRefOid + " " + .state'],
                           capture_output=True, text=True, timeout=min(8, left), cwd=root or None)
    except (OSError, subprocess.SubprocessError):
        return '', ''
    f = p.stdout.split()
    if p.returncode != 0 or len(f) != 2 or not re.fullmatch(r'[0-9a-f]{40}', f[0]): return '', ''
    return f[0], f[1]

reasons = []
for n in wanted:
    got, sha = ready_for(n)
    if got == 'closed':
        continue
    h, st = live(n)
    if st in ('MERGED', 'CLOSED'):   # PR já fechado, medido agora: a menção é relato, não entrega
        continue
    if got != 'ok':
        reasons.append(f'o comando de merge do PR #{n} com --maestro saiu sem `ops/pr-ready.sh {n}` PRONTO neste turno '  # (core-only)
                       f'(ausente, ou deu FALTA). Rode `bash ops/pr-ready.sh {n}` em primeiro plano e só entregue o comando com '  # (core-only)
                       f'PRONTO; com FALTA, cure ou diga ao maestro o que falta em vez do comando')
        continue
    if h and not h.startswith(sha):
        reasons.append(f'o PRONTO do PR #{n} foi medido no head {sha} e o head agora é {h[:12]}: o PR mudou depois da '
                       f'medição. Rode `bash ops/pr-ready.sh {n}` de novo e só entregue o comando com PRONTO')  # (core-only)
if not reasons:
    sys.exit(0)

# anti-laço com teto: o mesmo turno barra no máximo 3 vezes
state = os.environ.get('ONION_MERGE_PRECHECK_STATE_DIR') or os.path.join(
    os.environ.get('XDG_STATE_HOME') or os.path.expanduser('~/.local/state'), 'onion/merge-precheck')
key = f'{start.get("uuid") or start.get("timestamp") or "?"}'
safe = sid if re.fullmatch(r'[A-Za-z0-9_-]{1,128}', sid) else 'nosid'
cp = os.path.join(state, f'merge-precheck-{safe}.count')
try:
    k0, n0 = open(cp, encoding='utf-8').read().split('\t')[:2]
    cnt = int(n0) if k0 == key else 0
except (OSError, ValueError):
    cnt = 0
if active and cnt >= 3:
    print('🔀 stop-merge-command-precheck: o mesmo turno já foi barrado 3 vezes; deixo sair (teto anti-laço). '
          'A exigência segue aberta: ' + ' | '.join(reasons), file=sys.stderr)
    sys.exit(0)
try:
    os.makedirs(state, exist_ok=True)
    fd = os.open(cp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, 'w', encoding='utf-8') as fh: fh.write(f'{key}\t{cnt + 1}\n')
except OSError as e:
    print(f'🔀 stop-merge-command-precheck: não gravei o contador anti-laço ({e}); deixo sair. A exigência segue aberta: '
          + ' | '.join(reasons), file=sys.stderr)
    sys.exit(0)
print('🔀 Comando de merge ao maestro sem a medição (SAC-670; rode ops/pr-ready.sh N e só entregue o comando com PRONTO):',  # (core-only)
      file=sys.stderr)
for r in reasons: print(f'  · {r}', file=sys.stderr)
sys.exit(2)
PY
