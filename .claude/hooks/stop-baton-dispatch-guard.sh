#!/usr/bin/env bash
# =============================================================================
# stop-baton-dispatch-guard.sh — hook Stop: a batida do /meta:baton não encerra o turno sem fazer o que exigiu
#
# POR QUÊ : noite de 2026-11-29 (SAC-584). O /loop do /meta:baton disparava a cada ~30 min e a sessão do core
#           trocava o medidor por consultas avulsas de `gh`: o baton-pulse.sh nunca rodou, a oferta nem
#           apareceu, e o core ficou 5 h ocioso com carga abaixo de 3 e backlog cheio. Palavra do maestro,
#           verbatim: «mais que memoria tem que virar maquinaria, o proprio loop estava rodando e voce nao fez
#           nada». Regra escrita na página do comando não bastou; este hook é a cura de mecanismo.
#
# BARRA (exit 2) o fim do turno em dois casos:
#   (1) o turno veio de um disparo do /loop do /meta:baton (`<command-name>/loop</command-name>` com
#       `meta:baton` nos argumentos) e NÃO rodou o medidor: nenhum Bash com `baton-pulse.sh` no turno;
#   (2) o turno RODOU o medidor e o último pulso desta sessão, gravado NESTE turno, emitiu «DESPACHAR: <card>» (o carimbo
#       <estado>/last-pulse-<sessão>.tsv, escrito pelo baton-pulse.sh) e o turno não abriu nenhum Agent nem
#       comentou ou transicionou o card pelo tm.sh (`tm.sh comment.add|status.transition <card>`).
#
# COMO    : Stop recebe JSON com session_id, transcript_path e stop_hook_active. O turno é tudo depois da
#           ÚLTIMA linha de usuário que é prompt (nem isMeta, nem tool_result, nem «Stop hook feedback»); a
#           cauda do transcript vem de lib/transcript-tail.py (teto e fail-safe dele). O estado é
#           BATON_STATE_DIR (padrão ~/.local/state/onion/baton, o mesmo do pulso).
#           ANTI-LAÇO COM TETO: com stop_hook_active, segue julgando, mas barra no máximo 3 vezes o MESMO
#           turno (contador em <estado>/stop-guard-<sessão>.count); na 4ª deixa sair e DIZ no stderr.
#           Contador que não grava (disco cheio, estado só leitura) = sai 0 e diz: sem ele o teto não segura.
#           FALHA ABERTA e dita: sem python3, transcript ilegível ou entrada torta, sai 0 (um Stop que falha
#           fechado prende a sessão). ONION_BATON_STOP_GUARD=off desliga (escape declarado).
#
# USO     : registrado em .claude/settings.json → hooks.Stop. Bancada: lint-selftest.sh
#           (run_baton_stop_guard_selftests), com caso e mutante para cada barra.
# =============================================================================
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ "${ONION_BATON_STOP_GUARD:-on}" = "off" ] && exit 0
command -v python3 >/dev/null 2>&1 || exit 0
input="$(cat)"
tf="$(mktemp)" || exit 0
trap 'rm -f "${tf}"' EXIT
printf '%s' "${input}" > "${tf}"
python3 -I - "${tf}" "${HERE}/lib/transcript-tail.py" <<'PY'
import json, os, re, sys, time, datetime
inp, lib = sys.argv[1], sys.argv[2]
try:
    d = json.load(open(inp, encoding='utf-8'))
except Exception:
    sys.exit(0)
tp = d.get('transcript_path') or ''
sid = str(d.get('session_id') or '')
active = bool(d.get('stop_hook_active'))
if not tp or not os.path.isfile(tp):
    sys.exit(0)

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
        sys.exit(0)
    idx = max([i for i, r in enumerate(rows) if is_prompt(r)], default=0)
    rows = rows[idx:]
if not rows or not is_prompt(rows[0]):
    sys.exit(0)
start = rows[0]
prompt = text_of(start)

def ts_epoch(r):
    t = r.get('timestamp')
    if not t: return None
    try: return datetime.datetime.fromisoformat(str(t).replace('Z', '+00:00')).timestamp()
    except ValueError: return None
t0 = ts_epoch(start)

tools = []   # (nome, comando-ou-'')
for r in rows[1:]:
    if r.get('type') != 'assistant': continue
    for c in (r.get('message') or {}).get('content') or []:
        if isinstance(c, dict) and c.get('type') == 'tool_use':
            inp_ = c.get('input') or {}
            tools.append((c.get('name') or '', str(inp_.get('command') or '') if isinstance(inp_, dict) else ''))

reasons = []
# (1) disparo do /loop do /meta:baton sem o medidor
loop_baton = (re.search(r'<command-name>/?loop</command-name>', prompt) is not None
              and re.search(r'<command-args>[^<]*meta:baton', prompt) is not None)
# RODOU = INVOCOU o script, lido por TOKENS (shlex) em cada segmento do comando: o COMANDO do segmento, depois de
# atribuições VAR=… e de envoltórios (timeout N, nohup, setsid, command, exec, env, nice, time), é `bash|sh [opções]
# <…>baton-pulse.sh` (o `-c '…'` é lido por dentro; `bash -n` só confere sintaxe e não conta) ou o próprio caminho do
# script. Ler, grepar, diferenciar, copiar ou comentar o arquivo NÃO é batida. A 1ª e a 2ª forma (substring e regex)
# contavam `git diff`, `LC_ALL=C grep`, `bash -n` e comentário como batida, e não viam `bash -c` nem o caminho entre aspas
# (3ª passada do refutador isolado, 29/11).
import shlex
WRAP = {'timeout', 'nohup', 'setsid', 'command', 'exec', 'env', 'nice', 'time'}
def _is_pulse_path(t): return re.search(r'(?:^|/)baton-pulse\.sh$', t.split('>')[0].strip('\'"')) is not None
def runs_pulse(cmd, depth=0):
    if depth > 3: return False
    cmd = cmd.replace('$(', ' ( ').replace('`', ' ` ')
    for seg in re.split(r'&&|\|\||[;|&\n(){}`]', cmd):
        try: toks = shlex.split(seg, comments=True)
        except ValueError: toks = seg.split()
        i = 0
        while i < len(toks) and (re.match(r'^[A-Za-z_][A-Za-z0-9_]*=', toks[i]) or toks[i] in WRAP
                                 or (i > 0 and toks[i - 1] in WRAP and (toks[i].startswith('-') or re.fullmatch(r'[0-9.]+[smhd]?', toks[i])))):
            i += 1
        if i >= len(toks): continue
        head = toks[i]
        if head in ('bash', 'sh') or head.endswith(('/bash', '/sh')):
            j = i + 1
            while j < len(toks) and toks[j].startswith('-'):
                if toks[j] == '-n': break
                if toks[j] == '-c':
                    if j + 1 < len(toks) and runs_pulse(toks[j + 1], depth + 1): return True
                    break
                j += 1
            else:
                if j < len(toks) and _is_pulse_path(toks[j]): return True
        elif _is_pulse_path(head):
            return True
    return False
ran_pulse = any(n == 'Bash' and runs_pulse(cmd) for n, cmd in tools)
if loop_baton and not ran_pulse:
    reasons.append('este turno veio do /loop do /meta:baton e NÃO rodou o medidor. Rode '
                   '`bash .claude/validation/baton-pulse.sh --quiet --last-sha <sha> --self "$CLAUDE_CODE_SESSION_ID"` '
                   '(consulta avulsa de gh não substitui a batida)')

# (2) o carimbo deste turno exigiu DESPACHAR e nada foi despachado nem registrado no card
state = os.environ.get('BATON_STATE_DIR') or os.path.join(os.environ.get('XDG_STATE_HOME') or os.path.expanduser('~/.local/state'), 'onion/baton')
cards = []
if sid and re.fullmatch(r'[A-Za-z0-9_-]{1,128}', sid):
    sp = os.path.join(state, f'last-pulse-{sid}.tsv')
    try:
        lines = open(sp, encoding='utf-8').read().splitlines()
        head = lines[0].split('\t') if lines else []
        pe = int(head[1]) if len(head) >= 2 and head[0] == 'pulse' and head[1].isdigit() else None
        if pe is not None and (t0 is None or pe >= t0 - 1):
            cards = [l.split('\t')[1] for l in lines[1:] if l.startswith('dispatch\t') and len(l.split('\t')) >= 2]
    except (OSError, ValueError):
        cards = []
# o carimbo só cobra o turno que RODOU o medidor (Bash com baton-pulse.sh): o pulso rodado por outro caminho (o
# restart-drain do /meta:restart, um subagente que herda o id da sessão) não vira exigência para este turno (refutador
# isolado, 29/11). LIMITE DECLARADO: a injeção `!` da página do /meta:baton mostra o DESPACHAR ao modelo sem Bash no
# transcript; no /loop o caso (1) força o Bash do medidor, mas o /meta:baton MANUAL fica sem esta cobrança.
if cards and ran_pulse:
    opened = any(n in ('Agent', 'Task') for n, _ in tools)
    noted = any(n == 'Bash' and 'tm.sh' in cmd and re.search(r'\b(comment\.add|status\.transition)\b', cmd)
                and any(re.search(r'(?<![A-Za-z0-9_-])' + re.escape(c) + r'(?![A-Za-z0-9_-])', cmd) for c in cards)
                for n, cmd in tools)
    if not (opened or noted):
        reasons.append('o pulso deste turno exigiu DESPACHAR (' + ', '.join(cards) + ') e o turno não abriu agente nem '
                       'registrou no card. Despache agora (Agent nomeado) ou diga no card por que não: '
                       '`bash .claude/utils/task-manager/tm.sh comment.add <card> "não despacho porque …"`')
if not reasons:
    sys.exit(0)

# anti-laço com teto: o mesmo turno barra no máximo 3 vezes
key = f'{start.get("uuid") or start.get("timestamp") or "?"}'
cp = os.path.join(state, f'stop-guard-{sid or "nosid"}.count')
n = 0
try:
    k0, n0 = open(cp, encoding='utf-8').read().split('\t')[:2]
    n = int(n0) if k0 == key else 0
except (OSError, ValueError):
    n = 0
if active and n >= 3:
    print('🥁 stop-baton-dispatch-guard: o mesmo turno já foi barrado 3 vezes; deixo sair (teto anti-laço). '
          'A exigência segue aberta: ' + ' | '.join(reasons), file=sys.stderr)
    sys.exit(0)
try:
    os.makedirs(state, exist_ok=True)
    fd = os.open(cp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, 'w', encoding='utf-8') as fh: fh.write(f'{key}\t{n + 1}\n')
except OSError as e:
    # sem contador o teto anti-laço não segura e a sessão ficaria presa: falha ABERTA e dita (refutador isolado, 29/11)
    print(f'🥁 stop-baton-dispatch-guard: não gravei o contador anti-laço ({e}); deixo sair. A exigência segue aberta: '
          + ' | '.join(reasons), file=sys.stderr)
    sys.exit(0)
print('🥁 A batida não encerra o turno assim (SAC-584; o pulso mede e exige, a sessão despacha):', file=sys.stderr)
for r in reasons: print(f'  · {r}', file=sys.stderr)
sys.exit(2)
PY
