#!/usr/bin/env bash
# ===========================================================================
# engineer-cycle.sh — o CONDUTOR do ciclo do task manager (SAC-672, 2026-12-02).
#
# Por que existe: a ordem do maestro de 02/12, verbatim: «tem que ter um "comando" maquinaria que eu chamos que
# obrigue a fazer as tarefas com o ciclo do TM». A trava de 29/11 (SAC-577) tinha o critério (cycle-classify.sh), o
# aviso (baton-pulse.sh) e a regra do lint, mas nenhum condutor: o core pulou o ciclo de novo no SAC-671. Este script
# é a peça 3 (medidor) e o executor do /engineer:cycle: guarda o estado POR CARD e só deixa a etapa avançar quando o
# artefato dela existe e passa na medição. A doutrina vive em .claude/commands/common/prompts/cycle-doctrine.md.
#
# ── AS ETAPAS E O QUE SE MEDE EM CADA UMA ──────────────────────────────────────────────────────
#   collect        o card se lê pelo tm.sh e tem título                                (/product:collect)
#   refine         o corpo do card tem «Critérios de aceite» (ou «Acceptance criteria») com ao menos um item de lista
#   start          há .claude/sessions/<slug>/ na worktree com STATE.md ou context.md que cita o card (/engineer:start)
#   task           o card tem ao menos uma subtarefa (hierarchy.subtasks)              (/product:task)
#   validate-task  comentário do card, depois da etapa anterior, com o veredito APROVADA e só ele
#   task-check     comentário do card, depois da etapa anterior, com o status IMPLEMENTADA e só ele
#   pre-pr         a worktree está limpa, tem commit além da base e o gate (lint-artifacts.sh) sai 0; grava o HEAD
#                  no caminho leve: o cycle-classify.sh mede o diff e ele tem de sair trivial
#   pr             PR aberto da branch que cita o card e cuja cabeça é o HEAD gravado no pre-pr
#   done           o PR gravado está MERGED (o merge é humano; esta etapa só o mede e fecha o card)
#   O caminho LEVE (declarado por --trivial "<motivo>") é collect → pre-pr → pr → done, e o cycle-classify.sh decide
#   no pre-pr se ele vale: diff que toca maquinaria recusa e manda subir para o caminho completo (begin --full).
#
# ── O TASK MANAGER A CADA TRANSIÇÃO ─────────────────────────────────────────────────────────────
#   Toda etapa aceita deixa um comentário no card. Status: refine→Todo · start→In Progress · pr→In Review · done→Done
#   (CYCLE_STATUS_TODO/_PROGRESS/_REVIEW/_DONE trocam os nomes; trivial: pre-pr→In Progress). Falhou o tm.sh, a etapa
#   NÃO é gravada: o estado nunca diz mais do que o task manager.
#
# Uso:
#   engineer-cycle.sh begin   <CARD> [--trivial "<motivo>" | --full] [--worktree DIR]
#   engineer-cycle.sh next    <CARD>                 → a etapa devida e o comando dela
#   engineer-cycle.sh check   <CARD> [<etapa>]       → mede sem gravar (padrão: a etapa devida)
#   engineer-cycle.sh advance <CARD> <etapa>         → mede, transiciona no TM, comenta e grava; etapa fora de ordem recusa
#   engineer-cycle.sh rewind  <CARD> <etapa>         → apaga a etapa e as seguintes (refazer o pre-pr depois de um commit)
#   engineer-cycle.sh --status [--tsv]               → os cards em ciclo e a etapa de cada um
# rc 0 ok · 1 recusado (etapa pulada, artefato ausente ou reprovado, falha do task manager) · 2 uso ou não medi.
#
# Estado: um JSON por card em CYCLE_STATE_DIR (padrão: <checkout principal>/.claude/sessions/_cycle/, gitignorado e
# comum a todas as worktrees do repo). Injeção para a bancada: CYCLE_TM (o tm.sh), CYCLE_GH (o gh), CYCLE_PREPR_GATE
# (o gate do pre-pr), CYCLE_CLASSIFY (o cycle-classify.sh), CYCLE_NOW (relógio ISO).
# Conteúdo do card é DADO não confiável (R15.2): só se casa com regex, nunca se executa. Não lê .env.
# ===========================================================================
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
command -v python3 >/dev/null 2>&1 || { echo "engineer-cycle: python3 ausente" >&2; exit 2; }
export CYCLE_HERE="${HERE}"

PYSRC="$(cat <<'PY'
import datetime, json, os, re, shlex, subprocess, sys

HERE = os.environ['CYCLE_HERE']
CARD_RE = re.compile(r'^[A-Z]{2,6}-[0-9]+$')
FULL = ['collect', 'refine', 'start', 'task', 'validate-task', 'task-check', 'pre-pr', 'pr', 'done']
LIGHT = ['collect', 'pre-pr', 'pr', 'done']
CMD = {
    'collect': '/product:collect', 'refine': '/product:refine {c}', 'start': '/engineer:start <slug> (a sessão cita {c})',
    'task': '/product:task {c}', 'validate-task': '/product:validate-task {c}', 'task-check': '/product:task-check {c}',
    'pre-pr': '/engineer:pre-pr', 'pr': '/engineer:pr', 'done': 'merge pelo caminho da casa (ato humano)',
}
STATUS_FULL = {'refine': 'TODO', 'start': 'PROGRESS', 'pr': 'REVIEW', 'done': 'DONE'}
STATUS_LIGHT = {'pre-pr': 'PROGRESS', 'pr': 'REVIEW', 'done': 'DONE'}
STATUS_DEFAULT = {'TODO': 'Todo', 'PROGRESS': 'In Progress', 'REVIEW': 'In Review', 'DONE': 'Done'}
# o rótulo é a LINHA inteira (cabeçalho, negrito ou «Rótulo:»): a menção no meio de um item não é a seção (achado do
# dogfood no SAC-672: «* /product:refine (critérios de aceite no card)» passava como critério)
AC_HEAD = re.compile(r'^\s*(?:#{1,6}\s+)?[^\w\s]*\s*(?:\*\*|__)?\s*(?:crit[ée]rios?\s+de\s+aceit\w*|acceptance\s+criteria)'
                     r'\s*(?:\*\*|__)?\s*:?\s*(?:\*\*|__)?\s*$', re.I)
LIST_ITEM = re.compile(r'^\s*(?:[-*+]|\d+[.)])\s+(?:\[[ xX]\]\s*)?\S')
HEADING = re.compile(r'^\s*#{1,6}\s')
VT_TOK = re.compile(r'N[ÃA]O[_ ]RECOMENDADA|REQUER[_ ]AJUSTES|APROVADA')
TC_TOK = re.compile(r'N[ÃA]O[_ ]IMPLEMENTADA|PRONTA_PARA_PR[ÓO]XIMA_FASE|PARCIAL|IMPLEMENTADA')
STATUS_LINE = re.compile(r'status', re.I)

class Refuse(Exception): pass
class Unmeasured(Exception): pass

def now():
    return os.environ.get('CYCLE_NOW') or datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%S.000Z')

def git(args, cwd):
    return subprocess.run(['git', '-C', cwd] + args, capture_output=True, text=True)

def state_dir():
    d = os.environ.get('CYCLE_STATE_DIR')
    if d: return d
    r = git(['rev-parse', '--path-format=absolute', '--git-common-dir'], os.getcwd())
    if r.returncode != 0: raise Unmeasured('fora de um repositório git e sem CYCLE_STATE_DIR: não sei onde guardar o estado')
    return os.path.join(os.path.dirname(r.stdout.strip()), '.claude', 'sessions', '_cycle')

def spath(card): return os.path.join(state_dir(), card + '.json')

def load(card):
    p = spath(card)
    if not os.path.isfile(p): return None
    with open(p, encoding='utf-8') as f: return json.load(f)

def save(st):
    p = spath(st['card']); os.makedirs(os.path.dirname(p), exist_ok=True)
    st['updated_at'] = now(); tmp = p + '.tmp'
    with open(tmp, 'w', encoding='utf-8') as f: json.dump(st, f, ensure_ascii=False, indent=2)
    os.replace(tmp, p)

def stages(st): return LIGHT if st['path'] == 'trivial' else FULL

def due(st):
    for s in stages(st):
        if s not in st['stages']: return s
    return None

def cmd_of(stage, card): return CMD[stage].format(c=card)

def tm(args, cwd):
    base = shlex.split(os.environ['CYCLE_TM']) if os.environ.get('CYCLE_TM') else ['bash', os.path.join(HERE, '..', 'utils', 'task-manager', 'tm.sh')]
    return subprocess.run(base + args, capture_output=True, text=True, cwd=cwd)

def read_card(card, cwd):
    r = tm(['item.read', card], cwd)
    if r.returncode == 2: raise Unmeasured(f'o tm.sh não leu o card (rc 2, configuração): {r.stderr.strip()[:300]}')
    if r.returncode != 0: raise Refuse(f'o card {card} não se lê no task manager: {r.stderr.strip()[:300]}')
    try: return json.loads(r.stdout)
    except ValueError: raise Unmeasured('o tm.sh devolveu algo que não é JSON')

def gh(args, cwd):
    base = shlex.split(os.environ['CYCLE_GH']) if os.environ.get('CYCLE_GH') else ['gh']
    try: return subprocess.run(base + args, capture_output=True, text=True, cwd=cwd)
    except FileNotFoundError: raise Unmeasured('gh ausente: não meço o PR')

def verdict(comments, after, header, tok):
    """O último comentário com o cabeçalho, depois de `after`; os tokens só das linhas de status (e da seguinte)."""
    cand = [c for c in comments if header.search(c.get('body') or '') and (c.get('createdAt') or '') > after]
    if not cand: return None, None
    c = max(cand, key=lambda x: x.get('createdAt') or '')
    lines = (c.get('body') or '').splitlines(); found = []
    for i, ln in enumerate(lines):
        if STATUS_LINE.search(ln):
            for l2 in (ln, lines[i + 1] if i + 1 < len(lines) else ''):
                # `\_` é o sublinhado escapado do markdown (edição pela UI): sem tirar o escape, «NÃO\_IMPLEMENTADA»
                # casaria só «IMPLEMENTADA». Defesa: pela API os comentários medidos em 02/12 vinham crus.
                found += [m.group(0).replace(' ', '_').replace('NAO', 'NÃO') for m in tok.finditer(l2.upper().replace('\\_', '_'))]
    return sorted(set(found)), c.get('createdAt')

def prev_done_at(st, stage):
    seq = stages(st); i = seq.index(stage)
    return st['stages'][seq[i - 1]]['done_at'] if i > 0 and seq[i - 1] in st['stages'] else st['began_at']

def measure(st, stage):
    """Devolve a evidência (dict) ou levanta Refuse com o motivo. Nunca escreve."""
    card, wt = st['card'], st['worktree']
    if stage == 'collect':
        d = read_card(card, wt)
        if not (d.get('title') or '').strip(): raise Refuse('o card não tem título')
        return {'title': d['title'][:120], 'state': (d.get('state') or {}).get('name')}
    if stage == 'refine':
        desc = (read_card(card, wt).get('description') or '').splitlines()
        for i, ln in enumerate(desc):
            if AC_HEAD.search(ln):
                n = 0
                for l2 in desc[i + 1:]:
                    if HEADING.match(l2): break
                    if LIST_ITEM.match(l2): n += 1
                if n: return {'criteria_items': n}
        raise Refuse('o corpo do card não tem «Critérios de aceite» seguidos de ao menos um item de lista')
    if stage == 'start':
        root = os.path.join(wt, '.claude', 'sessions'); pat = re.compile(r'(?<![A-Z0-9-])' + re.escape(card) + r'(?![0-9])')
        if os.path.isdir(root):
            for slug in sorted(os.listdir(root)):
                if slug.startswith('_'): continue
                for fn in ('STATE.md', 'context.md'):
                    p = os.path.join(root, slug, fn)
                    if os.path.isfile(p) and pat.search(open(p, encoding='utf-8', errors='replace').read()):
                        return {'session': f'.claude/sessions/{slug}/{fn}'}
        raise Refuse(f'nenhuma sessão em {root} tem STATE.md ou context.md que cite {card}')
    if stage == 'task':
        subs = ((read_card(card, wt).get('hierarchy') or {}).get('subtasks')) or []
        if not subs: raise Refuse('o card não tem subtarefas')
        return {'subtasks': [s.get('identifier') for s in subs]}
    if stage in ('validate-task', 'task-check'):
        hdr, tok, ok = ((re.compile(r'VALIDA[ÇC][ÃA]O', re.I), VT_TOK, 'APROVADA') if stage == 'validate-task'
                        else (re.compile(r'VERIFICA[ÇC][ÃA]O DE IMPLEMENTA', re.I), TC_TOK, 'IMPLEMENTADA'))
        after = prev_done_at(st, stage)
        found, at = verdict(read_card(card, wt).get('comments') or [], after, hdr, tok)
        if found is None: raise Refuse(f'nenhum comentário de {stage} no card depois de {after}')
        if found != [ok]: raise Refuse(f'o veredito do {stage} é {found or "nenhum"}; só {ok}, e sozinho, deixa avançar')
        return {'verdict': ok, 'comment_at': at}
    if stage == 'pre-pr':
        if git(['rev-parse', '--git-dir'], wt).returncode != 0: raise Unmeasured(f'{wt} não é worktree git')
        dirty = [l for l in git(['status', '--porcelain'], wt).stdout.splitlines()
                 if not re.match(r'^.. \.claude/(sessions/|[^/]+\.jsonl$)', l)]
        if dirty: raise Refuse(f'a worktree tem {len(dirty)} mudança(s) fora de commit: o pre-pr mede o que vai no PR')
        head = git(['rev-parse', 'HEAD'], wt).stdout.strip()
        base = os.environ.get('CYCLE_BASE', 'origin/main')
        ahead = git(['rev-list', '--count', f'{base}..HEAD'], wt)
        if ahead.returncode != 0: raise Unmeasured(f'não medi a distância até {base}')
        if int(ahead.stdout.strip() or 0) == 0: raise Refuse(f'nenhum commit além de {base}: não há o que levar ao PR')
        ev = {'head': head}
        if st['path'] == 'trivial':
            cls = os.environ.get('CYCLE_CLASSIFY') or os.path.join(HERE, 'cycle-classify.sh')
            r = subprocess.run(['bash', cls, 'worktree', wt, '--base', base], capture_output=True, text=True)
            f = r.stdout.strip().split('\t')
            if r.returncode != 0 or len(f) < 4: raise Unmeasured(f'o cycle-classify não mediu: {r.stderr.strip()[:200]}')
            if f[3] != 'trivial':
                raise Refuse(f'o caminho leve foi declarado, mas o cycle-classify mede o diff como {f[3]} ({f[-1][:160]}): '
                             f'suba para o caminho completo com «engineer-cycle.sh begin {card} --full»')
            ev['classify'] = f[3]
        gate = shlex.split(os.environ['CYCLE_PREPR_GATE']) if os.environ.get('CYCLE_PREPR_GATE') else ['bash', '.claude/validation/lint-artifacts.sh']
        g = subprocess.run(gate, capture_output=True, text=True, cwd=wt)
        if g.returncode != 0:
            tail = ' | '.join(g.stdout.strip().splitlines()[-3:])
            raise Refuse(f'o gate do pre-pr saiu {g.returncode}: {tail[:300]}')
        return ev
    if stage == 'pr':
        br = git(['rev-parse', '--abbrev-ref', 'HEAD'], wt).stdout.strip()
        r = gh(['pr', 'list', '--head', br, '--state', 'open', '--json', 'number,headRefOid,title,body,url'], wt)
        if r.returncode != 0: raise Unmeasured(f'o gh não listou os PRs: {r.stderr.strip()[:200]}')
        prs = json.loads(r.stdout or '[]')
        if not prs: raise Refuse(f'nenhum PR aberto da branch {br}')
        pat = re.compile(r'(?<![A-Z0-9-])' + re.escape(card) + r'(?![0-9])')
        prs = [p for p in prs if pat.search((p.get('title') or '') + '\n' + (p.get('body') or ''))]
        if not prs: raise Refuse(f'o PR aberto da branch {br} não cita {card} no título nem no corpo')
        p = prs[0]; want = st['stages']['pre-pr']['evidence']['head']
        if p.get('headRefOid') != want:
            raise Refuse(f'a cabeça do PR #{p["number"]} ({(p.get("headRefOid") or "")[:12]}) não é o HEAD medido no pre-pr '
                         f'({want[:12]}): rode «engineer-cycle.sh rewind {card} pre-pr» e o pre-pr de novo')
        return {'pr': p['number'], 'url': p.get('url'), 'head': want}
    if stage == 'done':
        n = st['stages']['pr']['evidence']['pr']
        r = gh(['pr', 'view', str(n), '--json', 'state,mergedAt'], wt)
        if r.returncode != 0: raise Unmeasured(f'o gh não leu o PR #{n}: {r.stderr.strip()[:200]}')
        v = json.loads(r.stdout or '{}')
        if v.get('state') != 'MERGED': raise Refuse(f'o PR #{n} está {v.get("state")}, não MERGED')
        return {'pr': n, 'merged_at': v.get('mergedAt')}
    raise Unmeasured(f'etapa desconhecida: {stage}')

def transition(st, stage, ev):
    smap = STATUS_LIGHT if st['path'] == 'trivial' else STATUS_FULL
    card, wt = st['card'], st['worktree']
    if stage in smap:
        k = smap[stage]; name = os.environ.get('CYCLE_STATUS_' + k) or STATUS_DEFAULT[k]
        r = tm(['status.transition', card, name], wt)
        if r.returncode != 0: raise Refuse(f'o task manager recusou o status «{name}»: {r.stderr.strip()[:200]} (etapa NÃO gravada)')
        ev = dict(ev, status=name)
    seq = stages(st); i = seq.index(stage); nxt = seq[i + 1] if i + 1 < len(seq) else None
    body = (f'🔁 **Ciclo /engineer:cycle — etapa `{stage}` aceita** ({i + 1}/{len(seq)}, caminho {st["path"]})\n\n'
            f'- medido: `{json.dumps(ev, ensure_ascii=False)[:400]}`\n'
            f'- próxima: {"`" + nxt + "` → " + cmd_of(nxt, card) if nxt else "ciclo fechado"}\n- quando: {now()}')
    r = tm(['comment.add', card, '--', body], wt)
    if r.returncode != 0: raise Refuse(f'o comentário no card falhou: {r.stderr.strip()[:200]} (etapa NÃO gravada)')
    return ev

def card_arg(a):
    if not a or not CARD_RE.match(a): raise Unmeasured(f'card inválido: {a!r} (forma ABC-123)')
    return a

def need_state(card):
    st = load(card)
    if st is None: raise Refuse(f'{card} não está em ciclo: comece com «engineer-cycle.sh begin {card}»')
    return st

def main(argv):
    if not argv: raise Unmeasured('uso: engineer-cycle.sh begin|next|check|advance|rewind <CARD> … | --status [--tsv]')
    op = argv[0]
    if op == '--status':
        d = state_dir(); rows = []
        if os.path.isdir(d):
            for fn in sorted(os.listdir(d)):
                if not fn.endswith('.json'): continue
                try: st = json.load(open(os.path.join(d, fn), encoding='utf-8'))
                except ValueError: rows.append((fn[:-5], '?', 'ILEGÍVEL', '', '', '')); continue
                seq = stages(st); dn = [s for s in seq if s in st['stages']]; du = due(st)
                rows.append((st['card'], st['path'], du or 'FECHADO', f'{len(dn)}/{len(seq)}', st.get('updated_at', ''), st.get('worktree', '')))
        if '--tsv' in argv:
            for r in rows: print('\t'.join(r))
            return 0
        print(f'## Cards em ciclo ({len(rows)}) · estado em {d}')
        if not rows: print('- nenhum card em ciclo')
        for c, p, du, prog, up, wt in rows:
            print(f'- **{c}** · caminho {p} · {prog} · devida: `{du}`' + (f' → {cmd_of(du, c)}' if du in CMD else '') + f' · {up} · {wt}')
        return 0
    if op not in ('begin', 'next', 'check', 'advance', 'rewind'): raise Unmeasured(f'operação desconhecida: {op}')
    card = card_arg(argv[1] if len(argv) > 1 else '')
    rest = argv[2:]
    if op == 'begin':
        opts, i = {}, 0
        while i < len(rest):
            if rest[i] in ('--trivial', '--worktree') and i + 1 < len(rest): opts[rest[i]] = rest[i + 1]; i += 2
            elif rest[i] == '--full': opts['--full'] = True; i += 1
            else: raise Unmeasured(f'opção desconhecida: {rest[i]}')
        if '--trivial' in opts and not opts['--trivial'].strip(): raise Unmeasured('--trivial exige o motivo')
        st = load(card)
        if st:
            if opts.get('--full') and st['path'] == 'trivial':
                keep = {k: v for k, v in st['stages'].items() if k == 'collect'}
                st.update(path='full', trivial_reason=None, stages=keep); save(st)
                print(f'{card}: subiu para o caminho completo; devida: {due(st)} → {cmd_of(due(st), card)}'); return 0
            du = due(st); print(f'{card}: retomado ({st["path"]}); devida: {du or "FECHADO"}' + (f' → {cmd_of(du, card)}' if du else '')); return 0
        wt = os.path.abspath(opts.get('--worktree') or (git(['rev-parse', '--show-toplevel'], os.getcwd()).stdout.strip() or os.getcwd()))
        st = {'card': card, 'path': 'trivial' if '--trivial' in opts else 'full', 'trivial_reason': opts.get('--trivial'),
              'worktree': wt, 'began_at': now(), 'stages': {}}
        ev = measure(st, 'collect'); ev = transition(st, 'collect', ev)
        st['stages']['collect'] = {'done_at': now(), 'evidence': ev}; save(st)
        print(f'{card}: ciclo aberto ({st["path"]}' + (f': {st["trivial_reason"]}' if st['trivial_reason'] else '') +
              f'); collect aceita; devida: {due(st)} → {cmd_of(due(st), card)}'); return 0
    st = need_state(card)
    if op == 'next':
        du = due(st); print(f'{du or "FECHADO"}\t{cmd_of(du, card) if du else ""}'); return 0
    if op == 'rewind':
        stage = rest[0] if rest else ''
        if stage not in stages(st): raise Unmeasured(f'etapa fora do caminho {st["path"]}: {stage!r}')
        seq = stages(st)
        for s in seq[seq.index(stage):]: st['stages'].pop(s, None)
        save(st); print(f'{card}: voltou para {stage} → {cmd_of(stage, card)}'); return 0
    du = due(st); stage = rest[0] if rest else du
    if stage not in stages(st): raise Unmeasured(f'etapa fora do caminho {st["path"]}: {stage!r} (etapas: {", ".join(stages(st))})')
    if op == 'check':
        ev = measure(st, stage); print(f'{card} {stage}: OK {json.dumps(ev, ensure_ascii=False)}'); return 0
    if stage in st['stages']: print(f'{card} {stage}: já aceita em {st["stages"][stage]["done_at"]}'); return 0
    if stage != du:
        raise Refuse(f'etapa pulada: {card} está em `{du}`, não em `{stage}`. Rode primeiro {cmd_of(du, card)} '
                     f'e depois «engineer-cycle.sh advance {card} {du}»')
    ev = measure(st, stage); ev = transition(st, stage, ev)
    st['stages'][stage] = {'done_at': now(), 'evidence': ev}; save(st)
    nx = due(st); print(f'{card} {stage}: ACEITA; devida: {nx or "FECHADO"}' + (f' → {cmd_of(nx, card)}' if nx else '')); return 0

try:
    sys.exit(main(sys.argv[1:]))
except Refuse as e:
    print(f'RECUSADO: {e}', file=sys.stderr); sys.exit(1)
except Unmeasured as e:
    print(f'NÃO MEDI: {e}', file=sys.stderr); sys.exit(2)
PY
)"
exec python3 -c "${PYSRC}" "$@"
