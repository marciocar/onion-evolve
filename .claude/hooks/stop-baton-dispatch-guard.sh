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
# BARRA (exit 2) o fim do turno nestes casos:
#   (1) o turno veio de um disparo do /loop do /meta:baton (`<command-name>/loop</command-name>` com
#       `meta:baton` nos argumentos) e NÃO rodou o medidor: nenhum carimbo do pulso desta sessão com hora neste turno;
#   (2) o último pulso desta sessão, gravado NESTE turno, emitiu «DESPACHAR: <card>» (o carimbo
#       <estado>/last-pulse-<sessão>.tsv, escrito pelo baton-pulse.sh) e o turno não abriu nenhum Agent nem
#       comentou ou transicionou o card pelo tm.sh (`tm.sh comment.add|status.transition <card>`);
#   (3) o carimbo deste turno subiu um card na ESCADA (SAC-599: ESCALATE_PEER ou ESCALATE_NEW_SESSION) e o turno não
#       mandou a mensagem à par, não abriu a sessão nem registrou no card;
#   (4) o carimbo deste turno exigiu DRENAR (SAC-1293: carga alta e fila parada) e o turno não mandou SendMessage
#       não-falho a nenhuma sessão nem comentou, sem erro, num card (`tm.sh comment.add <CARD>`; grep/cat/sed/rg/echo não
#       contam, nem status.transition; o id vem do ID_OK do create-search-gate.py (fonte única));
#   (5) o carimbo deste turno exigiu OFFLOAD (o card [core] para a rota declarada) e o turno não mandou SendMessage
#       não-falho ao ENDEREÇO da rota (exato, ou com o « [ref]» que a ferramenta pede) nem registrou no próprio card.
#   (6) a sessão gravou neste turno uma recusa com prazo (`baton-pulse.sh --refuse <card>`) e não comentou no próprio card,
#       ou, se é nó do grafo, num card com o id do nó (SAC-1732, KG-vps-967). Vale sempre, com ou sem agente aberto e com ou
#       sem o card no carimbo; a mensagem dá o comando que falta.
#   LIMITE DA v1 (declarado): o DRENAR se cumpre com mensagem a QUALQUER sessão, porque o hook só vê o destinatário. A
#   v2 cobra a mensagem às sessões donas dos processos que mais consomem CPU.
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
# LINHA DE FIM DE TURNO (SAC-1344, 17/12): antes de julgar, e fora do julgamento, o hook acrescenta UMA linha TSV em
#           <estado>/turn-lines.tsv (0600, append sob flock; a poda de 14 dias é da batida, no baton-pulse.sh). Medido em
#           16/12: 12 paradas indevidas do core em 7 dias (5,0 h) e outros 23 vazios (16,7 h) sem prova, porque nada gravava
#           o estado no fim do turno. Só medidas, nunca texto de mensagem. Colunas:
#             v1 · início do turno · fim do turno · sessão · load1 · hora do último pulso da sessão · vagas livres · teto ·
#             cards prontos · agentes rodando · colegas vivos (estes cinco do carimbo `measure` do pulso) · tarefas de fundo
#             vivas (filhos do processo do Claude Code cujo cmdline é o shell-snapshot do Bash, medidos agora) · motivo
#           «-» = não medido. O MOTIVO é a classe do marcador `⏸ espera: <classe>` na última resposta (maestro, ci, carga,
#           agente, tarefa, revisao, cota, fim, nada); classe fora da lista vira «?», sem marcador vira «-». Falha ao gravar
#           (permissão, disco cheio, trava ocupada) NÃO muda o rc: diz a lacuna no stderr. O medidor (idle-meter.sh) conta o
#           turno sem linha como lacuna SÓ quando a sessão rodou o pulso nele; sem pulso, o turno sem linha some no vazio em
#           volta. O INÍCIO do turno é o 1º prompt depois da última marca de fim de turno (stop_hook_summary/turn_duration),
#           não o último prompt: mensagem no meio do turno não o recomeça. Um `!` (bash-input/stdout) e um comando local
#           (`<command-name>` com `<local-command-stdout>`) não abrem turno. Sem marca no trecho (1º Stop da sessão,
#           subtype renomeado) vale o último prompt SÓ com o arquivo até 8 MiB
#           (ONION_TURN_MARK_MAX_BYTES): sem marca nos últimos 8 MiB, ausente ou distante, o início sai «-»
#           (lacuna declarada, sem a leitura inteira). Limite: com Esc, o início pode recuar até o prompt
#           interrompido (4 de 8 casos medidos).
#           Leitor: .claude/validation/idle-meter.sh.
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
python3 -I - "${tf}" "${HERE}/lib/transcript-tail.py" "${HERE}/../utils/task-manager/create-search-gate.py" <<'PY'
import json, os, re, sys, time, datetime
inp, lib, id_src = sys.argv[1], sys.argv[2], os.path.normpath(sys.argv[3])
try:
    d = json.load(open(inp, encoding='utf-8'))
except Exception:
    sys.exit(0)
if not isinstance(d, dict): sys.exit(0)   # JSON que não é objeto (`[]`): nada a julgar
tp = d.get('transcript_path') or ''
sid = str(d.get('session_id') or '')
active = bool(d.get('stop_hook_active'))

def _msg(r):
    m = r.get('message') if isinstance(r, dict) else None
    return m if isinstance(m, dict) else {}

def text_of(r):
    c = _msg(r).get('content')
    if isinstance(c, str): return c
    if isinstance(c, list):
        return '\n'.join(x.get('text', '') for x in c if isinstance(x, dict) and x.get('type') == 'text')
    return ''

def is_prompt(r):
    if not isinstance(r, dict) or r.get('type') != 'user' or r.get('isMeta'): return False
    c = _msg(r).get('content')
    if isinstance(c, list) and any(isinstance(x, dict) and x.get('type') == 'tool_result' for x in c): return False
    return not text_of(r).lstrip().startswith('Stop hook feedback')

def ts_epoch(r):
    t = r.get('timestamp')
    if not t: return None
    try: return datetime.datetime.fromisoformat(str(t).replace('Z', '+00:00')).timestamp()
    except ValueError: return None

state = os.environ.get('BATON_STATE_DIR') or os.path.join(os.environ.get('XDG_STATE_HOME') or os.path.expanduser('~/.local/state'), 'onion/baton')
SID_OK = bool(sid and re.fullmatch(r'[A-Za-z0-9_-]{1,128}', sid))
REASONS = ('maestro', 'ci', 'carga', 'agente', 'tarefa', 'revisao', 'cota', 'fim', 'nada')

def _bg_tasks():
    """Tarefas de fundo vivas: filhos do processo do Claude Code cujo cmdline é o shell-snapshot do Bash. None = não medi."""
    proc = os.environ.get('BATON_PROC') or '/proc'
    pid = os.environ.get('ONION_TURN_LINE_CLAUDE_PID') or ''
    mine = set()
    if not pid:   # sobe a árvore a partir do hook até o binário do Claude Code (no máximo 8 níveis)
        cur = os.getppid()
        for _ in range(8):
            mine.add(str(cur))
            try: argv0 = open(f'{proc}/{cur}/cmdline', 'rb').read().split(b'\0')[0]
            except OSError: return None
            if os.path.basename(argv0) == b'claude' or b'/claude/versions/' in argv0: pid = str(cur); break
            try: cur = int(open(f'{proc}/{cur}/stat', 'rb').read().rsplit(b')', 1)[1].split()[1])
            except (OSError, IndexError, ValueError): return None
            if cur <= 1: return None
        else:
            return None
    kids = []
    try:
        for t in os.listdir(f'{proc}/{pid}/task'):
            try: kids += open(f'{proc}/{pid}/task/{t}/children', 'rb').read().split()
            except OSError: continue
    except OSError:
        return None
    n = 0
    for k in kids:
        k = k.decode()
        if k in mine: continue
        try: cl = open(f'{proc}/{k}/cmdline', 'rb').read()
        except OSError: continue
        if b'/shell-snapshots/snapshot-' in cl: n += 1
    return n

def _reason(rows_):
    for r in reversed(rows_):
        if r.get('type') != 'assistant': continue
        t = text_of(r)
        if not t.strip(): continue
        m = None
        for m in re.finditer(r'(?im)^[ \t>*_-]*⏸\uFE0F?[ \t]*espera[ \t]*:[ \t]*([A-Za-zçãéá-]+)', t): pass
        if not m: return '-'
        c = m.group(1).lower().replace('ç', 'c').replace('ã', 'a').replace('é', 'e').replace('á', 'a')
        return c if c in REASONS else '?'
    return '-'

def write_turn_line(t0_, rows_):
    """SAC-1344: uma linha por fim de turno, só medidas. Nunca muda o rc; a falha é dita no stderr."""
    try:
        import fcntl
        def _m(v): return '-' if v is None else str(v)
        try: load1 = open(os.environ.get('BATON_LOADAVG') or '/proc/loadavg').read().split()[0]; float(load1)
        except (OSError, IndexError, ValueError): load1 = '-'
        pe, meas = '-', ('-',) * 5
        if SID_OK:
            try:
                for l in open(os.path.join(state, f'last-pulse-{sid}.tsv'), encoding='utf-8').read().splitlines():
                    f = l.split('\t')
                    if f[0] == 'pulse' and len(f) >= 2 and f[1].isdigit(): pe = f[1]
                    elif f[0] == 'measure' and len(f) == 6 and all(x == '-' or x.isdigit() for x in f[1:]): meas = tuple(f[1:])
            except OSError:
                pass
        reason = _reason(rows_) if rows_ else '-'
        line = '\t'.join(['v1', _m(None if t0_ is None else int(t0_)), str(int(time.time())), sid if SID_OK else '-', load1, pe,
                          *meas, _m(_bg_tasks()), reason]) + '\n'
        os.makedirs(state, exist_ok=True)
        fd = os.open(os.path.join(state, 'turn-lines.tsv'), os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
        try:
            os.fchmod(fd, 0o600)   # a ACL padrão do diretório vence o modo do open (medido no cache do backlog)
            for _i in range(40):   # a batida segura a trava só na poda (milissegundos); ocupada por 0,2 s = lacuna dita
                try: fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB); break
                except BlockingIOError: time.sleep(0.005)
            else:
                raise OSError('trava ocupada por 0,2 s')
            data = line.encode('utf-8')
            if os.write(fd, data) != len(data): raise OSError('escrita parcial')
        finally:
            os.close(fd)
    except Exception as e:   # NUNCA barra o turno: a lacuna fica dita
        print(f'🥁 stop-baton-dispatch-guard: linha de fim de turno NÃO gravada ({type(e).__name__}: {e}); lacuna no medidor de paradas',
              file=sys.stderr)

if not tp or not os.path.isfile(tp):
    write_turn_line(None, [])
    sys.exit(0)

def is_turn_mark(r):
    """A marca de FIM de turno que o harness grava DEPOIS dos hooks Stop: no Stop de agora, a última é a do turno anterior."""
    return isinstance(r, dict) and r.get('type') == 'system' and r.get('subtype') in ('stop_hook_summary', 'turn_duration')

_SHELL_FORMS = ('<bash-input>', '<bash-stdout>', '<bash-stderr>', '<local-command-stdout>', '<local-command-stderr>')

def turn_first_of(rows_):
    """O 1º prompt que ABRE o turno, nas linhas que começam na marca. Um `!` (bash-input/stdout) e um comando local
    (`<command-name>` seguido de `<local-command-stdout>`) entre turnos não abrem turno: não são candidatos."""
    for i, r in enumerate(rows_):
        if not is_prompt(r): continue
        t = text_of(r).lstrip()
        if t.startswith(_SHELL_FORMS): continue
        if t.startswith('<command-name>'):
            nx = next((x for x in rows_[i + 1:] if x.get('type') in ('user', 'assistant')), None)
            if nx is not None and nx.get('type') == 'user' and text_of(nx).lstrip().startswith('<local-command-std'): continue
        return r
    return None

try: MARK_CAP = int(os.environ.get('ONION_TURN_MARK_MAX_BYTES', ''))
except ValueError: MARK_CAP = -1
if MARK_CAP < 0: MARK_CAP = 8 * 1024 * 1024   # negativo vale o padrão, como o max_bytes() da lib
turn_gap = False   # a marca não apareceu no teto: o início do turno fica «-» (lacuna declarada), nunca chutado

try:
    import importlib.util
    spec = importlib.util.spec_from_file_location('transcript_tail', lib)
    tt = importlib.util.module_from_spec(spec); spec.loader.exec_module(tt)
    # UMA leitura no caso comum: da última marca de fim de turno (do turno ANTERIOR) até o fim. O julgamento segue com as
    # linhas desde o ÚLTIMO prompt, idênticas às do tail_until(is_prompt); sem prompt depois da marca (o re-turno de um Stop
    # barrado), cai na leitura de antes
    # Teto duro de MARK_CAP bytes. Trecho que não começa numa marca (transcrito sem marca nenhuma: o 1º Stop da sessão, ou
    # o harness renomeou o subtype; ou a marca além do teto) cai na leitura antiga; além do teto, o início vira lacuna
    wide = tt.tail_until(tp, is_turn_mark, cap=MARK_CAP, full_on_cap=False)
    wide = [r for r in wide if isinstance(r, dict)]   # linha que não é objeto JSON não derruba o hook
    _pi = [i for i, r in enumerate(wide) if is_prompt(r)]
    if _pi and is_turn_mark(wide[0]):
        rows, turn_first = wide[_pi[-1]:], turn_first_of(wide)
        turn_gap = turn_first is None   # depois da marca só `!`/comando local: o início não é chutado na linha do shell
    else:
        rows, turn_first = [r for r in tt.tail_until(tp, is_prompt) if isinstance(r, dict)], None
        turn_gap = not (wide and is_turn_mark(wide[0])) and os.path.getsize(tp) > MARK_CAP
except Exception:
    rows = []
    try:
        for line in open(tp, encoding='utf-8', errors='replace'):
            try: rows.append(json.loads(line))
            except Exception: continue
            if not isinstance(rows[-1], dict): rows.pop()
    except OSError:
        write_turn_line(None, [])
        sys.exit(0)
    _mk = max([i for i, r in enumerate(rows) if is_turn_mark(r)], default=-1)
    turn_first = turn_first_of(rows[_mk:]) if _mk >= 0 else None
    turn_gap = _mk >= 0 and turn_first is None and any(is_prompt(r) for r in rows[_mk:])   # o t14 também aqui
    idx = max([i for i, r in enumerate(rows) if is_prompt(r)], default=0)
    rows = rows[idx:]
if not rows or not is_prompt(rows[0]):
    write_turn_line(None, rows)
    sys.exit(0)
start = rows[0]
prompt = text_of(start)
t0 = ts_epoch(start)
# a linha grava o INÍCIO do turno: o 1º prompt depois da última marca de fim de turno, não o último prompt (uma mensagem do
# maestro no meio do turno não o recomeça; a 2ª passada isolada de 17/12 mediu 2,5% dos prompts chegando depois de um tool_use)
write_turn_line(None if turn_gap else ts_epoch(turn_first) if turn_first is not None else t0, rows)

tools, failed = [], set()   # (nome, comando-ou-destinatário, id) · ids cujo resultado veio com is_error
for r in rows[1:]:
    if r.get('type') == 'user':
        for c in _msg(r).get('content') or []:
            if isinstance(c, dict) and c.get('type') == 'tool_result' and c.get('is_error'): failed.add(c.get('tool_use_id'))
        continue
    if r.get('type') != 'assistant': continue
    for c in _msg(r).get('content') or []:
        if isinstance(c, dict) and c.get('type') == 'tool_use':
            inp_ = c.get('input') or {}
            # Bash → o comando; SendMessage → o destinatário (o repasse da escada de escalada se cumpre por ele)
            tools.append((c.get('name') or '', str(inp_.get('command') or inp_.get('to') or '') if isinstance(inp_, dict) else '', c.get('id')))

reasons = []
# O SINAL DE «RODOU O MEDIDOR» é o CARIMBO que o próprio pulso grava (<estado>/last-pulse-<sessão>.tsv), com hora no
# turno de agora. Ler o comando de shell não converge: a substring, a regex e o parser por tokens erraram em passadas
# seguidas do refutador isolado (29/11), contando `git diff`, comentário e heredoc como batida e deixando de ver `if …;
# then bash …`, `sudo bash …` e `source …`. O carimbo é dado de máquina, escrito por quem rodou. Vale qualquer caminho
# que rodou o pulso nesta sessão neste turno: o Bash, a injeção `!` da página e um subagente da sessão (que herda o id).
# Carimbo que não grava (lacuna dita pelo pulso) deixa o /loop barrado até o teto anti-laço.
cards, esc, stamp_in_turn, drain, offload = [], [], False, None, None
if sid and re.fullmatch(r'[A-Za-z0-9_-]{1,128}', sid) and t0 is not None:
    sp = os.path.join(state, f'last-pulse-{sid}.tsv')
    try:
        lines = open(sp, encoding='utf-8').read().splitlines()
        head = lines[0].split('\t') if lines else []
        pe = int(head[1]) if len(head) >= 2 and head[0] == 'pulse' and head[1].isdigit() else None
        if pe is not None and pe >= int(t0):
            stamp_in_turn = True
            cards = [l.split('\t')[1] for l in lines[1:] if l.startswith('dispatch\t') and len(l.split('\t')) >= 2]
            esc = [tuple(l.split('\t')[1:4]) for l in lines[1:] if l.startswith('escalate\t') and len(l.split('\t')) >= 4]
            drain = next((l.split('\t')[1:3] for l in lines[1:] if l.startswith('drain\t') and len(l.split('\t')) >= 3), None)
            offload = next((l.split('\t')[1:4] for l in lines[1:] if l.startswith('offload\t') and len(l.split('\t')) >= 4), None)
    except (OSError, ValueError):
        pass
ran_pulse = stamp_in_turn

# (1) disparo do /loop do /meta:baton sem o medidor
loop_baton = (re.search(r'<command-name>/?loop</command-name>', prompt) is not None
              and re.search(r'<command-args>[^<]*meta:baton', prompt) is not None)
if loop_baton and not ran_pulse:
    reasons.append('este turno veio do /loop do /meta:baton e NÃO rodou o medidor (nenhum carimbo do pulso desta sessão '
                   'neste turno). Rode `bash .claude/validation/baton-pulse.sh --quiet --last-sha <sha> --self '
                   '"$CLAUDE_CODE_SESSION_ID"` (consulta avulsa de gh não substitui a batida)')

# A RECUSA COM PRAZO (KG-vps-554): `baton-pulse.sh --refuse <card>`, gravada por ESTA sessão neste turno
# em <estado>/refusals.tsv, com motivo e ainda no prazo. Ilegível, torta ou com hora além de agora + 60 s não vale.
# Ela guarda o prazo; o motivo vai no comentário do card, cobrado na barra (6).
def reason_ok(r):   # 3 palavras e 10 letras, e não uma letra só repetida; a mesma régua no --refuse, no medidor e no hook
    L = [c.lower() for c in r if c.isalpha()]
    return len(L) >= 10 and len(set(L)) > 1 and sum(any(c.isalpha() for c in w) for w in r.split()) >= 3
def _refused():
    out = set()
    try: rl = open(os.path.join(state, 'refusals.tsv'), encoding='utf-8').read().split('\n')
    except (OSError, UnicodeDecodeError): return out
    for l in rl:
        f = l.split('\t')
        if (len(f) == 5 and f[1] == sid and all(re.fullmatch('[0-9]{1,12}', x) for x in f[2:4]) and t0 is not None
                and int(t0) <= int(f[2]) <= time.time() + 60 and time.time() < int(f[3]) <= int(f[2]) + 86400 and reason_ok(f[4])): out.add(f[0].upper())
    return out
refused = _refused()

# O REGISTRO NO CARD, uma função só para as barras 2, 3, 5 e 6: um Bash não-falho que roda o `tm.sh` com um dos verbos e traz
# o id LITERAL do card em algum lugar do comando, sem olhar maiúsculas (o laço de shell `for c in SAC-1 SAC-2` conta).
# Não contam: o id que só aparece como argumento do `--refuse` (recusar um card e comentar outro no mesmo comando) e o trecho
# que só LÊ o texto (grep, cat, sed, rg, echo).
# LIMITES declarados: (a) conta o comentário de OUTRO card que cite este id no mesmo comando; (b) conta o texto apenas citado
# que imita o comando fora dos trechos acima (um heredoc que grava um arquivo); (c) não conta o id montado (`SAC-$n`) nem o
# lido de arquivo; (d) não vê o comentário feito por subagente, que fica no transcript dele, nem o feito antes do último prompt.
_READ_ONLY = ('grep', 'cat', 'sed', 'rg', 'echo')
def _first_tok(cmd):
    t = cmd.strip().split()
    return os.path.basename(t[0]) if t else ''
def _runs_tm(cmd):
    return any('tm.sh' in part and _first_tok(part) not in _READ_ONLY for part in re.split(r'[;&|\n(`]', cmd))
_REFUSE_ARG = r'--refuse[\s=]+["\']?([^\s;&|"\']+)'
def _noted(card, verbs=r'\b(comment\.add|status\.transition)\b'):
    cid = r'(?<![A-Za-z0-9_-])' + re.escape(card) + r'(?![A-Za-z0-9_-])'
    # o `\n` escrito (printf "SAC-1\nSAC-2\n") vira espaço: sem isso o «n» cola no id
    return any(n == 'Bash' and _i not in failed and _runs_tm(cmd) and re.search(verbs, cmd)
               and re.search(cid, re.sub(_REFUSE_ARG, '--refuse', cmd).replace('\\n', ' '), re.I) for n, cmd, _i in tools)

# (2) o carimbo deste turno exigiu DESPACHAR e nada foi despachado nem registrado no card
if cards:
    opened = any(n in ('Agent', 'Task') for n, _, _i in tools)
    owed = [c for c in cards if c.upper() not in refused]   # o recusado se cobra na barra (6)
    noted = any(_noted(c) for c in cards) or not owed       # sem recusa, o comentário vale pelo conjunto
    if not (opened or noted):
        reasons.append('o pulso deste turno exigiu DESPACHAR (' + ', '.join(owed) + ') e o turno não abriu agente nem '
                       'registrou no card. Despache agora (Agent nomeado) ou diga no card por que não: '
                       '`bash .claude/utils/task-manager/tm.sh comment.add <card> "não despacho porque …"`, e grave o prazo da recusa de cada um: '
                       '`bash .claude/validation/baton-pulse.sh --refuse <card> --reason "<motivo>"`')
# (3) a ESCADA DE ESCALADA (SAC-599): o degrau 2 (ESCALATE_PEER) se cumpre mandando a mensagem à par (SendMessage com
# aquele destinatário) ou registrando no card por que não; o 3 (ESCALATE_NEW_SESSION), abrindo a sessão pelo abridor ou
# registrando no card. Abrir Agent NÃO cumpre: as vagas de agente estavam cheias, e é por isso que a escada subiu.
def _session_exists(name):
    import subprocess
    if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9_-]{0,63}', name or ''): return False
    tm = os.environ.get('ONION_STOP_GUARD_TMUX') or 'tmux'
    try: return subprocess.run([tm, '-L', name, 'has-session', '-t', name], capture_output=True, timeout=5).returncode == 0
    except (OSError, subprocess.SubprocessError): return False
for cls_, card, target in esc:
    if cls_ == 'ESCALATE_PEER':
        # o destinatário EXATO, ou o nome com o [ref] que a ferramenta pede quando dois nomes colidem
        done = _noted(card) or any(n == 'SendMessage' and _i not in failed and (cmd.strip() == target or cmd.strip().startswith(target + ' ['))
                                   for n, cmd, _i in tools)
        how = f'mande a mensagem pronta do pulso à sessão «{target}» (SendMessage)'
    elif cls_ == 'ESCALATE_NEW_SESSION':
        # a sessão temporária EXISTE, medida no tmux (o abridor cria `tmux -L <nome>`): ler o comando, ou confiar no rc dele,
        # deixava o ensaio (--dry-run, rc 0) e um `echo` cumprirem sem sessão nenhuma (2ª passada do refutador, 30/11)
        done = _noted(card) or _session_exists(target)
        how = f'abra a sessão temporária «{target}» pelo comando do pulso (o hook confere a sessão no tmux)'
    else:
        continue
    done = done or card.upper() in refused   # o recusado se cobra na barra (6)
    if not done:
        reasons.append(f'o pulso deste turno subiu o card {card} na escada ({cls_}) e o turno não agiu: {how}, ou diga no card '
                       f'por que não (`bash .claude/utils/task-manager/tm.sh comment.add {card} "não escalo porque …"`)')
# (4) DRENAR (SAC-1293): carga alta e fila parada. Cumpre com SendMessage não-falho a qualquer sessão (o pedido de segurar
# trabalho pesado) ou com o registro em card (por que não drenou). LIMITE DA v1: qualquer destinatário serve.
# o registro do DRENAR é um COMENTÁRIO num card (`tm.sh comment.add <CARD>`): transição de estado não diz por que não
# drenou, e um comando que só LÊ o texto (grep, cat, sed, rg, echo no 1º token) não registra nada (pré-PR do SAC-1293)
# O ID do card vem da FONTE ÚNICA: o ID_OK do create-search-gate.py, lido pelo texto (nunca copiado). Sem ele (arquivo
# ausente ou formato mudado), FALHA ABERTA declarada: qualquer `tm.sh comment.add` cumpre, e o stderr diz.
def _read_id_ok(path):
    try:
        m = re.search(r'^ID_OK\s*=\s*re\.compile\(r"([^"\n]+)"\)\s*$', open(path, encoding='utf-8').read(), re.M)
        body = m.group(1)
        if body.startswith('^'): body = body[1:]
        if body.endswith('$'): body = body[:-1]
        re.compile(body)
        return body
    except Exception:
        return None
_id_body = _read_id_ok(id_src)
if _id_body:
    _DRAIN_NOTE_RE = r'tm\.sh\s+comment\.add\s+["\']?' + _id_body + r'(?![A-Za-z0-9_#./:-])'
else:
    _DRAIN_NOTE_RE = r'tm\.sh\s+comment\.add\b'
_any_note = any(n == 'Bash' and _i not in failed and _first_tok(cmd) not in _READ_ONLY and re.search(_DRAIN_NOTE_RE, cmd) for n, cmd, _i in tools)
if drain:
    if not _id_body:
        print(f'🥁 stop-baton-dispatch-guard: o ID_OK de {id_src} não foi lido; o DRENAR aceita qualquer `tm.sh comment.add` '
              '(falha aberta declarada)', file=sys.stderr)
    _drained = any(n == 'SendMessage' and _i not in failed and cmd.strip() for n, cmd, _i in tools) or _any_note
    if not _drained:
        reasons.append(f'o pulso deste turno exigiu DRENAR (carga {drain[0]} há {drain[1]} min, fila parada) e o turno só relatou: '
                       'mande às sessões que carregam a máquina que segurem trabalho pesado (SendMessage), ou registre no card '
                       'por que não (`tm.sh comment.add <card> "não drenei porque …"`)')
# (5) OFFLOAD: o card vai à rota declarada. Cumpre com SendMessage não-falho ao endereço EXATO da rota (ou com o [ref]) ou
# com o registro no próprio card.
if offload:
    _ocard, _olabel, _oaddr = offload
    _offloaded = _noted(_ocard) or any(n == 'SendMessage' and _i not in failed and (cmd.strip() == _oaddr or cmd.strip().startswith(_oaddr + ' ['))
                                       for n, cmd, _i in tools)
    if not _offloaded:
        reasons.append(f'o pulso deste turno exigiu OFFLOAD do card {_ocard} para «{_olabel}» ({_oaddr}) e o turno não agiu: '
                       f'mande o card inteiro à rota (SendMessage para «{_oaddr}»), ou registre no card por que não '
                       f'(`bash .claude/utils/task-manager/tm.sh comment.add {_ocard} "não fiz offload porque …"`)')
# (6) A RECUSA PEDE O MOTIVO ESCRITO (SAC-1732, KG-vps-967): toda recusa gravada por esta sessão neste turno, com ou sem agente
# aberto e mesmo que um pulso repetido já tenha tirado o card do carimbo. A cobrança NÃO olha a forma do id nem depende do
# ID_OK: antes, o nó do grafo (D_ADV) escapava, e o ID_OK ilegível desligava a barra. A forma só escolhe a frase: o tm.sh não
# comenta em nó (tem «_» e não termina em -<número>, ou não casa o ID_OK), então o motivo vai a um card relacionado, com o id do nó.
def _is_node(i): return ('_' in i and re.search(r'-[0-9]+$', i) is None) or bool(_id_body and not re.fullmatch(_id_body, i))
unsaid = [c for c in sorted(refused) if not _noted(c, r'\bcomment\.add\b')]
if unsaid:
    # o registro guarda o id em maiúsculas; a grafia do comando sai só da FORMA do id, nunca do texto dos comandos do turno
    # (a pasta kg-852 no `cd` virava `comment.add kg-852`, que o kg.py recusa)
    def _spelled(c):
        if re.fullmatch(r'[A-Z][A-Z0-9_]*-[0-9]+', c): return c   # SAC-901, KG-852
        m = re.fullmatch(r'KG-([A-Z]{2,8})-([0-9]+)', c)
        if m: return f'KG-{m[1].lower()}-{m[2]}'                  # KG-vps-9: a origem do kg.py é minúscula
        return next((i for i in cards + [e[1] for e in esc] + (offload[:1] if offload else []) if i.upper() == c), c)
    reasons.append('a recusa com prazo está gravada, mas falta o motivo no card: '
                   + ' ; '.join(f'`bash .claude/utils/task-manager/tm.sh comment.add <card relacionado> "não despacho {_spelled(c)} porque …"` (nó do grafo)' if _is_node(c)
                                 else f'`bash .claude/utils/task-manager/tm.sh comment.add {_spelled(c)} "não despacho porque …"`' for c in unsaid))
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
