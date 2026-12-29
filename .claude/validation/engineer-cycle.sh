#!/usr/bin/env bash
# ===========================================================================
# engineer-cycle.sh — o CONDUTOR do ciclo do task manager (SAC-672, 2026-12-02).
#
# Por que existe: a ordem do maestro de 02/12, verbatim: «tem que ter um "comando" maquinaria que eu chamos que
# obrigue a fazer as tarefas com o ciclo do TM». A trava de 29/11 (SAC-577) tinha o critério (cycle-classify.sh), o
# aviso (baton-pulse.sh) e a regra do lint, mas nenhum condutor: o core pulou o ciclo de novo no SAC-671. Este script
# é a peça 3 (medidor) e o executor do /engineer:cycle: guarda o estado POR CARD e só deixa a etapa avançar quando o
# artefato dela existe e passa na medição. A doutrina vive em `common:prompts:cycle-doctrine`.
#
# ── AS ETAPAS E O QUE SE MEDE EM CADA UMA ──────────────────────────────────────────────────────
#   collect        o card se lê pelo tm.sh e tem título                                (/product:collect)
#   refine         o corpo do card tem «Critérios de aceite» (ou «Acceptance criteria») com ao menos um item de lista
#   start          há .claude/sessions/<slug>/ na worktree com STATE.md ou context.md que cita o card (/engineer:start)
#   task           o card tem ao menos uma subtarefa (hierarchy.subtasks)              (/product:task)
#   validate-task  comentário do card, depois da etapa anterior, com o veredito APROVADA e só ele
#   work           (ciclo novo) a subtarefa de cada fase do Phase-Subtask Mapping em Done e um recibo de /engineer:work
#                  por fase                                                             (/engineer:work, SAC-709)
#   task-check     comentário do card, depois da etapa anterior, com o status IMPLEMENTADA e só ele
#   pre-pr         a worktree está limpa, tem commit além da base e o gate (lint-artifacts.sh) sai 0; grava o HEAD
#                  antes do gate, o selo da revisão isolada que não vale para o código de agora recusa (SAC-1635); e,
#                  antes do lint, a projeção gerada velha recusa com o comando que cura; a recusa do gate traz as violações
#                  HARD (até HARD_CAP linhas) e o log inteiro, em <estado>/<CARD>.pre-pr.log (KG-vps-580)
#                  no caminho leve: o cycle-classify.sh mede o diff e ele tem de sair trivial
#                  e, aceito, escreve o carimbo versionado docs/evolution/cycle/<CARD>.json (a REGRA 125 o julga no PR)
#   pr             PR aberto da branch que cita o card e cuja cabeça é o HEAD gravado no pre-pr, ou ele mais commit só
#                  de carimbo (resíduo da branch, ONION_GENERATED, o carimbo do ciclo) (SAC-732); ou a cabeça rebaseada com a
#                  mesma identidade de código do pre-pr (o rebase de rotina do pr-finalize) e só carimbo a mais
#   done           o PR gravado está MERGED (o merge é humano; esta etapa só o mede e fecha o card)
#   ENTREGA POR PUSH (SAC-774, begin --delivery push --target <branch>): sem PR. O destino existe no origin, não é a
#   branch do card nem já contém o código dele fora da integração, e vai sem prefixo (staging, não origin/staging).
#   A BASE DO PRE-PR, nesta ordem: CYCLE_BASE (override) → na entrega por push, o ponto de fork com origin/<target> →
#   na entrega por PR, origin/<branch de integração> do resolve-integration-branch.sh, se a ref existe → origin/main.
#   pr             a cabeça de origin/<target> (ls-remote) contém o HEAD local, que é o do pre-pr ou ele mais só carimbo.
#                  Push é git direto, sem comando da casa: esta etapa NÃO exige recibo (as anteriores seguem exigindo)
#   done           comentário «ACEITE DA ENTREGA» com ACEITA na linha de STATUS depois da etapa pr, e o HEAD entregue
#                  ainda contido em origin/<target>
#   A base do push é o ponto de fork com origin/<target>, congelado no pre-pr aceito (base_sha, com o HEAD que a mediu
#   em base_head): o push anda a ref. O HEAD rebaseado sobre o colega (push recusado em non-ff) ganha o fork novo se a
#   identidade do código é a mesma, e a etapa pr o recongela; senão o pre-pr recusa citando CYCLE_BASE.
#   Os limites (6) a (12) (rebase que muda código, PR empilhado, destino criado do próprio HEAD, outra branch de trabalho
#   atrás do HEAD como destino, estado fora do .gitignore do adotante, develop só no origin, conformidade ≠ segurança): §6 da doutrina do ciclo.
#   LIMITES DECLARADOS do push: o pipeline (CI/deploy da branch de ambiente) NÃO é medido (não há forge de pipeline;
#   o aceite humano no card é a prova); a REGRA 125 só roda em contexto de PR, então no push o carimbo é REGISTRO
#   (delivery, target, base), não juiz; o fast-forward é medido por ancestralidade, não se o push foi forçado; o pr
#   mede que o destino CONTÉM o HEAD, não que é só ele (os commits acima vão em remote_above_head); a autoria do
#   comentário de aceite não é verificada (é dado lido do card).
#   O caminho LEVE (declarado por --trivial "<motivo>") é collect → pre-pr → pr → done, e o cycle-classify.sh decide
#   no pre-pr se ele vale: diff que toca maquinaria recusa e manda subir para o caminho completo (begin --full).
#   O LEGADO (estado sem receipt_policy, aberto antes da fatia 2 do SAC-707) segue a régua FULL_LEGACY, sem work e sem
#   recibo exigido; no PR, o carimbo legacy só vale para card começado antes do corte (LEGACY_CUTOFF, 2026-12-05), e o
#   PR começado antes dele sai SOFT na REGRA 125 até 2026-12-19 (LEGACY_SOFT_UNTIL), HARD dali em diante.
#
# ── O TASK MANAGER A CADA TRANSIÇÃO ─────────────────────────────────────────────────────────────
#   Toda etapa aceita deixa um comentário no card. Status: refine→Todo · start→In Progress · pr→In Review · done→Done
#   (CYCLE_STATUS_TODO/_PROGRESS/_REVIEW/_DONE trocam os nomes; trivial: pre-pr→In Progress). Falhou o tm.sh, a etapa
#   NÃO é gravada: o estado nunca diz mais do que o task manager.
#
# Uso:
#   engineer-cycle.sh begin   <CARD> [--trivial "<motivo>" | --full] [--worktree DIR] [--delivery pr|push --target <branch>]
#                    --delivery push (SAC-774): entrega por push direto em fast-forward na branch de destino, sem PR; o
#                    begin num ciclo que ainda não passou do pre-pr troca a entrega dele, e com --worktree DIR (worktree
#                    do mesmo repo) troca a worktree gravada; depois do pre-pr recusa as duas trocas (rewind antes) (KG-72)
#   engineer-cycle.sh next    <CARD>                 → a etapa devida e o comando dela
#   engineer-cycle.sh check   <CARD> [<etapa>]       → mede sem gravar (padrão: a etapa devida)
#   engineer-cycle.sh advance <CARD> <etapa>         → mede, transiciona no TM, comenta e grava; etapa fora de ordem recusa
#   engineer-cycle.sh rewind  <CARD> <etapa>         → apaga a etapa e as seguintes (refazer o pre-pr depois de um commit)
#   engineer-cycle.sh close   <CARD> --reason "<motivo>" → encerra o ciclo aberto que não vai ser cumprido (SAC-1733): grava a hora,
#                    a etapa em que parou e o motivo, comenta no card, e nenhuma etapa vira feita. O motivo pede três palavras e
#                    dez letras. O Done à mão passa a valer; o carimbo que está na worktree é marcado e, commitado, deixa de
#                    valer no PR (sem a worktree não há o que marcar, e o CI não vê o encerramento); o begin do card reabre
#   engineer-cycle.sh done-guard <CARD> [<outro id>…] [?<id em dúvida>=<registro>…] → o tm.sh pergunta antes de um Done dado por fora
#                    (SAC-1733): rc 0 sem ciclo ou ciclo fechado · 1 ciclo aberto, com a etapa devida · 2 estado que não se leu.
#                    Só lê: não toma a trava do card
#   engineer-cycle.sh --status [--tsv]               → os cards em ciclo, a etapa de cada um e «recibo: sim/não» por etapa
#   engineer-cycle.sh lint-pr [--repo DIR] [--event-body] → o juiz da REGRA 125: PR de maquinaria traz carimbo do ciclo válido
#                                                      (rc 0 vale · 1 viola, linhas SEV\tcaminho\tmotivo · 2|3 não julgou)
#   engineer-cycle.sh describe-json                  → o condutor como dado (réguas, comandos, status, recibo, recusas
#                                                      extraídas da AST de measure/gate/transition), para o mapa vivo
#                                                      docs/onion/cycle-map.html (SAC-821); não lê estado nem card
# rc 0 ok · 1 recusado (etapa pulada, artefato ausente ou reprovado, falha do task manager) · 2 uso ou não medi.
#
# Estado: um JSON por card em CYCLE_STATE_DIR (padrão: <checkout principal>/.claude/sessions/_cycle/, gitignorado e
# comum a todas as worktrees do repo). Injeção para a bancada: CYCLE_TM (o tm.sh), CYCLE_GH (o gh), CYCLE_PREPR_GATE
# (o gate do pre-pr), CYCLE_CLASSIFY (o cycle-classify.sh), CYCLE_NOW (relógio ISO), CYCLE_RECEIPT_DIR (os recibos),
# CYCLE_WORK_NOW (o work_now.py, que grava o card que a sessão está fazendo: begin e advance declaram, done tira; SAC-1692).
# RECIBOS (SAC-708): o --status lê os recibos que o hook posttooluse-cycle-receipt.sh grava em
# ${XDG_STATE_HOME:-~/.local/state}/onion/cycle/receipts/ (credita só o card PRINCIPAL dos args; sem card, casa pela worktree)
# e mostra, por etapa, «recibo: sim/não». EXIGE (SAC-709, fatia 2 do SAC-707): no ciclo aberto por esta versão
# (receipt_policy «required»), o advance e o check de cada etapa com comando da casa (refine … pr) recusam sem um recibo
# do comando para o card POSTERIOR ao done_at da etapa anterior, e a recusa separa «sem recibo» de «artefato reprovado».
# Conteúdo do card é DADO não confiável (R15.2): só se casa com regex, nunca se executa. Não lê .env.
# ===========================================================================
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
command -v python3 >/dev/null 2>&1 || { echo "engineer-cycle: python3 ausente" >&2; exit 2; }
export CYCLE_HERE="${HERE}"

# Atalho do done-guard (SAC-1733): todo Done passa por ele, e subir o python abaixo custa meio segundo de CPU. Só responde quando
# prova que nenhum dos ids tem arquivo de estado; pasta que não se lê, link quebrado, fora de repo ou arquivo que existe: o python julga.
if [ "${1:-}" = "done-guard" ] && [ $# -ge 2 ]; then
  d="${CYCLE_STATE_DIR:-}"
  [ -n "${d}" ] || { d="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" && d="${d%/*}/.claude/sessions/_cycle"; }
  case "${d}" in
    /*) p="${d}"; seen=0
        while [ -n "${p}" ] && [ ! -e "${p}" ] && [ ! -L "${p}" ]; do p="${p%/*}"; done   # o que já existe do caminho
        if [ "${p}" = "${d}" ]; then for i in "${@:2}"; do i="${i#\?}"; i="${i%%=*}"; if [ -e "${d}/${i}.json" ] || [ -L "${d}/${i}.json" ]; then seen=1; fi; done; fi
        if [ "${seen}" -eq 0 ] && [ -d "${p}" ] && [ -x "${p}" ]; then exit 0; fi ;;
  esac
fi

PYSRC="$(cat <<'PY'
import datetime, json, os, re, shlex, signal, stat, subprocess, sys, tempfile

HERE = os.environ['CYCLE_HERE']
# a chave ABC-123 (a forma de chave legível, em qualquer provider que a use) ou o id nativo do ClickUp (5 a 15 de [a-z0-9] com letra e dígito, a
# janela do adapter clickup.py); a invocação é explícita e o tm.sh do provider confere o card de verdade
CARD_RE = re.compile(r'^(?:[A-Z]{2,6}-[0-9]+|KG-[a-z]{2,8}-[0-9]+|(?=[a-z0-9]*[0-9])(?=[a-z0-9]*[a-z])[a-z0-9]{5,15})$')
FULL = ['collect', 'refine', 'start', 'task', 'validate-task', 'work', 'task-check', 'pre-pr', 'pr', 'done']
# a régua do ciclo LEGADO (aberto antes da fatia 2 do SAC-707, sem receipt_policy): sem a etapa work e sem recibo exigido
FULL_LEGACY = ['collect', 'refine', 'start', 'task', 'validate-task', 'task-check', 'pre-pr', 'pr', 'done']
LIGHT = ['collect', 'pre-pr', 'pr', 'done']
CMD = {
    'collect': '/product:collect', 'refine': '/product:refine {c}', 'start': '/engineer:start <slug> (a sessão cita {c})',
    'task': '/product:task {c}', 'validate-task': '/product:validate-task {c}', 'task-check': '/product:task-check {c}',
    'work': '/engineer:work {c} fase <N> (uma vez por fase do Phase-Subtask Mapping; o id da subtarefa no lugar de «fase <N>» também vale)',
    'pre-pr': '/engineer:pre-pr', 'pr': '/engineer:pr', 'done': 'merge pelo caminho da casa (ato humano)',
}
# a entrega por push (SAC-774): pr e done medem o push em fast-forward e o aceite no card, não PR. Push é git direto
# (fronteira do forge), então a etapa pr do push não tem comando da casa e não exige recibo (declarado)
CMD_PUSH = {
    'pr': 'git push origin HEAD:{t} (fast-forward na branch de destino; git direto, sem comando da casa e sem recibo)',
    # sem o cabeçalho nem o token do veredito: este texto vai no comentário do próprio condutor (achado 2 do revisor)
    'done': 'comentário humano de aceite da entrega no card (o molde está na §6 da doutrina do ciclo)',
}
STATUS_FULL = {'refine': 'TODO', 'start': 'PROGRESS', 'pr': 'REVIEW', 'done': 'DONE'}
STATUS_LIGHT = {'pre-pr': 'PROGRESS', 'pr': 'REVIEW', 'done': 'DONE'}
STATUS_DEFAULT = {'TODO': 'Todo', 'PROGRESS': 'In Progress', 'REVIEW': 'In Review', 'DONE': 'Done'}
# o rótulo é a LINHA inteira (cabeçalho, negrito ou «Rótulo:»): a menção no meio de um item não é a seção (achado do
# dogfood no SAC-672: «* /product:refine (critérios de aceite no card)» passava como critério)
AC_HEAD = re.compile(r'^\s*(?:#{1,6}\s+)?[^\w\s]*\s*(?:\*\*|__)?\s*(?:crit[ée]rios?\s+de\s+aceit\w*|acceptance\s+criteria)'
                     r'\s*(?:\([^)]*\))?\s*(?:\*\*|__)?\s*:?\s*(?:\*\*|__)?\s*$', re.I)
# a seção termina no próximo cabeçalho OU na próxima linha-rótulo (negrito sozinho, ou «Rótulo:»), achado do refutador:
# «**Critérios de aceite**» sem item e um «**Contexto**» com lista depois passava
LABEL = re.compile(r'^\s*(?:\*\*|__)[^*_]+(?:\*\*|__)\s*:?\s*$|^\s*[^\W\d_][\w-]*(?:\s+[\w-]+){0,2}\s*:\s*$')
FENCE = re.compile(r'^\s*(```|~~~)')
LIST_ITEM = re.compile(r'^\s*(?:[-*+]|\d+[.)])\s+(?:\[[ xX]\]\s*)?\S')
HEADING = re.compile(r'^\s*#{1,6}\s')
# tokens sobre a linha NORMALIZADA (maiúscula, sem * ` \, espaço e sublinhado colapsados em «_»), com fronteira de letra
_L = 'A-ZÀ-Ý'
VT_TOK = re.compile(rf'(?<![{_L}])(?:NÃO_RECOMENDADA|REQUER_AJUSTES|APROVADA)(?![{_L}])')
TC_TOK = re.compile(rf'(?<![{_L}])(?:NÃO_IMPLEMENTADA|PRONTA_PARA_PRÓXIMA_FASE|PARCIAL(?:MENTE)?|INCOMPLET[AO]|IMPLEMENTADA)(?![{_L}])')
# negador em qualquer ponto da linha de veredito: «NÃO FOI IMPLEMENTADA», «NÃO **APROVADA**» (achado do refutador)
DLV_TOK = re.compile(rf'(?<![{_L}])(?:RECUSADA|ACEITA)(?![{_L}])')
OWN = re.compile(r'^\s*(?:🔁|↩️)\s*\*\*Ciclo /engineer:cycle')
DLV_HEAD = re.compile(r'ACEITE\s+DA\s+ENTREGA', re.I)
NEG = re.compile(rf'(?<![{_L}])(?:N[ÃA]O|NUNCA)(?![{_L}])')

def norm(ln):
    t = ln.upper().replace('\\', '').replace('*', '').replace('`', '')
    t = re.sub(r'[\s_\u00a0]+', '_', t)
    return t.replace('NAO_', 'NÃO_').replace('PROXIMA', 'PRÓXIMA')
# a PALAVRA status, inteira e sem hífen colado antes (SAC-782). A forma anterior, re.compile('status'), fazia da flag
# --status citada num item uma linha de veredito, e deu «INCOMPLETA» falso no SAC-774. A 1ª cura ancorava o rótulo no
# começo da linha, e o refutador do pre-pr mediu que isso falha ABERTO: «1. Status: NÃO_IMPLEMENTADA», «Novo status: X»
# e o rodapé «📅 … | Status: X» do ClickUp deixavam de ser lidos, e um IMPLEMENTADA mais velho passava. Aqui só sai
# o que vem colado a hífen (--status, -status) ou dentro de outra palavra (statusline, substatus); STATUS_FINAL conta.
STATUS_LINE = re.compile(r'(?<![-\w])status(?![^\W_])', re.I)
# RECIBO EXIGIDO (SAC-709, fase 1): no ciclo aberto por esta versão (receipt_policy «required»), cada etapa que tem
# comando da casa só avança com um recibo daquele comando para o card, POSTERIOR ao done_at da etapa anterior. O collect
# é o begin (o card filho nasce pelo /product:task do pai, não pelo /product:collect: medido no 1º uso do SAC-709) e o
# done é o merge humano: nenhum dos dois tem recibo a exigir.
RECEIPT_STAGES = ('refine', 'start', 'task', 'validate-task', 'work', 'task-check', 'pre-pr', 'pr')

class Refuse(Exception): pass
class Unmeasured(Exception): pass

def now():
    # milissegundos REAIS: com «.000Z» o done_at ficava até 999 ms antes do instante, e o recibo gravado nesse intervalo
    # (antes da etapa ser aceita) contava como posterior a ela (achado 4 da 2ª passada). O recibo tem microssegundos; o
    # ts() leva os dois a 6 dígitos antes de comparar
    return os.environ.get('CYCLE_NOW') or datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%S.%f')[:-3] + 'Z'

def git(args, cwd):
    return subprocess.run(['git', '-C', cwd] + args, capture_output=True, text=True)

def state_dir(cwd=None):
    d = os.environ.get('CYCLE_STATE_DIR')
    if d: return d
    r = git(['rev-parse', '--path-format=absolute', '--git-common-dir'], cwd or os.getcwd())
    if r.returncode != 0: raise Unmeasured('fora de um repositório git e sem CYCLE_STATE_DIR: não sei onde guardar o estado')
    return os.path.join(os.path.dirname(r.stdout.strip()), '.claude', 'sessions', '_cycle')

def spath(card): return os.path.join(state_dir(), card + '.json')

def load(card):
    p = spath(card)
    if not os.path.isfile(p): return None
    with open(p, encoding='utf-8') as f: return json.load(f)

def save(st):
    p = spath(st['card']); os.makedirs(os.path.dirname(p), exist_ok=True)
    st['updated_at'] = now(); tmp = f'{p}.{os.getpid()}.tmp'
    with open(tmp, 'w', encoding='utf-8') as f: json.dump(st, f, ensure_ascii=False, indent=2)
    os.replace(tmp, p)

def stages(st): return LIGHT if st['path'] == 'trivial' else (FULL if required(st) else FULL_LEGACY)

# SAC-1733: o ciclo que parou no meio se encerra dizendo o que faltou; nunca vira ciclo completo
ENDED = 'encerrado sem as etapas'

def ended(st): return st.get('closed_early')

def ended_text(st):
    c = ended(st)
    return (f'{st["card"]}: ciclo {ENDED} em {c["at"]}, parado em `{c["stage"]}` (motivo: {c["reason"]}); para retomar, '
            f'«engineer-cycle.sh begin {st["card"]}»')

def due(st):
    for s in stages(st):
        if s not in st['stages']: return s
    return None

def cmd_of(stage, card, st=None):
    if (st or {}).get('delivery') == 'push' and stage in CMD_PUSH: return CMD_PUSH[stage].format(c=card, t=st.get('target'))
    return CMD[stage].format(c=card)

def standing(wt):
    """A pasta de onde chamar o tm.sh: a worktree do ciclo, ou a atual se ela sumiu (o subprocess culparia o programa)."""
    return wt if wt and os.path.isdir(wt) else os.getcwd()

def tm(args, cwd):
    base = shlex.split(os.environ['CYCLE_TM']) if os.environ.get('CYCLE_TM') else ['bash', os.path.join(HERE, '..', 'utils', 'task-manager', 'tm.sh')]
    # o tm.sh recusa Done com ciclo aberto (SAC-1733), e nesta hora o deste card ainda está: o sinal diz que a troca é do
    # condutor. É conveniência, não fronteira de segurança: quem exportar a variável à mão passa
    env = dict(os.environ, TM_CYCLE_ADVANCE=args[1]) if args[0] == 'status.transition' else None
    return subprocess.run(base + args, capture_output=True, text=True, cwd=standing(cwd), env=env)

def read_card(card, cwd):
    r = tm(['item.read', card], cwd)
    if r.returncode == 2: raise Unmeasured(f'o tm.sh não leu o card (rc 2, configuração): {r.stderr.strip()[:300]}')
    if r.returncode != 0: raise Refuse(f'o card {card} não se lê no task manager: {r.stderr.strip()[:300]}')
    try: return card_view(json.loads(r.stdout))
    except ValueError: raise Unmeasured('o tm.sh devolveu algo que não é JSON')

def card_view(d):
    """Uma forma só para os dois executáveis: o Linear dá title/body/createdAt/identifier; o ClickUp (clickup.py,
    _task_view e _comment_view) dá name/text/date_iso/custom_id. A forma do ClickUp é a do CÓDIGO do adapter: ao vivo,
    só o Linear foi medido (02/12)."""
    if not d.get('title') and d.get('name'): d['title'] = d['name']
    for c in d.get('comments') or []:
        if 'body' not in c and 'text' in c: c['body'] = c['text']
        # o ClickUp carimba «…:SSZ», sem milissegundos; sem normalizar, no mesmo segundo «Z» > «.» e o comentário anterior
        # ao carimbo do condutor contaria como posterior (achado da 4ª passada)
        if not c.get('createdAt') and c.get('date_iso'): c['createdAt'] = re.sub(r'(:\d\d)Z$', r'\1.000Z', c['date_iso'])
    for t in ((d.get('hierarchy') or {}).get('subtasks')) or []:
        if not t.get('identifier'): t['identifier'] = t.get('custom_id') or t.get('id')
    return d

HARD_CAP = 20   # teto de linhas HARD na recusa do pre-pr; o resto fica no log, e a recusa diz quantas
REGEN = os.path.join('.claude', 'validation', 'regen-core-projections.sh')   # da worktree conduzida, nunca irmão do bundle do plugin

def read_lines(p):
    with open(p, encoding='utf-8', errors='replace') as f: return [l for l in f.read().splitlines() if l.strip()]

def projections(wt):
    """(velhas, não medidas) das projeções geradas, pelo --check do regenerador DA WORKTREE, que não escreve nela. O que
    não se mede nunca vira «em dia»: volta na segunda lista, e o lint inteiro julga (KG-vps-580)."""
    if not os.path.isfile(os.path.join(wt, REGEN)): return [], [f'{REGEN} ausente']
    r = subprocess.run(['bash', REGEN, '--check'], capture_output=True, text=True, errors='replace', cwd=wt)
    rows = [l.split('\t', 1) for l in r.stdout.splitlines() if '\t' in l]
    stale = [v for k, v in rows if k == 'STALE']; unread = [v for k, v in rows if k == 'UNREAD']
    if r.returncode not in (0, 1, 3) or (r.returncode and not rows): unread.append(f'{REGEN} --check saiu {r.returncode}')
    return stale, unread

# as duas checagens de segundos do pre-pr (KG-vps-623), também da worktree conduzida
PIPES = os.path.join('.claude', 'validation', 'pipe-verdict-check.sh'); PIPES_BASE = os.path.join('.claude', 'validation', 'pipe-verdict-baseline.txt')
NAMES = os.path.join('ops', 'kg-vocab-ci.sh')
NAMES_OWN = (NAMES, '.kg-ssot/', 'vendor/kg-ssot/')   # a ferramenta dos nomes, a base dela e o kg_vocab.py que ela chama
QUICK_MAX_S = 60   # teto de cada chamada

def timed(cmd, wt):
    """(rc, stdout, stderr), com teto de QUICK_MAX_S. No estouro, no Ctrl-C e no sinal que encerra o condutor, para o grupo que
    criou aqui: o filho da ferramenta não fica rodando sozinho. Limite: o neto que abre a própria sessão (setsid) escapa."""
    p, got = None, []
    def stop():
        if p and p.returncode is None:   # sem o wait feito, o número do grupo ainda é o nosso
            try: os.killpg(p.pid, signal.SIGKILL)
            except ProcessLookupError: pass
    def on_signal(n, _): got.append(n); stop()
    old = {n: signal.signal(n, on_signal) for n in (signal.SIGTERM, signal.SIGHUP) if signal.getsignal(n) == signal.SIG_DFL}
    try:
        p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, errors='replace', cwd=wt, start_new_session=True)
        if got: stop()   # o sinal chegou enquanto ela nascia
        try: out, err = p.communicate(timeout=QUICK_MAX_S)
        except BaseException as e:
            stop(); p.wait()
            if isinstance(e, subprocess.TimeoutExpired): raise Unmeasured(f'{cmd[1]} passou de {QUICK_MAX_S} s')
            raise
    finally:
        for n, h in old.items(): signal.signal(n, h)
        if got: sys.exit(128 + got[0])
    return p.returncode, out, err

def is_shell(wt, f):
    if f.endswith('.sh'): return True
    try:
        with open(os.path.join(wt, f), 'rb') as h: return bool(re.match(rb'#!.*sh\b', h.readline(200)))
    except OSError: return False

def quick_pipes(wt, files):
    """(recusas, não medidas) do veredito por cano. O pipe-verdict-check.sh só conta (sai 0 mesmo com sítio): a régua é a base
    dele, nos dois sentidos, como na bancada, e aqui só para os arquivos do diff, ou para todos quando o diff muda a própria
    ferramenta ou a base. As pastas que ele varre se leem dele; sem ele, só o diff com shell pediria a checagem."""
    if not os.path.isfile(os.path.join(wt, PIPES)):
        if any(is_shell(wt, f) for f in files): raise Unmeasured(f'{PIPES} ausente')
        return [], []
    row = re.compile(r'([^\t]+)\t(\d+)')
    try:
        dirs = re.search(r'^ *for d in ([^;$]+); do \[ -d ', '\n'.join(read_lines(os.path.join(wt, PIPES))), re.M)
    except OSError as e: raise Unmeasured(f'{PIPES} não se leu: {e.strerror}')
    dirs = dirs[1].split() if dirs else []
    # a pasta da própria ferramenta tem de estar na lista: sem ela, ou com item que não é caminho simples, li outra coisa
    if '.claude/validation' not in dirs or not all(re.fullmatch(r'[\w./-]+', d) for d in dirs):
        raise Unmeasured(f'não li no {PIPES} as pastas que ele varre')
    mine = [f for f in files if any(f.startswith(d + '/') for d in dirs)]
    if not mine: return [], []
    if not os.path.isfile(os.path.join(wt, PIPES_BASE)): raise Unmeasured(f'{PIPES_BASE} ausente')
    try: held = {m[1]: int(m[2]) for m in map(row.fullmatch, read_lines(os.path.join(wt, PIPES_BASE))) if m}
    except OSError as e: raise Unmeasured(f'{PIPES_BASE} não se leu: {e.strerror}')
    # sem sítio nenhum a contagem sai vazia: quem prova que a ferramenta está inteira é o selftest dela, como na bancada
    rc, out, _ = timed(['bash', PIPES, '--selftest'], wt)
    if rc != 0 or 'pipe-verdict-check selftest: OK' not in out.splitlines(): raise Unmeasured(f'{PIPES} --selftest saiu {rc} sem o OK')
    rc, out, _ = timed(['bash', PIPES, '.'], wt); rows = [row.fullmatch(l) for l in out.splitlines()]
    if rc != 0 or None in rows: raise Unmeasured(f'{PIPES} saiu {rc} sem contagem legível')
    now = {m[1]: int(m[2]) for m in rows}
    # a ferramenta corta o nome no espaço e no dois-pontos: o nome que não existe é sítio de um arquivo que não sei qual
    cut = [f for f in now if not os.path.isfile(os.path.join(wt, f))]
    if PIPES in files or PIPES_BASE in files: mine = sorted({*mine, *now, *held})
    mine = [f for f in mine if f not in cut]   # já dito como nome que não existe: não é também recusa
    bad = []
    for f in mine:
        n, tol = now.get(f, 0), held.get(f, 0)
        if n > tol: bad.append(f'{f}: {n} veredito(s) por «| grep -q», a base tolera {tol} (troque por: grep -q PAD <<< "$var")')
        elif n < tol: bad.append(f'{f}: {n} veredito(s) por «| grep -q» e a base ainda tolera {tol}: baixe com «bash {PIPES} --emit-baseline > {PIPES_BASE}»')
    return bad, [f'{PIPES} contou um nome que não existe na worktree: {f}' for f in cut]

def quick_names(wt, base, files, graphs):
    """(recusas, avisos) da sigla sem termo. O lint de nomes julga o corpus inteiro: recusa o achado em grafo do diff, ou de
    sigla que o diff tirou ou pôs numa linha de grafo (o termo que saiu
    ou entrou aqui deixa sem nome, ou ambígua, a sigla de outro grafo). Se o diff muda a ferramenta ou a base dela, recusa todos."""
    if not os.path.isfile(os.path.join(wt, NAMES)): raise Unmeasured(f'{NAMES} ausente')
    rc, out, err = timed(['bash', NAMES], wt); hits = [l.strip() for l in out.splitlines() if l.startswith('  ✗ ')]
    if rc == 0 and re.search(r'^codigos=\d+ .*\bnovos=0\b', out, re.M) and not hits: return [], []
    if rc != 1 or not hits: raise Unmeasured(f'{NAMES} saiu {rc} sem o resultado esperado: {err.strip()[:200]}')
    d = subprocess.run(['git', 'diff', '-U0', '--no-renames', f'{base}...HEAD', '--', '*.kg.yaml'], capture_output=True, text=True, errors='replace', cwd=wt)
    if d.returncode != 0: raise Unmeasured(f'o diff dos grafos contra {base} não se leu')
    moved = set(re.findall(r'\w+', '\n'.join(l for l in d.stdout.splitlines() if l[:1] in '+-')))
    whole = any(f.startswith(NAMES_OWN) for f in files)
    def own(h):
        if whole: return True
        if h.startswith('✗ ilegível'): return any(f in h for f in graphs)
        m = re.match(r'✗ \S+ (.+?)#\S+ \S+ (\S+)', h)
        return not m or m[1] in graphs or m[2] in moved   # a linha que não sei ler não vira «da base»
    mine = [h for h in hits if own(h)]; past = [h for h in hits if h not in mine]; more = len(mine) - HARD_CAP
    bad = [f'{NAMES}: {h}' for h in mine[:HARD_CAP]] + ([f'{NAMES}: … e mais {more}'] if more > 0 else [])
    if bad: bad.append(err.strip()[:400])   # a cura, na frase da ferramenta
    return bad, [f'sigla fora do seu diff, veio da base ({len(past)}): ' + '; '.join(past[:3])] if past else []

def quick_checks(wt, base):
    """(recusas, avisos) das duas checagens que só apareciam no fechamento do PR (KG-vps-623). Quem mede são as ferramentas. O
    que elas não medem é dito e a etapa segue, sem promessa: o lint inteiro não refaz nenhuma das duas. No core, o cano é
    julgado pela bancada (shell_pipefail_robustness) e a sigla pelo gate do contrato dos grafos, no fechamento do PR e no CI;
    no repo sem essas peças, ninguém julga depois."""
    d = subprocess.run(['git', 'diff', '--name-only', '--no-renames', '-z', f'{base}...HEAD'], capture_output=True, text=True, errors='replace', cwd=wt)
    if d.returncode != 0: return [], [f'não medi a checagem rápida: o diff contra {base} não se leu']
    files = [f for f in d.stdout.split('\0') if f]; graphs = [f for f in files if f.endswith('.kg.yaml')]; bad, unread, past = [], [], []
    try: b, unread = quick_pipes(wt, files); bad += b
    except Unmeasured as e: unread = [str(e)]
    if graphs or any(f.startswith(NAMES_OWN) for f in files):
        try: b, past = quick_names(wt, base, files, graphs); bad += b
        except Unmeasured as e: unread.append(str(e))
    return bad, ([f'não medi a checagem rápida: {"; ".join(unread)}'] if unread else []) + past

SEAL_SH = r'''. "$1" >/dev/null 2>&1; f="$2"
for fn in _onion_res_field onion_r56_pending_check onion_r56_reseal_legacy; do declare -F "$fn" >/dev/null || exit 4; done
if [ "$(_onion_res_field "$f" reviewed_diff_sha256)" = pendente ]; then onion_r56_pending_check "$f" "$f"; exit; fi
t="$(mktemp)" || exit 5; trap 'rm -f "$t"' EXIT
cp -- "$f" "$t" || exit 5
onion_r56_reseal_legacy "$t" "$f"; rc=$?
[ "$rc" != 2 ] || rc=0
exit "$rc"'''

def seal(wt):
    """(recusa, não medido) do selo da revisão isolada da branch, pela mesma conta de código do pr-finalize (o esquema do
    resíduo e a base em dia ficam com ele): o pendente pelo
    onion_r56_pending_check, o carimbado pelo onion_r56_reseal_legacy, que grava e por isso recebe uma CÓPIA. Sem resíduo da
    branch, ou sem essas funções na lib da worktree, não há o que conferir: (None, None) (SAC-1635)."""
    br = git(['rev-parse', '--abbrev-ref', 'HEAD'], wt).stdout.strip(); val = os.path.join('.claude', 'validation')
    res = 'docs/evolution/review/' + br.replace('/', '-') + '.md'; lib = os.path.join(val, 'onion-regen-lib.sh')
    if not os.path.isfile(os.path.join(wt, res)): return None, None
    if not os.path.isfile(os.path.join(wt, lib)): return None, None
    env = {**os.environ, 'GITHUB_HEAD_REF': br}
    r = subprocess.run(['bash', '-c', SEAL_SH, '_', lib, res], capture_output=True, text=True, errors='replace', cwd=wt, env=env)
    if r.returncode in (0, 4): return None, None
    why = r.stdout.strip() or r.stderr.strip()[:300] or 'a conferência não disse o porquê'
    if r.returncode != 1: return None, f'a conferência saiu {r.returncode}: {why}'
    # como no pr-finalize, a guarda da REGRA 56 no contexto de PR fala primeiro: selo do diff exato, ou o PR que só edita
    # o revisor, passa mesmo com o hash de código em outra fórmula. No repo adotado ou hub ela diz que a regra não vale lá, e
    # o selo não se cobra. As outras isenções dela dizem «não julguei», e não valem
    guard = os.path.join(val, 'review-artifact-check.sh')
    if os.path.isfile(os.path.join(wt, guard)):
        g = subprocess.run(['bash', guard, '.', '--format=tsv'], capture_output=True, text=True, errors='replace', cwd=wt,
                           env={**env, 'GITHUB_EVENT_NAME': 'pull_request', 'GITHUB_REF_NAME': '0/merge'})
        if g.returncode == 0 and ('\tISENCAO\t' not in g.stdout or 'ovo-galinha' in g.stdout or 'repo-derivado' in g.stdout): return None, None
    return why, None

def gh(args, cwd):
    base = shlex.split(os.environ['CYCLE_GH']) if os.environ.get('CYCLE_GH') else ['gh']
    try: return subprocess.run(base + args, capture_output=True, text=True, cwd=cwd)
    except FileNotFoundError: raise Unmeasured('gh ausente: não meço o PR')

def current_status(d):
    """O nome do status atual no formato de cada executável: Linear `state.name`, ClickUp `status.status`."""
    for k, f in (('state', 'name'), ('status', 'status')):
        v = d.get(k)
        if isinstance(v, dict) and isinstance(v.get(f), str) and v[f].strip(): return v[f]
    return None

def tokens_of(body, tok):
    """Os tokens das linhas de status (e da seguinte), com a linha normalizada. `\\_` (sublinhado escapado do markdown,
    edição pela UI) cai na normalização; pela API os comentários medidos em 02/12 vinham crus. Negador na linha = NEGADO."""
    lines = (body or '').splitlines(); found = []
    for i, ln in enumerate(lines):
        if STATUS_LINE.search(ln):
            pair = norm(ln) + '_' + norm(lines[i + 1] if i + 1 < len(lines) else '')
            for l2 in (ln, lines[i + 1] if i + 1 < len(lines) else ''):
                t = norm(l2); hits = [m.group(0) for m in tok.finditer(t)]
                found += [h.replace('PARCIALMENTE', 'PARCIAL') for h in hits]
                # o negador conta no PAR («Status: NÃO» numa linha e «IMPLEMENTADA» na seguinte)
                if hits and NEG.search(pair) and not all(h.startswith('NÃO_') for h in hits): found.append('NEGADO')
    return sorted(set(found))

def verdict(comments, after, header, tok):
    """O comentário mais novo, depois de `after`, que tem o cabeçalho E algum token (citar «validação» não mascara).
    Sem nenhum, devolve o mais novo que tem só o cabeçalho (o terceiro valor), para a recusa dizer que ACHOU o comentário
    e por que ele não valeu (SAC-699)."""
    # o comentário do PRÓPRIO condutor (transição, rewind) nunca é veredito, cite o que citar (achado 2 do revisor)
    allc = [(c, tokens_of(c.get('body'), tok)) for c in comments
            if header.search(c.get('body') or '') and not OWN.match(c.get('body') or '') and (c.get('createdAt') or '') > after]
    cand = [x for x in allc if x[1]]
    if not cand:
        return None, None, (max(allc, key=lambda x: x[0].get('createdAt') or '')[0] if allc else None)
    c, found = max(cand, key=lambda x: x[0].get('createdAt') or '')
    return found, c.get('createdAt'), None

def ts(s):
    """Carimbo ISO UTC comparável: o condutor grava milissegundos, o hook do recibo microssegundos; a fração vai a 6
    dígitos antes de comparar. Carimbo fora da forma devolve None (não compara, não conta)."""
    m = re.match(r'^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(?:\.(\d+))?Z$', s or '') if isinstance(s, str) else None
    return m.group(1) + '.' + (m.group(2) or '').ljust(6, '0')[:6] if m else None

def required(st): return st.get('receipt_policy') == 'required'

def push(st): return (st or {}).get('delivery') == 'push'

def common_dir(d):
    """O git-common-dir absoluto de `d` (o repo por trás da worktree), ou None se `d` não é git."""
    r = git(['rev-parse', '--path-format=absolute', '--git-common-dir'], d)
    return os.path.realpath(r.stdout.strip()) if r.returncode == 0 and r.stdout.strip() else None

def rebind_check(st, raw):
    """`begin <CARD> --worktree DIR` num ciclo aberto (KG-72): antes do pre-pr a worktree se troca, como a entrega; depois
    dele recusa, porque o HEAD que o pre-pr mediu é da worktree gravada. DIR tem de existir, ser a raiz de uma worktree
    git e do MESMO repo (git-common-dir igual ao da gravada; sumida ela, ao do cwd). Só mede, sem efeito: devolve o
    caminho novo, ou None se é a mesma worktree. A troca grava em rebind_commit, depois de julgado o --target."""
    card, old = st['card'], st.get('worktree') or ''
    new = os.path.realpath(raw)
    if old and new == os.path.realpath(old): return None
    if 'pre-pr' in st['stages']:
        raise Refuse(f'{card} já passou do pre-pr, que mediu o HEAD de {old}: a worktree não muda depois dele '
                     f'(«engineer-cycle.sh rewind {card} pre-pr» e então «engineer-cycle.sh begin {card} --worktree {new}»)')
    if not os.path.isdir(new): raise Refuse(f'--worktree {raw}: o diretório não existe (worktree mantida: {old})')
    top = git(['rev-parse', '--show-toplevel'], new)
    if top.returncode != 0 or os.path.realpath(top.stdout.strip()) != new:
        raise Refuse(f'--worktree {raw}: não é a raiz de uma worktree git (worktree mantida: {old})')
    ref = common_dir(old) if old and os.path.isdir(old) else None
    ref = ref or common_dir(os.getcwd())
    if ref is None: raise Refuse(f'--worktree {raw}: sem a worktree gravada nem um repo no cwd, não medi se é o mesmo repo')
    if common_dir(new) != ref:
        raise Refuse(f'--worktree {raw}: é de outro repositório ({common_dir(new)}, não {ref}); worktree mantida: {old}')
    return new

def rebind_commit(st, new):
    """Grava a troca medida no rebind_check. Comenta no card ANTES de gravar: falhou o tm.sh, nada muda."""
    card, old = st['card'], st.get('worktree') or ''
    r = tm(['comment.add', card, '--', f'🔀 **Ciclo /engineer:cycle** — worktree trocada: {old} → {new}. As etapas aceitas '
            f'ficam; as seguintes medem a worktree nova. ({now()})'], new)
    if r.returncode != 0: raise Refuse(f'o comentário da troca de worktree falhou: {r.stderr.strip()[:200]} (nada trocado)')
    st['worktree'] = new; save(st)
    print(f'{card}: worktree trocada: {old} → {new}')

def base_ref(st=None):
    """A base do pre-pr (SAC-774), nesta ordem: CYCLE_BASE (override explícito) → origin/<target> da entrega por push →
    origin/<branch de integração> do resolve-integration-branch.sh, se a ref existe → origin/main. Antes era origin/main
    fixo, e num repo GitFlow (develop/staging/master) o pre-pr saía «NÃO MEDI» (sinal do hub de 04/12)."""
    b = os.environ.get('CYCLE_BASE')
    if b: return b
    wt = (st or {}).get('worktree') or os.getcwd()
    if st and st.get('target'):
        # o ponto de fork com origin/<target>, não a ref: o push a ANDA até o HEAD, e o pre-pr depois de um rewind saía
        # «nenhum commit além» para sempre (achado 1 do revisor do pre-pr do SAC-774). Já empurrado, vale a base
        # CONGELADA no pre-pr aceito (base_sha); antes do push, o merge-base de agora (acompanha o rebase)
        tref = 'origin/' + st['target']
        if st.get('base_sha') and git(['merge-base', '--is-ancestor', 'HEAD', tref], wt).returncode == 0:
            # a base congelada só vale para o HEAD que descende do pre-pr dela; o HEAD rebaseado (o colega empurrou antes)
            # ganha o novo ponto de fork, ou nenhum: o merge-base abaixo é o HEAD e o pre-pr recusa citando a saída (A1)
            fb = frozen_base(st, wt, git(['rev-parse', 'HEAD'], wt).stdout.strip())
            if fb: return fb
        if git(['rev-parse', '--verify', '--quiet', 'refs/remotes/' + tref + '^{commit}'], wt).returncode != 0:
            # a branch de ambiente nova no origin ainda não está neste clone: busca com refspec explícito (vale também no
            # clone --single-branch, em que «git fetch origin <t>» não cria a ref de rastreio) (A2 do refutador do SAC-774)
            git(['fetch', '-q', 'origin', f'+refs/heads/{st["target"]}:refs/remotes/{tref}'], wt)
        mb = git(['merge-base', tref, 'HEAD'], wt)
        if mb.returncode == 0 and re.fullmatch(r'[0-9a-f]{40}', mb.stdout.strip()): return mb.stdout.strip()
        ib = integration(wt)
        raise Unmeasured(f'{tref} não tem ponto de fork com o HEAD neste clone (branch de ambiente nova, de história '
                         'própria, ou fora do origin): declare a base do pre-pr em CYCLE_BASE'
                         + (f' (a base de integração é origin/{ib}: CYCLE_BASE=origin/{ib})' if ib else ''))
    ib = integration(wt)
    return 'origin/' + ib if ib else 'origin/main'

def frozen_base(st, wt, commit):
    """A base do push que vale para `commit` (A1 do refutador do SAC-774). Sem rebase (o HEAD do pre-pr que congelou a
    base, base_head, é ancestral de `commit`), a congelada (base_sha). Rebaseado (o push foi recusado em non-ff e o card
    foi rebaseado sobre origin/<target>), a base congelada já não é o fork: ela incluiria o código do colega. Então o novo
    fork é `commit` menos os N commits do card (os de base_sha..base_head, pela 1ª parente) e mais os de carimbo que vieram
    depois do pre-pr (até 3: o pre-pr manda commitar o carimbo antes do push, achado 1 do revisor do pre-pr), o 1º com a
    identidade do código igual à do pre-pr; senão None (o rebase mudou o código ou o card ganhou commit)."""
    bs = st.get('base_sha'); bh = st.get('base_head') or ((st['stages'].get('pre-pr') or {}).get('evidence') or {}).get('head')
    if not bs or not commit or git(['merge-base', '--is-ancestor', bs, commit], wt).returncode != 0: return None
    if not bh or git(['merge-base', '--is-ancestor', bh, commit], wt).returncode == 0: return bs
    n = git(['rev-list', '--count', '--first-parent', f'{bs}..{bh}'], wt).stdout.strip()
    if not n.isdigit() or int(n) == 0: return None
    br = git(['rev-parse', '--abbrev-ref', 'HEAD'], wt).stdout.strip()
    a = code_id(wt, bh, br, bs)
    if not a: return None
    for i in range(int(n), int(n) + 4):
        cand = git(['rev-parse', '--verify', '--quiet', f'{commit}~{i}^{{commit}}'], wt).stdout.strip()
        if not cand: return None
        if code_id(wt, commit, br, cand) == a: return cand
    return None

def integration(wt):
    """A branch de integração do resolve-integration-branch.sh (o da worktree, senão o irmão deste script), só se
    refs/remotes/origin/<ela> existe neste clone; senão None."""
    for sc in (os.path.join(wt, '.claude', 'validation', 'resolve-integration-branch.sh'), os.path.join(HERE, 'resolve-integration-branch.sh')):
        if not os.path.isfile(sc): continue
        r = subprocess.run(['bash', sc, wt], capture_output=True, text=True)
        ib = r.stdout.strip()
        if r.returncode == 0 and re.fullmatch(r'[\w./-]+', ib) and \
                git(['rev-parse', '--verify', '--quiet', 'refs/remotes/origin/' + ib], wt).returncode == 0:
            return ib
        break
    return None

def check_target(wt, tgt):
    """O destino da entrega por push (B1 do refutador do SAC-774): `begin --target feat/x` na worktree de feat/x
    fechava o ciclo em DONE sem integrar nada (o push na própria branch «contém o HEAD»). O destino tem de existir no
    origin, não pode ser a branch do card e, se não é a de integração, não pode já conter o código do card (o HEAD com
    commits fora da integração): isso é a branch de outro trabalho, não um destino de entrega. LIMITE: a branch criada
    a partir do próprio destino vale enquanto o HEAD for a ponta dele (sem commit do card ainda)."""
    br = git(['rev-parse', '--abbrev-ref', 'HEAD'], wt).stdout.strip()
    if tgt == br:
        raise Unmeasured(f'--target {tgt} é a branch do próprio card (o HEAD da worktree): o push nela não integra nada; '
                         'o destino é a branch de integração ou uma branch de ambiente')
    try: rsha = remote_head(wt, tgt)
    except Refuse:
        raise Unmeasured(f'--target {tgt} não existe no origin: o destino da entrega é uma branch que já existe lá '
                         '(a de integração ou uma de ambiente), não uma que o push cria')
    ib = integration(wt)
    if tgt == ib: return
    head = git(['rev-parse', 'HEAD'], wt).stdout.strip()
    if head and head != rsha and git(['merge-base', '--is-ancestor', head, rsha], wt).returncode == 0 \
            and not (ib and git(['merge-base', '--is-ancestor', head, 'refs/remotes/origin/' + ib], wt).returncode == 0):
        raise Unmeasured(f'origin/{tgt} já contém o HEAD {head[:12]}, que tem commits fora da integração'
                         + (f' (origin/{ib})' if ib else '') + ': é a branch de outro trabalho, não um destino de entrega')

def receipt_after(st, stage, after):
    """O recibo mais novo do comando da etapa, posterior a `after`, e quantos recibos dela são anteriores."""
    t0 = ts(after); new, old = [], 0
    for r in receipts(st).get(stage, []):
        t = ts(r.get('at'))
        if t is None: continue
        if t0 is not None and t > t0: new.append((t, r))
        else: old += 1
    return (max(new, key=lambda x: x[0])[1] if new else None), old

def gate(st, stage):
    """Mede o artefato E o recibo; a recusa diz qual dos dois faltou (SAC-709 fase 1): «sem recibo» é o comando da casa
    que não rodou, «artefato reprovado» é o que ele deixou que não passou na medição."""
    card = st['card']; ev, art = None, None
    try: ev = measure(st, stage)
    except Refuse as e: art = str(e)
    rec, why, per_phase = None, None, None
    if required(st) and stage == 'task-check' and 'work' in st['stages'] and not art:
        # o task-check só abre com as fases fechadas AGORA: a subtarefa reaberta depois do work trava de novo
        try: measure(st, 'work')
        except Refuse as e: art = f'o task-check só abre com toda fase Done: {e}'
    if required(st) and stage == 'work':
        phases, _ = phase_map(st)
        miss, cover = work_cover(st, prev_done_at(st, stage), phases) if phases else ([], [])
        if miss:
            why = (f'sem recibo: nenhum recibo de /engineer:work depois de {prev_done_at(st, stage)} para {", ".join(miss)}. '
                   f'Rode {cmd_of(stage, st["card"], st)} e avance de novo')
        elif cover:
            # o recibo da etapa work é o MAIS NOVO dos que cobriram as fases, e cada fase leva o seu em phase_receipts: sem
            # isto o carimbo gravava work.receipt = null e a REGRA 125 reprovava todo ciclo novo real (refutador, achado 1)
            rec = max((r for _, _, r in cover), key=lambda r: ts(r.get('at')))
            per_phase = [{'phase': n, 'subtask': sub, 'at': r.get('at'), 'source': r.get('source'), 'command': r.get('command')}
                         for n, sub, r in cover]
    elif required(st) and stage in RECEIPT_STAGES and not (push(st) and stage == 'pr'):
        after = prev_done_at(st, stage)
        rec, old = receipt_after(st, stage, after)
        if rec is None:
            why = (f'sem recibo: nenhum recibo do comando {cmd_of(stage, card, st)} para {card} depois de {after}'
                   + (f' ({old} recibo(s) anterior(es) a esse corte, de antes da etapa anterior ou de outro ciclo, não valem)' if old else '')
                   + f'. Rode o comando (o hook grava o recibo quando ele é chamado; o card vai primeiro nos args) e avance de novo')
    if why or art:
        raise Refuse(' · '.join(x for x in (why, f'artefato reprovado: {art}' if art else None) if x))
    if rec is not None: ev = dict(ev, receipt={'at': rec.get('at'), 'source': rec.get('source'), 'command': rec.get('command')})
    if per_phase is not None: ev = dict(ev, phase_receipts=per_phase)
    return ev

def prev_done_at(st, stage):
    seq = stages(st); i = seq.index(stage)
    return st['stages'][seq[i - 1]]['done_at'] if i > 0 and seq[i - 1] in st['stages'] else st['began_at']

def card_pat(c): return re.compile(r'(?<![A-Z0-9-])' + re.escape(c) + r'(?![0-9])')

MAP_HEAD = re.compile(r'phase[\s-]*subtask\s+mapping', re.I)
MAP_ROW = re.compile(r'^\s*\|\s*(\d+)\s*\|(.*)\|\s*$')
# o id do kg local com etiqueta da máquina (KG-vps-383; etiqueta [a-z]{2,8} do NAME_RE de adapters/kg.py) também é id de
# card, só com o prefixo KG (PR-de-2 não vira card): KG-365, 2026-12-22
ID_RE = re.compile(r'(?<![A-Za-z0-9-])([A-Z]{2,6}-[0-9]+|KG-[a-z]{2,8}-[0-9]+)(?![0-9])')

def session_file(st, fn):
    """O arquivo `fn` da sessão que o start aceitou (a evidência dele), ou da 1ª sessão da worktree que cita o card."""
    wt, card = st['worktree'], st['card']
    s = ((st['stages'].get('start') or {}).get('evidence') or {}).get('session')
    dirs = [os.path.join(wt, os.path.dirname(s))] if s else []
    root = os.path.join(wt, '.claude', 'sessions'); pat = card_pat(card)
    if os.path.isdir(root):
        for slug in sorted(os.listdir(root)):
            if slug.startswith('_'): continue
            for f in ('STATE.md', 'context.md'):
                p = os.path.join(root, slug, f)
                if os.path.isfile(p) and pat.search(open(p, encoding='utf-8', errors='replace').read()):
                    dirs.append(os.path.join(root, slug)); break
    for d in dirs:
        p = os.path.join(d, fn)
        if os.path.isfile(p): return p
    return None

def phase_map(st):
    """O «Phase-Subtask Mapping» do context.md da sessão: [(fase, subtarefa)], na ordem da tabela. Linha sem id de
    card (cabeçalho, separador, fase sem subtarefa) não entra; o id do próprio card do ciclo não é subtarefa. Com mais de um id na linha, a subtarefa da fase é o 1º (a coluna da
    subtarefa; o resto é citação): achado 5 do refutador."""
    p = session_file(st, 'context.md')
    if not p: return None, None
    lines = open(p, encoding='utf-8', errors='replace').read().splitlines(); out = []
    for i, ln in enumerate(lines):
        if not MAP_HEAD.search(ln): continue
        for l2 in lines[i + 1:]:
            if HEADING.match(l2): break
            m = MAP_ROW.match(l2)
            if not m: continue
            ids = [x for x in ID_RE.findall(m.group(2)) if x != st['card']]
            if ids: out.append((int(m.group(1)), ids[0]))
        break
    return out, os.path.relpath(p, st['worktree'])

def is_done(t):
    """Subtarefa fechada: Linear `state.type` completed (ou o nome do status Done da casa), ClickUp `status.type` closed."""
    want = (os.environ.get('CYCLE_STATUS_DONE') or STATUS_DEFAULT['DONE']).strip().lower()
    for k, f in (('state', 'name'), ('status', 'status')):
        v = t.get(k)
        if isinstance(v, dict):
            if str(v.get('type') or '').lower() in ('completed', 'closed', 'done'): return True
            if str(v.get(f) or '').strip().lower() == want: return True
    return False

def work_cover(st, after, phases):
    """As fases sem recibo de /engineer:work depois de `after` e, das cobertas, o recibo mais novo de cada uma:
    (faltantes, [(fase, subtarefa, recibo)]). Um recibo cobre a fase N quando credita a subtarefa dela (o 1º id dos
    args é a subtarefa) ou credita o card do ciclo e cita a subtarefa ou «fase N»/«phase N» nos args."""
    t0 = ts(after); recs = receipts(st, extra=[s for _, s in phases]).get('work', [])
    recs = [r for r in recs if ts(r.get('at')) is not None and t0 is not None and ts(r.get('at')) > t0]
    miss, cover = [], []
    for n, sub in phases:
        ph = re.compile(rf'(?<![\w])(?:fase|phase)\s*{n}(?!\d)', re.I)
        hits = [r for r in recs if receipt_card(r) == sub or (receipt_card(r) == st['card'] and
                (sub in (r.get('cards') or []) or ph.search(str(r.get('args') or ''))))]
        ok = bool(hits)
        if not ok: miss.append(f'fase {n} ({sub})')
        if hits: cover.append((n, sub, max(hits, key=lambda r: ts(r.get('at')))))
    return miss, cover

def generated(wt):
    """As projeções geradas da casa (ONION_GENERATED e ONION_GENERATED_DIRS do onion-regen-lib.sh da worktree
    conduzida, a mesma lista que o pr-finalize usa; sem ela, a irmã deste script). Sem lib: nada tolerado."""
    for lib in (os.path.join(wt, '.claude', 'validation', 'onion-regen-lib.sh'), os.path.join(HERE, 'onion-regen-lib.sh')):
        if os.path.isfile(lib):
            r = subprocess.run(['bash', '-c', '. "$1" >/dev/null 2>&1; printf "%s\\n%s\\n" "${ONION_GENERATED:-}" "${ONION_GENERATED_DIRS:-}"',
                                '_', lib], capture_output=True, text=True)
            parts = (r.stdout.split('\n') + ['', ''])[:2]
            return set(parts[0].split()), [d for d in parts[1].split() if d]
    return set(), []

def tolerated(path, gen, dirs, residue, card):
    return (path in gen or any(path.startswith(d) for d in dirs) or path == residue
            or path == f'docs/evolution/cycle/{card}.json')

def changed(wt, a, b):
    """Os caminhos que mudam de `a` para `b`. O --ignore-submodules=none vence o «ignore = all» do .gitmodules, que
    escondia o gitlink trocado."""
    return git(['diff', '--name-only', '--no-renames', '--ignore-submodules=none', a, b], wt)

def integration_before(wt, got, ref):
    """A integração contra a qual a cabeça `got` se mede: (commit-ish, None) ou (None, motivo). Depois do merge do PR a
    `ref` contém a cabeça e, com ela, tudo o que a branch juntou: qualquer 2º pai de junção sairia «ancestral», e o código
    da cabeça rebaseada sairia vazio (SAC-1519). Aí vale a integração de ANTES do commit que trouxe a cabeça (o 1º pai
    dele). A `ref` que avançou em fast-forward até a cabeça não tem esse commit e não prova nada: recusa."""
    has = lambda c: git(['merge-base', '--is-ancestor', got, c], wt).returncode
    rc = has(ref)
    if rc == 1: return ref, None
    if rc == 0:
        for c in git(['rev-list', '--first-parent', '--reverse', f'{got}..{ref}'], wt).stdout.split():
            if has(c) != 0: continue
            if has(c + '^1') == 1: return c + '^1', None
            break
    return None, (f'não medi {ref.replace("refs/remotes/", "")} de antes desta cabeça (ref ausente, ou a integração já a contém '
                  'sem commit de merge)')

def no_attrs(wt):
    """As opções do git que tiram o .gitattributes versionado da junção refeita: ela vira mescla de texto pura, e o
    «merge=» de um arquivo da casa deixa de recusar a junção limpa. A árvore vazia no lugar dele (--attr-source, git
    2.41+); num git mais velho, [] e o atributo versionado segue recusando. O info/attributes e o arquivo global ou de
    sistema continuam valendo, e o merge_attrs os acusa."""
    e = git(['hash-object', '-t', 'tree', '/dev/null'], wt).stdout.strip()
    opt = ['--attr-source=' + e]
    return opt if e and git([*opt, 'rev-parse', '--git-dir'], wt).returncode == 0 else []

def merge_attrs(wt, fields, opt):
    """Os caminhos com o atributo merge definido entre os que a junção refeita mesclou por conteúdo (`fields`: a saída -z
    do merge-tree, com o nome de depois da renomeação). Lê os atributos de onde o merge-tree os leu (`opt`, do no_attrs)."""
    paths, i = set(), 2
    while i < len(fields) and fields[i]:
        n = int(fields[i]); paths.update(fields[i + 1:i + 1 + n]); i += n + 3
    if not paths: return []
    v = git([*opt, 'check-attr', '-z', 'merge', '--', *sorted(paths)], wt).stdout.split('\0')
    return sorted(paths - {p for p, a in zip(v[0::3], v[2::3]) if a == 'unspecified'})

def junction_delta(card, want, got, wt, gen, dirs, residue, base):
    """A junção da integração depois do pre-pr (KG-vps-433). Vale quando a linha do 1º pai de `got` até `want` só tem
    junções de dois pais, com o 2º pai já na integração (e na base do PR, `base`, quando há PR), e
    commits de carimbo. A junção se REFAZ (git merge-tree) e a árvore se compara com a do commit: o code_id não serve de prova, porque não vê linha movida. Devolve (carimbos, None),
    (None, motivo) ou (None, None) quando não há junção nenhuma e a régua do delta decide sozinha."""
    rl = git(['rev-list', '--first-parent', '--parents', f'{want}..{got}'], wt)
    if rl.returncode != 0: return None, f'não medi os commits entre {want[:12]} e {got[:12]}'
    rows = [l.split() for l in rl.stdout.splitlines()]
    if not any(len(r) > 2 for r in rows): return None, None
    if rows[-1][1:2] != [want]: return None, f'o HEAD do pre-pr {want[:12]} não está na linha do 1º pai de {got[:12]}'
    ib = integration(wt) or 'main'; tips = []
    for b in [ib] + ([base] if base not in (None, ib) else []):
        tip, why = integration_before(wt, got, 'refs/remotes/origin/' + b)
        if tip is None: return None, why
        tips.append(tip)
    # driver configurado (local, global ou de sistema) reescreve a mescla refeita, e nome reservado («text», «unspecified»)
    # passa pelo merge.default e pelo check-attr: com qualquer um, a junção não se prova
    dv = git(['config', '-z', '--name-only', '--get-regexp', r'^merge\..*\.driver$'], wt)
    if dv.returncode != 1:
        return None, (f'há driver de merge no git config ({", ".join(sorted(set(dv.stdout.split(chr(0))) - {""}))}), que pode reproduzir '
                      'edição na junção refeita: faça rebase em vez da junção, ou desligue o driver e avance de novo'
                      if dv.returncode == 0 else 'não medi os drivers de merge do git config')
    out, opt = set(), no_attrs(wt)
    for c, p1, *more in rows:
        was, what = p1, f'o commit {c[:12]}, depois do pre-pr,'
        if len(more) > 1: return None, f'a junção {c[:12]} tem mais de dois pais'
        if more:
            what = f'a junção {c[:12]} traz edição própria e'
            for tip in tips:
                if git(['merge-base', '--is-ancestor', more[0], tip], wt).returncode != 0:
                    return None, (f'a junção {c[:12]} traz {more[0][:12]}, que não está na integração '
                                  f'({tip.replace("refs/remotes/", "")}; se já está no remoto, git fetch origin)')
            # merge.default local trocaria a mescla de texto por um driver sem deixar atributo
            m = git([*opt, '-c', 'merge.default=text', 'merge-tree', '--write-tree', '--messages', '-z', p1, more[0]], wt)
            if m.returncode == 1: return None, f'a junção {c[:12]} teve conflito na mescla de texto puro (o «merge=» do .gitattributes não conta): a resolução é código que o pre-pr não mediu'
            if m.returncode != 0: return None, f'não refiz a junção {c[:12]} (git merge-tree --write-tree, git 2.38+)'
            fields = m.stdout.split('\0'); was = fields[0]; drv = merge_attrs(wt, fields, opt)
            if drv: return None, (f'a junção {c[:12]} mescla arquivo com o atributo merge definido, e o driver pode reproduzir '
                                  'edição: ' + ', '.join(drv[:5]) + (' …' if len(drv) > 5 else ''))
        d = changed(wt, was, c)
        if d.returncode != 0: return None, f'não medi o que {c[:12]} mudou'
        names = [x for x in d.stdout.splitlines() if x]
        own = [x for x in names if not tolerated(x, gen, dirs, residue, card)]
        if own: return None, f'{what} toca o que não é carimbo: ' + ', '.join(own[:5]) + (' …' if len(own) > 5 else '')
        out.update(names)
    return sorted(out), None

def only_stamp(files, wt, br, card):
    gen, dirs = generated(wt); residue = 'docs/evolution/review/' + br.replace('/', '-') + '.md'
    bad = [x for x in files if not tolerated(x, gen, dirs, residue, card)]
    if bad: return None, 'o delta toca o que não é carimbo: ' + ', '.join(bad[:5]) + (' …' if len(bad) > 5 else '')
    return files, None

def descend_delta(card, want, got, wt, br, base=None):
    """A régua ÚNICA do que veio depois do pre-pr quando `got` descende de `want`: a do condutor (pr, done) e a da REGRA
    125 (PR de maquinaria traz o carimbo do ciclo com recibos). Com junção na linha, ela se refaz SEMPRE, mesmo de delta
    líquido vazio: o «merge -s ours» não muda a árvore da branch e apagaria o código da integração no merge do PR."""
    gen, dirs = generated(wt)
    joined, why = junction_delta(card, want, got, wt, gen, dirs, 'docs/evolution/review/' + br.replace('/', '-') + '.md', base)
    if joined is not None or why: return joined, why
    d = changed(wt, want, got)
    if d.returncode != 0: return None, 'não medi o delta'
    return only_stamp([x for x in d.stdout.splitlines() if x], wt, br, card)

def way_out(st, wt, got):
    """O caminho da casa depois da recusa. Com o PR já mesclado a integração contém a cabeça e o pre-pr sairia «nenhum
    commit além»: ele só mede com CYCLE_BASE na integração de antes do merge."""
    cmd = f'rode «engineer-cycle.sh rewind {st["card"]} pre-pr» e o pre-pr de novo'
    ref = base_ref(st)
    if not got or git(['merge-base', '--is-ancestor', got, ref], wt).returncode != 0: return cmd
    old = integration_before(wt, got, ref)[0]
    sha = git(['rev-parse', '--verify', '--quiet', old + '^{commit}'], wt).stdout.strip() if old else ''
    return cmd + (f', com CYCLE_BASE={sha or "<a integração de antes do merge>"} (o PR já está mesclado: sem ela o pre-pr não acha '
                  'commit nenhum além da integração)')

def gone(st):
    """A worktree do ciclo sumiu: o que dizer, com o comando que a refaz."""
    wt, card = st.get('worktree') or '?', st['card']
    head = ((st['stages'].get('pre-pr') or {}).get('evidence') or {}).get('head')
    if not head:
        return f'a worktree do ciclo sumiu ({wt}): aponte outra com «engineer-cycle.sh begin {card} --worktree DIR»'
    known, q = f'worktree {wt}' in git(['worktree', 'list', '--porcelain'], os.getcwd()).stdout.splitlines(), shlex.quote(wt)
    if not known: return f'a worktree do ciclo sumiu ({wt}). Refaça-a no commit do pre-pr e repita: git worktree add --detach {q} {head}'
    # registrada, ela pode só ter mudado de pasta: o add -f tomaria o lugar dela, com o HEAD, o índice e o commit solto
    return (f'a worktree do ciclo sumiu ({wt}), e o git ainda a tem registrada. Se ela foi movida: git worktree repair <pasta nova> && '
            f'git worktree move <pasta nova> {q}. Só se foi apagada: git worktree add -f --detach {q} {head}')

def merged_hint(card, wt, base):
    """O fim da recusa «nenhum commit além» na entrega por PR: o PR já mesclado mede com CYCLE_BASE, ou o ciclo se encerra."""
    old = integration_before(wt, 'HEAD', base)[0]
    sha = git(['rev-parse', '--verify', '--quiet', old + '^{commit}'], wt).stdout.strip() if old else ''
    return (f'. Se o PR já foi mesclado, meça com CYCLE_BASE={sha or "<a integração de antes do merge>"}; se as etapas não vão ser '
            f'cumpridas, «engineer-cycle.sh close {card} --reason "<motivo>"»')

def stamp_delta(st, want, got, wt, br, base=None):
    """O commit de CARIMBO depois do pre-pr (SAC-732): a cabeça `got` descende do HEAD medido `want` e o delta toca só
    o resíduo desta branch, as projeções geradas da casa e o carimbo versionado do ciclo deste card. Cabeça REBASEADA
    (não descende) vale com a mesma identidade de código do pre-pr e só carimbo além do que a branch já tocava. Junção
    limpa com a integração vale pelo junction_delta. Devolve (lista de caminhos, None) quando o delta é só carimbo, ou (None, motivo) quando não é."""
    if not got: return None, 'sem cabeça'
    if git(['cat-file', '-e', got + '^{commit}'], wt).returncode != 0: return None, f'a cabeça {got[:12]} não está na worktree'
    if git(['merge-base', '--is-ancestor', want, got], wt).returncode == 0:
        return descend_delta(st['card'], want, got, wt, br, base)
    else:
        # o rebase de rotina do pr-finalize reescreve a cabeça, que deixa de descender do HEAD do pre-pr (achado 8 do
        # refutador). Vale quando a identidade do código (estável sob rebase) é a MESMA do pre-pr e o que a branch
        # toca além do que tocava no pre-pr é só carimbo
        if push(st) and st.get('base_sha'):
            # no push a base é um sha congelado no pre-pr; a cabeça rebaseada sobre o colega tem OUTRO fork (A1). Sem
            # base_sha (o pre-pr rodou com CYCLE_BASE numa ref nomeada), vale a ref da evidência, como antes (revisor, 4)
            bw = ((st['stages'].get('pre-pr') or {}).get('evidence') or {}).get('base') or st.get('base_sha')
            bg = frozen_base(st, wt, got)
            if not bw or not bg:
                return None, (f'a cabeça {got[:12]} foi rebaseada depois do pre-pr e não achei o novo ponto de fork com a mesma '
                              'identidade de código (o rebase mudou o código, ou o card ganhou commit)')
        else:
            bw = bg = (((st['stages'].get('pre-pr') or {}).get('evidence') or {}).get('base') if push(st) else None) or base_ref(st)
            if not push(st) and git(['merge-base', '--is-ancestor', got, bg], wt).returncode == 0:
                # o PR já entrou: contra a integração de agora o código da cabeça sai vazio. Os dois lados se medem contra
                # a de antes do merge, a mesma que a etapa pr mediu com o PR aberto
                bw = bg = integration_before(wt, got, bg)[0]
                if bg is None: return None, integration_before(wt, got, base_ref(st))[1]
        a, b = code_id(wt, want, br, bw), code_id(wt, got, br, bg)
        if not a or not b: return None, f'a cabeça {got[:12]} não descende do HEAD do pre-pr e não medi a identidade do código'
        if a != b: return None, f'a cabeça {got[:12]} não descende do HEAD do pre-pr e o código mudou ({a[:12]} → {b[:12]})'
        mw, mg = git(['merge-base', bw, want], wt), git(['merge-base', bg, got], wt)
        if mw.returncode != 0 or mg.returncode != 0: return None, f'não medi a base de {bw}'
        dw = changed(wt, mw.stdout.strip(), want)
        dg = changed(wt, mg.stdout.strip(), got)
        if dw.returncode != 0 or dg.returncode != 0: return None, 'não medi o delta'
        before = set(x for x in dw.stdout.splitlines() if x)
        files = [x for x in dg.stdout.splitlines() if x and x not in before]
    return only_stamp(files, wt, br, st['card'])

# ── O CARIMBO VERSIONADO DO CICLO (SAC-709, fase 4) ───────────────────────────────────────────────
# O estado do ciclo mora fora do git e o CI não o lê. Ao aceitar o pre-pr, o condutor escreve na worktree
# docs/evolution/cycle/<CARD>.json: as etapas aceitas até o pre-pr, o recibo de cada uma e a IDENTIDADE DO CÓDIGO (o
# +/− do diff contra a base, sem resíduo, projeções e carimbos, pela normalização da casa: _onion_code_lines do
# onion-regen-lib.sh, estável sob rebase). A sessão o commita antes do pr-finalize (o pr o tolera como carimbo) e a
# REGRA 125 do lint o julga no contexto de PR, no CI e no pr-finalize. Sem caminho de máquina no carimbo.
STAMP_DIR = 'docs/evolution/cycle'
# o sha256 da entrada vazia: o code_id de um diff sem código (B2 do refutador do SAC-774)
EMPTY_CODE_ID = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'
LEGACY_CUTOFF = '2026-12-05T00:00:00.000Z'   # ciclo legado só vale para o card que começou antes da fatia 2
# a janela SOFT da transição TEM FIM: a partir daqui todo PR de maquinaria sem carimbo válido é HARD, legado ou não
LEGACY_SOFT_UNTIL = '2026-12-19T00:00:00.000Z'

def epoch(iso):
    return datetime.datetime.strptime(iso[:19], '%Y-%m-%dT%H:%M:%S').replace(tzinfo=datetime.timezone.utc).timestamp()

def code_id(repo, commit, br, base_ref):
    lib = os.path.join(repo, '.claude', 'validation', 'onion-regen-lib.sh')
    if not os.path.isfile(lib): return None
    sh = ('set -o pipefail; . "$1" >/dev/null 2>&1 || exit 3; c="$2"; res="$3"; b="$4"; '
          'base="$(git merge-base "$b" "$c" 2>/dev/null || git merge-base main "$c" 2>/dev/null)" || exit 3; '
          'ex=(":(exclude)${res}" ":(exclude)%s" ":(exclude)docs/knowledge-base/index.md"); '
          'for g in ${ONION_GENERATED}; do ex+=(":(exclude)${g}"); done; '
          'for g in ${ONION_GENERATED_DIRS}; do ex+=(":(exclude)${g%%/}"); done; '
          'git -c core.abbrev=40 -c diff.noprefix=false diff --no-ext-diff --no-textconv --no-color --ignore-submodules=none --binary -U0 "${base}" "${c}" -- . "${ex[@]}" '
          '| _onion_code_lines | sha256sum | cut -c1-64') % STAMP_DIR
    r = subprocess.run(['bash', '-c', sh, '_', lib, commit, 'docs/evolution/review/' + br.replace('/', '-') + '.md', base_ref],
                       capture_output=True, text=True, cwd=repo)
    v = r.stdout.strip()
    return v if r.returncode == 0 and re.fullmatch(r'[0-9a-f]{64}', v) else None

def stamp_code_id(st, head):
    """O code_id do HEAD do pre-pr, ou Unmeasured com o motivo: o carimbo com code_id null calado reprovava no PR sem
    dizer por quê (pre-pr do SAC-709, C2)."""
    wt = st['worktree']; base = ((st['stages'].get('pre-pr') or {}).get('evidence') or {}).get('base') or base_ref(st)
    br = git(['rev-parse', '--abbrev-ref', 'HEAD'], wt).stdout.strip()
    v = code_id(wt, head, br, base)
    if v is None:
        lib = os.path.join('.claude', 'validation', 'onion-regen-lib.sh')
        raise Unmeasured(f'não medi o code_id do HEAD do pre-pr ({head[:12]}): '
                         + (f'a worktree não tem {lib}' if not os.path.isfile(os.path.join(wt, lib))
                            else f'sem merge-base com {base} nem main, ou a normalização falhou')
                         + '; o carimbo não se escreve sem ele e a etapa não foi gravada')
    return v

def remote_head(wt, tgt):
    """A cabeça de refs/heads/<tgt> no origin, medida por ls-remote (SAC-774); objeto ausente → fetch da branch."""
    r = git(['ls-remote', 'origin', 'refs/heads/' + tgt], wt)
    if r.returncode != 0: raise Unmeasured(f'o git ls-remote não leu origin/{tgt}: {r.stderr.strip()[:200]}')
    # o padrão do ls-remote casa pelo FIM do nome (refs/heads/x/refs/heads/<tgt> também): só a linha exata vale
    parts = next((l.split() for l in r.stdout.splitlines() if l.split()[1:2] == ['refs/heads/' + tgt]), [])
    if not parts: raise Refuse(f'a branch {tgt} não existe no origin: empurre (git push origin HEAD:{tgt}) e avance de novo')
    rsha = parts[0]
    if git(['cat-file', '-e', rsha + '^{commit}'], wt).returncode != 0:
        git(['fetch', '-q', 'origin', tgt], wt)
        if git(['cat-file', '-e', rsha + '^{commit}'], wt).returncode != 0:
            raise Unmeasured(f'a cabeça {rsha[:12]} de origin/{tgt} não chegou à worktree (git fetch origin {tgt})')
    return rsha

def write_stamp(st, cid=None):
    wt, card = st['worktree'], st['card']
    head = st['stages']['pre-pr']['evidence']['head']
    if cid is None: cid = stamp_code_id(st, head)
    stamp = {'schema': 'onion.cycle-stamp/v1', 'card': card, 'path': st['path'],
             'receipt_policy': 'required' if required(st) else 'legacy', 'began_at': st.get('began_at'),
             'pre_pr_head': head, 'code_id': cid,
             # SAC-774: a entrega e a base com que o code_id foi medido. A REGRA 125 só usa essa base se ela for a do PR
             # ou a de integração e não contiver o código (B2 do refutador); senão mede com a do contexto do PR. REGRA 125 =
             # PR de maquinaria traz o carimbo do ciclo com recibos
             'delivery': st.get('delivery') or 'pr', 'target': st.get('target'),
             'base': ((st['stages'].get('pre-pr') or {}).get('evidence') or {}).get('base') or base_ref(st),
             'stages': {s: dict({'done_at': v.get('done_at'), 'receipt': (v.get('evidence') or {}).get('receipt')},
                                **({'phase_receipts': (v.get('evidence') or {})['phase_receipts']}
                                   if 'phase_receipts' in (v.get('evidence') or {}) else {}))
                        for s, v in st['stages'].items()}}
    p = os.path.join(wt, STAMP_DIR, card + '.json'); os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, 'w', encoding='utf-8') as f: json.dump(stamp, f, ensure_ascii=False, indent=1, sort_keys=True); f.write('\n')
    return os.path.join(STAMP_DIR, card + '.json')

def mark_stamp(st, policy):
    """Troca a política do carimbo na worktree do ciclo: `closed` não passa na REGRA 125 (PR de maquinaria traz o carimbo do
    ciclo com recibos). Devolve (caminho, bytes de antes), ou None sem carimbo ali."""
    p = os.path.join(st.get('worktree') or '', STAMP_DIR, st['card'] + '.json')
    if not st.get('worktree') or not os.path.isfile(p): return None
    with open(p, 'rb') as f: old = f.read()
    d = json.loads(old); d['receipt_policy'] = policy
    with open(p, 'w', encoding='utf-8') as f: json.dump(d, f, ensure_ascii=False, indent=1, sort_keys=True); f.write('\n')
    return p, old

def settle(st, policy, body, change):
    """Encerra ou reabre: marca o carimbo, comenta no card e grava. Falhou a marca ou o comentário, nada fica gravado.
    O comentário não se desfaz: se só a gravação do estado falhar, o carimbo volta ao que era e a recusa diz que o card já o tem."""
    was = mark_stamp(st, policy)
    try:
        r = tm(['comment.add', st['card'], '--', body], st['worktree'])
        if r.returncode != 0: raise Refuse(f'o comentário no card falhou: {r.stderr.strip()[:200]} (nada gravado)')
        try: change(); save(st)
        except (OSError, ValueError) as e:
            raise Unmeasured(f'o comentário já está no card, mas o estado não foi gravado em {spath(st["card"])} ({type(e).__name__}: {e}). '
                             'Conserte a pasta e repita o comando, que comenta de novo')
    except BaseException:
        if was:
            with open(was[0], 'wb') as f: f.write(was[1])
        raise
    return was and os.path.join(STAMP_DIR, st['card'] + '.json')

def close_cycle(st, rest):
    """`close <CARD> --reason`: a saída declarada do ciclo que não vai ser cumprido (SAC-1733)."""
    if len(rest) != 2 or rest[0] != '--reason': raise Unmeasured('uso: engineer-cycle.sh close <CARD> --reason "<motivo>"')
    reason = ' '.join(rest[1].split()); reason.encode('utf-8')
    if sum(any(c.isalpha() for c in w) for w in reason.split()) < 3 or sum(c.isalpha() for c in reason) < 10:
        raise Unmeasured('o motivo pede ao menos três palavras e dez letras: diga por que as etapas não vão ser cumpridas')
    card, owed = st['card'], due(st)
    if ended(st): raise Refuse(ended_text(st))
    if not owed: raise Refuse(f'{card} já fechou o ciclo com todas as etapas: não há o que encerrar')
    miss = [s for s in stages(st) if s not in st['stages']]
    # o começo é o dos comentários do condutor (OWN): o motivo é texto livre e nunca vira veredito de etapa
    rel = settle(st, 'closed', f'🔁 **Ciclo /engineer:cycle** — CICLO ENCERRADO SEM AS ETAPAS: faltaram {", ".join(miss)} · motivo: '
                 f'{reason} ({now()})', lambda: st.update(closed_early={'at': now(), 'stage': owed, 'reason': reason}))
    declare(st, 'clear')
    print(f'{card}: ciclo {ENDED}: faltaram {", ".join(miss)}. O Done à mão já passa'
          + (f'; o carimbo {rel} deixou de valer: com o PR aberto, commite-o' if rel else ''))
    if not rel and 'pre-pr' in st['stages']:
        why = 'não tem o carimbo' if os.path.isdir(st.get('worktree') or '') else 'sumiu'
        print(f'{card}: ATENÇÃO: nenhum carimbo foi marcado, porque a worktree do ciclo ({st.get("worktree")}) {why}. O CI não verá o '
              'encerramento: se o carimbo está num PR aberto, ele segue valendo lá; só o lint-pr desta máquina recusa')
    return 0

def reopen(st):
    """O begin de um ciclo encerrado: volta à etapa em que parou, e o encerramento fica no histórico do estado."""
    was = ended(st)
    settle(st, 'required' if required(st) else 'legacy', f'🔁 **Ciclo /engineer:cycle** — ciclo reaberto em `{was["stage"]}`, depois de {ENDED} '
           f'em {was["at"]} ({now()})', lambda: st.update(closed_before=(st.get('closed_before') or []) + [st.pop('closed_early')]))
    print(f'{st["card"]}: ciclo reaberto')

def closed_here(repo, card, began):
    """O estado local diz que o ciclo deste carimbo foi encerrado sem as etapas? No CI não há estado: ali vale a marca no carimbo."""
    try:
        with open(os.path.join(state_dir(repo), card + '.json'), encoding='utf-8') as f: st = json.load(f)
        return bool(ended(st)) and st.get('began_at') == began
    except (Unmeasured, OSError, ValueError, AttributeError): return False

def judge_stamp(repo, rel, br, base_ref, hd='HEAD'):
    """Os problemas de um carimbo e COMO o código foi medido: (lista vazia = vale, «delta»|«code_id …»). Mede o que o CI
    tem: o arquivo no HEAD e o código do HEAD."""
    card = os.path.basename(rel)[:-5]
    try: d = json.load(open(os.path.join(repo, rel), encoding='utf-8'))
    except (OSError, ValueError) as e: return [f'{rel} ilegível: {e}'], None
    if not isinstance(d, dict) or d.get('card') != card: return [f'{rel}: o card do carimbo não é o do nome do arquivo'], None
    if d.get('receipt_policy') == 'closed' or closed_here(repo, card, d.get('began_at')):
        return [f'{rel}: ciclo {ENDED}: não vale como ciclo completo (para retomar, «engineer-cycle.sh begin {card}»)'], None
    # a base gravada no carimbo (SAC-774) mede o code_id só se for a do contexto do PR (origin/<GITHUB_BASE_REF>, que
    # chega em base_ref) ou origin/<branch de integração>, se a ref existe neste clone e se NÃO contém o pre_pr_head nem o
    # HEAD. Antes valia qualquer origin/<x>: origin/<a branch do próprio PR> dava a base que já contém o código, o diff
    # vazio, e o carimbo forjado com o code_id do vazio passava (B2 do refutador do SAC-774). «HEAD» ou sha cru também
    # nunca valem (achado 4 do revisor)
    sb, note = d.get('base'), None
    pre0 = d.get('pre_pr_head') if isinstance(d.get('pre_pr_head'), str) and re.fullmatch(r'[0-9a-f]{40}', d.get('pre_pr_head') or '') else None
    if isinstance(sb, str) and sb != base_ref:
        ib = integration(repo)
        if sb not in (base_ref, 'origin/' + ib if ib else None):
            note = f'{rel}: a base do carimbo {sb} não é a do PR ({base_ref}) nem a de integração: não vale, medi com {base_ref}'
        elif any(git(['merge-base', '--is-ancestor', c, 'refs/remotes/' + sb], repo).returncode == 0 for c in (pre0, hd) if c):
            note = f'{rel}: a base do carimbo {sb} já contém o código do PR (o pre_pr_head ou o HEAD): não vale, medi com {base_ref}'
        else: base_ref = sb
    # o code_id do diff VAZIO não mede código nenhum: o PR de maquinaria nunca o tem (B2 do refutador do SAC-774)
    if d.get('code_id') == EMPTY_CODE_ID:
        return [f'{rel}: o code_id do carimbo é o hash do diff vazio: o carimbo não mede código nenhum'] + ([note] if note else []), None
    if d.get('path') != 'full':
        return [f'{rel}: caminho {d.get("path")!r}, e o diff toca maquinaria: o caminho leve não vale (begin {card} --full)'], None
    pol = d.get('receipt_policy'); sts = d.get('stages') if isinstance(d.get('stages'), dict) else {}
    if pol == 'legacy' and not (ts(d.get('began_at')) and ts(d.get('began_at')) < ts(LEGACY_CUTOFF)):
        return [f'{rel}: ciclo legado começado em {d.get("began_at")}, depois do corte {LEGACY_CUTOFF}: o card novo exige recibo'], None
    seq = (FULL if pol == 'required' else FULL_LEGACY); seq = seq[:seq.index('pre-pr') + 1]
    out = [f'{rel}: etapa {s} não aceita' for s in seq if not isinstance(sts.get(s), dict) or not sts[s].get('done_at')]
    if pol == 'required':
        out += [f'{rel}: etapa {s} sem recibo do comando' for s in seq if s in RECEIPT_STAGES and isinstance(sts.get(s), dict)
                and not (isinstance(sts[s].get('receipt'), dict) and sts[s]['receipt'].get('at'))]
        w = sts.get('work') if isinstance(sts.get('work'), dict) else {}
        if w.get('done_at') and not (isinstance(w.get('phase_receipts'), list) and w['phase_receipts']
                                     and all(isinstance(x, dict) and x.get('at') for x in w['phase_receipts'])):
            out.append(f'{rel}: etapa work sem o recibo de cada fase (phase_receipts)')
    elif pol != 'legacy': out.append(f'{rel}: receipt_policy {pol!r} desconhecida')
    # O CÓDIGO DEPOIS DO PRE-PR. Com o HEAD do pre-pr no repo e ancestral do HEAD (o PR só ganhou commits), decide o
    # DELTA pre_pr_head..HEAD: só carimbo ou junção limpa (descend_delta, a mesma régua do condutor). O code_id (o +/- com -U0) não vê
    # linha MOVIDA (mover «Bash(rm:*)» de deny para allow, ou o check_auth para depois do rm -rf, mantém o hash): achado
    # 1 da 2ª passada. O code_id só decide quando o pre_pr_head NÃO é ancestral (cabeça rebaseada pelo pr-finalize) ou
    # não está no repo (o force-push depois do rebase o deixa inalcançável; o CI usa fetch-depth 0), e o OK declara qual medida valeu.
    pre = d.get('pre_pr_head') if isinstance(d.get('pre_pr_head'), str) else ''
    have = bool(re.fullmatch(r'[0-9a-f]{40}', pre)) and git(['cat-file', '-e', pre + '^{commit}'], repo).returncode == 0
    if have and git(['merge-base', '--is-ancestor', pre, hd], repo).returncode == 0:
        _, why = descend_delta(card, pre, hd, repo, br, os.environ.get('GITHUB_BASE_REF') or None)
        # o code_id também vale no modo delta (3ª passada, achado 1): sem isto, trocar só o pre_pr_head do carimbo pelo
        # sha de um commit com código posterior ao pre-pr passava, e o code_id era campo morto
        if code_id(repo, pre, br, base_ref) != d.get('code_id'):
            out.append(f'{rel}: o code_id do carimbo não é o do HEAD do pre-pr ({pre[:12]}): carimbo editado à mão ou de outro código')
        if why:
            out.append(f'{rel}: depois do pre-pr ({pre[:12]}) {why}: «engineer-cycle.sh rewind {card} pre-pr», o pre-pr de novo e '
                       'commite o carimbo novo')
        if out and note: out.append(note)
        return out, 'delta'
    how = 'code_id: ' + ('cabeça rebaseada' if have else 'o HEAD do pre-pr não está neste clone')
    now_id = code_id(repo, hd, br, base_ref)
    if not d.get('code_id') or now_id is None: out.append(f'{rel}: não medi a identidade do código (sem onion-regen-lib.sh ou sem base)')
    elif d['code_id'] != now_id:
        out.append(f'{rel}: o código mudou depois do pre-pr (carimbo {d["code_id"][:12]}, HEAD {now_id[:12]}): '
                   f'«engineer-cycle.sh rewind {card} pre-pr», o pre-pr de novo e commite o carimbo novo')
    if out and note: out.append(note)
    return out, how

def pr_head(repo):
    """A cabeça do PR. O checkout padrão do Actions (o do molde do adotante) é o merge-ref: HEAD é o merge da base com a
    cabeça, e o delta desde o pre-pr incluiria o que a base andou. Ali GITHUB_SHA é o próprio merge, e a cabeça é o 2º pai.
    No core o checkout é o da cabeça (GITHUB_SHA é outro commit): nada muda."""
    sha = git(['rev-parse', 'HEAD'], repo).stdout.strip()
    if sha and sha == os.environ.get('GITHUB_SHA') and re.fullmatch(r'refs/pull/\d+/merge', os.environ.get('GITHUB_REF', '')):
        p2 = git(['rev-parse', '--verify', '--quiet', 'HEAD^2'], repo)
        if p2.returncode == 0: return p2.stdout.strip()
    return 'HEAD'

def event_body():
    """O corpo do PR pelo arquivo de evento do Actions (GITHUB_EVENT_PATH), ou None se não deu para ler. Vem como DADO de um
    arquivo, nunca interpolado no workflow."""
    try:
        with open(os.environ['GITHUB_EVENT_PATH'], encoding='utf-8') as f: return json.load(f)['pull_request'].get('body') or ''
    except (KeyError, OSError, ValueError, TypeError, AttributeError): return None

def lint_pr(argv):
    """O juiz da REGRA 125. rc 0 vale (ou não se aplica), rc 1 viola (linhas «HARD|SOFT\\t<caminho>\\t<motivo>»), rc 2|3 não
    julgou (2: uso errado ou exceção da casa, 3: não leu o repo ou a branch).
    Fail-closed: branch que não se lê (HEAD destacado sem GITHUB_HEAD_REF, git falhando) é rc 3, que a REGRA 125 mostra
    como SOFT [ciclo/NAO-JULGOU], nunca rc 0 «fora de escopo» (achado 6 do refutador). Só main/master ficam fora.
    --event-body (SAC-592): o corpo do PR entra na classificação, e o `Trivial: <motivo>` dele rebaixa. Fora da fonte
    (adotante, hub e standalone) ele é passado, porque lá a regra é aviso; no core ele afrouxaria um HARD por uma linha de texto."""
    if '--repo' in argv and (argv.index('--repo') + 1 >= len(argv) or not argv[argv.index('--repo') + 1]
                             or argv[argv.index('--repo') + 1].startswith('-')):
        raise Unmeasured('lint-pr --repo exige o diretório do repositório')
    repo = argv[argv.index('--repo') + 1] if '--repo' in argv else git(['rev-parse', '--show-toplevel'], os.getcwd()).stdout.strip()
    if not repo or git(['rev-parse', '--git-dir'], repo).returncode != 0:
        print(f'não é repositório git: {repo or "?"}', file=sys.stderr); return 3
    # a base do PR: CYCLE_BASE (override) → origin/<GITHUB_BASE_REF> (o destino do PR no CI, SAC-774) → origin/main
    gbr = os.environ.get('GITHUB_BASE_REF', '')
    base_ref = os.environ.get('CYCLE_BASE') or ('origin/' + gbr if re.fullmatch(r'\w[\w./-]*', gbr) and '..' not in gbr else 'origin/main')
    br = os.environ.get('GITHUB_HEAD_REF') or git(['rev-parse', '--abbrev-ref', 'HEAD'], repo).stdout.strip()
    if br in ('main', 'master'): print(f'fora de escopo: branch {br}'); return 0
    if br in ('HEAD', ''): print('não li a branch (HEAD destacado sem GITHUB_HEAD_REF, ou o git falhou)', file=sys.stderr); return 3
    hd = pr_head(repo)
    mb = git(['merge-base', base_ref, hd], repo)
    if mb.returncode != 0: mb = git(['merge-base', 'main', hd], repo)
    if mb.returncode != 0: print(f'sem merge-base com {base_ref} nem main', file=sys.stderr); return 3
    base = mb.stdout.strip()
    dr = changed(repo, base, hd)
    if dr.returncode != 0: print(f'não medi o diff contra {base[:12]}: {dr.stderr.strip()[:200]}', file=sys.stderr); return 3
    files = [x for x in dr.stdout.splitlines() if x]
    if not files: print('sem diff'); return 0
    cls = os.environ.get('CYCLE_CLASSIFY') or os.path.join(HERE, 'cycle-classify.sh')
    body, extra = event_body() if '--event-body' in argv else None, []
    with tempfile.NamedTemporaryFile('w', encoding='utf-8', errors='replace', suffix='.md') as bf:
        if body: bf.write(body); bf.flush(); extra = ['--body-file', bf.name]
        r = subprocess.run(['bash', cls, 'classify', '--branch', br, *extra], input='\n'.join(files) + '\n', capture_output=True, text=True, cwd=repo)
    klass = r.stdout.split('\t')[0].strip()
    if r.returncode != 0 or not klass: print(f'o cycle-classify não mediu: {r.stderr.strip()[:200]}', file=sys.stderr); return 3
    if klass != 'important': print(f'{klass}: o caminho leve não exige carimbo'); return 0
    stamps = [x for x in files if x.startswith(STAMP_DIR + '/') and x.endswith('.json') and CARD_RE.match(x[len(STAMP_DIR) + 1:-5]) and os.path.isfile(os.path.join(repo, x))]
    probs = []
    for rel in stamps:
        pr, how = judge_stamp(repo, rel, br, base_ref, hd)
        if not pr: print(f'OK: {rel} (código medido por {how})'); return 0
        probs += pr
    if not stamps:
        probs = [f'o PR toca maquinaria e não traz carimbo do ciclo ({STAMP_DIR}/<CARD>.json): conduza o card pelo '
                 f'/engineer:cycle (engineer-cycle.sh begin <CARD>) até o pre-pr e commite o carimbo que ele escreve']
    # transição declarada, com prazo: o PR cujo 1º commit tem data de COMMIT anterior ao corte é legado e avisa (SOFT)
    # até LEGACY_SOFT_UNTIL; depois dela, HARD. As DUAS datas se forjam: a de autor (GIT_AUTHOR_DATE) e a de commit
    # (GIT_COMMITTER_DATE, «rebase --committer-date-is-author-date»); a de commit é a escolhida porque o rebase de rotina a
    # reescreve, não porque ela não se forja. Forjá-la para antes do corte compra o SOFT até LEGACY_SOFT_UNTIL: o teto é
    # o prazo (2ª passada, achado 2). O PR legado rebaseado depois do corte vira HARD: o caminho é conduzir o card
    first = git(['log', '--reverse', '--format=%ct', f'{base}..{hd}'], repo).stdout.split()
    legacy = bool(first) and first[0].isdigit() and int(first[0]) < epoch(LEGACY_CUTOFF)
    sev = 'SOFT' if legacy and epoch(now()) < epoch(LEGACY_SOFT_UNTIL) else 'HARD'
    for p_ in probs: print(f'{sev}\t{STAMP_DIR}\t{p_}' + ('  [legado: PR começado antes do corte da fatia 2]' if sev == 'SOFT' else ''))
    return 1

def measure(st, stage):
    """Devolve a evidência (dict) ou levanta Refuse com o motivo. Nunca escreve."""
    card, wt = st['card'], st['worktree']
    if not wt or not os.path.isdir(wt): raise Unmeasured(gone(st))
    if stage == 'collect':
        d = read_card(card, wt)
        if not (d.get('title') or '').strip(): raise Refuse('o card não tem título')
        return {'title': d['title'][:120], 'state': current_status(d)}
    if stage == 'refine':
        desc = (read_card(card, wt).get('description') or '').splitlines()
        for i, ln in enumerate(desc):
            if AC_HEAD.search(ln):
                n, fence = 0, False
                for l2 in desc[i + 1:]:
                    if FENCE.match(l2): fence = not fence; continue
                    if fence: continue
                    if HEADING.match(l2) or LABEL.match(l2): break
                    if LIST_ITEM.match(l2): n += 1
                if n: return {'criteria_items': n}
        raise Refuse('o corpo do card não tem «Critérios de aceite» seguidos de ao menos um item de lista')
    if stage == 'start':
        root = os.path.join(wt, '.claude', 'sessions'); pat = card_pat(card)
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
    if stage == 'work':
        phases, src = phase_map(st)
        if not phases:
            raise Refuse('a sessão do card não tem o «Phase-Subtask Mapping» (tabela «| fase | título | subtarefa |» no '
                         'context.md, que o /engineer:start e o /product:task montam): sem ele não sei quais fases medir')
        subs = {t.get('identifier'): t for t in ((read_card(card, wt).get('hierarchy') or {}).get('subtasks')) or []}
        open_ = [f'fase {n} ({s}: {"não é subtarefa do card" if s not in subs else "status " + str(current_status(subs[s]))})'
                 for n, s in phases if s not in subs or not is_done(subs[s])]
        if open_: raise Refuse('a subtarefa de cada fase tem de estar Done antes do task-check: ' + '; '.join(open_))
        return {'phases': [f'{n}:{s}' for n, s in phases], 'mapping': src}
    if stage in ('validate-task', 'task-check'):
        hdr, tok, ok = ((re.compile(r'VALIDA[ÇC][ÃA]O', re.I), VT_TOK, 'APROVADA') if stage == 'validate-task'
                        else (re.compile(r'VERIFICA[ÇC][ÃA]O DE IMPLEMENTA', re.I), TC_TOK, 'IMPLEMENTADA'))
        after = prev_done_at(st, stage)
        found, at, seen = verdict(read_card(card, wt).get('comments') or [], after, hdr, tok)
        if found is None and seen is not None:
            excerpt = re.sub(r'\s*\n\s*', ' ⏎ ', (seen.get('body') or '').strip())[:200]
            raise Refuse(f'achei o comentário de {stage} de {seen.get("createdAt")}, mas sem veredito na linha de STATUS: o '
                         f'{ok} tem de estar na linha que contém «STATUS» (ou na seguinte), como no molde do comando '
                         f'(«STATUS …:» e, abaixo, «∟ {ok}»). Lido: «{excerpt}»')
        if found is None: raise Refuse(f'nenhum comentário de {stage} no card depois de {after}')
        if found != [ok]: raise Refuse(f'o veredito do {stage} é {found or "nenhum"}; só {ok}, e sozinho, deixa avançar')
        return {'verdict': ok, 'comment_at': at}
    if stage == 'pre-pr':
        if git(['rev-parse', '--git-dir'], wt).returncode != 0: raise Unmeasured(f'{wt} não é worktree git')
        dirty = [l for l in git(['status', '--porcelain', '--untracked-files=all'], wt).stdout.splitlines()
                 if not re.match(r'^.. (\.claude/(sessions/|[^/]+\.jsonl$)|docs/onion/metrics/[^/]+\.jsonl$)', l)
                 and l[3:] != f'{STAMP_DIR}/{card}.json']   # o carimbo deste card, que o pre-pr anterior escreveu
        if dirty: raise Refuse(f'a worktree tem {len(dirty)} mudança(s) fora de commit: o pre-pr mede o que vai no PR')
        head = git(['rev-parse', 'HEAD'], wt).stdout.strip()
        base = base_ref(st)
        ahead = git(['rev-list', '--count', f'{base}..HEAD'], wt)
        if ahead.returncode != 0:
            raise Unmeasured(f'não medi a distância até {base} (declare a base em CYCLE_BASE ou integration_branch no .onion-version)')
        if int(ahead.stdout.strip() or 0) == 0:
            raise Refuse(f'nenhum commit além de {base}: não há o que levar ao PR' + (
                f' (o HEAD já está em origin/{st["target"]} e o ciclo não tem a base congelada de um pre-pr aceito: '
                f'declare o ponto de fork em CYCLE_BASE)' if push(st) and not st.get('base_sha') else
                f' (o HEAD já está em origin/{st["target"]} e a base congelada {st["base_sha"][:12]} não vale para ele: o card '
                f'foi rebaseado e mudou de código ou ganhou commit desde o pre-pr; declare o ponto de fork em CYCLE_BASE=<o commit '
                f'logo abaixo do 1º do card>)' if push(st) else merged_hint(card, wt, base)))
        ev = {'head': head, 'base': base}
        if push(st) and re.fullmatch(r'[0-9a-f]{40}', base): st['base_sha'], st['base_head'] = base, head   # congelada com o HEAD que a mediu
        if st['path'] == 'trivial':
            cls = os.environ.get('CYCLE_CLASSIFY') or os.path.join(HERE, 'cycle-classify.sh')
            r = subprocess.run(['bash', cls, 'worktree', wt, '--base', base], capture_output=True, text=True)
            f = r.stdout.strip().split('\t')
            if r.returncode != 0 or len(f) < 4: raise Unmeasured(f'o cycle-classify não mediu: {r.stderr.strip()[:200]}')
            if f[3] != 'trivial':
                raise Refuse(f'o caminho leve foi declarado, mas o cycle-classify mede o diff como {f[3]} ({f[-1][:160]}): '
                             f'suba para o caminho completo com «engineer-cycle.sh begin {card} --full»')
            ev['classify'] = f[3]
        # SAC-1635: o selo vencido só aparecia no pr-finalize, depois do lint inteiro. O caminho leve e a entrega por push
        # seguem como eram. Vem antes da projeção porque custa menos de um segundo, e a dela uns 20
        if st['path'] != 'trivial' and not push(st):
            why, unseen = seal(wt)
            if unseen: print(f'pre-pr: NÃO MEDI o selo da revisão ({unseen}); sigo para o gate', file=sys.stderr)
            if why: raise Refuse(f'o selo da revisão isolada não vale para o código de agora, medido antes do gate: {why}')
        # O gate é o lint DO REPO CONDUZIDO, rodado na worktree dele, nunca um script irmão deste: no plugin instalado
        # num adotante ele pode não existir, e aí a casa declara o seu (CYCLE_PREPR_GATE) em vez de o condutor passar.
        house = False   # True: o gate é o lint do repo, que sabe nomear as HARD
        if os.environ.get('CYCLE_PREPR_GATE'):
            gate = shlex.split(os.environ['CYCLE_PREPR_GATE'])
        else:
            # caminho RELATIVO à worktree conduzida (cwd=wt abaixo), nunca ao HERE deste script: por isso o montador do
            # plugin não o conta como irmão a embarcar, e no adotante sem esse lint a etapa sai «NÃO MEDI», declarado
            # no cycle.md e na doutrina
            repo_gate = os.path.join('.claude', 'validation', 'lint-artifacts.sh')
            if not os.path.isfile(os.path.join(wt, repo_gate)):
                raise Unmeasured(f'a worktree não tem {repo_gate}: declare o gate de pre-pr desta casa em CYCLE_PREPR_GATE')
            gate = ['bash', repo_gate]
            house = True
            # KG-vps-623: antes da projeção, que custa mais. Com CYCLE_PREPR_GATE não rodam, como a projeção: a casa declarou o gate dela
            bad, notes = quick_checks(wt, base)
            for n in notes: print(f'pre-pr: {n}. O lint inteiro não julga isto; no core, quem julga é o fechamento do PR', file=sys.stderr)
            if bad: raise Refuse('checagem rápida reprovada, medida antes do lint inteiro:\n  ' + '\n  '.join(bad))
            # KG-vps-580: sem isto a projeção velha só aparecia depois do lint inteiro (40 min em 24/12). Medido, com as
            # onze projeções: 19 s com carga 1,7 e 37 a 47 s com carga 9
            stale, unread = projections(wt)
            if unread: print(f'pre-pr: não medi a projeção gerada ({"; ".join(unread)}); sigo para o lint inteiro', file=sys.stderr)
            if stale:
                raise Refuse(f'projeção gerada velha ({", ".join(stale)}), medida antes do lint inteiro: na worktree {wt}, rode '
                             f'«bash {REGEN}», commite e avance de novo')
        # SAC-782: a marca do gate do pre-pr. Com o PR já aberto, a REGRA 56 aceita o resíduo `pendente` cujo reviewed_head
        # reproduz o código de agora (a prova do pr-finalize); sem ela o pre-pr e o pr-finalize se travavam um ao outro
        # A saída inteira (stdout e stderr) vai para um log ao lado do estado do card, fora do git. Cada execução escreve no seu
        # (<CARD>.pre-pr.log.<pid>, que se acompanha ao vivo) e o troca inteiro no fim: duas ao mesmo tempo não se misturam, e
        # fica o da que terminou por último. A lista de HARD também é de cada execução: não herda nem mistura a de outra
        log = os.path.abspath(os.path.join(state_dir(), card + '.pre-pr.log')); os.makedirs(os.path.dirname(log), exist_ok=True)
        mine = f'{log}.{os.getpid()}'
        with tempfile.TemporaryDirectory(prefix='onion-pre-pr-') as td, open(mine, 'w') as lf:
            hard_f = os.path.join(td, 'hard')
            open(hard_f, 'a').close(); named = {'ONION_LINT_HARD_FILE': hard_f} if house else {}
            g = subprocess.run(gate, stdout=lf, stderr=subprocess.STDOUT, cwd=wt, env={**os.environ, 'ONION_CYCLE_PREPR_GATE': '1', **named})
            hard = read_lines(hard_f)
        tail = ' | '.join(read_lines(mine)[-3:]); os.replace(mine, log)
        if g.returncode != 0:
            more = len(hard) - HARD_CAP
            names = ''.join('\n  ' + l for l in hard[:HARD_CAP]) + (f'\n  … e mais {more} linha(s) HARD além do teto de {HARD_CAP}' if more > 0 else '')
            raise Refuse(f'o gate do pre-pr saiu {g.returncode}: {tail[:300]}{names}\n  log inteiro (o da última rodada que terminou neste card): {log}')
        return ev
    if stage == 'pr' and push(st):
        want = st['stages']['pre-pr']['evidence']['head']; tgt = st['target']
        br = git(['rev-parse', '--abbrev-ref', 'HEAD'], wt).stdout.strip()
        # o begin recusa o destino igual à branch do card (B1); o estado editado à mão ou a branch renomeada depois não passa aqui
        if br == tgt: raise Refuse(f'a branch de destino {tgt} é a do próprio card: o push nela não integra nada')
        head = git(['rev-parse', 'HEAD'], wt).stdout.strip()
        rsha = remote_head(wt, tgt)
        if git(['merge-base', '--is-ancestor', head, rsha], wt).returncode != 0:
            raise Refuse(f'o HEAD {head[:12]} não está em origin/{tgt} ({rsha[:12]}): empurre em fast-forward '
                         f'(git push origin HEAD:{tgt}) e avance de novo')
        # o push mede «contém», não «é exatamente»: os commits de origin/<target> acima do HEAD ficam registrados (limite)
        above = git(['rev-list', '--count', f'{head}..{rsha}'], wt).stdout.strip()
        ev = {'delivery': 'push', 'target': tgt, 'head': want, 'remote_head': rsha, 'remote_above_head': int(above or 0)}
        if head != want:
            delta, why = stamp_delta(st, want, head, wt, br)
            if delta is None:
                raise Refuse(f'o HEAD entregue {head[:12]} não é o HEAD medido no pre-pr ({want[:12]}) e não é só carimbo ({why}): '
                             f'rode «engineer-cycle.sh rewind {card} pre-pr» e o pre-pr de novo')
            ev.update(pushed_head=head, stamp_delta=delta, branch=br)
            if git(['merge-base', '--is-ancestor', want, head], wt).returncode != 0:
                # rebaseado: a base recongela no novo fork, e o rewind seguinte mede o código do card, não o do colega (A1)
                nb = frozen_base(st, wt, head)
                st['base_sha'], st['base_head'] = nb, head; ev['rebased_base'] = nb
        return ev
    if stage == 'done' and push(st):
        pe = st['stages']['pr']['evidence']; tgt = st['target']; got = pe.get('pushed_head') or pe['head']
        rsha = remote_head(wt, tgt)
        if git(['merge-base', '--is-ancestor', got, rsha], wt).returncode != 0:
            raise Refuse(f'o HEAD entregue {got[:12]} não está mais em origin/{tgt} ({rsha[:12]}): a branch de destino foi reescrita')
        after = st['stages']['pr']['done_at']
        found, at, seen = verdict(read_card(card, wt).get('comments') or [], after, DLV_HEAD, DLV_TOK)
        if found is None and seen is not None:
            raise Refuse(f'achei o comentário «ACEITE DA ENTREGA» de {seen.get("createdAt")}, mas sem veredito na linha de STATUS '
                         '(«STATUS: ACEITA» ou «RECUSADA»)')
        if found is None: raise Refuse(f'nenhum comentário «ACEITE DA ENTREGA» no card depois da etapa pr ({after})')
        if found != ['ACEITA']: raise Refuse(f'o veredito do aceite da entrega é {found}; só ACEITA, e sozinho, fecha o ciclo')
        return {'delivery': 'push', 'target': tgt, 'head': got, 'remote_head': rsha, 'verdict': 'ACEITA', 'comment_at': at}
    if stage == 'pr':
        br = git(['rev-parse', '--abbrev-ref', 'HEAD'], wt).stdout.strip()
        r = gh(['pr', 'list', '--head', br, '--state', 'all', '--json', 'number,state,headRefOid,baseRefName,title,body,url'], wt)
        if r.returncode != 0: raise Unmeasured(f'o gh não listou os PRs: {r.stderr.strip()[:200]}')
        prs = [p for p in json.loads(r.stdout or '[]') if p.get('state', 'OPEN') in ('OPEN', 'MERGED')]
        if not prs: raise Refuse(f'nenhum PR aberto (ou mergeado) da branch {br}')
        pat = card_pat(card)
        prs = [p for p in prs if pat.search((p.get('title') or '') + '\n' + (p.get('body') or ''))]
        if not prs: raise Refuse(f'o PR aberto da branch {br} não cita {card} no título nem no corpo')
        p = prs[0]; want = st['stages']['pre-pr']['evidence']['head']; ev = {'pr': p['number'], 'url': p.get('url'), 'head': want}
        if p.get('headRefOid') != want:
            delta, why = stamp_delta(st, want, p.get('headRefOid'), wt, br, p.get('baseRefName') or '')
            if delta is None:
                raise Refuse(f'a cabeça do PR #{p["number"]} ({(p.get("headRefOid") or "")[:12]}) não é o HEAD medido no pre-pr '
                             f'({want[:12]}) e não é só carimbo ({why}): {way_out(st, wt, p.get("headRefOid"))}')
            ev.update(pr_head=p.get('headRefOid'), stamp_delta=delta, branch=br)
        return ev
    if stage == 'done':
        n = st['stages']['pr']['evidence']['pr']
        r = gh(['pr', 'view', str(n), '--json', 'state,mergedAt,headRefOid,baseRefName'], wt)
        if r.returncode != 0: raise Unmeasured(f'o gh não leu o PR #{n}: {r.stderr.strip()[:200]}')
        v = json.loads(r.stdout or '{}')
        if v.get('state') != 'MERGED': raise Refuse(f'o PR #{n} está {v.get("state")}, não MERGED')
        want = st['stages']['pre-pr']['evidence']['head']
        br = st['stages']['pr']['evidence'].get('branch') or git(['rev-parse', '--abbrev-ref', 'HEAD'], wt).stdout.strip()
        why = None if v.get('headRefOid') == want else stamp_delta(st, want, v.get('headRefOid'), wt, br, v.get('baseRefName') or '')[1]
        if why:
            raise Refuse(f'o PR #{n} foi mergeado com a cabeça {(v.get("headRefOid") or "")[:12]}, não com o HEAD medido no '
                         f'pre-pr ({want[:12]}): o que entrou não passou pelo pre-pr (nem, no caminho leve, pelo cycle-classify), e o delta não é só carimbo '
                         f'({why}). Se o que entrou é seu e está certo, {way_out(st, wt, v.get("headRefOid"))}')
        return {'pr': n, 'merged_at': v.get('mergedAt')}
    raise Unmeasured(f'etapa desconhecida: {stage}')

def transition(st, stage, ev):
    smap = STATUS_LIGHT if st['path'] == 'trivial' else STATUS_FULL
    card, wt = st['card'], st['worktree']
    prev = None
    if stage in smap:
        k = smap[stage]; name = os.environ.get('CYCLE_STATUS_' + k) or STATUS_DEFAULT[k]
        prev = current_status(read_card(card, wt))
        if not prev:
            raise Unmeasured('não li o status atual do card (nem state.name, nem status.status): não transiciono sem saber '
                             'para onde voltar se o comentário falhar')
        r = tm(['status.transition', card, name], wt)
        if r.returncode != 0: raise Refuse(f'o task manager recusou o status «{name}»: {r.stderr.strip()[:200]} (etapa NÃO gravada)')
        ev = dict(ev, status=name)
    seq = stages(st); i = seq.index(stage); nxt = seq[i + 1] if i + 1 < len(seq) else None
    body = (f'🔁 **Ciclo /engineer:cycle — etapa `{stage}` aceita** ({i + 1}/{len(seq)}, caminho {st["path"]})\n\n'
            f'- medido: `{json.dumps(ev, ensure_ascii=False)[:400]}`\n'
            f'- próxima: {"`" + nxt + "` → " + cmd_of(nxt, card, st) if nxt else "ciclo fechado"}\n- quando: {now()}')
    r = tm(['comment.add', card, '--', body], wt)
    if r.returncode != 0:
        undo = ''
        if prev and 'status' in ev and prev != ev['status']:
            u = tm(['status.transition', card, prev], wt)
            undo = f'; status devolvido a «{prev}»' if u.returncode == 0 else f'; ATENÇÃO: o status ficou «{ev["status"]}» e não voltou a «{prev}»'
        raise Refuse(f'o comentário no card falhou: {r.stderr.strip()[:200]} (etapa NÃO gravada{undo})')
    return ev

def declare(st, verb):
    """O card do ciclo é o que esta sessão faz agora (SAC-1692): begin e advance declaram, done tira. Falha só avisa."""
    exe = os.environ.get('CYCLE_WORK_NOW') or os.path.join(HERE, '..', 'utils', 'task-manager', 'work_now.py')
    if not os.environ.get('CLAUDE_CODE_SESSION_ID') or not os.path.isfile(exe): return
    try: subprocess.run([sys.executable, '-I', '-B', exe, verb, st['card'], '--wait', '1'] + (['--via', 'cycle'] if verb == 'set' else []),
                        cwd=standing(st['worktree']), stdout=subprocess.DEVNULL, timeout=15)
    except (OSError, subprocess.SubprocessError) as e: print(f'engineer-cycle: não gravei o card desta sessão ({type(e).__name__})', file=sys.stderr)

def lock(card):
    """Trava exclusiva por card: dois advance no mesmo card não transicionam nem comentam em dobro."""
    import fcntl
    os.makedirs(state_dir(), exist_ok=True)
    fh = open(os.path.join(state_dir(), card + '.lock'), 'w')
    try: fcntl.flock(fh, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError: raise Refuse(f'outra execução do condutor está com {card} agora; tente quando ela terminar')
    return fh

def receipt_dir():
    d = os.environ.get('CYCLE_RECEIPT_DIR')
    if d: return d
    base = os.environ.get('XDG_STATE_HOME') or os.path.join(os.path.expanduser('~'), '.local', 'state')
    return os.path.join(base, 'onion', 'cycle', 'receipts')

def receipt_card(r):
    """O card que o recibo CREDITA: o principal (o 1º id dos args, campo `card`). Os outros ids citados (`cards`) não
    creditam: «SAC-1 ver SAC-2» é recibo do SAC-1 (revisor do pré-PR do SAC-708). Recibo sem `card` cai no 1º de `cards`."""
    c = r.get('card')
    if isinstance(c, str) and c: return c
    cards = r.get('cards') if isinstance(r.get('cards'), list) else []
    return cards[0] if cards and isinstance(cards[0], str) else None

def receipts(st, extra=()):
    """Os recibos do card (SAC-708): o hook posttooluse-cycle-receipt.sh os grava, a sessão não escreve lá. Lê a pasta
    do card (o recibo credita só o card PRINCIPAL, que tem de ser o do ciclo) e, no recibo sem card (`/engineer:pre-pr`
    sem args), a `_sem-card`, casada pela worktree do ciclo. LÊ, não exige: exigir o recibo para avançar é a fatia 2 do
    SAC-707. Recibo ilegível, ruim ou fora da forma conta como ausente, e nunca derruba o --status."""
    out, d = {}, receipt_dir()
    if os.path.islink(d) or not os.path.isdir(d): return out
    try: wt = os.path.realpath(st['worktree']) if st.get('worktree') else None   # realpath('') seria o cwd
    except (OSError, ValueError, TypeError): wt = None
    for sub in [st['card'], '_sem-card'] + [x for x in extra if isinstance(x, str) and CARD_RE.match(x) and x != st['card']]:
        p = os.path.join(d, sub)
        if os.path.islink(p) or not os.path.isdir(p): continue
        try: names = sorted(os.listdir(p))
        except OSError: continue
        for fn in names:
            if not fn.endswith('.json'): continue
            fp = os.path.join(p, fn)
            # só o que o hook grava: arquivo regular, sem link (symlink ou hardlink) e 0400 (refutador, item 2)
            try: sb = os.lstat(fp)
            except OSError: continue
            if not stat.S_ISREG(sb.st_mode) or sb.st_nlink != 1 or stat.S_IMODE(sb.st_mode) != 0o400: continue
            try:
                with open(fp, encoding='utf-8') as f: r = json.load(f)
            except (OSError, ValueError, RecursionError): continue   # JSON aninhado demais também é recibo ruim
            if not isinstance(r, dict) or not isinstance(r.get('stage'), str): continue
            rc = receipt_card(r)
            if sub != '_sem-card':
                if rc != sub: continue
            else:
                if rc is not None or not wt or not isinstance(r.get('cwd'), str): continue
                try: cw = os.path.realpath(r['cwd'])
                except (OSError, ValueError): continue   # cwd com NUL: recibo ruim, não queda do --status
                if cw != wt and not cw.startswith(wt + os.sep): continue
            out.setdefault(r['stage'], []).append(r)
    return out

def receipt_marks(st):
    try: extra = [x for _, x in (phase_map(st)[0] or [])] if required(st) and st['path'] != 'trivial' else []
    except (OSError, ValueError, KeyError, TypeError): extra = []
    rc = receipts(st, extra=extra)
    return [(s, 'sim' if rc.get(s) else ('—' if s == 'done' else 'não')) for s in stages(st)]

def card_arg(a):
    if not a or not CARD_RE.match(a): raise Unmeasured(f'card inválido: {a!r} (forma ABC-123 ou id nativo do ClickUp, ex.: 86adfe9eb)')
    return a

def need_state(card):
    st = load(card)
    if st is None: raise Refuse(f'{card} não está em ciclo: comece com «engineer-cycle.sh begin {card}»')
    return st

def _render(node):
    """O texto de uma mensagem do código: a parte literal fica, e cada expressão vira «…» (o valor só existe na hora)."""
    import ast
    if isinstance(node, ast.Constant) and isinstance(node.value, str): return node.value
    if isinstance(node, ast.JoinedStr):
        return ''.join(v.value if isinstance(v, ast.Constant) else '…' for v in node.values)
    if isinstance(node, ast.BinOp) and isinstance(node.op, ast.Add): return _render(node.left) + _render(node.right)
    if isinstance(node, ast.IfExp): return _render(node.body)
    return '…'

def _raises(nodes, ctx=()):
    """As recusas (Refuse) e os «NÃO MEDI» (Unmeasured) levantados em `nodes`, na ordem do código, sem repetição. Cada uma
    leva em `when` as condições dos `if` que a envolvem dentro de `nodes` (ex.: «st['path'] == 'trivial'»), para a página
    não mostrar no caminho completo a recusa que só existe no leve (refutador do PR #1847)."""
    import ast
    out = []
    def walk(n, conds):
        if isinstance(n, ast.If):
            c = ast.unparse(n.test)
            for b in n.body: walk(b, conds + (c,))
            for b in n.orelse: walk(b, conds + ('not (' + c + ')',))
            return
        if isinstance(n, ast.Raise) and isinstance(n.exc, ast.Call) and isinstance(n.exc.func, ast.Name) \
                and n.exc.func.id in ('Refuse', 'Unmeasured') and n.exc.args:
            item = {'kind': 'recusa' if n.exc.func.id == 'Refuse' else 'nao-medi', 'text': _render(n.exc.args[0]), 'when': list(conds)}
            if item not in out: out.append(item)
            return
        for ch in ast.iter_child_nodes(n): walk(ch, conds)
    for n in nodes: walk(n, tuple(ctx))
    return out

def _calls(nodes):
    import ast
    return sorted({c.func.id for n in nodes for c in ast.walk(n) if isinstance(c, ast.Call) and isinstance(c.func, ast.Name)})

def _tm_verbs(nodes, helpers):
    """Os verbos do task manager chamados em `nodes`: o 1º elemento constante de cada tm([...]) e os verbos das funções
    auxiliares chamadas (read_card → item.read), na ordem do código, sem repetição."""
    import ast
    out = []
    for n in nodes:
        for c in ast.walk(n):
            if not (isinstance(c, ast.Call) and isinstance(c.func, ast.Name)): continue
            vs = []
            if c.func.id == 'tm' and c.args and isinstance(c.args[0], ast.List) and c.args[0].elts \
                    and isinstance(c.args[0].elts[0], ast.Constant):
                vs = [c.args[0].elts[0].value]
            elif c.func.id in helpers: vs = helpers[c.func.id]
            for v in vs:
                if v not in out: out.append(v)
    return out

def describe():
    """describe-json (SAC-821): o que o condutor É, como dado, para a projeção docs/onion/cycle-map.html. As réguas, os
    comandos e os status saem das constantes; as recusas (com as condições que as envolvem), os verbos do task manager, a
    isenção de recibo do push, a etapa que escreve o carimbo e o valor da política de recibo saem da AST do próprio código
    (measure, gate, transition, main, required), nunca de prosa copiada. Determinístico: não lê estado, card, rede nem
    relógio. Peça que não se acha na AST sai null, e a página diz «não declarado na fonte»."""
    import ast
    me = os.path.join(HERE, 'engineer-cycle.sh')
    src = open(me, encoding='utf-8').read()
    m = re.search(r"<<'PY'\n(.*?)\nPY\n\)", src, re.S)
    if not m: raise Unmeasured('não achei o bloco python do próprio motor para descrever')
    tree = ast.parse(m.group(1)); fn = {n.name: n for n in tree.body if isinstance(n, ast.FunctionDef)}
    # funções auxiliares que chamam o tm diretamente (read_card → item.read): o verbo delas conta onde são chamadas
    helpers = {}
    for name, f in fn.items():
        if name in ('tm', 'describe', 'measure', 'transition', 'main', 'gate'): continue
        v = _tm_verbs([f], {})
        if v: helpers[name] = v
    def stage_cmp(t):
        if isinstance(t, ast.BoolOp):
            t = next((v for v in t.values if isinstance(v, ast.Compare) and isinstance(v.left, ast.Name) and v.left.id == 'stage'), t)
        if isinstance(t, ast.Compare) and isinstance(t.left, ast.Name) and t.left.id == 'stage':
            c = t.comparators[0]
            if isinstance(c, ast.Constant): return [c.value]
            if isinstance(c, (ast.Tuple, ast.List)): return [e.value for e in c.elts if isinstance(e, ast.Constant)]
        return []
    def has_push(t):
        return isinstance(t, ast.BoolOp) and any(isinstance(v, ast.Call) and getattr(v.func, 'id', '') == 'push' for v in t.values)
    stages_ev = {}
    for node in fn['measure'].body:
        if not isinstance(node, ast.If): continue
        variant = 'push' if has_push(node.test) else 'pr'
        calls = _calls(node.body)
        for s in stage_cmp(node.test):
            stages_ev.setdefault(s, {})[variant] = {
                'refusals': _raises(node.body), 'tm_verbs': _tm_verbs(node.body, helpers),
                'uses_gh': 'gh' in calls, 'uses_git': bool({'git', 'remote_head'} & set(calls))}
    # a transição: o bloco «if stage in smap» (status) e o resto (o comentário); o desfazer do status fica no bloco do comentário
    tr = fn['transition']; st_blk = [n for n in tr.body if isinstance(n, ast.If) and 'smap' in ast.unparse(n.test)]
    rest = [n for n in tr.body if n not in st_blk]
    top_calls = [n for n in rest if not isinstance(n, ast.If)]
    body = next((n.value for n in ast.walk(tr) if isinstance(n, ast.Assign)
                 and any(isinstance(x, ast.Name) and x.id == 'body' for x in n.targets)), None)
    skip = [r for r in _raises(fn['main'].body) if r['text'].startswith('etapa pulada')]
    # o gate junta os motivos em variáveis (why = sem recibo, art = artefato) antes do raise: lê-se a atribuição, com as
    # condições dos `if` que a envolvem (ex.: «required(st) and stage == 'work'»)
    gate_msgs = []
    def gwalk(n, conds):
        if isinstance(n, ast.If):
            c = ast.unparse(n.test)
            for b in n.body: gwalk(b, conds + (c,))
            for b in n.orelse: gwalk(b, conds + ('not (' + c + ')',))
            return
        if isinstance(n, ast.Assign) and any(isinstance(x, ast.Name) and x.id in ('why', 'art') for x in n.targets):
            txt = _render(n.value); item = {'kind': 'recusa', 'text': txt, 'when': list(conds)}
            if txt.strip('… ') and item not in gate_msgs: gate_msgs.append(item)
            return
        for ch in ast.iter_child_nodes(n): gwalk(ch, conds)
    for n in fn['gate'].body: gwalk(n, ())
    # a etapa que o push dispensa de recibo: «not (push(st) and stage == 'X')» no gate
    exempt = sorted({x for n in ast.walk(fn['gate']) if isinstance(n, ast.BoolOp) and has_push(n) for x in stage_cmp(n)})
    # a etapa que escreve o carimbo: «write_stamp(...) if stage == 'X' else None» no main
    written = next((stage_cmp(n.test)[0] for n in ast.walk(fn['main']) if isinstance(n, ast.IfExp) and isinstance(n.body, ast.Call)
                    and getattr(n.body.func, 'id', '') == 'write_stamp' and stage_cmp(n.test)), None)
    # o valor da política que exige recibo: «st.get('receipt_policy') == 'X'» em required()
    pol = next((n.comparators[0].value for n in ast.walk(fn['required']) if isinstance(n, ast.Compare)
                and isinstance(n.comparators[0], ast.Constant) and 'receipt_policy' in ast.unparse(n.left)), None)
    return {
        'schema': 'onion.cycle-describe/v1',
        'paths': {'full': FULL, 'legacy': FULL_LEGACY, 'light': LIGHT},
        'commands': CMD, 'commands_push': CMD_PUSH,
        'status': {'full': STATUS_FULL, 'light': STATUS_LIGHT, 'names': STATUS_DEFAULT, 'env_prefix': 'CYCLE_STATUS_'},
        'receipt_stages': list(RECEIPT_STAGES), 'receipt_exempt_push': exempt, 'receipt_policy_required': pol,
        'stages': stages_ev,
        'gate_refusals': gate_msgs + skip,
        'transition': {'comment_template': _render(body) if body is not None else None,
                       'status_refusals': _raises(st_blk), 'refusals': _raises(rest),
                       'status_verbs': _tm_verbs(st_blk, helpers), 'comment_verbs': _tm_verbs(top_calls, helpers)},
        'stamp': {'dir': STAMP_DIR, 'written_at': written, 'legacy_cutoff': LEGACY_CUTOFF,
                  'legacy_soft_until': LEGACY_SOFT_UNTIL},
    }

def guard_dir():
    """A pasta do estado para o done-guard. Fora de qualquer repo vale a do repo deste script; sem nenhum dos dois não há
    onde um ciclo morar (None). Repo que existe e o git não leu segue «não medido»."""
    for here in (os.getcwd(), HERE):
        try: return state_dir(here)
        except Unmeasured:
            p = os.path.realpath(here)
            while not os.path.lexists(os.path.join(p, '.git')) and p != os.path.dirname(p): p = os.path.dirname(p)
            if os.path.lexists(os.path.join(p, '.git')): raise
    return None

def done_guard(ids):
    """SAC-1733: o Done dado por fora do condutor só passa sem ciclo aberto. `ids` são as formas do mesmo card (SAC-9,
    KG-vps-3); id fora do CARD_RE nunca abriu ciclo."""
    # «?KG-vps-3=<registro>»: id que só TALVEZ seja o mesmo card, porque o registro de entrega dele não se lê. Vem por último
    doubt = dict(i[1:].split('=', 1) for i in ids if i.startswith('?') and '=' in i)
    d = guard_dir()
    for card in [i for i in [*ids, *doubt] if CARD_RE.match(i)] if d else []:
        p = os.path.join(d, card + '.json')
        try:
            os.lstat(p)   # só a ausência é «sem ciclo»: o isfile diria «não» também para pasta sem permissão e link quebrado
        except FileNotFoundError:
            q = d
            while q != os.path.dirname(q) and not (os.path.islink(q) and not os.path.exists(q)): q = os.path.dirname(q)
            if q == os.path.dirname(q): continue
            raise Unmeasured(f'ciclo de {card} não medido: {q} é um link quebrado, e é por ele que se chega ao estado. O card não '
                             f'mudou. Conserte o link e repita')
        except OSError as e: why = type(e).__name__
        else:
            try:
                with open(p, encoding='utf-8') as f: st = json.load(f)
                why = None if isinstance(st, dict) and isinstance(st.get('stages'), dict) and st.get('path') in ('full', 'trivial') else 'fora da forma'
                end = None if why else ended(st)
                if end is not None and not (isinstance(end, dict) and all(isinstance(end.get(k), str) for k in ('at', 'stage', 'reason'))): why = 'fora da forma'
            except (OSError, ValueError, RecursionError) as e: why = type(e).__name__
        if why:
            raise Unmeasured(f'ciclo de {card} não medido: o estado em {p} não se lê ({why}), e não sei se ele fechou. O card não '
                             f'mudou. Conserte o arquivo; se ele se perdeu, tire-o dali e refaça o ciclo com «engineer-cycle.sh begin {card}»')
        owed = None if ended(st) else due(st)
        if owed and card in doubt:
            raise Unmeasured(f'não medido: o registro de entrega {doubt[card]} está cortado, e não sei se {card}, que tem o ciclo aberto, é '
                             f'o mesmo card que {ids[0]}. O card não mudou. Conserte o registro (o campo remote diz o id no provider)')
        if owed:
            raise Refuse(f'{card} tem o ciclo da casa aberto (devida: {owed} → {cmd_of(owed, card, st)}); Done só pelo '
                         f'engineer-cycle.sh advance {card} done' + ('' if card == ids[0] else f' ({ids[0]} é o mesmo card)')
                         + f'. Se as etapas não vão ser cumpridas: engineer-cycle.sh close {card} --reason "<motivo>"')
    return 0

def main(argv):
    if not argv: raise Unmeasured('uso: engineer-cycle.sh begin|next|check|advance|rewind|close|done-guard <CARD> … | --status [--tsv] | describe-json')
    op = argv[0]
    if op == 'describe-json':
        print(json.dumps(describe(), ensure_ascii=False, indent=1, sort_keys=True)); return 0
    if op == '--status':
        d = state_dir(); rows = []
        if os.path.isdir(d):
            for fn in sorted(os.listdir(d)):
                if not fn.endswith('.json'): continue
                try: st = json.load(open(os.path.join(d, fn), encoding='utf-8'))
                except ValueError: rows.append((fn[:-5], '?', 'ILEGÍVEL', '', '', '', '', '', '')); continue
                seq = stages(st); dn = [s for s in seq if s in st['stages']]; du = ENDED if ended(st) else due(st)
                rec = ','.join(f'{s}={m}' for s, m in receipt_marks(st))
                rows.append((st['card'], st['path'], du or 'FECHADO', f'{len(dn)}/{len(seq)}', st.get('updated_at', ''), st.get('worktree', ''), rec,
                             'required' if required(st) else 'legacy', f'push:{st.get("target")}' if push(st) else 'pr'))
        if '--tsv' in argv:
            for r in rows: print('\t'.join(r[:8]))   # a forma TSV de 8 colunas não muda (consumidores leem por posição)
            return 0
        print(f'## Cards em ciclo ({len(rows)}) · estado em {d} · recibos em {receipt_dir()}')
        if not rows: print('- nenhum card em ciclo')
        for c, p, du, prog, up, wt, rec, pol, dlv in rows:
            print(f'- **{c}** · caminho {p} · entrega {dlv.replace("push:", "push em ")} · {prog} · devida: `{du}`' + (' → ' + cmd_of(du, c, {'delivery': 'push', 'target': dlv[5:]} if dlv.startswith('push:') else None) if du in CMD else '') + f' · {up} · {wt}'
                  + (' · sem exigência de recibo (legado)' if pol == 'legacy' else ''))
            if rec: print('  - recibo: ' + ' · '.join(x.replace('=', ': ') for x in rec.split(',')))
        return 0
    if op == 'lint-pr': return lint_pr(argv[1:])
    if op == 'done-guard':
        if len(argv) < 2: raise Unmeasured('uso: engineer-cycle.sh done-guard <CARD> [<outro id do mesmo card>…]')
        return done_guard(argv[1:])
    if op not in ('begin', 'next', 'check', 'advance', 'rewind', 'close'): raise Unmeasured(f'operação desconhecida: {op}')
    card = card_arg(argv[1] if len(argv) > 1 else '')
    rest = argv[2:]
    _lk = lock(card) if op in ('begin', 'advance', 'rewind', 'close') else None
    if op == 'begin':
        opts, i = {}, 0
        while i < len(rest):
            if rest[i] in ('--trivial', '--worktree', '--delivery', '--target') and i + 1 < len(rest): opts[rest[i]] = rest[i + 1]; i += 2
            elif rest[i] == '--full': opts['--full'] = True; i += 1
            else: raise Unmeasured(f'opção desconhecida: {rest[i]}')
        if '--trivial' in opts and not opts['--trivial'].strip(): raise Unmeasured('--trivial exige o motivo')
        # a entrega (SAC-774): pr (padrão) ou push direto na branch de destino, que então é obrigatória
        dlv = opts.get('--delivery')
        if dlv not in (None, 'pr', 'push'): raise Unmeasured(f'--delivery {dlv!r}: use pr ou push')
        if (dlv == 'push') != ('--target' in opts):
            raise Unmeasured('--delivery push exige --target <branch>, e --target só vale com --delivery push')
        tgt = opts.get('--target')
        # o nome da branch no origin, sem prefixo: «origin/staging» virava refs/heads/origin/staging (A4 do refutador)
        if tgt is not None and tgt.startswith(('origin/', 'refs/', 'remotes/')):
            raise Unmeasured(f'--target {tgt!r}: dê o nome da branch no origin, sem prefixo (staging, não origin/staging)')
        if tgt is not None and (not re.fullmatch(r'[\w][\w./-]*', tgt) or '..' in tgt or tgt.endswith(('/', '.lock'))
                                or git(['check-ref-format', '--branch', tgt], os.getcwd()).returncode != 0):
            raise Unmeasured(f'--target {tgt!r} não é nome de branch')
        st = load(card)
        # a worktree segue a regra da entrega: troca antes do pre-pr, recusa depois (KG-72). Mede antes, grava depois de
        # julgado o --target: o destino inválido não deixa a worktree trocada (achado 1 do refutador do KG-72)
        rb = rebind_check(st, opts['--worktree']) if st and '--worktree' in opts else None
        # a retomada com a mesma entrega não re-julga o destino: depois do push ele já contém o HEAD (revisor do pre-pr, 3)
        if tgt is not None and not (st and (st.get('delivery'), st.get('target')) == (dlv, tgt)):
            check_target(rb or (st or {}).get('worktree') or os.path.abspath(opts.get('--worktree') or (
                git(['rev-parse', '--show-toplevel'], os.getcwd()).stdout.strip() or os.getcwd())), tgt)
        swap = bool(st and dlv and (st.get('delivery') or 'pr', st.get('target')) != (dlv, tgt))
        if swap and 'pre-pr' in st['stages']:
            raise Unmeasured(f'{card} já passou do pre-pr com entrega {st.get("delivery") or "pr"}: a entrega não muda depois dele '
                             f'(«engineer-cycle.sh rewind {card} pre-pr» antes)')
        if rb: rebind_commit(st, rb)
        if st and ended(st): reopen(st)   # depois de toda recusa: o begin que recusa não reabre
        if swap:
            # a base congelada é do destino antigo: trocar o destino depois de um rewind a deixava defasada (A5 do refutador)
            st.update(delivery=dlv, target=tgt); st.pop('base_sha', None); st.pop('base_head', None); save(st)
            print(f'{card}: entrega agora {dlv}' + (f' em {tgt}' if tgt else '')); return 0
        if st:
            if opts.get('--full') and st['path'] == 'trivial':
                keep = {k: v for k, v in st['stages'].items() if k == 'collect'}
                st.update(path='full', trivial_reason=None, stages=keep); save(st)
                print(f'{card}: subiu para o caminho completo; devida: {due(st)} → {cmd_of(due(st), card, st)}'); return 0
            du = due(st)
            if du: declare(st, 'set')
            print(f'{card}: retomado ({st["path"]}); devida: {du or "FECHADO"}' + (f' → {cmd_of(du, card, st)}' if du else '')); return 0
        wt = os.path.abspath(opts.get('--worktree') or (git(['rev-parse', '--show-toplevel'], os.getcwd()).stdout.strip() or os.getcwd()))
        st = {'card': card, 'path': 'trivial' if '--trivial' in opts else 'full', 'trivial_reason': opts.get('--trivial'),
              'worktree': wt, 'began_at': now(), 'receipt_policy': 'required', 'delivery': dlv or 'pr', 'target': tgt, 'stages': {}}
        ev = measure(st, 'collect'); ev = transition(st, 'collect', ev)
        st['stages']['collect'] = {'done_at': now(), 'evidence': ev}; save(st); declare(st, 'set')
        print(f'{card}: ciclo aberto ({st["path"]}' + (f': {st["trivial_reason"]}' if st['trivial_reason'] else '') +
              (f'; entrega por push em {tgt}' if dlv == 'push' else '') +
              f'); collect aceita; devida: {due(st)} → {cmd_of(due(st), card, st)}'); return 0
    st = need_state(card)
    if op == 'close': return close_cycle(st, rest)
    if ended(st):
        if op == 'next': print(f'{ENDED}\t«engineer-cycle.sh begin {card}» reabre'); return 0
        raise Refuse(ended_text(st))
    if op == 'next':
        du = due(st); print(f'{du or "FECHADO"}\t{cmd_of(du, card, st) if du else ""}'); return 0
    if op == 'rewind':
        stage = rest[0] if rest else ''
        if stage not in stages(st): raise Unmeasured(f'etapa fora do caminho {st["path"]}: {stage!r}')
        seq = stages(st)
        gone = [s for s in seq[seq.index(stage):] if s in st['stages']]
        r = tm(['comment.add', card, '--', f'↩️ **Ciclo /engineer:cycle — rewind para `{stage}`**: etapas desfeitas: '
                f'{", ".join(gone) or "nenhuma"}. O status no task manager não muda. ({now()})'], st['worktree'])
        if r.returncode != 0: raise Refuse(f'o comentário do rewind falhou: {r.stderr.strip()[:200]} (nada desfeito)')
        for s in gone: st['stages'].pop(s, None)
        save(st); print(f'{card}: voltou para {stage} → {cmd_of(stage, card, st)}'); return 0
    du = due(st); stage = rest[0] if rest else du
    if stage not in stages(st): raise Unmeasured(f'etapa fora do caminho {st["path"]}: {stage!r} (etapas: {", ".join(stages(st))})')
    if op == 'check':
        ev = gate(st, stage); print(f'{card} {stage}: OK {json.dumps(ev, ensure_ascii=False)}'); return 0
    if stage in st['stages']:
        print(f'{card} {stage}: já aceita em {st["stages"][stage]["done_at"]}')
        # o pre-pr aceito sem o carimbo (escrita que falhou, arquivo apagado) o reescreve: sem isto o «já aceita» deixava
        # a etapa gravada e o PR sem carimbo, e só o rewind saía (pre-pr do SAC-709, C1)
        if stage == 'pre-pr' and not os.path.isfile(os.path.join(st['worktree'], STAMP_DIR, card + '.json')):
            print(f'{card}: carimbo do ciclo ausente, reescrito em {write_stamp(st)}')
        return 0
    if stage != du:
        raise Refuse(f'etapa pulada: {card} está em `{du}`, não em `{stage}`. Rode primeiro {cmd_of(du, card, st)} '
                     f'e depois «engineer-cycle.sh advance {card} {du}»')
    ev = gate(st, stage)
    # o code_id se mede ANTES da transição: sem ele o pre-pr recusa (NÃO MEDI) sem comentar no card (C2)
    cid = stamp_code_id(st, ev['head']) if stage == 'pre-pr' else None
    ev = transition(st, stage, ev)
    st['stages'][stage] = {'done_at': now(), 'evidence': ev}
    # o carimbo ANTES do save: se a escrita falha, a etapa não fica gravada e o advance seguinte a refaz (C1)
    rel = write_stamp(st, cid) if stage == 'pre-pr' else None
    save(st); declare(st, 'clear' if stage == 'done' else 'set')
    nx = due(st); print(f'{card} {stage}: ACEITA; devida: {nx or "FECHADO"}' + (f' → {cmd_of(nx, card, st)}' if nx else ''))
    if rel and push(st):
        # no push não há PR: nem pr-finalize nem a REGRA 125 entram (A3 do refutador)
        print(f'{card}: carimbo do ciclo escrito em {rel}; commite-o antes do push em {st["target"]} (a etapa pr o tolera '
              f'como só carimbo; na entrega por push ele é registro, nenhum juiz o lê)')
    elif rel:
        print(f'{card}: carimbo do ciclo escrito em {rel}; commite-o antes do pr-finalize (o pr o tolera como carimbo; a '
              f'REGRA 125 o cobra no PR de maquinaria)')
    return 0

try:
    sys.exit(main(sys.argv[1:]))
except Refuse as e:
    print(f'RECUSADO: {e}', file=sys.stderr); sys.exit(1)
except Unmeasured as e:
    print(f'NÃO MEDI: {e}', file=sys.stderr); sys.exit(2)
except Exception as e:  # JSON ruim do gh, estado corrompido, worktree que sumiu: a casa falhou, o card não
    print(f'NÃO MEDI: {type(e).__name__}: {e}', file=sys.stderr); sys.exit(2)
PY
)"
exec python3 -c "${PYSRC}" "$@"
