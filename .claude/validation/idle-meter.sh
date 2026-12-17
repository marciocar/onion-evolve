#!/usr/bin/env bash
# =============================================================================
# idle-meter.sh — o medidor de paradas: lê as linhas de fim de turno e o histórico da batida e diz, por dia, as paradas
#                 indevidas e a duração, sem estimar (SAC-1344, 2026-12-17)
#
# POR QUÊ : a medição de 16/12 (mechanism-effect-2026-12-16.md, no estado local do core) achou 12 paradas indevidas do
#           core em 7 dias (5,0 h) e outros 23 vazios (16,7 h) sem prova, porque nada gravava o estado no fim do turno: o
#           detector reconstruía tudo do transcrito, com sar e com 11 de 41 pulsos. Agora a fonte é gravada:
#             <estado>/turn-lines.tsv   uma linha por fim de turno, do hook Stop (stop-baton-dispatch-guard.sh)
#             <estado>/load-history.tsv uma linha por batida, do baton-pulse.sh (carga + as medidas do pulso, 14 dias)
#
# COMO    : por sessão, o VAZIO é o tempo entre o fim de um turno e o início do próximo turno da mesma sessão. Vazio de
#           --gap-min minutos ou mais (padrão 5) recebe UMA classe, nesta ordem:
#             LACUNA           o próximo turno não diz quando começou (linha com «-» no início), OU houve turno SEM LINHA
#                              dentro do vazio: a sessão rodou o pulso ali (batida dela no histórico, ou a hora do pulso
#                              do próximo turno cai dentro do vazio). Turno sem linha (gravação que falhou, guarda
#                              desligada, hook sem python3) só vira LACUNA quando a sessão rodou o pulso nele; o turno
#                              sem linha E sem pulso fica invisível, e o vazio em volta dele pode sair como parada
#             CARGA_ALTA       alguma batida do histórico dentro do vazio, ou a carga da própria linha, ≥ --load-max (12)
#             SEM_PROVA        alguma das medidas não foi medida: vagas, cards, agentes e colegas vêm do carimbo da linha
#                              se ele tem até --pulse-max-h horas (2) no fim do turno; senão, da última batida da sessão
#                              no histórico nessas 2 h com as quatro medidas; tarefas de fundo vêm só da linha. «-» é
#                              não medido, nunca zero
#             OCUPADO          havia tarefa de fundo, agente ou colega vivo
#             SEM_TRABALHO     zero vagas livres ou zero cards prontos
#             PARADA_INDEVIDA  o resto: vaga, card pronto, carga baixa e nada rodando
#           O vazio entra no dia (UTC) em que começa. O vazio depois do último turno de cada sessão está ABERTO e não conta.
#           O motivo declarado (marcador `⏸ espera: <classe>`) sai como quebra das paradas indevidas: esperar o maestro ou o
#           CI com vaga e card pronto ainda é parada (o mesmo critério de 16/12), e o motivo diz qual.
#
# USO     : idle-meter.sh [--state DIR] [--days N] [--session SID] [--gap-min M] [--load-max L] [--pulse-max-h H]
#                         [--now EPOCH] [--tsv]
#           --tsv: `day<TAB>class<TAB>gaps<TAB>minutes` e, por motivo, `reason<TAB>day<TAB><motivo><TAB>gaps<TAB>minutes`;
#           a última linha é `gaps<TAB>torta<TAB><n>` (linhas ilegíveis ignoradas).
# RC      : 0 mediu · 2 não mediu (uso, sem linhas de fim de turno, fonte ilegível)
# =============================================================================
set -u
command -v python3 >/dev/null 2>&1 || { echo "idle-meter: python3 ausente; NÃO medi" >&2; exit 2; }
exec python3 -I - "$@" <<'PY'
import collections, datetime, os, re, sys, time

def usage(msg):
    print(f'idle-meter: {msg}; NÃO medi', file=sys.stderr); sys.exit(2)

args = sys.argv[1:]
opt = {'--state': os.environ.get('BATON_STATE_DIR') or os.path.join(os.environ.get('XDG_STATE_HOME') or os.path.expanduser('~/.local/state'), 'onion/baton'),
       '--days': '7', '--session': '', '--gap-min': '5', '--load-max': '12', '--pulse-max-h': '2', '--now': ''}
tsv = False
i = 0
while i < len(args):
    a = args[i]
    if a == '--tsv': tsv = True; i += 1; continue
    if a in opt and i + 1 < len(args): opt[a] = args[i + 1]; i += 2; continue
    usage(f'argumento desconhecido ou sem valor: {a}')
try:
    days, gap_min, load_max, pulse_max = int(opt['--days']), float(opt['--gap-min']), float(opt['--load-max']), float(opt['--pulse-max-h'])
    now = int(opt['--now']) if opt['--now'] else int(time.time())
except ValueError:
    usage('número inválido')
if days < 1 or gap_min <= 0: usage('--days ≥ 1 e --gap-min > 0')
since = now - days * 86400
st = opt['--state']
num = lambda x: None if x == '-' else int(x)

bad = 0
TL = collections.defaultdict(list)   # sid → [(início|None, fim, load, slots, backlog, agentes, colegas, fundo, motivo, pulso|None)]
tl_p = os.path.join(st, 'turn-lines.tsv')
try:
    with open(tl_p, encoding='utf-8', errors='replace') as fh: lines = fh.read().splitlines()
except FileNotFoundError:
    usage(f'sem linhas de fim de turno ({tl_p})')
except OSError as e:
    usage(f'linhas de fim de turno ilegíveis ({tl_p}): {e}')
for ln in lines:
    f = ln.split('\t')
    try:
        if len(f) != 13 or f[0] != 'v1' or not f[2].isdigit() or not re.fullmatch(r'[A-Za-z0-9_-]{1,128}|-', f[3]): raise ValueError
        if not (f[1] == '-' or f[1].isdigit()) or not all(x == '-' or x.isdigit() for x in f[5:12]): raise ValueError
        load = None if f[4] == '-' else float(f[4])
        TL[f[3]].append((num(f[1]), int(f[2]), load, num(f[6]), num(f[8]), num(f[9]), num(f[10]), num(f[11]), f[12] or '-', num(f[5])))
    except ValueError:
        bad += 1

HL, HS = [], collections.defaultdict(list)   # carga: [(epoch, load)] · batidas por sessão: sid → [(epoch, slots, backlog, agentes, colegas)]
hl_p = os.path.join(st, 'load-history.tsv')
try:
    with open(hl_p, encoding='utf-8', errors='replace') as fh: hlines = fh.read().splitlines()
except FileNotFoundError:
    hlines = []
except OSError as e:
    usage(f'histórico da batida ilegível ({hl_p}): {e}')
for ln in hlines:
    f = ln.split('\t')
    try:
        if len(f) not in (4, 10) or not f[0].isdigit(): raise ValueError
        HL.append((int(f[0]), float(f[1])))
        if len(f) == 10:
            if not all(x == '-' or x.isdigit() for x in f[5:]): raise ValueError
            if f[4] != '-': HS[f[4]].append((int(f[0]), num(f[5]), num(f[7]), num(f[8]), num(f[9])))
    except ValueError:
        bad += 1
HL.sort()

def classify(cur, nxt, sid):
    t0, t1 = cur[1], nxt[0]
    if t1 is None: return 'LACUNA'
    # turno sem linha dentro do vazio: a sessão bateu o pulso ali (ela estava num turno), então o vazio não é vazio
    if any(t0 < h[0] < t1 for h in HS.get(sid, [])) or (nxt[9] is not None and t0 < nxt[9] < t1): return 'LACUNA'
    loads = [l for e, l in HL if t0 <= e <= t1] + ([cur[2]] if cur[2] is not None else [])
    if any(l >= load_max for l in loads): return 'CARGA_ALTA'
    win = pulse_max * 3600
    meas = (cur[3], cur[4], cur[5], cur[6])
    # o carimbo só prova se é recente: a hora do pulso (coluna 6) a até 2 h do fim do turno
    if cur[9] is None or not (t0 - win <= cur[9] <= t0) or None in meas:
        prev = [h for h in HS.get(sid, []) if t0 - win <= h[0] <= t0 and None not in h[1:]]
        meas = prev[-1][1:] if prev else (None,) * 4
    slots, backlog, agents, mates = meas
    if None in meas or cur[7] is None: return 'SEM_PROVA'
    if agents > 0 or mates > 0 or cur[7] > 0: return 'OCUPADO'
    if slots == 0 or backlog == 0: return 'SEM_TRABALHO'
    return 'PARADA_INDEVIDA'

C = collections.defaultdict(lambda: [0, 0.0])   # (dia, classe) → [vazios, minutos]
R = collections.defaultdict(lambda: [0, 0.0])   # (dia, motivo) → idem, só das paradas indevidas
sids = [opt['--session']] if opt['--session'] else sorted(TL)
open_n = 0
for sid in sids:
    rows = sorted(TL.get(sid, []), key=lambda r: r[1])
    for k, cur in enumerate(rows):
        if k + 1 == len(rows): open_n += 1; continue
        nxt = rows[k + 1]
        end_gap = nxt[0] if nxt[0] is not None else nxt[1]
        dur = end_gap - cur[1]
        if dur < gap_min * 60 or cur[1] < since or cur[1] > now: continue
        cls = classify(cur, nxt, sid)
        day = datetime.datetime.fromtimestamp(cur[1], datetime.timezone.utc).strftime('%Y-%m-%d')
        C[(day, cls)][0] += 1; C[(day, cls)][1] += dur / 60
        if cls == 'PARADA_INDEVIDA': R[(day, cur[8])][0] += 1; R[(day, cur[8])][1] += dur / 60

ORDER = ('PARADA_INDEVIDA', 'SEM_PROVA', 'LACUNA', 'CARGA_ALTA', 'OCUPADO', 'SEM_TRABALHO')
if tsv:
    for (day, cls), (n, m) in sorted(C.items(), key=lambda x: (x[0][0], ORDER.index(x[0][1]))): print(f'{day}\t{cls}\t{n}\t{m:.0f}')
    for (day, why), (n, m) in sorted(R.items()): print(f'reason\t{day}\t{why}\t{n}\t{m:.0f}')
    print(f'gaps\ttorta\t{bad}')
    sys.exit(0)
d0 = datetime.datetime.fromtimestamp(since, datetime.timezone.utc).strftime('%d/%m %H:%MZ')
d1 = datetime.datetime.fromtimestamp(now, datetime.timezone.utc).strftime('%d/%m %H:%MZ')
print(f'Paradas de {d0} a {d1} · vazio ≥ {gap_min:g} min · carga < {load_max:g} · {len(sids)} sessão(ões)')
for day in sorted({d for d, _ in C}):
    parts = [f'{cls} {C[(day, cls)][0]} ({C[(day, cls)][1]:.0f} min)' for cls in ORDER if (day, cls) in C]
    print(f'{day}  ' + ' · '.join(parts))
    why = [f'{w} {n}' for (d, w), (n, _m) in sorted(R.items()) if d == day]
    if why: print(f'            motivo das paradas indevidas: {", ".join(why)}')
tot = collections.defaultdict(lambda: [0, 0.0])
for (_d, cls), (n, m) in C.items(): tot[cls][0] += n; tot[cls][1] += m
print('Total: ' + (' · '.join(f'{cls} {tot[cls][0]} ({tot[cls][1] / 60:.1f} h)' for cls in ORDER if cls in tot) or 'nenhum vazio no critério'))
print(f'Abertos (depois do último turno de cada sessão, não contam): {open_n} · linhas ilegíveis ignoradas: {bad}')
PY
