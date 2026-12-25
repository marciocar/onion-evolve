#!/usr/bin/env python3
"""cycle-times.py — quanto tempo cada etapa do ciclo da casa leva, e o que dá para saber do retrabalho (SAC-712).

Uso: python3 -I .claude/validation/cycle-times.py [REPO] [--tsv] [--since AAAA-MM-DD] [--ref REF]

Leitura pura, sem rede e sem task manager. Três fontes, todas locais:
  1. docs/evolution/cycle/*.json: o carimbo de cada card (collect até pre-pr);
  2. o estado do ciclo (CYCLE_STATE_DIR ou .claude/sessions/_cycle/ do checkout principal): pr e done. É gitignorado, e
     no clone limpo não existe: aí essas etapas saem NÃO MEDIDO;
  3. o git: a hora do merge é a do primeiro commit da linha principal com o carimbo deste ciclo
     do card. As versões antigas do carimbo dão o 1º pre-pr gravado e um PISO das voltas.

A HORA É DA ÚLTIMA ACEITAÇÃO: o rewind apaga a etapa e as seguintes, e a nova aceitação grava por cima. No card com volta,
o intervalo que chega à etapa refeita inclui o retrabalho. Início e merge não mudam com a volta.

POPULAÇÃO: só entra card com carimbo neste checkout; estado local sem carimbo aqui (em voo, abandonado ou noutro ramo) só se conta.
MERGE: o card entregue por push fica fora, contado, porque não tem PR. Nos outros, fast-forward feito fora do GitHub guarda
a hora do commit, não a da chegada. A linha principal é a de origin/HEAD, depois origin/main e main; sem nenhuma, --ref.

--since filtra pelo início do ciclo (dia em UTC). Intervalo negativo se conta à parte e não entra na mediana.
rc: 0 mediu · 2 não mediu (nenhum carimbo, JSON ilegível nomeado, --ref que não existe, argumento ruim).
"""
import argparse, collections, datetime, glob, json, os, re, subprocess, sys

STAMPS = 'docs/evolution/cycle'
PATHS = {'full': ['collect', 'refine', 'start', 'task', 'validate-task', 'work', 'task-check', 'pre-pr', 'pr', 'done'],
         'trivial': ['collect', 'pre-pr', 'pr', 'done']}
FROM_STATE = ('pr', 'done')
UNMEASURED = 'NÃO MEDIDO'


class Unmeasured(Exception):
    pass


def parse_ts(text):
    t = datetime.datetime.fromisoformat(text.replace('Z', '+00:00'))
    if t.tzinfo is None:
        raise ValueError(f'hora sem fuso: {text}')
    return t


def parse_cycle(raw):
    """Início, caminho e hora de cada etapa, de um carimbo ou de um estado (as duas formas têm os mesmos campos)."""
    d = json.loads(raw)
    if d['path'] not in PATHS:
        raise ValueError(f'caminho desconhecido: {d["path"]}')
    return {'card': d['card'], 'path': d['path'], 'delivery': d.get('delivery'), 'begin': parse_ts(d['began_at']),
            'at': {s: parse_ts(v['done_at']) for s, v in d['stages'].items()}}


def read_cycle(path):
    try:
        with open(path, encoding='utf-8') as f:
            return parse_cycle(f.read())
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as e:
        raise Unmeasured(f'JSON ilegível: {path} ({type(e).__name__}: {e})')


def git_bytes(repo, *args, stdin=None):
    # dentro de um hook o git exporta GIT_DIR e afins, e a leitura sairia do repo errado
    env = {k: v for k, v in os.environ.items() if k not in ('GIT_DIR', 'GIT_WORK_TREE', 'GIT_INDEX_FILE', 'GIT_COMMON_DIR')}
    try:
        r = subprocess.run(['git', '-C', repo, *args], input=stdin, capture_output=True, env=env)
    except OSError:
        return None
    return r.stdout if r.returncode == 0 else None


def git(repo, *args):
    out = git_bytes(repo, *args)
    return None if out is None else out.decode('utf-8', 'replace')


def state_dir(repo):
    if os.environ.get('CYCLE_STATE_DIR'):
        return os.environ['CYCLE_STATE_DIR']
    common = git(repo, 'rev-parse', '--path-format=absolute', '--git-common-dir')
    root = os.path.dirname(common.strip()) if common else repo
    return os.path.join(root, '.claude', 'sessions', '_cycle')


def pick_ref(repo, wanted):
    """(ref, motivo de não medir). O ramo em que se está não serve de linha principal: o commit dele não é merge."""
    no_git = 'git ausente ou a pasta não é um repositório' if git(repo, 'rev-parse', '--git-dir') is None else None
    if wanted is not None and (no_git or git(repo, 'rev-parse', '--verify', '--quiet', wanted + '^{commit}') is None):
        raise Unmeasured(f'--ref {wanted}: {no_git or "não existe neste repositório"}')
    if no_git:
        return None, no_git
    if git(repo, 'rev-parse', '--is-shallow-repository').strip() == 'true':
        return None, 'clone raso: o commit de corte pareceria ter trazido todos os carimbos'
    if wanted is not None:
        return wanted, None
    for ref in ('refs/remotes/origin/HEAD', 'refs/remotes/origin/main', 'refs/heads/main'):
        if git(repo, 'rev-parse', '--verify', '--quiet', ref + '^{commit}'):
            return (git(repo, 'rev-parse', '--abbrev-ref', ref) or ref).strip(), None
    return None, 'não achei o ramo principal (origin/HEAD, origin/main ou main): diga qual é com --ref'


def stamp_history(repo, ref, cycles, how):
    """[(hora do commit, card, etapas)] das versões do carimbo do MESMO ciclo no git, da mais velha para a mais nova."""
    out = git(repo, 'log', '--reverse', how, '-m', '--no-renames', '--raw', '--no-abbrev', '--format=%x01%cI', ref, '--', STAMPS) or ''
    touched = []
    for block in out.split('\x01')[1:]:
        at, *lines = block.split('\n')
        for line in lines:
            m = re.match(r':\d+ \d+ \w+ (\w+) [AMT]\t\S*/([^/\s]+)\.json$', line)
            if m and m[2] in cycles:
                touched.append((parse_ts(at.strip()), m[2], m[1]))
    blobs = read_blobs(repo, sorted({sha for _, _, sha in touched}))
    return [(at, card, blobs[sha]['at']) for at, card, sha in touched
            if sha in blobs and blobs[sha]['begin'] == cycles[card]['begin'] and 'pre-pr' in blobs[sha]['at']]


def read_blobs(repo, shas):
    raw = git_bytes(repo, 'cat-file', '--batch', stdin='\n'.join(shas).encode()) or b''
    parsed, pos = {}, 0
    while pos < len(raw):
        end = raw.index(b'\n', pos)
        head = raw[pos:end].decode().split()
        if len(head) != 3:  # «<sha> missing»
            pos = end + 1
            continue
        body = raw[end + 1:end + 1 + int(head[2])]
        pos = end + 2 + int(head[2])
        try:
            parsed[head[0]] = parse_cycle(body)
        except (ValueError, KeyError, TypeError, AttributeError):
            pass  # versão antiga ilegível só baixa o piso das voltas
    return parsed


def merge_times(repo, ref, cycles):
    """A PRIMEIRA vez que o ciclo do card chegou à linha principal: edição posterior do carimbo não é merge, e o pre-pr
    reaceito depois do merge aparece como intervalo negativo em vez de empurrar a hora do merge."""
    when = {}
    for at, card, _ in stamp_history(repo, ref, cycles, '--first-parent'):
        when.setdefault(card, at)
    return when


def recorded_versions(repo, ref, cycles):
    """As aceitações do pre-pr que ficaram gravadas, por card, em ordem de hora."""
    by_card = collections.defaultdict(dict)
    for _, card, stages in stamp_history(repo, ref, cycles, '--full-history'):
        by_card[card][stages['pre-pr']] = stages
    return {card: [v[k] for k in sorted(v)] for card, v in by_card.items()}


def redo_targets(path, versions):
    """Uma por regravação: a primeira etapa cuja hora mudou é a mais funda a que se voltou entre as duas versões."""
    return [next(s for s in PATHS[path] if a.get(s) != b.get(s)) for a, b in zip(versions, versions[1:])]


def quantile(values, p):
    v = sorted(values)
    k = (len(v) - 1) * p
    i = int(k)
    return v[i] + (v[min(i + 1, len(v) - 1)] - v[i]) * (k - i)


def summarize(path, metric, minutes, why):
    good = [m for m in minutes if m >= 0]
    row = {'path': path, 'metric': metric, 'n': len(good), 'negative': len(minutes) - len(good)}
    if good:
        row.update(status='MEDIDO', median=quantile(good, .5), p90=quantile(good, .9), note='')
    else:
        row.update(status=UNMEASURED, median=None, p90=None, note='só há intervalo negativo' if minutes else why)
    return row


def started_since(cycle, since):
    return not since or cycle['begin'].astimezone(datetime.timezone.utc).date() >= since


def count_unstamped(sdir, stamped, since):
    n = 0
    for f in glob.glob(os.path.join(glob.escape(sdir), '*.json')):
        if os.path.basename(f)[:-5] in stamped:
            continue
        try:
            n += started_since(read_cycle(f), since)
        except Unmeasured:
            n += 1  # ilegível, mas é um ciclo sem carimbo; não derruba a medição dos outros
    return n


def measure(repo, since, wanted_ref):
    files = sorted(glob.glob(os.path.join(glob.escape(os.path.join(repo, STAMPS)), '*.json')))
    if not files:
        raise Unmeasured(f'nenhum carimbo em {os.path.join(repo, STAMPS)}')
    cycles = {os.path.basename(f)[:-5]: read_cycle(f) for f in files}
    total, stamped = len(cycles), set(cycles)
    cycles = {c: d for c, d in cycles.items() if started_since(d, since)}
    if not cycles:
        raise Unmeasured(f'nenhum carimbo com início desde {since} (há {total} no total)')

    sdir = state_dir(repo)
    unstamped = count_unstamped(sdir, stamped, since) if os.path.isdir(sdir) else None
    with_state, diverged = 0, []
    for card, d in cycles.items():
        p = os.path.join(sdir, card + '.json')
        if not os.path.isfile(p):
            continue
        st = read_cycle(p)
        # o estado de outro ciclo, ou que voltou depois do carimbo, não completa ESTE carimbo
        if st['begin'] != d['begin'] or st['at'].get('pre-pr') != d['at'].get('pre-pr'):
            diverged.append(card)
            continue
        with_state += 1
        d['at'].update({s: st['at'][s] for s in FROM_STATE if s in st['at']})
    no_state = ('estado local do ciclo ausente (não vai para o git)' if not with_state and not diverged
                else 'nenhum card deste caminho tem as duas etapas no estado local')

    ref, no_git = pick_ref(repo, wanted_ref)
    pushed = {c for c, d in cycles.items() if d['delivery'] == 'push'}
    merges = {c: t for c, t in merge_times(repo, ref, cycles).items() if c not in pushed} if ref else {}
    versions = recorded_versions(repo, ref, cycles) if ref else {}
    rows = []
    for path, seq in PATHS.items():
        group = [(c, d) for c, d in cycles.items() if d['path'] == path]
        if not group:
            rows.append(summarize(path, 'todas as etapas', [], 'nenhum carimbo deste caminho'))
            continue

        def add(metric, pairs, why):
            rows.append(summarize(path, metric, [(b - a).total_seconds() / 60 for a, b in pairs if a and b], why))
        for a, b in zip(seq, seq[1:]):
            add(f'{a} -> {b}', [(d['at'].get(a), d['at'].get(b)) for _, d in group],
                no_state if b in FROM_STATE else 'nenhum carimbo tem as duas etapas')
        why = no_git or f'nenhum carimbo deste caminho chegou a {ref}'
        before = seq[seq.index('pre-pr') - 1]
        firsts = [versions[c][0] for c, _ in group if c in versions]
        add(f'{before} -> 1º pre-pr', [(v.get(before), v['pre-pr']) for v in firsts], why)
        if not no_git:
            why = PUSH_WHY if all(c in pushed for c, _ in group) else f'nenhum carimbo deste caminho entregue por PR chegou a {ref}'
        add('pre-pr -> merge', [(d['at'].get('pre-pr'), merges.get(c)) for c, d in group], why)
        add('início -> merge', [(d['begin'], merges.get(c)) for c, d in group], why)
    return {'cycles': cycles, 'total': total, 'with_state': with_state, 'diverged': diverged, 'ref': ref, 'no_git': no_git,
            'merged': sum(c in merges for c in cycles), 'rows': rows,
            'pushed': len(pushed), 'unstamped': unstamped,
            'redos': {c: t for c, v in versions.items() if (t := redo_targets(cycles[c]['path'], v))} if ref else None}


PUSH_WHY = 'entrega por push não tem PR, e o git guarda a hora do commit, não a da chegada'
# o motor não é citado pelo nome do arquivo: o seletor de famílias da bancada seguiria a citação até o resíduo do review
REWIND_WHY = ('o rewind apaga a etapa do estado e só comenta no card; para medir, o ramo `rewind` do motor do /engineer:cycle '
              'precisaria gravar hora, etapa e etapas desfeitas no estado, e o carimbo levar essa lista')


def main():
    ap = argparse.ArgumentParser(description='Tempo por etapa do ciclo da casa, só com arquivos locais e git.')
    ap.add_argument('repo', nargs='?', default='.')
    ap.add_argument('--tsv', action='store_true')
    ap.add_argument('--since', type=datetime.date.fromisoformat, metavar='AAAA-MM-DD')
    ap.add_argument('--ref', help='linha principal (padrão: origin/HEAD, origin/main ou main)')
    a = ap.parse_args()
    m = measure(os.path.abspath(a.repo), a.since, a.ref)

    redos = m['redos']
    targets = collections.Counter(t for v in (redos or {}).values() for t in v)
    by_stage = ', '.join(f'{s} {targets[s]}' for s in PATHS['full'] if targets[s])
    if a.tsv:
        print('path\tmetric\tstatus\tn\tmedian_min\tp90_min\tnegative\tnote')
        for r in m['rows']:
            nums = [f'{r[k]:.1f}' if r[k] is not None else '' for k in ('median', 'p90')]
            print('\t'.join([r['path'], r['metric'], r['status'], str(r['n']), *nums, str(r['negative']), r['note']]))
        print(f'all\tdelivery_push\tFORA DO MERGE\t{m["pushed"]}\t\t\t\t{PUSH_WHY}')
        if m['unstamped'] is None:
            print(f'all\tstate_without_stamp\t{UNMEASURED}\t\t\t\t\testado local do ciclo ausente')
        else:
            print(f'all\tstate_without_stamp\tCONTADO\t{m["unstamped"]}\t\t\t\testados locais sem carimbo neste checkout')
        print(f'all\trewind\t{UNMEASURED}\t\t\t\t\t{REWIND_WHY}')
        if redos is None:
            print(f'all\trewind_floor_cards\t{UNMEASURED}\t\t\t\t\t{m["no_git"]}')
        else:
            print(f'all\trewind_floor_cards\tPISO\t{len(redos)}\t\t\t\t{by_stage}')
        return 0

    print(f'Tempo por etapa do ciclo: {len(m["cycles"])} de {m["total"]} carimbos'
          + (f', início desde {a.since}' if a.since else ''))
    print('  Só entra card com carimbo neste checkout'
          + (f' (estados locais sem carimbo aqui: {m["unstamped"]}).' if m['unstamped'] is not None else '.'))
    print(f'  com estado local: {m["with_state"]} · estado que não bate com o carimbo (fora de pr e done): {len(m["diverged"])}')
    print(f'  com merge em {m["ref"]}: {m["merged"]}' if m['ref'] else f'  merge: {UNMEASURED}: {m["no_git"]}')
    print('  Fast-forward feito fora do GitHub guarda a hora do commit, não a da chegada.')
    if m['pushed']:
        print(f'  fora das linhas de merge: {m["pushed"]} card(s), {PUSH_WHY}')
    print('  A hora é da ÚLTIMA aceitação: no card com volta, o intervalo até a etapa refeita inclui o retrabalho.')
    print('  «1º pre-pr» é a primeira aceitação gravada no git: tira o retrabalho que veio depois dela.')
    for path in PATHS:
        print(f'\n{path} ({sum(d["path"] == path for d in m["cycles"].values())} cards), em minutos')
        for r in (r for r in m['rows'] if r['path'] == path):
            neg = f' · {r["negative"]} negativo(s) fora da conta' if r['negative'] else ''
            body = (f'n={r["n"]:<4d} mediana {r["median"]:8.1f}   p90 {r["p90"]:8.1f}' if r['status'] == 'MEDIDO'
                    else f'{UNMEASURED}: {r["note"]}')
            print(f'  {r["metric"]:28s} {body}{neg}')
    print(f'\nVolta (rewind)\n  total: {UNMEASURED}: {REWIND_WHY}')
    if redos is None:
        print(f'  piso pelo git: {UNMEASURED}: {m["no_git"]}')
    else:
        print(f'  piso pelo git: {len(redos)} card(s) com o carimbo regravado no mesmo ciclo'
              + (f'; voltou para: {by_stage}' if by_stage else '')
              + '. A volta sem carimbo commitado antes não aparece aqui.')
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except Unmeasured as e:
        print(f'{UNMEASURED}: {e}', file=sys.stderr)
        sys.exit(2)
