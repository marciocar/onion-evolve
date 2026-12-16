#!/usr/bin/env bash
# ===========================================================================
# diary-beat.sh — o ESCRITOR do diário de hora em hora (SAC-1261, fatia 1, 2026-12-14).
#
# Pedido do maestro em 14/12, verbatim: «quero manter um diario atualizado de hora em hora para usar de treinamento
# depois». O /meta:diary à mão parou (143 entradas, a última de 12/11, zero em dezembro); a batida da batuta já MEDE o
# estado a cada 20-30 min. Este script grava o que a batida mediu, sem memória da sessão e sem prosa do agente.
#
# ── O QUE GRAVA ───────────────────────────────────────────────────────────────────────────────────
#   Um nó `evidence` (plane DEV, status confirmed) por HORA UTC, e só quando o estado medido mudou, no grafo do mês
#   `diary-AAAA-MM.kg.yaml` (um grafo por mês, contrato KG v4 vendorizado). Cada nó apoia (SUPPORTS) a pergunta-âncora
#   do mês, Q_DIARY_AAAA_MM, que nasce com o grafo. Forma do evento: D_KG_EVENT_PROFILE_1030, SELADA em 2026-10-30
#   («A hoje, B no gatilho»): `x_event` com os nomes do núcleo do CloudEvents 1.0 (specversion, id, source, type, time,
#   subject). Este diário dispara o gatilho do B (50 nós com x_event, PREREG-AXB.md do kg-ssot); o B só acrescenta o
#   alerta, sem mudar a forma. Restrições do perfil (kg-ssot, 2026-12-14): `source` é URN, nunca caminho
#   (urn:onion:baton:hourly); `time` vai entre aspas no YAML (senão vira timestamp); nada de `data` nem `data_base64`
#   no nó (a carga medida mora em `x_diary`, fora do x_event); extensão do CloudEvents só minúscula alfanumérica até
#   20 caracteres. O gate do perfil abaixo confere as quatro antes de gravar.
#   O resultado vai em CAMPO (`x_diary`): sha de origin/main, PRs mergeados (só o número), nós de decisão novos, PRs
#   abertos por classe de CI, sessões por classe, candidatas a selo, perguntas vivas, carga, sha do estado do pulso e se
#   as sessões foram medidas. Nada de conteúdo (título de commit, nome ou id de sessão, caminho): o opt-in de conteúdo é
#   o padrão do OpenTelemetry GenAI, e o rótulo confiável para treino é o resultado MEDIDO, nunca o narrado.
#
# ── DE ONDE MEDE ──────────────────────────────────────────────────────────────────────────────────
#   (1) o TSV do pulso (`baton-pulse.sh --tsv`, cabeçalho fixo SNAPSHOT_HEADER, última linha `sha`), passado em
#       --pulse-tsv; o `baton-pulse.sh --diary` o grava num temporário e chama este script (sem 2ª rodada do pulso);
#   (2) o git do repo: a ref LOCAL refs/remotes/origin/main (sem fetch: quem busca é a sessão; dito na provenance), e,
#       desde o main_sha da entrada anterior, os PRs mergeados ((#N) e «Merge pull request #N» no assunto, só o número)
#       e os nós `node_type: decision` novos nos .kg.yaml.
#
# ── QUANDO NÃO GRAVA (rc 0, dito numa linha) ───────────────────────────────────────────────────────
#   · a hora já tem entrada (o x_event.id da hora existe no grafo do mês): no máximo 1 por hora;
#   · a impressão digital do estado medido é igual à da última entrada (deste mês ou do anterior): sem mudança.
#
# ── ANTES DE GRAVAR (falha fechada) ───────────────────────────────────────────────────────────────
#   O grafo candidato vai a um temporário na MESMA pasta e passa por: (a) a varredura de vazamento das portas
#   (door-leak-scan.sh, REGRA 106 (Superfície que viaja passa pela varredura de vazamento da publicação)), famílias
#   sub, word e home com o members.yaml do repo; sem o registro, só `home`, e o nó diz `leak_scan: home-only`;
#   (b) o kg-contract-check.sh (contrato e REGRA 99, caminho de máquina); (c) o kg-radar.sh --integrity --schema.
#   Qualquer um ≠ 0: o grafo do mês NÃO é trocado, rc 1, o motivo sai (sem o termo achado). Ok: rename atômico, 0600.
#
# ── PASTA ─────────────────────────────────────────────────────────────────────────────────────────
#   Fora do repo: ${ONION_DIARY_DIR:-${XDG_STATE_HOME:-~/.local/state}/onion/diary}/<instância>/ — não suja a main a
#   cada hora nem viaja nas portas. A instância vem do `instance:` do .claude/.onion-version, senão do nome da pasta.
#   O export de treino é a fatia 2: projeção por adapter, nunca formato fixo aqui.
#
# Uso:  diary-beat.sh --pulse-tsv <arquivo> [--repo <dir>] [--dir <pasta>] [--members <yaml>] [--dry-run]
#       DIARY_NOW=<epoch> fixa o relógio e DIARY_GATES_DIR=<pasta> aponta as guardas (bancada).
# rc:   0 = gravou, ou não gravou por regra (hora já gravada, sem mudança) · 1 = recusado pela varredura, pelo
#       contrato ou pelo radar · 2 = não pôde julgar (TSV ausente ou incompleto, repo sem git, PyYAML ausente, uso)
# ===========================================================================
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TSV=""; REPO=""; DIR=""; MEMBERS=""; DRY="0"
_need() { [ $# -ge 2 ] && [ -n "$2" ] || { echo "diary-beat: $1 exige um valor" >&2; exit 2; }; }
while [ $# -gt 0 ]; do
  case "$1" in
    --pulse-tsv) _need "$@"; shift; TSV="$1" ;;
    --repo) _need "$@"; shift; REPO="$1" ;;
    --dir) _need "$@"; shift; DIR="$1" ;;
    --members) _need "$@"; shift; MEMBERS="$1" ;;
    --dry-run) DRY="1" ;;
    -h|--help) sed -n '2,52p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) echo "diary-beat: argumento desconhecido: $1" >&2; exit 2 ;;
  esac
  shift
done
[ -n "${TSV}" ] && [ -f "${TSV}" ] || { echo "diary-beat: --pulse-tsv ausente ou inexistente (${TSV:-vazio})" >&2; exit 2; }
REPO="${REPO:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
git -C "${REPO}" rev-parse --git-dir >/dev/null 2>&1 || { echo "diary-beat: ${REPO} não é repo git" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "diary-beat: python3 ausente" >&2; exit 2; }
python3 -I -c 'import yaml' 2>/dev/null || { echo "diary-beat: PyYAML ausente" >&2; exit 2; }
[ -n "${MEMBERS}" ] || { [ -f "${REPO}/docs/evolution/federation/members.yaml" ] && MEMBERS="${REPO}/docs/evolution/federation/members.yaml"; }
INSTANCE="$(awk '/^instance:/{print $2; exit}' "${REPO}/.claude/.onion-version" 2>/dev/null)"
[ -n "${INSTANCE}" ] || INSTANCE="$(basename "${REPO}")"
DIR="${DIR:-${ONION_DIARY_DIR:-${XDG_STATE_HOME:-${HOME}/.local/state}/onion/diary}/${INSTANCE}}"
umask 077
mkdir -p "${DIR}" || { echo "diary-beat: não criei ${DIR}" >&2; exit 2; }
# DIARY_GATES_DIR: a pasta das guardas (door-leak-scan, kg-contract-check, kg-radar); a bancada roda uma CÓPIA mutada
# deste script contra as guardas reais do repo. Padrão: a pasta do próprio script.
export DIARY_HERE="${DIARY_GATES_DIR:-${HERE}}" DIARY_MEMBERS="${MEMBERS}" DIARY_DRY="${DRY}"
PYTHONDONTWRITEBYTECODE=1 exec python3 -I -B - "${TSV}" "${REPO}" "${DIR}" "${INSTANCE}" <<'PY'
import sys, os, re, json, hashlib, subprocess, datetime, tempfile, fcntl
import yaml
tsv_p, repo, out_dir, instance = sys.argv[1:5]
here = os.environ['DIARY_HERE']; members = os.environ.get('DIARY_MEMBERS', ''); dry = os.environ.get('DIARY_DRY') == '1'
# caminhos absolutos: as guardas rodam de dentro do repo delas (o cd abaixo), não da pasta de quem chamou
tsv_p, repo, out_dir, here = (os.path.abspath(x) for x in (tsv_p, repo, out_dir, here))
if members: members = os.path.abspath(members)
HEADER = 'kind\tref\tclass\trepo\tidle_min\tqueue\tsource\tdetail'
# SAC-1521: a 9ª coluna opcional (host) vem no fim; o diário lê só as 8 primeiras, por posição, e aceita as duas formas
HEADERS = (HEADER, HEADER + '\thost')

def die(rc, msg):
    print(f'diário: {msg}', file=sys.stderr if rc == 2 else sys.stdout); sys.exit(rc)

# ── (1) o TSV do pulso: cabeçalho fixo e linha final sha, senão não julga ──
try:
    lines = open(tsv_p, encoding='utf-8').read().splitlines()
except OSError as e:
    die(2, f'TSV do pulso ilegível: {e}')
if not lines or lines[0] not in HEADERS:
    die(2, 'TSV do pulso sem o cabeçalho SNAPSHOT_HEADER: não grava sobre medida que não reconhece')
last = lines[-1].split('\t')
if len(last) < 2 or last[0] != 'sha' or not re.fullmatch(r'[0-9a-f]{16}', last[1]):
    die(2, 'TSV do pulso incompleto (sem a linha final sha): não grava sobre medida parcial')
pulse_sha = last[1]
prs, sess, seal, asks, load1, sessions_measured = {}, {}, None, None, None, 'UNMEASURED'
for ln in lines[1:-1]:
    c = (ln.split('\t') + [''] * 8)[:8]
    k = c[0]
    if k == 'pr':
        m = re.search(r'(\d+)', c[1])
        if m: prs[int(m.group(1))] = c[2]
    elif k == 'session':
        sess[c[2]] = sess.get(c[2], 0) + 1
    elif k == 'maestro' and c[1] == 'seal_candidates' and c[5].isdigit():
        seal = int(c[5])
    elif k == 'maestro' and c[1] == 'asks' and c[5].isdigit():
        asks = int(c[5])
    elif k == 'load':
        m = re.search(r'\bload1\s+(\d+(?:[.,]\d+)?)', c[7])   # o número DEPOIS de «load1 » (o «1» do rótulo não é carga)
        if m: load1 = float(m.group(1).replace(',', '.'))
    elif k == 'measure' and c[1] == 'sessions':
        sessions_measured = c[2] if c[2] in ('MEASURED', 'DEGRADED') else 'UNMEASURED'

# ── (2) o git: a ref local origin/main (sem fetch) ──
def git(*a):
    r = subprocess.run(['git', '-C', repo, *a], capture_output=True, text=True)
    return r.returncode, r.stdout
rc, out = git('rev-parse', '--verify', '-q', 'refs/remotes/origin/main^{commit}')
main_ref = 'refs/remotes/origin/main'
if rc != 0:
    rc, out = git('rev-parse', '--verify', '-q', 'HEAD^{commit}'); main_ref = 'HEAD'
    if rc != 0: die(2, 'sem origin/main nem HEAD no repo: não mede o git')
main_sha = out.strip()

now_s = int(os.environ.get('DIARY_NOW') or datetime.datetime.now(datetime.timezone.utc).timestamp())
now = datetime.datetime.fromtimestamp(now_s, datetime.timezone.utc)
hour = now.replace(minute=0, second=0, microsecond=0)
ym = now.strftime('%Y-%m'); day = now.strftime('%Y-%m-%d')
hid = now.strftime('%Y%m%dT%HZ')
node_id = f'E_DIARY_{hid}'
q_id = f'Q_DIARY_{now.strftime("%Y_%m")}'
graph_p = os.path.join(out_dir, f'diary-{ym}.kg.yaml')
prev_ym = (now.replace(day=1) - datetime.timedelta(days=1)).strftime('%Y-%m')
prev_p = os.path.join(out_dir, f'diary-{prev_ym}.kg.yaml')

def load(p):
    if not os.path.exists(p): return None
    try:
        g = yaml.safe_load(open(p, encoding='utf-8'))
    except Exception as e:
        die(2, f'grafo do diário ilegível ({os.path.basename(p)}): {e.__class__.__name__}')
    if not isinstance(g, dict) or not isinstance(g.get('nodes'), list): die(2, f'grafo do diário fora da forma ({os.path.basename(p)})')
    return g
# ler, acrescentar e trocar o grafo do mês sob uma trava só: duas batidas juntas perdiam uma entrada (refutador, achado 3)
_lock = open(os.path.join(out_dir, '.diary.lock'), 'a')
fcntl.flock(_lock, fcntl.LOCK_EX)
g = load(graph_p)
prev = None
for gg in (g, load(prev_p)):
    if gg:
        ds = [n for n in gg['nodes'] if isinstance(n, dict) and isinstance(n.get('x_diary'), dict)]
        # a entrada anterior é a de maior x_event.time, não a última do arquivo: gravação fora de ordem (achado da passada do delta)
        if ds: prev = max(ds, key=lambda n: str((n.get('x_event') or {}).get('time', ''))); break
if g and any(n.get('id') == node_id for n in g['nodes'] if isinstance(n, dict)):
    print(f'diário: hora já gravada ({node_id}), nada a fazer'); sys.exit(0)

fp_src = {'main_sha': main_sha, 'prs': sorted([n, c] for n, c in prs.items()), 'sessions': dict(sorted(sess.items())),
          'seal_candidates': seal, 'asks': asks, 'sessions_measured': sessions_measured}
fingerprint = hashlib.sha256(json.dumps(fp_src, sort_keys=True).encode()).hexdigest()[:16]
if prev and prev['x_diary'].get('fingerprint') == fingerprint:
    print(f'diário: sem mudança desde {prev.get("id")} (impressão digital {fingerprint}), nada gravado'); sys.exit(0)

# ── o que mudou no git desde a entrada anterior ──
merged, decisions_new, since = None, None, None
pm = (prev or {}).get('x_diary', {}).get('main_sha')
if pm and re.fullmatch(r'[0-9a-f]{40}', str(pm)) and git('merge-base', '--is-ancestor', pm, main_sha)[0] == 0:
    since = pm
    _, log = git('log', '--first-parent', '--format=%s', f'{pm}..{main_sha}')
    nums = []
    for s in log.splitlines():
        m = re.search(r'Merge pull request #(\d+)', s) or re.search(r'\(#(\d+)\)\s*$', s)
        if m: nums.append(int(m.group(1)))
    merged = sorted(set(nums))
    _, diff = git('diff', '--unified=0', f'{pm}..{main_sha}', '--', '*.kg.yaml')
    decisions_new = sum(1 for l in diff.splitlines() if re.fullmatch(r'\+\s+node_type:\s*decision\s*', l))
leak_mode = 'sub,word,home' if members and os.path.isfile(members) else 'home-only'
ci = {}
for c in prs.values(): ci[c] = ci.get(c, 0) + 1
xd = {
    'fingerprint': fingerprint, 'main_ref': main_ref, 'main_sha': main_sha, 'since_main_sha': since,
    'merged_prs': merged, 'decisions_new': decisions_new, 'open_prs': len(prs), 'open_prs_by_ci': dict(sorted(ci.items())),
    'sessions_by_class': dict(sorted(sess.items())), 'sessions_measured': sessions_measured,
    'seal_candidates': seal, 'maestro_asks': asks, 'load_1m': load1, 'pulse_state_sha': pulse_sha, 'leak_scan': leak_mode,
}
def cnt(x, one, many): return f'{x} {one if x == 1 else many}'
parts = [f'Batida {day} {now.strftime("%H")}h UTC: main {main_sha[:12]}']
if merged is None: parts.append('primeira entrada da série (sem base para merges)')
else:
    mp = ', '.join(f'#{n}' for n in merged[:6]) + (f' e +{len(merged) - 6}' if len(merged) > 6 else '')
    parts.append(cnt(len(merged), 'merge', 'merges') + (f' ({mp})' if merged else ''))
    parts.append(cnt(decisions_new, 'decisão nova', 'decisões novas'))
red = sum(v for k, v in ci.items() if 'RED' in k or 'FAIL' in k)
parts.append(cnt(len(prs), 'PR aberto', 'PRs abertos') + (f' ({red} com CI vermelho)' if red else ''))
parts.append('sessões ' + (', '.join(f'{v} {k}' for k, v in sorted(sess.items())) or 'nenhuma') + ('' if sessions_measured == 'MEASURED' else ' (não medidas)'))
label = '; '.join(parts) + '.'
if len(label) > 280: label = label[:277] + '...'
node = {
    'id': node_id, 'node_type': 'evidence', 'layer': 'audit', 'plane': 'DEV', 'status': 'confirmed',
    'impact': 2, 'confidence': 0.9 if sessions_measured == 'MEASURED' else 0.6,
    'valid_from': day, 'verified_at': day,
    'verified_against': f'baton-pulse.sh --tsv (estado {pulse_sha}) e git da ref {main_ref} ({main_sha[:12]}), lidos na batida de {hour.strftime("%Y-%m-%dT%H:00Z")}',
    'label': label,
    'narrative': 'Entrada automática da batida da batuta (SAC-1261): só campos medidos em x_diary, sem conteúdo; o rótulo é derivado deles.',
    'x_event': {'specversion': '1.0', 'id': f'{instance}-diary-{hid}', 'source': 'urn:onion:baton:hourly',
                'type': 'onion.baton.diary.observation', 'time': now.strftime('%Y-%m-%dT%H:%M:%SZ'), 'subject': f'main/{main_sha[:12]}'},
    'x_diary': xd,
    'provenance': {'source': 'baton-pulse.sh --tsv e git', 'locator': f'estado {pulse_sha} · {main_ref} {main_sha[:12]}',
                   'method': f'measurement: TSV do pulso e git da ref local {main_ref} (sem fetch)', 'locality': 'host'},
}
if g is None:
    g = {'meta': {'schema_version': '1', 'id': f'diary-{ym}', 'title': f'Diário de hora em hora de {instance}, {ym} (SAC-1261)'},
         'nodes': [{'id': q_id, 'node_type': 'question', 'layer': 'audit', 'plane': 'DEV', 'status': 'open', 'owner': 'core',
                    'impact': 2, 'confidence': 0.8,
                    'label': f'O que a batida da batuta mediu, hora a hora, em {ym}?',
                    'narrative': 'Pergunta-âncora do mês: cada entrada horária a apoia. Gravada pelo diary-beat.sh (SAC-1261).',
                    'provenance': {'source': 'diary-beat.sh', 'locator': f'diary-{ym}', 'method': 'measurement: nasce com a 1ª entrada do mês', 'locality': 'host'}}],
         'edges': []}
g['nodes'].append(node)
g.setdefault('edges', []).append({'from': node_id, 'to': q_id, 'edge_type': 'SUPPORTS'})

# o perfil do x_event (kg-ssot, 2026-12-14): núcleo do CloudEvents 1.0, sem carga, extensão no formato da spec
_core = {'specversion', 'id', 'source', 'type', 'time', 'subject', 'datacontenttype', 'dataschema'}
_xe = node['x_event']
_bad = [k for k in _xe if k in ('data', 'data_base64') or (k not in _core and not re.fullmatch(r'[a-z0-9]{1,20}', k))]
if _bad or not re.fullmatch(r'(urn:[a-z0-9][a-z0-9-]{0,31}:\S+|https?://\S+)', str(_xe.get('source', ''))):
    die(1, f'RECUSADO pelo perfil do x_event (atributos {_bad or "-"}, source {_xe.get("source")!r}); nada gravado')
class D(yaml.SafeDumper):
    def increase_indent(self, flow=False, indentless=False): return super().increase_indent(flow, False)
# TEXTO SAI COMO TEXTO (KG-3, 2026-12-16). O PyYAML decide as aspas pelo YAML 1.1 e o contrato lê pelo YAML 1.2 core, em
# que o expoente dispensa ponto e sinal e o zero à esquerda é decimal: `1234567890e12345` saía sem aspas e voltava infinito
# (MUST form.type, a hora se perdia); `0123456789012389` e `0000000000000e12` voltavam número com rc 0, calados.
# Todo sha leva aspas sempre, e qualquer outro texto (valor ou chave) que o 1.2 leria como número também. Número segue número.
SHA_TEXT = re.compile(r'[0-9a-f]{12,64}')
NUM_12 = re.compile(r'[-+]?[0-9]+|0o[0-7]+|0x[0-9a-fA-F]+|[-+]?(?:\.[0-9]+|[0-9]+(?:\.[0-9]*)?)(?:[eE][-+]?[0-9]+)?|[-+]?\.(?:inf|Inf|INF)|\.(?:nan|NaN|NAN)')
def text_repr(dumper, s):
    quoted = SHA_TEXT.fullmatch(s) or NUM_12.fullmatch(s)
    return dumper.represent_scalar('tag:yaml.org,2002:str', s, style="'" if quoted else None)
D.add_representer(str, text_repr)
text = yaml.dump(g, Dumper=D, allow_unicode=True, sort_keys=False, width=100000, default_flow_style=False)
fd, tmp = tempfile.mkstemp(prefix='.diary-', suffix='.kg.yaml', dir=out_dir)
with os.fdopen(fd, 'w', encoding='utf-8') as f: f.write(text)
os.chmod(tmp, 0o600)
# as guardas acham o vendor e o registro pela raiz do git em que RODAM: entram no repo dono delas (em produção, o
# próprio --repo), como o pulso faz. Rodado de fora de um repo, o contrato saía rc 2 e o diário dizia RECUSADO (achado 2).
_gr = subprocess.run(['git', '-C', here, 'rev-parse', '--show-toplevel'], capture_output=True, text=True)
os.chdir(_gr.stdout.strip() if _gr.returncode == 0 and _gr.stdout.strip() else repo)
def gate(name, cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode not in (0, 1):   # a guarda NÃO JULGOU: rc 2 e o motivo dela, verbatim; nunca «recusado»
        os.unlink(tmp)
        why = ' | '.join(l.strip() for l in (r.stderr + r.stdout).splitlines() if l.strip())[-300:] or 'sem motivo impresso'
        print(f'diário: NÃO JULGADO pela {name}, rc {r.returncode}: {why}; o grafo do mês não foi trocado', file=sys.stderr)
        sys.exit(2)
    if r.returncode != 0:
        os.unlink(tmp)
        detail = ''
        if name == 'varredura':
            fams = sorted({l.split('\t')[0] for l in r.stdout.splitlines() if '\t' in l})
            detail = f' (famílias: {", ".join(fams) or "?"}; o termo não é impresso)'
        else:
            detail = ' (' + ' | '.join(l.strip() for l in (r.stdout + r.stderr).splitlines() if re.search(r'✗|MUST|SHOULD|erro|error', l))[:300] + ')'
        print(f'diário: RECUSADO pela {name}, rc {r.returncode}{detail}; o grafo do mês não foi trocado')
        sys.exit(1)
leak = ['bash', os.path.join(here, 'door-leak-scan.sh')]
if leak_mode == 'home-only': leak += ['--families', 'home']
else: leak += ['--members', members, '--families', 'sub,word,home']
gate('varredura', leak + [tmp])
gate('contrato', ['bash', os.path.join(here, 'kg-contract-check.sh'), tmp])
gate('radar', ['bash', os.path.join(here, 'kg-radar.sh'), tmp, '--integrity', '--schema'])
if dry:
    os.unlink(tmp); print(f'diário: --dry-run, {node_id} passaria (varredura {leak_mode}, contrato e radar 0); nada gravado'); sys.exit(0)
os.replace(tmp, graph_p)
n = sum(1 for x in g['nodes'] if isinstance(x, dict) and isinstance(x.get('x_diary'), dict))
print(f'diário: gravado {node_id} em {os.path.basename(graph_p)} ({n} entrada(s) no mês; varredura {leak_mode}, contrato e radar 0)')
PY
